<!-- copyright:begin
File: Docs/Tasks/DKIT-14/20261207T043708Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-14 · Run evidence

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
| AC-05 | Existing macOS failure remains unattributed after hosted history read-back. | Paired exact-source pilot defaults, retirement and final paired acceptance. |

The committed plan enumerates source and hosted verification, documentation
and rollout gates. The plan and initial records remain readable from the
implementation lineage.
The implementation ref stays through review. Release the included clean
planning predecessor at handoff and record the verified disposition with
the exact review tip. Owned native compiler, Maven and fixture scratch was
released. Existing shared SwiftPM and Maven caches stay under their owners'
retention policies. Publication is pending a verified managed Project History
receipt in this clone.

## Rework after the blocked initial review

Reused the same issue, run and implementation ref from
`8db030f40e484ae2656ecbba345897038ab33039` against
`ab2d7e16f97b4fb5599b4f592aa110df84d3bd67`. The rejected commit, blocked
verdict and original receipt are preserved. The accepted plan and hosted
acceptance scope continue to apply. [Independent review](../../../Reviews/DKIT-14.md)

| Finding | Rework and regression evidence |
| --- | --- |
| DKIT-14-R1 | Recheck cancellation and the deadline after final release receipt and source verification. Keep the handler installed while checkpointing the terminal result. Deterministic SIGTERM and elapsed deadline tests keep completed rows but produce a failed or interrupted run. |
| DKIT-14-R2 | Check Git for both tracked and non-ignored untracked inputs at admission and reconciliation. A temporary Git fixture permits ignored build output and rejects an untracked Swift source file. |
| DKIT-14-R3 | Match producer seed, measured cohort, requested warmup and each selected producer's declared workload dimensions, including REST adapter and applicable load and batch caps. Gateway fixtures reject wrong seed, cohort, request count and malformed dimensions. |
| DKIT-14-R4 | Run probe, build and observation stages outside the upload roots. Promote closed evidence after size and digest checks, including platform artifacts in the aggregate budget. Tests cover confirmed failure, over-budget closed evidence, and unconfirmed probe, build and row teardown. Unconfirmed scratch stays outside the upload roots for agent cleanup and the manifest names the withheld stage. |
| DKIT-14-R5 | Preserve `countUnit` and `throughputUnit` in the manifest and summary. Foundation and media tests show batch counts and calls per second. Legacy or unknown units remain unavailable. |

The TeamCity shell now captures the launch epoch before setup. The runner
charges setup against its 215-minute budget and records terminal evidence when
setup exhausts it. The 230-minute TeamCity limit leaves time for publication.
The AC-05 evidence row and the operator documentation were corrected.

Local focused checks passed 39 timing CI tests, 29 shared benchmark runner
tests, 36 load timing wrapper tests and 33 DSL script tests. The live pilot,
successful defaults on the pinned hosts and retirement of the remaining
legacy configuration still require their delivery and verification gates.
The exact successor and read-back are recorded in the rework handoff.

## Wrapper cleanup rework

Resumed the existing implementation lineage from the second rejected candidate
`0cefc82679004cf76200358b95603afaee3c1ee2` against base
`ab2d7e16f97b4fb5599b4f592aa110df84d3bd67`. Its independent verdict remains
blocked on R4. The two rejected candidates and their original receipt hashes
are recorded independently in the [review handoff](../../../Reviews/DKIT-14.md).

| Remaining finding | Repair and baseline proof |
| --- | --- |
| Embedded integration validator lost its cleanup classification. | Reconcile the terminal receipts for actual wrapper process scopes before the row can publish, including nested validator directories outside the primary orchestration list. The rejected runner promoted rows with unjoined, missing or malformed validator receipts. The reworked runner withholds their raw output and retains terminal failure evidence. |
| A closed first failure masked an unjoined later observation. | Check ownership across the full primary list and the separate process receipts before preserving an ordinary failure. The real authoring wrapper fixture now withholds a later unjoined arm even when the first arm failed after confirmed teardown. |
| Preserve closed failure diagnostics. | A validator that fails after confirmed closure still publishes its bounded diagnostics. Real local supervisor probes for pre-launch cancellation and a failed executable launch also confirmed valid no-child receipts. |

The focused checks passed 43 timing CI tests, 29 shared benchmark runner tests,
36 load timing wrapper tests and 33 DSL script tests. The same tests verified
the rejected SHA's four unsafe publication cases before checking their repaired
outcomes. The rework handoff binds the exact tested successor, remaining
qualification boundaries and tracker receipt to the fresh review request.

## Documentation checkpoint

The [accepted source review](../../../Reviews/DKIT-14.md#accepted-source-review)
verified the remaining R4 cases on `4346f963ab89aadae1d7df4f984571a8f488c09d`.
The documentation checkpoint explains how operators find launch, preflight
and withheld-output evidence, how to use fresh local output paths, and what
the pilot failed-run witness must record. The changelog, verification record
and roadmap reflect the accepted source and the pending hosted rollout.
Internal Python docstrings describe cleanup evidence and the timing runner's
output path and exit contracts. Swift API, DocC inputs and TeamCity settings
match the accepted source.

The sealed commit and independent documentation review are recorded in
the Git-common `air-workflow/handoffs/DKIT-14/20261207T043708Z-documentation.md`
handoff. The hosted pilot and retirement retain the approved AC-05 sequence.
[Operator guide](../../../CI.md#read-benchmark-results) ·
[Pilot procedure](../../../TeamCitySetup.md#roll-out-the-benchmark-jobs) ·
[Verification record](../../../Verification.md#native-teamcity-benchmarks)
