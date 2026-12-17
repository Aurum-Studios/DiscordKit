# File: Tools/ci/test_github_release.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Exercise release gates and publication failures without network or remote writes."""

import copy
import hashlib
import io
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import HTTPError, URLError
from urllib.parse import quote

import github_release


REVISION = "abcdef0123" * 4
VERSION = "1.2.37"
REPOSITORY = "example/DiscordKit"


def ci_run(**changes):
    run = {
        "id": 1234, "run_attempt": 2, "workflow_id": 42,
        "html_url": f"https://github.com/{REPOSITORY}/actions/runs/1234",
        "head_sha": REVISION, "head_repository": {"full_name": REPOSITORY},
        "status": "completed", "conclusion": "success", "event": "push",
    }
    run.update(changes)
    return run


def ci_gate(**changes):
    job = {"name": "Offline certification passed", "run_id": 1234,
           "head_sha": REVISION, "status": "completed", "conclusion": "success",
           "steps": [{"name": "Verify full scope and complete coverage",
                      "status": "completed", "conclusion": "success"}]}
    job.update(changes)
    return job


class FakeAPI:
    """Allow only explicitly configured reads and one atomic tag creation."""

    repository = REPOSITORY
    token = "workflow-test-token"

    def __init__(self):
        self.calls = []
        self.responses = {
            "actions/runs/1234": ci_run(),
            "actions/runs/1234/attempts/2/jobs?per_page=100&page=1": {"jobs": [ci_gate()]},
            "actions/workflows/ci.yml": {"id": 42},
            f"git/ref/tags/v{VERSION}": None,
            "releases?per_page=100&page=1": [],
        }
        self.created_object = {"type": "commit", "sha": REVISION}

    def request(self, path, data=None, missing_ok=False):
        self.calls.append((path, copy.deepcopy(data), missing_ok))
        if data is not None:
            if path != "git/refs":
                raise AssertionError(f"Unexpected remote mutation: {path}")
            self.responses[f"git/ref/tags/v{VERSION}"] = {"object": self.created_object}
            return {"ref": data["ref"], "object": self.created_object}
        value = self.responses[path]
        if isinstance(value, BaseException):
            raise value
        return copy.deepcopy(value)

    @property
    def mutations(self):
        return [(path, data) for path, data, _ in self.calls if data is not None]


class ReleaseGateTests(unittest.TestCase):
    def test_stable_base_normalizes_only_canonical_user_input(self):
        """A leading v and missing patch are normalized before promotion comparison."""
        for value, expected in (("1.2", "1.2.0"), ("v1.2", "1.2.0"),
                                ("2.0.0", "2.0.0"), ("v2.0.0", "2.0.0")):
            with self.subTest(value=value):
                self.assertEqual(github_release.stable_base(value), expected)
        for value in ("", "v", "vv2.0.0", "02.0.0", "2.00.0", "2.0.00",
                      "2.0.0+37", "2.0.0-beta", "2.0.0\n", "٢.0.0", 2, None):
            with self.subTest(value=value), self.assertRaises(ValueError):
                github_release.stable_base(value)

    def test_promotion_decision_rejects_base_commit_or_status_before_assets(self):
        """Only the certified stable base and exact candidate commit admit packaging."""
        proof = {"status": "passed", "decision": {
            "status": "passed", "stableBase": "2.0.0", "candidateCommit": REVISION}}
        run = {"head_sha": REVISION, "apiCompatibility": proof}
        self.assertEqual(github_release.require_promotion_decision(run, "v2.0.0"),
                         proof["decision"])
        for value in ({"head_sha": "b" * 40}, {"apiCompatibility": {}},
                      {"apiCompatibility": {**proof, "status": "failed"}},
                      {"apiCompatibility": {"status": "passed", "decision": {
                          **proof["decision"], "stableBase": "1.2.0"}}}):
            with self.subTest(value=value), self.assertRaises(ValueError):
                github_release.require_promotion_decision({**run, **value}, "2.0.0")
        with self.assertRaises(ValueError):
            github_release.require_promotion_decision(run, "1.2.0")

    def test_previous_shipped_release_is_current_and_tag_is_peeled(self):
        """A newer, ambiguous or moved published stable tag blocks promotion."""
        class ShippedAPI:
            """Respond to only the release inventory and exact tag reads."""
            def __init__(self, rows, ref, tag="v1.1.69", ref_name=None):
                """Store published rows, the queried tag and optional returned ref name."""
                self.rows, self.ref = rows, ref
                self.tag = tag
                self.ref_name = ref_name or tag

            def request(self, path):
                """Return read-only fake GitHub data for the requested path."""
                if path == "releases?per_page=100&page=1":
                    return self.rows
                if path == f"git/ref/tags/{quote(self.tag, safe='')}":
                    return {"ref": f"refs/tags/{self.ref_name}", "object": self.ref}
                if path == f"git/tags/{'b' * 40}":
                    return {"object": {"type": "commit", "sha": REVISION}}
                raise AssertionError(path)

        decision = {"previousTag": "v1.1.69", "previousRevision": REVISION}
        published = {"tag_name": "v1.1.69", "draft": False, "prerelease": False}
        direct = {"type": "commit", "sha": REVISION}
        self.assertIsNone(github_release.require_current_shipped_release(
            ShippedAPI([published, {"tag_name": "v2.0.0", "draft": True,
                                    "prerelease": False}], direct), decision))
        self.assertIsNone(github_release.require_current_shipped_release(
            ShippedAPI([published], {"type": "tag", "sha": "b" * 40}), decision))
        for rows, ref in (([], direct),
                          ([published, {"tag_name": "v1.2.0", "draft": False,
                                        "prerelease": False}], direct),
                          ([published, {"tag_name": "v1.2+37", "draft": False,
                                        "prerelease": False}], direct),
                          ([published, {"tag_name": "v1.1.69+37", "draft": False,
                                        "prerelease": False}], direct),
                          ([published], {"type": "commit", "sha": "c" * 40})):
            with self.subTest(rows=rows, ref=ref), self.assertRaises(ValueError):
                github_release.require_current_shipped_release(
                    ShippedAPI(rows, ref), decision)
        certified = {"tag_name": "v2.0.0+37", "draft": False, "prerelease": False}
        promoted = {"previousTag": certified["tag_name"], "previousRevision": REVISION}
        self.assertIsNone(github_release.require_current_shipped_release(
            ShippedAPI([certified, {"tag_name": "v2.0.1+38", "draft": True,
                                    "prerelease": False}], direct, tag=certified["tag_name"]),
            promoted))
        for rows in ([{**certified, "draft": True}],
                     [{**certified, "prerelease": True}],
                     [certified, {"tag_name": "v2.0.0", "draft": False,
                                   "prerelease": False}],
                     [certified, {"tag_name": "v2.0.0+38", "draft": False,
                                  "prerelease": False}],
                     [certified, {"tag_name": "v2.0.1+38", "draft": False,
                                  "prerelease": False}],
                     [certified, {"tag_name": "v2.0.0+bad", "draft": False,
                                  "prerelease": False}]):
            with self.subTest(rows=rows), self.assertRaises(ValueError):
                github_release.require_current_shipped_release(
                    ShippedAPI(rows, direct, tag=certified["tag_name"]), promoted)
        for ref, ref_name in (({"type": "commit", "sha": "c" * 40}, None),
                              (direct, "v2.0.0+38")):
            with self.subTest(ref=ref, ref_name=ref_name), self.assertRaises(ValueError):
                github_release.require_current_shipped_release(
                    ShippedAPI([certified], ref, tag=certified["tag_name"],
                               ref_name=ref_name), promoted)
        for tag in ("v2.0.0+0", "v2.0.0+01", "v2.0.0+37x", "v2.0.0+37+1",
                    "v2.0.0-beta", "v2.0+37", "v02.0.0+37"):
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                github_release.require_current_shipped_release(
                    ShippedAPI([certified], direct, tag=certified["tag_name"]),
                    {**promoted, "previousTag": tag})

    def test_canonical_versions_and_full_revisions(self):
        """Read existing package versions and both promoted tag formats."""
        for version in ("0.0.0", VERSION, "12.30.987654321", "1.2+37", "1.2.3+37"):
            with self.subTest(version=version):
                self.assertEqual(github_release.validate_inputs(version, REVISION.upper()),
                                 (version, REVISION))

    def test_malformed_or_executable_inputs_are_rejected(self):
        versions = ("v1.2.3", "01.2.3", "1.02.3", "1.2.03", "1.2", "1.2.3.4",
                    "-1.2.3", "1.2.3-beta", "1.2.3+build", "1.2.3\n", " 1.2.3",
                    "1.2.$(touch injected)", "1.2.3;echo bad", "١.2.3", "")
        revisions = ("main", "v1.2.3", REVISION[:-1], REVISION + "0", "g" * 40,
                     REVISION + "\n", f"{REVISION};echo bad", "$(touch injected)", "")
        for version in versions:
            with self.subTest(version=version), self.assertRaises(ValueError):
                github_release.validate_inputs(version, REVISION)
        for revision in revisions:
            with self.subTest(revision=revision), self.assertRaises(ValueError):
                github_release.validate_inputs(VERSION, revision)

    def test_build_number_is_appended_only_to_a_canonical_base_version(self):
        """Keep both supported widths and reject caller-supplied build metadata."""
        for base, expected in (("1.2", "1.2+37"), ("v1.2.3", "1.2.3+37")):
            with self.subTest(base=base):
                self.assertEqual(github_release.release_version(base, "37"), expected)
        for base in ("", "1", "1.02", "1.2.3.4", "1.2+9", "1.2.3-beta", "1.2\n"):
            with self.subTest(base=base), self.assertRaises(ValueError):
                github_release.release_version(base, "37")
        for number in ("0", "037", "37.1", "37+8", 37, None):
            with self.subTest(number=number), self.assertRaises(ValueError):
                github_release.release_version("1.2", number)

    def test_only_completed_exact_repository_push_or_manual_runs_certify(self):
        for event in ("push", "workflow_dispatch"):
            self.assertTrue(github_release.certified_run(
                ci_run(event=event, head_repository={"full_name": REPOSITORY.upper()}),
                REPOSITORY, REVISION))
        invalid = ({"head_sha": "0" * 40}, {"status": "in_progress"},
                   {"conclusion": "failure"}, {"conclusion": "cancelled"},
                   {"event": "pull_request"}, {"event": "workflow_run"},
                   {"head_repository": {"full_name": "other/DiscordKit"}},
                   {"head_repository": None})
        for changes in invalid:
            with self.subTest(changes=changes):
                self.assertFalse(github_release.certified_run(ci_run(**changes), REPOSITORY, REVISION))

    def test_certification_search_paginates_before_accepting_exact_run(self):
        api = FakeAPI()
        prefix = f"actions/workflows/ci.yml/runs?head_sha={REVISION}&per_page=100&page="
        api.responses[prefix + "1"] = {"workflow_runs": [ci_run(event="pull_request")] * 100}
        api.responses[prefix + "2"] = {"workflow_runs": [ci_run()]}
        self.assertEqual(github_release.successful_ci(api, REVISION), ci_run())
        self.assertEqual([call[0] for call in api.calls], [prefix + "1", prefix + "2",
                         "actions/runs/1234/attempts/2/jobs?per_page=100&page=1"])
        self.assertEqual(api.mutations, [])

    def test_final_gate_is_required_from_the_exact_attempt(self):
        invalid = ([], [ci_gate(conclusion="failure")], [ci_gate(conclusion="skipped")],
                   [ci_gate(conclusion="cancelled")], [ci_gate(status="in_progress")],
                   [ci_gate(run_id=5678)], [ci_gate(head_sha="0" * 40)],
                   [ci_gate(), ci_gate()])
        path = "actions/runs/1234/attempts/2/jobs?per_page=100&page=1"
        for jobs in invalid:
            with self.subTest(jobs=jobs):
                api = FakeAPI()
                api.responses[path] = {"jobs": jobs}
                self.assertFalse(github_release.certification_gate_passed(api, ci_run()))
                self.assertEqual([call[0] for call in api.calls], [path])
                self.assertEqual(api.mutations, [])

    def test_final_gate_search_paginates_and_does_not_accept_other_successful_jobs(self):
        api = FakeAPI()
        prefix = "actions/runs/1234/attempts/2/jobs?per_page=100&page="
        api.responses[prefix + "1"] = {"jobs": [ci_gate(name="Builds / linux-x64 / root")] * 100}
        api.responses[prefix + "2"] = {"jobs": [ci_gate()]}
        self.assertTrue(github_release.certification_gate_passed(api, ci_run()))
        self.assertEqual([call[0] for call in api.calls], [prefix + "1", prefix + "2"])

    def test_scoped_final_names_never_qualify_as_full_certification(self):
        path = "actions/runs/1234/attempts/2/jobs?per_page=100&page=1"
        for name in ("Offline diagnostic passed", "Offline preflight passed",
                     "Offline diagnostic complete", "Offline preflight complete",
                     "Diagnostic scope passed", "Preflight scope passed",
                     "Offline certification passed / diagnostic"):
            with self.subTest(name=name):
                api = FakeAPI()
                api.responses[path] = {"jobs": [ci_gate(name=name)]}
                self.assertFalse(github_release.certification_gate_passed(api, ci_run()))
                self.assertEqual(api.mutations, [])

    def test_full_named_gate_requires_completed_unique_full_coverage_validation(self):
        step = ci_gate()["steps"][0]
        invalid = ([], [{**step, "name": "Record qualification scope"}],
                   [{**step, "conclusion": "failure"}], [{**step, "conclusion": "skipped"}],
                   [{**step, "conclusion": "cancelled"}], [{**step, "conclusion": None}],
                   [{**step, "status": "in_progress"}], [step, step])
        path = "actions/runs/1234/attempts/2/jobs?per_page=100&page=1"
        for steps in invalid:
            with self.subTest(steps=steps):
                api = FakeAPI()
                api.responses[path] = {"jobs": [ci_gate(steps=steps)]}
                self.assertFalse(github_release.certification_gate_passed(api, ci_run()))
                self.assertEqual(api.mutations, [])
        api = FakeAPI()
        legacy = ci_gate()
        del legacy["steps"]
        api.responses[path] = {"jobs": [legacy]}
        self.assertFalse(github_release.certification_gate_passed(api, ci_run()))

    def test_successful_legacy_run_without_final_gate_is_not_certification(self):
        api = FakeAPI()
        prefix = f"actions/workflows/ci.yml/runs?head_sha={REVISION}&per_page=100&page=1"
        api.responses[prefix] = {"workflow_runs": [ci_run()]}
        api.responses["actions/runs/1234/attempts/2/jobs?per_page=100&page=1"] = {"jobs": []}
        with self.assertRaisesRegex(ValueError, "final.*Offline certification passed"):
            github_release.successful_ci(api, REVISION)
        self.assertEqual(api.mutations, [])

    def test_certification_search_can_use_another_fully_certified_run(self):
        api = FakeAPI()
        prefix = f"actions/workflows/ci.yml/runs?head_sha={REVISION}&per_page=100&page=1"
        api.responses[prefix] = {"workflow_runs": [ci_run(id=5678), ci_run()]}
        api.responses["actions/runs/5678/attempts/2/jobs?per_page=100&page=1"] = {"jobs": []}
        self.assertEqual(github_release.successful_ci(api, REVISION), ci_run())

    def test_newer_successful_scoped_run_does_not_supersede_full_certification(self):
        for name in ("Diagnostic scope passed", "Preflight scope passed"):
            with self.subTest(name=name):
                api = FakeAPI()
                path = f"actions/workflows/ci.yml/runs?head_sha={REVISION}&per_page=100&page=1"
                scoped = ci_run(id=5678, event="workflow_dispatch")
                api.responses[path] = {"workflow_runs": [scoped, ci_run()]}
                api.responses["actions/runs/5678/attempts/2/jobs?per_page=100&page=1"] = {
                    "jobs": [ci_gate(name=name, run_id=5678)]}
                self.assertEqual(github_release.successful_ci(api, REVISION), ci_run())
                self.assertEqual(api.mutations, [])

    def test_partial_run_alone_never_establishes_full_certification(self):
        for gate in (ci_gate(name="Diagnostic scope passed"),
                     ci_gate(name="Preflight scope passed"), ci_gate(steps=[])):
            with self.subTest(gate=gate):
                api = FakeAPI()
                path = f"actions/workflows/ci.yml/runs?head_sha={REVISION}&per_page=100&page=1"
                api.responses[path] = {"workflow_runs": [ci_run(event="workflow_dispatch")]}
                api.responses["actions/runs/1234/attempts/2/jobs?per_page=100&page=1"] = {"jobs": [gate]}
                with self.assertRaisesRegex(ValueError, "verified full coverage"):
                    github_release.successful_ci(api, REVISION)
                self.assertEqual(api.mutations, [])

    def test_absent_or_failed_certification_never_becomes_a_success(self):
        for runs in ([], [ci_run(conclusion="failure")], [ci_run(head_sha="0" * 40)]):
            with self.subTest(runs=runs):
                api = FakeAPI()
                path = f"actions/workflows/ci.yml/runs?head_sha={REVISION}&per_page=100&page=1"
                api.responses[path] = {"workflow_runs": runs}
                with self.assertRaises(ValueError):
                    github_release.successful_ci(api, REVISION)
                self.assertEqual(api.mutations, [])

    def test_api_http_errors_fail_closed_except_explicit_missing_404(self):
        with patch.dict(os.environ, {"GITHUB_REPOSITORY": REPOSITORY, "GH_TOKEN": "test"}):
            api = github_release.GitHubAPI()
        for status, missing_ok in ((404, False), (401, True), (403, True), (500, True)):
            error = HTTPError("https://example.invalid", status, "failure", {}, None)
            self.addCleanup(error.close)
            with self.subTest(status=status, missing_ok=missing_ok):
                with patch.object(github_release, "urlopen", side_effect=error):
                    with self.assertRaisesRegex(RuntimeError, f"HTTP {status}"):
                        api.request("releases", missing_ok=missing_ok)
        missing = HTTPError("https://example.invalid", 404, "missing", {}, None)
        self.addCleanup(missing.close)
        with patch.object(github_release, "urlopen", side_effect=missing):
            self.assertIsNone(api.request("git/ref/tags/v1.2.37", missing_ok=True))

    def test_teamcity_github_read_recovers_from_dns_failure(self):
        """Recover when a later lookup succeeds for the same repository read."""
        with patch.dict(os.environ, {"GITHUB_REPOSITORY": github_release.GITHUB_REPOSITORY}, clear=True):
            api = github_release.GitHubAPI(teamcity=True, allow_anonymous=True)
        failure = URLError(socket.gaierror(-5, "No address associated with hostname"))
        responses = iter((failure, failure, io.StringIO('{"id": 1}')))

        def open_through_proxy(request, timeout):
            """Simulate urllib applying a proxy to each fresh origin request."""
            self.assertEqual(request.type, "https")
            self.assertEqual(request.host, "api.github.com")
            request.set_proxy("proxy.example", "http")
            response = next(responses)
            if response is failure:
                raise response
            return response

        with (patch.object(api, "open", side_effect=open_through_proxy) as send, patch("time.sleep") as sleep):
            self.assertEqual(api.request(""), {"id": 1})
        self.assertEqual(send.call_count, 3)
        self.assertEqual([call.args for call in sleep.call_args_list], [(1,), (2,)])

    def test_teamcity_github_read_reports_persistent_dns_failure(self):
        """Fail after three lookups, even when an HTTP 404 would be allowed."""
        with patch.dict(os.environ, {"GITHUB_REPOSITORY": github_release.GITHUB_REPOSITORY}, clear=True):
            api = github_release.GitHubAPI(teamcity=True, allow_anonymous=True)
        failure = URLError(socket.gaierror(socket.EAI_AGAIN, "Temporary failure in name resolution"))
        with (patch.object(api, "open", side_effect=failure) as send, patch("time.sleep"),
              self.assertRaisesRegex(RuntimeError, r"GitHub API GET git/ref/tags/.*DNS lookup")):
            api.request("git/ref/tags/v1.2+2", missing_ok=True)
        self.assertEqual(send.call_count, 3)

    def test_teamcity_github_mutation_does_not_retry_on_dns_failure(self):
        """Leave write recovery to the operator even when the resolver reports an error."""
        with patch.dict(os.environ, {"GITHUB_REPOSITORY": github_release.GITHUB_REPOSITORY,
                                     "GH_TOKEN": "test"}, clear=True):
            api = github_release.GitHubAPI(teamcity=True)
        failure = URLError(socket.gaierror(socket.EAI_AGAIN, "Temporary failure in name resolution"))
        with (patch.object(api, "open", side_effect=failure) as send, patch("time.sleep") as sleep,
              self.assertRaisesRegex(RuntimeError, r"GitHub API POST git/refs.*DNS lookup")):
            api.request("git/refs", {"ref": "refs/tags/v1.2+2", "sha": REVISION})
        self.assertEqual(send.call_count, 1)
        sleep.assert_not_called()

    def test_optional_publication_token_is_used_only_for_mutations(self):
        captured = []

        def response(request, timeout):
            captured.append((request.get_method(), request.get_header("Authorization")))
            self.assertEqual(timeout, 60)
            return io.StringIO("{}")

        with patch.dict(os.environ, {"GITHUB_REPOSITORY": REPOSITORY, "GH_TOKEN": "read-token",
                                     "RELEASE_TOKEN": "publish-token"}):
            api = github_release.GitHubAPI()
            with patch.object(github_release, "urlopen", side_effect=response):
                api.request("actions/runs/1234")
                api.request("git/refs", {"ref": "refs/tags/v1.2.37", "sha": REVISION})
        self.assertEqual(captured, [("GET", "Bearer read-token"), ("POST", "Bearer publish-token")])

    def test_existing_tag_and_paginated_draft_release_are_rejected(self):
        api = FakeAPI()
        api.responses[f"git/ref/tags/v{VERSION}"] = {"object": {"sha": REVISION}}
        with self.assertRaisesRegex(ValueError, "Tag.*already exists"):
            github_release.require_unused_version(api, VERSION)
        self.assertEqual(len(api.calls), 1)
        api = FakeAPI()
        api.responses["releases?per_page=100&page=1"] = [{"tag_name": "v0.0.1"}] * 100
        api.responses["releases?per_page=100&page=2"] = [{"tag_name": f"v{VERSION}", "draft": True}]
        with self.assertRaisesRegex(ValueError, "Release.*already exists"):
            github_release.require_unused_version(api, VERSION)
        self.assertEqual(api.calls[-1][0], "releases?per_page=100&page=2")
        self.assertEqual(api.mutations, [])

    def test_release_source_requires_an_exact_git_commit(self):
        with patch.object(github_release.subprocess, "check_output", return_value="commit\n") as git:
            github_release.require_commit(Path("repo"), REVISION)
            self.assertEqual(git.call_args.args[0][-3:], ["cat-file", "-t", REVISION])
        for kind in ("blob\n", "tree\n", "tag\n"):
            with self.subTest(kind=kind), patch.object(
                    github_release.subprocess, "check_output", return_value=kind):
                with self.assertRaises(ValueError):
                    github_release.require_commit(Path("repo"), REVISION)
        with patch.object(github_release.subprocess, "check_output",
                          side_effect=subprocess.CalledProcessError(128, ["git", "cat-file"])):
            with self.assertRaises(subprocess.CalledProcessError):
                github_release.require_commit(Path("repo"), REVISION)


class ReleaseAssetTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.output = Path(temporary.name) / "release assets"
        self.output.mkdir()
        self.run = ci_run()
        self.assets = self.write_assets()

    def write_assets(self):
        name = f"DiscordKit-{VERSION}-source"
        archive = self.output / f"{name}.tar.gz"
        checksum = self.output / f"{name}.tar.gz.sha256"
        manifest = self.output / f"{name}.json"
        archive.write_bytes(b"selected source archive bytes")
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        checksum.write_text(f"{digest}  {archive.name}\n")
        manifest.write_text(json.dumps({
            "schemaVersion": 1, "format": "swiftpm-source", "version": VERSION,
            "tag": f"v{VERSION}", "revision": REVISION, "archive": archive.name,
            "sha256": digest,
            "ciRun": {key: self.run[key] for key in ("id", "run_attempt", "html_url", "head_sha")},
        }))
        return archive, checksum, manifest

    def test_asset_verification_returns_exact_files_and_certification(self):
        assets, evidence = github_release.verify_assets(self.output, VERSION, REVISION)
        self.assertEqual(assets, self.assets)
        self.assertEqual(evidence, {key: self.run[key] for key in ("id", "run_attempt", "html_url", "head_sha")})

    def test_tampered_archive_checksum_or_manifest_is_rejected(self):
        for target in ("archive", "checksum", "version", "revision", "tag", "archive-name", "sha256"):
            with self.subTest(target=target):
                archive, checksum, manifest = self.write_assets()
                if target == "archive":
                    archive.write_bytes(b"different source")
                elif target == "checksum":
                    checksum.write_text("0" * 64 + f"  {archive.name}\n")
                else:
                    metadata = json.loads(manifest.read_text())
                    metadata["archive" if target == "archive-name" else target] = "mismatch"
                    manifest.write_text(json.dumps(metadata))
                with self.assertRaises(ValueError):
                    github_release.verify_assets(self.output, VERSION, REVISION)


if __name__ == "__main__":
    unittest.main()
