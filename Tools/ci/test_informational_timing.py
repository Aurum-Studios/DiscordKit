# File: Tools/ci/test_informational_timing.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Exercise the informational job orchestration with deterministic child outcomes."""

from collections import Counter
from contextlib import redirect_stderr
import io
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import informational_timing as jobs
from timing_inventory import inventory


class InformationalTimingTests(unittest.TestCase):
    """Verify run status, phase ordering and durable evidence around substituted children."""

    def setUp(self):
        """Isolate the checkout and outputs, and substitute machine-dependent producers."""
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.repository = self.root / "repository"
        self.repository.mkdir()
        for fixture in {row.fixture for row in inventory() if row.fixture is not None}:
            path = self.repository / fixture
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((Path(__file__).resolve().parents[2] / fixture).read_bytes())
        self.output = self.root / "timing"
        self.platform_output = self.root / "platform"
        self.enterContext(patch.dict(os.environ))
        for name in ("DISCORDKIT_VCS_REVISION", "DISCORDKIT_CI_BUILD_ID", "DISCORDKIT_TIMING_CONFIGURATION"):
            os.environ.pop(name, None)
        self.checkout = self.enterContext(patch.object(jobs, "verify_checkout", return_value="a" * 40))
        self.preflight = self.enterContext(patch.object(jobs, "preflight", side_effect=self._probe_platform))
        self.enterContext(patch.object(jobs.native_jobs, "bounded_jobs", return_value=2))
        self.enterContext(patch.object(jobs, "verify_builds"))
        self.enterContext(redirect_stderr(io.StringIO()))
        self.events = []
        self.build = self.enterContext(patch.object(jobs, "build", side_effect=self._build_product))
        self.measure = self.enterContext(patch.object(jobs, "measure", side_effect=self._measure_row))

    def _probe_platform(self, repository, output, platform_output, platform, cancellation):
        """Leave the closed preflight scope indexed by the actual runner."""
        (output / "preflight").mkdir()
        return {"platform": platform, "status": "passed", "buildCompatibility": {}}

    def _build_product(self, repository, directory, product, platform, workers, cancellation):
        """Return a unique receipt and log a simulated build before any measurement."""
        self.events.append(("build", product))
        directory.mkdir(parents=True, exist_ok=True)
        receipt = directory / "release.json"
        receipt.write_text("{}\n")
        return self.repository / product, receipt

    def _measure_row(self, repository, directory, row, executable, receipt, validator, cancellation):
        """Log selected rows and leave diagnostic bytes as an actual artifact input."""
        self.events.append(("measure", row.id))
        directory.mkdir(parents=True, exist_ok=True)
        (directory / "diagnostic.log").write_text(f"measured {row.id}\n")
        return [{"scenario": row.scenario or row.id, "profile": "smoke", "status": "completed",
                 "counts": {"offered": 1, "admitted": 1, "completed": 1, "deadlineMisses": 0,
                            "outcomes": {"success": 1, "failure": 0, "cancelled": 0, "timedOut": 0,
                                         "rejected": 0, "uncertain": 0}},
                 "throughputPerSecond": 1.0, "metrics": []}]

    def _run_job(self, profile="default"):
        """Use the ordinary native entry point with isolated report paths."""
        return jobs.run(self.repository, self.output, self.platform_output, "macos-arm64", profile)

    def _manifest(self):
        """Read the machine-readable run checkpoint from the published artifact path."""
        return json.loads((self.output / "manifest.json").read_text())

    def test_defaults_build_each_product_once_before_measuring(self):
        """Every planned default runs once and other profiles appear as skipped."""
        self.assertEqual(0, self._run_job())
        manifest = self._manifest()
        self.assertEqual("completed", manifest["status"])
        self.assertTrue((self.output / "summary.md").is_file())
        selected = [row for row in inventory() if row.profile == "default"]
        product_events = [name for kind, name in self.events if kind == "build"]
        self.assertEqual(Counter(set(row.product for row in selected) | {"validator"}), Counter(product_events))
        self.assertEqual([row.id for row in selected], [name for kind, name in self.events if kind == "measure"])
        self.assertEqual(["build"] * len(product_events) + ["measure"] * len(selected),
                         [kind for kind, _ in self.events])
        self.assertEqual(
            {row.id: "completed" if row.profile == "default" else "skipped" for row in inventory()},
            {row["id"]: row["status"] for row in manifest["rows"]},
        )

    def test_failed_build_keeps_selected_rows_blocked(self):
        """A bad release receipt fails the run before any participant can start."""
        self.build.side_effect = ValueError("invalid release receipt")
        self.assertEqual(1, self._run_job("stress"))
        self.measure.assert_not_called()
        manifest = self._manifest()
        self.assertEqual("failed", manifest["status"])
        row = next(row for row in manifest["rows"] if row["id"] == "instrumentation.stress")
        self.assertEqual("blocked", row["status"])
        self.assertTrue(row["reason"])
        self.assertTrue((self.output / "summary.md").is_file())

    def test_preflight_failure_persists_before_release_builds(self):
        """Even a probe failure produces a readable summary and starts no benchmark child."""
        def failed_probe(repository, output, platform_output, platform, cancellation):
            """Read the initial witness before simulating an agent-side probe error."""
            self.assertEqual("running", self._manifest()["status"])
            raise OSError("probe unavailable")

        self.preflight.side_effect = failed_probe
        self.assertEqual(1, self._run_job("integration"))
        self.build.assert_not_called()
        self.measure.assert_not_called()
        self.assertEqual("failed", self._manifest()["status"])
        self.assertIn("probe unavailable", (self.output / "summary.md").read_text())

    def test_failed_suite_retains_output_and_does_not_hide_other_completions(self):
        """A missing report preserves the faulty row while independent rows still run."""
        def fail_first(repository, directory, row, executable, receipt, validator, cancellation):
            """Write the row's diagnostic before withholding its required report."""
            results = self._measure_row(repository, directory, row, executable, receipt, validator, cancellation)
            if row.id == "instrumentation.disabled":
                raise ValueError("missing required report")
            return results

        self.measure.side_effect = fail_first
        self.assertEqual(1, self._run_job())
        manifest = self._manifest()
        self.assertEqual("failed", manifest["status"])
        statuses = {row["id"]: row for row in manifest["rows"]}
        failed = statuses["instrumentation.disabled"]
        self.assertEqual("failed", failed["status"])
        self.assertIn("missing required report", failed["reason"])
        self.assertEqual("completed", statuses["integration.smoke"]["status"])
        self.assertTrue(any(path.read_text() == "measured instrumentation.disabled\n"
                            for path in self.output.rglob("diagnostic.log")))

    def test_cancelled_suite_does_not_launch_following_rows(self):
        """Cancel from the first participant and preserve the remaining unstarted rows."""
        def cancel(repository, directory, row, executable, receipt, validator, cancellation):
            """Request cooperative cancellation before another suite can be admitted."""
            cancellation.request()
            raise ValueError("measurement cancelled")

        self.measure.side_effect = cancel
        self.assertEqual(130, self._run_job())
        self.measure.assert_called_once()
        manifest = self._manifest()
        self.assertEqual("cancelled", manifest["status"])
        logged = {row["id"]: row["status"] for row in manifest["rows"]}
        self.assertIn(logged["integration.smoke"], ("cancelled", "blocked"))

    def test_existing_output_is_preserved(self):
        """Repeated output paths cannot erase the manifest from an earlier build."""
        self.output.mkdir()
        old_report = self.output / "manifest.json"
        old_report.write_text("retained prior report\n")
        self.assertEqual(1, self._run_job("stress"))
        self.preflight.assert_not_called()
        self.assertEqual("retained prior report\n", old_report.read_text())


class CheckoutTests(unittest.TestCase):
    """Bind production preflight source checks to a real, isolated Git checkout."""

    def test_rejects_stale_ref_and_tracked_modification(self):
        """Only an exact revision with pristine tracked inputs can qualify."""
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(["git", "init", "--quiet", "--template=", str(root)], check=True)
            tracked = root / "fixture.txt"
            tracked.write_text("original\n")
            subprocess.run(["git", "add", "fixture.txt"], cwd=root, check=True)
            subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.com",
                            "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", "commit", "--quiet", "-m", "Tracked input"],
                           cwd=root, check=True)
            head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
            self.assertTrue(re.fullmatch(r"[a-f0-9]{40}", head))
            self.assertEqual(head, jobs.verify_checkout(root, head))
            with self.assertRaises(ValueError):
                jobs.verify_checkout(root, "0" * 40)
            tracked.write_text("changed\n")
            with self.assertRaises(ValueError):
                jobs.verify_checkout(root, head)


class MeasurementEvidenceTests(unittest.TestCase):
    """Guard the exact native envelope and the existing Swift validator's verdicts."""

    def setUp(self):
        """Keep all simulated process evidence on an owned temporary filesystem tree."""
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def _completed_process(self):
        """Model the real supervisor's fields for a clean exit and reaped owners."""
        return {
            "status": "completed", "exit_code": 0,
            "cleanup": {"owner_reaped": True, "unexpected_descendants": False,
                        "group_has_live_members_after_cleanup": False},
            "dropped_bytes": {"stdout": 0, "stderr": 0, "report_files": 0},
        }

    def test_report_receipts_reject_changed_and_duplicate_inputs(self):
        """Require exactly one digest receipt for every expected unmodified report."""
        first, second = self.root / "native-report.json", self.root / "benchmark-envelope.json"
        first.write_text("{}")
        second.write_text("{}")
        native, envelope = jobs.runner.artifact(first), jobs.runner.artifact(second)
        jobs.verify_report_receipts([native, envelope], (first, second))
        with self.assertRaisesRegex(ValueError, "receipt set"):
            jobs.verify_report_receipts([native, native], (first, second))
        second.write_text("{}\n")
        with self.assertRaisesRegex(ValueError, "changed after"):
            jobs.verify_report_receipts([native, envelope], (first, second))

    def test_native_validation_binds_profile_mode_and_schema(self):
        """Accept matching producer evidence and reject a substituted profile, mode or schema."""
        row = next(row for row in inventory() if row.id == "instrumentation.aggregate")

        def fake_process(arguments, directory, *args, **kwargs):
            """Write Swift-shaped common/native reports or the schema validator's verdict."""
            directory.mkdir(parents=True)
            if arguments[1] == "validate":
                (directory / "stdout.log").write_text(json.dumps({
                    "status": "completed", "valid": True, "numericalQualification": False, "metricPopulations": 1,
                }))
            else:
                (directory / "native-report.json").write_text(json.dumps({
                    "format": row.native_format, "schemaVersion": version, "common": common,
                }))
                (directory / "benchmark-envelope.json").write_text(json.dumps(common))
            return {**self._completed_process(), "reports": [
                jobs.runner.artifact(path) for path in kwargs.get("report_paths", [])
            ]}

        for profile, mode, version, failure in (
            ("smoke", "aggregate", 1, None),
            ("soak", "aggregate", 1, "native/common evidence"),
            ("smoke", "disabled", 1, "different mode"),
            ("smoke", "aggregate", True, "native/common evidence"),
        ):
            common = {
                "format": "DiscordBenchmarkReport", "schemaVersion": 1, "status": "completed",
                "identity": {"scenario": row.scenario, "profile": profile, "instrumentation": mode},
                "counts": {"offered": 1, "admitted": 1, "completed": 1, "deadlineMisses": 0,
                           "outcomes": {"success": 1, "failure": 0, "cancelled": 0, "timedOut": 0,
                                        "rejected": 0, "uncertain": 0}},
                "cleanup": {"completed": True, "remainingOwners": 0}, "throughputPerSecond": 42.0,
                "metrics": [{
                    "id": "instrumentation", "version": 1, "outcome": "success",
                    "distribution": {"observedCount": 1, "inRangeCount": 1, "underflowCount": 0, "overflowCount": 0,
                                     "droppedCount": 0, "counterOverflow": False},
                    "p50": {"interval": {"lowerBoundNanoseconds": 10, "upperBoundNanoseconds": 19}},
                    "p95": {"unavailable": {"_0": "insufficientTailData"}},
                    "p99": {"unavailable": {"_0": "insufficientTailData"}},
                    "maximum": {"interval": {"lowerBoundNanoseconds": 10, "upperBoundNanoseconds": 19}},
                }],
            }
            with self.subTest(profile=profile, mode=mode, version=version), \
                    patch.object(jobs.runner, "run_process", side_effect=fake_process) as process:
                directory = self.root / f"{profile}-{mode}-{version}"
                arguments = (self.root, directory, row, self.root / "binary", self.root / "validator",
                             jobs.JobCancellation(60))
                if failure is None:
                    evidence = jobs.native_measurement(*arguments)
                    self.assertEqual("completed", evidence["status"])
                    self.assertEqual(42.0, evidence["throughputPerSecond"])
                    self.assertEqual(common["metrics"][0]["p99"], evidence["metrics"][0]["p99"])
                    self.assertEqual(2, process.call_count)
                else:
                    with self.assertRaisesRegex(ValueError, failure):
                        jobs.native_measurement(*arguments)
                    process.assert_called_once()

    def test_legacy_validator_status_stays_unqualified(self):
        """The existing validator's legacy verdict preserves unavailable populations."""
        envelope = self.root / "legacy.json"
        legacy = "DiscordKitLoadTests.unversioned"
        envelope.write_text(json.dumps({
            "format": "DiscordBenchmarkReport", "schemaVersion": 1, "status": "unqualified",
            "adapter": legacy, "legacy": {"format": legacy}, "identity": {"scenario": "soak", "profile": "accounts-10000"},
            "metrics": [],
        }))

        def validate(arguments, directory, *args, **kwargs):
            """Return the existing Swift command's reporting-only legacy verdict."""
            self.assertEqual(["validate", str(envelope)], arguments[1:])
            directory.mkdir()
            (directory / "stdout.log").write_text(json.dumps({
                "status": "unqualified", "valid": True, "numericalQualification": False, "metricPopulations": 0,
            }))
            return self._completed_process()

        with patch.object(jobs.runner, "run_process", side_effect=validate):
            evidence = jobs.checked_measurement(
                self.root / "validation", envelope, self.root / "validator", jobs.JobCancellation(60), legacy=True,
            )
        self.assertEqual("unqualified", evidence["status"])
        self.assertIsNone(evidence["counts"])
        self.assertIsNone(evidence["throughputPerSecond"])
