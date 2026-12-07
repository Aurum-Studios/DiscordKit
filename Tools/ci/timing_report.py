# File: Tools/ci/timing_report.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Checkpoint the informational timing ledger and index its bounded evidence."""

import html
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "DiscordBenchmarkSupport/scripts"))
import run_benchmarks as runner


# Limit indexing work before hashing. The per-file ceiling matches the common report
# and TeamCity native artifact transport contract.
MAX_ARTIFACT_TREE_BYTES = 512 * 1024 * 1024
MAX_ARTIFACT_ENTRIES = 512
MAX_ARTIFACT_PATH_BYTES = 512
DISPLAY_METRICS = 16
DISPLAY_ARTIFACTS = 8
DISPLAY_FIELD = 240
OUTCOMES = ("success", "failure", "cancelled", "timedOut", "rejected", "uncertain")
LEGACY_FORMATS = {"DiscordKitLoadTests.unversioned", "DiscordDSLBenchmarks.v1", "VoiceSessionQualification.v2"}
POPULATION_FIELDS = ("observedCount", "inRangeCount", "underflowCount", "overflowCount", "droppedCount")

# Each producer owns its population and its rate numerator. Batch adapters
# count outcomes in batches while computing throughput from individual calls.
MEASUREMENT_UNITS = {
    "DiscordFoundationBenchmarks.v1": ("batches", "calls/second"),
    "DiscordMediaBenchmarks.v1": ("batches", "calls/second"),
    "DiscordTimingBenchmarks.v1": ("operations", "operations/second"),
    "offline-equivalent-command-authoring": ("invocations", "invocations/second"),
    "scripted-rest": ("requests", "requests/second"),
    "nio": ("requests", "requests/second"),
    "scripted-json-websocket": ("dispatches", "dispatches/second"),
    "synthetic-command-router": ("invocations", "invocations/second"),
    "local-cache-broadcast": ("calls", "calls/second"),
    "injected-local-client": ("workflows", "workflows/second"),
    "injected-oauth-storage-backend": ("OAuth workflows", "OAuth workflows/second"),
    "injected-voice-session": ("voice workflows", "voice workflows/second"),
    "injected-rest-cache-gateway": ("operations", "operations/second"),
}


def collect_artifacts(root: Path, directory: Path) -> list[dict]:
    """Return sorted relative size/digest receipts for one closed output subtree.

    The caller has stopped every writer in this subtree. Reject escaped paths,
    symlinks, special files and reports exceeding the byte or entry ceilings.
    Manifest and summary files are indexed by their consumers separately.
    """
    root, directory = root.absolute(), directory.absolute()
    relative = directory.relative_to(root)
    if root.is_symlink() or not root.is_dir() or ".." in relative.parts:
        raise ValueError("artifact directory must be within the timing output")
    current = root
    for part in relative.parts:
        current /= part
        if current.is_symlink() or not current.is_dir():
            raise ValueError("artifact directory must be a real output subtree")

    pending = [directory]
    artifacts = []
    entries = total_bytes = 0
    while pending:
        with os.scandir(pending.pop()) as children:
            for child in children:
                entries += 1
                if entries > MAX_ARTIFACT_ENTRIES:
                    raise ValueError("artifact tree exceeds the entry ceiling")
                path = Path(child.path)
                name = path.relative_to(root).as_posix()
                if (len(os.fsencode(name)) > MAX_ARTIFACT_PATH_BYTES
                        or any(ord(character) < 32 or ord(character) == 127 for character in name)):
                    raise ValueError("artifact path exceeds the supported name bounds")
                metadata = child.stat(follow_symlinks=False)
                if stat.S_ISDIR(metadata.st_mode):
                    pending.append(path)
                    continue
                if not stat.S_ISREG(metadata.st_mode):
                    raise ValueError("timing artifacts must be regular files")
                total_bytes += metadata.st_size
                if metadata.st_size > runner.MAX_REPORT_BYTES or total_bytes > MAX_ARTIFACT_TREE_BYTES:
                    raise ValueError("artifact bytes exceed the output ceiling")
                artifacts.append({"path": name, "bytes": metadata.st_size, "sha256": runner.sha256_file(path)})
    return sorted(artifacts, key=lambda value: value["path"])


def _natural(value: object) -> bool:
    """Recognize an actual nonnegative Python integer without boolean coercion."""
    return type(value) is int and value >= 0


def _completed_counts(report: dict) -> dict:
    """Require observed completion and exact common outcomes for a modern workload."""
    counts = report.get("counts")
    outcomes = counts.get("outcomes") if isinstance(counts, dict) else None
    cleanup = report.get("cleanup")
    if (not isinstance(outcomes, dict) or set(outcomes) != set(OUTCOMES)
            or any(not _natural(value) for value in outcomes.values())
            or any(not _natural(counts.get(key)) for key in ("offered", "admitted", "completed", "deadlineMisses"))
            or not 0 < counts["completed"] <= counts["offered"]
            or counts["admitted"] > counts["offered"] or counts["deadlineMisses"] > counts["offered"]
            or sum(outcomes.values()) != counts["completed"] or not isinstance(cleanup, dict)
            or cleanup.get("completed") is not True or not _natural(cleanup.get("remainingOwners"))
            or cleanup["remainingOwners"] != 0):
        raise ValueError("timing report lacks completed outcomes or zero-owner cleanup")
    return counts


def _project_metric(metric: dict) -> dict:
    """Compact one Swift-validated histogram without recomputing its estimates."""
    distribution = metric["distribution"]
    if (any(not _natural(distribution.get(key)) for key in POPULATION_FIELDS)
            or distribution["observedCount"] == 0
            or sum(distribution[key] for key in POPULATION_FIELDS[1:]) != distribution["observedCount"]
            or distribution["droppedCount"] != 0 or distribution.get("counterOverflow") is not False):
        raise ValueError("timing population has missing observations or unaccounted loss")
    return {**{key: metric[key] for key in ("id", "version", "outcome", "p50", "p95", "p99", "maximum")},
            "unit": "nanoseconds", **{key: distribution[key] for key in POPULATION_FIELDS},
            "counterOverflow": distribution["counterOverflow"]}


def validated_metrics(path: Path, *, allow_legacy: bool = False) -> dict:
    """Project an already schema-validated common report into one measurement.

    Require completed, observed, cleaned-up modern evidence. A caller may
    explicitly admit a recognized legacy adapter after its native workload
    passes the separate legacy integrity checks. Legacy missing counts and
    metrics stay unavailable. Preserve declared count and rate units for
    known producers. Unknown units stay unavailable, and the observed
    outcomes and throughput retain no numerical performance thresholds.
    """
    if not stat.S_ISREG(path.lstat().st_mode):
        raise ValueError("common timing report must be a regular file")
    with path.open("rb") as source:
        payload = source.read(runner.MAX_REPORT_BYTES + 1)
    if not payload or len(payload) > runner.MAX_REPORT_BYTES:
        raise ValueError("common timing report is empty or exceeds the report ceiling")
    report = runner.strict_json(payload)
    if (not isinstance(report, dict) or report.get("format") != "DiscordBenchmarkReport"
            or type(report.get("schemaVersion")) is not int or report["schemaVersion"] != 1):
        raise ValueError("unsupported common timing report")
    status = report.get("status")
    legacy = report.get("legacy")
    legacy_format = legacy.get("format") if isinstance(legacy, dict) else None
    if (allow_legacy and status == "unqualified" and legacy_format in LEGACY_FORMATS
            and report.get("adapter") == legacy_format):
        counts = None
    elif status == "completed" and legacy is None:
        counts = _completed_counts(report)
    else:
        raise ValueError("common timing report is not completed or an allowed legacy report")

    identity, populations = report.get("identity"), report.get("metrics")
    if (not isinstance(identity, dict) or any(not isinstance(identity.get(key), str) or not identity[key]
                                              for key in ("scenario", "profile"))
            or not isinstance(populations, list) or (counts is not None and not populations)):
        raise ValueError("common timing report lacks workload identity or metric populations")
    metrics = [_project_metric(metric) for metric in populations]
    if len({(metric["id"], metric["version"], metric["outcome"]) for metric in metrics}) != len(metrics):
        raise ValueError("common timing report repeats a metric population")
    adapter = report.get("adapter")
    count_unit, rate_unit = MEASUREMENT_UNITS.get(adapter, (None, None)) if isinstance(adapter, str) else (None, None)
    throughput = report.get("throughputPerSecond") if counts is not None else None
    return {"status": status, "legacyFormat": legacy_format, "counts": counts,
            "countUnit": count_unit if counts is not None else None,
            "throughputPerSecond": throughput, "throughputUnit": rate_unit if throughput is not None else None,
            "metrics": metrics, **{key: identity.get(key) for key in (
                "scenario", "profile", "concurrency", "seed", "scheduler", "requestedWarmupNanoseconds",
                "warmupNanoseconds", "measuredNanoseconds")}}


def _field(value: object) -> str:
    """Bound and escape a readable Markdown field without losing a zero value."""
    if value is None:
        return "unavailable"
    text = str(value)
    clean = "".join(character if character.isprintable() else " " for character in text[:DISPLAY_FIELD])
    suffix = " [truncated]" if len(text) > DISPLAY_FIELD else ""
    return re.sub(r"([\\`*_{}\[\]|])", r"\\\1", html.escape(clean)) + suffix


def _artifact_links(artifacts: list[dict]) -> str:
    """Show a bounded subset of indexed paths using artifact-relative links."""
    visible = []
    for artifact in artifacts[:DISPLAY_ARTIFACTS]:
        name = artifact["path"]
        path = PurePosixPath(name)
        if path.is_absolute() or ".." in path.parts:
            raise ValueError("summary artifact must use a relative timing path")
        visible.append(f"[{_field(name)}]({quote(name, safe='/')})")
    omitted = len(artifacts) - len(visible)
    if omitted:
        visible.append(f"{omitted} more in manifest")
    return ", ".join(visible) if visible else "Unavailable"


def _estimate(value: dict) -> str:
    """Render the Swift estimate without rounding or midpoint substitution."""
    kind, data = next(iter(value.items()))
    if kind == "interval":
        return f"[{data['lowerBoundNanoseconds']}, {data['upperBoundNanoseconds']}]"
    if kind == "underflow":
        return f"&lt;{data['upperExclusiveNanoseconds']} (censored)"
    if kind == "overflow":
        return f"&gt;{data['lowerExclusiveNanoseconds']} (censored)"
    return f"unavailable ({_field(data.get('_0'))})"


def _measurement_lines(measurement: dict) -> list[str]:
    """Describe one finite observation with explicit outcome and rate units."""
    rate = measurement["throughputPerSecond"]
    throughput = "unavailable"
    if rate is not None:
        rate_unit = measurement.get("throughputUnit")
        label = _field(rate_unit) if rate_unit is not None else "per second (population unit unavailable)"
        throughput = f"{_field(rate)} {label}"
    lines = [
        f"Scenario **{_field(measurement['scenario'])}** · profile {_field(measurement['profile'])} · "
        f"status {_field(measurement['status'])} · concurrency {_field(measurement.get('concurrency'))}",
        "",
        f"Measured interval {_field(measurement.get('measuredNanoseconds'))} ns · "
        f"throughput {throughput}",
        "",
    ]
    counts = measurement["counts"]
    if counts is None:
        lines += [f"Common outcome counts unavailable for {_field(measurement['legacyFormat'])}.", ""]
    else:
        lines += [
            f"Population unit {_field(measurement.get('countUnit'))}",
            "",
            f"Offered {counts['offered']} · admitted {counts['admitted']} · completed {counts['completed']} · "
            f"deadline misses {counts['deadlineMisses']}",
            "",
            " · ".join(f"{name} {counts['outcomes'][name]}" for name in OUTCOMES),
            "",
        ]
    metrics = measurement["metrics"]
    if not metrics:
        return lines + ["Common metric populations unavailable.", ""]
    lines += [
        "| Metric | Outcome | Observations | Underflow / overflow | P50 (ns) | P95 (ns) | P99 (ns) | Maximum (ns) |",
        "| --- | --- | ---: | ---: | --- | --- | --- | --- |",
    ]
    for metric in metrics[:DISPLAY_METRICS]:
        estimates = " | ".join(_estimate(metric[name]) for name in ("p50", "p95", "p99", "maximum"))
        lines.append(f"| {_field(metric['id'])} v{metric['version']} | {_field(metric['outcome'])} | "
                     f"{metric['observedCount']} | {metric['underflowCount']} / {metric['overflowCount']} | {estimates} |")
    lines.append("")
    if len(metrics) > DISPLAY_METRICS:
        lines += [f"{len(metrics) - DISPLAY_METRICS} additional populations are in the manifest.", ""]
    return lines


def _summary(manifest: dict) -> str:
    """Render the current ledger, including partial results and stable artifact links."""
    toolchain = manifest.get("toolchain") or {}
    exact = toolchain.get("exact", toolchain)
    links = "[Machine-readable manifest](manifest.json)"
    if manifest.get("platformEvidence"):
        relative_probe = quote(manifest["platformEvidence"], safe="/")
        links += f" · [Platform probe]({relative_probe})"
    lines = [
        "# DiscordKit informational benchmarks", "",
        f"Status **{_field(manifest['status'])}** · stage {_field(manifest.get('stage', manifest.get('phase')))}", "",
        f"Platform {_field(manifest['platform'])} · profile {_field(manifest['profile'])}", "",
        f"Source {_field(manifest.get('sourceRevision'))} · assigned {_field(manifest.get('assignedRevision'))}", "",
        f"Build {_field(manifest.get('buildId'))} · configuration {_field(manifest.get('configurationId'))}", "",
        f"Swift {_field(exact.get('swiftVersion'))} · target {_field(exact.get('swiftTarget'))}", "",
        links, "",
    ]
    if manifest.get("reason"):
        lines += [f"Run detail · {_field(manifest['reason'])}", ""]
    if manifest.get("artifacts"):
        lines += [f"Build evidence · {_artifact_links(manifest['artifacts'])}", ""]
    rows = manifest["rows"]
    lines += ["| Suite | Workload | Status | Detail |",
              "| --- | --- | --- | --- |"]
    for row in rows:
        lines.append(f"| {_field(row['suite'])} | {_field(row['id'])} | {_field(row['status'])} | "
                     f"{_field(row['reason']) if row.get('reason') else ''} |")
    lines.append("")
    for row in rows:
        artifacts, measurements = row.get("artifacts", []), row.get("measurements", [])
        if artifacts or measurements:
            lines += [f"## {_field(row['id'])}", ""]
            if artifacts:
                lines += [_artifact_links(artifacts), ""]
            for measurement in measurements:
                lines.extend(_measurement_lines(measurement))
    return "\n".join(lines)


def checkpoint(output: Path, manifest: dict) -> None:
    """Atomically replace each report with the latest run ledger and derived view.

    The JSON is authoritative if the agent interrupts the two file replacements.
    Writers use a fresh output root and stop owned measurement processes before
    checkpointing their closed artifact scopes.
    """
    summary = _summary(manifest)
    runner.atomic_json(output / "manifest.json", manifest)
    temporary = output / "summary.md.partial"
    temporary.write_text(summary, encoding="utf-8")
    temporary.replace(output / "summary.md")
