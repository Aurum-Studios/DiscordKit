#!/usr/bin/env python3
# copyright:begin
# File: Tools/ci/release_compatibility.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Bind the shipped Swift source API, consumer fixtures and candidate to one decision.

This is an offline source-compatibility decision. A compiler graph cannot establish
binary ABI, conditional APIs on other platforms, or release publication.
"""

import hashlib
import io
import json
import re
import tarfile
import tempfile

from pathlib import Path
import sys


SCRIPTS = Path(__file__).resolve().parents[1] / "DiscordKitTools/scripts"
if str(SCRIPTS) not in sys.path:
    sys.path.insert(0, str(SCRIPTS))
import api_baseline


SHA1 = re.compile(r"[0-9a-f]{40}")
SHA256 = re.compile(r"[0-9a-f]{64}")
BUILD_ID = re.compile(r"[1-9][0-9]*|local")
# A shipped tag may carry the positive TeamCity certification number. The API
# snapshot still records only its canonical three-component stable base.
VERSION_COMPONENT = r"(?:0|[1-9][0-9]*)"
SHIPPED_TAG = re.compile(
    rf"v(?P<base>{VERSION_COMPONENT}\.{VERSION_COMPONENT}\.{VERSION_COMPONENT})"
    r"(?:\+(?P<certification>[1-9][0-9]*))?")
BUNDLE_NAMES = ("release-line.json", "previous.json", "candidate.json",
                "comparison.json", "fixtures.json", "identity.json",
                "api-compatibility.json")
PREVIOUS_NAMES = ("producer.json", "previous.json", "shipped.json", "graphs.tar.gz")
REQUIRED_FIXTURES = {"EmbedSwitch", "EmbedSwitchMigrated", "GatewayInitializer",
                     "BareReserve", "BareAcquire", "TypedReserve", "TypedAcquire",
                     "PolicyInitializers", "InjectedConformers"}


def digest(value):
    """Hash the exact normalized JSON value used by both producer and verifier."""
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"),
                                     allow_nan=False).encode()).hexdigest()


def graph_digest(directory: Path):
    """Bind the shard inventory and source API while ignoring export-local URIs.

    Raw Swift symbol graphs retain absolute source locations and documentation
    URLs. The reviewed API snapshot intentionally removes these fields, so a
    tag built in another work directory can satisfy the same source contract.
    The producer separately records its raw archive SHA-256 for byte integrity.
    """
    graphs = sorted(directory.glob("*.symbols.json"))
    require(bool(graphs) and all(path.is_file() and not path.is_symlink() for path in graphs),
            "Previous symbol graph inventory is missing or linked")
    modules = set()
    for path in graphs:
        graph = read_json(path)
        name = graph.get("module", {}).get("name")
        require(isinstance(name, str) and name, "Previous graph module is missing")
        if any(symbol.get("accessLevel") in {"public", "open"}
               for symbol in graph.get("symbols", [])):
            modules.add(name)
    require(bool(modules), "Previous public graph inventory is empty")
    normalized = api_baseline.snapshot(directory, modules, "0.0.0")
    return digest({"shards": [path.name for path in graphs], "sourceAPI": normalized})


def fixture_sources_digest(repository: Path):
    """Bind the external Swift sources compiled by both sides of the matrix."""
    sources = sorted((repository / "Tests/Fixtures/ReleaseCompatibility").glob("*.swift"))
    require(bool(sources) and all(path.is_file() and not path.is_symlink() for path in sources),
            "Consumer fixture sources are missing or linked")
    return digest({path.stem: hashlib.sha256(path.read_bytes()).hexdigest() for path in sources})


def archived_graph_digest(archive: Path):
    """Recompute the path-neutral graph anchor from every archived shard."""
    with tempfile.TemporaryDirectory(prefix="discordkit-previous-graphs-") as temporary:
        directory = Path(temporary)
        names = set()
        with tarfile.open(archive, "r:gz") as bundle:
            members = bundle.getmembers()
            require(0 < len(members) <= 512, "Previous graph archive inventory differs")
            for member in members:
                require(member.isfile() and re.fullmatch(r"[A-Za-z0-9_@.+-]+\.symbols\.json", member.name)
                        and member.name not in names and member.size <= 100_000_000,
                        "Previous graph archive contains an invalid entry")
                names.add(member.name)
                stream = bundle.extractfile(member)
                require(stream is not None, "Previous graph archive entry is unavailable")
                (directory / member.name).write_bytes(stream.read())
        return graph_digest(directory)


def verify_previous_producer(line, producer, baseline, shipped, graph_archive,
                             candidate_commit, candidate_tree, chain_id, producer_build_id):
    """Require the exact shipped tag, toolchain, graphs and same-chain producer."""
    expected = {"schemaVersion", "status", "sourceCommit", "sourceTree", "tag",
                "revision", "tree", "lockSHA256", "snapshotSHA256", "graphSHA256",
                "graphArchiveSHA256", "shippedSHA256", "buildId", "chainId",
                "compiler", "sdk", "target", "platform"}
    exact_keys(producer, expected, "shipped producer")
    previous, toolchain = line["previous"], line["toolchain"]
    require(producer["schemaVersion"] == 1 and producer["status"] == "passed"
            and producer["sourceCommit"] == candidate_commit
            and producer["sourceTree"] == candidate_tree
            and producer["chainId"] == chain_id
            and producer["buildId"] == producer_build_id
            and isinstance(producer["buildId"], str) and BUILD_ID.fullmatch(producer["buildId"]),
            "Shipped producer does not belong to this candidate chain")
    for key in ("tag", "revision", "tree", "lockSHA256", "snapshotSHA256", "graphSHA256"):
        require(producer[key] == previous[key], f"Shipped producer {key} differs")
    for key in ("compiler", "sdk", "target", "platform"):
        require(producer[key] == toolchain[key], f"Shipped producer {key} differs")
    require(producer["snapshotSHA256"] == digest(baseline)
            and producer["shippedSHA256"] == digest(shipped)
            and producer["shippedSHA256"] == previous["consumerSHA256"]
            and hashlib.sha256(graph_archive.read_bytes()).hexdigest() == producer["graphArchiveSHA256"]
            and archived_graph_digest(graph_archive) == previous["graphSHA256"],
            "Shipped producer artifacts differ")
    require(shipped.get("sourceRevision") == previous["revision"],
            "Shipped consumer source differs")
    return producer


def require(condition, message):
    """Reject incomplete or mismatched evidence before emitting a passing decision."""
    if not condition:
        raise ValueError(message)


def exact_keys(value, expected, name):
    """Require every contract field and reject unknown future fields until reviewed."""
    require(isinstance(value, dict) and set(value) == set(expected),
            f"Invalid {name} fields")


def sha(value, pattern, name):
    """Check a full lowercase evidence digest without coercing another type."""
    require(isinstance(value, str) and pattern.fullmatch(value), f"Invalid {name}")
    return value


def uses_migrated_consumer_api(stable_base: str) -> bool:
    """Select the fixture contract shipped in 2.0.0, independently of which side is being tested.

    The pre-2.0 switch and bare method references succeeded before the migration.
    Since 2.0.0 they must produce the known diagnostics and the migrated media
    fixture must run, even when the tested source is now the previous release.
    """
    return api_baseline.semantic_version(stable_base) >= (2, 0, 0)


def build_decision(line: dict, baseline: dict, candidate: dict, comparison: dict,
                   fixtures: dict, identity: dict) -> dict:
    """Recompute a stable release decision from verified graph and fixture inputs.

    The caller supplies Git and TeamCity identity observed at the candidate, not a
    value embedded in the source commit. The returned receipt is a job artifact.
    """
    exact_keys(line, {"schemaVersion", "previous", "candidate", "toolchain",
                      "migration"}, "release line")
    require(line["schemaVersion"] == 1, "Unsupported release line")
    previous = line["previous"]
    exact_keys(previous, {"tag", "revision", "tree", "stableBase", "lockSHA256",
                          "snapshotSHA256", "graphSHA256", "consumerSHA256"}, "previous release")
    exact_keys(line["candidate"], {"stableBase"}, "candidate release")
    migration = line["migration"]
    exact_keys(migration, {"requiredIncrement", "reviewedComparisonSHA256", "notes"},
               "reviewed migration")
    sha(migration["reviewedComparisonSHA256"], SHA256, "reviewed comparison")
    require(isinstance(migration["notes"], str) and migration["notes"],
            "Missing reviewed migration notes")
    toolchain = line["toolchain"]
    exact_keys(toolchain, {"compiler", "sdk", "target", "platform"}, "release toolchain")
    exact_keys(identity, {"candidateCommit", "candidateTree", "candidateLockSHA256",
                          "policySHA256", "previousProducerBuildId", "jobId",
                          "compiler", "sdk", "target", "platform",
                          "previousGraphSHA256", "previousProducerSHA256",
                          "fixtureSourcesSHA256"}, "release identity")
    exact_keys(fixtures, {"shipped", "candidate"}, "consumer fixtures")
    for name in ("revision", "tree"):
        sha(previous[name], SHA1, f"previous {name}")
    for name in ("lockSHA256", "snapshotSHA256", "graphSHA256", "consumerSHA256"):
        sha(previous[name], SHA256, f"previous {name}")
    for name in ("candidateCommit", "candidateTree"):
        sha(identity[name], SHA1, name)
    for name in ("candidateLockSHA256", "policySHA256", "previousGraphSHA256",
                 "previousProducerSHA256", "fixtureSourcesSHA256"):
        sha(identity[name], SHA256, name)
    for name in ("previousProducerBuildId", "jobId"):
        require(isinstance(identity[name], str) and BUILD_ID.fullmatch(identity[name]),
                f"Invalid {name}")
    for name in ("compiler", "sdk", "target"):
        require(isinstance(toolchain[name], str) and toolchain[name]
                and identity[name] == toolchain[name], f"Release {name} differs")
    require(identity["platform"] == toolchain["platform"],
            "Release platform differs")
    require(previous["graphSHA256"] == identity["previousGraphSHA256"],
            "Previous graph digest differs")
    require(isinstance(baseline, dict) and isinstance(candidate, dict)
            and "version" in baseline and "version" in candidate,
            "Release snapshot is missing its version")
    shipped_tag = SHIPPED_TAG.fullmatch(previous["tag"]) if isinstance(previous["tag"], str) else None
    require(shipped_tag is not None and shipped_tag.group("base") == previous["stableBase"]
            and baseline["version"] == previous["stableBase"]
            and candidate["version"] == line["candidate"]["stableBase"],
            "Release snapshot identity differs")
    require(digest(baseline) == previous["snapshotSHA256"],
            "Shipped snapshot digest differs")
    computed = api_baseline.compare_stable_release(baseline, candidate, candidate["version"])
    require(comparison == {"status": "passed", **computed},
            "API comparison differs from current graphs")
    require(digest(comparison) == migration["reviewedComparisonSHA256"]
            and computed["requiredIncrement"] == migration["requiredIncrement"],
            "Current comparison differs from reviewed migration decision")
    shipped, current = fixtures["shipped"], fixtures["candidate"]
    require(isinstance(shipped.get("sources"), dict)
            and REQUIRED_FIXTURES.issubset(shipped["sources"]),
            "Required consumer fixtures are missing")
    require(digest(shipped) == previous["consumerSHA256"]
            and shipped.get("sources") == current.get("sources")
            and digest(current.get("sources")) == identity["fixtureSourcesSHA256"],
            "Consumer fixture sources differ")
    for side, receipt, stable_base in (("shipped", shipped, previous["stableBase"]),
                                       ("candidate", current, candidate["version"])):
        require(isinstance(receipt, dict) and receipt.get("side") == side
                and receipt.get("sourceRevision") == (previous["revision"] if side == "shipped"
                                                       else identity["candidateCommit"])
                and receipt.get("compiler") == toolchain["compiler"]
                and receipt.get("target") == toolchain["target"]
                and receipt.get("sdk") == toolchain["sdk"]
                and receipt.get("lockSHA256") == (previous["lockSHA256"] if side == "shipped"
                                                   else identity["candidateLockSHA256"])
                and all(receipt.get(name) == 0 for name in ("GatewayInitializer", "PolicyInitializers",
                    "InjectedConformers", "TypedReserve", "TypedAcquire")),
                f"{side} consumer receipt differs")
        migrated = uses_migrated_consumer_api(stable_base)
        expected = 1 if migrated else 0
        require(receipt.get("EmbedSwitch") == expected
                and receipt.get("media") == ("true false" if migrated else None),
                f"{side} exhaustive-switch migration evidence differs")
        for name in ("BareReserve", "BareAcquire"):
            require(receipt.get(name) == expected, f"{side} {name} source migration evidence differs")
    required = computed["requiredIncrement"]
    return {
        "schemaVersion": 1, "status": "passed",
        "candidateCommit": identity["candidateCommit"],
        "candidateTree": identity["candidateTree"],
        "stableBase": candidate["version"],
        "previousTag": previous["tag"],
        "previousRevision": previous["revision"],
        "previousTree": previous["tree"],
        "previousGraphSHA256": previous["graphSHA256"],
        "previousProducerBuildId": identity["previousProducerBuildId"],
        "previousProducerSHA256": identity["previousProducerSHA256"],
        "jobId": identity["jobId"],
        "compiler": toolchain["compiler"],
        "sdk": toolchain["sdk"],
        "target": toolchain["target"],
        "platform": toolchain["platform"],
        "previousLockSHA256": previous["lockSHA256"],
        "candidateLockSHA256": identity["candidateLockSHA256"],
        "policySHA256": identity["policySHA256"],
        "baselineSnapshotSHA256": digest(baseline),
        "candidateSnapshotSHA256": digest(candidate),
        "comparisonSHA256": digest(comparison),
        "fixturesSHA256": digest(fixtures),
        "fixtureSourcesSHA256": identity["fixtureSourcesSHA256"],
        "requiredIncrement": required,
        "migrationDecision": migration,
    }


def verify_decision(decision: dict, line: dict, baseline: dict, candidate: dict,
                    comparison: dict, fixtures: dict, identity: dict) -> dict:
    """Accept a sealed decision only if every field rederives from current inputs."""
    expected = build_decision(line, baseline, candidate, comparison, fixtures, identity)
    require(decision == expected, "Sealed release decision differs from its evidence")
    return expected


def parse_json(contents):
    """Reject duplicate keys and nonfinite constants in exact evidence bytes."""
    def pairs(entries):
        """Keep one meaning for each JSON key."""
        result = {}
        for key, value in entries:
            require(key not in result, "Duplicate release evidence key")
            result[key] = value
        return result
    def invalid(value):
        """Reject nonfinite values that canonical JSON cannot bind."""
        raise ValueError(f"Invalid release evidence constant: {value}")
    return json.load(io.BytesIO(contents), object_pairs_hook=pairs, parse_constant=invalid)


def read_json(path):
    """Read one strict proof file without following a linked leaf."""
    require(path.is_file() and not path.is_symlink(), "Release evidence file is missing or linked")
    return parse_json(path.read_bytes())


def verify_bundle(bundle: Path, *, expected_identity=None, expected_line=None) -> dict:
    """Verify the complete seven-file TestCore artifact against observed identities.

    TestCore publishes this directory unchanged. Certification and promotion
    supply their independently observed identity and current committed release
    line; no file in the downloaded bundle may override those observations.
    """
    require(not bundle.is_symlink(), "Release proof bundle is linked")
    bundle = bundle.resolve(strict=True)
    require(bundle.is_dir(), "Release proof bundle is not a directory")
    entries = list(bundle.iterdir())
    require({path.name for path in entries} == set(BUNDLE_NAMES)
            and all(path.is_file() and not path.is_symlink() for path in entries),
            "Release proof bundle is missing, extra or linked")
    line, baseline, candidate, comparison, fixtures, identity, decision = (
        read_json(bundle / name) for name in BUNDLE_NAMES)
    if expected_identity is not None:
        require(identity == expected_identity, "Release proof identity differs from observed producer")
    if expected_line is not None:
        require(line == expected_line, "Release line differs from current approved policy")
    return verify_decision(decision, line, baseline, candidate, comparison, fixtures, identity)


def write_bundle(bundle: Path, line: dict, baseline: dict, candidate: dict,
                 comparison: dict, fixtures: dict, identity: dict) -> dict:
    """Create a complete new TestCore artifact only after its decision passes."""
    decision = build_decision(line, baseline, candidate, comparison, fixtures, identity)
    bundle.mkdir(parents=True, exist_ok=False)
    values = (line, baseline, candidate, comparison, fixtures, identity, decision)
    for name, value in zip(BUNDLE_NAMES, values):
        with (bundle / name).open("x") as stream:
            json.dump(value, stream, indent=2, sort_keys=True, allow_nan=False)
            stream.write("\n")
    verify_bundle(bundle, expected_identity=identity, expected_line=line)
    return decision


def directory_digest(directory: Path, names):
    """Hash one complete flat artifact directory, including names and exact bytes."""
    require(not directory.is_symlink() and directory.is_dir(),
            "Release evidence directory is missing or linked")
    files = list(directory.iterdir())
    require({path.name for path in files} == set(names)
            and all(path.is_file() and not path.is_symlink() for path in files),
            "Release evidence directory inventory differs")
    contents = {path.name: path.read_bytes() for path in files}
    return digest({name: {"sha256": hashlib.sha256(data).hexdigest(),
                          "bytes": len(data)} for name, data in contents.items()})


def verify_ci_proof(line, bundle: Path, previous: Path, *, revision, tree,
                    lock_sha, policy_sha, fixture_sources_sha, test_build_id,
                    previous_build_id, chain_id):
    """Reconcile both same-chain producers against observed candidate inputs.

    The caller obtains source digests, Git tree and build IDs independently.
    No downloaded receipt can select its own expected producer or revision.
    """
    previous_digest = directory_digest(previous, PREVIOUS_NAMES)
    producer = read_json(previous / "producer.json")
    baseline = read_json(previous / "previous.json")
    shipped = read_json(previous / "shipped.json")
    verify_previous_producer(line, producer, baseline, shipped,
                             previous / "graphs.tar.gz", revision, tree,
                             chain_id, previous_build_id)
    identity = {
        "candidateCommit": revision, "candidateTree": tree,
        "candidateLockSHA256": lock_sha, "policySHA256": policy_sha,
        "fixtureSourcesSHA256": fixture_sources_sha,
        "previousProducerBuildId": previous_build_id,
        "previousProducerSHA256": digest(producer), "jobId": test_build_id,
        "compiler": producer["compiler"], "sdk": producer["sdk"],
        "target": producer["target"], "platform": producer["platform"],
        "previousGraphSHA256": producer["graphSHA256"],
    }
    decision = verify_bundle(bundle, expected_identity=identity, expected_line=line)
    return {
        "status": "passed", "decision": decision,
        "bundleSHA256": directory_digest(bundle, BUNDLE_NAMES),
        "previousBundleSHA256": previous_digest,
        "previousBuildId": previous_build_id,
        "testCoreBuildId": test_build_id,
        "chainId": chain_id,
    }
