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

## Phase 1 inventory

The approved timing suites now have 19 stable rows in source. Both hosts share 16 default rows. The separate stress, soak and integration selections each choose one bounded wrapper with the existing measured duration. The DSL row preserves one fresh-process pair. Direct load commands use exact cases and avoid unrelated wrapper expansion. The inventory binds row labels, platform, required product, expected scenario/schema and fixture paths when an external descriptor is used.

The four inventory unit tests passed on macOS ARM64. The active TeamCity settings still match the verified base. No matching original macOS failure receipt was visible and no hosted build was started. [Sealed inventory](../../../../Tools/ci/timing_inventory.py)

## Phase 2 informational runner

The runner validates the assigned revision, native preflight, exact release
receipts and complete supervised row outputs. Nested wrappers share
cancellation and join their children before continuing. The artifact ledger
checkpoints before preflight and after terminal results. Counts, units and
censored values remain observations and do not drive policy. Retained output
is bounded, and missing or altered report digests fail the job.

Offline checks passed on macOS ARM64 with Python 3.14.0. They included 28
timing CI checks, 29 shared Python driver checks, 36 load timing wrapper checks
and 33 DSL script checks. The installed Xcode Swift 6.4.2 is newer than the
job's exact Swift 6.4.1 pin. Native checks distinguishing that setup limit from
the local producer check are recorded at the candidate checkpoint.

## Phase 3 TeamCity settings

Offline TeamCity 2026.2 DSL generation passed using Maven 3.9.11 and Java
21.0.11 for default and synthetic release-enabled macOS schedule-on settings.
There were 15 and 17 classic configurations respectively, with four product
pipelines unchanged. Only TimingStress and LinuxTimingComparison class
configurations differed from generated base settings. The two native shell
scripts parsed with bash and sh. Stubbed Linux agent setup and runner failures
retained the early launch marker and propagated their respective exit codes.
The old macOS controlled comparison remains registered for the hosted pilot.

The CI and TeamCity guides cover profiles, outputs, exact settings and source
identity, specialist comparisons, pilot, retirement and rollback. Scoped
navigation and anchor checks and the offline render of the YouTrack guide
inventory passed without link warnings. The installed Xcode Swift 6.4.2 ran
68 DiscordBenchmarkSupport tests as a local compatibility check.

## Exact source and settings checkpoint

The implementation and settings checkpoint was
`12d8adc2f6864780dd866c73c7f94e4cb12f5d48` against base
`ab2d7e16f97b4fb5599b4f592aa110df84d3bd67`. Full Python CI passed 724 tests
with eight skips (732 total). Shared driver, load timing and DSL script checks
passed 29, 36 and 33 respectively. Source preflight, 32 DocC example snapshots,
copyright and whitespace checks passed. Exact-revision local Knowledge Base
verification read 30 sources and planned 36 pages with zero link warnings.
The browser suite passed 38 tests at the runner checkpoint. The sealed review
candidate adds only this evidence and state record to the source/settings
checkpoint.

A real local macOS informational launch on the checkpoint exited 1 at native
preflight, retaining `timing/manifest.json`, `timing/summary.md` and
`platform/probe.json`. The probe identified the toolchain mismatch
(available Swift 6.4.2, required Swift 6.4.1). All selected rows were blocked
before builds. This established launch and failure evidence locally. Successful
same-revision default rows and timings still require qualified macOS and Linux
hosts. No TeamCity configuration was imported or benchmark queued.

## Acceptance coverage and retention

| Criterion | Source and local coverage | Hosted evidence still required |
| --- | --- | --- |
| AC-01 | Both replacement configurations generate with one optional profile and compatible native requirements. | Imported settings read-back and ordinary manual Run on both hosts. |
| AC-02 | The sealed inventory and suite selection tests cover both host contracts. | Full default execution, complete suite entries and measured clean/warm costs on both hosts. |
| AC-03 | Ledger, artifact digest, failure, partial result and cancellation tests passed. Generated job retains the early shell marker. | Retrievable artifacts on both hosts and a failed/partial hosted witness. |
| AC-04 | Valid timings are informational. Integrity and comparison regressions and generated certification graph checks passed. | Assert the imported graph and compare actual outcomes. |
| AC-05 | Existing macOS failure remains unattributed after hosted history read-back. | Paired exact-source pilot defaults, retirement and final paired acceptance. | The committed plan enumerates exact source and hosted verification, documentation and rollout gates. The plan and initial records remain readable from the implementation lineage.
The implementation ref stays through review. Release the included clean
planning predecessor at handoff and record the verified disposition with
the exact review tip. Owned native compiler, Maven and fixture scratch was
released. Existing shared SwiftPM and Maven caches stay under their owners'
retention policies. Publication is pending a verified managed Project History
receipt in this clone.
