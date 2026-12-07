# File: Tools/ci/test_informational_timing.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Exercise the informational job orchestration with deterministic child outcomes."""

from collections import Counter
from contextlib import redirect_stderr, redirect_stdout
import io
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import informational_timing as jobs
from test_integration_timing_suites import fixture as integration_fixture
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
        for name in (*jobs.CI_VARIABLES.values(), jobs.STARTED_AT_ENV):
            os.environ.pop(name, None)
        self.checkout = self.enterContext(patch.object(jobs, "verify_checkout", return_value="a" * 40))
        self.preflight = self.enterContext(patch.object(jobs, "preflight", side_effect=self._probe_platform))
        self.enterContext(patch.object(jobs.native_jobs, "bounded_jobs", return_value=2))
        self.enterContext(patch.object(jobs, "verify_builds"))
        self.enterContext(redirect_stderr(io.StringIO()))
        self.events = []
        self.build = self.enterContext(patch.object(jobs, "build", side_effect=self._build_product))
        self.measure_wrapped_row = jobs.measure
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

    def _run_wrapped_row(self, identifier, run_process):
        """Run the actual selected wrapper with only its external children replaced."""
        row = next(row for row in inventory() if row.id == identifier)
        self.measure.side_effect = self.measure_wrapped_row
        with patch.object(jobs.timing_inventory, "inventory", return_value=(row,)), \
                patch.object(jobs.runner, "validate_receipt", return_value={}), \
                patch.object(jobs.runner, "environment", return_value={}), \
                patch.object(jobs.runner, "host_observation", return_value={}), \
                patch.object(jobs.runner, "run_process", side_effect=run_process), redirect_stdout(io.StringIO()):
            return self._run_job(row.profile)

    def _process_receipt(self, pid, status, *, live_group=False):
        """Return the wrapper-visible receipt fields for one spawned process."""
        return {
            "pid": pid, "status": status, "exit_code": 0 if status == "completed" else 1,
            "cleanup": {"owner_reaped": True, "unexpected_descendants": live_group,
                        "group_has_live_members_after_cleanup": live_group},
            "dropped_bytes": {"stdout": 0, "stderr": 0, "report_files": 0},
            "elapsed_ns": 9_000_000_000, "reports": [],
        }

    def _withheld_capture(self, identifier):
        """Confirm the upload exclusion and locate the retained private capture."""
        stage = f"suites/{identifier}"
        self.assertFalse((self.output / stage).exists())
        manifest = self._manifest()
        self.assertEqual("failed", manifest["status"])
        self.assertIn("cleanup_failed", manifest["reason"])
        disposition = manifest["withheldArtifacts"]
        self.assertEqual(stage, disposition["stage"])
        scratch = self.repository / ".build" / disposition["scratchDirectory"]
        return scratch / "timing" / stage / "capture"

    def test_later_unjoined_participant_overrides_earlier_closed_failure(self):
        """Run the paired authoring schedule and withhold it for the second child's cleanup failure."""
        receipts = [self._process_receipt(101, "process_failed"),
                    self._process_receipt(102, "cleanup_failed", live_group=True)]
        participant_directories = []

        def run_participant(command, directory, *_args, **_kwargs):
            """Mirror the supervisor's per-child receipt before returning to the shared runner."""
            result = receipts[len(participant_directories)]
            participant_directories.append(directory.name)
            directory.mkdir(parents=True)
            jobs.runner.atomic_json(directory / "process.json", result)
            return result

        self.assertEqual(1, self._run_wrapped_row("dsl.authoring", run_participant))
        self.assertEqual(2, len(participant_directories))
        self.assertTrue(participant_directories[0].startswith("00-"))
        self.assertTrue(participant_directories[1].startswith("01-"))
        raw = self._withheld_capture("dsl.authoring")
        processes = json.loads((raw / "orchestration.json").read_text())["processes"]
        self.assertEqual(["process_failed", "cleanup_failed"], [process["status"] for process in processes])
        later = json.loads((raw / participant_directories[1] / "process.json").read_text())
        self.assertTrue(later["cleanup"]["group_has_live_members_after_cleanup"])

    def _run_embedded_validator(self, receipt_state):
        """Produce a valid smoke measurement and then fail inside its embedded validator."""
        validator_directories = []

        def run_child(command, directory, *_args, **kwargs):
            """Write real wrapper inputs and simulate the validator's terminal cleanup evidence."""
            directory.mkdir(parents=True)
            if command[1] == "validate":
                validator_directories.append(directory.name)
                live_group = receipt_state == "unjoined"
                result = self._process_receipt(102, "cleanup_failed" if live_group else "process_failed",
                                               live_group=live_group)
                (directory / "stderr.log").write_text("schema validator failed\n")
                if receipt_state == "malformed":
                    (directory / "process.json").write_text('{"status":')
                elif receipt_state != "missing":
                    jobs.runner.atomic_json(directory / "process.json", result)
                return result

            _configuration, native = integration_fixture()
            seed = int(kwargs["env"]["DK_BENCHMARK_SEED"])
            native["configuration"]["seed"] = native["common"]["identity"]["seed"] = seed
            native_path, envelope_path = kwargs["report_paths"]
            jobs.runner.atomic_json(native_path, native)
            jobs.runner.atomic_json(envelope_path, native["common"])
            result = self._process_receipt(101, "completed")
            result["reports"] = [jobs.runner.artifact(path) for path in (native_path, envelope_path)]
            jobs.runner.atomic_json(directory / "process.json", result)
            return result

        self.assertEqual(1, self._run_wrapped_row("integration.smoke", run_child))
        self.assertEqual(["validation-00"], validator_directories)

    def test_embedded_unjoined_validator_withholds_the_whole_row(self):
        """An otherwise complete primary cannot admit a validator with live group members."""
        self._run_embedded_validator("unjoined")
        raw = self._withheld_capture("integration.smoke")
        summary = json.loads((raw / "integration-summary.json").read_text())
        self.assertEqual("shared schema validator failed", summary["failures"][0]["reason"])
        self.assertTrue((raw / "validation-00" / "process.json").is_file())

    def test_embedded_closed_validator_failure_remains_publishable(self):
        """Ordinary validator failure retains diagnostic evidence after known closure."""
        self._run_embedded_validator("closed")
        manifest = self._manifest()
        self.assertEqual("failed", manifest["status"])
        self.assertNotIn("withheldArtifacts", manifest)
        diagnostic = self.output / "suites/integration.smoke/capture/validation-00/stderr.log"
        self.assertEqual("schema validator failed\n", diagnostic.read_text())

    def test_embedded_validator_requires_readable_persisted_cleanup(self):
        """A started validator without a readable receipt cannot publish any row bytes."""
        for state in ("missing", "malformed"):
            with self.subTest(state=state):
                self.output = self.root / f"timing-{state}"
                self.platform_output = self.root / f"platform-{state}"
                self._run_embedded_validator(state)
                raw = self._withheld_capture("integration.smoke")
                self.assertTrue((raw / "validation-00" / "stderr.log").is_file())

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

    def test_signal_during_final_verification_does_not_report_success(self):
        """SIGTERM during receipt hashing changes the terminal result despite complete rows."""
        def interrupt(_products):
            """Deliver the operating-system signal while the real job handler owns it."""
            os.kill(os.getpid(), signal.SIGTERM)

        with patch.object(jobs, "verify_builds", side_effect=interrupt):
            self.assertEqual(130, self._run_job())
        self.assertEqual("cancelled", self._manifest()["status"])
        self.assertEqual("reconcile", self._manifest()["stage"])
        self.assertIn("**cancelled**", (self.output / "summary.md").read_text())

    def test_deadline_during_final_verification_does_not_report_success(self):
        """A deadline crossing during rehashing must be present in the terminal ledger."""
        clock = [0]

        def expire(_products):
            """Advance the fake monotonic clock across the job's deadline."""
            clock[0] = jobs.JOB_SECONDS + 1

        with patch.object(jobs.time, "monotonic", side_effect=lambda: clock[0]), \
                patch.object(jobs, "verify_builds", side_effect=expire):
            self.assertEqual(1, self._run_job())
        self.assertEqual("timed_out", self._manifest()["status"])
        self.assertEqual("reconcile", self._manifest()["stage"])

    def test_expired_setup_is_reported_before_preflight(self):
        """Preserve terminal evidence when early setup used the full elapsed budget."""
        now = 1_800_000_000
        os.environ[jobs.STARTED_AT_ENV] = str(now - jobs.JOB_SECONDS - 1)
        with patch.object(jobs.time, "time", return_value=now):
            self.assertEqual(1, self._run_job())
        self.preflight.assert_not_called()
        self.assertEqual("timed_out", self._manifest()["status"])
        self.assertEqual(jobs.JOB_SECONDS + 1, self._manifest()["setupSeconds"])

    def test_teamcity_identity_requires_valid_setup_stamp(self):
        """Reject a missing, malformed or future agent launch stamp before admitting work."""
        now = 1_800_000_000
        with patch.object(jobs.time, "time", return_value=now):
            for stamp in (None, "agent", "0", str(now + 1), "9" * 32):
                with self.subTest(stamp=stamp), patch.dict(os.environ):
                    if stamp is not None:
                        os.environ[jobs.STARTED_AT_ENV] = stamp
                    with self.assertRaisesRegex(ValueError, jobs.STARTED_AT_ENV):
                        jobs.apply_setup_budget({"buildId": "17"}, jobs.JobCancellation(jobs.JOB_SECONDS))
            os.environ[jobs.STARTED_AT_ENV] = str(now - 120)
            cancellation = jobs.JobCancellation(jobs.JOB_SECONDS)
            initial = cancellation.deadline
            ledger = {"buildId": "17"}
            jobs.apply_setup_budget(ledger, cancellation)
            self.assertEqual(initial - 120, cancellation.deadline)
            self.assertEqual(120, ledger["setupSeconds"])

    def test_unjoined_measurement_evidence_never_enters_the_upload_root(self):
        """Keep unsafe raw data private and publish the failure plus earlier evidence."""
        def fail_after_writing(repository, directory, row, executable, receipt, validator, cancellation):
            """Stage excess raw bytes and simulate a supervisor without a join receipt."""
            (directory / "raw.bin").write_bytes(b"x" * 2048)
            raise jobs.ProcessFailure(row.id, "cleanup_failed")

        self.measure.side_effect = fail_after_writing
        with patch.object(jobs, "MAX_ARTIFACT_BYTES", 1024):
            self.assertEqual(1, self._run_job())
        manifest = self._manifest()
        self.assertEqual("failed", manifest["status"])
        disposition = manifest["withheldArtifacts"]
        self.assertEqual("suites/instrumentation.disabled", disposition["stage"])
        self.assertFalse((self.output / disposition["stage"]).exists())
        raw = self.repository / ".build" / disposition["scratchDirectory"] / "timing" / disposition["stage"]
        self.assertEqual(2048, (raw / "raw.bin").stat().st_size)
        self.assertTrue((self.output / "builds" / "validator" / "release.json").is_file())
        self.assertIn("cleanup_failed", manifest["reason"])
        self.assertIn("**failed**", (self.output / "summary.md").read_text())

    def test_closed_oversized_stage_is_discarded(self):
        """A closed stage that exceeds its artifact budget leaves no raw scratch or upload."""
        def oversized(repository, directory, row, executable, receipt, validator, cancellation):
            """Model a completed stage with more raw output than the retention limit."""
            results = self._measure_row(repository, directory, row, executable, receipt, validator, cancellation)
            (directory / "raw.bin").write_bytes(b"x" * 2048)
            return results

        self.measure.side_effect = oversized
        with patch.object(jobs, "MAX_ARTIFACT_BYTES", 1024):
            self.assertEqual(1, self._run_job())
        manifest = self._manifest()
        self.assertIn("exceed the aggregate", manifest["reason"])
        self.assertNotIn("withheldArtifacts", manifest)
        self.assertFalse((self.output / "suites" / "instrumentation.disabled").exists())
        self.assertEqual([], list((self.repository / ".build").glob("timing-work-*")))

    def test_unjoined_preflight_never_publishes_raw_evidence(self):
        """Withhold the entire unchecked platform scope while preserving terminal status."""
        def failed_probe(repository, output, platform_output, platform, cancellation):
            """Write both preflight scopes privately and simulate unconfirmed cleanup."""
            platform_output.mkdir()
            (platform_output / "probe.json").write_text("{}")
            (output / "preflight").mkdir()
            raise jobs.ProcessFailure("platform check", "cleanup_failed")

        self.preflight.side_effect = failed_probe
        self.assertEqual(1, self._run_job())
        self.build.assert_not_called()
        manifest = self._manifest()
        self.assertEqual("preflight", manifest["withheldArtifacts"]["stage"])
        self.assertFalse(self.platform_output.exists())
        self.assertFalse((self.output / "preflight").exists())

    def test_unjoined_build_never_publishes_raw_evidence(self):
        """Do not publish a compiler subtree when its teardown could not be verified."""
        def failed_build(repository, directory, product, platform, workers, cancellation):
            """Create an unclosed synthetic compiler output tree."""
            directory.mkdir(parents=True)
            (directory / "build.log").write_text("partial")
            raise jobs.ProcessFailure(product, "cleanup_failed")

        self.build.side_effect = failed_build
        self.assertEqual(1, self._run_job())
        self.measure.assert_not_called()
        self.assertEqual("builds/validator", self._manifest()["withheldArtifacts"]["stage"])
        self.assertFalse((self.output / "builds" / "validator").exists())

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

    def test_rejects_stale_ref_and_dirty_source(self):
        """Require a clean assigned revision and allow ignored private build output."""
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            subprocess.run(["git", "init", "--quiet", "--template=", str(root)], check=True)
            tracked = root / "fixture.txt"
            tracked.write_text("original\n")
            (root / ".gitignore").write_text("/.build/\n")
            subprocess.run(["git", "add", "fixture.txt", ".gitignore"], cwd=root, check=True)
            subprocess.run(["git", "-c", "user.name=Fixture", "-c", "user.email=fixture@example.com",
                            "-c", "commit.gpgsign=false", "-c", "core.hooksPath=/dev/null", "commit", "--quiet", "-m", "Tracked input"],
                           cwd=root, check=True)
            head = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()
            self.assertTrue(re.fullmatch(r"[a-f0-9]{40}", head))
            (root / ".build").mkdir()
            (root / ".build" / "receipt.json").write_text("{}")
            self.assertEqual(head, jobs.verify_checkout(root, head))
            with self.assertRaises(ValueError):
                jobs.verify_checkout(root, "0" * 40)
            untracked = root / "Extra.swift"
            untracked.write_text("let extra = 1\n")
            with self.assertRaises(ValueError):
                jobs.verify_checkout(root, head)
            untracked.unlink()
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
            "status": "completed", "pid": 101, "exit_code": 0,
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
                "identity": {"scenario": row.scenario, "profile": profile, "instrumentation": mode,
                             "seed": 1, "concurrency": 2, "requestedWarmupNanoseconds": 1_000_000_000,
                             "inputSizes": {"durationCapSeconds": 3, "iterationsPerWorkerCap": 128,
                                            "warmupIterationsPerWorkerCap": 16}},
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

    def test_native_gateway_identity_rejects_substituted_seed_cohort_or_count(self):
        """A coherent report still fails when the sealed request dimensions differ."""
        row = next(row for row in inventory() if row.id == "gateway.burst")
        identity = {"seed": 1, "concurrency": 2, "requestedWarmupNanoseconds": 1_000_000_000,
                    "inputSizes": {"durationCapSeconds": 3, "requests": 16, "warmupRequests": 2,
                                   "configuredConcurrency": 2}}
        jobs.verify_native_workload(row, {}, identity)
        for overridden in ({"seed": 99}, {"concurrency": 7}, {"inputSizes": None},
                           {"inputSizes": {**identity["inputSizes"], "requests": 99}},
                           {"inputSizes": {**identity["inputSizes"], "configuredConcurrency": 7}}):
            with self.subTest(overridden=overridden), self.assertRaisesRegex(ValueError, "workload dimensions"):
                jobs.verify_native_workload(row, {}, {**identity, **overridden})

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
