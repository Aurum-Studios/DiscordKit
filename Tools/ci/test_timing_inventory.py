# File: Tools/ci/test_timing_inventory.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Verify the inventory provides portable, finite and distinct workload selections."""

from pathlib import Path
import re
import unittest

import native_jobs
from timing_inventory import PLATFORMS, PRODUCTS, PROFILES, inventory


class TimingInventoryTests(unittest.TestCase):
    """Check the inventory that binds planned workloads to release products and reports."""

    def test_defaults_cover_the_full_portable_inventory(self):
        """Each native host receives exactly the approved default rows in stable order."""
        expected = (
            "instrumentation.disabled", "instrumentation.aggregate", "instrumentation.scalarAggregate",
            "foundation.json", "dsl.authoring", "rest.cacheFresh", "transport.smallBody", "gateway.burst",
            "synthetic.directImmediate", "synthetic.dslImmediate", "cache.lookup", "client.construction",
            "oauth.storage", "media.rtp", "voice.lifecycleJoined", "integration.smoke",
        )
        self.assertEqual(("macos-arm64", "linux-x64"), PLATFORMS)
        for platform in PLATFORMS:
            with self.subTest(platform=platform):
                selected = tuple(row.id for row in inventory() if row.profile == "default" and platform in row.platforms)
                self.assertEqual(expected, selected)

    def test_existing_native_smoke_recipe_is_preserved(self):
        """Every inherited native smoke keeps its exact verified CLI dimensions."""
        rows = {row.id: row for row in inventory()}
        native_rows = {
            "timing": {
                "timing-smoke-disabled": "instrumentation.disabled",
                "timing-smoke-aggregate": "instrumentation.aggregate",
                "timing-smoke-scalarAggregate": "instrumentation.scalarAggregate",
            },
            "foundation": {"timing-smoke-json": "foundation.json"},
            "media": {"timing-smoke-rtp": "media.rtp"},
            "load": {"timing-smoke-rest": "rest.cacheFresh", "timing-smoke-loopback": "transport.smallBody"},
        }
        for component, mapping in native_rows.items():
            product = PRODUCTS[component][1]
            self.assertEqual(set(mapping), {command.name for command in native_jobs.timing_smoke_commands(component, 1)})
            for command in native_jobs.timing_smoke_commands(component, 1):
                with self.subTest(command=command.name):
                    start = command.arguments.index(product) + 1
                    end = command.arguments.index("--output", start)
                    self.assertEqual(command.arguments[start:end], rows[mapping[command.name]].arguments)

    def test_deep_profiles_have_a_single_purpose(self):
        """Stress, soak and integration keep their long workloads opt-in and distinct."""
        self.assertEqual(("default", "stress", "soak", "integration"), PROFILES)
        expected = [
            ("stress", "instrumentation.stress", "periodic", 60),
            ("soak", "cache.soak", "periodic", 600),
            ("integration", "integration.soak", "integration", 1800),
        ]
        self.assertEqual(expected, [(row.profile, row.id, row.kind, row.duration)
                                    for row in inventory() if row.profile != "default"])

    def test_rows_are_unique_and_all_paths_are_owned(self):
        """The runner can isolate outputs and use only committed product and fixture paths."""
        rows = inventory()
        self.assertEqual(len(rows), len({row.id for row in rows}))
        root = Path(__file__).resolve().parents[2]
        for row in rows:
            with self.subTest(row=row.id):
                self.assertTrue(re.fullmatch(r"[a-z0-9][A-Za-z0-9.]*", row.id))
                self.assertTrue(0 < row.duration <= 1800)
                self.assertTrue((root / PRODUCTS[row.product][0] / "Package.swift").is_file())
                self.assertNotIn("--output", row.arguments)
                self.assertNotIn("--common-report", row.arguments)
                if row.fixture is not None:
                    self.assertTrue((root / row.fixture).is_file())
                if row.kind == "native":
                    self.assertTrue(row.scenario)
                    self.assertTrue(row.native_format)
