# copyright:begin
# File: Tools/ci/test_teamcity_gate.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Exercise TeamCity's candidate receipt and documentation artifact boundary."""

import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import release_compatibility_test_support as fixture_support
import teamcity_gate as gate
import teamcity_release


class TeamCityGateTests(unittest.TestCase):
    def setUp(self):
        """Create a disposable tagged candidate and four same-chain receipts."""
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.repo = Path(directory.name)
        self.fixture = fixture_support.candidate_repository(self.repo)
        self.revision = self.fixture["revision"]
        self.state = self.repo / gate.STATE
        self.artifact = self.state / "out/certification.json"
        self.expected = ["LinuxQualify=10", "MacQualify=11",
                         "MacBuildPrevious=13", "MacTestRoot01=14"]
        for name, build in [("LinuxQualify", "10"), ("MacQualify", "11"),
                            ("MacBuildPrevious", "13"), ("MacTestRoot01", "14")]:
            with patch.dict(os.environ, self.identity(build)):
                gate.record(self.repo, name)
        incoming = self.state / "in"
        incoming.mkdir(parents=True)
        (self.state / "out/receipts").rename(incoming / "receipts")
        (incoming / "DiscordKitLibrary.doccarchive.tar.gz").write_bytes(b"DocC artifact")
        fixture_support.stage_proof(self.repo, incoming, self.fixture)

    def git(self, *args):
        """Execute a Git operation in the isolated test checkout."""
        return subprocess.check_output(["git", *args], cwd=self.repo)

    def identity(self, build):
        """Represent the TeamCity parameters assigned to an individual test job."""
        return {"DISCORDKIT_VCS_REVISION": self.revision, "DISCORDKIT_CI_BUILD_ID": build}

    def test_certifies_complete_exact_candidate(self):
        """Emit a DocC archive digest and exact stage build IDs for the certified SHA."""
        with patch.dict(os.environ, self.identity("12")):
            gate.certify(self.repo, self.expected)
        receipt = json.loads(self.artifact.read_text())
        self.assertEqual((receipt["schemaVersion"], receipt["status"], receipt["buildId"]),
                         (2, "passed", "12"))
        self.assertEqual(receipt["revision"], self.revision)
        self.assertEqual(receipt["documentationArchiveSHA256"],
                         hashlib.sha256(b"DocC artifact").hexdigest())
        self.assertEqual(receipt["prerequisites"], dict(entry.split("=") for entry in self.expected))
        self.assertEqual(receipt["apiCompatibility"]["status"], "passed")
        self.assertEqual(receipt["apiCompatibility"]["decision"]["candidateCommit"], self.revision)
        self.assertTrue((self.state / "out/api-compatibility/api-compatibility.json").is_file())
        self.assertTrue((self.state / "out/previous-release/producer.json").is_file())

    def stage_wsl_certification(self, stage, status):
        """Run the bridge's real Bash transfer in isolation, without WSL setup or a hosted job."""
        bridge = Path(__file__).with_name("teamcity_wsl.sh").read_text()
        # The fixture supplies the checked-out tree and the completed job's exit code.
        setup = bridge[:bridge.index("build=$1")]
        transfer = bridge[bridge.index("teamcity=.build/teamcity\n"):]
        stage.mkdir()
        (stage / "build.sh").write_text(f"exit {status}\n")
        script = setup + 'build=Certification\nstage=$1\nbridge=$1/unused\n' + transfer
        return subprocess.run(["/bin/bash", "--noprofile", "--norc", "-c", script, "bridge", str(stage)],
                              cwd=self.repo, text=True, capture_output=True, timeout=10)

    @unittest.skipIf(os.name == "nt", "The WSL artifact bridge runs under Bash")
    def test_wsl_returns_the_exact_promotable_certification(self):
        """Transfer only the receipt and both verified bundles, then run the offline promotion consumer."""
        with patch.dict(os.environ, self.identity("12")):
            gate.certify(self.repo, self.expected)
        output = self.artifact.parent
        expected = {p.relative_to(output): p.read_bytes() for p in output.rglob("*") if p.is_file()}
        (output / "unrelated.log").write_text("not release evidence")
        (output / "pipeline").mkdir()
        (output / "pipeline/stale.log").write_text("not a pipeline job")
        stage = self.repo / "Windows staging"
        result = self.stage_wsl_certification(stage, 0)
        self.assertEqual(result.returncode, 0, result.stderr)
        staged = stage / "results"
        self.assertEqual({p.relative_to(staged): p.read_bytes() for p in staged.rglob("*") if p.is_file()},
                         expected)
        staged.rename(self.repo / teamcity_release.PROOF_ROOT)
        receipt = json.loads((self.repo / teamcity_release.CERTIFICATION_RECEIPT).read_text())
        self.assertEqual(teamcity_release.verify_promotion_evidence(self.repo, receipt, self.revision),
                         receipt["apiCompatibility"])

    @unittest.skipIf(os.name == "nt", "The WSL artifact bridge runs under Bash")
    def test_wsl_withholds_certification_on_job_or_bundle_failure(self):
        """A failed job or missing proof directory cannot return a success receipt to Windows."""
        with patch.dict(os.environ, self.identity("12")):
            gate.certify(self.repo, self.expected)
        failed = self.repo / "failed"
        self.assertEqual(self.stage_wsl_certification(failed, 23).returncode, 23)
        self.assertFalse((failed / "results").exists())
        for name in ("api-compatibility", "previous-release"):
            with self.subTest(bundle=name):
                bundle = self.artifact.parent / name
                saved = bundle.rename(self.repo / name)
                stage = self.repo / f"missing-{name}"
                try:
                    self.assertNotEqual(self.stage_wsl_certification(stage, 0).returncode, 0)
                    self.assertFalse((stage / "results/certification.json").exists())
                finally:
                    saved.rename(bundle)

    def test_rejects_missing_misidentified_or_duplicate_prerequisites(self):
        """Withhold certification if TeamCity selected a different or incomplete chain."""
        for expected in (["LinuxQualify=10"],
                         ["LinuxQualify=11", "MacQualify=10", "MacBuildPrevious=13", "MacTestRoot01=14"],
                         ["LinuxQualify=10", "MacQualify=10", "MacBuildPrevious=13", "MacTestRoot01=14"],
                         ["LinuxQualify=%unresolved%", *self.expected[1:]]):
            with self.subTest(expected=expected), patch.dict(os.environ, self.identity("12")):
                with self.assertRaises(ValueError):
                    gate.certify(self.repo, expected)
                self.assertFalse(self.artifact.exists())

    def test_rejects_corrupt_or_foreign_api_evidence(self):
        """A wrong TestCore build, absent graph or changed decision blocks certification."""
        incoming = self.state / "in"
        mutations = [
            ("missing", incoming / "api-compatibility/candidate.json", None),
            ("corrupt", incoming / "api-compatibility/comparison.json", "{}\n"),
            ("foreign", incoming / "previous-release/producer.json", "buildId"),
            ("chain", incoming / "previous-release/producer.json", "chainId"),
            ("platform", incoming / "previous-release/producer.json", "platform"),
            ("stale", incoming / "api-compatibility/identity.json", "candidateCommit"),
            ("cancelled", incoming / "receipts/MacTestRoot01.json", "status"),
            ("failed", incoming / "receipts/MacBuildPrevious.json", "failedStatus"),
            ("missing-receipt", incoming / "receipts/MacBuildPrevious.json", None),
            ("duplicate", incoming / "api-compatibility/comparison.json", "duplicate"),
        ]
        for name, path, replacement in mutations:
            with self.subTest(name=name):
                original = path.read_bytes()
                if replacement is None:
                    path.unlink()
                elif replacement in ("buildId", "chainId", "platform",
                                     "candidateCommit", "status", "failedStatus"):
                    value = json.loads(original)
                    field = "status" if replacement == "failedStatus" else replacement
                    value[field] = {
                        "buildId": "99", "chainId": "99",
                        "platform": {"architecture": "x86_64"},
                        "candidateCommit": "0" * 40, "status": "cancelled",
                        "failedStatus": "failed"}[replacement]
                    path.write_text(json.dumps(value))
                elif replacement == "duplicate":
                    path.write_text('{"status":"passed","status":"failed"}')
                else:
                    path.write_text(replacement)
                with patch.dict(os.environ, self.identity("12")), \
                        self.assertRaises((ValueError, OSError)):
                    gate.certify(self.repo, self.expected)
                self.assertFalse(self.artifact.exists())
                path.write_bytes(original)

    def test_rejects_modified_checkout(self):
        """Prevent a tracked mutation from acquiring a successful job receipt."""
        (self.repo / "Package.swift").write_text("// modified\n")
        with patch.dict(os.environ, self.identity("12")), self.assertRaisesRegex(ValueError, "checkout"):
            gate.record(self.repo, "CheckSource")
        self.assertFalse((self.state / "out/receipts/CheckSource.json").exists())
