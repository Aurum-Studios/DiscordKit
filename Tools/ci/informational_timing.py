# File: Tools/ci/informational_timing.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Run the sealed informational inventory under one native job's ownership."""

from dataclasses import asdict
from pathlib import Path
import errno
import os
import platform as host
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

import linux_ci
import native_jobs
import timing_inventory
import timing_report

_TOOLS = Path(__file__).resolve().parents[1]
for _directory in ("DiscordBenchmarkSupport", "DiscordDSLBenchmarks", "DiscordKitLoadTests"):
    sys.path.insert(0, str(_TOOLS / _directory / "scripts"))
import run_authoring
import run_benchmarks as runner
import run_integration_timing_suites as integration

JOB_SECONDS = 215 * 60
PREFLIGHT_SECONDS = 300
BUILD_SECONDS = 1800
LINUX_LOAD_BUILD_SECONDS = 2400
VALIDATION_SECONDS = 30
MAX_ARTIFACT_BYTES = 512 * runner.MIB
STARTED_AT_ENV = "DISCORDKIT_TIMING_STARTED_AT"
CI_VARIABLES = {
    "assignedRevision": "DISCORDKIT_VCS_REVISION",
    "buildId": "DISCORDKIT_CI_BUILD_ID",
    "configurationId": "DISCORDKIT_TIMING_CONFIGURATION",
}
FAILURES = (OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError)


class JobCancellation:
    """Keep a process supervisor's stop signal and the job deadline in one scope."""

    def __init__(self, seconds):
        """Start the monotonic deadline with no external stop request."""
        self.deadline = time.monotonic() + seconds
        self.interrupted = False

    def request(self, *_):
        """Record SIGTERM or SIGINT without doing I/O in the signal handler."""
        self.interrupted = True

    @property
    def expired(self):
        """Report whether the job exhausted its absolute execution budget."""
        return time.monotonic() >= self.deadline

    @property
    def requested(self):
        """Tell every nested supervisor when it must stop and join its child."""
        return self.interrupted or self.expired

    def check(self):
        """Prevent starting a new child after the job can no longer admit it."""
        if self.requested:
            raise ValueError("job interrupted" if self.interrupted else "job deadline exceeded")


class ProcessFailure(ValueError):
    """Carry a supervised process's terminal state into the aggregate ledger."""

    def __init__(self, label, status):
        """Name the failed operation without embedding unbounded child output."""
        super().__init__(f"{label} ended with {status}")
        self.status = status


def verify_checkout(repository, assigned_revision):
    """Return the exact clean checkout SHA, rejecting an assigned SHA mismatch."""
    revision = runner.capture(["git", "rev-parse", "HEAD"], repository)
    if (not re.fullmatch(r"[0-9a-f]{40}", revision)
            or (assigned_revision is not None and assigned_revision != revision)
            or runner.capture(["git", "status", "--porcelain", "--untracked-files=all"], repository)):
        raise ValueError("clean checkout must match the assigned benchmark revision")
    return revision


def read_object(path):
    """Read one bounded, finite JSON object or fail closed on malformed evidence."""
    if path.is_symlink() or not path.is_file() or not 0 < path.stat().st_size <= runner.MAX_REPORT_BYTES:
        raise ValueError(f"missing or oversized evidence: {path.name}")
    value = runner.strict_json(path.read_bytes())
    if not isinstance(value, dict):
        raise ValueError(f"expected a JSON object: {path.name}")
    return value


def check_process_cleanup(label, process):
    """Require terminal evidence of a joined process group or an explicit non-launch.

    A started owner must be reaped with no live group members. A cancellation
    before launch or a failed launch can instead record that no owner started.
    Raise ProcessFailure with cleanup_failed when the evidence leaves ownership
    unconfirmed. The child's workload result is checked separately.
    """
    if not isinstance(process, dict) or "pid" not in process:
        raise ProcessFailure(label, "cleanup_failed")
    status, pid, cleanup = process.get("status"), process["pid"], process.get("cleanup")
    if (not isinstance(cleanup, dict) or "group_cleanup_error_errno" in cleanup
            or not isinstance(status, str) or status in {"", "running", "cleanup_failed"}):
        raise ProcessFailure(label, "cleanup_failed")
    if pid is None:
        if (status in {"cancelled", "launch_or_collection_failed"}
                and cleanup.get("owner_reaped") is False
                and "group_has_live_members_after_cleanup" in cleanup
                and cleanup["group_has_live_members_after_cleanup"] is None):
            return
    elif (type(pid) is int and pid > 0 and cleanup.get("owner_reaped") is True
          and cleanup.get("group_has_live_members_after_cleanup") is False):
        return
    raise ProcessFailure(label, "cleanup_failed")


def check_process(label, process):
    """Require a successful exit and finite retained evidence after verified teardown."""
    check_process_cleanup(label, process)
    status = process["status"]
    if status != "completed":
        raise ProcessFailure(label, status)
    dropped = process.get("dropped_bytes", {})
    if (type(process.get("exit_code")) is not int or process["exit_code"] != 0
            or process["cleanup"].get("unexpected_descendants") is not False
            or set(dropped) != {"stdout", "stderr", "report_files"}
            or any(type(value) is not int or value != 0 for value in dropped.values())):
        raise ProcessFailure(label, "invalid_process_evidence")


def preflight(repository, output, platform_output, platform, cancellation):
    """Probe the native compiler, linker and runtime before admitting release builds."""
    cancellation.check()
    platform_output.mkdir(parents=True, exist_ok=False)
    command = [sys.executable, str(repository / "Tools/ci/platform_probe.py"), "--repository", str(repository),
               "--platform", platform, "--output", str(platform_output)]
    diagnostics = output / "preflight"
    diagnostics.mkdir()
    # The native CI supervisor tracks descendant groups spawned by the probe's
    # compiler and metadata checks and joins them within its own cleanup margin.
    try:
        linux_ci.execute(linux_ci.Command("timing-platform", tuple(command), PREFLIGHT_SECONDS),
                         repository, diagnostics / "probe.log", deadline=cancellation.deadline)
    except linux_ci.CommandInterrupted as error:
        cancellation.request()
        raise ProcessFailure("platform check", "cancelled") from error
    except subprocess.TimeoutExpired as error:
        raise ProcessFailure("platform check", "timed_out") from error
    finally:
        receipt_path = diagnostics / "probe.receipt.json"
        if receipt_path.exists():
            try:
                receipt = read_object(receipt_path)
                cleanup = receipt.get("cleanup", {})
                closed = (receipt.get("status") != "running"
                          and (receipt.get("pid") is None
                               or (cleanup.get("parentReaped") is True
                                   and cleanup.get("groupState") in {"gone", "zombies-only"})))
            except FAILURES:
                closed = False
            if not closed:
                raise ProcessFailure("platform check", "cleanup_failed")
    probe = read_object(platform_output / "probe.json")
    if (probe.get("status") != "passed" or probe.get("platform") != platform
            or not isinstance(probe.get("buildCompatibility"), dict)):
        raise ValueError("native platform evidence did not match the selected host")
    return probe


def build(repository, directory, product_id, platform, jobs, cancellation):
    """Build one optimized pinned product with the host's admitted width and budget."""
    cancellation.check()
    package, product = timing_inventory.PRODUCTS[product_id]
    receipt = directory / "release.json"
    timeout = LINUX_LOAD_BUILD_SECONDS if platform == "linux-x64" and product_id == "load" else BUILD_SECONDS
    document = runner.release_build(repository / package, product, receipt, shutil.which("swift") or "swift",
                                    repository, cancellation, timeout=timeout, jobs=jobs)
    check_process(f"{product} release build", document["build_process"])
    if document.get("status") != "completed" or not document.get("executable"):
        raise ValueError(f"{product} has no valid release executable")
    executable = Path(document["executable"]["path"])
    runner.validate_receipt(receipt, [str(executable)])
    return executable, receipt


def verify_builds(products):
    """Recheck every same-job release product before sealing final evidence."""
    for executable, receipt in products.values():
        runner.validate_receipt(receipt, [str(executable)])


def checked_measurement(directory, report, validator, cancellation, *, legacy=False):
    """Use the compiled schema validator, then project a bounded readable population."""
    cancellation.check()
    command = [str(validator), "validate", str(report)]
    process = runner.run_process(command, directory, runner.ProcessLimits(VALIDATION_SECONDS), cancellation)
    check_process("shared schema validator", process)
    verdict = read_object(directory / "stdout.log")
    expected_status = "unqualified" if legacy else "completed"
    if (verdict.get("valid") is not True or verdict.get("numericalQualification") is not False
            or verdict.get("status") != expected_status):
        raise ValueError("shared validator did not confirm the required benchmark report")
    return timing_report.validated_metrics(report, allow_legacy=legacy)


def verify_report_receipts(receipts, paths):
    """Reject missing, extra, duplicated or modified supervised report artifacts."""
    expected = {str(path): path for path in paths}
    if len(receipts) != len(expected) or {item.get("path") for item in receipts} != expected.keys():
        raise ValueError("supervised report receipt set did not match the selected workload")
    for item in receipts:
        path = expected[item["path"]]
        if item != runner.artifact(path):
            raise ValueError(f"report changed after supervised collection: {path.name}")


def verify_native_workload(row, native, identity):
    """Match sealed CLI inputs with the dimensions reported by their Swift producers."""
    arguments = row.arguments[1:] if row.product == "load" else row.arguments
    options = dict(zip(arguments[::2], arguments[1::2], strict=True))
    dimensions = {"--duration-seconds": "durationCapSeconds"}
    if row.product == "load":
        dimensions.update({"--requests": "requests", "--warmup-requests": "warmupRequests",
                           "--concurrency": "configuredConcurrency", "--working-set": "workingSet",
                           "--identities": "identities", "--hit-percent": "hitPercent"})
        cohort = min(int(options["--concurrency"]), int(options["--requests"]))
    elif row.product == "timing":
        dimensions.update({"--iterations": "iterationsPerWorkerCap",
                           "--warmup-iterations": "warmupIterationsPerWorkerCap"})
        cohort = int(options["--concurrency"])
    else:
        dimensions.update({"--batch-size": "batchSize", "--batches": "batchesCap",
                           "--warmup-batches": "warmupBatchesCap"})
        cohort = 1

    sizes = identity.get("inputSizes", {})
    expected = {"seed": int(options["--seed"]), "concurrency": cohort,
                "requestedWarmupNanoseconds": int(options["--warmup-seconds"]) * 1_000_000_000}
    configuration = native.get("configuration", {})
    if (not isinstance(sizes, dict)
            or any(type(identity.get(key)) is not int or identity[key] != value for key, value in expected.items())
            or any(type(sizes.get(key)) is not int or sizes[key] != int(options[option])
                   for option, key in dimensions.items() if option in options)
            or ("--adapter" in options and (not isinstance(configuration, dict)
                                           or configuration.get("adapter") != options["--adapter"]))):
        raise ValueError(f"reported workload dimensions do not match {row.id}")


def native_measurement(repository, directory, row, executable, validator, cancellation):
    """Run one finite Swift case and verify the native/common pair belongs to it."""
    capture = directory / "capture"
    native_path, common_path = capture / "native-report.json", capture / "benchmark-envelope.json"
    arguments = [str(executable), *row.arguments, "--output", str(native_path), "--common-report", str(common_path)]
    limits = runner.ProcessLimits(row.duration + 31)
    result = runner.run_process(arguments, capture, limits, cancellation, cwd=repository,
                                report_paths=[native_path, common_path], require_json=True)
    check_process(row.id, result)
    verify_report_receipts(result["reports"], (native_path, common_path))
    native, common = read_object(native_path), read_object(common_path)
    identity = common.get("identity", {})
    if (native.get("common") != common or not isinstance(identity, dict)
            or identity.get("scenario") != row.scenario
            or identity.get("profile") != "smoke"
            or (row.native_format is not None and
                (native.get("format") != row.native_format or type(native.get("schemaVersion")) is not int
                 or native["schemaVersion"] != 1))):
        raise ValueError(f"native/common evidence does not match {row.id}")
    if row.product == "timing" and identity.get("instrumentation") != row.arguments[1]:
        raise ValueError("instrumentation report used a different mode")
    verify_native_workload(row, native, identity)
    return checked_measurement(directory / "validation", common_path, validator, cancellation)


def wrapper_measurements(directory, row, validator, cancellation):
    """Reconcile a planned finite wrapper inventory to original supervised artifacts."""
    capture = directory / "capture"
    orchestration = read_object(capture / "orchestration.json")
    expected = {"authoring": 2, "integration": 1, "stress": 3, "soak": 1}[row.profile if row.kind == "periodic" else row.kind]
    processes = orchestration.get("processes", [])
    schedule = orchestration.get("schedule", [])
    if (orchestration.get("status") != "completed" or orchestration.get("informational_only") is not True
            or len(processes) != expected or len(schedule) != expected):
        raise ValueError("wrapper did not complete the exact planned observations")
    allowed_arms = {"candidate", "baseline"} if row.kind == "authoring" else {"single"}
    if {entry.get("arm") for entry in schedule} != allowed_arms:
        raise ValueError("wrapper scheduled a different set of observations")
    files = set()
    measurements = []
    for index, (observation, process) in enumerate(zip(schedule, processes)):
        check_process(row.id, process)
        if process.get("observation") != observation:
            raise ValueError("wrapper observation does not match its schedule")
        evidence = capture / f"{index:02}-{observation['arm']}"
        files.add(evidence.name)
        legacy = row.profile == "soak"
        path = evidence / "benchmark-envelope.json"
        native_path = evidence / "native-report.json"
        verify_report_receipts(process["reports"], (path,) if legacy else (path, native_path))
        if legacy:
            verify_report_receipts([process["stdout"]], (evidence / "stdout.log",))
        common = read_object(path)
        if not legacy and read_object(native_path).get("common") != common:
            raise ValueError("wrapper native/common evidence disagrees")
        if row.kind == "authoring":
            mode = {"baseline": "direct", "candidate": "dsl"}[observation["arm"]]
            if common.get("identity", {}).get("scenario") != f"authoring.{mode}":
                raise ValueError("authoring report does not belong to the selected arm")
        if row.kind == "integration":
            # The wrapper validates the native recovery, output digests and shared schema.
            measurement = timing_report.validated_metrics(path)
        else:
            measurement = checked_measurement(directory / f"validation-{index:02}", path,
                                              validator, cancellation, legacy=legacy)
        measurements.append(measurement)
    if {item.name for item in capture.iterdir()
            if item.is_dir() and re.fullmatch(r"[0-9]+-(baseline|candidate|single)", item.name)} != files:
        raise ValueError("unplanned wrapper observation artifacts are present")
    return measurements


def measure(repository, directory, row, executable, receipt, validator, cancellation):
    """Run a native row or an existing bounded wrapper under common teardown ownership."""
    cancellation.check()
    runner.validate_receipt(receipt, [str(executable)])
    if row.kind == "native":
        return [native_measurement(repository, directory, row, executable, validator, cancellation)]

    capture = directory / "capture"
    arguments = [*row.arguments, "--executable", str(executable), "--receipt", str(receipt),
                 "--output-dir", str(capture)]
    if row.kind == "authoring":
        def execute(command):
            """Run the established paired command without starting a nested supervisor process."""
            return runner.main(command[2:], cancellation=cancellation)

        result = run_authoring.main(arguments, execute=execute)
    elif row.kind == "integration":
        result = integration.main([*arguments, "--validator", str(validator)], cancellation=cancellation)
        if result == 0:
            summary = read_object(capture / "integration-summary.json")
            if (summary.get("status") != "completed" or summary.get("informationalOnly") is not True
                    or summary.get("policyMode") != "reporting-only" or summary.get("failures") != []
                    or summary.get("sharedSchemaValidation") != "available"
                    or summary.get("durationSeconds") != row.duration or len(summary.get("cases", [])) != 1):
                raise ValueError("integration wrapper did not retain complete validated recovery")
    else:
        from timing_jobs import periodic_command, verify_periodic

        command = periodic_command(repository, row.profile, executable, receipt, directory, row.duration)
        result = runner.main(list(command.arguments[2:]), cancellation=cancellation)
        if result == 0:
            verify_periodic(directory, row.profile, row.duration)
    if result != 0:
        manifest = capture / "orchestration.json"
        if manifest.is_file():
            for process in read_object(manifest).get("processes", []):
                check_process(row.id, process)
        raise ProcessFailure(row.id, "cancelled" if result == 130 else "wrapper_failed")
    return wrapper_measurements(directory, row, validator, cancellation)


def verify_measurement_cleanup(directory, row):
    """Verify every recorded child before classifying failures or publishing a row.

    Wrapper primaries appear in orchestration.json and in their own receipt
    directories. Embedded validators appear only as capture child directories.
    Direct and post-wrapper validators keep their receipts beside capture.
    A created process scope without a readable terminal receipt leaves
    ownership unknown. Raise ProcessFailure with cleanup_failed so the job
    preserves the private row for agent inspection instead of promoting it.
    """
    capture = directory / "capture"
    try:
        scopes = [item for item in directory.iterdir() if re.fullmatch(r"validation(?:-[0-9]+)?", item.name)]
        if capture.is_symlink() or (capture.exists() and not capture.is_dir()):
            raise ValueError("invalid capture scope")
        if capture.is_dir():
            if row.kind == "native":
                scopes.append(capture)
            else:
                manifest = capture / "orchestration.json"
                if manifest.exists() or manifest.is_symlink():
                    processes = read_object(manifest)["processes"]
                    if not isinstance(processes, list):
                        raise ValueError("invalid orchestration process list")
                    for index, process in enumerate(processes):
                        check_process_cleanup(f"{row.id} observation {index}", process)
                scopes.extend(item for item in capture.iterdir() if item.is_symlink() or item.is_dir())

        for scope in scopes:
            if scope.is_symlink() or not scope.is_dir():
                raise ValueError("invalid process scope")
            check_process_cleanup(f"{row.id}/{scope.relative_to(directory)}",
                                  read_object(scope / "process.json"))
    except ProcessFailure:
        raise
    except (OSError, ValueError, KeyError) as error:
        raise ProcessFailure(f"{row.id} without complete cleanup evidence", "cleanup_failed") from error


def manifest_for(platform, profile, rows):
    """Create the complete row ledger before work, with an explicit skip reason."""
    identity = {name: os.environ.get(variable) for name, variable in CI_VARIABLES.items()}
    return {"format": "DiscordKitInformationalTiming", "schemaVersion": 1, "informationalOnly": True,
            "status": "running", "stage": "preflight", "profile": profile, "platform": platform,
            "operatingSystem": host.system(), "architecture": host.machine(), **identity,
            "sourceRevision": None, "toolchain": {}, "artifacts": [],
            "rows": [{"id": row.id, "suite": row.suite, "product": row.product, "profile": row.profile,
                      "arguments": row.arguments, "measuredSeconds": row.duration, "artifacts": [],
                      "status": "pending" if row.profile == profile and platform in row.platforms else "skipped",
                      "reason": ("unsupported platform" if platform not in row.platforms else
                                 f"select the {row.profile} profile" if row.profile != profile else None)}
                     for row in rows]}


def check_identity(manifest):
    """Require real TeamCity identity fields when any TeamCity input is supplied."""
    if not any(manifest[name] is not None for name in CI_VARIABLES):
        return
    for name, pattern in (("assignedRevision", r"[0-9a-f]{40}"), ("buildId", r"[1-9][0-9]*"),
                          ("configurationId", r"[A-Za-z][A-Za-z0-9_]{0,127}")):
        if not re.fullmatch(pattern, manifest[name] or ""):
            raise ValueError(f"missing or invalid TeamCity {name}")


def result_status(error, cancellation):
    """Distinguish exhausted budgets, explicit interruption and execution failures."""
    if cancellation.interrupted:
        return "cancelled"
    if cancellation.expired or isinstance(error, ProcessFailure) and error.status == "timed_out":
        return "timed_out"
    if isinstance(error, ProcessFailure) and error.status == "cancelled":
        return "cancelled"
    return "failed"


def apply_setup_budget(manifest, cancellation):
    """Charge shell setup once, then continue with the monotonic deadline."""
    started = os.environ.get(STARTED_AT_ENV)
    if started is None and manifest["buildId"] is None:
        return
    now = int(time.time())
    if not re.fullmatch(r"[1-9][0-9]{0,11}", started or "") or int(started) > now:
        raise ValueError(f"missing or invalid {STARTED_AT_ENV}")
    elapsed = now - int(started)
    cancellation.deadline -= elapsed
    manifest["setupSeconds"] = elapsed
    cancellation.check()


def publish_artifacts(raw_root, source, publish_root, previous):
    """Validate and atomically promote one closed subtree from outside upload roots."""
    artifacts = timing_report.collect_artifacts(raw_root, source)
    if sum(item["bytes"] for item in [*previous, *artifacts]) > MAX_ARTIFACT_BYTES:
        raise ValueError("benchmark artifacts exceed the aggregate 512 MiB ceiling")
    destination = publish_root / source.relative_to(raw_root)
    destination.parent.mkdir(parents=True, exist_ok=True)
    if destination.exists():
        raise FileExistsError(f"publication scope already exists: {destination.name}")
    try:
        source.rename(destination)
    except OSError as error:
        if error.errno != errno.EXDEV:
            raise
        # Keep partially copied bytes outside the publish root on a second volume.
        with tempfile.TemporaryDirectory(prefix=".timing-publish-", dir=publish_root.parent) as temporary:
            staged = Path(temporary) / "stage"
            shutil.copytree(source, staged)
            staged.rename(destination)
        shutil.rmtree(source)
    return artifacts


def unconfirmed_cleanup(error):
    """Recognize failures whose raw workspace may still have active writers."""
    return isinstance(error, ProcessFailure) and error.status == "cleanup_failed"


def finalize(output, manifest, selected, cancellation):
    """Publish a terminal result with the job signal handler still installed."""
    if manifest["status"] == "completed" and cancellation.requested:
        manifest.update(status=result_status(None, cancellation), stage="reconcile",
                        reason="job stopped before the terminal checkpoint")
    for _, entry in selected:
        if entry["status"] in ("pending", "running"):
            terminal = manifest["status"]
            entry.update(status=terminal if terminal in ("cancelled", "timed_out") else "blocked",
                         reason=f"job stopped during {manifest['stage']}")
    timing_report.checkpoint(output, manifest)
    if manifest["status"] == "completed" and cancellation.requested:
        manifest.update(status=result_status(None, cancellation), stage="reconcile",
                        reason="job stopped during the terminal checkpoint")
        timing_report.checkpoint(output, manifest)


def run(repository, output, platform_output, platform, profile):
    """Run a fresh informational job and retain bounded, closed evidence on failure.

    The timing and platform output paths must be distinct, absent and outside
    each other. Their paths may sit under the checkout's .build, which must
    remain available for private scratch. TeamCity identity binds to the
    actual clean source. Each selected product builds once before measurement.
    The job exposes stage output only after teardown and budget verification.
    Return 0 for complete work, 1 for a failure or timeout, or 130 for interruption.
    """
    scratch_parent = (repository / ".build").resolve()
    publish_roots = (output, platform_output)
    if (platform not in timing_inventory.PLATFORMS or profile not in timing_inventory.PROFILES
            or output.is_relative_to(platform_output) or platform_output.is_relative_to(output)
            or any(root.exists() or scratch_parent.is_relative_to(root) for root in publish_roots)):
        print("Informational timing requires a known profile and platform and two distinct fresh output directories.",
              file=sys.stderr)
        return 1
    rows = timing_inventory.inventory()
    manifest = manifest_for(platform, profile, rows)
    selected = [(row, entry) for row, entry in zip(rows, manifest["rows"]) if entry["status"] == "pending"]
    cancellation = JobCancellation(JOB_SECONDS)
    previous_handlers = {value: signal.signal(value, cancellation.request) for value in (signal.SIGINT, signal.SIGTERM)}
    artifacts = []
    owned_output = False
    scratch = None
    unsafe_scope = None
    try:
        output.mkdir(parents=True, exist_ok=False)
        owned_output = True
        timing_report.checkpoint(output, manifest)
        check_identity(manifest)
        apply_setup_budget(manifest, cancellation)
        if not selected or len({row.id for row in rows}) != len(rows):
            raise ValueError("benchmark plan contains no applicable rows or duplicate identities")
        manifest["sourceRevision"] = verify_checkout(repository, manifest["assignedRevision"])

        scratch_parent.mkdir(parents=True, exist_ok=True)
        scratch = Path(tempfile.mkdtemp(prefix="timing-work-", dir=scratch_parent))
        raw_timing = scratch / "timing"
        raw_timing.mkdir()
        raw_platform = scratch / "platform"
        try:
            probe = preflight(repository, raw_timing, raw_platform, platform, cancellation)
            manifest["toolchain"] = probe.get("buildCompatibility", {})
        except FAILURES as error:
            if unconfirmed_cleanup(error):
                unsafe_scope = "preflight"
            raise
        finally:
            if unsafe_scope is None:
                diagnostics = raw_timing / "preflight"
                if diagnostics.is_dir():
                    items = publish_artifacts(raw_timing, diagnostics, output, artifacts)
                    manifest["artifacts"].extend(items)
                    artifacts.extend(items)
                if raw_platform.is_dir():
                    items = publish_artifacts(raw_platform, raw_platform, platform_output, artifacts)
                    manifest["platformArtifacts"] = items
                    artifacts.extend(items)
                    probe_path = platform_output / "probe.json"
                    if probe_path.is_file():
                        manifest["platformEvidence"] = os.path.relpath(probe_path, output)

        manifest["stage"] = "build"
        jobs = native_jobs.bounded_jobs(4)
        manifest["compilerJobs"] = jobs
        manifest["limits"] = {"jobSeconds": JOB_SECONDS, "preflightSeconds": PREFLIGHT_SECONDS,
                              "defaultBuildSeconds": BUILD_SECONDS, "linuxLoadBuildSeconds": LINUX_LOAD_BUILD_SECONDS,
                              "artifactBytes": MAX_ARTIFACT_BYTES}
        timing_report.checkpoint(output, manifest)
        products = {}
        for product_id in dict.fromkeys(("validator", *(row.product for row, _ in selected))):
            cancellation.check()
            directory = raw_timing / "builds" / product_id
            try:
                executable, receipt = build(repository, directory, product_id, platform, jobs, cancellation)
                products[product_id] = executable, output / receipt.relative_to(raw_timing)
            except FAILURES as error:
                if unconfirmed_cleanup(error):
                    unsafe_scope = f"builds/{product_id}"
                raise
            finally:
                if unsafe_scope is None and directory.is_dir():
                    items = publish_artifacts(raw_timing, directory, output, artifacts)
                    artifacts.extend(items)
                    manifest["artifacts"].extend(items)
                timing_report.checkpoint(output, manifest)
        validator = products["validator"][0]

        manifest["stage"] = "measure"
        for row, entry in selected:
            cancellation.check()
            directory = raw_timing / "suites" / row.id
            directory.mkdir(parents=True, exist_ok=False)
            entry["status"] = "running"
            timing_report.checkpoint(output, manifest)
            executable, receipt = products[row.product]
            try:
                if row.fixture is not None:
                    entry["fixture"] = {"path": row.fixture, "sha256": runner.sha256_file(repository / row.fixture)}
                try:
                    measurements = measure(repository, directory, row, executable, receipt, validator, cancellation)
                finally:
                    verify_measurement_cleanup(directory, row)
                if not measurements:
                    raise ValueError("required benchmark row has no accepted observations")
                entry.update(status="completed", measurements=measurements)
            except FAILURES as error:
                entry.update(status=result_status(error, cancellation), reason=str(error)[:512])
                if unconfirmed_cleanup(error):
                    unsafe_scope = f"suites/{row.id}"
                    raise
            try:
                entry["artifacts"] = publish_artifacts(raw_timing, directory, output, artifacts)
                artifacts.extend(entry["artifacts"])
            except FAILURES as error:
                entry.update(status="failed", reason=str(error)[:512])
                raise
            finally:
                timing_report.checkpoint(output, manifest)
            if entry["status"] == "cancelled":
                cancellation.request()

        manifest["stage"] = "reconcile"
        cancellation.check()
        verify_builds(products)
        if verify_checkout(repository, manifest["assignedRevision"]) != manifest["sourceRevision"]:
            raise ValueError("benchmark source changed during the run")
        cancellation.check()
        failures = [entry for _, entry in selected if entry["status"] != "completed"]
        if failures:
            manifest.update(status="failed", reason=f"{len(failures)} required benchmark row(s) failed")
        else:
            manifest.update(status="completed", stage="complete")
    except FAILURES as error:
        manifest.update(status=result_status(error, cancellation), reason=str(error)[:512])
    finally:
        try:
            if scratch is not None:
                if unsafe_scope is None:
                    try:
                        shutil.rmtree(scratch)
                    except OSError as error:
                        manifest.update(status=result_status(error, cancellation), reason="could not remove timing scratch")
                        unsafe_scope = "scratch cleanup"
                if unsafe_scope is not None:
                    manifest["withheldArtifacts"] = {"stage": unsafe_scope, "scratchDirectory": scratch.name,
                                                     "cleanup": "agent cleanup after checking process ownership"}
            if owned_output:
                finalize(output, manifest, selected, cancellation)
        finally:
            for value, handler in previous_handlers.items():
                signal.signal(value, handler)
    if manifest["status"] != "completed":
        print(f"Informational timing ended during {manifest['stage']}: {manifest.get('reason', manifest['status'])}",
              file=sys.stderr)
    return 0 if manifest["status"] == "completed" else 130 if manifest["status"] == "cancelled" else 1
