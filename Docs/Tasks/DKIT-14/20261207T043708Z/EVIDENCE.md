<!-- copyright:begin
File: Docs/Tasks/DKIT-14/20261207T043708Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-14 · Planning evidence

## Source and hosted baseline

Observed on December 6, 2026 Central time (`2026-12-07` UTC). Git reported `refs/heads/main` at `ab2d7e16f97b4fb5599b4f592aa110df84d3bd67` on the approved remote. The standard checkout had reached the same commit before isolated planning work began. The captured issue, current local task inventory and branch/worktree inventory showed no existing DKIT-14 run.

- TeamCity reported Kotlin settings enabled with `alwaysUseCurrent`, VCS root `DiscordKit_DiscordKitGitHub` and imported settings revision `ab2d7e16f97b4fb5599b4f592aa110df84d3bd67`. The three timing IDs were active, unpaused and had no active triggers. The macOS informational job defaulted to `all`. Both controlled entries exposed `capture` as default and prompted for prepared paths. [macOS informational](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_TimingStress?mode=builds) · [macOS controlled](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_MacTimingComparison?mode=builds) · [Linux controlled](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_LinuxTimingComparison?mode=builds)
- All-branch, all-state history plus a failed-to-start query and project queue yielded no matching macOS timing attempt. The original report has no build ID or log. No hosted reproduction was queued in planning.
- Hosted compatibility showed one connected, enabled, authorized agent for each contract, macOS agent ID `11` and Linux agent ID `12`. Other jobs were queued, so available capacity and overlap were not established. The 17 active classic configs included release publishing. The classic dependency inventory had no consumer pointing to a timing ID.
- Source confirmed the Python setup and toolchain step precede the timing command, and the probe precedes the original macOS loop. Existing checks verify prepared comparison paths, bounded durations, actual soak completion, exact output and resource/owner cleanup. The source leaves the cause of the reported launch open. [Agent shell](../../../../.teamcity/Execution.kt) · [Timing DSL](../../../../.teamcity/Maintenance.kt) · [Timing helper](../../../../Tools/ci/timing_jobs.py)

## Local baseline checks

The following ran against the exact verified plan base on macOS ARM64 27.2.1 with Python 3.14.0 and `PYTHONDONTWRITEBYTECODE=1`.

| Check | Outcome |
| --- | --- |
| `python3 -m unittest discover -s Tools/ci -p test_timing_jobs.py -v` | 8 passed. These are helper checks with substituted children, including output freshness, controlled inputs, and soak integrity. |
| `python3 -m unittest discover -s Tools/DiscordBenchmarkSupport/scripts -p test_runner.py -v` | 29 passed. Coverage includes report and diagnostic ceilings, receipt/source validation, partial output, cancellation, timeout and process-owner cleanup. |
| `python3 -m unittest discover -s Tools/DiscordKitLoadTests/scripts -p 'test_*timing_suites.py'` | 36 passed. The integration wrapper emitted its expected failed-fixture receipt with zero accepted processes. |
| Hosted TeamCity read-only baseline | Configuration, versioned settings, history, queue and compatibility read. No original failure receipt or exact-revision benchmark execution. |
| Kotlin DSL generation and native benchmark matrix | Deferred to implementation. Maven was unavailable on the planning shell’s PATH. No Swift build or timing benchmark ran in planning. |

Local filesystem reported approximately 308 GiB available before the plan edits. This is a filesystem observation only. No heavy cache allocation was requested or admitted.

## Acceptance coverage and retention

AC-01–05 are planned. Existing checks establish baseline helper behavior and no implementation evidence for the new jobs. The committed plan enumerates exact source and hosted verification, documentation and rollout gates. Planning state and checks remain readable on the retained `plan/DKIT14` ref. The attached checkout is retained for exact-SHA approval and successor handoff. No temporary platform builds, output bundles or hosted jobs need cleanup from planning.
