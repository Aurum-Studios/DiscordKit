<!-- copyright:begin
File: Docs/Plans/DKIT-10.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-10 · Apply DAVE proposal batches transactionally

## Identity and approval

| Record | Value |
| --- | --- |
| Issue and source revision | [DKIT-10](https://issues.aurum-studios.com/issue/DKIT-10), scope last observed on entry at YouTrack revision `2026-12-06 02:04:07` |
| Repository and target | `Aurum-Studios/DiscordKit`, repository default `main` |
| Verified base | `9abd9d2ee0aba8458e93eba67465ac93e869c185` |
| Run and workspace key | `20261206T142329Z` · `DKIT10` |
| Planning ref and relative checkout | `plan/DKIT10` |
| State and evidence | [Run state](../Tasks/DKIT-10/20261206T142329Z/STATE.md) · [Evidence](../Tasks/DKIT-10/20261206T142329Z/EVIDENCE.md) |

Approval is pending for the exact plan commit identified in the handoff.

## Problem and observed behavior

1. `VoiceSession` reduces an authenticated Voice control in socket order. It
   suspends media readiness for DAVE controls, calls the injected E2EE backend
   and reauthorizes the reducer from the current epoch on normal completion.
   A thrown backend error can escape to the connection supervisor.
   [Voice reducer](../../Sources/DiscordVoice/VoiceStateMachine.swift#L263) ·
   [Voice control owner](../../Sources/DiscordVoice/VoiceSession.swift#L577)
2. `DAVEVoiceSession.receive` holds a control ticket across the protocol actor
   call. `DAVEProtocolSession.receive` holds its own admission guard through
   expiry, decode and application. `DAVESignaling.decode` parses the entire
   bounded opcode-27 vector. The protocol actor then awaits a separate MLS
   mutation per entry and prepares an opcode-28 candidate afterward. Its
   outer catch disposes admitted failures, including semantic proposal errors.
   [Adapter](../../Sources/DiscordDAVE/VoiceSessionDAVE.swift#L98) ·
   [Protocol actor](../../Sources/DiscordDAVE/DAVEProtocolSession.swift#L123) ·
   [Signaling parser](../../Sources/DiscordDAVE/DAVESignaling.swift#L66)
3. `MLSGroup.cacheProposal` authenticates against the current group, epoch,
   external sender and participants, returns the existing ref for an
   authenticated duplicate, and charges each new proposal to count and byte
   budgets. `revokeProposal` treats an unknown well-formed ref as harmless.
   Each real change updates the queue and clears the tentative commit. A
   later bad entry or failure preparing or framing a candidate can therefore
   follow earlier mutations. The general `invalidProposal` catch when
   preparing a candidate also conflates self removal with invalid aggregate
   proposals. VoiceBot examples, the bundled DocC examples and media
   benchmarks call the public single-proposal API.
   [MLS actor](../../Sources/DiscordMLS/MLSGroup.swift#L313) ·
   [VoiceBot caller](../../Examples/VoiceBot/Sources/VoiceBot/MLSExample.swift#L29) ·
   [DocC caller](../../Sources/DiscordKit/DiscordKit.docc/Resources/Examples/DAVEExample.swift.txt#L62) ·
   [Benchmark caller](../../Tools/DiscordMediaBenchmarks/Sources/DiscordMediaBenchmarks/TransitionWorkloads.swift#L62)

The existing exact-base suite verifies the old admitted-error closure, single
proposal compatibility, signaling vectors, exact self echo, bounds, and
cancellation and cleanup. The checks and their provenance are in the
[run evidence](../Tasks/DKIT-10/20261206T142329Z/EVIDENCE.md#baseline-checks).

## Intended behavior and compatibility decisions

- Treat one authenticated opcode-27 append or revoke as a transaction. A
  duplicate append (already queued or repeated within the batch), unknown
  or repeated revocation, rejected entry or queued-proposal recheck, or
  rejected candidate construction leaves the previous proposal order, counts,
  bytes and candidate available. A valid batch commits its complete result.
  Revoke-to-empty succeeds without output. An empty operation with a nonempty
  queue emits a candidate covering that queue. Reuse the current exact
  candidate on an empty operation when available. libdave generates a fresh
  candidate in that case. DiscordKit's existing candidate byte identity and
  selection policy stay in effect under this plan.
  [libdave v1.3.0/cpp](https://github.com/discord/libdave/releases/tag/v1.3.0%2Fcpp) ·
  [Transaction reference](https://github.com/discord/libdave/commit/b5463c443df74db75a713c775b09a847621e6d62) ·
  [DKIT-13](https://issues.aurum-studios.com/issue/DKIT-13)
- A batch rejection after Voice framing, exact session admission and transition
  checks returns zero commands. That includes opcode-27 body parsing and
  expected bounded input/output failures. Keep canonical full-vector
  consumption and the existing configured limits. Use a typed refusal for
  expected batch errors. Preserve existing failure and cleanup paths for
  outer framing, setup, clock, version, transition, closed owners and internal
  invariant failures. Propagate cancellation through the existing lifecycle.
  Emit only bounded diagnostic reasons without wire bytes, identities or key
  material.
- Preserve the current authenticated self-removal workflow. A batch containing
  a valid removal of the local leaf can be admitted without a local candidate
  only after all entries and aggregate membership constraints pass. The peer's
  selected commit must still pass exact coverage and existing acceptance
  checks before removal and fresh-package recovery. Use a distinct outcome for
  this case. The pinned reference normally refuses the local commit and
  retains its old queue, so record this as a DiscordKit compatibility choice
  and verify the differential in Phase 1.
  [Existing lifecycle test](../../Tests/DiscordDAVETests/DAVESessionLifecycleTests.swift#L279) ·
  [Pinned MLS++ normal commit validation](https://github.com/cisco/mlspp/blob/1cc50a124a3bc4e143a787ec934280dc70c1034d/src/state.cpp#L701-L705) ·
  [libdave commit and publish order](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/src/mls/session.cpp#L271-L303)
- Preserve public Swift signatures, the public single-entry no-op behavior,
  wire opcodes and layout, SwiftPM dependency pins, and supported platforms.
  DKIT-13 owns retention and selection among multiple local candidates.
  This source-library change requires no persisted-data migration or rollout
  flag. Full client interoperability, live Discord qualification, platform
  coverage and independent cryptographic review retain their separate gates.

## Acceptance

| ID | Observable outcome |
| --- | --- |
| `DKIT-10-AC1` | Offline paired libdave and Swift scenarios establish accepted and rejected append/revoke behavior, including late rejection and duplicate or unknown refs. Tests prove the rejected batch preserved the active epoch, previously valid queue and exact pre-rejection candidate, through its original opcode-29 echo and the normal ready/execute path where applicable. Accepted revoke-to-empty and rejected no-output cases have different observable queue outcomes. |
| `DKIT-10-AC2` | Existing authentication, participant and epoch checks, limits, cancellation and joined cleanup remain enforced. A subsequent valid batch works after rejection and authenticated media continues on the live epoch. Single-proposal duplicate and unknown-ref behavior remains intact for other callers. Explicit coverage preserves authenticated self-removal recovery and unrelated fatal errors. |
| `DKIT-10-AC3` | The DAVE session API reference and guide explain the batch contract and compatibility choices. Parity evidence records exact libdave and MLS++ revisions, fixture recipe, platform, scenarios and observed outcomes, and states which interoperability and qualification remain open. |

## Ordered phases

### 1. Establish the reference and red regressions

**Scope and dependencies.** Use clean, explicitly provisioned libdave
`b5463c443df74db75a713c775b09a847621e6d62` with its vcpkg overlay MLS++
`1cc50a124a3bc4e143a787ec934280dc70c1034d`. Build the reference
`libdave_test` target in isolated scratch with `TESTING=ON`; run
`<reference-build>/test/libdave_test` on macOS or Linux. Run the `MlsSessionTests`
cases `SessionFailedProposalBatchIsNotQueued`,
`SessionFailedAppendLeavesProposalStateUntouched`,
`SessionRevokeOfUnknownRefIsRefused`, `SessionDuplicateAddIsRefused`,
`SessionEmptyQueueDoesNotCommit`, `SessionEmptyAppendRecommitsQueuedProposals`
and `SessionEmptyAppendWithStaleQueuedAddKeepsQueue`. Add an isolated test
driver or harness cases for uncovered paired outcomes using the same pin and
record the exact configuration and commands. Keep the standalone Cisco MLS++
initial-candidate harness as a separate evidence source.
[Upstream test source](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/test/mls_session_tests.cpp) ·
[Existing MLS++ harness](../../Tools/DAVEInterop/README.md)

**Scenarios.** Capture offline recipes for valid multi-entry append and revoke,
existing and intra-batch duplicate refs, known-then-unknown and repeated
revokes, late invalid append, stale queued recheck, a candidate-build failure,
revoke-all, both empty operations with and without a queue, and a subsequent
valid batch or selection. Compare ordered effects, reference coverage and
acceptance. A zero-output result alone cannot establish rollback. Exercise
self-removal with a surviving committer, and record whether the removed
libdave member stages the proposal or accepts the selected peer commit. Record
strict trailing-byte behavior where it differs. Use synthetic session data,
discard transient secret material, and document fixture generation and replay
next to the recipes. Keep ordinary Swift tests self-contained and offline.

**Exit.** Actual native results and the reproducible, sanitized scenarios
support the matrix for AC1–AC3. Focused Swift regressions on the exact base
demonstrate the expected failures for at least late append/revoke rejection
and preservation of a previously emitted candidate. Record any pre-existing
failure or reference discrepancy with exact provenance before changing source.

### 2. Apply the batch at the MLS and DAVE boundaries

**Scope and dependencies.** Implement against the Phase 1 fixtures in
`Sources/DiscordMLS/MLSGroup.swift`, `Sources/DiscordDAVE/DAVESignaling.swift`
and `Sources/DiscordDAVE/DAVEProtocolSession.swift` as needed. Use a
package-scoped, non-suspending `MLSGroup` operation. Stage bounded copies of
proposal entries, order and aggregate byte accounting. Reuse authentication
and validation with the public single-entry API. Revalidate retained
proposals and the resulting membership before staging a new candidate. Check
for cancellation at entry and before publication. Build the complete bounded
output before committing staged state. Keep DiscordVoice frame construction
in DiscordDAVE via a synchronous, side-effect-free encoding step using
Sendable values at the publication boundary. Keep the operation free of actor
suspension and keep DiscordMLS independent of DiscordVoice.

Handle a recoverable batch refusal at the protocol boundary and preserve
the Voice adapter's serialized control ticket and readiness checks. Make
accepted-without-output, rejection, and cancellation observably distinct
where their effects differ. Retain existing commit/Welcome recovery and
active, pending and retired media ownership. Apply normal time-based expiry
independently of batch acceptance. Document all touched declarations,
including package and private helpers and test methods. Update the DocC
contract of `receive`, the [DAVE guide](../DAVE.md) and the
[session reference](../../Sources/DiscordDAVE/DiscordDAVE.docc/Reference/DAVEProtocolSession.md)
to reflect the implemented outcome.

**Checks and exit.** AC1 and AC2 pass in the focused suite. At the MLS layer
check queue count, bytes and delivery order, exact candidate preservation,
signed/wrong-group and wrong-epoch inputs, authenticated membership changes,
per-message/count/aggregate boundaries, no eviction, and reuse after
failure. At the DAVE layer use a real active pair and original commit echo,
a separate successful retry, accepted revoke-to-empty, unchanged current
media, and the preserved self-removal result. Exercise the real Voice adapter
and the scripted Voice control path so the no-command outcome restores
readiness. Keep the fatal membership-capacity test when changing the
admitted-unauthorized-proposal expectation. Verify deterministic cancellation
and cleanup with the existing admission tests. Keep the public API and
dependency graph free of issue-attributable changes.

### 3. Close documentation and verify the complete candidate

**Scope and dependencies.** Update [DAVE validation](../Parity/dave-validation.json)
with a link to a dated proposal-batch result, resolve the DKIT-10 entry in the
[upstream review](../Parity/changes/2026-12-06-upstream-review.md), and update
the [changelog](../Changelog-Draft.md). Preserve the original October evidence
and use the new dated result for the exact fixtures, outcomes and limits.
Update any example or MLS delivery documentation whose stated behavior changes.
Verify rendered DocC navigation, repository links and fixture reproduction
instructions. Record exact platform checks and reference outcomes in the
run evidence. Bind the implementation handoff to the exact candidate, with
independent review pending.

**Checks.** Use compatible isolated build outputs and bounded compiler/test
workers. Record exact invocations and variants. The commands below use the
root package unless a package path is explicit.

```sh
swift test --force-resolved-versions --jobs 3 --no-parallel \
  --filter 'DiscordDAVETests|DiscordMLSTests|DiscordVoiceTests'
swift build --force-resolved-versions --jobs 3
swift test --force-resolved-versions --jobs 3 --no-parallel
swift build --package-path Examples/VoiceBot
swift run --package-path Examples/VoiceBot VoiceBot
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only
swift run --package-path Tools/DiscordKitTools DiscordKitTools documentation audit --repository .
swift run --package-path Tools/DiscordKitTools DiscordKitTools parity check --repository .
python3 Tools/DiscordKitTools/scripts/release_check.py graph --repository .
git diff --check
```

Run [source API graph emission and comparison](../ReleaseTooling.md#source-api-baselines)
with matching environment and scope against the base and candidate. Run
inventory validation and generation checks if the parity change affects those
inputs. Match any separately authorized TeamCity qualification to the sealed
candidate and actual macOS/Linux execution contracts. Report independent
review, hosted checks, release and service qualification separately.
[CI](../CI.md) · [Release validation](../Release/README.md)

**Exit.** All three acceptance IDs map to exact-candidate receipts, including
the executed pinned reference, local DAVE/MLS/Voice, docs and compatibility
checks. Record remaining qualification and unresolved material differences.
Handoff is ready for independent review after all required candidate checks.

## Approval handoff

Approve this exact plan commit before opening `impl/DKIT10` from it. At
implementation entry, reverify `main`, task ownership and YouTrack, record
the approval in the existing run, and apply the approved-task publication
checkpoint. Reconcile any DKIT-13 overlap before changing the one-slot
candidate behavior described here.
