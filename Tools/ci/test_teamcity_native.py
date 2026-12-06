# copyright:begin
# File: Tools/ci/test_teamcity_native.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Exercise TeamCity compilation and SwiftPM restore boundaries."""

from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import teamcity_native


class TeamCityNativeTests(unittest.TestCase):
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
