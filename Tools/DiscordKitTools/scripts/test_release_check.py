# File: Tools/DiscordKitTools/scripts/test_release_check.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Exercise release boundary failures with deterministic isolated local repositories."""

import copy
import datetime as dt
import hashlib
import json
from pathlib import Path
import shlex
import shutil
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch

import release_check as audit


class ReleaseChecks(unittest.TestCase):
    """Check policy, evidence hashes, claim exclusions and future-date admission independently."""

    def setUp(self):
        """Create two owned modules, one Apple pin and minimal hash-bound release evidence."""
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        for name, text in {"A": "import B\nimport Foundation", "B": "import Foundation"}.items():
            path = self.root / "Sources" / name / f"{name}.swift"
            path.parent.mkdir(parents=True)
            path.write_text(text)
        self.manifest = {"targets": [
            {"name": "A", "type": "regular", "dependencies": [{"byName": ["B", None]}]},
            {"name": "B", "type": "regular", "dependencies": []},
        ], "products": [{"name": "A", "targets": ["A"]}, {"name": "B", "targets": ["B"]}], "dependencies": []}
        self.policy = {"schemaVersion": 1, "products": {"A": ["A"], "B": ["B"]}, "targets": {"A": ["B"], "B": []}, "systemImports": ["Foundation"], "externalPackages": {"swift-crypto": "https://github.com/apple/swift-crypto.git"}, "isolation": {"B": ["A"]}, "requiredCheckIDs": ["build", "live"], "protocols": {"REST": "10"}}
        self.resolved = {"pins": [{"identity": "swift-crypto", "kind": "remoteSourceControl", "location": "https://github.com/apple/swift-crypto.git", "state": {"revision": "a" * 40}}]}
        path = self.root / "evidence.txt"
        path.write_text("local build passed; no live qualification\n")
        self.evidence = {"path": "evidence.txt", "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        self.report = {"schemaVersion": 1, "releaseVersion": "0.14.0", "verifiedOn": "2026-10-18", "protocols": {"REST": "10"}, "checks": [
            {"id": "build", "status": "passed", "scope": "local compiler", "evidence": [self.evidence]},
            {"id": "live", "status": "unverified", "scope": "authorized Discord", "reason": "No approved account", "excludedClaims": ["live", "live-discord"]},
        ], "claims": [{"id": "local-build", "description": "local compiler only", "checkIDs": ["build"]}]}

    def graph(self):
        """Run the local graph audit for a test's current manifest/policy state."""
        return audit.validate_graph(self.root, self.manifest, self.policy, self.resolved)

    def test_valid_graph_and_scoped_imports(self):
        """Ordinary reviewed DAG/import/pin membership yields exact bounded counts."""
        self.assertEqual(self.graph(), {"products": 2, "targets": 2, "sourceFiles": 2, "imports": 3, "resolvedPackages": 1})

    def test_documented_module_edges_are_direct(self):
        """The named architecture view must not depict a transitive or injected edge as a dependency."""
        repository = Path(__file__).resolve().parents[3]
        manifest = audit.dump_manifest(repository)
        markdown = (repository / "Docs/Architecture.md").read_text()
        edges, external = audit.parse_documented_module_edges(manifest, markdown)
        actual = {(target["name"], dependency) for target in manifest["targets"]
                  for dependency in audit.manifest_dependencies(target)}
        unexpectedEdges = edges - actual
        self.assertEqual(unexpectedEdges, set())
        self.assertEqual(external, {"SwiftCrypto"})
        self.assertEqual(audit.documented_module_edges(manifest, markdown),
                         {"directEdges": len(edges), "externalProducts": 1})

    def test_documented_module_edge_parser_rejects_malformed_and_unknown_nodes(self):
        """A selected view needs one named nonempty block with known local or labeled external endpoints."""
        marker = "<!-- discordkit-direct-target-edges -->\n"

        def diagram(*lines):
            """Wrap selected product edges in the named Mermaid block used by the CLI."""
            return marker + "```mermaid\nflowchart TD\n" + "\n".join(lines) + "\n```\n"
        for markdown in (diagram(), diagram("A -.-> B"), diagram("A --> Missing"),
                         diagram("Unknown --> B"), diagram("A --> B").replace(marker, ""),
                         diagram("A --> B") + marker, diagram("A --> B", "A --> B")):
            with self.subTest(markdown=markdown), self.assertRaises(ValueError):
                audit.parse_documented_module_edges(self.manifest, markdown)
        self.assertEqual(audit.documented_module_edges(self.manifest, diagram("A --> B"),
                                                       required_edges={("A", "B")}),
                         {"directEdges": 1, "externalProducts": 0})
        with self.assertRaisesRegex(ValueError, "omits expected"):
            audit.documented_module_edges(self.manifest, diagram("A --> B"),
                                          required_edges={("B", "A")})

    def test_documented_module_edge_alias_and_runtime_flow_are_distinct(self):
        """A mapped Crypto product is direct while a separately dotted injected flow adds no edge."""
        manifest = copy.deepcopy(self.manifest)
        manifest["targets"][0]["dependencies"].append(
            {"product": ["Crypto", "swift-crypto", None, None]})
        direct = ("<!-- discordkit-direct-target-edges -->\n```mermaid\nflowchart TD\n"
                  "A --> B\nA --> SwiftCrypto[Swift Crypto]\n```\n")
        runtime = "```mermaid\nflowchart LR\nA -.-> B\n```\n"
        self.assertEqual(audit.documented_module_edges(manifest, direct + runtime,
                                                       required_edges={("A", "B")}),
                         {"directEdges": 2, "externalProducts": 1})
        with self.assertRaisesRegex(ValueError, "label"):
            audit.parse_documented_module_edges(manifest,
                direct.replace("SwiftCrypto[Swift Crypto]", "SwiftCrypto[Crypto SDK]"))
        with self.assertRaisesRegex(ValueError, "not direct"):
            audit.documented_module_edges(self.manifest,
                direct.replace("SwiftCrypto[Swift Crypto]", "A"), required_edges={("A", "B")})

    def test_actual_import_requires_direct_dependency(self):
        """A transitive umbrella build cannot hide an undeclared direct source import."""
        (self.root / "Sources/B/B.swift").write_text("import A")
        with self.assertRaisesRegex(ValueError, "Undeclared import"):
            self.graph()

    def test_source_policy_checks_inactive_branches(self):
        """A forbidden import under an inactive compile branch is conservatively rejected."""
        (self.root / "Sources/B/B.swift").write_text("#if os(Windows)\nimport Forbidden\n#endif")
        with self.assertRaisesRegex(ValueError, "Forbidden"):
            self.graph()

    def test_manifest_dependency_change_fails(self):
        """Unused added edges fail even when source currently never imports the target."""
        self.manifest["targets"][0]["dependencies"].append({"product": ["Crypto", "swift-crypto", None, None]})
        with self.assertRaisesRegex(ValueError, "policy mismatch"):
            self.graph()

    def test_dependency_cycles_and_unknown_targets(self):
        """Cycles and local dangling nodes reject reachability before policy comparison."""
        for graph in ({"A": ["B"], "B": ["A"]}, {"A": ["missing"]}):
            with self.subTest(graph=graph), self.assertRaises(ValueError):
                audit.closure(graph, ["A"])

    def test_external_pin_changes_fail_closed(self):
        """Identity, URL, remote kind and concrete revision are required on resolved pins."""
        for key, value in (("identity", "third-party"), ("location", "https://github.com/evil/swift-crypto.git"), ("kind", "localSourceControl"), ("state", {"revision": "unknown"})):
            with self.subTest(key=key):
                resolved = copy.deepcopy(self.resolved)
                resolved["pins"][0][key] = value
                with self.assertRaises(ValueError):
                    audit.validate_graph(self.root, self.manifest, self.policy, resolved)

    def test_product_membership_and_forbidden_transitive_dependency(self):
        """Product roots and separately reviewed isolation closures are both enforced."""
        self.policy["isolation"]["A"] = ["B"]
        with self.assertRaisesRegex(ValueError, "isolation"):
            self.graph()
        self.policy["isolation"]["A"] = []
        self.manifest["products"].pop()
        with self.assertRaisesRegex(ValueError, "Product roots"):
            self.graph()

    def test_independent_consumer_selected_graph_and_actual_imports(self):
        """Standalone consumers cannot hide root selection, transitive coupling or undeclared imports."""
        directory = self.root / "Examples/Consumer/Sources/App"
        directory.mkdir(parents=True)
        source = directory / "App.swift"
        source.write_text("import A\nimport Foundation")
        manifest = {"dependencies": [{"fileSystem": [{"path": str(self.root)}]}], "targets": [{"name": "App", "type": "executable", "dependencies": [{"product": ["A", "DiscordKit", None, None]}]}]}
        self.policy["consumers"] = {"Examples/Consumer": {"targets": {"App": ["DiscordKit/A"]}, "forbidden": []}}
        result = audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)
        self.assertEqual(result["reachableTargets"], ["A", "B"])
        self.policy["consumers"]["Examples/Consumer"]["forbidden"] = ["B"]
        with self.assertRaisesRegex(ValueError, "isolation"):
            audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)
        self.policy["consumers"]["Examples/Consumer"]["forbidden"] = []
        source.write_text("import B")
        with self.assertRaisesRegex(ValueError, "Undeclared consumer import"):
            audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)
        source.write_text("import A")
        manifest["dependencies"][0]["fileSystem"][0]["path"] = str(self.root.parent)
        with self.assertRaisesRegex(ValueError, "this checkout"):
            audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)

    def test_consumer_system_imports_remain_scoped_and_validated(self):
        """A reviewed platform gauge import is local to its target and rejects malformed policy."""
        relative = "Tools/Benchmarks"
        for name, source in (("App", "#if os(macOS)\nimport Darwin\n#endif"), ("Other", "import Foundation")):
            path = self.root / relative / "Sources" / name / (name + ".swift")
            path.parent.mkdir(parents=True)
            path.write_text(source)
        manifest = {"dependencies": [{"fileSystem": [{"path": str(self.root)}]}],
                    "targets": [{"name": name, "type": "executable", "dependencies": []} for name in ("App", "Other")]}
        entry = {"targets": {"App": [], "Other": []}, "forbidden": [], "targetSystemImports": {"App": ["Darwin"]}}
        self.policy["consumers"] = {relative: entry}
        self.assertEqual(audit.validate_consumer(self.root, relative, manifest, self.policy)["sourceFiles"], 2)
        other = self.root / relative / "Sources/Other/Other.swift"
        other.write_text("import Darwin")
        with self.assertRaisesRegex(ValueError, "Undeclared consumer import"):
            audit.validate_consumer(self.root, relative, manifest, self.policy)
        other.write_text("import Foundation")
        for value in ({"Missing": ["Darwin"]}, {"App": "Darwin"}, {"App": [None]}, [], {"App": [""]}, {"App": ["B"]}, {"App": ["DiscordClient"]}):
            entry["targetSystemImports"] = value
            with self.subTest(policy=value), self.assertRaisesRegex(ValueError, "system imports"):
                audit.validate_consumer(self.root, relative, manifest, self.policy)
        entry.pop("targetSystemImports")
        with self.assertRaisesRegex(ValueError, "Undeclared consumer import"):
            audit.validate_consumer(self.root, relative, manifest, self.policy)

    def test_evidence_paths_reject_escape_and_absolute(self):
        """Absolute, missing, traversal and symlink-escaped files never count as evidence."""
        for value in ("../evidence.txt", "/etc/passwd", "missing"):
            with self.subTest(path=value), self.assertRaises(ValueError):
                audit.local_file(self.root, value)
        (self.root / "escape").symlink_to(Path(self.root.anchor) / "etc/passwd")
        with self.assertRaises(ValueError):
            audit.local_file(self.root, "escape")

    def consumer_authoring_fixture(self):
        """Create an explicitly reviewed example selecting a local macro product and existing Crypto."""
        relative, _, _ = self.authoring_fixture()
        source = self.root / "Examples/Consumer/Sources/App/App.swift"
        source.parent.mkdir(parents=True)
        source.write_text("import A\nimport Authoring\nimport Crypto")
        manifest = {"dependencies": [
            {"fileSystem": [{"path": str(self.root)}]},
            {"fileSystem": [{"path": str(self.root / relative)}]},
            {"sourceControl": [{"identity": "swift-crypto", "location": {"remote": [{"urlString": self.policy["externalPackages"]["swift-crypto"]}]}, "requirement": {"range": [{"lowerBound": "5.0.1", "upperBound": "6.0.0"}]}}]},
        ], "targets": [{"name": "App", "type": "executable", "dependencies": [
            {"product": ["A", "DiscordKit", None, None]},
            {"product": ["Authoring", "Authoring", None, None]},
            {"product": ["Crypto", "swift-crypto", None, None]},
        ]}]}
        self.policy["consumers"] = {"Examples/Consumer": {
            "targets": {"App": ["Authoring/Authoring", "DiscordKit/A", "swift-crypto/Crypto"]},
            "forbidden": [], "authoringPackages": {"Authoring": relative},
            "externalProducts": {"swift-crypto": ["Crypto"]},
            "directRequirements": {"swift-crypto": {"range": [{"lowerBound": "5.0.1", "upperBound": "6.0.0"}]}},
        }}
        return manifest

    def test_consumer_explicit_authoring_and_crypto_preserve_runtime_isolation(self):
        """Reviewed authoring selection contributes its transitive root runtime to the isolation audit."""
        manifest = self.consumer_authoring_fixture()
        result = audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)
        self.assertEqual(result["selectedProducts"], ["A"])
        self.assertEqual(result["reachableTargets"], ["A", "B"])
        manifest["targets"][0]["dependencies"].pop(0)
        self.policy["consumers"]["Examples/Consumer"]["targets"]["App"].remove("DiscordKit/A")
        (self.root / "Examples/Consumer/Sources/App/App.swift").write_text("import Authoring\nimport Crypto")
        self.policy["consumers"]["Examples/Consumer"]["forbidden"] = ["B"]
        with self.assertRaisesRegex(ValueError, "isolation"):
            audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)

    def test_consumer_additional_packages_require_exact_reviewed_paths_urls_and_versions(self):
        """Missing, duplicate, escaped and unreviewed packages cannot widen the selected example graph."""
        original = self.consumer_authoring_fixture()
        mutations = [
            lambda m: m["dependencies"][1]["fileSystem"][0].update(path=str(self.root.parent)),
            lambda m: m["dependencies"].append(copy.deepcopy(m["dependencies"][0])),
            lambda m: m["dependencies"].pop(),
            lambda m: m["dependencies"][2]["sourceControl"][0].update(identity="unknown"),
            lambda m: m["dependencies"][2]["sourceControl"][0]["location"]["remote"][0].update(urlString="https://example.invalid/fork"),
            lambda m: m["dependencies"][2]["sourceControl"][0].update(requirement={"exact": ["6.0.0"]}),
            lambda m: m["dependencies"].append(copy.deepcopy(m["dependencies"][2])),
            lambda m: m["dependencies"].append({"registry": []}),
        ]
        for mutation in mutations:
            manifest = copy.deepcopy(original)
            mutation(manifest)
            with self.subTest(manifest=manifest), self.assertRaises(ValueError):
                audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)

    def test_consumer_unknown_authoring_or_external_products_fail_closed(self):
        """Policy target roots do not bypass separately reviewed macro/product membership."""
        original = self.consumer_authoring_fixture()
        for index, replacement in ((1, ["OtherMacro", "Authoring", None, None]),
                                   (2, ["CryptoExtras", "swift-crypto", None, None]),
                                   (0, ["A", "UnknownPackage", None, None])):
            manifest = copy.deepcopy(original)
            manifest["targets"][0]["dependencies"][index]["product"] = replacement
            graph = {"App": audit.manifest_dependencies(manifest["targets"][0])}
            self.policy["consumers"]["Examples/Consumer"]["targets"] = graph
            with self.subTest(product=replacement), self.assertRaisesRegex(ValueError, "unknown"):
                audit.validate_consumer(self.root, "Examples/Consumer", manifest, self.policy)
        self.policy["consumers"]["Examples/Consumer"]["authoringPackages"] = {"Authoring": "Packages/Missing"}
        with self.assertRaisesRegex(ValueError, "unaudited"):
            audit.validate_consumer(self.root, "Examples/Consumer", original, self.policy)

    def authoring_fixture(self):
        """Create a separate plugin package whose generated runtime declarations select A only."""
        relative = "Packages/Authoring"
        directory = self.root / relative
        for path, text in {"Sources/Authoring/Authoring.swift": "import A",
                           "Sources/Plugin/Plugin.swift": "import SwiftSyntax",
                           "Tests/Tests.swift": "import Testing\nimport Authoring"}.items():
            source = directory / path
            source.parent.mkdir(parents=True, exist_ok=True)
            source.write_text(text)
        manifest = {"products": [{"name": "Authoring", "targets": ["Authoring"], "type": {"library": ["automatic"]}}],
                    "targets": [
                        {"name": "Authoring", "type": "regular", "dependencies": [{"byName": ["Plugin", None]}, {"product": ["A", "DiscordKit", None, None]}]},
                        {"name": "Plugin", "type": "macro", "dependencies": [{"product": ["SwiftSyntax", "swift-syntax", None, None]}]},
                        {"name": "AuthoringTests", "type": "test", "path": "Tests", "dependencies": [{"byName": ["Authoring", None]}]},
                    ], "dependencies": [
                        {"fileSystem": [{"path": str(self.root)}]},
                        {"sourceControl": [{"identity": "swift-syntax", "location": {"remote": [{"urlString": "https://github.com/swiftlang/swift-syntax.git"}]}, "requirement": {"exact": ["604.0.0"]}}]},
                    ]}
        self.policy["authoringPackages"] = {relative: {
            "products": {"Authoring": ["Authoring"]},
            "targets": {"Authoring": ["DiscordKit/A", "Plugin"], "Plugin": ["swift-syntax/SwiftSyntax"], "AuthoringTests": ["Authoring"]},
            "targetTypes": {"Authoring": "regular", "Plugin": "macro", "AuthoringTests": "test"},
            "targetPaths": {"Authoring": "Sources/Authoring", "Plugin": "Sources/Plugin", "AuthoringTests": "Tests"},
            "targetSystemImports": {"AuthoringTests": ["Testing"]},
            "externalPackages": {"swift-syntax": "https://github.com/swiftlang/swift-syntax.git"},
            "directRequirements": {"swift-syntax": {"exact": ["604.0.0"]}}, "forbiddenRuntimeTargets": [],
        }}
        resolved = copy.deepcopy(self.resolved)
        resolved["pins"].append({"identity": "swift-syntax", "kind": "remoteSourceControl",
                                 "location": "https://github.com/swiftlang/swift-syntax.git",
                                 "state": {"version": "604.0.0", "revision": "b" * 40}})
        return relative, manifest, resolved

    def test_separate_authoring_package_checks_plugin_tests_and_runtime_closure(self):
        """Downstream authoring adds compiler tools while retaining the exact root runtime closure."""
        relative, manifest, resolved = self.authoring_fixture()
        result = audit.validate_authoring_package(self.root, relative, manifest, self.policy, resolved)
        self.assertEqual(result, {"products": 1, "targets": 3, "sourceFiles": 3,
                                  "resolvedPackages": 2, "runtimeTargets": ["A", "B"]})
        self.policy["authoringPackages"][relative]["forbiddenRuntimeTargets"] = ["B"]
        with self.assertRaisesRegex(ValueError, "isolation"):
            audit.validate_authoring_package(self.root, relative, manifest, self.policy, resolved)

    def test_runtime_products_never_select_compiler_dependencies(self):
        """Adding a reviewed-looking SwiftSyntax edge cannot introduce compiler tools into runtime products."""
        self.authoring_fixture()
        self.manifest["targets"][0]["dependencies"].append({"product": ["SwiftSyntax", "swift-syntax", None, None]})
        self.policy["targets"]["A"].append("swift-syntax/SwiftSyntax")
        with self.assertRaisesRegex(ValueError, "Runtime products must not depend"):
            self.graph()

    def test_authoring_direct_package_and_pin_changes_fail_closed(self):
        """Wrong runtime checkout, SwiftSyntax requirement, URL, version and resolved set all reject."""
        relative, manifest, resolved = self.authoring_fixture()
        mutations = [
            lambda m, r: m["dependencies"][0]["fileSystem"][0].update(path=str(self.root.parent)),
            lambda m, r: m["dependencies"][1]["sourceControl"][0].update(requirement={"exact": ["605.0.0"]}),
            lambda m, r: m["dependencies"][1]["sourceControl"][0]["location"]["remote"][0].update(urlString="https://example.invalid/fork"),
            lambda m, r: r["pins"][-1]["state"].update(version="605.0.0"),
            lambda m, r: r["pins"][-1]["state"].update(revision="main"),
            lambda m, r: r["pins"].pop(),
            lambda m, r: r["pins"].append(copy.deepcopy(r["pins"][-1])),
        ]
        for index, change in enumerate(mutations):
            candidate, pins = copy.deepcopy(manifest), copy.deepcopy(resolved)
            change(candidate, pins)
            with self.subTest(index=index), self.assertRaises(ValueError):
                audit.validate_authoring_package(self.root, relative, candidate, self.policy, pins)

    def test_authoring_target_product_and_source_changes_reject(self):
        """Target topology, target kind, published plugin roots and source redirection need explicit review."""
        relative, manifest, resolved = self.authoring_fixture()
        mutations = [
            lambda m: m["targets"][0]["dependencies"].append({"product": ["B", "DiscordKit", None, None]}),
            lambda m: m["targets"][1].update(type="regular"),
            lambda m: m["targets"][2].update(path="../other-tests"),
            lambda m: m["products"][0].update(targets=["Plugin"]),
            lambda m: m["products"][0].update(type={"executable": None}),
        ]
        for index, change in enumerate(mutations):
            candidate = copy.deepcopy(manifest)
            change(candidate)
            with self.subTest(index=index), self.assertRaises(ValueError):
                audit.validate_authoring_package(self.root, relative, candidate, self.policy, resolved)

    def test_authoring_import_scope_includes_inactive_plugin_and_test_code(self):
        """Inactive branches and test targets cannot hide undeclared imports or escaping source links."""
        relative, manifest, resolved = self.authoring_fixture()
        source = self.root / relative / "Tests/Tests.swift"
        source.write_text("#if os(Imaginary)\nimport SwiftSyntax\n#endif")
        with self.assertRaisesRegex(ValueError, "Undeclared authoring import"):
            audit.validate_authoring_package(self.root, relative, manifest, self.policy, resolved)
        source.unlink()
        source.symlink_to(self.root / "Sources/A/A.swift")
        with self.assertRaisesRegex(ValueError, "symlink escapes"):
            audit.validate_authoring_package(self.root, relative, manifest, self.policy, resolved)

    def test_compiler_plugin_cannot_select_runtime_even_if_reviewed_policy_adds_edge(self):
        """A plugin operates on syntax rather than importing runtime implementation products."""
        relative, manifest, resolved = self.authoring_fixture()
        manifest["targets"][1]["dependencies"].append({"product": ["A", "DiscordKit", None, None]})
        self.policy["authoringPackages"][relative]["targets"]["Plugin"] = ["DiscordKit/A", "swift-syntax/SwiftSyntax"]
        with self.assertRaisesRegex(ValueError, "Compiler plugin must not depend"):
            audit.validate_authoring_package(self.root, relative, manifest, self.policy, resolved)

    def test_duplicate_json_keys_and_stale_evidence(self):
        """Ambiguous overwritten evidence and changed bytes reject validation."""
        path = self.root / "duplicate.json"
        path.write_text('{"id": 1, "id": 2}')
        with self.assertRaisesRegex(ValueError, "Duplicate JSON"):
            audit.read_json(path)
        (self.root / "evidence.txt").write_text("changed")
        with self.assertRaisesRegex(ValueError, "Stale evidence"):
            audit.evidence_file(self.root, self.evidence)

    def test_unverified_gates_are_explicitly_excluded(self):
        """An unavailable live gate can pass report validation only with a narrower claim."""
        result = audit.validate_report(self.root, self.report, self.policy)
        self.assertEqual((result["passed"], result["unverified"], result["claims"]), (1, 1, 1))
        self.assertEqual(result["excludedClaims"], ["live", "live-discord"])

    def test_missing_failed_and_duplicate_checks_reject(self):
        """Missing gates, failed checks and duplicate IDs cannot look like a complete release."""
        for mutate in (lambda r: r["checks"].pop(), lambda r: r["checks"][0].update(status="failed"), lambda r: r["checks"].append(r["checks"][0])):
            report = copy.deepcopy(self.report)
            mutate(report)
            with self.assertRaises(ValueError):
                audit.validate_report(self.root, report, self.policy)

    def test_unverified_claims_and_missing_evidence_reject(self):
        """Both a claimed excluded scope and a claim depending on unavailable gates fail."""
        for change in ({"id": "live-discord"}, {"checkIDs": ["live"]}, {"checkIDs": ["unknown"]}):
            report = copy.deepcopy(self.report)
            report["claims"][0].update(change)
            with self.subTest(change=change), self.assertRaises(ValueError):
                audit.validate_report(self.root, report, self.policy)
        self.report["checks"][0]["evidence"] = []
        with self.assertRaises(ValueError):
            audit.validate_report(self.root, self.report, self.policy)

    def test_exclusion_requires_array_and_canonical_gate_id(self):
        """A substring string or unrelated exclusion label cannot stand in for the unavailable gate."""
        for exclusions in ("live", ["unrelated"]):
            report = copy.deepcopy(self.report)
            report["checks"][1]["excludedClaims"] = exclusions
            with self.subTest(exclusions=exclusions), self.assertRaises(ValueError):
                audit.validate_report(self.root, report, self.policy)

    def test_global_exclusions_cannot_be_claimed_through_passed_local_gate(self):
        """A declared global limitation remains excluded even when a claim cites a passed local gate."""
        self.report["globalExclusions"] = ["production-qualification"]
        self.assertIn("production-qualification", audit.validate_report(self.root, self.report, self.policy)["excludedClaims"])
        self.report["claims"][0]["id"] = "production-qualification"
        with self.assertRaisesRegex(ValueError, "Unverified qualification"):
            audit.validate_report(self.root, self.report, self.policy)

    def maintenance(self):
        """Build exact-date fixtures and source records for current/future boundary checks."""
        (self.root / "history.json").write_text('[{"id":"historical"}]')
        fixture = {"schemaVersion": 1, "transitionID": "channel-obfuscation-http", "effectiveOn": "2026-11-16", "cases": [{"id": "before", "date": "2026-11-15", "expectedPhase": "current"}, {"id": "on", "date": "2026-11-16", "expectedPhase": "effective"}]}
        path = self.root / "fixture.json"
        path.write_text(json.dumps(fixture))
        return {"schemaVersion": 1, "reviewedOn": "2026-10-18", "nextReviewDue": "2026-10-25", "unclassifiedEntries": [], "historyPath": "history.json", "officialSources": [{"url": "https://docs.discord.com/developers/change-log", "verifiedOn": "2026-10-18", "snapshotPath": self.evidence["path"], "sha256": self.evidence["sha256"]}], "transitions": [{"id": "channel-obfuscation-http", "announcedOn": "2026-08-12", "effectiveOn": "2026-11-16", "status": "future_effective", "sourceURLs": ["https://docs.discord.com/developers/change-log"], "fixturePath": "fixture.json", "fixtureSHA256": hashlib.sha256(path.read_bytes()).hexdigest(), "currentBehavior": "channels visible", "futureBehavior": "inaccessible omitted"}]}

    def test_maintenance_current_then_effective_with_fresh_review(self):
        """Future behavior remains separate; fresh on-date review changes its explicit status."""
        record = self.maintenance()
        result = audit.validate_maintenance(self.root, record, dt.date(2026, 10, 18))
        self.assertEqual(result["transitions"], 1)
        record.update(reviewedOn="2026-11-16", nextReviewDue="2026-11-23")
        record["officialSources"][0]["verifiedOn"] = "2026-11-16"
        record["transitions"][0]["status"] = "effective"
        self.assertEqual(audit.validate_maintenance(self.root, record, dt.date(2026, 11, 16))["asOf"], "2026-11-16")

    def test_maintenance_overdue_unclassified_and_early_activation(self):
        """Overdue reviews, unclassified changes and early effective-state claims fail."""
        record = self.maintenance()
        with self.assertRaisesRegex(ValueError, "overdue"):
            audit.validate_maintenance(self.root, record, dt.date(2026, 10, 26))
        record["unclassifiedEntries"] = ["new-upstream-feature"]
        with self.assertRaisesRegex(ValueError, "Unclassified"):
            audit.validate_maintenance(self.root, record, dt.date(2026, 10, 18))
        record["unclassifiedEntries"] = []
        record["transitions"][0]["status"] = "effective"
        with self.assertRaisesRegex(ValueError, "incorrect current status"):
            audit.validate_maintenance(self.root, record, dt.date(2026, 10, 18))

    def test_maintenance_date_boundaries_and_actionable_failure(self):
        """The due date is inclusive; adjacent invalid dates explain the failing review window."""
        record = self.maintenance()
        self.assertEqual(audit.validate_maintenance(self.root, record, dt.date(2026, 10, 25))["asOf"], "2026-10-25")
        with self.assertRaisesRegex(ValueError, r"overdue \(reviewedOn=2026-10-18, nextReviewDue=2026-10-25, asOf=2026-10-26\).*maintainer semantic review"):
            audit.validate_maintenance(self.root, record, dt.date(2026, 10, 26))
        with self.assertRaisesRegex(ValueError, r"future-dated .*asOf=2026-10-17"):
            audit.validate_maintenance(self.root, record, dt.date(2026, 10, 17))
        for due in ("2026-10-17", "2026-10-26"):
            with self.subTest(due=due):
                record["nextReviewDue"] = due
                with self.assertRaisesRegex(ValueError, "within seven days"):
                    audit.validate_maintenance(self.root, record, dt.date(2026, 10, 18))

    def test_transition_missing_boundary_and_unsafe_domain(self):
        """Hash-valid but incomplete transition cases and lookalike upstream domains fail."""
        record = self.maintenance()
        path = self.root / "fixture.json"
        fixture = json.loads(path.read_text())
        fixture["cases"].pop()
        path.write_text(json.dumps(fixture))
        record["transitions"][0]["fixtureSHA256"] = hashlib.sha256(path.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError, "before/on"):
            audit.validate_maintenance(self.root, record, dt.date(2026, 10, 18))
        for url in ("http://docs.discord.com/developers/reference", "https://docs.discord.com.evil/developers/reference", "https://github.com/third-party/docs", "https://user@discord.com/developers/reference"):
            with self.subTest(url=url):
                self.assertFalse(audit.official_url(url))

    def test_historical_prefix_cannot_be_rewritten(self):
        """Appending parity entries remains allowed while changing a frozen historical entry fails."""
        record = self.maintenance()
        entry = {"id": "historical"}
        prefix = {"historyPrefix": [{"id": "historical", "sha256": hashlib.sha256(json.dumps(entry, sort_keys=True, separators=(",", ":")).encode()).hexdigest()}]}
        path = self.root / "history.json"
        path.write_text(json.dumps({"entries": [entry, {"id": "new"}]}))
        audit.validate_maintenance(self.root, record, dt.date(2026, 10, 18), prefix)
        path.write_text(json.dumps({"entries": [{"id": "rewritten"}]}))
        with self.assertRaisesRegex(ValueError, "prefix changed"):
            audit.validate_maintenance(self.root, record, dt.date(2026, 10, 18), prefix)


class DevelopmentPackageChecks(unittest.TestCase):
    """Dependency-free benchmark support stays reviewed without entering runtime policy."""

    def setUp(self):
        """Build one inert standalone library, CLI and independent reviewed consumer."""
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.relative = "Tools/Support"
        self.package = self.root / self.relative
        for name, source in {"Support": "import Foundation", "Reporter": "import Support"}.items():
            path = self.package / "Sources" / name / "Source.swift"
            path.parent.mkdir(parents=True)
            path.write_text(source)
        self.expected = {"products": {"Support": {"type": "library", "targets": ["Support"]},
            "Reporter": {"type": "executable", "targets": ["Reporter"]}},
            "targets": {"Support": [], "Reporter": ["Support"]},
            "targetTypes": {"Support": "regular", "Reporter": "executable"},
            "targetPaths": {"Support": "Sources/Support", "Reporter": "Sources/Reporter"}}
        self.policy = {"systemImports": ["Foundation"], "developmentPackages": {self.relative: self.expected}}
        self.manifest = {"dependencies": [], "products": [
            {"name": "Support", "targets": ["Support"], "type": {"library": ["automatic"]}},
            {"name": "Reporter", "targets": ["Reporter"], "type": {"executable": None}}],
            "targets": [{"name": "Support", "type": "regular", "dependencies": []},
                {"name": "Reporter", "type": "executable", "dependencies": [{"byName": ["Support", None]}]}]}

    def check(self, manifest=None):
        """Evaluate a candidate graph against the unchanged reviewed policy."""
        return audit.validate_development_package(self.root, self.relative, manifest or self.manifest, self.policy)

    def test_reviewed_standalone_graph(self):
        """A real CLI and library are admitted with no runtime or external package dependency."""
        self.assertEqual(self.check(), {"products": 2, "targets": 2, "sourceFiles": 2, "resolvedPackages": 0})

    def test_package_target_product_and_path_mutations_fail(self):
        """Dependency, product, plugin, missing-source and escaping-path changes all fail closed."""
        variants = []
        for dependency in ({"fileSystem": [{"path": str(self.root)}]}, {"sourceControl": []}):
            value = copy.deepcopy(self.manifest)
            value["dependencies"] = [dependency]
            variants.append(value)
        for kind in ("macro", "plugin"):
            value = copy.deepcopy(self.manifest)
            value["targets"][0]["type"] = kind
            variants.append(value)
        value = copy.deepcopy(self.manifest)
        value["products"][0]["type"] = {"plugin": None}
        variants.append(value)
        for path in ("../outside", "Sources/Missing"):
            value = copy.deepcopy(self.manifest)
            value["targets"][0]["path"] = path
            variants.append(value)
        value = copy.deepcopy(self.manifest)
        value["targets"][0]["dependencies"] = [{"product": ["Runtime", "DiscordKit", None, None]}]
        variants.append(value)
        for variant in variants:
            with self.subTest(variant=variant), self.assertRaises(ValueError):
                self.check(variant)

    def test_undeclared_import_and_source_symlink_fail(self):
        """Policy cannot hide a dependency in inactive Swift branches or an escaping file."""
        path = self.package / "Sources/Support/Source.swift"
        path.write_text("#if os(Linux)\nimport DiscordKit\n#endif")
        with self.assertRaisesRegex(ValueError, "Undeclared development import"):
            self.check()
        outside = self.root / "outside.swift"
        outside.write_text("import Foundation")
        path.unlink()
        path.symlink_to(outside)
        with self.assertRaisesRegex(ValueError, "symlink"):
            self.check()

    def test_consumer_selects_only_reviewed_local_product(self):
        """A consumer must name both the exact standalone package path and an existing product."""
        relative = "Examples/Consumer"
        source = self.root / relative / "Sources/Consumer/Main.swift"
        source.parent.mkdir(parents=True)
        source.write_text("import Support")
        self.policy.update({"products": {}, "targets": {}, "consumers": {relative: {
            "targets": {"Consumer": ["Support/Support"]}, "forbidden": [],
            "developmentPackages": {"Support": self.relative}}}})
        manifest = {"dependencies": [{"fileSystem": [{"path": str(self.root)}]},
            {"fileSystem": [{"path": str(self.package)}]}],
            "targets": [{"name": "Consumer", "type": "executable", "dependencies": [
                {"product": ["Support", "Support", None, None]}]}]}
        result = audit.validate_consumer(self.root, relative, manifest, self.policy)
        self.assertEqual(result["selectedProducts"], [])
        self.assertEqual(result["sourceFiles"], 1)
        self.policy["consumers"][relative]["developmentPackages"]["Support"] = "Tools/Unknown"
        with self.assertRaisesRegex(ValueError, "unaudited development"):
            audit.validate_consumer(self.root, relative, manifest, self.policy)


class CandidateAuditChecks(unittest.TestCase):
    """Reject hollow 2.0.0 candidate coverage while preserving historical reports."""

    def setUp(self):
        """Create a real Git lineage and external post-commit evidence receipts."""
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        base = Path(self.temporary.name)
        self.root, self.artifacts = base / "candidate", base / "artifacts"
        self.root.mkdir()
        self.artifacts.mkdir()
        self.git("init", "-q")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "--allow-empty", "-qm", "approved base")
        self.base_commit = self.git("rev-parse", "HEAD")
        (self.root / "guide.md").write_text("Reviewed current guide and exclusion scope.\n")
        # Test imports can create bytecode after the product commit; it is not candidate source.
        (self.root / ".gitignore").write_text(".build/\n__pycache__/\n")
        (self.root / "Package.resolved").write_text('{"pins":[]}\n')
        load_lock = self.root / "Tools" / "DiscordKitLoadTests" / "Package.resolved"
        load_lock.parent.mkdir(parents=True)
        load_lock.write_text('{"pins":[{"identity":"finite-runner"}]}\n')
        source = self.root / "Tests" / "FooTests.swift"
        source.parent.mkdir(parents=True)
        self.source_text = ("@Test func testSuccess() {}\n"
                            "@Test(.enabled(if: false)) func testOptInOne() {}\n"
                            "@Test(.enabled(if: false)) func testOptInTwo() {}\n")
        source.write_text(self.source_text)
        downstream = self.root / "Tools" / "Fixture" / "Tests" / "LoadTests.swift"
        downstream.parent.mkdir(parents=True)
        downstream.write_text("@Test(arguments: [1, 2]) func loadCase(value: Int) {}\n")
        diagnostic = self.root / "Tools" / "ci" / "test_optional.py"
        diagnostic.parent.mkdir(parents=True, exist_ok=True)
        diagnostic.write_text(
            "import unittest\n\n"
            "class OptionalTests(unittest.TestCase):\n"
            "    \"\"\"Exercise one portable and one opt-in diagnostic.\"\"\"\n"
            "    def test_cross_platform(self):\n"
            "        \"\"\"Pass on every host.\"\"\"\n"
            "        pass\n"
            "    def test_linux_only(self):\n"
            "        \"\"\"Require the unavailable Linux diagnostic host.\"\"\"\n"
            "        raise unittest.SkipTest('requires Linux diagnostic environment')\n")
        line = {"schemaVersion": 1, "candidate": {"stableBase": "2.0.0"},
                "previous": {"tag": "v1.1.69", "revision": "a" * 40},
                "migration": {"requiredIncrement": "major"},
                "toolchain": {"compiler": "Apple Swift version 6.4.2",
                              "sdk": "MacOSX27.2.sdk",
                              "target": "arm64-apple-macosx14.0"}}
        self.line = self.root / "Docs" / "Release" / "release-line.json"
        self.write_json(self.line, line)
        self.test_id = "Tests/FooTests.swift::testSuccess"
        self.optin_one = "Tests/FooTests.swift::testOptInOne"
        self.optin_two = "Tests/FooTests.swift::testOptInTwo"
        self.exclusions = {self.optin_one: "opt-in one not provisioned",
                           self.optin_two: "opt-in two not provisioned"}
        self.diagnostic_pass = "Tools/ci/test_optional.py::test_cross_platform"
        self.diagnostic_skip = "Tools/ci/test_optional.py::test_linux_only"
        self.diagnostic_exclusions = {
            self.diagnostic_skip: "requires Linux diagnostic environment"}
        self.test_ids = sorted([self.test_id, self.optin_one, self.optin_two])
        self.policy = {"schemaVersion": 1, "protocols": {"REST": "10"},
            "requiredCheckIDs": ["build", "live"], "candidateAudit": {
                "releaseVersion": "2.0.0", "runID": "20261214T004410Z",
                "approvedBase": self.base_commit,
                "requiredFindingIDs": ["AC-R01", "P4-D1"],
                "requiredTestIDs": self.test_ids,
                "requiredValidatorTestIDs": [],
                "requiredCandidateGateJobs": {
                    "root-default-build": "build",
                    "root-default-test": "test",
                    "root-native-build": "build",
                    "root-native-list": "list",
                    "root-native-test": "test"},
                "findingTestBindings": {"AC-R01": self.test_ids},
                "nonTestReceiptTypes": {"P4-D1": "selector-provenance"},
                "allowedUnverifiedFindingIDs": [],
                "allowedTestExclusions": self.exclusions,
                "allowedDiagnosticTestExclusions": self.diagnostic_exclusions}}
        self.policy_path = self.root / "Tools" / "DiscordKitTools" / "release-policy.json"
        self.write_json(self.policy_path, self.policy)
        result_source = Path(__file__).resolve().parents[3] / "Tools" / "ci" / "test_results.py"
        result_target = self.root / "Tools" / "ci" / "test_results.py"
        result_target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(result_source, result_target)
        self.git("add", ".")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "tested product")
        self.product_commit = self.git("rev-parse", "HEAD")
        self.product_tree = self.git("rev-parse", "HEAD^{tree}")
        self.review_path = self.root / "Docs" / "Release" / "api-decision.json"
        self.write_json(self.review_path, {
            "schemaVersion": 1, "testedProductCommit": self.product_commit,
            "releaseVersion": "2.0.0", "lineSHA256": self.digest(self.line),
            "scope": "local_swift_6_4_2",
            "baseline": {"status": "local_anchor_only", "tag": "v1.1.69",
                         "revision": "a" * 40},
            "toolchain": line["toolchain"],
            "hostedSwift641": {"status": "unverified",
                               "exclusion": "hosted-swift-6.4.1-api"}})
        self.receipts = {}
        for name in ("positive", "negative", "selector", "selector-negative", "api-decision"):
            path = self.artifacts / (name + ".log")
            path.write_text("Observed offline " + name + "\n")
            self.receipts[name] = {"path": path.name, "bytes": path.stat().st_size,
                                   "sha256": self.digest(path)}
        diagnostic_raw = self.artifacts / "python-diagnostic.raw.log"
        diagnostic_raw.write_text(
            "testedCommit=" + self.product_commit + "\n"
            "test_cross_platform (test_optional.OptionalTests.test_cross_platform) ... ok\n"
            "test_linux_only (test_optional.OptionalTests.test_linux_only) ... "
            "skipped 'requires Linux diagnostic environment'\n"
            "Ran 2 tests in 0.001s\n\nOK (skipped=1)\n")
        diagnostic_receipt = self.artifacts / "python-diagnostic.json"
        self.write_json(diagnostic_receipt, {
            "schemaVersion": 1, "runner": "python-unittest",
            "jobID": "python-diagnostic", "testedCommit": self.product_commit,
            "status": "passed", "exitCode": 0,
            "command": "python3 -m unittest discover -s Tools/ci -v",
            "discoveredTestIDs": [self.diagnostic_pass, self.diagnostic_skip],
            "passedTestIDs": [self.diagnostic_pass],
            "excludedTestIDs": [self.diagnostic_skip],
            "exclusionReasons": self.diagnostic_exclusions,
            "leaves": [{"leafID": self.diagnostic_pass + "#1",
                        "methodID": self.diagnostic_pass,
                        "displayName": "test_cross_platform "
                            "(test_optional.OptionalTests.test_cross_platform)",
                        "status": "passed"},
                       {"leafID": self.diagnostic_skip + "#1",
                        "methodID": self.diagnostic_skip,
                        "displayName": "test_linux_only "
                            "(test_optional.OptionalTests.test_linux_only)",
                        "status": "skipped",
                        "reason": self.diagnostic_exclusions[self.diagnostic_skip]}],
            "rawLog": {"path": diagnostic_raw.name,
                       "bytes": diagnostic_raw.stat().st_size,
                       "sha256": self.digest(diagnostic_raw)}})
        self.receipts["python-diagnostic"] = {
            "path": diagnostic_receipt.name,
            "bytes": diagnostic_receipt.stat().st_size,
            "sha256": self.digest(diagnostic_receipt)}
        raw = self.artifacts / "positive.raw.log"
        raw.write_text("testedCommit=" + self.product_commit + "\n"
                       "◇ Test testSuccess() started.\n"
                       "✔ Test testSuccess() passed after 0.001 seconds.\n"
                       "➜ Test testOptInOne() skipped.\n"
                       "➜ Test testOptInTwo() skipped.\n"
                       "✔ Test run with 3 tests in 1 suite passed.\n")
        self.raw_job_log = {"path": raw.name, "bytes": raw.stat().st_size,
                            "sha256": self.digest(raw)}
        job_receipt = self.artifacts / "positive.log"
        self.write_json(job_receipt, {
            "schemaVersion": 1, "jobID": "swift-root",
            "testedCommit": self.product_commit,
            "runner": "swift-testing", "command": "swift test --filter FooTests",
            "status": "passed", "exitCode": 0,
            "discoveredTestIDs": self.test_ids,
            "passedTestIDs": [self.test_id],
            "excludedTestIDs": sorted(self.exclusions),
            "exclusionReasons": self.exclusions,
            "leaves": [{"leafID": self.test_id + "#1",
                        "methodID": self.test_id,
                        "displayName": "testSuccess()", "status": "passed"},
                       *({"leafID": method + "#1", "methodID": method,
                          "displayName": "testOptInOne()" if method ==
                              self.optin_one else "testOptInTwo()",
                          "status": "skipped", "reason": reason}
                         for method, reason in self.exclusions.items())],
            "rawLog": self.raw_job_log})
        self.receipts["positive"] = {"path": job_receipt.name,
                                     "bytes": job_receipt.stat().st_size,
                                     "sha256": self.digest(job_receipt)}
        api_raw = self.artifacts / "api-decision.raw.log"
        api_raw.write_text("testedCommit=" + self.product_commit + "\n"
                           "apiComparison=major\n")
        api_receipt = self.artifacts / "api-decision.log"
        self.write_json(api_receipt, {
            "schemaVersion": 1, "status": "passed",
            "testedCommit": self.product_commit,
            "baselineTag": "v1.1.69", "previousRevision": "a" * 40,
            "toolchain": line["toolchain"], "requiredIncrement": "major",
            "command": "compare-api --baseline v1.1.69",
            "rawLog": {"path": api_raw.name, "bytes": api_raw.stat().st_size,
                       "sha256": self.digest(api_raw)}})
        self.receipts["api-decision"] = {
            "path": api_receipt.name, "bytes": api_receipt.stat().st_size,
            "sha256": self.digest(api_receipt)}
        check_raw = self.artifacts / "check-build.raw.log"
        check_raw.write_text("testedCommit=" + self.product_commit + "\n"
                             "checkID=build\nresult=passed\n"
                             "Build complete!\n")
        check_receipt = self.artifacts / "check-build.json"
        self.write_json(check_receipt, {"schemaVersion": 1,
            "checkID": "build", "testedCommit": self.product_commit,
            "status": "passed", "exitCode": 0,
            "command": "swift build --force-resolved-versions --jobs 2",
            "rawLog": {"path": check_raw.name,
                       "bytes": check_raw.stat().st_size,
                       "sha256": self.digest(check_raw)}})
        self.receipts["check-build"] = {"path": check_receipt.name,
            "bytes": check_receipt.stat().st_size,
            "sha256": self.digest(check_receipt)}
        self.native_leaves = {
            self.test_id: "FixtureTests.Suite/testSuccess()",
            self.optin_one: "FixtureTests.Suite/testOptInOne()",
            self.optin_two: "FixtureTests.Suite/testOptInTwo()"}
        self.native_leaf = self.native_leaves[self.test_id]
        self.native_exclusions = {self.native_leaves[method]: reason for
                                  method, reason in self.exclusions.items()}
        native_events = self.artifacts / "root-native-events.jsonl"
        raw_leaves = {method: leaf + f"/FooTests.swift:{index}:1" for
                      index, (method, leaf) in enumerate(
                          self.native_leaves.items(), 1)}
        events = [
            {"version": "6.4.0", "kind": "test",
             "payload": {"id": "FixtureTests.Suite", "kind": "suite"}},
            *({"version": "6.4.0", "kind": "test",
               "payload": {"id": raw, "kind": "function",
                           "isParameterized": False,
                           "sourceLocation": {
                               "fileID": "FixtureTests/FooTests.swift",
                               "filePath": "/fixture/Tests/FooTests.swift",
                               "line": 1, "column": 1}}}
              for raw in raw_leaves.values()),
            *({"version": "6.4.0", "kind": "event", "payload": payload}
              for payload in ({"kind": "runStarted"},
                              {"kind": "testStarted", "testID": "FixtureTests.Suite"},
                              {"kind": "testStarted",
                               "testID": raw_leaves[self.test_id]},
                              {"kind": "testEnded",
                               "testID": raw_leaves[self.test_id]},
                              {"kind": "testSkipped",
                               "testID": raw_leaves[self.optin_one]},
                              {"kind": "testSkipped",
                               "testID": raw_leaves[self.optin_two]},
                              {"kind": "testEnded", "testID": "FixtureTests.Suite"},
                              {"kind": "runEnded"})),
        ]
        native_events.write_text("".join(json.dumps(item) + "\n" for item in events))
        native_result = audit.candidate_audit.structured_results(self.root).reconcile(
            sorted(self.native_leaves.values()), native_events,
            exclusions=self.native_exclusions)
        native_result_path = self.artifacts / "root-native-result.json"
        self.write_json(native_result_path, native_result)
        self.native_events_item = {"path": native_events.name,
            "bytes": native_events.stat().st_size,
            "sha256": self.digest(native_events)}
        self.native_result_item = {"path": native_result_path.name,
            "bytes": native_result_path.stat().st_size,
            "sha256": self.digest(native_result_path)}
        default_events = self.artifacts / "root-default-events.jsonl"
        default_events.write_text(native_events.read_text())
        default_result = self.artifacts / "root-default-result.json"
        self.write_json(default_result, native_result)
        default_list = self.artifacts / "root-default-list.stdout"
        default_list.write_text("testedCommit=" + self.product_commit + "\n"
                                "jobID=root-default-list\n" +
                                "\n".join(sorted(self.native_leaves.values())) + "\n")
        self.default_events_item = {"path": default_events.name,
            "bytes": default_events.stat().st_size,
            "sha256": self.digest(default_events)}
        self.default_result_item = {"path": default_result.name,
            "bytes": default_result.stat().st_size,
            "sha256": self.digest(default_result)}
        self.default_list_item = {"path": default_list.name,
            "bytes": default_list.stat().st_size,
            "sha256": self.digest(default_list)}
        self.gate_jobs = []
        native_scratch = str((self.artifacts / "scratch" / "native-root").resolve())
        for identifier, kind in audit.candidate_audit.REQUIRED_CANDIDATE_GATES:
            raw = self.artifacts / (identifier + ".raw.log")
            lines = ["testedCommit=" + self.product_commit,
                     "jobID=" + identifier, "result=passed"]
            if kind == "build":
                lines += ["Build complete!"]
            elif kind == "list":
                lines += sorted(self.native_leaves.values())
            elif kind == "test":
                lines += ["◇ Test testSuccess() started.",
                          "✔ Test testSuccess() passed after 0.001 seconds.",
                          "➜ Test testOptInOne() skipped.",
                          "➜ Test testOptInTwo() skipped.",
                          "✔ Test run with 1 test in 1 suite passed.",
                          "✔ Test run with 2 tests in 1 suite passed."]
            raw.write_text("\n".join(lines) + "\n")
            argv = shlex.split(audit.candidate_audit.GATE_COMMANDS[identifier])
            if identifier.startswith("root-native-"):
                argv += ["--scratch-path", native_scratch]
            if identifier in {"root-default-test", "root-native-test"}:
                event_path = (default_events if identifier ==
                              "root-default-test" else native_events)
                argv += ["--event-stream-version", "6.4",
                         "--event-stream-output-path", str(event_path.resolve())]
            record = {"schemaVersion": 1, "jobID": identifier,
                      "kind": kind, "testedCommit": self.product_commit,
                      "status": "passed", "exitCode": 0,
                      "argv": argv, "command": shlex.join(argv),
                      "rawLog": {"path": raw.name, "bytes": raw.stat().st_size,
                                 "sha256": self.digest(raw)}}
            if kind == "list":
                record["discoveredTestIDs"] = self.test_ids
                record["executedTestIDs"] = []
                record["expectedLeaves"] = sorted(self.native_leaves.values())
                record["methodBindings"] = {method: [leaf] for method, leaf in
                                            self.native_leaves.items()}
            elif identifier == "root-native-test":
                record["discoveredTestIDs"] = self.test_ids
                record["expectedLeaves"] = sorted(self.native_leaves.values())
                record["excludedLeaves"] = self.native_exclusions
                record["eventStream"] = self.native_events_item
                record["eventStreamPath"] = str(native_events.resolve())
                record["structuredResult"] = self.native_result_item
            elif identifier == "root-default-test":
                record["discoveredTestIDs"] = self.test_ids
                record["expectedLeaves"] = sorted(self.native_leaves.values())
                record["excludedLeaves"] = self.native_exclusions
                record["eventStream"] = self.default_events_item
                record["eventStreamPath"] = str(default_events.resolve())
                record["structuredResult"] = self.default_result_item
                record["producer"] = {
                    "testedCommit": self.product_commit,
                    "status": "passed", "exitCode": 0,
                    "argv": shlex.split(audit.candidate_audit.DEFAULT_LIST_COMMAND),
                    "command": audit.candidate_audit.DEFAULT_LIST_COMMAND,
                    "rawLog": self.default_list_item,
                    "discoveredTestIDs": self.test_ids,
                    "executedTestIDs": [],
                    "expectedLeaves": sorted(self.native_leaves.values()),
                    "methodBindings": {method: [leaf] for method, leaf in
                                       self.native_leaves.items()}}
            if identifier.startswith("root-native-"):
                record["scratchPath"] = native_scratch
            receipt_path = self.artifacts / (identifier + ".json")
            self.write_json(receipt_path, record)
            receipt_id = "gate-" + identifier
            self.receipts[receipt_id] = {"path": receipt_path.name,
                "bytes": receipt_path.stat().st_size,
                "sha256": self.digest(receipt_path)}
            self.gate_jobs.append({"id": identifier, "kind": kind,
                                   "testIDs": self.test_ids if kind != "build" else [],
                                   **({"scratchPath": native_scratch}
                                      if identifier.startswith("root-native-") else {}),
                                   "receiptID": receipt_id})
        for name, value in (
            ("APPROVED_BASE", self.base_commit),
            ("FINDING_COUNT", 2), ("TEST_COUNT", 3), ("CHECK_COUNT", 2),
            ("FINDING_SET_SHA256", hashlib.sha256(
                "\n".join(sorted(self.policy["candidateAudit"]["requiredFindingIDs"])).encode()
            ).hexdigest()),
            ("TEST_SET_SHA256", hashlib.sha256(
                "\n".join(self.test_ids).encode()).hexdigest()),
            ("VALIDATOR_TEST_IDS", frozenset()),
            ("CORRECTION_TESTS", {}),
            ("CORRECTION_COMMITS", {}),
            ("CORRECTION_GUIDES", {}),
            ("CORRECTION_NEGATIVE_MARKERS", {}),
            ("CORRECTION_NEGATIVE_SOURCES", {}),
            ("CORRECTION_NEGATIVE_HASHES", {}),
            ("CORRECTION_SECONDARY_NEGATIVE_HASHES", {}),
            ("CORRECTION_DYNAMIC_PATHS", {}),
            ("CHECK_SET_SHA256", hashlib.sha256("build\nlive".encode()).hexdigest()),
            ("BINDING_MAP_SHA256", hashlib.sha256(json.dumps(
                self.policy["candidateAudit"]["findingTestBindings"],
                sort_keys=True, separators=(",", ":")).encode()).hexdigest()),
            ("ALLOWED_UNVERIFIED", frozenset()),
            ("ALLOWED_TEST_EXCLUSIONS", tuple(sorted(self.exclusions.items()))),
            ("ALLOWED_DIAGNOSTIC_EXCLUSIONS",
             tuple(sorted(self.diagnostic_exclusions.items()))),
            ("NON_TEST_RECEIPTS", (("P4-D1", "selector-provenance"),)),
            ("RELIABILITY_VERIFIER_SHA256", hashlib.sha256(
                b"#!/usr/bin/env python3\nprint('fixture verifier')\n").hexdigest()),
            ("REQUIRE_STRUCTURED_ROOT", False),
            ("REQUIRE_STRUCTURED_SWIFT", False),
            ("EXPECTED_ROOT_CASE_MAP_SHA256",
             audit.candidate_audit.case_map_sha256({
                 leaf: item["caseCount"] for leaf, item in
                 native_result["leaves"].items()})),
            ("EXPECTED_SWIFT_CASE_MAP_SHA256", {"Tools/Fixture":
             audit.candidate_audit.case_map_sha256({
                 "Tools/Fixture/Tests/LoadTests.swift::loadCase": 2})}),
            ("REQUIRED_LOCAL_PASSES", frozenset({"build"}))):
            binding = patch.object(audit.candidate_audit, name, value)
            binding.start()
            self.addCleanup(binding.stop)
        self.inventory = {"schemaVersion": 1, "testedProductCommit": self.product_commit,
            "discoveredTestIDs": sorted([*self.test_ids, self.diagnostic_pass,
                                          self.diagnostic_skip]),
            "passedTestIDs": [self.test_id, self.diagnostic_pass],
            "excludedTestIDs": sorted([*self.exclusions, self.diagnostic_skip]),
            "exclusionReasons": {**self.exclusions, **self.diagnostic_exclusions},
            "receiptIDs": ["positive"],
            "candidateGateJobs": self.gate_jobs,
            "jobs": [{"id": "swift-root", "status": "passed",
                      "selectedTestIDs": self.test_ids,
                      "passedTestIDs": [self.test_id],
                      "skippedTestIDs": sorted(self.exclusions),
                      "skipReasons": self.exclusions,
                      "receiptID": "positive"},
                     {"id": "python-diagnostic", "status": "passed",
                      "selectedTestIDs": [self.diagnostic_pass,
                                          self.diagnostic_skip],
                      "passedTestIDs": [self.diagnostic_pass],
                      "skippedTestIDs": [self.diagnostic_skip],
                      "skipReasons": self.diagnostic_exclusions,
                      "receiptID": "python-diagnostic"}]}
        self.inventory_path = self.root / "Docs" / "Release" / "test-inventory.json"
        self.write_json(self.inventory_path, self.inventory)
        self.ledger = {"schemaVersion": 1, "runID": "20261214T004410Z",
            "testedProductCommit": self.product_commit, "findings": [
                {"id": "AC-R01", "status": "passed", "testedCommit": self.product_commit,
                 "resolutionStatus": "resolved", "pendingLocalDefect": False,
                 "verification": {"kind": "test", "testIDs": self.test_ids,
                                  "receiptIDs": ["positive"]},
                 "negativeControl": {"disposition": "observed_ledger_rejection",
                                     "receiptIDs": ["negative"],
                                     "witnessID": self.test_id,
                                     "findingID": "AC-R01",
                                     "mutationID": "AC-R01:withhold-negative-control",
                                     "expectedRejection": "candidateNegativeControl",
                                     "testedCommit": self.product_commit,
                                     "observedOutcome": "rejected"},
                 "correctiveDisposition": "committed", "correctiveCommits": [self.product_commit],
                 "documentation": ["guide.md"],
                 "exclusions": {"disposition": "listed",
                                "claims": sorted(self.exclusions),
                                "reason": "Two opt-in oracle leaves are unprovisioned"}},
                {"id": "P4-D1", "status": "passed", "testedCommit": self.product_commit,
                 "resolutionStatus": "resolved", "pendingLocalDefect": False,
                 "verification": {"kind": "non_test", "receiptType": "selector-provenance",
                                  "receiptIDs": ["selector"]},
                 "negativeControl": {"disposition": "observed_ledger_rejection",
                                     "receiptIDs": ["selector-negative"],
                                     "witnessID": "selector-provenance",
                                     "findingID": "P4-D1",
                                     "mutationID": "P4-D1:withhold-negative-control",
                                     "expectedRejection": "candidateNegativeControl",
                                     "testedCommit": self.product_commit,
                                     "observedOutcome": "rejected"},
                 "correctiveDisposition": "committed", "correctiveCommits": [self.product_commit],
                 "documentation": ["guide.md"],
                 "exclusions": {"disposition": "explicit_none", "claims": []}}]}
        self.ledger_path = self.root / "Docs" / "Tasks" / "LOCAL-2" / "coverage.json"
        self.write_json(self.ledger_path, self.ledger)
        matrix = {"schemaVersion": 1, "runID": "20261214T004410Z",
                  "testedCommit": self.product_commit,
                  "results": [{"findingID": identifier,
                               "mutationID": identifier + ":withhold-negative-control",
                               "expectedRejection": "candidateNegativeControl",
                               "observedRejection": "candidateNegativeControl"}
                              for identifier in ("AC-R01", "P4-D1")]}
        matrix_raw = self.artifacts / "aggregate-mutations.raw.json"
        self.write_json(matrix_raw, matrix)
        self.matrix_raw = {"path": matrix_raw.name,
                           "bytes": matrix_raw.stat().st_size,
                           "sha256": self.digest(matrix_raw)}
        matrix_command = audit.candidate_audit.NEGATIVE_MATRIX_COMMAND
        matrix_receipt = self.artifacts / "aggregate-negative-matrix.json"
        self.write_json(matrix_receipt, {"schemaVersion": 1,
            "testedCommit": self.product_commit,
            "runID": "20261214T004410Z", "status": "passed",
            "exitCode": 0, "command": matrix_command,
            "rawLog": self.matrix_raw})
        self.receipts["aggregate-negative-matrix"] = {
            "path": matrix_receipt.name,
            "bytes": matrix_receipt.stat().st_size,
            "sha256": self.digest(matrix_receipt)}
        for name, control in (("negative", self.ledger["findings"][0]["negativeControl"]),
                              ("selector-negative",
                               self.ledger["findings"][1]["negativeControl"])):
            path = self.artifacts / (name + ".log")
            self.write_json(path, {"schemaVersion": 1,
                "findingID": control["findingID"],
                "mutationID": control["mutationID"],
                "expectedRejection": "candidateNegativeControl",
                "observedRejection": "candidateNegativeControl",
                "witnessID": control["witnessID"],
                "testedCommit": self.product_commit,
                "observedOutcome": "rejected", "command": matrix_command,
                "exitCode": 0, "rawLog": self.matrix_raw})
            self.receipts[name] = {"path": path.name, "bytes": path.stat().st_size,
                                   "sha256": self.digest(path)}
        self.report_path = self.root / "Docs" / "Release" / "release-2.0.0-report.json"
        self.report = {"schemaVersion": 2, "releaseVersion": "2.0.0",
            "verifiedOn": "2026-12-16", "protocols": {"REST": "10"},
            "checks": [{"id": "build", "status": "passed", "scope": "local source",
                        "evidence": [{"path": "guide.md",
                                      "sha256": self.digest(self.root / "guide.md")},
                                     {"receiptID": "check-build"}]},
                       {"id": "live", "status": "unverified", "scope": "live Discord",
                        "reason": "No approved live run", "excludedClaims": ["live"]}],
            "globalExclusions": ["hosted-swift-6.4.1-api",
                                 *sorted(self.exclusions), self.diagnostic_skip],
            "claims": [{"id": "local-build", "description": "local source only",
                        "checkIDs": ["build"]}],
            "candidateAudit": {
                "runID": "20261214T004410Z", "approvedBase": self.base_commit,
                "testedProductCommit": self.product_commit,
                "testedProductTree": self.product_tree,
                "reportPath": "Docs/Release/release-2.0.0-report.json",
                "coverageLedger": {"path": "Docs/Tasks/LOCAL-2/coverage.json",
                                   "sha256": self.digest(self.ledger_path)},
                "testInventory": {"path": "Docs/Release/test-inventory.json",
                                  "sha256": self.digest(self.inventory_path)},
                "apiDecision": {"line": {"path": "Docs/Release/release-line.json",
                                          "sha256": self.digest(self.line)},
                                "review": {"path": "Docs/Release/api-decision.json",
                                           "sha256": self.digest(self.review_path)},
                                "candidateCommit": self.product_commit,
                                "baselineTag": "v1.1.69", "requiredIncrement": "major",
                                "receiptID": "api-decision"},
                "aggregateMutationReceiptID": "aggregate-negative-matrix",
                "sealKind": "external"}}
        self.write_json(self.report_path, self.report)
        for relative in ("README.md", "Tools/DiscordKitTools/README.md",
                         "Sources/DiscordFoo/DiscordFoo.docc/APIReference.md"):
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("Reviewed candidate documentation.\n")
        self.git("add", ".")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "candidate records")
        self.candidate_commit = self.git("rev-parse", "HEAD")
        self.candidate_tree = self.git("rev-parse", "HEAD^{tree}")
        changed = self.git("diff", "--name-only", self.product_commit,
                           self.candidate_commit).splitlines()
        reviewed_diff = {name: self.digest(self.root / name)
                         for name in changed}
        doc_checks = {}
        for identifier in audit.candidate_audit.FINAL_DOC_CHECKS:
            raw = self.artifacts / (identifier + ".final.log")
            lines = ["candidateCommit=" + self.candidate_commit,
                     "checkID=" + identifier, "result=passed"]
            if identifier == "cold-docc":
                lines.append("coldInputs=true")
            if identifier == "links":
                lines.append("checkedLinks=1")
            raw.write_text("\n".join(lines) + "\n")
            check = {"status": "passed", "exitCode": 0,
                     "command": "fixture final " + identifier,
                     "rawLog": {"path": raw.name,
                                "bytes": raw.stat().st_size,
                                "sha256": self.digest(raw)}}
            if identifier == "cold-docc":
                check["coldInputs"] = True
            if identifier == "links":
                check["checkedLinks"] = 1
            doc_checks[identifier] = check
        final_doc_path = self.artifacts / "final-documentation.json"
        self.write_json(final_doc_path, {
            "schemaVersion": 1, "status": "passed",
            "testedProductCommit": self.product_commit,
            "candidateCommit": self.candidate_commit,
            "candidateTree": self.candidate_tree,
            "documentationDiff": reviewed_diff,
            "checks": doc_checks})
        final_doc_item = {"path": final_doc_path.name,
                          "bytes": final_doc_path.stat().st_size,
                          "sha256": self.digest(final_doc_path)}
        self.seal = {"schemaVersion": 1, "kind": "local_git",
            "runID": "20261214T004410Z", "approvedBase": self.base_commit,
            "testedProductCommit": self.product_commit,
            "testedProductTree": self.product_tree,
            "candidateCommit": self.candidate_commit, "candidateTree": self.candidate_tree,
            "reportSHA256": self.digest(self.report_path),
            "ledgerSHA256": self.digest(self.ledger_path),
            "testInventorySHA256": self.digest(self.inventory_path),
            "apiLineSHA256": self.digest(self.line),
            "apiReviewSHA256": self.digest(self.review_path),
            "policySHA256": audit.candidate_audit.policy_digest(self.policy),
            "reportPath": "Docs/Release/release-2.0.0-report.json",
            "ledgerPath": "Docs/Tasks/LOCAL-2/coverage.json",
            "testInventoryPath": "Docs/Release/test-inventory.json",
            "apiLinePath": "Docs/Release/release-line.json",
            "apiReviewPath": "Docs/Release/api-decision.json",
            "documentationDiff": reviewed_diff,
            "finalDocumentationReceipt": final_doc_item,
            "receiptIndex": self.receipts}

    def git(self, *arguments):
        """Run one literal local Git command in this disposable fixture repository."""
        result = subprocess.run(["git", "-C", str(self.root), *arguments],
                                capture_output=True, text=True, check=True)
        return result.stdout.strip()

    @staticmethod
    def digest(path):
        """Hash exact fixture bytes rather than trusting a report-side claim."""
        return hashlib.sha256(Path(path).read_bytes()).hexdigest()

    @staticmethod
    def write_json(path, value):
        """Write one bounded sorted fixture object below its temporary Git root."""
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")

    def local_load_fixture(self):
        """Create a compact complete finite-run receipt for identity and count mutations."""
        executable = self.artifacts / "finite-runner.bin"
        executable.write_bytes(b"offline finite runner fixture\n")
        lock = self.digest(self.root / "Tools" / "DiscordKitLoadTests" /
                           "Package.resolved")
        report = {"schemaVersion": 1, "status": "complete",
            "processExitCode": 0, "requestedRounds": 40_961,
            "seed": 29, "finalOwners": 0,
            "identity": {"sourceCommit": self.product_commit,
                         "sourceTree": self.product_tree,
                         "lockSHA256": lock,
                         "executableSHA256": self.digest(executable),
                         "compiler": "Apple Swift version 6.4.2"},
            "arms": [{"id": identifier, "configuredRounds": 40_961,
                      "eligible": 40_961, "confirmed": 40_961,
                      "sendsPerEligible":
                          audit.candidate_audit.RELIABILITY_ARM_SENDS[identifier],
                      "peerSends": 40_961 *
                          audit.candidate_audit.RELIABILITY_ARM_SENDS[identifier],
                      **{key: 0 for key in (
                          "deliberatelyBlocked", "definiteRejection", "definitelyUnsent", "uncertain",
                          "expired", "duplicateEffects", "earlySends",
                          "expiredSends", "ownersAfterStop")}}
                     for identifier in audit.candidate_audit.RELIABILITY_ARMS],
            "weeks": [{"eligibleCommands": 5040, "confirmedCommands": 5040,
                       "learnedHeaders": bool(index),
                       "dailyConfirmed": [720] * 7,
                       "scheduledHeartbeats": 20160, "heartbeatACKs": 20160,
                       "finalGeneration": 1,
                       "ownersAfterStop": 0} for index in range(2)],
            "faults": [{"id": identifier, "expected": 1, "observed": 1,
                        "eligibleReceipts": audit.candidate_audit.RELIABILITY_FAULT_TERMINALS[identifier][1],
                        "logicalReceipts": sum(audit.candidate_audit.RELIABILITY_FAULT_TERMINALS[identifier][:2]),
                        "deliberatelyBlocked": audit.candidate_audit.RELIABILITY_FAULT_TERMINALS[identifier][0],
                        "terminalConfirmed": audit.candidate_audit.RELIABILITY_FAULT_TERMINALS[identifier][2],
                        "terminalRejected": audit.candidate_audit.RELIABILITY_FAULT_TERMINALS[identifier][3],
                        "terminalUncertain": audit.candidate_audit.RELIABILITY_FAULT_TERMINALS[identifier][4],
                        "outcomeReason": audit.candidate_audit.RELIABILITY_FAULT_TERMINALS[identifier][5],
                        "peerSends":
                            audit.candidate_audit.RELIABILITY_FAULT_SENDS[identifier],
                        "firstEligibleProbeSucceeded": True,
                        **{key: 0 for key in (
                            "terminalUnsent", "terminalExpired",
                            "duplicateEffects", "earlySends", "expiredSends")}}
                       for identifier in audit.candidate_audit.RELIABILITY_FAULTS],
            "checkpoints": [{"phase": ("start" if index == 0 else
                             "steady" if index < 8 else
                             "quiescence" if index < 10 else
                             "recovery" if index < 13 else "final"),
                             "wallSeconds": float(index if index < 9 else index + 1),
                             "completedEligibleOperations": (0 if index == 0 else
                                 index * 40_961 if index < 8 else
                                 7 * 40_961 if index < 10 else
                                 (index - 2) * 40_961 if index < 13 else
                                 10 * 40_961),
                             "activeOwners": 0, "queued": 0,
                             "metadataRows": 4 if (1 <= index <= 7 or 10 <= index <= 12) else None}
                            for index in range(14)],
            "resourcePlateau": {"rss": "withinPolicy"}}
        report_path = self.artifacts / "finite-report.json"
        self.write_json(report_path, report)
        stdout = self.artifacts / "finite-stdout.json"
        stdout.write_bytes(report_path.read_bytes())
        verifier_script = self.artifacts / "finite-verifier.py"
        verifier_script.write_text("#!/usr/bin/env python3\nprint('fixture verifier')\n")
        manifest_path = self.artifacts / "finite-manifest.json"
        argv = ["/fixture/swift", "run", "--package-path",
                "Tools/DiscordKitLoadTests", "--force-resolved-versions",
                "--jobs", "2", "-c", "release", "DiscordKitLoadTests",
                "--scenario", "reliability", "--rounds", "40961",
                "--report-path", str(report_path.resolve())]
        self.write_json(manifest_path, {"sourceCommit": self.product_commit,
            "sourceTree": self.product_tree, "lockSHA256": lock,
            "seed": 29, "roundsQuiescenceSeconds": 2,
            "argv": argv, "compilerPath": argv[0],
            "compilerVersion": "Apple Swift version 6.4.2",
            "reportPath": str(report_path.resolve()),
            "verifierSHA256": self.digest(verifier_script),
            "requestedRoundsPerArm": 40_961,
            "armOrder": list(audit.candidate_audit.RELIABILITY_ARMS),
            "faultSchedule": list(audit.candidate_audit.RELIABILITY_FAULTS),
            "virtualWeekPair": {"commandsPerArm": 5040,
                                "scheduledACKsPerArm": 20160}})
        verifier = self.artifacts / "finite-verifier.log"
        verifier.write_text("sourceCommit=" + self.product_commit + "\n"
                            "sourceTree=" + self.product_tree + "\n"
                            "reportSHA256=" + self.digest(report_path) + "\n"
                            "result=passed\n")
        receipt = {"checkID": "local-load", "testedCommit": self.product_commit,
                   "command": shlex.join(argv),
                   "executableSHA256": self.digest(executable),
                   "lockSHA256": lock}
        for key, path in (("reliabilityReport", report_path), ("stdout", stdout),
                          ("manifest", manifest_path), ("executable", executable),
                          ("verifierLog", verifier),
                          ("verifierScript", verifier_script)):
            receipt[key] = {"path": path.name, "bytes": path.stat().st_size,
                            "sha256": self.digest(path)}
        return receipt, report, report_path, stdout

    def structured_swift_fixture(self):
        """Create a two-case Swift event receipt tied to its package source."""
        method = "Tools/Fixture/Tests/LoadTests.swift::loadCase"
        leaf = "FixtureTests.LoadTests/loadCase(value:)"
        raw_id = leaf + "/LoadTests.swift:1:1"
        suite = "FixtureTests.LoadTests"
        events = [
            {"version": "6.4.0", "kind": "test",
             "payload": {"id": suite, "kind": "suite"}},
            {"version": "6.4.0", "kind": "test",
             "payload": {"id": raw_id, "kind": "function",
                         "isParameterized": True,
                         "sourceLocation": {
                             "fileID": "FixtureTests/LoadTests.swift",
                             "filePath": "/fixture/Tools/Fixture/Tests/LoadTests.swift",
                             "line": 1, "column": 1}}},
            *({"version": "6.4.0", "kind": "event", "payload": payload}
              for payload in ({"kind": "runStarted"},
                              {"kind": "testStarted", "testID": suite},
                              {"kind": "testStarted", "testID": raw_id},
                              {"kind": "testCaseStarted", "testID": raw_id},
                              {"kind": "testCaseEnded", "testID": raw_id},
                              {"kind": "testCaseStarted", "testID": raw_id},
                              {"kind": "testCaseEnded", "testID": raw_id},
                              {"kind": "testEnded", "testID": raw_id},
                              {"kind": "testEnded", "testID": suite},
                              {"kind": "runEnded"})),
        ]
        event_path = self.artifacts / "load-swift.events.jsonl"
        event_path.write_text("".join(json.dumps(item) + "\n" for item in events))
        result = audit.candidate_audit.structured_results(self.root).reconcile(
            [leaf], event_path, exclusions={})
        result_path = self.artifacts / "load-swift.result.json"
        self.write_json(result_path, result)
        producer_raw = self.artifacts / "load-swift.list.log"
        producer_raw.write_text("testedCommit=" + self.product_commit + "\n" +
                                leaf + "\n")
        raw = self.artifacts / "load-swift.raw.log"
        raw.write_text("testedCommit=" + self.product_commit + "\n"
                       "jobID=load-swift\nresult=passed\n"
                       "◇ Test loadCase(value:) started.\n"
                       "✔ Test loadCase(value:) with 2 test cases passed after 0.001 seconds.\n"
                       "✔ Test run with 1 test in 1 suite passed.\n")

        def item(path):
            """Bind one generated fixture artifact beneath the external root."""
            return {"path": path.name, "bytes": path.stat().st_size,
                    "sha256": self.digest(path)}

        argv = ["swift", "test", "--package-path", "Tools/Fixture",
                "--force-resolved-versions", "--jobs", "2", "--no-parallel",
                "--event-stream-version", "6.4", "--event-stream-output-path",
                str(event_path.resolve())]
        producer_argv = ["swift", "test", "list", "--package-path",
                         "Tools/Fixture", "--force-resolved-versions", "--jobs",
                         "2", "--skip-build"]
        record = {"schemaVersion": 1, "runner": "swift-structured-job",
            "jobID": "load-swift", "packagePath": "Tools/Fixture",
            "testedCommit": self.product_commit, "status": "passed",
            "exitCode": 0, "argv": argv, "command": shlex.join(argv),
            "discoveredTestIDs": [method], "passedTestIDs": [method],
            "excludedTestIDs": [], "exclusionReasons": {},
            "rawLog": item(raw), "eventStream": item(event_path),
            "eventStreamPath": str(event_path.resolve()),
            "structuredResult": item(result_path), "expectedLeaves": [leaf],
            "producer": {"testedCommit": self.product_commit,
                         "status": "passed", "exitCode": 0,
                         "argv": producer_argv,
                         "command": shlex.join(producer_argv),
                         "rawLog": item(producer_raw),
                         "discoveredTestIDs": [method],
                         "executedTestIDs": [], "expectedLeaves": [leaf],
                         "methodBindings": {method: [leaf]}}}
        path = self.artifacts / "load-swift.json"
        self.write_json(path, record)
        job = {"id": "load-swift", "runner": "swift-structured-job",
               "packagePath": "Tools/Fixture", "selectedTestIDs": [method],
               "passedTestIDs": [method], "skippedTestIDs": [],
               "skipReasons": {}}
        return path, job, event_path, result_path, leaf

    def validate(self, *, report=None, seal=None):
        """Exercise the same schema dispatcher as the release CLI."""
        return audit.validate_report(self.root, report or self.report, self.policy,
                                     seal=self.seal if seal is None else seal,
                                     evidence_root=self.artifacts)

    def test_schema_one_cannot_claim_2_0_0(self):
        """Historical schema one remains valid but cannot bypass the 2.0.0 audit."""
        historical = {"schemaVersion": 1, "releaseVersion": "2.0.0",
            "verifiedOn": "2026-12-16", "protocols": {"REST": "10"},
            "checks": self.report["checks"], "claims": self.report["claims"]}
        with self.assertRaisesRegex(ValueError, "Candidate release requires schema 2"):
            audit.validate_report(self.root, historical, self.policy)
        all_unverified = copy.deepcopy(self.report)
        all_unverified["checks"][0] = {
            "id": "build", "status": "unverified", "scope": "local source",
            "reason": "No local build", "excludedClaims": ["build"]}
        all_unverified["claims"] = []
        with self.assertRaisesRegex(ValueError, "candidateLocalGate"):
            self.validate(report=all_unverified)

    def test_complete_candidate_fixture_and_non_test_receipt(self):
        """A real candidate lineage and named P4-D1 receipt pass exact audit."""
        qualified = self.validate()["candidateAudit"]
        self.assertEqual(qualified["findings"], 2)
        self.assertEqual(qualified["passedTests"], 1)
        self.assertEqual(qualified["excludedTests"], sorted(
            [*self.exclusions, self.diagnostic_skip]))
        load_receipt, complete_load, load_path, load_stdout = (
            self.local_load_fixture())
        audit.candidate_audit.validate_local_load_receipt(
            load_receipt, self.product_commit, self.product_tree,
            self.root, self.artifacts)
        verifier_log = self.artifacts / "finite-verifier.log"
        original_verifier_log = verifier_log.read_text()
        for section, index, field, value in (
                ("checkpoints", 0, "activeOwners", 1),
                ("checkpoints", 1, "activeOwners", 1),
                ("checkpoints", 10, "queued", 9),
                ("checkpoints", 13, "queued", 1),
                ("checkpoints", 1, "completedEligibleOperations", 40_960),
                ("arms", 0, "deliberatelyBlocked", 1)):
            hollow = copy.deepcopy(complete_load)
            hollow[section][index][field] = value
            self.write_json(load_path, hollow)
            load_stdout.write_bytes(load_path.read_bytes())
            verifier_log.write_text("sourceCommit=" + self.product_commit + "\n"
                "sourceTree=" + self.product_tree + "\n"
                "reportSHA256=" + self.digest(load_path) + "\n"
                "result=passed\n")
            hollow_receipt = copy.deepcopy(load_receipt)
            for key, path in (("reliabilityReport", load_path),
                              ("stdout", load_stdout),
                              ("verifierLog", verifier_log)):
                hollow_receipt[key]["bytes"] = path.stat().st_size
                hollow_receipt[key]["sha256"] = self.digest(path)
            with self.subTest(section=section, index=index, field=field):
                with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
                    audit.candidate_audit.validate_local_load_receipt(
                        hollow_receipt, self.product_commit, self.product_tree,
                        self.root, self.artifacts)
        self.write_json(load_path, complete_load)
        load_stdout.write_bytes(load_path.read_bytes())
        verifier_log.write_text(original_verifier_log)
        manifest_path = self.artifacts / "finite-manifest.json"
        correct_manifest = json.loads(manifest_path.read_text())
        wrong_seed = copy.deepcopy(correct_manifest)
        wrong_seed["seed"] = 30
        self.write_json(manifest_path, wrong_seed)
        wrong_seed_receipt = copy.deepcopy(load_receipt)
        wrong_seed_receipt["manifest"] = {
            "path": manifest_path.name, "bytes": manifest_path.stat().st_size,
            "sha256": self.digest(manifest_path)}
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                wrong_seed_receipt, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        self.write_json(manifest_path, correct_manifest)
        root_lock = self.digest(self.root / "Package.resolved")
        self.assertNotEqual(root_lock, load_receipt["lockSHA256"])
        wrong_lock_report = copy.deepcopy(complete_load)
        wrong_lock_report["identity"]["lockSHA256"] = root_lock
        wrong_lock_manifest = copy.deepcopy(correct_manifest)
        wrong_lock_manifest["lockSHA256"] = root_lock
        self.write_json(load_path, wrong_lock_report)
        load_stdout.write_bytes(load_path.read_bytes())
        self.write_json(manifest_path, wrong_lock_manifest)
        wrong_lock_receipt = copy.deepcopy(load_receipt)
        wrong_lock_receipt["lockSHA256"] = root_lock
        for key, path in (("reliabilityReport", load_path),
                          ("stdout", load_stdout),
                          ("manifest", manifest_path)):
            wrong_lock_receipt[key]["bytes"] = path.stat().st_size
            wrong_lock_receipt[key]["sha256"] = self.digest(path)
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                wrong_lock_receipt, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        self.write_json(manifest_path, correct_manifest)
        self.write_json(load_path, complete_load)
        load_stdout.write_bytes(load_path.read_bytes())
        stale_load = copy.deepcopy(complete_load)
        stale_load["identity"]["sourceCommit"] = "f" * 40
        self.write_json(load_path, stale_load)
        load_stdout.write_bytes(load_path.read_bytes())
        for key, path in (("reliabilityReport", load_path),
                          ("stdout", load_stdout)):
            load_receipt[key]["bytes"] = path.stat().st_size
            load_receipt[key]["sha256"] = self.digest(path)
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                load_receipt, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        hollow_load = copy.deepcopy(complete_load)
        hollow_load["arms"][0]["confirmed"] = 40_960
        self.write_json(load_path, hollow_load)
        load_stdout.write_bytes(load_path.read_bytes())
        for key, path in (("reliabilityReport", load_path),
                          ("stdout", load_stdout)):
            load_receipt[key]["bytes"] = path.stat().st_size
            load_receipt[key]["sha256"] = self.digest(path)
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                load_receipt, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        wrong_week = copy.deepcopy(complete_load)
        wrong_week["weeks"][1]["learnedHeaders"] = False
        self.write_json(load_path, wrong_week)
        load_stdout.write_bytes(load_path.read_bytes())
        for key, path in (("reliabilityReport", load_path),
                          ("stdout", load_stdout)):
            load_receipt[key]["bytes"] = path.stat().st_size
            load_receipt[key]["sha256"] = self.digest(path)
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                load_receipt, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        wrong_fault = copy.deepcopy(complete_load)
        wrong_fault["faults"][2]["terminalRejected"] = 0
        wrong_fault["faults"][2]["terminalUncertain"] = 1
        self.write_json(load_path, wrong_fault)
        load_stdout.write_bytes(load_path.read_bytes())
        for key, path in (("reliabilityReport", load_path),
                          ("stdout", load_stdout)):
            load_receipt[key]["bytes"] = path.stat().st_size
            load_receipt[key]["sha256"] = self.digest(path)
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                load_receipt, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        false_send = copy.deepcopy(complete_load)
        false_send["faults"][2]["peerSends"] = 1
        self.write_json(load_path, false_send)
        load_stdout.write_bytes(load_path.read_bytes())
        for key, path in (("reliabilityReport", load_path),
                          ("stdout", load_stdout)):
            load_receipt[key]["bytes"] = path.stat().st_size
            load_receipt[key]["sha256"] = self.digest(path)
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                load_receipt, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        self.write_json(load_path, complete_load)
        load_stdout.write_bytes(load_path.read_bytes())
        for key, path in (("reliabilityReport", load_path),
                          ("stdout", load_stdout)):
            load_receipt[key]["bytes"] = path.stat().st_size
            load_receipt[key]["sha256"] = self.digest(path)
        no_verifier = copy.deepcopy(load_receipt)
        no_verifier.pop("verifierLog")
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                no_verifier, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        verifier_script = self.artifacts / "finite-verifier.py"
        original_script = verifier_script.read_bytes()
        verifier_script.write_bytes(b"#!/usr/bin/env python3\nprint('pretend pass')\n")
        substitute_manifest = copy.deepcopy(correct_manifest)
        substitute_manifest["verifierSHA256"] = self.digest(verifier_script)
        self.write_json(manifest_path, substitute_manifest)
        swapped_verifier = copy.deepcopy(load_receipt)
        for key, path in (("manifest", manifest_path),
                          ("verifierScript", verifier_script)):
            swapped_verifier[key] = {"path": path.name,
                "bytes": path.stat().st_size, "sha256": self.digest(path)}
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                swapped_verifier, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        verifier_script.write_bytes(original_script)
        self.write_json(manifest_path, correct_manifest)
        swapped_executable = copy.deepcopy(load_receipt)
        executable = self.artifacts / "finite-runner.bin"
        executable.write_bytes(b"different executable with the same claimed run\n")
        swapped_executable["executable"] = {
            "path": executable.name, "bytes": executable.stat().st_size,
            "sha256": self.digest(executable)}
        swapped_executable["executableSHA256"] = self.digest(executable)
        with self.assertRaisesRegex(ValueError, "candidateLocalLoad"):
            audit.candidate_audit.validate_local_load_receipt(
                swapped_executable, self.product_commit, self.product_tree,
                self.root, self.artifacts)
        structure = audit.candidate_audit.validate_structure(
            self.root, self.report, self.policy)
        self.assertEqual([item["findingID"] for item in
                          structure["negativeMatrix"]["results"]],
                         ["AC-R01", "P4-D1"])
        original_line = json.loads(self.line.read_text())
        changed_line = copy.deepcopy(original_line)
        changed_line["migration"]["tamperedAfterTesting"] = True
        self.write_json(self.line, changed_line)
        self.git("add", "Docs/Release/release-line.json")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "unqualified API decision change")
        altered = copy.deepcopy(self.seal)
        altered["candidateCommit"] = self.git("rev-parse", "HEAD")
        altered["candidateTree"] = self.git("rev-parse", "HEAD^{tree}")
        altered["documentationDiff"]["Docs/Release/release-line.json"] = (
            self.digest(self.line))
        with self.assertRaisesRegex(ValueError, "candidateSealDocumentation"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, altered, structure)
        self.write_json(self.line, original_line)
        parity = self.root / "Docs" / "Release" / "parity-snapshot.json"
        self.write_json(parity, {"unreviewed": True})
        self.git("add", "Docs/Release/release-line.json",
                 "Docs/Release/parity-snapshot.json")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "unqualified parity snapshot change")
        altered["candidateCommit"] = self.git("rev-parse", "HEAD")
        altered["candidateTree"] = self.git("rev-parse", "HEAD^{tree}")
        altered["documentationDiff"].pop("Docs/Release/release-line.json")
        altered["documentationDiff"]["Docs/Release/parity-snapshot.json"] = (
            self.digest(parity))
        with self.assertRaisesRegex(ValueError, "candidateSealDocumentation"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, altered, structure)

    def test_required_test_id_and_row_cannot_be_withheld(self):
        """Independent policy IDs reject a missing passed test or finding row."""
        missing_test = copy.deepcopy(self.report)
        inventory = copy.deepcopy(self.inventory)
        inventory["passedTestIDs"] = []
        self.write_json(self.inventory_path, inventory)
        missing_test["candidateAudit"]["testInventory"]["sha256"] = self.digest(self.inventory_path)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(report=missing_test)
        self.write_json(self.inventory_path, self.inventory)
        missing_row = copy.deepcopy(self.report)
        ledger = copy.deepcopy(self.ledger)
        ledger["findings"].pop()
        self.write_json(self.ledger_path, ledger)
        missing_row["candidateAudit"]["coverageLedger"]["sha256"] = self.digest(self.ledger_path)
        with self.assertRaisesRegex(ValueError, "candidateFindings"):
            self.validate(report=missing_row)
        contracted = copy.deepcopy(self.policy)
        contracted["candidateAudit"]["requiredFindingIDs"] = ["AC-R01"]
        contracted["candidateAudit"]["requiredTestIDs"] = []
        with self.assertRaisesRegex(ValueError, "candidatePolicyPinned"):
            audit.validate_report(self.root, missing_row, contracted,
                                  seal=self.seal,
                                  evidence_root=self.artifacts)
        misplaced_validator = copy.deepcopy(self.policy)
        misplaced_validator["candidateAudit"]["requiredValidatorTestIDs"] = [
            self.test_id]
        with self.assertRaisesRegex(ValueError, "candidatePolicyPinned"):
            audit.candidate_audit.policy_block(misplaced_validator)

    def test_disjoint_job_inventory_rejects_duplicate_or_omitted_tests(self):
        """One named test belongs to exactly one passed inventory job."""
        self.assertEqual(set(self.inventory["excludedTestIDs"]),
                         {*self.exclusions, self.diagnostic_skip})
        for mutation in ("missing root opt-in", "misplaced Python skip"):
            with self.subTest(root_exclusion=mutation):
                changed = copy.deepcopy(self.inventory)
                root_gate = next(gate for gate in changed["candidateGateJobs"]
                                 if gate["id"] == "root-default-test")
                root_gate["testIDs"] = list(root_gate["testIDs"])
                if mutation == "missing root opt-in":
                    root_gate["testIDs"].remove(self.optin_one)
                else:
                    root_gate["testIDs"].append(self.diagnostic_skip)
                self.write_json(self.inventory_path, changed)
                report = copy.deepcopy(self.report)
                report["candidateAudit"]["testInventory"]["sha256"] = (
                    self.digest(self.inventory_path))
                with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
                    audit.candidate_audit.validate_structure(
                        self.root, report, self.policy)
        self.write_json(self.inventory_path, self.inventory)
        native_gate = next(gate for gate in self.gate_jobs if gate["id"] ==
                           "root-native-test")
        native_list = next(gate for gate in self.gate_jobs if gate["id"] ==
                           "root-native-list")
        gate_record = json.loads((self.artifacts / "root-native-test.json").read_text())
        list_info = audit.candidate_audit.validate_gate_receipt(
            self.root, self.artifacts / "root-native-list.json", native_list,
            self.product_commit, self.artifacts, self.exclusions)
        gate_info = audit.candidate_audit.validate_gate_receipt(
            self.root, self.artifacts / "root-native-test.json", native_gate,
            self.product_commit, self.artifacts, self.exclusions)
        audit.candidate_audit.validate_root_leaf_sets(
            list_info, gate_info, copy.deepcopy(gate_info))
        incomplete_default = copy.deepcopy(gate_info)
        incomplete_default["leaves"].remove(
            next(iter(incomplete_default["leaves"])))
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            audit.candidate_audit.validate_root_leaf_sets(
                list_info, gate_info, incomplete_default)
        fewer_root_cases = copy.deepcopy(gate_info)
        fewer_root_cases["caseCounts"][self.native_leaf] += 1
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            audit.candidate_audit.validate_root_leaf_sets(
                list_info, gate_info, fewer_root_cases)
        tap_leaves = [{"displayName": "first"}, {"displayName": "second"}]
        tap = ["TAP version 13", "ok 1 - first", "ok 2 - second", "1..2",
               "# tests 2", "# pass 2", "# fail 0", "# cancelled 0",
               "# skipped 0", "# todo 0"]
        audit.candidate_audit.validate_tap_summary(tap, tap_leaves)
        for replacement in ("not ok 2 - second", "# fail 1", "# skipped 1",
                            "# pass 1"):
            with self.subTest(tap=replacement), self.assertRaisesRegex(
                    ValueError, "candidateTestInventory"):
                changed = list(tap)
                changed[changed.index({"not ok 2 - second": "ok 2 - second",
                                       "# fail 1": "# fail 0",
                                       "# skipped 1": "# skipped 0",
                                       "# pass 1": "# pass 2"}[replacement])] = replacement
                audit.candidate_audit.validate_tap_summary(changed, tap_leaves)
        for extra in ("# fail 1", "# skipped 1", "# pass 2", "1..3"):
            with self.subTest(tap_extra=extra), self.assertRaisesRegex(
                    ValueError, "candidateTestInventory"):
                audit.candidate_audit.validate_tap_summary(
                    tap + [extra], tap_leaves)
        structured_job = {"id": "root-native", "runner": "swift-structured-gate",
                          "selectedTestIDs": self.test_ids,
                          "passedTestIDs": [self.test_id],
                          "skippedTestIDs": sorted(self.exclusions),
                          "skipReasons": self.exclusions}
        structured_receipt = {"schemaVersion": 1, "runner": "swift-structured-gate",
            "jobID": "root-native", "testedCommit": self.product_commit,
            "status": "passed", "exitCode": 0,
            "gateReceiptID": "gate-root-native-test",
            "gateReceiptSHA256": self.receipts["gate-root-native-test"]["sha256"],
            "selectedTestIDs": self.test_ids,
            "passedTestIDs": [self.test_id],
            "excludedTestIDs": sorted(self.exclusions),
            "exclusionReasons": self.exclusions,
            "rawLog": gate_record["rawLog"],
            "structuredResult": gate_record["structuredResult"]}
        structured_path = self.artifacts / "root-structured.json"
        self.write_json(structured_path, structured_receipt)
        self.assertEqual(audit.candidate_audit.validate_structured_root_job(
            structured_path, structured_job, self.product_commit,
            "gate-root-native-test", self.receipts["gate-root-native-test"],
            gate_info, list_info), set(self.native_leaves.values()))
        incomplete = copy.deepcopy(structured_receipt)
        incomplete["passedTestIDs"] = []
        self.write_json(structured_path, incomplete)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_structured_root_job(
                structured_path, structured_job, self.product_commit,
                "gate-root-native-test", self.receipts["gate-root-native-test"],
                gate_info, list_info)
        foreign_gate = copy.deepcopy(structured_receipt)
        foreign_gate["gateReceiptSHA256"] = "f" * 64
        self.write_json(structured_path, foreign_gate)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_structured_root_job(
                structured_path, structured_job, self.product_commit,
                "gate-root-native-test", self.receipts["gate-root-native-test"],
                gate_info, list_info)
        hollow_gate = copy.deepcopy(structured_receipt)
        hollow_gate["rawLog"] = {}
        self.write_json(structured_path, hollow_gate)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_structured_root_job(
                structured_path, structured_job, self.product_commit,
                "gate-root-native-test", self.receipts["gate-root-native-test"],
                gate_info, list_info)
        swift_path, swift_job, swift_events, swift_result, swift_leaf = (
            self.structured_swift_fixture())
        self.assertEqual(audit.candidate_audit.validate_structured_swift_job(
            self.root, swift_path, swift_job, self.product_commit,
            self.artifacts), {swift_leaf})
        original_events = swift_events.read_text()
        result_before = json.loads(swift_result.read_text())
        self.assertEqual(result_before["counts"]["cases"], 2)
        wrong_result = copy.deepcopy(result_before)
        wrong_result["leaves"][swift_leaf]["caseCount"] = 1
        self.write_json(swift_result, wrong_result)
        swift_record = json.loads(swift_path.read_text())
        swift_record["structuredResult"] = {"path": swift_result.name,
            "bytes": swift_result.stat().st_size,
            "sha256": self.digest(swift_result)}
        self.write_json(swift_path, swift_record)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_structured_swift_job(
                self.root, swift_path, swift_job, self.product_commit,
                self.artifacts)
        paired = [json.loads(line) for line in original_events.splitlines()]
        first_start = next(index for index, entry in enumerate(paired)
                           if entry.get("payload", {}).get("kind") ==
                           "testCaseStarted")
        del paired[first_start:first_start + 2]
        swift_events.write_text("".join(json.dumps(item) + "\n"
                                       for item in paired))
        one_case = audit.candidate_audit.structured_results(self.root).reconcile(
            [swift_leaf], swift_events, exclusions={})
        self.assertEqual(one_case["counts"]["cases"], 1)
        self.write_json(swift_result, one_case)
        swift_record["structuredResult"] = {"path": swift_result.name,
            "bytes": swift_result.stat().st_size,
            "sha256": self.digest(swift_result)}
        swift_record["eventStream"] = {"path": swift_events.name,
            "bytes": swift_events.stat().st_size,
            "sha256": self.digest(swift_events)}
        self.write_json(swift_path, swift_record)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_structured_swift_job(
                self.root, swift_path, swift_job, self.product_commit,
                self.artifacts)
        swift_events.write_text(original_events)
        self.write_json(swift_result, result_before)
        records = [json.loads(line) for line in original_events.splitlines()]
        records.pop(next(index for index, entry in enumerate(records)
                         if entry.get("payload", {}).get("kind") ==
                         "testCaseEnded"))
        swift_events.write_text("".join(json.dumps(item) + "\n"
                                       for item in records))
        swift_record["structuredResult"] = {"path": swift_result.name,
            "bytes": swift_result.stat().st_size,
            "sha256": self.digest(swift_result)}
        swift_record["eventStream"] = {"path": swift_events.name,
            "bytes": swift_events.stat().st_size,
            "sha256": self.digest(swift_events)}
        self.write_json(swift_path, swift_record)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_structured_swift_job(
                self.root, swift_path, swift_job, self.product_commit,
                self.artifacts)
        python_methods = ["Tools/ci/test_example.py::test_alpha",
                          "Tools/ci/test_example.py::test_beta",
                          "Tools/ci/test_example.py::test_gamma"]
        displays = ["test_alpha (test_example.Example.test_alpha)",
                    "test_beta (test_example.Example.test_beta)",
                    "test_gamma (test_example.Example.test_gamma)"]
        python_raw = self.artifacts / "ci-selected.raw.log"
        python_text = ("testedCommit=" + self.product_commit + "\n" +
                       displays[0] + " ... ok\n" +
                       displays[1] + "\nfixture stdout\nok\n" +
                       displays[2] + "\nLinux only. ... skipped 'requires Linux'\n" +
                       "Ran 3 tests in 0.001s\n\nOK (skipped=1)\n")
        python_raw.write_text(python_text)
        python_skips = {python_methods[2]: "requires Linux"}
        python_job = {"id": "ci-python", "selectedTestIDs": python_methods,
                      "passedTestIDs": python_methods[:2],
                      "skippedTestIDs": [python_methods[2]],
                      "skipReasons": python_skips}
        python_record = {"schemaVersion": 1, "jobID": "ci-python",
            "testedCommit": self.product_commit, "status": "passed",
            "exitCode": 0, "runner": "python-unittest",
            "command": "python3 -m unittest discover -s Tools/ci -v",
            "discoveredTestIDs": python_methods,
            "passedTestIDs": python_methods[:2],
            "excludedTestIDs": [python_methods[2]],
            "exclusionReasons": python_skips,
            "leaves": [{"leafID": method + "#1", "methodID": method,
                        "displayName": display,
                        "status": "skipped" if index == 2 else "passed",
                        **({"reason": "requires Linux"} if index == 2 else {})}
                       for index, (method, display) in enumerate(
                           zip(python_methods, displays))],
            "rawLog": {"path": python_raw.name,
                       "bytes": python_raw.stat().st_size,
                       "sha256": self.digest(python_raw)}}
        python_path = self.artifacts / "ci-selected.json"
        self.write_json(python_path, python_record)
        self.assertEqual(len(audit.candidate_audit.validate_job_receipt(
            python_path, python_job, self.product_commit,
            self.artifacts)), 3)
        wrong_python = copy.deepcopy(python_record)
        wrong_python["exclusionReasons"][python_methods[2]] = "unreviewed skip"
        self.write_json(python_path, wrong_python)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_job_receipt(
                python_path, python_job, self.product_commit,
                self.artifacts)
        fake_terminal = python_text.replace(
            "\nfixture stdout\nok\n", "\nfixture stdout\nok\nFAIL\n")
        fake_terminal = fake_terminal.replace(
            "\nOK (skipped=1)\n", "\nFAILED (failures=1)\n")
        python_raw.write_text(fake_terminal)
        wrong_python = copy.deepcopy(python_record)
        wrong_python["rawLog"] = {"path": python_raw.name,
            "bytes": python_raw.stat().st_size,
            "sha256": self.digest(python_raw)}
        self.write_json(python_path, wrong_python)
        self.assertIsNone(audit.candidate_audit.unittest_outcome(
            fake_terminal.splitlines(), displays[1]))
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_job_receipt(
                python_path, python_job, self.product_commit,
                self.artifacts)
        python_raw.write_text(python_text.replace("\nfixture stdout\nok\n",
                                                  "\nfixture stdout\n"))
        missing_terminal = copy.deepcopy(python_record)
        missing_terminal["rawLog"] = {"path": python_raw.name,
            "bytes": python_raw.stat().st_size,
            "sha256": self.digest(python_raw)}
        self.write_json(python_path, missing_terminal)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            audit.candidate_audit.validate_job_receipt(
                python_path, python_job, self.product_commit,
                self.artifacts)
        positive_raw = self.artifacts / "positive.raw.log"
        positive_receipt_path = self.artifacts / "positive.log"
        original_raw = positive_raw.read_text()
        original_receipt = json.loads(positive_receipt_path.read_text())

        def positive_with_line(replacement):
            """Bind one changed Swift pass line to exact nested and seal hashes."""
            positive_raw.write_text(original_raw.replace(
                "✔ Test testSuccess() passed after 0.001 seconds.",
                replacement))
            receipt = copy.deepcopy(original_receipt)
            receipt["rawLog"] = {"path": positive_raw.name,
                                 "bytes": positive_raw.stat().st_size,
                                 "sha256": self.digest(positive_raw)}
            self.write_json(positive_receipt_path, receipt)
            seal = copy.deepcopy(self.seal)
            seal["receiptIndex"]["positive"] = {
                "path": positive_receipt_path.name,
                "bytes": positive_receipt_path.stat().st_size,
                "sha256": self.digest(positive_receipt_path)}
            return seal

        parameterized = positive_with_line(
            "✔ Test testSuccess() with 2 test cases passed after 0.001 seconds.")
        self.assertEqual(self.validate(seal=parameterized)["candidateAudit"]["findings"], 2)
        zero_cases = positive_with_line(
            "✔ Test testSuccess() with 0 test cases passed after 0.001 seconds.")
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(seal=zero_cases)
        duplicate_case = positive_with_line(
            "✔ Test testSuccess() with 2 test cases passed after 0.001 seconds.\n"
            "✔ Test testSuccess() with 2 test cases passed after 0.001 seconds.")
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(seal=duplicate_case)
        positive_raw.write_text(original_raw)
        self.write_json(positive_receipt_path, original_receipt)
        reasonless = copy.deepcopy(self.report)
        inventory = copy.deepcopy(self.inventory)
        inventory["exclusionReasons"].pop(self.optin_one)
        self.write_json(self.inventory_path, inventory)
        reasonless["candidateAudit"]["testInventory"]["sha256"] = (
            self.digest(self.inventory_path))
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(report=reasonless)
        self.write_json(self.inventory_path, self.inventory)
        skip_as_pass = copy.deepcopy(self.report)
        inventory = copy.deepcopy(self.inventory)
        inventory["passedTestIDs"] = self.test_ids
        inventory["excludedTestIDs"] = []
        inventory["exclusionReasons"] = {}
        self.write_json(self.inventory_path, inventory)
        skip_as_pass["candidateAudit"]["testInventory"]["sha256"] = (
            self.digest(self.inventory_path))
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(report=skip_as_pass)
        self.write_json(self.inventory_path, self.inventory)
        for field, mutate in (
            ("selected", lambda item: item["selectedTestIDs"].remove(self.optin_one)),
            ("reason", lambda item: item["skipReasons"].update({self.optin_one: "unreviewed"})),
            ("unexpected", lambda item: (item["passedTestIDs"].remove(self.test_id),
                                            item["skippedTestIDs"].append(self.test_id),
                                            item["skipReasons"].update({self.test_id: "new skip"}))),
        ):
            changed = copy.deepcopy(self.inventory)
            mutate(changed["jobs"][0])
            self.write_json(self.inventory_path, changed)
            altered = copy.deepcopy(self.report)
            altered["candidateAudit"]["testInventory"]["sha256"] = (
                self.digest(self.inventory_path))
            with self.subTest(field=field), self.assertRaisesRegex(
                    ValueError, "candidateTestInventory"):
                self.validate(report=altered)
        self.write_json(self.inventory_path, self.inventory)
        native_path = self.artifacts / "root-native-test.json"
        native_original = json.loads(native_path.read_text())
        native_missing = copy.deepcopy(native_original)
        native_missing["excludedLeaves"].pop(self.native_leaves[self.optin_two])
        self.write_json(native_path, native_missing)
        stale_native = copy.deepcopy(self.seal)
        stale_native["receiptIndex"]["gate-root-native-test"] = {
            "path": native_path.name, "bytes": native_path.stat().st_size,
            "sha256": self.digest(native_path)}
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(seal=stale_native)
        self.write_json(native_path, native_original)
        default_raw = self.artifacts / "root-default-test.raw.log"
        default_path = self.artifacts / "root-default-test.json"
        default_original_raw = default_raw.read_text()
        default_original = json.loads(default_path.read_text())
        default_raw.write_text(default_original_raw.replace(
            "➜ Test testOptInTwo() skipped.\n", ""))
        default_missing = copy.deepcopy(default_original)
        default_missing["rawLog"] = {"path": default_raw.name,
            "bytes": default_raw.stat().st_size,
            "sha256": self.digest(default_raw)}
        self.write_json(default_path, default_missing)
        stale_default = copy.deepcopy(self.seal)
        stale_default["receiptIndex"]["gate-root-default-test"] = {
            "path": default_path.name, "bytes": default_path.stat().st_size,
            "sha256": self.digest(default_path)}
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(seal=stale_default)
        default_raw.write_text(default_original_raw)
        self.write_json(default_path, default_original)
        default_raw.write_text(default_original_raw.replace(
            "✔ Test testSuccess() passed after 0.001 seconds.\n", ""))
        without_human_pass = copy.deepcopy(default_original)
        without_human_pass["rawLog"] = {
            "path": default_raw.name, "bytes": default_raw.stat().st_size,
            "sha256": self.digest(default_raw)}
        self.write_json(default_path, without_human_pass)
        witnessed = copy.deepcopy(self.seal)
        witnessed["receiptIndex"]["gate-root-default-test"] = {
            "path": default_path.name, "bytes": default_path.stat().st_size,
            "sha256": self.digest(default_path)}
        self.assertEqual(self.validate(seal=witnessed)["candidateAudit"]["findings"], 2)
        default_raw.write_text(default_original_raw)
        self.write_json(default_path, default_original)
        producer_raw = self.artifacts / "root-default-list.stdout"
        original_producer = producer_raw.read_text()
        producer_raw.write_text(original_producer.replace(
            self.native_leaves[self.optin_one] + "\n", ""))
        missing_producer = copy.deepcopy(default_original)
        missing_producer["producer"]["rawLog"] = {
            "path": producer_raw.name, "bytes": producer_raw.stat().st_size,
            "sha256": self.digest(producer_raw)}
        self.write_json(default_path, missing_producer)
        stale_default["receiptIndex"]["gate-root-default-test"] = {
            "path": default_path.name, "bytes": default_path.stat().st_size,
            "sha256": self.digest(default_path)}
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(seal=stale_default)
        producer_raw.write_text(original_producer)
        self.write_json(default_path, default_original)
        default_events = self.artifacts / "root-default-events.jsonl"
        original_events = default_events.read_text()
        changed_events = [json.loads(line) for line in original_events.splitlines()]
        for entry in changed_events:
            payload = entry.get("payload", {})
            if entry.get("kind") == "test" and payload.get("kind") == "function" and \
                    "testOptInOne" in payload.get("id", ""):
                payload["sourceLocation"]["filePath"] = "/fixture/Tests/OtherTests.swift"
        default_events.write_text("".join(json.dumps(item) + "\n"
                                          for item in changed_events))
        wrong_source = copy.deepcopy(default_original)
        wrong_source["eventStream"] = {
            "path": default_events.name, "bytes": default_events.stat().st_size,
            "sha256": self.digest(default_events)}
        self.write_json(default_path, wrong_source)
        stale_default["receiptIndex"]["gate-root-default-test"] = {
            "path": default_path.name, "bytes": default_path.stat().st_size,
            "sha256": self.digest(default_path)}
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(seal=stale_default)
        default_events.write_text(original_events)
        self.write_json(default_path, default_original)
        duplicate = copy.deepcopy(self.report)
        inventory = copy.deepcopy(self.inventory)
        inventory["jobs"].append({"id": "swift-again", "status": "passed",
                                  "selectedTestIDs": [self.test_id],
                                  "passedTestIDs": [self.test_id],
                                  "skippedTestIDs": [], "skipReasons": {},
                                  "receiptID": "positive"})
        self.write_json(self.inventory_path, inventory)
        duplicate["candidateAudit"]["testInventory"]["sha256"] = self.digest(
            self.inventory_path)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(report=duplicate)
        omitted = copy.deepcopy(self.report)
        inventory = copy.deepcopy(self.inventory)
        inventory["jobs"] = []
        self.write_json(self.inventory_path, inventory)
        omitted["candidateAudit"]["testInventory"]["sha256"] = self.digest(
            self.inventory_path)
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(report=omitted)
        self.write_json(self.inventory_path, self.inventory)
        source = self.root / "Tests" / "FooTests.swift"
        source.write_text("// @Test func testSuccess() {}\nfunc testSuccess() {}\n")
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate()
        source.write_text(self.source_text)
        job_path = self.artifacts / "positive.log"
        original = json.loads(job_path.read_text())
        stale = copy.deepcopy(original)
        stale["testedCommit"] = "f" * 40
        self.write_json(job_path, stale)
        altered = copy.deepcopy(self.seal)
        altered["receiptIndex"]["positive"] = {
            "path": job_path.name, "bytes": job_path.stat().st_size,
            "sha256": self.digest(job_path)}
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(seal=altered)
        self.write_json(job_path, original)
        raw = self.artifacts / "positive.raw.log"
        raw.write_text("testedCommit=" + "f" * 40 + "\n"
                       "◇ Test testSuccess() started.\n"
                       "✔ Test testSuccess() passed after 0.001 seconds.\n"
                       "✔ Test run with 1 test in 1 suite passed.\n")
        changed = copy.deepcopy(original)
        changed["rawLog"] = {"path": raw.name, "bytes": raw.stat().st_size,
                             "sha256": self.digest(raw)}
        self.write_json(job_path, changed)
        altered["receiptIndex"]["positive"] = {
            "path": job_path.name, "bytes": job_path.stat().st_size,
            "sha256": self.digest(job_path)}
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(seal=altered)
        raw.write_text("testedCommit=" + self.product_commit + "\n"
                       "◇ Test testSuccess() started.\n")
        changed["rawLog"] = {"path": raw.name, "bytes": raw.stat().st_size,
                             "sha256": self.digest(raw)}
        self.write_json(job_path, changed)
        altered["receiptIndex"]["positive"] = {
            "path": job_path.name, "bytes": job_path.stat().st_size,
            "sha256": self.digest(job_path)}
        with self.assertRaisesRegex(ValueError, "candidateTestInventory"):
            self.validate(seal=altered)
        helper = self.root / "Tests" / "HelperTests.py"
        helper.write_text("def test_fake():\n    pass\n")
        self.assertFalse(audit.candidate_audit.declared_test_method(
            helper, "test_fake"))
        commented = self.root / "Browser" / "fake.test.mjs"
        commented.parent.mkdir()
        commented.write_text('// test("fake leaf", () => {})\n')
        self.assertFalse(audit.candidate_audit.declared_test_method(
            commented, "fake leaf"))

    def test_candidate_hash_api_decision_and_control_cannot_disappear(self):
        """Identity, reviewed major decision and one negative control are mandatory."""
        foreign = copy.deepcopy(self.report)
        foreign["candidateAudit"]["testedProductCommit"] = "f" * 40
        with self.assertRaisesRegex(ValueError, "candidateIdentity"):
            self.validate(report=foreign)
        no_api = copy.deepcopy(self.report)
        no_api["candidateAudit"].pop("apiDecision")
        with self.assertRaisesRegex(ValueError, "candidateAPI"):
            self.validate(report=no_api)
        no_control = copy.deepcopy(self.report)
        ledger = copy.deepcopy(self.ledger)
        ledger["findings"][0]["negativeControl"]["receiptIDs"] = []
        self.write_json(self.ledger_path, ledger)
        no_control["candidateAudit"]["coverageLedger"]["sha256"] = self.digest(self.ledger_path)
        with self.assertRaisesRegex(ValueError, "candidateNegativeControl"):
            self.validate(report=no_control)

    def test_negative_control_disposition_names_ledger_evidence(self):
        """Old behavior claims and unknown kinds cannot pass as ledger controls."""
        for disposition in ("observed_rejected_behavior", "unrecognized_control"):
            with self.subTest(disposition=disposition):
                ledger = copy.deepcopy(self.ledger)
                ledger["findings"][0]["negativeControl"]["disposition"] = disposition
                self.write_json(self.ledger_path, ledger)
                changed = copy.deepcopy(self.report)
                changed["candidateAudit"]["coverageLedger"]["sha256"] = self.digest(
                    self.ledger_path)
                with self.assertRaisesRegex(ValueError, "candidateNegativeControl"):
                    audit.candidate_audit.validate_structure(
                        self.root, changed, self.policy)

    def test_finding_receipt_must_own_its_bound_test(self):
        """A passed test in another disjoint job cannot support a finding row."""
        ledger = copy.deepcopy(self.ledger)
        ledger["findings"][0]["verification"]["receiptIDs"] = ["python-diagnostic"]
        self.write_json(self.ledger_path, ledger)
        changed = copy.deepcopy(self.report)
        changed["candidateAudit"]["coverageLedger"]["sha256"] = self.digest(
            self.ledger_path)
        with self.assertRaisesRegex(ValueError, "candidateVerification"):
            audit.candidate_audit.validate_structure(self.root, changed, self.policy)

    def test_phase4_documentation_requires_exact_independent_review(self):
        """A behavior test or substituted review cannot certify the wording correction."""
        block = {"nonTestReceiptTypes": {"P4-D2": "phase4-documentation-review"}}
        valid = {"kind": "non_test", "receiptType": "phase4-documentation-review",
                 "receiptIDs": [audit.candidate_audit.PHASE4_DOC_REVIEW_ID]}
        audit.candidate_audit.checked_non_test_verification("P4-D2", valid, block)
        for changed in ({**valid, "receiptType": "selector-provenance"},
                        {**valid, "receiptIDs": ["job-root-native"]},
                        {**valid, "receiptIDs": []}):
            with self.subTest(changed=changed), self.assertRaisesRegex(ValueError, "candidateNonTest"):
                audit.candidate_audit.checked_non_test_verification("P4-D2", changed, block)
        review = self.artifacts / "phase4-review.md"
        review.write_bytes(b"independent Phase 4 wording review\n")
        expected = self.digest(review)
        with patch.object(audit.candidate_audit, "PHASE4_DOC_REVIEW_SHA256", expected):
            audit.candidate_audit.validate_phase4_documentation_receipt(review)
            review.write_bytes(b"substituted text\n")
            with self.assertRaisesRegex(ValueError, "candidateNonTest"):
                audit.candidate_audit.validate_phase4_documentation_receipt(review)

    def test_pending_defect_and_unreviewed_api_baseline_cannot_pass(self):
        """A passed local row and local API decision both need closed review state."""
        pending = copy.deepcopy(self.report)
        ledger = copy.deepcopy(self.ledger)
        ledger["findings"][0]["pendingLocalDefect"] = True
        self.write_json(self.ledger_path, ledger)
        pending["candidateAudit"]["coverageLedger"]["sha256"] = self.digest(
            self.ledger_path)
        with self.assertRaisesRegex(ValueError, "candidateFindingStatus"):
            self.validate(report=pending)
        self.write_json(self.ledger_path, self.ledger)
        unreviewed = copy.deepcopy(self.report)
        original_review = json.loads(self.review_path.read_text())
        review = copy.deepcopy(original_review)
        review["hostedSwift641"] = {"status": "reviewed",
            "authoritativeBaselineTag": "v1.1.69",
            "receiptID": "api-decision"}
        self.write_json(self.review_path, review)
        unreviewed["candidateAudit"]["apiDecision"]["review"]["sha256"] = (
            self.digest(self.review_path))
        with self.assertRaisesRegex(ValueError, "candidateAPI"):
            self.validate(report=unreviewed)
        self.write_json(self.review_path, original_review)
        api_path = self.artifacts / "api-decision.log"
        stale_api = json.loads(api_path.read_text())
        stale_api["testedCommit"] = "f" * 40
        self.write_json(api_path, stale_api)
        altered = copy.deepcopy(self.seal)
        altered["receiptIndex"]["api-decision"] = {
            "path": api_path.name, "bytes": api_path.stat().st_size,
            "sha256": self.digest(api_path)}
        with self.assertRaisesRegex(ValueError, "candidateAPIReceipt"):
            self.validate(seal=altered)

    def test_correction_ancestry_and_observation_receipt_are_required(self):
        """A hex-like correction and a synthetic unobserved receipt cannot qualify."""
        structure = audit.candidate_audit.validate_structure(
            self.root, self.report, self.policy)
        foreign = copy.deepcopy(structure)
        foreign["correctiveCommits"] = ["f" * 40]
        with self.assertRaisesRegex(ValueError, "candidateSealAncestry"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, self.seal, foreign)
        wrong_base = copy.deepcopy(self.seal)
        wrong_base["approvedBase"] = "f" * 40
        with self.assertRaisesRegex(ValueError, "candidateSealAncestry"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, wrong_base, structure)
        observation = self.artifacts / "negative.log"
        original_observation = observation.read_text()
        observation.write_text("Unstructured claimed rejection\n")
        altered = copy.deepcopy(self.seal)
        altered["receiptIndex"]["negative"] = {
            "path": observation.name, "bytes": observation.stat().st_size,
            "sha256": self.digest(observation)}
        with self.assertRaisesRegex(ValueError, "candidateNegativeControl"):
            self.validate(seal=altered)
        observation.write_text(original_observation)
        aggregate_raw = self.artifacts / "aggregate-mutations.raw.json"
        aggregate_raw.write_text('{"filler":"claimed aggregate pass"}\n')
        aggregate_receipt = self.artifacts / "aggregate-negative-matrix.json"
        aggregate = json.loads(aggregate_receipt.read_text())
        aggregate["rawLog"] = {"path": aggregate_raw.name,
                               "bytes": aggregate_raw.stat().st_size,
                               "sha256": self.digest(aggregate_raw)}
        self.write_json(aggregate_receipt, aggregate)
        filler = copy.deepcopy(self.seal)
        filler["receiptIndex"]["aggregate-negative-matrix"] = {
            "path": aggregate_receipt.name,
            "bytes": aggregate_receipt.stat().st_size,
            "sha256": self.digest(aggregate_receipt)}
        with self.assertRaisesRegex(ValueError, "candidateNegativeMatrix"):
            self.validate(seal=filler)
        source = self.root / "Sources" / "DiscordFoo" / "Foo.swift"
        source.write_text("public struct Foo {}\n")
        self.git("add", "Sources/DiscordFoo/Foo.swift")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "unqualified source change")
        untested = copy.deepcopy(self.seal)
        untested["candidateCommit"] = self.git("rev-parse", "HEAD")
        untested["candidateTree"] = self.git("rev-parse", "HEAD^{tree}")
        untested["documentationDiff"]["Sources/DiscordFoo/Foo.swift"] = (
            self.digest(source))
        with self.assertRaisesRegex(ValueError, "candidateSealDocumentation"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, untested, structure)

    def test_missing_or_foreign_external_seal_rejects(self):
        """A report cannot provide its own final commit or silently omit its seal."""
        with self.assertRaisesRegex(ValueError, "candidateSeal"):
            audit.validate_report(self.root, self.report, self.policy,
                                  seal=None, evidence_root=self.artifacts)
        foreign = copy.deepcopy(self.seal)
        foreign["candidateCommit"] = "f" * 40
        with self.assertRaisesRegex(ValueError, "candidateSealIdentity"):
            self.validate(seal=foreign)
        stale_policy = copy.deepcopy(self.seal)
        stale_policy["policySHA256"] = "f" * 64
        with self.assertRaisesRegex(ValueError, "candidateSealPolicy"):
            self.validate(seal=stale_policy)
        missing_final_docs = copy.deepcopy(self.seal)
        missing_final_docs.pop("finalDocumentationReceipt")
        with self.assertRaisesRegex(ValueError, "candidateFinalDocumentation"):
            self.validate(seal=missing_final_docs)
        path_only = copy.deepcopy(self.report)
        path_only["checks"][0]["evidence"] = [
            path_only["checks"][0]["evidence"][0]]
        with self.assertRaisesRegex(ValueError, "candidateCheckEvidence"):
            self.validate(report=path_only)
        check_path = self.artifacts / "check-build.json"
        original_check = json.loads(check_path.read_text())
        stale_check = copy.deepcopy(original_check)
        stale_check["testedCommit"] = "f" * 40
        self.write_json(check_path, stale_check)
        altered_check = copy.deepcopy(self.seal)
        altered_check["receiptIndex"]["check-build"] = {
            "path": check_path.name, "bytes": check_path.stat().st_size,
            "sha256": self.digest(check_path)}
        with self.assertRaisesRegex(ValueError, "candidateCheckEvidence"):
            self.validate(seal=altered_check)
        self.write_json(check_path, original_check)
        missing_native = copy.deepcopy(self.report)
        inventory = copy.deepcopy(self.inventory)
        inventory["candidateGateJobs"] = [gate for gate in
            inventory["candidateGateJobs"] if gate["id"] != "root-native-list"]
        self.write_json(self.inventory_path, inventory)
        missing_native["candidateAudit"]["testInventory"]["sha256"] = (
            self.digest(self.inventory_path))
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(report=missing_native)
        self.write_json(self.inventory_path, self.inventory)
        wrong_scratch = copy.deepcopy(self.report)
        inventory = copy.deepcopy(self.inventory)
        for gate in inventory["candidateGateJobs"]:
            if gate["id"] == "root-native-list":
                gate["scratchPath"] = "/private/tmp/other/scratch/native-root"
        self.write_json(self.inventory_path, inventory)
        wrong_scratch["candidateAudit"]["testInventory"]["sha256"] = (
            self.digest(self.inventory_path))
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(report=wrong_scratch)
        self.write_json(self.inventory_path, self.inventory)
        event_path = self.artifacts / "root-native-events.jsonl"
        original_events = event_path.read_text()
        event_path.write_text('{"version":"6.4.0","kind":"event",'
                              '"payload":{"kind":"runStarted"}}\n')
        native_test_path = self.artifacts / "root-native-test.json"
        original_native_test = json.loads(native_test_path.read_text())
        broken_native_test = copy.deepcopy(original_native_test)
        broken_native_test["eventStream"] = {
            "path": event_path.name, "bytes": event_path.stat().st_size,
            "sha256": self.digest(event_path)}
        self.write_json(native_test_path, broken_native_test)
        stale_stream = copy.deepcopy(self.seal)
        stale_stream["receiptIndex"]["gate-root-native-test"] = {
            "path": native_test_path.name, "bytes": native_test_path.stat().st_size,
            "sha256": self.digest(native_test_path)}
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(seal=stale_stream)
        event_path.write_text(original_events)
        self.write_json(native_test_path, original_native_test)
        native_path = self.artifacts / "root-native-list.json"
        native = json.loads(native_path.read_text())
        native["testedCommit"] = "f" * 40
        self.write_json(native_path, native)
        stale_native = copy.deepcopy(self.seal)
        stale_native["receiptIndex"]["gate-root-native-list"] = {
            "path": native_path.name, "bytes": native_path.stat().st_size,
            "sha256": self.digest(native_path)}
        with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
            self.validate(seal=stale_native)
        ignored = self.root / ".build" / "coverage.json"
        ignored.parent.mkdir()
        ignored.write_text(self.ledger_path.read_text())
        with self.assertRaisesRegex(ValueError, "candidateSealTrackedEvidence"):
            audit.candidate_audit.tracked_blob(
                self.root, self.candidate_commit, ".build/coverage.json")
        filler = self.root / ".build" / "pass.txt"
        filler.write_text("passed\n")
        fabricated = copy.deepcopy(self.report)
        fabricated["checks"][0]["evidence"].append(
            {"path": ".build/pass.txt", "sha256": self.digest(filler)})
        structure = audit.candidate_audit.validate_structure(
            self.root, fabricated, self.policy)
        with self.assertRaisesRegex(ValueError, "candidateSealTrackedEvidence"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, self.seal, structure)
        alternate = copy.deepcopy(self.policy)
        alternate["protocols"] = {"REST": "9"}
        structure = audit.candidate_audit.validate_structure(
            self.root, self.report, alternate)
        with self.assertRaisesRegex(ValueError, "candidateSealPolicy"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, self.seal, structure)
        with self.assertRaisesRegex(ValueError, "candidateSeal"):
            audit.candidate_audit.default_seal_path(self.root, "../../escape")
        common = self.root / self.git("rev-parse", "--git-common-dir")
        (common / "air-workflow").symlink_to(self.artifacts,
                                              target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "candidateSeal"):
            audit.candidate_audit.default_seal_path(
                self.root, "20261214T004410Z")
        readme = self.root / "README.md"
        readme.write_text("A later documentation edit without fresh checks.\n")
        self.git("add", "README.md")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "later documentation change")
        changed_docs = copy.deepcopy(self.seal)
        changed_docs["candidateCommit"] = self.git("rev-parse", "HEAD")
        changed_docs["candidateTree"] = self.git("rev-parse", "HEAD^{tree}")
        changed_docs["documentationDiff"]["README.md"] = self.digest(readme)
        structure = audit.candidate_audit.validate_structure(
            self.root, self.report, self.policy)
        with self.assertRaisesRegex(ValueError, "candidateFinalDocumentation"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, changed_docs, structure, self.artifacts)
        linked = self.root / "Docs" / "Release" / "mutable.md"
        linked.symlink_to("../../.build/pass.txt")
        self.git("add", "Docs/Release/mutable.md")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "linked mutable documentation")
        changed_docs["candidateCommit"] = self.git("rev-parse", "HEAD")
        changed_docs["candidateTree"] = self.git("rev-parse", "HEAD^{tree}")
        changed_docs["documentationDiff"]["Docs/Release/mutable.md"] = (
            self.digest(linked))
        with self.assertRaisesRegex(ValueError, "candidateSealTrackedEvidence"):
            audit.candidate_audit.validate_local_git_seal(
                self.root, changed_docs, structure, self.artifacts)

    def test_portable_source_archive_requires_actual_evidence_bytes(self):
        """An export without .git needs an explicit archive, manifest and seal."""
        portable = Path(self.temporary.name) / "portable"
        shutil.copytree(self.root, portable, ignore=shutil.ignore_patterns(".git"))
        names = sorted(path.relative_to(portable).as_posix() for path in
                       portable.rglob("*") if path.is_file())
        archive = self.artifacts / "source.tar.gz"
        with tarfile.open(archive, "w:gz") as source:
            for name in names:
                source.add(portable / name, arcname="DiscordKit-2.0.0/" + name)
        manifest = {"sourceCommit": self.candidate_commit,
                    "sourceTree": self.candidate_tree,
                    "archiveSHA256": self.digest(archive),
                    "certificationBuildID": "42",
                    "files": {name: self.digest(portable / name) for name in names}}
        manifest_path = self.artifacts / "source-manifest.json"
        self.write_json(manifest_path, manifest)
        provider = copy.deepcopy(self.seal)
        provider["kind"] = "provider_archive"
        provider.pop("documentationDiff")
        certificate_path = self.artifacts / "certification.json"
        self.write_json(certificate_path, {
            "schemaVersion": 2, "status": "passed", "buildId": "42",
            "revision": self.candidate_commit,
            "documentationArchiveSHA256": "b" * 64,
            "prerequisites": {"Linux": "41", "Mac": "40"},
            "apiCompatibility": {"status": "passed",
                "decision": {"stableBase": "2.0.0",
                             "candidateCommit": self.candidate_commit}}})
        provider["certificationReceipt"] = {"path": certificate_path.name,
            "bytes": certificate_path.stat().st_size,
            "sha256": self.digest(certificate_path)}
        readback_path = self.artifacts / "teamcity-readback.json"
        self.write_json(readback_path, {
            "provider": "teamcity", "buildTypeId": "DiscordKit_Certification",
            "defaultBranch": True, "status": "SUCCESS", "buildId": "42",
            "buildNumber": "7", "revision": self.candidate_commit,
            "certificationSHA256": self.digest(certificate_path),
            "sourceArchiveSHA256": self.digest(archive)})
        provider["providerReadBack"] = {"path": readback_path.name,
            "bytes": readback_path.stat().st_size,
            "sha256": self.digest(readback_path)}
        provider["sourceArchive"] = {"path": archive.name,
            "bytes": archive.stat().st_size, "sha256": self.digest(archive)}
        provider["archiveManifest"] = {"path": manifest_path.name,
            "bytes": manifest_path.stat().st_size,
            "sha256": self.digest(manifest_path)}
        ignored = portable / ".build" / "ignored.log"
        ignored.parent.mkdir()
        ignored.write_text("Not source archive material.\n")
        missing_readback = copy.deepcopy(provider)
        missing_readback.pop("providerReadBack")
        with self.assertRaisesRegex(ValueError, "candidateSealProvider"):
            audit.candidate_audit.validate_provider_seal(
                portable, missing_readback, self.artifacts,
                audit.candidate_audit.validate_structure(
                    portable, self.report, self.policy))
        structure = audit.candidate_audit.validate_structure(
            portable, self.report, self.policy)
        audit.candidate_audit.validate_provider_seal(
            portable, provider, self.artifacts, structure)
        with self.assertRaisesRegex(ValueError, "candidatePortableNotQualified"):
            audit.validate_report(portable, self.report, self.policy,
                                  seal=provider, evidence_root=self.artifacts)

        wrong_base = copy.deepcopy(provider)
        wrong_base["approvedBase"] = "f" * 40
        with self.assertRaisesRegex(ValueError, "candidatePortableNotQualified"):
            audit.validate_report(portable, self.report, self.policy,
                                  seal=wrong_base, evidence_root=self.artifacts)
        foreign_correction = copy.deepcopy(structure)
        foreign_correction["correctiveCommits"] = ["f" * 40]
        with patch.object(audit.candidate_audit, "validate_structure",
                          return_value=foreign_correction):
            with self.assertRaisesRegex(ValueError,
                                        "candidatePortableNotQualified"):
                audit.candidate_audit.validate_candidate(
                    portable, self.report, self.policy, provider,
                    self.artifacts)
        with tarfile.open(archive, "w:gz") as source:
            for name in names[:-1]:
                source.add(portable / name, arcname="DiscordKit-2.0.0/" + name)
        manifest["archiveSHA256"] = self.digest(archive)
        self.write_json(manifest_path, manifest)
        readback = json.loads(readback_path.read_text())
        readback["sourceArchiveSHA256"] = self.digest(archive)
        self.write_json(readback_path, readback)
        provider["providerReadBack"] = {"path": readback_path.name,
            "bytes": readback_path.stat().st_size,
            "sha256": self.digest(readback_path)}
        provider["sourceArchive"] = {"path": archive.name,
            "bytes": archive.stat().st_size, "sha256": self.digest(archive)}
        provider["archiveManifest"] = {"path": manifest_path.name,
            "bytes": manifest_path.stat().st_size,
            "sha256": self.digest(manifest_path)}
        with self.assertRaisesRegex(ValueError, "candidateSealProvider"):
            audit.candidate_audit.validate_provider_seal(
                portable, provider, self.artifacts, structure)
        (portable / "README.md").unlink()
        partial_names = sorted(path.relative_to(portable).as_posix() for path in
                               portable.rglob("*") if path.is_file() and
                               ".build" not in path.parts)
        with tarfile.open(archive, "w:gz") as source:
            for name in partial_names:
                source.add(portable / name, arcname="DiscordKit-2.0.0/" + name)
        manifest["archiveSHA256"] = self.digest(archive)
        manifest["files"] = {name: self.digest(portable / name)
                             for name in partial_names}
        self.write_json(manifest_path, manifest)
        readback["sourceArchiveSHA256"] = self.digest(archive)
        self.write_json(readback_path, readback)
        provider["sourceArchive"] = {"path": archive.name,
            "bytes": archive.stat().st_size, "sha256": self.digest(archive)}
        provider["archiveManifest"] = {"path": manifest_path.name,
            "bytes": manifest_path.stat().st_size,
            "sha256": self.digest(manifest_path)}
        provider["providerReadBack"] = {"path": readback_path.name,
            "bytes": readback_path.stat().st_size,
            "sha256": self.digest(readback_path)}
        audit.candidate_audit.validate_provider_seal(
            portable, provider, self.artifacts, structure)
        with self.assertRaisesRegex(ValueError, "candidatePortableNotQualified"):
            audit.validate_report(portable, self.report, self.policy,
                                  seal=provider, evidence_root=self.artifacts)

    def test_local_correction_receipt_cannot_be_omitted_from_schema_two(self):
        """The AC-V03 subordinate audit is a mandatory local candidate input."""
        with patch.object(audit.candidate_audit, "CORRECTION_TESTS",
                          {"T30-C01": "Tests/Fixture.swift::control"}), \
                patch.object(audit.candidate_audit, "policy_block",
                             return_value=self.policy["candidateAudit"]), \
                self.assertRaisesRegex(ValueError, "candidateCorrections"):
            audit.candidate_audit.validate_structure(self.root, self.report,
                                                     self.policy)

    def test_default_list_producer_rejects_stale_skip_build(self):
        """Neither producer argv nor its command may list unbuilt test modules."""
        path = self.artifacts / "root-default-test.json"
        original = json.loads(path.read_text())
        stale = "swift test list --force-resolved-versions --jobs 2 --skip-build"
        for field, value in (("command", stale), ("argv", shlex.split(stale))):
            with self.subTest(field=field):
                changed = copy.deepcopy(original)
                changed["producer"][field] = value
                self.write_json(path, changed)
                seal = copy.deepcopy(self.seal)
                seal["receiptIndex"]["gate-root-default-test"] = {
                    "path": path.name, "bytes": path.stat().st_size,
                    "sha256": self.digest(path)}
                with self.assertRaisesRegex(ValueError, "candidateNativeGate"):
                    self.validate(seal=seal)
        self.write_json(path, original)


class RequiredGeneratedWiringPins(unittest.TestCase):
    """Keep the two generated TeamCity controls mandatory without a finding row."""

    def test_generated_release_wiring_methods_are_required(self):
        """Withholding either method from either pinned partition rejects policy."""
        repository = Path(__file__).resolve().parents[3]
        policy = audit.read_json(repository / "Tools/DiscordKitTools/release-policy.json")
        names = {
            "Tools/ci/test_teamcity_release_wiring.py::test_generated_release_chain_is_exact",
            "Tools/ci/test_teamcity_release_wiring.py::test_one_field_wiring_mutations_are_rejected",
        }
        block = audit.candidate_audit.policy_block(policy)
        self.assertTrue(names.issubset(block["requiredTestIDs"]))
        self.assertTrue(names.issubset(block["requiredValidatorTestIDs"]))
        for name in names:
            path, method = name.split("::", 1)
            self.assertTrue(audit.candidate_audit.declared_test_method(repository / path, method))
            for field in ("requiredTestIDs", "requiredValidatorTestIDs"):
                with self.subTest(name=name, field=field):
                    withheld = copy.deepcopy(policy)
                    withheld["candidateAudit"][field].remove(name)
                    with self.assertRaisesRegex(ValueError, "candidatePolicyPinned"):
                        audit.candidate_audit.policy_block(withheld)

    def test_subordinate_correction_id_cannot_be_removed(self):
        """Each current local correction ID is pinned without changing findings."""
        repository = Path(__file__).resolve().parents[3]
        policy = audit.read_json(repository / "Tools/DiscordKitTools/release-policy.json")
        self.assertEqual(set(policy["candidateAudit"]["requiredLocalCorrectionIDs"]),
                         set(audit.candidate_audit.CORRECTION_TESTS))
        self.assertEqual(len(policy["candidateAudit"]["requiredFindingIDs"]), 77)
        audit.candidate_audit.policy_block(policy)
        for identifier in audit.candidate_audit.CORRECTION_TESTS:
            with self.subTest(identifier=identifier):
                withheld = copy.deepcopy(policy)
                withheld["candidateAudit"]["requiredLocalCorrectionIDs"].remove(identifier)
                with self.assertRaisesRegex(ValueError, "candidatePolicyPinned"):
                    audit.candidate_audit.policy_block(withheld)
        self.assertEqual(audit.candidate_audit.CORRECTION_COMMITS["T30-C08"],
                         ("4aceb3d45dfd63db5adfd92010915feb6d291994",))
        self.assertEqual(audit.candidate_audit.CORRECTION_COMMITS["T30-C09"],
                         ("bc39928d84ad274168e3ffae2f51ee300e1fd040",))
        self.assertEqual(audit.candidate_audit.CORRECTION_COMMITS["T30-C11"],
                         ("4eea1d79f6765979919c3d59771be0b8086ad461",))

    def test_default_list_builds_tests_before_skip_build(self):
        """A fresh default root checkout cannot list unbuilt test modules."""
        self.assertEqual(audit.candidate_audit.DEFAULT_LIST_COMMAND,
                         "swift test list --force-resolved-versions --jobs 2")
        self.assertNotIn("--skip-build", audit.candidate_audit.DEFAULT_LIST_COMMAND)


class LocalCorrectionAuditChecks(unittest.TestCase):
    """Exercise the typed eleven-row sidecar on an isolated real Git lineage."""

    def setUp(self):
        """Create a committed source, distinct declared tests and bounded raw logs."""
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name) / "source"
        self.root.mkdir()
        self.artifacts = Path(temporary.name) / "receipts"
        self.artifacts.mkdir()
        subprocess.run(["git", "init", "-q"], cwd=self.root, check=True)
        (self.root / "README.md").write_text("Fixture base.\n")
        self.git("add", "README.md")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "rejected base")
        self.base = self.git("rev-parse", "HEAD")
        self.base_tree = self.git("rev-parse", "HEAD^{tree}")
        (self.root / "unrelated.txt").write_text("Unrelated post-base documentation.\n")
        self.git("add", "unrelated.txt")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "unrelated ancestor")
        self.unrelated = self.git("rev-parse", "HEAD")
        table = self.root / audit.candidate_audit.CORRECTION_TABLE
        table.parent.mkdir(parents=True)
        table.write_text("# Eleven local corrections\n" +
                         audit.candidate_audit.CORRECTION_TABLE_COMPLETE + "\n" +
                         "".join(f"| T30-C{index:02d} |\n" for index in range(1, 12)))
        guide = self.root / "Docs/Guide.md"
        guide.parent.mkdir(parents=True, exist_ok=True)
        guide.write_text("# Current local guide\n")
        generated_paths = ("Docs/Generated/ReviewedAPI.md",
                           "Docs/Parity/generated-reviewed.md")
        for relative in generated_paths:
            output = self.root / relative
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_text("# Current generated review\n")
        source = self.root / "Tests/corrections.py"
        source.parent.mkdir(parents=True)
        source.write_text("import unittest\nclass Controls(unittest.TestCase):\n" +
                          "".join(f"    def test_c{index:02d}(self): pass\n"
                                  for index in range(1, 12) if index != 8))
        self.git("add", "README.md", audit.candidate_audit.CORRECTION_TABLE,
                 "Docs/Guide.md", *generated_paths, "Tests/corrections.py")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "corrected product")
        self.product = self.git("rev-parse", "HEAD")
        self.tree = self.git("rev-parse", "HEAD^{tree}")
        identifiers = [f"T30-C{index:02d}" for index in range(1, 12)]
        methods = {identifier: (None if index == 8 else
                                f"Tests/corrections.py::test_c{index:02d}")
                   for index, identifier in enumerate(identifiers, start=1)}
        self.tests = [method for method in methods.values() if method is not None]
        self.record = {"schemaVersion": 1, "runID": audit.candidate_audit.RUN_ID,
                       "status": "passed", "testedCommit": self.product,
                       "testedTree": self.tree,
                       "table": {"path": audit.candidate_audit.CORRECTION_TABLE,
                                 "sha256": self.digest(table)}, "entries": []}
        self.jobs, self.index, self.checks = {}, {}, {}
        for identifier in identifiers:
            characterized = identifier in {"T30-C05", "T30-C06", "T30-C07", "T30-C09"}
            marker = (methods[identifier].split("::", 1)[1]
                      if methods[identifier] else "Documentation presence audit")
            job_id = None
            green_hash = None
            checks = {}
            generated_files = {}
            if identifier == "T30-C08":
                for check in ("declaration-docs", "inventory", "generation", "parity"):
                    receipt_id = "check-" + check
                    receipt = self.artifacts / (receipt_id + ".json")
                    receipt.write_text(json.dumps({"status": "passed", "checkID": check}))
                    self.index[receipt_id] = {"sha256": self.digest(receipt)}
                    self.checks[receipt_id] = check
                    checks[check] = receipt_id
                generated_files = {relative: self.digest(self.root / relative)
                                   for relative in generated_paths}
            else:
                job_id = "green-" + identifier
                green_raw = self.artifacts / (job_id + ".log")
                green_raw.write_text(marker + " (Controls." + marker +
                                     ") ... ok\nRan 1 test in 0.001s\nOK\n")
                green_receipt = self.artifacts / (job_id + ".json")
                green_receipt.write_text(json.dumps({"rawLog": self.item(green_raw)}))
                green_hash = self.digest(green_receipt)
                self.index[job_id] = {"sha256": green_hash,
                                      "path": green_receipt.name,
                                      "bytes": green_receipt.stat().st_size}
                self.jobs[job_id] = {"passedTestIDs": [methods[identifier]]}
            negative = (green_raw if characterized else
                        self.artifacts / (identifier + ".red.log"))
            if not characterized:
                if identifier == "T30-C08":
                    negative.write_text("Documentation presence audit: 11 missing comments\n")
                elif identifier == "T30-C10":
                    negative.write_text(
                        "owningTest=" + marker + "\npreFixCommit=" + self.base +
                        "\nselected=3 passed=1 skipped=2\n"
                        "observedRejection=candidateTestInventory\n")
                else:
                    negative.write_text("FAIL: " + marker +
                                        " (Controls." + marker +
                                        ")\nFAILED (failures=1)\n")
            negative_record = {"kind": ("characterized_rejection" if characterized else
                                        "failed_predecessor"),
                               "sourceMode": "committed",
                               "sourceCommit": self.product if characterized else self.base,
                               "sourceTree": self.tree if characterized else self.base_tree,
                               "overlay": None, "rawLog": self.item(negative),
                               "exitCode": 0 if characterized else 1}
            if identifier == "T30-C08":
                secondary = self.artifacts / "T30-C08-inventory.red.log"
                secondary.write_text("Unresolved Swift Testing test evidence: stale\n")
                negative_record.update(secondaryRawLog=self.item(secondary),
                                       secondaryExitCode=1)
            elif identifier == "T30-C10":
                secondary = self.artifacts / "T30-C10-ci-python.log"
                secondary.write_text("Ran 774 tests in 36.950s\nOK (skipped=8)\n")
                negative_record.update(secondaryRawLog=self.item(secondary),
                                       secondaryExitCode=0)
            elif identifier == "T30-C11":
                negative.write_text(
                    "✘ Test " + marker + "(socketLoss:) recorded an issue: "
                    "Time limit was exceeded: 60.000 seconds\n"
                    "✘ Test run with 163 tests in 7 suites failed after 101.397 seconds.\n")
                secondary = self.artifacts / "T30-C11-root-failed.json"
                secondary.write_text(json.dumps({
                    "schemaVersion": 1, "runID": audit.candidate_audit.RUN_ID,
                    "stage": "phase8-t30-root-default-2a-failed",
                    "sourceCommit": self.base, "sourceTree": self.base_tree,
                    "status": "failed_not_qualified",
                    "failedTest": "VoiceSessionTests.pcmPlaybackSurvivesMediaReauthorization(socketLoss:true)",
                    "failure": "Swift Testing 60-second time limit exceeded; default root command exit 1",
                    "files": [{"path": "logs/root-default-test-stdout.log",
                               "bytes": negative.stat().st_size,
                               "sha256": self.digest(negative)}]}))
                negative_record["rawLog"] = self.item(negative)
                negative_record.update(secondaryRawLog=self.item(secondary),
                                       secondaryExitCode=1)
            self.record["entries"].append({
                "id": identifier, "status": "passed", "testedCommit": self.product,
                "testedTree": self.tree, "correctiveCommits": [self.product],
                "testID": methods[identifier], "greenJobReceiptID": job_id,
                "greenReceiptSHA256": green_hash,
                "greenCheckReceiptIDs": checks, "generatedFiles": generated_files,
                "negative": negative_record,
                "guide": "Docs/Guide.md",
                "exclusions": {"disposition": "explicit_none", "claims": []},
                "pendingLocalDefect": False})
        self.path = self.artifacts / "corrections.json"
        self.structure = {"testedProductCommit": self.product,
                          "testedProductTree": self.tree,
                          "documentationPaths": [audit.candidate_audit.CORRECTION_TABLE,
                                                 "Docs/Guide.md"],
                          "correctionCommits": [self.product, self.unrelated],
                          "passedTestIDs": self.tests,
                          "jobReceipts": self.jobs,
                          "checkReceipts": self.checks}
        patches = patch.multiple(audit.candidate_audit,
            CORRECTION_TESTS=methods,
            CORRECTION_COMMITS={identifier: (() if identifier in {"T30-C08", "T30-C09"}
                                            else (self.product,)) for identifier in identifiers},
            CORRECTION_DYNAMIC_BASE=self.base,
            CORRECTION_DYNAMIC_PATHS={"T30-C08": generated_paths,
                                      "T30-C09": ("Tests/corrections.py",)},
            CORRECTION_GUIDES={identifier: "Docs/Guide.md" for identifier in identifiers},
            CORRECTION_NEGATIVE_MARKERS={identifier: (methods[identifier].split("::", 1)[1]
                                                     if methods[identifier] else
                                                     "Documentation presence audit")
                                         for identifier in identifiers},
            CORRECTION_NEGATIVE_SOURCES={identifier: (None if identifier in
                                                     {"T30-C05", "T30-C06", "T30-C07", "T30-C09"}
                                                     else self.base) for identifier in identifiers},
            CORRECTION_NEGATIVE_HASHES={identifier: (None if identifier in
                                                     {"T30-C05", "T30-C06", "T30-C07", "T30-C09"} else
                                                     self.digest(self.artifacts / (identifier + ".red.log")))
                                        for identifier in identifiers},
            CORRECTION_SECONDARY_NEGATIVE_HASHES={
                "T30-C08": self.digest(self.artifacts / "T30-C08-inventory.red.log"),
                "T30-C10": self.digest(self.artifacts / "T30-C10-ci-python.log"),
                "T30-C11": self.digest(self.artifacts / "T30-C11-root-failed.json")})
        patches.start()
        self.addCleanup(patches.stop)

    def git(self, *arguments):
        """Read or commit only the isolated fixture repository."""
        return subprocess.check_output(["git", *arguments], cwd=self.root,
                                       text=True).strip()

    def digest(self, path):
        """Hash the exact disposable fixture file bytes."""
        return hashlib.sha256(Path(path).read_bytes()).hexdigest()

    def item(self, path):
        """Describe a bounded external file using the sidecar artifact schema."""
        return {"path": Path(path).name, "bytes": Path(path).stat().st_size,
                "sha256": self.digest(path)}

    def validate(self, record=None):
        """Write one candidate sidecar and run the actual typed validator."""
        self.path.write_text(json.dumps(record or self.record))
        return audit.candidate_audit.validate_correction_receipt(
            self.root, self.path, self.structure, self.product, self.index,
            self.artifacts)

    def test_complete_correction_sidecar_binds_exact_source(self):
        """Bind all IDs and admit only pinned failed SwiftPM target footers."""
        self.assertEqual(self.validate(), {"corrections": 11,
            "tableSHA256": self.record["table"]["sha256"]})

        with_footer = copy.deepcopy(self.record)
        for identifier in ("T30-C03", "T30-C04"):
            entry = next(item for item in with_footer["entries"]
                         if item["id"] == identifier)
            marker = entry["testID"].split("::", 1)[1]
            raw = self.artifacts / (identifier + ".red.log")
            raw.write_text(
                "✘ Test " + marker + "() failed after 0.001 seconds.\n"
                "Note: Some test targets reported failures:\n"
                "  - DiscordKitLoadTestsTests (Swift Testing)\n")
            entry["negative"]["rawLog"] = self.item(raw)
            audit.candidate_audit.CORRECTION_NEGATIVE_HASHES[identifier] = (
                self.digest(raw))
        self.assertEqual(self.validate(with_footer), {"corrections": 11,
            "tableSHA256": self.record["table"]["sha256"]})

        wrong_hash = copy.deepcopy(with_footer)
        wrong_hash["entries"][2]["negative"]["rawLog"]["sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "candidateCorrections"):
            self.validate(wrong_hash)

        wrong_exit = copy.deepcopy(with_footer)
        wrong_exit["entries"][2]["negative"]["exitCode"] = 0
        with self.assertRaisesRegex(ValueError, "candidateCorrections"):
            self.validate(wrong_exit)

        original_hash = audit.candidate_audit.CORRECTION_NEGATIVE_HASHES["T30-C03"]
        for label, body in (
            ("wrong-marker", "✘ Test unrelatedMethod() failed after 0.001 seconds.\n"
             "Note: Some test targets reported failures:\n"
             "  - DiscordKitLoadTestsTests (Swift Testing)\n"),
            ("note-alone", "Note: Some test targets reported failures:\n"
             "  - DiscordKitLoadTestsTests (Swift Testing)\n"),
            ("method-alone", "✘ Test test_c03() failed after 0.001 seconds.\n"),
        ):
            with self.subTest(label=label):
                raw = self.artifacts / ("T30-C03-" + label + ".red.log")
                raw.write_text(body)
                altered = copy.deepcopy(with_footer)
                altered["entries"][2]["negative"]["rawLog"] = self.item(raw)
                audit.candidate_audit.CORRECTION_NEGATIVE_HASHES["T30-C03"] = (
                    self.digest(raw))
                with self.assertRaisesRegex(ValueError, "candidateCorrections"):
                    self.validate(altered)
        audit.candidate_audit.CORRECTION_NEGATIVE_HASHES["T30-C03"] = original_hash

    def test_complete_sentence_cannot_hide_pending_table(self):
        """A tracked documentation descendant cannot retain a pending row state."""
        table = self.root / audit.candidate_audit.CORRECTION_TABLE
        table.write_text(table.read_text() + "Local candidate disposition: pending.\n")
        self.git("add", audit.candidate_audit.CORRECTION_TABLE)
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "stale correction documentation")
        changed = copy.deepcopy(self.record)
        changed["table"]["sha256"] = self.digest(table)
        self.path.write_text(json.dumps(changed))
        with self.assertRaisesRegex(ValueError, "candidateCorrections"):
            audit.candidate_audit.validate_correction_receipt(
                self.root, self.path, self.structure, self.git("rev-parse", "HEAD"),
                self.index, self.artifacts)

    def test_missing_stale_foreign_and_hollow_corrections_reject(self):
        """Mutate one field at a time without changing the valid baseline."""
        changes = (
            ("missing ID", lambda r: r["entries"].pop()),
            ("duplicate ID", lambda r: r["entries"][0].update(id="T30-C02")),
            ("pending status", lambda r: r["entries"][0].update(status="pending")),
            ("stale tested commit", lambda r: r["entries"][0].update(testedCommit=self.base)),
            ("wrong tested tree", lambda r: r["entries"][0].update(testedTree=self.base_tree)),
            ("wrong table hash", lambda r: r["table"].update(sha256="0" * 64)),
            ("missing correction commit", lambda r: r["entries"][0].update(correctiveCommits=[])),
            ("foreign test", lambda r: r["entries"][0].update(testID="Tests/corrections.py::other")),
            ("foreign green job", lambda r: r["entries"][0].update(greenJobReceiptID="other")),
            ("wrong green hash", lambda r: r["entries"][0].update(greenReceiptSHA256="0" * 64)),
            ("wrong negative source", lambda r: r["entries"][0]["negative"].update(sourceCommit="f" * 40)),
            ("wrong negative tree", lambda r: r["entries"][0]["negative"].update(sourceTree="f" * 40)),
            ("wrong negative hash", lambda r: r["entries"][0]["negative"]["rawLog"].update(sha256="0" * 64)),
            ("red unexpectedly exits zero", lambda r: r["entries"][0]["negative"].update(exitCode=0)),
            ("wrong characterized raw", lambda r: r["entries"][6]["negative"]["rawLog"].update(sha256="0" * 64)),
            ("missing documentation check", lambda r: r["entries"][7]["greenCheckReceiptIDs"].pop("parity")),
            ("missing generated parity file", lambda r: r["entries"][7]["generatedFiles"].pop(
                "Docs/Parity/generated-reviewed.md")),
            ("wrong secondary red hash", lambda r: r["entries"][7]["negative"]["secondaryRawLog"].update(sha256="0" * 64)),
            ("wrong C10 secondary hash", lambda r: r["entries"][9]["negative"]["secondaryRawLog"].update(sha256="0" * 64)),
            ("C10 CI run failed", lambda r: r["entries"][9]["negative"].update(secondaryExitCode=1)),
            ("missing C10 corrective commit", lambda r: r["entries"][9].update(correctiveCommits=[])),
            ("wrong C11 predecessor hash", lambda r: r["entries"][10]["negative"]["rawLog"].update(sha256="0" * 64)),
            ("wrong C11 failure manifest", lambda r: r["entries"][10]["negative"]["secondaryRawLog"].update(sha256="0" * 64)),
            ("wrong C11 primary exit", lambda r: r["entries"][10]["negative"].update(exitCode=2)),
            ("wrong C11 owner", lambda r: r["entries"][10].update(testID="Tests/corrections.py::other")),
            ("wrong valid docs ancestor", lambda r: r["entries"][7].update(correctiveCommits=[self.unrelated])),
            ("wrong valid list ancestor", lambda r: r["entries"][8].update(correctiveCommits=[self.unrelated])),
            ("wrong default list control", lambda r: r["entries"][8].update(testID="Tests/corrections.py::other")),
            ("foreign guide", lambda r: r["entries"][0].update(guide="Docs/Foreign.md")),
            ("unlisted exclusion", lambda r: r["entries"][0].update(exclusions={"disposition":"listed","claims":["x"]})),
            ("pending defect", lambda r: r["entries"][0].update(pendingLocalDefect=True)),
        )
        self.validate()
        for name, mutate in changes:
            with self.subTest(name=name):
                changed = copy.deepcopy(self.record)
                mutate(changed)
                with self.assertRaises(ValueError):
                    self.validate(changed)
        manifest_path = self.artifacts / "T30-C11-root-failed.json"
        original_manifest = manifest_path.read_text()
        wrong_arm = json.loads(original_manifest)
        wrong_arm["failedTest"] = "VoiceSessionTests.unrelatedCase"
        manifest_path.write_text(json.dumps(wrong_arm))
        changed = copy.deepcopy(self.record)
        changed["entries"][10]["negative"]["secondaryRawLog"] = self.item(
            manifest_path)
        with patch.dict(audit.candidate_audit.CORRECTION_SECONDARY_NEGATIVE_HASHES,
                        {"T30-C11": self.digest(manifest_path)}):
            with self.assertRaisesRegex(ValueError, "candidateCorrections"):
                self.validate(changed)
        manifest_path.write_text(original_manifest)


if __name__ == "__main__":
    unittest.main()
