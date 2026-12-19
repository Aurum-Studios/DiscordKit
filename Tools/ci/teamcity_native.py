#!/usr/bin/env python3
# File: Tools/ci/teamcity_native.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Run one native phase in the DiscordKit TeamCity build chain."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time

import build_documentation_site
import documentation_inputs
import linux_ci
import native_jobs
import native_receipts
import package_source
import platform_probe
import release_compatibility
import scheduling_policy
import suite_groups


REPOSITORY = Path(__file__).resolve().parents[2]
TEAMCITY_STATE = Path(".build/teamcity")
PLATFORMS = ("linux-x64", "macos-arm64")
BUILD_COMPONENTS = (*native_jobs.COMPONENTS, "apple")
DIRECT_TESTS = tuple(component for component in native_jobs.COMPONENTS if component not in ("root", "release"))
GROUPS = {name: (("root", name),) for name in suite_groups.GROUP_NAMES}
GROUPS.update({component: ((component, component),) for component in DIRECT_TESTS})
GROUPS.update(authoring=(("macros", "macros"), ("extensions", "extensions")),
              benchmarks=tuple((component, component) for component in ("benchmarks", *native_jobs.TIMING_PACKAGES)),
              audit=(("tooling", "audit"),))
API_COMPONENTS = {
    "root": (None, ("api-baseline-1.1.69.json", "api-baseline.json",
                       *(f"api-baseline-0.{minor}.0.json" for minor in range(15, 20)))),
    "macros": ("0.15.0", ("api-baseline-macros-0.15.0.json",)),
    "extensions": ("0.15.0", ("api-baseline-extensions-0.15.0.json",)),
}
# The Linux agent can admit just one compiler job. Allow 40 minutes per
# command for the large graphs. Load builds both debug and optimized products.
LINUX_COMPILE_COMMAND_SECONDS = 2400
LINUX_COMPILE_BUDGETS = {"root": 2460, "release": 7200, "load": 2 * LINUX_COMPILE_COMMAND_SECONDS + 60}
# A hosted macOS cold root build can also admit only one worker. Reserve
# another 20 minutes for the separate public-symbol pass within the same budget.
MACOS_ROOT_COMPILE_COMMAND_SECONDS = 2400
MACOS_ROOT_COMPILE_BUDGET_SECONDS = 3600


def api_components(repository):
    """Take the root shipping version from the reviewed release line."""
    line = release_compatibility.read_json(repository / "Docs/Release/release-line.json")
    version = line["candidate"]["stableBase"]
    release_compatibility.api_baseline.semantic_version(version)
    return {"root": (version, API_COMPONENTS["root"][1]),
            **{name: value for name, value in API_COMPONENTS.items() if name != "root"}}


def producer_timeout(deadline, limit, now=None):
    """Bound every shipped-tag compiler stage under one elapsed producer budget."""
    remaining = deadline - (time.monotonic() if now is None else now)
    if remaining <= 0:
        raise TimeoutError("Shipped source API producer exhausted its elapsed budget")
    return min(limit, remaining)


def run_previous_step(evidence, name, command, cwd, deadline, timeout):
    """Supervise one shipped-tag child and retain its bounded process receipt."""
    supervised = linux_ci.Command(name, tuple(map(str, command)),
                                  producer_timeout(deadline, timeout),
                                  stage="previous-release")
    report = {"status": "running", "commands": []}
    native_jobs.execute_commands([supervised], cwd, evidence / name, report,
                                 deadline=deadline)


def verify_checkout(repository):
    """Require precisely the committed revision assigned by TeamCity."""
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repository, text=True).strip()
    execution = native_receipts.execution_identity(repository)
    if execution["scope"] == "teamcity" and execution["revision"] != revision:
        raise ValueError("checkout does not match the assigned TeamCity revision")
    status = subprocess.check_output(["git", "status", "--porcelain", "--untracked-files=no"], cwd=repository)
    if status:
        raise ValueError("native CI requires unchanged tracked sources and dependency pins")
    return revision, execution


def qualify(repository, target, evidence):
    """Prove the native compiler/runtime and compare SwiftPM's evaluated inventory."""
    platform_probe.probe(repository, evidence / "platform", target)
    policy = scheduling_policy.load_policy()
    scheduling_policy.validate_source_inventory(policy, repository)
    report = {"status": "running", "commands": []}
    with native_jobs.execution_report(evidence / "manifest", report):
        targets = native_jobs.dump_targets(repository, output=evidence / "manifest", report=report)
        if targets != sorted(policy["inventory"]["rootTargets"]):
            raise ValueError("evaluated SwiftPM inventory differs from reviewed source inventory")
        builds, tests = native_jobs.matrices(targets, target)
        native_jobs.write_json(evidence / "build-matrix.json", builds)
        native_jobs.write_json(evidence / "test-matrix.json", tests)


def execute(repository, evidence, name, arguments, timeout):
    """Keep a supervised command, its deadline, and output in TeamCity artifacts."""
    command = linux_ci.Command(name, tuple(map(str, arguments)), timeout, stage="teamcity-native")
    report = {"status": "running", "commands": []}
    with native_jobs.execution_report(evidence / name, report):
        native_jobs.execute_commands([command], repository, evidence / name, report,
                                     deadline=time.monotonic() + timeout)


def build(repository, target, component, jobs, output, evidence):
    """Build an independent graph once and produce a provenance-sealed archive."""
    if component == "apple":
        linux_ci.native_preflight(repository, evidence / "host", target)
        execute(repository, evidence, "apple-compile", [sys.executable, "Tools/ci/compile_apple.py",
                "--repository", repository, "--output", evidence / "apple-compile.json"], 2400)
        return
    compile_budget = LINUX_COMPILE_BUDGETS.get(component) if target == "linux-x64" else None
    command_timeout = LINUX_COMPILE_COMMAND_SECONDS if compile_budget else None
    if target == "macos-arm64" and component == "root":
        command_timeout = MACOS_ROOT_COMPILE_COMMAND_SECONDS
        compile_budget = MACOS_ROOT_COMPILE_BUDGET_SECONDS
    native_jobs.compile_component(repository, component, target, jobs, evidence, output / f"{component}.tar.gz",
                                  archive_exclusions=(repository / TEAMCITY_STATE,),
                                  command_timeout=command_timeout,
                                  compile_budget_seconds=compile_budget)


def previous_release(repository, target, jobs, output, evidence):
    """Build the immutable shipped tag independently of the candidate's test job.

    This producer keeps its source and compiler outputs in one owned temporary
    export. Its artifact binds every graph shard and shipped consumer fixture.
    """
    if target != "macos-arm64":
        raise ValueError("The shipped source API producer requires macOS")
    line = release_compatibility.read_json(repository / "Docs/Release/release-line.json")
    previous = line["previous"]
    tag = previous["tag"]
    revision = subprocess.check_output(
        ["git", "rev-parse", f"{tag}^{{commit}}"], cwd=repository, text=True).strip()
    tree = subprocess.check_output(
        ["git", "rev-parse", f"{tag}^{{tree}}"], cwd=repository, text=True).strip()
    if (revision, tree) != (previous["revision"], previous["tree"]):
        raise ValueError("Local shipped tag does not match the reviewed release line")
    commit = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repository, text=True).strip()
    source_tree = subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"],
                                          cwd=repository, text=True).strip()
    execution = native_receipts.execution_identity(repository)
    artifacts = output / "previous-release"
    artifacts.mkdir(parents=True, exist_ok=False)
    scratch = output.parent / "work"
    scratch.mkdir(parents=True, exist_ok=True)
    deadline = time.monotonic() + 145 * 60  # Five minutes remain for artifact sealing inside the 150-minute job.
    with tempfile.TemporaryDirectory(prefix="shipped-", dir=scratch) as temporary:
        export = Path(temporary) / "DiscordKit"
        export.mkdir()
        with (Path(temporary) / "source.tar").open("wb") as stream:
            subprocess.run(["git", "archive", "--format=tar", tag], cwd=repository,
                           stdout=stream, check=True, timeout=producer_timeout(deadline, 120))
        with tarfile.open(Path(temporary) / "source.tar") as archive:
            archive.extractall(export, filter="data")
        if hashlib.sha256((export / "Package.resolved").read_bytes()).hexdigest() != previous["lockSHA256"]:
            raise ValueError("Shipped source lock differs from release line")

        run_previous_step(evidence, "build-tests", ["swift", "build", "--package-path", str(export),
                   "--build-tests", "--force-resolved-versions", "--build-system", "native",
                   "--disable-experimental-prebuilts", "--jobs", str(jobs)], export, deadline, 5400)
        run_previous_step(evidence, "graphs", [sys.executable, "Tools/ci/emit_symbol_graphs.py",
                   "--repository", str(export), "--jobs", str(jobs)], repository, deadline, 2700)
        run_previous_step(evidence, "snapshot", [sys.executable, "Tools/DiscordKitTools/scripts/api_baseline.py",
                   "snapshot", "--repository", str(export), "--symbolgraphs",
                   str(export / ".build/out/symbolgraph"), "--version", previous["stableBase"],
                   "--output", str(artifacts / "previous.json")], repository, deadline, 300)
        run_previous_step(evidence, "consumers", [sys.executable, "Tools/ci/test_release_compatibility.py",
                   "--matrix", "--side", "shipped", "--stable-base", previous["stableBase"], "--package", str(export),
                   "--output", str(artifacts), "--revision", revision], repository, deadline, 300)
        graph_dir = export / ".build/out/symbolgraph"
        graph_archive = artifacts / "graphs.tar.gz"
        with tarfile.open(graph_archive, "w:gz") as archive:
            for graph in sorted(graph_dir.glob("*.symbols.json")):
                archive.add(graph, arcname=graph.name, recursive=False)
        baseline = release_compatibility.read_json(artifacts / "previous.json")
        shipped = release_compatibility.read_json(artifacts / "shipped.json")
        graph_hash = release_compatibility.graph_digest(graph_dir)
        if (release_compatibility.digest(baseline) != previous["snapshotSHA256"]
                or graph_hash != previous["graphSHA256"]
                or shipped["compiler"] != line["toolchain"]["compiler"]
                or shipped["sdk"] != line["toolchain"]["sdk"]
                or shipped["target"] != line["toolchain"]["target"]
                or baseline["platform"] != line["toolchain"]["platform"]):
            raise ValueError("Shipped tag compiler, target or graphs differ from release line")
        receipt = {
            "schemaVersion": 1, "status": "passed", "sourceCommit": commit,
            "sourceTree": source_tree, "tag": tag, "revision": revision, "tree": tree,
            "lockSHA256": previous["lockSHA256"],
            "snapshotSHA256": release_compatibility.digest(baseline),
            "graphSHA256": graph_hash,
            "graphArchiveSHA256": hashlib.sha256(graph_archive.read_bytes()).hexdigest(),
            "shippedSHA256": release_compatibility.digest(shipped),
            "buildId": execution["buildID"] if execution["scope"] == "teamcity" else "local",
            "chainId": execution["qualificationID"] if execution["scope"] == "teamcity" else "local",
            "compiler": shipped["compiler"], "sdk": shipped["sdk"],
            "target": shipped["target"], "platform": baseline["platform"],
        }
        release_compatibility.verify_previous_producer(
            line, receipt, baseline, shipped, graph_archive, commit, source_tree,
            receipt["chainId"], receipt["buildId"])
        (artifacts / "producer.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")


def check(repository, target, group, jobs, inputs, output, evidence):
    """Run pinned test groups against exact same-chain outputs or run compiler fixtures."""
    if group == "fixtures":
        linux_ci.native_preflight(repository, evidence / "host", target)
        jobs = native_jobs.bounded_jobs(jobs)
        for module in ("dsl_compile_fixtures", "dsl_extension_fixtures"):
            execute(repository, evidence, module, [sys.executable, f"Tools/ci/{module}.py",
                    "--repository", repository, "--jobs", jobs, "--timeout", 1200], 2400)
    elif group == "public-api":
        public_api(repository, target, inputs, output, evidence)
    else:
        for component, suite in GROUPS[group]:
            native_jobs.run_tests(repository, component, suite, target, jobs, evidence / component,
                                  inputs / f"{component}.tar.gz")


def clean_check_outputs(repository, group):
    """Remove only untracked SwiftPM output that could collide with the next archive restore."""
    components = API_COMPONENTS if group == "public-api" else (
        component for component, _ in GROUPS.get(group, ())
    )
    roots = sorted({root for component in components for root in native_jobs.build_roots(component)})
    if roots:
        subprocess.run(["git", "clean", "-ffdx", "-e", "/.build/teamcity/", "--", *roots],
                       cwd=repository, check=True)


def public_api(repository, target, inputs, output, evidence):
    """Compare all reviewed API baselines and seal strict DocC conversions once."""
    docc = shutil.which("docc") or subprocess.check_output(["xcrun", "--find", "docc"], text=True).strip()
    script = "Tools/DiscordKitTools/scripts/api_baseline.py"
    for component, (version, baselines) in api_components(repository).items():
        native_jobs.restore_archive(repository, component, target, inputs / f"{component}.tar.gz",
                                    evidence / component)
        relative_package = native_jobs.PACKAGES[component]
        snapshot = evidence / f"current-{component}-api.json"
        api_scope = [] if component == "root" else ["--authoring-package", relative_package]
        execute(repository, evidence, f"snapshot-{component}",
                [sys.executable, script, "snapshot", "--repository", repository,
                 *api_scope,
                 "--symbolgraphs", repository / relative_package / ".build/out/symbolgraph",
                 "--version", version, "--output", snapshot], 300)
        for baseline in baselines:
            name = f"compare-{component}-{Path(baseline).stem}"
            execute(repository, evidence, name, [sys.executable, script, "check",
                    "--baseline", repository / "Docs/Release" / baseline, "--candidate", snapshot,
                    "--version", version, "--output", evidence / f"{name}.json"], 300)
        if component == "root":
            line = release_compatibility.read_json(repository / "Docs/Release/release-line.json")
            previous_root = inputs / "previous-release"
            producer = release_compatibility.read_json(previous_root / "producer.json")
            baseline = release_compatibility.read_json(previous_root / "previous.json")
            shipped = release_compatibility.read_json(previous_root / "shipped.json")
            commit = subprocess.check_output(["git", "rev-parse", "HEAD"],
                                             cwd=repository, text=True).strip()
            tree = subprocess.check_output(["git", "rev-parse", "HEAD^{tree}"],
                                           cwd=repository, text=True).strip()
            execution = native_receipts.execution_identity(repository)
            chain = execution["qualificationID"] if execution["scope"] == "teamcity" else "local"
            selected_previous = (os.environ.get("DISCORDKIT_PREVIOUS_BUILD_ID", "")
                                 if execution["scope"] == "teamcity" else "local")
            release_compatibility.verify_previous_producer(
                line, producer, baseline, shipped, previous_root / "graphs.tar.gz",
                commit, tree, chain, selected_previous)
            current = release_compatibility.read_json(snapshot)
            comparison = {"status": "passed", **release_compatibility.api_baseline.compare(
                baseline, current, version)}
            candidate_fixtures = evidence / "candidate-consumers"
            execute(repository, evidence, "candidate-consumers",
                    [sys.executable, "Tools/ci/test_release_compatibility.py", "--matrix",
                     "--side", "candidate", "--stable-base", version, "--package", repository, "--output",
                     candidate_fixtures, "--revision", commit], 300)
            fixtures = {"shipped": shipped, "candidate": release_compatibility.read_json(
                candidate_fixtures / "candidate.json")}
            identity = {
                "candidateCommit": commit, "candidateTree": tree,
                "candidateLockSHA256": hashlib.sha256(
                    (repository / "Package.resolved").read_bytes()).hexdigest(),
                "policySHA256": hashlib.sha256(
                    (repository / "Tools/DiscordKitTools/release-policy.json").read_bytes()).hexdigest(),
                "previousProducerBuildId": producer["buildId"],
                "previousProducerSHA256": release_compatibility.digest(producer),
                "jobId": execution["buildID"] if execution["scope"] == "teamcity" else "local",
                "compiler": fixtures["candidate"]["compiler"],
                "sdk": fixtures["candidate"]["sdk"],
                "target": fixtures["candidate"]["target"],
                "platform": current["platform"],
                "previousGraphSHA256": producer["graphSHA256"],
                "fixtureSourcesSHA256": release_compatibility.fixture_sources_digest(repository),
            }
            release_compatibility.write_bundle(
                output / "api-compatibility", line, baseline, current,
                comparison, fixtures, identity)
        converted = output.parent / "work" / "docc" / component
        try:
            documentation_inputs.prepare(repository, component, converted,
                                         output / "documentation-inputs" / f"{component}.tar.gz",
                                         evidence / f"documentation-{component}.json", docc)
        finally:
            preparation = converted.with_name(converted.name + "-preparation")
            if preparation.is_dir():
                shutil.move(preparation, evidence / f"documentation-{component}-preparation")


def documentation(repository, jobs, inputs, output, evidence):
    """Merge same-chain DocC inputs into a native archive and package it for download."""
    destination = output.parent / "work" / build_documentation_site.ARCHIVE
    arguments = [sys.executable, "Tools/ci/build_documentation_site.py", "--repository", repository,
                 "--output", destination, "--archive-only", "--jobs", jobs]
    for component in API_COMPONENTS:
        arguments.extend(("--sealed-input", inputs / "documentation-inputs" / f"{component}.tar.gz"))
    execute(repository, evidence, "documentation-archive", arguments, 1200)
    members = sorted(destination.rglob("*"))
    if (not (destination / "metadata.json").is_file()
            or any(path.is_symlink() or not (path.is_file() or path.is_dir()) for path in members)):
        raise ValueError("DocC output must be a complete, regular archive bundle")
    artifact = output / f"{destination.name}.tar.gz"
    temporary = destination.with_suffix(".tar.gz.tmp")
    with tarfile.open(temporary, "w:gz") as archive:
        archive.add(destination, arcname=destination.name, recursive=False)
        for path in members:
            archive.add(path, arcname=path.relative_to(destination.parent).as_posix(), recursive=False)
    temporary.rename(artifact)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    phases = parser.add_subparsers(dest="phase", required=True)
    for name in ("qualify", "build", "previous", "check", "package", "documentation"):
        phase = phases.add_parser(name)
        phase.add_argument("platform", choices=PLATFORMS)
        phase.add_argument("--repository", type=Path, default=REPOSITORY)
        phase.add_argument("--separate-evidence", action="store_true",
                           help="Keep the phase's evidence under a unique directory in a grouped job")
        if name == "build":
            phase.add_argument("component", choices=BUILD_COMPONENTS)
        if name == "check":
            phase.add_argument("group", choices=(*GROUPS, "fixtures", "public-api"))
            phase.add_argument("--clean-inputs", action="store_true",
                               help="Clear the selected compiled graphs before restoring the staged archives")
        if name in ("build", "previous", "check", "documentation"):
            phase.add_argument("--jobs", type=int, default=2)
    arguments = parser.parse_args(argv)
    repository, target = arguments.repository.resolve(), arguments.platform
    component, group = getattr(arguments, "component", None), getattr(arguments, "group", None)
    if target != "macos-arm64" and (component == "apple" or group == "public-api" or arguments.phase == "documentation"):
        parser.error("Apple compilation and public documentation require macos-arm64")
    if getattr(arguments, "jobs", 1) < 1:
        parser.error("--jobs must be positive")
    inputs, output = (repository / TEAMCITY_STATE / name for name in ("in", "out"))
    evidence = output / "evidence"
    if arguments.separate_evidence:
        evidence = evidence / arguments.phase
        if component or group:
            evidence = evidence / (component or group)
    report = {"status": "running", "phase": arguments.phase, "platform": target,
              "component": component, "group": group, "commands": []}
    try:
        if "TEAMCITY_VERSION" in os.environ or "DISCORDKIT_CI_BUILD_ID" in os.environ:
            os.environ.setdefault("DISCORDKIT_CI_REPOSITORY", "Aurum-Studios/DiscordKit")
        with native_jobs.execution_report(evidence / "invocation", report):
            revision, execution = verify_checkout(repository)
            report.update(revision=revision, execution=execution)
            if arguments.phase == "qualify":
                if execution["scope"] == "teamcity" and execution["qualificationID"] != execution["buildID"]:
                    raise ValueError("qualification provenance must use its own TeamCity build ID")
                qualify(repository, target, evidence)
            elif arguments.phase == "build":
                build(repository, target, component, arguments.jobs, output, evidence)
            elif arguments.phase == "previous":
                previous_release(repository, target, arguments.jobs, output, evidence)
            elif arguments.phase == "check":
                if arguments.clean_inputs:
                    clean_check_outputs(repository, group)
                check(repository, target, group, arguments.jobs, inputs, output, evidence)
            elif arguments.phase == "documentation":
                linux_ci.native_preflight(repository, evidence / "host", target)
                documentation(repository, arguments.jobs, inputs, output, evidence)
            else:
                linux_ci.native_preflight(repository, evidence / "host", target)
                package_source.package_source(repository, output, target, execution=execution)
            if verify_checkout(repository) != (revision, execution):
                raise ValueError("TeamCity source or execution changed during native validation")
    except (ValueError, OSError, KeyError, TypeError, subprocess.SubprocessError, tarfile.TarError) as error:
        print(f"Native CI phase failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
