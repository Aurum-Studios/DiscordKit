# copyright:begin
# File: Tools/ci/test_release_compatibility.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Exercise public consumer shapes offline or against an explicitly built SwiftPM export."""

import argparse
import copy
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile
import unittest
from unittest.mock import patch

import native_jobs
import release_compatibility as release

FIXTURES = Path(__file__).resolve().parents[2] / "Tests/Fixtures/ReleaseCompatibility"


class ConsumerTests(unittest.TestCase):
    """Keep missing modules and unrelated compiler errors distinct from the intended source break."""

    def test_legacy_consumer_matrix(self):
        """Pre-2.0 compiles the old switch; 2.0 and later require exactly the missing audio case."""
        missing = "test.swift:2:1: error: switch must be exhaustive\nnote: add missing case: '.audio'"
        for migrated, status, diagnostic, expected in [
            (False, 0, "", True), (False, 1, missing, False),
            (True, 1, missing, True), (True, 0, "", False),
            (True, 1, "error: no such module 'DiscordModels'", False),
            (True, 1, missing.replace("audio", "newCase"), False),
            (True, 1, missing + "\nerror: unrelated", False),
            (True, 1, missing + "\nnote: add missing case: '.other'", False),
            (True, -9, missing, False),
        ]:
            with self.subTest(migrated=migrated, diagnostic=diagnostic, status=status):
                result = subprocess.CompletedProcess([], status, "", diagnostic)
                self.assertEqual(expected, matches_legacy(migrated, result))

    def test_bare_method_reference_diagnostics(self):
        """Only the expected new overload ambiguity counts as migration evidence."""
        for migrated, method, status, diagnostic, expected in [
            (False, "reserve", 0, "", True),
            (True, "reserve", 1, "error: ambiguous use of 'reserve'", True),
            (True, "acquire", 1, "error: ambiguous use of 'acquire'", True),
            (True, "reserve", 1, "error: no such module 'DiscordHTTP'", False),
            (True, "reserve", 1, "error: ambiguous use of 'reserve'\nerror: unrelated", False),
            (True, "reserve", 0, "", False),
        ]:
            with self.subTest(migrated=migrated, method=method, diagnostic=diagnostic):
                self.assertEqual(matches_ambiguous(migrated, method,
                    subprocess.CompletedProcess([], status, "", diagnostic)), expected)

    def test_overload_fingerprint_is_relative_to_the_compiled_package(self):
        """Checkout moves preserve the hash; changed notes, unrelated paths and text do not."""
        first, second = Path("/tmp/export.with spaces/DiscordKit"), Path("/opt/agent/export/DiscordKit")
        note = "Sources/DiscordHTTP/RateLimitStore.swift:250:17: note: found this candidate in module 'DiscordHTTP'\n"
        error = "BareReserve.swift:13:27: error: ambiguous use of 'reserve'\n"
        portable = digest((error + note).encode())
        for root in (first, second):
            with self.subTest(root=root):
                stderr = f"{error}{root}/{note}"
                self.assertEqual(overload_diagnostic_digest(stderr, root), portable)
                self.assertNotEqual(overload_diagnostic_digest(stderr.replace(":250:17:", ":251:17:"), root), portable)
                self.assertNotEqual(overload_diagnostic_digest(stderr.replace("DiscordHTTP'", "OtherModule'"), root), portable)
                self.assertNotEqual(overload_diagnostic_digest(stderr.replace("'reserve'", "'acquire'"), root), portable)
                for untouched in (f"{root}-other/{note}", f"note: path seen in text: {root}/{note}"):
                    self.assertEqual(overload_diagnostic_digest(untouched, root), digest(untouched.encode()))

    def test_independent_receipts(self):
        """Exercise the real driver with temporary compiler inputs and no toolchain or network."""
        with tempfile.TemporaryDirectory() as temporary:
            package = Path(temporary) / "DiscordKit"
            debug = package / ".build/debug"
            debug.mkdir(parents=True)
            (package / "Package.resolved").write_bytes(b"lock")
            commands = {name: {"moduleName": name, "objects": [], "executable": "swiftc",
                               "otherArguments": ["-target", "test", "-Xcc", "-F", "-Xcc", "/test"]}
                        for name in ("DiscordBotDSLTests", "DiscordBits", "DiscordCore", "DiscordModels")}
            (debug / "description.json").write_text(json.dumps({"swiftCommands": commands}))
            output = package / "receipts"
            success = subprocess.CompletedProcess([], 0, "", "")
            missing = subprocess.CompletedProcess([], 1, "",
                "error: switch must be exhaustive\nnote: add missing case: '.audio'")
            reserve = ("error: ambiguous use of 'reserve'\n"
                       "Sources/DiscordHTTP/RateLimitStore.swift:250:17: note: found this candidate\n")
            acquire = ("error: ambiguous use of 'acquire'\n"
                       "Sources/DiscordHTTP/RateLimitCoordinator.swift:97:17: note: found this candidate\n")
            ambiguous_reserve = subprocess.CompletedProcess([], 1, "",
                reserve.replace("\nSources", f"\n{package}/Sources"))
            ambiguous_acquire = subprocess.CompletedProcess([], 1, "",
                acquire.replace("\nSources", f"\n{package}/Sources"))
            calls = [success] * 8 + [missing, success, success, ambiguous_reserve,
                                    ambiguous_acquire, success, success, success, success]
            with patch("subprocess.check_output", side_effect=["swift", "swift", "true false"]), \
                    patch("subprocess.run", side_effect=calls) as run, \
                    patch("builtins.print"):
                matrix("shipped", package, output, "a" * 40, "1.1.69")
                matrix("candidate", package, output, "b" * 40, "2.0.0")
            self.assertEqual(run.call_args.args[0].count("-F"), 1)
            old, new = [json.loads((output / f"{side}.json").read_text()) for side in ("shipped", "candidate")]
            self.assertEqual((old["EmbedSwitch"], new["EmbedSwitch"], new["media"]), (0, 1, "true false"))
            self.assertEqual((old["BareReserve"], new["BareReserve"], new["TypedReserve"]),
                             (0, 1, 0))
            self.assertEqual(new["BareReserveDiagnosticSHA256"], digest(reserve.encode()))
            self.assertEqual(new["BareAcquireDiagnosticSHA256"], digest(acquire.encode()))
            self.assertEqual(old["sources"], new["sources"])
            post_output = package / "post-migration"
            post_calls = [missing, success, success, ambiguous_reserve, ambiguous_acquire,
                          success, success, success, success]
            with patch("subprocess.check_output", side_effect=["swift", "true false"]), \
                    patch("subprocess.run", side_effect=post_calls), patch("builtins.print"):
                matrix("shipped", package, post_output, "b" * 40, "2.0.0")
            post = json.loads((post_output / "shipped.json").read_text())
            self.assertEqual(post, dict(new, side="shipped"))

    def test_shipped_initializer_fixture_failure_blocks_either_receipt(self):
        """A failed external legacy constructor cannot produce a shipped or candidate receipt."""
        with tempfile.TemporaryDirectory() as temporary:
            package = Path(temporary) / "DiscordKit"
            debug = package / ".build/debug"
            debug.mkdir(parents=True)
            (package / "Package.resolved").write_bytes(b"lock")
            commands = {"swiftCommands": {"tests": {
                "moduleName": "DiscordBotDSLTests", "objects": [], "executable": "swiftc",
                "otherArguments": ["-target", "test"]}}}
            (debug / "description.json").write_text(json.dumps(commands))
            output = package / "receipts"
            for side in ("shipped", "candidate"):
                first = (subprocess.CompletedProcess([], 0, "", "") if side == "shipped" else
                         subprocess.CompletedProcess([], 1, "", "error: switch must be exhaustive\n"
                             "note: add missing case: '.audio'"))
                failed = subprocess.CompletedProcess([], 1, "", "error: legacy init unavailable")
                with self.subTest(side=side), patch("subprocess.check_output", return_value="Swift 6.4.2"), \
                        patch("subprocess.run", side_effect=[first, failed]) as compiler, \
                        patch("builtins.print"), self.assertRaisesRegex(ValueError, "legacy init unavailable"):
                    matrix(side, package, output, "a" * 40, "1.1.69" if side == "shipped" else "2.0.0")
                self.assertEqual(compiler.call_args_list[1].args[0][-1], "GatewayInitializer.swift")
                self.assertFalse((output / f"{side}.json").exists())

    def test_shipped_baseline_is_required(self):
        """Bind plain and certified shipped tags to the exact stable API base."""
        baseline = {"schemaVersion": 1, "version": "1.1.69", "platform": {"architecture": "arm64"},
                    "qualification": "source_api_snapshot_only", "modules": {"M": {
                        "symbols": {"s:M": {"kind": "swift.struct", "path": ["M"],
                                            "signatureSHA256": "a" * 64}}, "relationships": []}}}
        candidate = copy.deepcopy(baseline)
        candidate["version"] = "2.0.0"
        candidate["modules"]["M"]["symbols"]["s:M"]["signatureSHA256"] = "b" * 64
        comparison = {"status": "passed", **release.api_baseline.compare(baseline, candidate, "2.0.0")}
        toolchain = {"compiler": "Swift 6.4.2", "sdk": "MacOSX27.2.sdk",
                     "target": "arm64-apple-macosx14.0", "platform": baseline["platform"]}
        line = {"schemaVersion": 1, "previous": {
            "tag": "v1.1.69", "revision": "a" * 40, "tree": "b" * 40,
            "stableBase": "1.1.69", "lockSHA256": "c" * 64,
            "snapshotSHA256": release.digest(baseline), "graphSHA256": "d" * 64},
            "candidate": {"stableBase": "2.0.0"}, "toolchain": toolchain,
            "migration": {"requiredIncrement": "major",
                          "reviewedComparisonSHA256": release.digest(comparison),
                          "notes": "Review changed initializers, enums and method references."}}
        identity = {"candidateCommit": "e" * 40, "candidateTree": "f" * 40,
                    "candidateLockSHA256": "1" * 64, "policySHA256": "2" * 64,
                    "previousProducerBuildId": "37", "jobId": "38",
                    "previousProducerSHA256": "3" * 64,
                    "compiler": toolchain["compiler"], "sdk": toolchain["sdk"],
                    "target": toolchain["target"], "platform": toolchain["platform"],
                    "previousGraphSHA256": "d" * 64}
        def fixture(side, lock, revision):
            """Return a passing external consumer matrix for one compiler side."""
            return {"side": side, "sourceRevision": revision, "compiler": toolchain["compiler"],
                    "sdk": toolchain["sdk"], "target": toolchain["target"], "lockSHA256": lock,
                    "sources": {name: "a" * 64 for name in release.REQUIRED_FIXTURES},
                    "GatewayInitializer": 0, "PolicyInitializers": 0,
                    "InjectedConformers": 0,
                    "EmbedSwitch": 0 if side == "shipped" else 1,
                    "media": "true false" if side == "candidate" else None,
                    "BareReserve": 0 if side == "shipped" else 1,
                    "BareAcquire": 0 if side == "shipped" else 1,
                    "TypedReserve": 0, "TypedAcquire": 0}
        fixtures = {"shipped": fixture("shipped", "c" * 64, "a" * 40),
                    "candidate": fixture("candidate", "1" * 64, "e" * 40)}
        line["previous"]["consumerSHA256"] = release.digest(fixtures["shipped"])
        identity["fixtureSourcesSHA256"] = release.digest(fixtures["candidate"]["sources"])
        decision = release.build_decision(line, baseline, candidate, comparison, fixtures, identity)
        self.assertEqual(decision["requiredIncrement"], "major")
        self.assertEqual(release.verify_decision(decision, line, baseline, candidate,
                                                 comparison, fixtures, identity), decision)
        old = copy.deepcopy(baseline)
        old["version"] = "0.19.0"
        with self.assertRaisesRegex(ValueError, "Release snapshot identity"):
            release.build_decision(line, old, candidate, comparison, fixtures, identity)
        changed = dict(decision, candidateCommit="0" * 40)
        with self.assertRaisesRegex(ValueError, "decision differs"):
            release.verify_decision(changed, line, baseline, candidate,
                                    comparison, fixtures, identity)
        wrong_tag = copy.deepcopy(line)
        wrong_tag["previous"]["tag"] = "v1.1.68"
        with self.assertRaisesRegex(ValueError, "Release snapshot identity"):
            release.build_decision(wrong_tag, baseline, candidate, comparison, fixtures, identity)
        wrong_digest = copy.deepcopy(line)
        wrong_digest["previous"]["snapshotSHA256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "Shipped snapshot digest"):
            release.build_decision(wrong_digest, baseline, candidate, comparison, fixtures, identity)
        stale = copy.deepcopy(fixtures)
        stale["candidate"]["sources"]["BareReserve"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "Consumer fixture sources"):
            release.build_decision(line, baseline, candidate, comparison, stale, identity)
        additive = copy.deepcopy(baseline)
        additive["version"] = "1.2.0"
        additive["modules"]["M"]["symbols"]["s:Added"] = {
            "kind": "swift.struct", "path": ["Added"], "signatureSHA256": "c" * 64}
        additive_comparison = {"status": "passed", **release.api_baseline.compare_stable_release(
            baseline, additive, "1.2.0")}
        additive_line = copy.deepcopy(line)
        additive_line["candidate"]["stableBase"] = "1.2.0"
        additive_line["migration"]["requiredIncrement"] = "minor"
        additive_line["migration"]["reviewedComparisonSHA256"] = release.digest(additive_comparison)
        additive_fixtures = copy.deepcopy(fixtures)
        for name in ("EmbedSwitch", "BareReserve", "BareAcquire"):
            additive_fixtures["candidate"][name] = 0
        additive_fixtures["candidate"]["media"] = None
        self.assertEqual(release.build_decision(
            additive_line, baseline, additive, additive_comparison,
            additive_fixtures, identity)["requiredIncrement"], "minor")
        future_base = copy.deepcopy(candidate)
        future_candidate = copy.deepcopy(future_base)
        future_candidate["version"] = "2.1.0"
        future_candidate["modules"]["M"]["symbols"]["s:Added"] = {
            "kind": "swift.struct", "path": ["Added"], "signatureSHA256": "c" * 64}
        future_comparison = {"status": "passed", **release.api_baseline.compare_stable_release(
            future_base, future_candidate, "2.1.0")}
        future_line = copy.deepcopy(line)
        future_line["previous"].update({"tag": "v2.0.0+8", "stableBase": "2.0.0",
                                        "snapshotSHA256": release.digest(future_base)})
        future_line["candidate"]["stableBase"] = "2.1.0"
        future_line["migration"]["requiredIncrement"] = "minor"
        future_line["migration"]["reviewedComparisonSHA256"] = release.digest(future_comparison)
        future_fixtures = copy.deepcopy(fixtures)
        for receipt in future_fixtures.values():
            for name in ("EmbedSwitch", "BareReserve", "BareAcquire"):
                receipt[name] = 1
            receipt["media"] = "true false"
        future_line["previous"]["consumerSHA256"] = release.digest(
            future_fixtures["shipped"])
        future_decision = release.build_decision(
            future_line, future_base, future_candidate, future_comparison,
            future_fixtures, identity)
        self.assertEqual(future_decision["previousTag"], "v2.0.0+8")
        self.assertEqual(future_decision["requiredIncrement"], "minor")
        bad_fixtures = copy.deepcopy(future_fixtures)
        bad_fixtures["shipped"]["EmbedSwitch"] = 0
        bad_line = copy.deepcopy(future_line)
        bad_line["previous"]["consumerSHA256"] = release.digest(bad_fixtures["shipped"])
        with self.assertRaisesRegex(ValueError, "shipped exhaustive-switch"):
            release.build_decision(bad_line, future_base, future_candidate, future_comparison,
                                   bad_fixtures, identity)
        bad_fixtures = copy.deepcopy(future_fixtures)
        del bad_fixtures["candidate"]["media"]
        with self.assertRaisesRegex(ValueError, "candidate exhaustive-switch"):
            release.build_decision(future_line, future_base, future_candidate, future_comparison,
                                   bad_fixtures, identity)
        self.assertEqual(release.verify_decision(
            future_decision, future_line, future_base, future_candidate,
            future_comparison, future_fixtures, identity), future_decision)
        for tag in ("v2.0.0+0", "v2.0.0+01", "v2.0.0+37x", "v2.0.0+37+1",
                    "v2.0.0-beta", "v2.0+37", "v02.0.0+37", "v2.0.1+37"):
            with self.subTest(tag=tag), self.assertRaisesRegex(ValueError, "Release snapshot identity"):
                wrong_line = copy.deepcopy(future_line)
                wrong_line["previous"]["tag"] = tag
                release.build_decision(wrong_line, future_base, future_candidate,
                                       future_comparison, future_fixtures, identity)
        wrong_future_base = copy.deepcopy(future_base)
        wrong_future_base["version"] = "1.1.69"
        with self.assertRaisesRegex(ValueError, "Release snapshot identity"):
            release.build_decision(future_line, wrong_future_base, future_candidate,
                                   future_comparison, future_fixtures, identity)
        with tempfile.TemporaryDirectory() as temporary:
            bundle = Path(temporary) / "api-compatibility"
            self.assertEqual(release.write_bundle(bundle, line, baseline, candidate,
                                                   comparison, fixtures, identity), decision)
            self.assertEqual(release.verify_bundle(
                bundle, expected_identity=identity, expected_line=line), decision)
            (bundle / "comparison.json").write_text("{}\n")
            with self.assertRaises(ValueError):
                release.verify_bundle(bundle, expected_identity=identity)

    def test_previous_producer_binds_graph_bytes_and_chain(self):
        """A stale graph, foreign build or altered shipped receipt cannot seed TestCore."""
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            graphs = root / "graphs"
            graphs.mkdir()
            graph = {"module": {"name": "Owned", "platform": {"architecture": "arm64"}},
                     "symbols": [{"identifier": {"precise": "s:Owned"}, "accessLevel": "public",
                                  "kind": {"identifier": "swift.struct"},
                                  "pathComponents": ["Owned"],
                                  "declarationFragments": [{"kind": "keyword", "spelling": "struct"},
                                                           {"kind": "identifier", "spelling": "Owned"}],
                                  "docComment": {"lines": [{"text": "file:///first-export/Owned.swift"}]},
                                  "location": {"uri": "file:///first-export/Owned.swift"}}],
                     "relationships": []}
            (graphs / "Owned.symbols.json").write_text(json.dumps(graph))
            other = root / "second-export"
            other.mkdir()
            graph["symbols"][0]["location"]["uri"] = "file:///second-export/Owned.swift"
            graph["symbols"][0]["docComment"]["lines"][0]["text"] = "file:///second-export/Owned.swift"
            (other / "Owned.symbols.json").write_text(json.dumps(graph))
            self.assertEqual(release.graph_digest(graphs), release.graph_digest(other))
            archive = root / "graphs.tar.gz"
            with tarfile.open(archive, "w:gz") as stream:
                stream.add(graphs / "Owned.symbols.json", arcname="Owned.symbols.json")
            baseline = {"version": "1.1.69"}
            shipped = {"sourceRevision": "a" * 40}
            previous = {"tag": "v1.1.69", "revision": "a" * 40, "tree": "b" * 40,
                        "stableBase": "1.1.69", "lockSHA256": "c" * 64,
                        "snapshotSHA256": release.digest(baseline),
                        "graphSHA256": release.graph_digest(graphs),
                        "consumerSHA256": release.digest(shipped)}
            toolchain = {"compiler": "Swift 6.4.2", "sdk": "MacOSX27.2.sdk",
                         "target": "arm64-apple-macosx14.0",
                         "platform": {"architecture": "arm64"}}
            line = {"schemaVersion": 1, "previous": previous,
                    "candidate": {"stableBase": "2.0.0"}, "toolchain": toolchain}
            receipt = {"schemaVersion": 1, "status": "passed",
                       "sourceCommit": "d" * 40, "sourceTree": "e" * 40,
                       **{name: previous[name] for name in (
                           "tag", "revision", "tree", "lockSHA256",
                           "snapshotSHA256", "graphSHA256")},
                       "graphArchiveSHA256": hashlib.sha256(archive.read_bytes()).hexdigest(),
                       "shippedSHA256": release.digest(shipped), "buildId": "37",
                       "chainId": "35", **toolchain}
            self.assertEqual(release.verify_previous_producer(
                line, receipt, baseline, shipped, archive, "d" * 40, "e" * 40, "35", "37"), receipt)
            promoted_line = copy.deepcopy(line)
            promoted_line["previous"]["tag"] = "v1.1.69+37"
            promoted_receipt = copy.deepcopy(receipt)
            promoted_receipt["tag"] = "v1.1.69+37"
            self.assertEqual(release.verify_previous_producer(
                promoted_line, promoted_receipt, baseline, shipped, archive,
                "d" * 40, "e" * 40, "35", "37"), promoted_receipt)
            with self.assertRaisesRegex(ValueError, "producer tag differs"):
                release.verify_previous_producer(
                    promoted_line, receipt, baseline, shipped, archive,
                    "d" * 40, "e" * 40, "35", "37")
            with self.assertRaisesRegex(ValueError, "fields"):
                release.verify_previous_producer(
                    line, {}, baseline, shipped, archive, "d" * 40, "e" * 40, "35", "37")
            with self.assertRaisesRegex(ValueError, "candidate chain"):
                release.verify_previous_producer(
                    line, receipt, baseline, shipped, archive, "d" * 40, "e" * 40, "36", "37")
            with self.assertRaisesRegex(ValueError, "candidate chain"):
                release.verify_previous_producer(
                    line, receipt, baseline, shipped, archive, "d" * 40, "e" * 40, "35", "99")
            graph["symbols"][0]["declarationFragments"][1]["spelling"] = "Changed"
            (graphs / "Owned.symbols.json").write_text(json.dumps(graph))
            with tarfile.open(archive, "w:gz") as stream:
                stream.add(graphs / "Owned.symbols.json", arcname="Owned.symbols.json")
            receipt["graphArchiveSHA256"] = hashlib.sha256(archive.read_bytes()).hexdigest()
            with self.assertRaisesRegex(ValueError, "artifacts differ"):
                release.verify_previous_producer(
                    line, receipt, baseline, shipped, archive, "d" * 40, "e" * 40, "35", "37")


def matches_legacy(migrated, result):
    """Classify the external typecheck, allowing Swift's repeated annotated diagnostic."""
    errors = re.findall(r"\berror: (.+)", result.stderr)
    if not migrated:
        return result.returncode == 0 and not errors
    cases = re.findall(r"note: add missing case: (.+)", result.stderr)
    return (result.returncode == 1
            and set(errors) == {"switch must be exhaustive"} and cases == ["'.audio'"])


def matches_ambiguous(migrated, method, result):
    """Accept only the expected new overload diagnostic for an old bare reference."""
    errors = re.findall(r"\berror: (.+)", result.stderr)
    if not migrated:
        return result.returncode == 0 and not errors
    return result.returncode == 1 and set(errors) == {f"ambiguous use of '{method}'"}


def digest(data):
    """Fingerprint exact source, dependency or diagnostic bytes for comparison across receipts."""
    return hashlib.sha256(data).hexdigest()


def overload_diagnostic_digest(stderr: str, package: Path) -> str:
    """Hash a validated overload diagnostic with package note locations made relative.

    Swift records the absolute declaration path in ambiguity notes. Remove only
    the compiled package root from those location headers; retain the relative
    file, line, column, source excerpts and every diagnostic message.
    """
    prefix = re.escape(f"{package}/")
    portable = re.sub(rf"^{prefix}(?=[^\r\n]+:[0-9]+:[0-9]+: note: )", "", stderr, flags=re.MULTILINE)
    return digest(portable.encode())


def matrix(side, package, output, revision, stable_base):
    """Exercise one native build's reviewed stable-base contract and emit its receipt only on success."""
    migrated = release.uses_migrated_consumer_api(stable_base)
    debug = (package / ".build/debug").resolve(strict=True)
    commands = json.loads((debug / "description.json").read_text())["swiftCommands"]
    modules = {item["moduleName"]: item for item in commands.values()}
    build = modules["DiscordBotDSLTests"]
    args = build["otherArguments"]
    flags = [build["executable"], "-swift-version", "6", "-I", str(debug / "Modules")]
    # Consume Clang operands once. A forwarded -F is not another Swift search option.
    arguments = iter(args)
    for value in arguments:
        if value in ("-target", "-sdk", "-Xcc", "-F", "-I", "-L"):
            flags.extend((value, next(arguments)))
    receipt = {
        "side": side, "sourceRevision": revision,
        "compiler": subprocess.check_output([flags[0], "--version"], text=True).strip(),
        "target": args[args.index("-target") + 1],
        "sdk": Path(args[args.index("-sdk") + 1]).name if "-sdk" in args else None,
        "lockSHA256": digest((package / "Package.resolved").read_bytes()),
        "sources": {},
    }
    with tempfile.TemporaryDirectory() as temp:
        scratch = Path(temp)
        flags.extend(["-module-cache-path", str(scratch / "Modules")])
        for name in ["EmbedSwitch", "GatewayInitializer", "EmbedSwitchMigrated",
                     "BareReserve", "BareAcquire", "TypedReserve", "TypedAcquire",
                     "PolicyInitializers", "InjectedConformers"]:
            source = FIXTURES / f"{name}.swift"
            receipt["sources"][name] = digest(source.read_bytes())
            if name == "EmbedSwitchMigrated":
                if not migrated:
                    continue
                main = scratch / "main.swift"
                main.write_text("print(containsMedia(.audio), containsMedia(.article))\n")
                # A test job restores these objects from the macOS root archive.
                objects = [path for module in native_jobs.CONSUMER_LINK_MODULES
                           for path in modules[module]["objects"]]
                executable = scratch / "consumer"
                subprocess.run([*flags, source, main, *objects, "-o", executable], check=True)
                receipt["media"] = subprocess.check_output([executable], text=True).strip()
                if receipt["media"] != "true false":
                    raise ValueError("Incorrect migrated classification")
                continue
            result = subprocess.run([*flags, "-typecheck", source.name], cwd=FIXTURES,
                                    text=True, capture_output=True)
            receipt[name] = result.returncode
            if name in ("GatewayInitializer", "TypedReserve", "TypedAcquire",
                        "PolicyInitializers", "InjectedConformers"):
                if result.returncode:
                    raise ValueError(result.stderr or "Adapter typecheck failed")
            elif name in ("BareReserve", "BareAcquire"):
                if not matches_ambiguous(migrated, name.removeprefix("Bare").lower(), result):
                    raise ValueError(f"Unexpected {side} {name} typecheck ({result.returncode}) {result.stderr}")
                receipt[f"{name}DiagnosticSHA256"] = overload_diagnostic_digest(result.stderr, package)
            else:
                if not matches_legacy(migrated, result):
                    raise ValueError(f"Unexpected {side} typecheck ({result.returncode}) {result.stderr}")
                receipt["diagnosticSHA256"] = digest(result.stderr.encode())
                if result.stderr:
                    print(result.stderr)
    output.mkdir(parents=True, exist_ok=True)
    with (output / f"{side}.json").open("x") as stream:
        json.dump(receipt, stream, indent=2, sort_keys=True)
    print(json.dumps(receipt, sort_keys=True))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--matrix", action="store_true", required=True)
    parser.add_argument("--side", choices=["shipped", "candidate"], required=True)
    parser.add_argument("--stable-base", required=True, help="Reviewed stable version of the compiled package")
    parser.add_argument("--package", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--revision", required=True, help="Full source commit of the built package")
    options = parser.parse_args()
    if not re.fullmatch(r"[0-9a-f]{40}", options.revision):
        parser.error("--revision must be an exact commit")
    matrix(options.side, options.package.resolve(), options.output, options.revision, options.stable_base)
