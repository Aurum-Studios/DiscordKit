# File: Tools/ci/test_timing_report.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Exercise timing report projection, bounded artifacts and partial checkpoints."""

from copy import deepcopy
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import timing_report


def common_report():
    """Build a schema-one projection fixture with expected rejection and censored latency."""
    unavailable = {"unavailable": {"_0": "insufficientTailData"}}
    return {
        "format": "DiscordBenchmarkReport", "schemaVersion": 1, "status": "completed",
        "adapter": "scripted-json-websocket",
        "identity": {"scenario": "gateway.burst", "profile": "smoke", "seed": 1, "concurrency": 2,
                     "measuredNanoseconds": 10_000},
        "counts": {"offered": 4, "admitted": 3, "completed": 4, "deadlineMisses": 0,
                   "outcomes": {"success": 3, "failure": 0, "cancelled": 0, "timedOut": 0,
                                "rejected": 1, "uncertain": 0}},
        "cleanup": {"completed": True, "remainingOwners": 0}, "throughputPerSecond": 0.0,
        "metrics": [{
            "id": "gateway.dispatch", "version": 1, "outcome": "success",
            "distribution": {"observedCount": 3, "inRangeCount": 2, "underflowCount": 0, "overflowCount": 1,
                             "droppedCount": 0, "counterOverflow": False},
            "p50": {"interval": {"lowerBoundNanoseconds": 10, "upperBoundNanoseconds": 19}},
            "p95": {"overflow": {"lowerExclusiveNanoseconds": 100}},
            "p99": unavailable, "maximum": {"overflow": {"lowerExclusiveNanoseconds": 100}},
        }],
    }


class TimingReportTests(unittest.TestCase):
    """Verify report boundaries without running a native executable."""

    def test_completed_ledger_preserves_counts_and_original_estimates(self):
        """Expected rejections, zero throughput and sparse or censored estimates remain explicit."""
        report = common_report()
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "report.json"
            path.write_text(json.dumps(report), encoding="utf-8")
            projection = timing_report.validated_metrics(path)
        self.assertEqual(projection["counts"], report["counts"])
        self.assertEqual(projection["throughputPerSecond"], 0.0)
        self.assertEqual(projection["countUnit"], "dispatches")
        self.assertEqual(projection["throughputUnit"], "dispatches/second")
        self.assertEqual(projection["measuredNanoseconds"], 10_000)
        population = projection["metrics"][0]
        for field in ("p50", "p95", "p99", "maximum"):
            self.assertEqual(population[field], report["metrics"][0][field])
        self.assertEqual(population["unit"], "nanoseconds")
        self.assertEqual(population["observedCount"], 3)
        self.assertEqual(population["overflowCount"], 1)

    def test_batched_adapters_distinguish_counts_from_call_rate(self):
        """Keep the native batch population and individual call rate in both artifacts."""
        cases = (
            ("DiscordFoundationBenchmarks.v1", "json.parse.1024.depth1.ascii", "pure.batch"),
            ("DiscordMediaBenchmarks.v1", "rtp.packetize.roundtrip", "media.batch"),
        )
        with tempfile.TemporaryDirectory() as temporary:
            output = Path(temporary)
            path = output / "report.json"
            for adapter, scenario, metric in cases:
                with self.subTest(adapter=adapter):
                    report = common_report()
                    report.update(adapter=adapter, throughputPerSecond=12.5)
                    report["identity"]["scenario"] = scenario
                    report["metrics"][0]["id"] = metric
                    path.write_text(json.dumps(report), encoding="utf-8")
                    projection = timing_report.validated_metrics(path)
                    self.assertEqual(projection["countUnit"], "batches")
                    self.assertEqual(projection["throughputUnit"], "calls/second")
                    timing_report.checkpoint(output, {
                        "status": "completed", "platform": "linux-x64", "profile": "default",
                        "rows": [{"id": scenario, "suite": "batch", "status": "completed",
                                  "measurements": [projection]}],
                    })
                    summary = (output / "summary.md").read_text(encoding="utf-8")
                    self.assertIn("Population unit batches", summary)
                    self.assertIn("throughput 12.5 calls/second", summary)
                    self.assertNotIn("batches/second", summary)
                    measurement = json.loads((output / "manifest.json").read_text())["rows"][0]["measurements"][0]
                    self.assertEqual(measurement["countUnit"], "batches")
                    self.assertEqual(measurement["throughputUnit"], "calls/second")

    def test_unknown_or_missing_rate_units_remain_unavailable(self):
        """Keep valid numeric evidence without assigning an unsupported population unit."""
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "report.json"
            report = common_report()
            report["adapter"] = "other-numeric-producer"
            path.write_text(json.dumps(report), encoding="utf-8")
            projection = timing_report.validated_metrics(path)
            self.assertIsNone(projection["countUnit"])
            self.assertEqual(projection["throughputPerSecond"], 0.0)
            self.assertIsNone(projection["throughputUnit"])
            report = common_report()
            del report["throughputPerSecond"]
            path.write_text(json.dumps(report), encoding="utf-8")
            projection = timing_report.validated_metrics(path)
            self.assertEqual(projection["countUnit"], "dispatches")
            self.assertIsNone(projection["throughputPerSecond"])
            self.assertIsNone(projection["throughputUnit"])

    def test_terminal_failure_or_missing_measurements_cannot_pass(self):
        """Reject failure, incomplete counts, dirty teardown, repeated populations and aggregate loss."""
        mutations = (
            lambda value: value.update(status="failed"),
            lambda value: value.update(schemaVersion=True),
            lambda value: value.update(counts=None),
            lambda value: value["counts"]["outcomes"].update(success=0),
            lambda value: value["cleanup"].update(remainingOwners=False),
            lambda value: value["cleanup"].update(remainingOwners=1),
            lambda value: value.update(metrics=[]),
            lambda value: value["metrics"].append(deepcopy(value["metrics"][0])),
            lambda value: value["metrics"][0]["distribution"].update(inRangeCount=1, droppedCount=1),
            lambda value: value["metrics"][0]["distribution"].update(counterOverflow=True),
        )
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "report.json"
            for mutation in mutations:
                with self.subTest(case=mutation.__code__.co_firstlineno):
                    report = common_report()
                    mutation(report)
                    path.write_text(json.dumps(report), encoding="utf-8")
                    with self.assertRaises(ValueError):
                        timing_report.validated_metrics(path)

    def test_legacy_evidence_must_be_explicitly_admitted(self):
        """Preserve allowed legacy absence and reject unknown or incomplete adapters."""
        report = common_report()
        report.update(status="unqualified", adapter="DiscordKitLoadTests.unversioned",
                      legacy={"format": "DiscordKitLoadTests.unversioned"}, counts=None, metrics=[])
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "report.json"
            path.write_text(json.dumps(report), encoding="utf-8")
            with self.assertRaises(ValueError):
                timing_report.validated_metrics(path)
            projection = timing_report.validated_metrics(path, allow_legacy=True)
            self.assertIsNone(projection["counts"])
            self.assertEqual(projection["metrics"], [])
            self.assertIsNone(projection["throughputPerSecond"])
            self.assertIsNone(projection["countUnit"])
            self.assertIsNone(projection["throughputUnit"])
            self.assertEqual(projection["legacyFormat"], "DiscordKitLoadTests.unversioned")
            report["status"] = "interrupted"
            path.write_text(json.dumps(report), encoding="utf-8")
            with self.assertRaises(ValueError):
                timing_report.validated_metrics(path, allow_legacy=True)

    def test_reading_report_validates_size_and_json(self):
        """Missing, oversized and malformed output cannot produce a timing observation."""
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "report.json"
            with self.assertRaises(FileNotFoundError):
                timing_report.validated_metrics(path)
            path.write_text("{not JSON", encoding="utf-8")
            with self.assertRaises(ValueError):
                timing_report.validated_metrics(path)
            path.write_text(json.dumps(common_report()), encoding="utf-8")
            with mock.patch.object(timing_report.runner, "MAX_REPORT_BYTES", 10):
                with self.assertRaisesRegex(ValueError, "report ceiling"):
                    timing_report.validated_metrics(path)

    def test_artifact_index_is_relative_sorted_and_bounded(self):
        """Fingerprint all bytes, then reject excessive trees, escaped paths and symlinks."""
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            directory = root / "suites" / "gateway"
            directory.mkdir(parents=True)
            (directory / "z.log").write_bytes(b"attempt")
            (directory / "a.json").write_bytes(b"{}")
            self.assertEqual(timing_report.collect_artifacts(root, directory), [
                {"path": "suites/gateway/a.json", "bytes": 2, "sha256": hashlib.sha256(b"{}").hexdigest()},
                {"path": "suites/gateway/z.log", "bytes": 7, "sha256": hashlib.sha256(b"attempt").hexdigest()},
            ])
            with mock.patch.object(timing_report, "MAX_ARTIFACT_ENTRIES", 1):
                with self.assertRaisesRegex(ValueError, "entry ceiling"):
                    timing_report.collect_artifacts(root, directory)
            with mock.patch.object(timing_report, "MAX_ARTIFACT_TREE_BYTES", 8):
                with self.assertRaisesRegex(ValueError, "byte"):
                    timing_report.collect_artifacts(root, directory)
            with self.assertRaises(ValueError):
                timing_report.collect_artifacts(directory, root / "outside")
            (directory / "symlink").symlink_to(root / "outside")
            with self.assertRaisesRegex(ValueError, "regular files"):
                timing_report.collect_artifacts(root, directory)
            (root / "alias").symlink_to(directory, target_is_directory=True)
            with self.assertRaisesRegex(ValueError, "real output subtree"):
                timing_report.collect_artifacts(root, root / "alias")

    def test_partial_checkpoint_has_stable_links_and_no_green_summary(self):
        """Retain blocked and failed rows, safely link raw artifacts and update finished outcomes."""
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            output = root / "timing"
            output.mkdir()
            ledger = {"schemaVersion": 1, "status": "running", "phase": "preflight", "platform": "linux-x64",
                      "profile": "default", "rows": [
                          {"id": "gateway", "suite": "gateway", "status": "pending"},
                          {"id": "integration", "suite": "integration", "status": "pending"},
                      ]}
            timing_report.checkpoint(output, ledger)
            self.assertEqual(json.loads((output / "manifest.json").read_text()), ledger)
            summary = (output / "summary.md").read_text()
            self.assertIn("**running**", summary)
            self.assertNotIn("../platform/probe.json", summary)

            platform = root / "native platform"
            platform.mkdir()
            (platform / "probe.json").write_text("{}", encoding="utf-8")
            result = output / "suites" / "gateway" / "common (report).json"
            result.parent.mkdir(parents=True)
            result.write_text(json.dumps(common_report()), encoding="utf-8")
            ledger.update(status="failed", phase="measurements", platformEvidence="../native platform/probe.json")
            ledger["rows"][0].update(status="completed", artifacts=timing_report.collect_artifacts(output, result.parent),
                                     measurements=[timing_report.validated_metrics(result)])
            ledger["rows"][1].update(status="blocked", reason="setup <failed>\n| malformed")
            timing_report.checkpoint(output, ledger)
            self.assertEqual(json.loads((output / "manifest.json").read_text()), ledger)
            summary = (output / "summary.md").read_text()
            self.assertIn("**failed**", summary)
            self.assertIn("blocked | setup &lt;failed&gt; \\| malformed", summary)
            self.assertIn("suites/gateway/common%20%28report%29.json", summary)
            self.assertIn("../native%20platform/probe.json", summary)
            self.assertIn("rejected 1", summary)
            self.assertIn("Population unit dispatches", summary)
            self.assertIn("throughput 0.0 dispatches/second", summary)
            self.assertIn("&gt;100 (censored)", summary)
            self.assertIn("unavailable (insufficientTailData)", summary)
            self.assertNotIn("pending", summary)
            self.assertFalse((output / "manifest.json.partial").exists())
            self.assertFalse((output / "summary.md.partial").exists())
