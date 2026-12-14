# copyright:begin
# File: Tools/ci/test_release_compatibility.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Exercise public consumer shapes offline or against an explicitly built SwiftPM export."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch

FIXTURES = Path(__file__).resolve().parents[2] / "Tests/Fixtures/ReleaseCompatibility"


class ConsumerTests(unittest.TestCase):
    """Keep missing modules and unrelated compiler errors distinct from the intended source break."""

    def test_legacy_consumer_matrix(self):
        """Accept only success on the tag and exactly the missing audio case on the candidate."""
        missing = "test.swift:2:1: error: switch must be exhaustive\nnote: add missing case: '.audio'"
        for side, status, diagnostic, expected in [
            ("shipped", 0, "", True), ("shipped", 1, missing, False),
            ("candidate", 1, missing, True), ("candidate", 0, "", False),
            ("candidate", 1, "error: no such module 'DiscordModels'", False),
            ("candidate", 1, missing.replace("audio", "newCase"), False),
            ("candidate", 1, missing + "\nerror: unrelated", False),
            ("candidate", 1, missing + "\nnote: add missing case: '.other'", False),
            ("candidate", -9, missing, False),
        ]:
            with self.subTest(side=side, diagnostic=diagnostic, status=status):
                result = subprocess.CompletedProcess([], status, "", diagnostic)
                self.assertEqual(expected, matches_legacy(side, result))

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
            with patch("subprocess.check_output", side_effect=["swift", "swift", "true false"]), \
                    patch("subprocess.run", side_effect=[success, success, missing, success, success]) as run, \
                    patch("builtins.print"):
                matrix("shipped", package, output)
                matrix("candidate", package, output)
            self.assertEqual(run.call_args.args[0].count("-F"), 1)
            old, new = [json.loads((output / f"{side}.json").read_text()) for side in ("shipped", "candidate")]
            self.assertEqual((old["EmbedSwitch"], new["EmbedSwitch"], new["media"]), (0, 1, "true false"))
            self.assertEqual(old["sources"], new["sources"])


def matches_legacy(side, result):
    """Classify the external typecheck, allowing Swift's repeated annotated diagnostic."""
    errors = re.findall(r"\berror: (.+)", result.stderr)
    if side == "shipped":
        return result.returncode == 0 and not errors
    cases = re.findall(r"note: add missing case: (.+)", result.stderr)
    return (side == "candidate" and result.returncode == 1
            and set(errors) == {"switch must be exhaustive"} and cases == ["'.audio'"])


def digest(data):
    """Fingerprint exact source, dependency or diagnostic bytes for comparison across receipts."""
    return hashlib.sha256(data).hexdigest()


def matrix(side, package, output):
    """Compile external clients against one frozen native build, writing a fresh receipt only on success."""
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
        "side": side, "compiler": subprocess.check_output([flags[0], "--version"], text=True).strip(),
        "target": args[args.index("-target") + 1],
        "sdk": Path(args[args.index("-sdk") + 1]).name if "-sdk" in args else None,
        "lockSHA256": digest((package / "Package.resolved").read_bytes()),
        "sources": {},
    }
    with tempfile.TemporaryDirectory() as temp:
        scratch = Path(temp)
        flags.extend(["-module-cache-path", str(scratch / "Modules")])
        for name in ["EmbedSwitch", "GatewayInitializer", "EmbedSwitchMigrated"]:
            source = FIXTURES / f"{name}.swift"
            receipt["sources"][name] = digest(source.read_bytes())
            if name == "EmbedSwitchMigrated":
                if side == "shipped":
                    continue
                main = scratch / "main.swift"
                main.write_text("print(containsMedia(.audio), containsMedia(.article))\n")
                objects = [path for module in ("DiscordBits", "DiscordCore", "DiscordModels")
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
            if name == "GatewayInitializer":
                if result.returncode:
                    raise ValueError(result.stderr or "Adapter typecheck failed")
            else:
                if not matches_legacy(side, result):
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
    parser.add_argument("--package", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    options = parser.parse_args()
    matrix(options.side, options.package.resolve(), options.output)
