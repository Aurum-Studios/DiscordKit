# copyright:begin
# File: Tools/ci/test_teamcity_native.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Exercise TeamCity compilation and SwiftPM restore boundaries."""

import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import teamcity_native


class TeamCityNativeTests(unittest.TestCase):
    def test_shipped_baseline_is_required(self):
        """The root lane follows the reviewed stable base and retains the historical API checks."""
        with tempfile.TemporaryDirectory() as directory:
            repository = Path(directory)
            line = repository / "Docs/Release/release-line.json"
            line.parent.mkdir(parents=True)
            for base in ("2.0.0", "2.1.0"):
                with self.subTest(base=base):
                    line.write_text(json.dumps({"candidate": {"stableBase": base}}))
                    version, baselines = teamcity_native.api_components(repository)["root"]
                    self.assertEqual(version, base)
                    self.assertIn("api-baseline-1.1.69.json", baselines)

    def test_shipped_producer_uses_one_elapsed_budget(self):
        """A late compiler stage cannot overrun the 150-minute producer job."""
        self.assertEqual(teamcity_native.producer_timeout(100, 70, now=20), 70)
        self.assertEqual(teamcity_native.producer_timeout(100, 70, now=80), 20)
        with self.assertRaises(TimeoutError):
            teamcity_native.producer_timeout(100, 70, now=100)

    def test_shipped_steps_use_joined_process_supervisor(self):
        """The previous-release compiler inherits one deadline and process-group receipt."""
        with patch.object(teamcity_native.time, "monotonic", return_value=20), \
                patch.object(teamcity_native.native_jobs, "execute_commands") as run:
            teamcity_native.run_previous_step(
                Path("evidence"), "graphs", ["swift", "package"], Path("export"), 100, 70)
        command = run.call_args.args[0][0]
        self.assertEqual((command.name, command.arguments, command.timeout, command.stage),
                         ("graphs", ("swift", "package"), 70, "previous-release"))
        self.assertEqual(run.call_args.kwargs["deadline"], 100)
        self.assertEqual(run.call_args.args[1:3], (Path("export"), Path("evidence/graphs")))

    def test_load_compile_budget_by_platform(self):
        """Give both Linux load builds 40 minutes while keeping macOS on shared defaults."""
        for target, timeout, budget in (("linux-x64", 2400, 4860), ("macos-arm64", None, None)):
            with (
                self.subTest(target=target),
                patch.object(teamcity_native.native_jobs, "compile_component") as compile_component,
            ):
                teamcity_native.build(Path("repo"), target, "load", 2, Path("output"), Path("evidence"))

                compile_component.assert_called_once()
                self.assertEqual(compile_component.call_args.kwargs["command_timeout"], timeout)
                self.assertEqual(compile_component.call_args.kwargs["compile_budget_seconds"], budget)

    def test_macos_core_cold_compile_budget_is_bounded_and_scoped(self):
        """Give the hosted macOS core build time while leaving neighboring lanes alone."""
        cases = (("macos-arm64", "root", 2400, 3600),
                 ("macos-arm64", "tooling", None, None),
                 ("linux-x64", "root", 2400, 2460))
        for target, component, timeout, budget in cases:
            with (
                self.subTest(target=target, component=component),
                patch.object(teamcity_native.native_jobs, "compile_component") as compile_component,
            ):
                teamcity_native.build(Path("repo"), target, component, 1, Path("output"), Path("evidence"))
                self.assertEqual(compile_component.call_args.kwargs["command_timeout"], timeout)
                self.assertEqual(compile_component.call_args.kwargs["compile_budget_seconds"], budget)

    def test_cleanup_preserves_teamcity_state_and_other_graphs(self):
        """A later root suite may restore the same archive without losing staged inputs or reports."""
        with tempfile.TemporaryDirectory() as directory:
            repository = Path(directory)
            subprocess.run(["git", "init", "-q"], cwd=repository, check=True)
            paths = [
                ".build/arm64-apple-macosx/debug/previous-test",
                ".build/teamcity/in/root.tar.gz",
                ".build/teamcity/out/evidence/check/root-01/result.json",
                "Packages/DiscordDSLMacros/.build/debug/compiled",
                "source.swift",
            ]
            for relative in paths:
                path = repository / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(relative)
            subprocess.run(["git", "add", "source.swift"], cwd=repository, check=True)

            teamcity_native.clean_check_outputs(repository, "root-02")

            self.assertFalse((repository / paths[0]).exists())
            for relative in paths[1:]:
                self.assertEqual((repository / relative).read_text(), relative)
