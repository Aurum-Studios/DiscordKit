# File: Tools/ci/test_teamcity_release.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Verify release certification and GitHub publication without remote writes."""

import hashlib
import copy
import io
import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import Mock, patch
from urllib.error import HTTPError
from urllib.parse import quote

import github_release
import release_compatibility as release
import release_compatibility_test_support as fixture_support
import teamcity_release


REVISION = "a" * 40
OTHER_REVISION = "b" * 40
VCS_ROOT = "DiscordKit_GitHub"
BASE_VERSION = "1.2.3"
BUILD_NUMBER = "7"
VERSION = f"{BASE_VERSION}+{BUILD_NUMBER}"
TAG = f"v{VERSION}"
BUILD_ID = 27
PREPARE_CONFIG = "DiscordKit_PrepareRelease"
PUBLISH_CONFIG = "DiscordKit_PublishGitHubRelease"
RELEASE_ID = 41
REPOSITORY = github_release.GITHUB_REPOSITORY
FAKE_PROOF = {"status": "passed",
              "decision": {"status": "passed", "stableBase": BASE_VERSION,
                           "candidateCommit": REVISION,
                           "previousTag": "v1.1.69", "previousRevision": "c" * 40},
              "bundleSHA256": "d" * 64, "previousBundleSHA256": "e" * 64,
              "previousBuildId": "24", "testCoreBuildId": "25", "chainId": "23"}


def coverage(**changes):
    """Encode the attestation from the certified build with optional changes."""
    return json.dumps({"schemaVersion": 2, "status": "passed", "buildId": str(BUILD_ID),
                       "revision": REVISION, "documentationArchiveSHA256": "c" * 64,
                       "prerequisites": {"Linux": "23", "Mac": "24", "Windows": "25"},
                       "apiCompatibility": FAKE_PROOF,
                       **changes}).encode()


class TeamCityCertificationTests(unittest.TestCase):
    def setUp(self):
        """Stage TeamCity's selected certification inputs with a newer tooling checkout."""
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.repository = Path(temporary.name)
        self.receipt = self.repository / ".build/teamcity/in/certification/certification.json"
        self.receipt.parent.mkdir(parents=True)
        self.receipt.write_bytes(coverage())
        environment = patch.dict(os.environ, {
            "TEAMCITY_VCS_ROOT_ID": VCS_ROOT,
            "RELEASE_DEFAULT_BRANCH": "main",
            "TEAMCITY_BUILD_TYPE_ID": PREPARE_CONFIG,
            "TEAMCITY_DEFAULT_BRANCH": "true",
            "DISCORDKIT_VCS_REVISION": OTHER_REVISION,
            "TEAMCITY_CERTIFICATION_BUILD_ID": str(BUILD_ID),
            "TEAMCITY_CERTIFICATION_BUILD_NUMBER": BUILD_NUMBER,
            "TEAMCITY_CERTIFICATION_DEFAULT_BRANCH": "true",
            "TEAMCITY_CERTIFICATION_REVISION": REVISION,
        }, clear=True)
        environment.start()
        self.addCleanup(environment.stop)
        def checkout_result(arguments, **kwargs):
            """Represent a clean newer tooling checkout without a real Git operation."""
            return "" if "status" in arguments else f"{OTHER_REVISION}\n"
        checkout = patch.object(teamcity_release.subprocess, "check_output", side_effect=checkout_result)
        checkout.start()
        self.addCleanup(checkout.stop)
        proof = patch.object(teamcity_release, "verify_promotion_evidence", return_value=FAKE_PROOF)
        proof.start()
        self.addCleanup(proof.stop)

    def promoted(self, configuration=PREPARE_CONFIG):
        """Read the same-chain evidence as the specified release phase."""
        return teamcity_release.TeamCityCertification().promoted(self.repository, configuration)

    def test_selection_and_publication_revalidation_bind_same_build_revision_and_gate(self):
        """Use the historical dependency and its real build number in both release phases."""
        evidence = self.promoted()
        self.assertEqual(evidence, {
            "provider": "teamcity",
            "id": BUILD_ID,
            "number": BUILD_NUMBER,
            "buildTypeId": teamcity_release.CERTIFICATION_ID,
            "vcsRootId": VCS_ROOT,
            "branch": "main",
            "coverageSHA256": hashlib.sha256(coverage()).hexdigest(),
            "html_url": f"https://ci.aurum-studios.com/build/{BUILD_ID}",
            "head_sha": REVISION,
            "apiCompatibility": FAKE_PROOF,
        })
        with patch.dict(os.environ, {"TEAMCITY_BUILD_TYPE_ID": PUBLISH_CONFIG}):
            self.assertEqual(self.promoted(PUBLISH_CONFIG), evidence)

    def test_download_uses_exact_preparation_id_for_all_release_assets(self):
        """Refresh the archive, checksum and manifest from the snapshot build, even with stale local files."""
        paths = github_release.release_asset_paths(self.repository, VERSION)
        for path in paths:
            path.write_bytes(b"stale artifacts")
        settings = {"TEAMCITY_PREPARE_BUILD_ID": "7068", "TEAMCITY_ARTIFACT_USER": "agent",
                    "TEAMCITY_ARTIFACT_PASSWORD": "test-password"}
        with (patch.dict(os.environ, settings), patch.object(teamcity_release, "build_opener") as opener):
            download = opener.return_value.open
            download.side_effect = [io.BytesIO(path.name.encode()) for path in paths]
            teamcity_release.TeamCityCertification().download_prepared_assets(paths)
        prefix = f"{teamcity_release.TEAMCITY_URL}/httpAuth/repository/download/{PREPARE_CONFIG}/7068:id/release"
        for call, path in zip(download.call_args_list, paths, strict=True):
            request = call.args[0]
            self.assertEqual(request.full_url, f"{prefix}/{path.name}")
            self.assertEqual(request.get_header("Authorization"), "Basic YWdlbnQ6dGVzdC1wYXNzd29yZA==")
            self.assertEqual(path.read_bytes(), path.name.encode())

    def test_download_cannot_fall_back_when_selected_preparation_asset_is_missing(self):
        """Report the exact missing asset and keep any later files out of a failed transfer."""
        paths = github_release.release_asset_paths(self.repository, VERSION)
        settings = {"TEAMCITY_PREPARE_BUILD_ID": "7068", "TEAMCITY_ARTIFACT_USER": "agent",
                    "TEAMCITY_ARTIFACT_PASSWORD": "test-password"}
        failure = HTTPError("https://ci.aurum-studios.com", 404, "missing", {}, None)
        with (patch.dict(os.environ, settings), patch.object(teamcity_release, "build_opener") as opener):
            download = opener.return_value.open
            download.side_effect = [io.BytesIO(b"archive"), failure]
            with self.assertRaisesRegex(RuntimeError, r"7068.*\.tar\.gz\.sha256.*HTTP 404"):
                teamcity_release.TeamCityCertification().download_prepared_assets(paths)
        self.assertEqual(download.call_count, 2)
        self.assertFalse(paths[2].exists())

    def test_artifact_redirect_keeps_teamcity_authorization_on_the_origin(self):
        """Allow HTTPS artifact storage to serve the file without receiving build credentials."""
        request = teamcity_release.Request(teamcity_release.TEAMCITY_URL)
        request.add_unredirected_header("Authorization", "Basic encoded-test-credential")
        handler = teamcity_release.ArtifactRedirects()
        location = "https://artifacts.example.test/archive"
        redirected = handler.redirect_request(request, None, 302, "Found", {}, location)
        self.assertEqual(redirected.full_url, location)
        self.assertIsNone(redirected.get_header("Authorization"))
        self.assertIsNone(handler.redirect_request(request, None, 302, "Found", {},
                                                   "http://artifacts.example.test/archive"))

    def test_promoted_dependency_requires_canonical_identity_and_default_branch(self):
        """Reject invalid, absent or unresolved values for TeamCity's selected dependency."""
        invalid = {
            "TEAMCITY_CERTIFICATION_BUILD_ID": ("0", "027", "%dep.build.id%"),
            "TEAMCITY_CERTIFICATION_BUILD_NUMBER": ("0", "07", "7.1"),
            "TEAMCITY_CERTIFICATION_DEFAULT_BRANCH": ("false", ""),
            "TEAMCITY_CERTIFICATION_REVISION": ("a" * 39, "A" * 40, "main"),
        }
        for name, values in invalid.items():
            for value in values:
                with self.subTest(name=name, value=value), patch.dict(os.environ, {name: value}):
                    with self.assertRaises(ValueError):
                        self.promoted()
        with patch.dict(os.environ):
            del os.environ["TEAMCITY_CERTIFICATION_BUILD_ID"]
            with self.assertRaises((KeyError, ValueError)):
                self.promoted()

    def test_incomplete_or_mismatched_coverage_is_refused(self):
        """Require a complete, matching receipt from the successful selected build."""
        alternatives = (
            coverage(schemaVersion=1),
            coverage(status="failed"),
            coverage(revision=OTHER_REVISION),
            coverage(buildId="13"),
            coverage(documentationArchiveSHA256="invalid"),
            coverage(prerequisites={}),
            coverage(prerequisites={"Linux": "23", "Mac": "23"}),
            coverage(prerequisites={"Linux": str(BUILD_ID)}),
            coverage(apiCompatibility=None),
        )
        for receipt in alternatives:
            with self.subTest(receipt=receipt):
                self.receipt.write_bytes(receipt)
                with self.assertRaisesRegex(ValueError, "complete coverage evidence"):
                    self.promoted()
        self.receipt.unlink()
        with self.assertRaises((OSError, ValueError)):
            self.promoted()

    def test_current_checkout_requires_actual_release_configuration_and_default_branch(self):
        """Refuse a release phase when its configuration, branch or checkout differs."""
        invalid = (
            {"TEAMCITY_BUILD_TYPE_ID": PUBLISH_CONFIG},
            {"TEAMCITY_DEFAULT_BRANCH": "false"},
            {"DISCORDKIT_VCS_REVISION": REVISION},
        )
        for changes in invalid:
            with self.subTest(changes=changes), patch.dict(os.environ, changes):
                with self.assertRaises(ValueError):
                    self.promoted()


class InMemoryGitHub:
    """Record only the repository and release calls expected during publication."""

    repository = REPOSITORY

    def __init__(self):
        self.tag = None
        self.available = []
        self.writes = []
        self.draft = None
        self.upload_host = "https://uploads.github.com"
        self.upload_state = "uploaded"
        self.tip = OTHER_REVISION
        self.main_status = "ahead"
        self.shipped_tag = "v1.1.69"
        self.shipped_revision = "c" * 40

    def request(self, path, data=None, missing_ok=False, method=None):
        if path == "":
            return {"full_name": REPOSITORY, "default_branch": "main"}
        if path == "git/ref/heads/main":
            return {"ref": "refs/heads/main", "object": {"type": "commit", "sha": self.tip}}
        if path == f"compare/{REVISION}...{OTHER_REVISION}?per_page=1":
            return {"status": self.main_status, "merge_base_commit": {"sha": REVISION}}
        if path == f"git/ref/tags/{quote(self.shipped_tag, safe='')}":
            return {"ref": f"refs/tags/{self.shipped_tag}",
                    "object": {"type": "commit", "sha": self.shipped_revision}}
        if path.startswith("git/ref/tags/"):
            return self.tag
        if path == "releases?per_page=100&page=1":
            return [{"tag_name": self.shipped_tag, "draft": False,
                     "prerelease": False}] + ([] if self.draft is None else [self.draft])
        if path.startswith("releases?per_page=100&page="):
            return []
        if path == f"releases/{RELEASE_ID}/assets?per_page=100":
            return self.available
        if path == f"releases/{RELEASE_ID}" and data is None:
            return self.draft
        self.writes.append((path, method))
        if path == "git/refs":
            self.tag = {"ref": data["ref"], "object": {"type": "commit", "sha": data["sha"]}}
            return self.tag
        if path == "releases":
            self.draft = {**data, "id": RELEASE_ID, "upload_url": (
                f"{self.upload_host}/repos/{REPOSITORY}/releases/{RELEASE_ID}/assets{{?name,label}}")}
            return self.draft
        if path == f"releases/{RELEASE_ID}" and method == "PATCH":
            self.draft.update(data)
            return self.draft
        raise AssertionError(f"Unexpected GitHub request: {path}")

    def upload(self, release_id, asset, content_type):
        self.writes.append((f"asset:{release_id}:{asset.name}", None))
        self.available.append({"name": asset.name, "size": asset.stat().st_size,
                               "state": self.upload_state,
                               "digest": f"sha256:{hashlib.sha256(asset.read_bytes()).hexdigest()}"})


class FakeReleaseGitHub(InMemoryGitHub):
    """Use the requested synthetic tag while retaining every release write in memory."""

    def request(self, path, data=None, missing_ok=False, method=None):
        """Return the selected local tag without contacting GitHub."""
        return super().request(path, data, missing_ok, method)


class ExactProofPromotionTests(unittest.TestCase):
    """Qualify the complete schema-2 proof and source archive using temporary Git."""

    def setUp(self):
        """Create a tagged source, both proof bundles and one selected fake certification."""
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repository = self.root / "DiscordKit"
        self.fixture = fixture_support.candidate_repository(self.repository)
        self.revision = self.fixture["revision"]
        incoming = self.repository / teamcity_release.PROOF_ROOT
        fixture_support.stage_proof(
            self.repository, incoming, self.fixture,
            previous_build="13", test_build="14", chain="11")
        proof = release.verify_ci_proof(
            self.fixture["line"], incoming / "api-compatibility",
            incoming / "previous-release", revision=self.revision,
            tree=self.fixture["tree"],
            lock_sha=hashlib.sha256((self.repository / "Package.resolved").read_bytes()).hexdigest(),
            policy_sha=hashlib.sha256((
                self.repository / "Tools/DiscordKitTools/release-policy.json").read_bytes()).hexdigest(),
            fixture_sources_sha=release.fixture_sources_digest(self.repository),
            test_build_id="14", previous_build_id="13", chain_id="11")
        self.certification = {"schemaVersion": 2, "status": "passed",
                              "buildId": "37", "revision": self.revision,
                              "documentationArchiveSHA256": "c" * 64,
                              "prerequisites": {"MacQualify": "11",
                                                "MacBuildPrevious": "13",
                                                "MacTestRoot01": "14"},
                              "apiCompatibility": proof}
        self.receipt = incoming / "certification.json"
        self.receipt.write_text(json.dumps(self.certification))
        self.settings = {
            "TEAMCITY_VCS_ROOT_ID": VCS_ROOT, "RELEASE_DEFAULT_BRANCH": "main",
            "TEAMCITY_BUILD_TYPE_ID": PREPARE_CONFIG, "TEAMCITY_DEFAULT_BRANCH": "true",
            "DISCORDKIT_VCS_REVISION": self.revision, "DISCORDKIT_CI_BUILD_ID": "38",
            "TEAMCITY_CERTIFICATION_BUILD_ID": "37",
            "TEAMCITY_CERTIFICATION_BUILD_NUMBER": "37",
            "TEAMCITY_CERTIFICATION_DEFAULT_BRANCH": "true",
            "TEAMCITY_CERTIFICATION_REVISION": self.revision,
            "TEAMCITY_PREPARE_BUILD_ID": "38",
        }
        environment = patch.dict(os.environ, self.settings)
        environment.start()
        self.addCleanup(environment.stop)
        self.api = FakeReleaseGitHub()
        self.api.tip = self.revision
        self.api.shipped_revision = self.fixture["line"]["previous"]["revision"]
        self.prepared = self.root / "prepared"
        self.published = self.root / "published"

    def prepare(self, base="2.0.0"):
        """Run only local preparation against the in-memory GitHub reader."""
        return github_release.prepare(
            self.repository, self.prepared, base, self.api,
            teamcity_release.TeamCityCertification())

    def fake_download(self, assets):
        """Copy exact selected Prepare files as a fake TeamCity artifact provider."""
        for source, target in zip(
                github_release.release_asset_paths(self.prepared, "2.0.0+37"),
                assets, strict=True):
            shutil.copyfile(source, target)

    def publish(self):
        """Run publication against fake artifact transport and GitHub writes only."""
        with patch.dict(os.environ, {"TEAMCITY_BUILD_TYPE_ID": PUBLISH_CONFIG}), \
                patch.object(teamcity_release.TeamCityCertification,
                             "download_prepared_assets",
                             lambda _owner, assets: self.fake_download(assets)):
            github_release.publish(
                self.repository, self.published, "2.0.0", self.api,
                teamcity_release.TeamCityCertification())

    def test_exact_fake_promotion_keeps_version_tree_and_ci_run(self):
        """Only the matching 2.0.0+37 assets may reach the fake publisher."""
        promoted = teamcity_release.TeamCityCertification().promoted(
            self.repository, PREPARE_CONFIG)
        self.assertEqual(promoted["apiCompatibility"], self.certification["apiCompatibility"])
        archive, checksum, manifest = self.prepare()
        self.assertEqual(archive.name, "DiscordKit-2.0.0-build.37-source.tar.gz")
        self.assertEqual(json.loads(manifest.read_text())["prepareBuildId"], "38")
        self.assertEqual(checksum.read_text(),
                         f"{hashlib.sha256(archive.read_bytes()).hexdigest()}  {archive.name}\n")
        self.publish()
        self.assertEqual(self.api.tag["object"]["sha"], self.revision)
        self.assertFalse(self.api.draft["draft"])
        self.assertEqual(self.api.draft["tag_name"], "v2.0.0+37")

    def test_wrong_base_old_schema_and_corrupt_proof_stop_before_packaging(self):
        """Wrong inputs leave no archive and cause zero fake provider writes."""
        with self.assertRaises(ValueError):
            self.prepare("1.2.0")
        self.assertFalse(self.prepared.exists())
        original = self.receipt.read_bytes()
        changed = dict(self.certification, schemaVersion=1)
        self.receipt.write_text(json.dumps(changed))
        with self.assertRaises(ValueError):
            self.prepare()
        self.receipt.write_bytes(original)
        decision = self.repository / teamcity_release.PROOF_ROOT / "api-compatibility/candidate.json"
        saved = decision.read_bytes()
        decision.write_text("{}")
        with self.assertRaises(ValueError):
            self.prepare()
        decision.write_bytes(saved)
        self.assertEqual(self.api.writes, [])
        self.assertFalse(self.prepared.exists())

    def test_wrong_prepare_and_archive_tree_stop_before_tag(self):
        """Downloaded assets must match the selected Prepare ID and exact Git tree."""
        archive, checksum, manifest = self.prepare()
        with patch.dict(os.environ, {"TEAMCITY_PREPARE_BUILD_ID": "39"}), \
                self.assertRaisesRegex(ValueError, "Prepare build"):
            self.publish()
        self.assertEqual(self.api.writes, [])
        archive.write_bytes(b"forged source")
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        checksum.write_text(f"{digest}  {archive.name}\n")
        metadata = json.loads(manifest.read_text())
        metadata["sha256"] = digest
        manifest.write_text(json.dumps(metadata))
        with self.assertRaisesRegex(ValueError, "archive tree"):
            self.publish()
        self.assertEqual(self.api.writes, [])

    def test_mismatched_prepared_ci_run_stops_before_tag(self):
        """A matching archive cannot carry a different certified CI receipt."""
        _, _, manifest = self.prepare()
        metadata = json.loads(manifest.read_text())
        metadata["ciRun"]["coverageSHA256"] = "0" * 64
        manifest.write_text(json.dumps(metadata))
        with self.assertRaisesRegex(ValueError, "no longer valid"):
            self.publish()
        self.assertEqual(self.api.writes, [])

    def test_newer_two_component_shipped_release_blocks_both_promotions(self):
        """A published v1.2+37 supersedes the local 1.1.69 anchor before any asset work."""
        self.api.shipped_tag = "v1.2+37"
        with self.assertRaisesRegex(ValueError, "shipped stable release"):
            self.prepare()
        with self.assertRaisesRegex(ValueError, "shipped stable release"):
            self.publish()
        self.assertFalse(self.prepared.exists())
        self.assertFalse(self.published.exists())
        self.assertEqual(self.api.writes, [])

    def test_moved_local_shipped_tag_rejects_certification_before_provider_reads(self):
        """A changed peeled local tag invalidates even a byte-perfect downloaded proof."""
        fixture_support.git(self.repository, "tag", "-f", "v1.1.69", self.revision)
        with self.assertRaisesRegex(ValueError, "shipped tag identity"):
            self.prepare()
        self.assertFalse(self.prepared.exists())
        self.assertEqual(self.api.writes, [])

    def test_newer_tooling_commit_uses_promoted_source_and_rejects_policy_drift(self):
        """A newer checkout can read the certified SHA, but a changed policy cannot promote it."""
        (self.repository / "README.md").write_text("new tooling docs\n")
        fixture_support.commit(self.repository, "newer tooling")
        with patch.dict(os.environ, {"DISCORDKIT_VCS_REVISION":
                                     fixture_support.git(self.repository, "rev-parse", "HEAD")}):
            self.assertEqual(teamcity_release.TeamCityCertification().promoted(
                self.repository, PREPARE_CONFIG)["head_sha"], self.revision)
        policy = self.repository / "Tools/DiscordKitTools/release-policy.json"
        policy.write_text('{"fixture":"changed policy"}\n')
        fixture_support.commit(self.repository, "policy change")
        with patch.dict(os.environ, {"DISCORDKIT_VCS_REVISION":
                                     fixture_support.git(self.repository, "rev-parse", "HEAD")}), \
                self.assertRaisesRegex(ValueError, "approved release policy"):
            teamcity_release.TeamCityCertification().promoted(self.repository, PREPARE_CONFIG)


class TeamCityPublicationTests(unittest.TestCase):
    def setUp(self):
        """Stage isolated fixtures for the version derived from the promoted build."""
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.output = Path(temporary.name)
        self.api = InMemoryGitHub()
        self.evidence = {"provider": "teamcity", "id": BUILD_ID, "number": BUILD_NUMBER,
                         "buildTypeId": teamcity_release.CERTIFICATION_ID, "vcsRootId": VCS_ROOT,
                         "branch": "main", "html_url": f"https://ci.aurum-studios.com/build/{BUILD_ID}",
                         "head_sha": REVISION, "coverageSHA256": hashlib.sha256(coverage()).hexdigest(),
                         "apiCompatibility": copy.deepcopy(FAKE_PROOF)}
        self.assets = tuple(self.output / f"DiscordKit-{BASE_VERSION}-build.{BUILD_NUMBER}-source{suffix}"
                            for suffix in (".tar.gz", ".tar.gz.sha256", ".json"))
        for asset in self.assets:
            asset.write_text(asset.name)
        archive_check = patch("package_release.archive_git_tree",
                              return_value=hashlib.sha256(self.assets[0].read_bytes()).hexdigest())
        archive_check.start()
        self.addCleanup(archive_check.stop)

    def publish(self):
        github_release.publish_teamcity_release(self.api, VERSION, REVISION, self.assets, self.evidence)

    def test_draft_is_published_only_after_all_three_assets_have_verified(self):
        """Read back the metadata-bearing tag and the exact three asset names before publishing."""
        self.publish()
        self.assertFalse(self.api.draft["draft"])
        self.assertEqual(self.api.tag["object"]["sha"], REVISION)
        self.assertEqual(self.api.tag["ref"], f"refs/tags/{TAG}")
        self.assertEqual(self.api.draft["tag_name"], TAG)
        self.assertEqual(self.api.draft["name"], f"DiscordKit {VERSION}")
        self.assertEqual(self.api.writes, [("git/refs", None), ("releases", None),
                         *[(f"asset:{RELEASE_ID}:{asset.name}", None) for asset in self.assets],
                         (f"releases/{RELEASE_ID}", "PATCH")])

    def test_conflict_or_interrupted_upload_never_replaces_tag_or_release(self):
        self.api.upload_state = "starter"
        with self.assertRaisesRegex(ValueError, "complete a release asset"):
            self.publish()
        previous_writes = list(self.api.writes)
        self.assertTrue(self.api.draft["draft"])
        with self.assertRaisesRegex(ValueError, "already exists"):
            self.publish()
        self.assertEqual(self.api.writes, previous_writes)

    def test_foreign_upload_location_is_never_contacted(self):
        self.api.upload_host = "https://example.invalid"
        with self.assertRaisesRegex(ValueError, "unexpected release asset upload endpoint"):
            self.publish()
        self.assertEqual(self.api.writes, [("git/refs", None), ("releases", None)])

    def test_rewritten_default_branch_leaves_prepared_assets_in_draft(self):
        self.api.main_status = "diverged"
        with self.assertRaisesRegex(ValueError, "no longer on GitHub's default branch"):
            self.publish()
        self.assertTrue(self.api.draft["draft"])
        self.assertNotIn((f"releases/{RELEASE_ID}", "PATCH"), self.api.writes)

    def test_preparation_can_read_public_github_repository_without_a_token(self):
        """Allow public metadata reads during preparation and require a token for publishing."""
        with patch.dict(os.environ, {"GITHUB_REPOSITORY": REPOSITORY}, clear=True):
            client = github_release.GitHubAPI(teamcity=True, allow_anonymous=True)
            with patch.object(client, "open", return_value=io.StringIO("{}")) as request:
                client.request("")
                self.assertIsNone(request.call_args.args[0].get_header("Authorization"))
            with self.assertRaisesRegex(ValueError, "build-scoped GitHub release credential"):
                github_release.GitHubAPI(teamcity=True)

    def test_teamcity_publication_uses_the_build_token_for_all_writes(self):
        """Reject legacy-only credentials and ignore them when a build token is present."""
        with patch.dict(os.environ, {"GITHUB_REPOSITORY": REPOSITORY,
                                     "RELEASE_TOKEN": "legacy-token"}, clear=True):
            with self.assertRaisesRegex(ValueError, "build-scoped GitHub release credential"):
                github_release.GitHubAPI(teamcity=True)
            with patch.dict(os.environ, {"GH_TOKEN": "build-token"}):
                client = github_release.GitHubAPI(teamcity=True)
                responses = [io.StringIO("{}"), io.StringIO("{}")]
                with patch.object(client, "open", side_effect=responses) as request:
                    client.request("git/refs", {"sha": REVISION})
                    client.upload(RELEASE_ID, self.assets[0], "application/gzip")
        self.assertEqual(
            [call.args[0].get_header("Authorization") for call in request.call_args_list],
            ["Bearer build-token", "Bearer build-token"],
        )

    def test_prepare_packages_revision_and_number_from_promoted_certification(self):
        """Use only the promoted dependency to choose the source commit and version suffix."""
        teamcity = Mock(branch="main")
        teamcity.promoted.return_value = self.evidence
        teamcity.current_build_id.return_value = "37"
        with patch.object(github_release, "require_commit") as require_commit, \
                patch("package_release.package_release", return_value=self.assets) as package:
            self.assertEqual(github_release.prepare(self.output, self.output, f"v{BASE_VERSION}",
                                                   self.api, teamcity), self.assets)
        teamcity.promoted.assert_called_once_with(self.output, PREPARE_CONFIG)
        require_commit.assert_called_once_with(self.output, REVISION)
        package.assert_called_once_with(self.output, self.output, VERSION, REVISION, self.evidence,
                                        prepare_build_id="37")
        self.assertEqual(self.api.writes, [])

    def test_wrong_base_rejected_before_packaging(self):
        """A certified 2.0.0 decision must refuse a different stable input before archive work."""
        teamcity = Mock(branch="main")
        teamcity.promoted.return_value = copy.deepcopy(self.evidence)
        teamcity.promoted.return_value["apiCompatibility"]["decision"]["stableBase"] = "2.0.0"
        with patch.object(github_release, "require_commit"), \
                patch.object(github_release, "require_github_default_branch"), \
                patch.object(github_release, "require_unused_version"), \
                patch("package_release.package_release", return_value=self.assets) as package:
            with self.assertRaises(ValueError):
                github_release.prepare(self.output, self.output, "1.2.0", self.api, teamcity)
        self.assertEqual((package.call_count, len(self.api.writes)), (0, 0))

    def test_wrong_commit_rejected_before_tag(self):
        """A promoted revision differing from the sealed API decision cannot reach tag creation."""
        teamcity = Mock(branch="main")
        teamcity.promoted.return_value = copy.deepcopy(self.evidence)
        teamcity.promoted.return_value["apiCompatibility"]["decision"]["candidateCommit"] = OTHER_REVISION
        with patch.object(github_release, "require_commit"), \
                patch.object(github_release, "require_github_default_branch"), \
                patch.object(github_release, "verify_assets",
                             return_value=(self.assets, teamcity.promoted.return_value)), \
                patch.object(github_release, "publish_teamcity_release") as publish:
            with self.assertRaises(ValueError):
                github_release.publish(self.output, self.output, BASE_VERSION, self.api, teamcity)
        self.assertEqual((publish.call_count, len(self.api.writes)), (0, 0))

    def write_manifest(self):
        """Seal the staged archive with the selected certification and its checksum."""
        archive, checksum, manifest = self.assets
        digest = hashlib.sha256(archive.read_bytes()).hexdigest()
        checksum.write_text(f"{digest}  {archive.name}\n")
        metadata = {"schemaVersion": 2, "format": "swiftpm-source", "version": VERSION, "tag": TAG,
                    "revision": REVISION, "archive": archive.name, "sha256": digest,
                    "ciRun": self.evidence, "prepareBuildId": "37"}
        manifest.write_text(json.dumps(metadata))

    def test_no_publication_occurs_if_promoted_certification_has_changed(self):
        """Reject an altered receipt or a different selected run even when the version matches."""
        self.write_manifest()
        alternatives = ({"coverageSHA256": "e" * 64}, {"id": BUILD_ID - 1})
        for changes in alternatives:
            with self.subTest(changes=changes), patch.object(github_release, "require_commit"):
                teamcity = Mock(branch="main")
                teamcity.promoted.return_value = {**self.evidence, **changes}
                teamcity.preparation_build_id.return_value = "37"
                with self.assertRaisesRegex(ValueError, "no longer valid"):
                    github_release.publish(self.output, self.output, BASE_VERSION, self.api, teamcity)
                teamcity.promoted.assert_called_once_with(self.output, PUBLISH_CONFIG)
                self.assertEqual(self.api.writes, [])

    def test_publish_accepts_sealed_release_with_same_promoted_certification(self):
        """Publish the sealed artifacts after confirming their current TeamCity provenance."""
        self.write_manifest()
        teamcity = Mock(branch="main")
        teamcity.promoted.return_value = self.evidence
        teamcity.preparation_build_id.return_value = "37"
        with patch.object(github_release, "require_commit"):
            github_release.publish(self.output, self.output, BASE_VERSION, self.api, teamcity)
        teamcity.promoted.assert_called_once_with(self.output, PUBLISH_CONFIG)
        teamcity.download_prepared_assets.assert_called_once_with(self.assets)
        self.assertFalse(self.api.draft["draft"])
        self.assertEqual(self.api.draft["tag_name"], TAG)

    def test_publish_stops_before_github_writes_when_the_selected_download_fails(self):
        """Refuse to publish existing local files after a failed preparation transfer."""
        self.write_manifest()
        teamcity = Mock(branch="main")
        teamcity.promoted.return_value = self.evidence
        teamcity.preparation_build_id.return_value = "37"
        teamcity.download_prepared_assets.side_effect = RuntimeError("selected preparation asset missing")
        with (patch.object(github_release, "require_commit"),
              self.assertRaisesRegex(RuntimeError, "selected preparation asset missing")):
            github_release.publish(self.output, self.output, BASE_VERSION, self.api, teamcity)
        self.assertEqual(self.api.writes, [])

    def test_manifest_with_teamcity_evidence_uses_version_two(self):
        """Preserve the version suffix in the release manifest and read sanitized asset names."""
        self.write_manifest()
        self.assertEqual(github_release.verify_assets(
            self.output, VERSION, REVISION, preparation_build_id="37"),
            (self.assets, self.evidence))


if __name__ == "__main__":
    unittest.main()
