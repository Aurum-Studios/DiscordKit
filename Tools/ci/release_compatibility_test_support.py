# copyright:begin
# File: Tools/ci/release_compatibility_test_support.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Create isolated fake Git and source-API receipts for offline release-gate tests."""

import hashlib
import json
from pathlib import Path
import subprocess
import tarfile

import release_compatibility as release


FIXTURE_NAMES = ("EmbedSwitch", "EmbedSwitchMigrated", "GatewayInitializer",
                 "BareReserve", "BareAcquire", "TypedReserve", "TypedAcquire",
                 "PolicyInitializers", "InjectedConformers")


def write_json(path, value):
    """Write one synthetic evidence object under its owned temporary checkout."""
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def git(repository, *arguments):
    """Run literal Git arguments against the isolated fake release checkout."""
    return subprocess.check_output(["git", "-C", str(repository), *arguments],
                                   text=True).strip()


def commit(repository, message):
    """Record an immutable fixture revision with a test-only author identity."""
    git(repository, "add", "--", ".")
    git(repository, "-c", "user.name=CI", "-c", "user.email=ci@example.invalid",
        "-c", "core.hooksPath=/dev/null", "commit", "-qm", message)
    return git(repository, "rev-parse", "HEAD")


def candidate_repository(repository):
    """Create a previous tag and a candidate with a reviewed stable release line."""
    repository.mkdir(parents=True, exist_ok=True)
    git(repository, "init", "-q")
    (repository / "Package.swift").write_text("// offline fixture\n")
    (repository / "Package.resolved").write_text("previous lock\n")
    previous_revision = commit(repository, "shipped")
    previous_tree = git(repository, "rev-parse", "HEAD^{tree}")
    git(repository, "tag", "v1.1.69")
    previous_lock = hashlib.sha256((repository / "Package.resolved").read_bytes()).hexdigest()
    (repository / "Package.resolved").write_text("candidate lock\n")
    policy = repository / "Tools/DiscordKitTools/release-policy.json"
    write_json(policy, {"fixture": "approved policy"})
    fixture_dir = repository / "Tests/Fixtures/ReleaseCompatibility"
    fixture_dir.mkdir(parents=True)
    for name in FIXTURE_NAMES:
        (fixture_dir / f"{name}.swift").write_text(f"// {name} fixture\n")
    sources = {name: hashlib.sha256(
        (fixture_dir / f"{name}.swift").read_bytes()).hexdigest() for name in FIXTURE_NAMES}
    baseline = {"schemaVersion": 1, "version": "1.1.69",
                "platform": {"architecture": "arm64"},
                "qualification": "source_api_snapshot_only", "modules": {"Owned": {
                    "symbols": {"s:Owned": {"signatureSHA256": "a" * 64,
                                            "kind": "swift.struct", "path": ["Owned"]}},
                    "relationships": []}}}
    candidate = json.loads(json.dumps(baseline))
    candidate["version"] = "2.0.0"
    candidate["modules"]["Owned"]["symbols"]["s:Owned"]["signatureSHA256"] = "b" * 64
    comparison = {"status": "passed", **release.api_baseline.compare_stable_release(
        baseline, candidate, "2.0.0")}
    graph = {"module": {"name": "Owned", "platform": baseline["platform"]},
             "symbols": [{"identifier": {"precise": "s:Owned"}, "accessLevel": "public",
                          "kind": {"identifier": "swift.struct"}, "pathComponents": ["Owned"],
                          "declarationFragments": [{"kind": "keyword", "spelling": "struct"}]}],
             "relationships": []}
    graph_dir = repository / ".build/fake-previous-graphs"
    write_json(graph_dir / "Owned.symbols.json", graph)
    toolchain = {"compiler": "Swift test 6.4.2", "sdk": "MacOSX26.sdk",
                 "target": "arm64-apple-macosx14.0", "platform": baseline["platform"]}
    shipped = fixture_receipt("shipped", previous_revision, previous_lock, sources, toolchain)
    line = {"schemaVersion": 1,
            "previous": {"tag": "v1.1.69", "revision": previous_revision,
                         "tree": previous_tree, "stableBase": "1.1.69",
                         "lockSHA256": previous_lock,
                         "snapshotSHA256": release.digest(baseline),
                         "graphSHA256": release.graph_digest(graph_dir),
                         "consumerSHA256": release.digest(shipped)},
            "candidate": {"stableBase": "2.0.0"},
            "toolchain": toolchain,
            "migration": {"requiredIncrement": "major",
                          "reviewedComparisonSHA256": release.digest(comparison),
                          "notes": "Review the synthetic breaking API."}}
    write_json(repository / "Docs/Release/release-line.json", line)
    revision = commit(repository, "candidate")
    tree = git(repository, "rev-parse", "HEAD^{tree}")
    return {"revision": revision, "tree": tree, "line": line,
            "baseline": baseline, "candidate": candidate, "comparison": comparison,
            "shipped": shipped, "sources": sources, "graphDir": graph_dir}


def fixture_receipt(side, revision, lock_sha, sources, toolchain):
    """Report only scripted compiler outcomes; no real Swift compiler is invoked."""
    receipt = {"side": side, "sourceRevision": revision,
               "lockSHA256": lock_sha, "sources": sources,
               "compiler": toolchain["compiler"], "sdk": toolchain["sdk"],
               "target": toolchain["target"], "GatewayInitializer": 0,
               "PolicyInitializers": 0, "InjectedConformers": 0,
               "EmbedSwitch": 0 if side == "shipped" else 1,
               "BareReserve": 0 if side == "shipped" else 1,
               "BareAcquire": 0 if side == "shipped" else 1,
               "TypedReserve": 0, "TypedAcquire": 0}
    if side == "candidate":
        receipt["media"] = "true false"
    return receipt


def stage_proof(repository, incoming, fixture, *, previous_build="13",
                test_build="14", chain="11"):
    """Write the two complete fake same-chain producer bundles under incoming."""
    incoming.mkdir(parents=True, exist_ok=True)
    previous = incoming / "previous-release"
    previous.mkdir()
    graph_archive = previous / "graphs.tar.gz"
    with tarfile.open(graph_archive, "w:gz") as archive:
        graph = fixture["graphDir"] / "Owned.symbols.json"
        archive.add(graph, arcname=graph.name)
    write_json(previous / "previous.json", fixture["baseline"])
    write_json(previous / "shipped.json", fixture["shipped"])
    line = fixture["line"]
    producer = {"schemaVersion": 1, "status": "passed",
                "sourceCommit": fixture["revision"], "sourceTree": fixture["tree"],
                "tag": line["previous"]["tag"], "revision": line["previous"]["revision"],
                "tree": line["previous"]["tree"], "lockSHA256": line["previous"]["lockSHA256"],
                "snapshotSHA256": release.digest(fixture["baseline"]),
                "graphSHA256": line["previous"]["graphSHA256"],
                "graphArchiveSHA256": hashlib.sha256(graph_archive.read_bytes()).hexdigest(),
                "shippedSHA256": release.digest(fixture["shipped"]),
                "buildId": previous_build, "chainId": chain, **line["toolchain"]}
    write_json(previous / "producer.json", producer)
    current = fixture_receipt(
        "candidate", fixture["revision"],
        hashlib.sha256((repository / "Package.resolved").read_bytes()).hexdigest(),
        fixture["sources"], line["toolchain"])
    identity = {"candidateCommit": fixture["revision"], "candidateTree": fixture["tree"],
                "candidateLockSHA256": current["lockSHA256"],
                "policySHA256": hashlib.sha256(
                    (repository / "Tools/DiscordKitTools/release-policy.json").read_bytes()).hexdigest(),
                "fixtureSourcesSHA256": release.fixture_sources_digest(repository),
                "previousProducerBuildId": previous_build,
                "previousProducerSHA256": release.digest(producer),
                "jobId": test_build,
                "compiler": current["compiler"], "sdk": current["sdk"],
                "target": current["target"], "platform": line["toolchain"]["platform"],
                "previousGraphSHA256": producer["graphSHA256"]}
    decision = release.write_bundle(
        incoming / "api-compatibility", line, fixture["baseline"], fixture["candidate"],
        fixture["comparison"], {"shipped": fixture["shipped"], "candidate": current},
        identity)
    return {"producer": producer, "identity": identity, "decision": decision}
