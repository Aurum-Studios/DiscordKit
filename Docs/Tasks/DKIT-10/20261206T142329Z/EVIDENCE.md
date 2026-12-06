<!-- copyright:begin
File: Docs/Tasks/DKIT-10/20261206T142329Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-10 evidence

## Acceptance coverage at planning

| ID | Evidence available | Candidate coverage pending |
| --- | --- | --- |
| `DKIT-10-AC1` | Current per-entry caller and tentative-candidate mutations inspected. Pinned libdave source and tests establish the transaction design and distinguish acceptance without output from rejection. | Execute the paired native/Swift matrix, with late rejection, complete queue preservation and exact earlier candidate selection. |
| `DKIT-10-AC2` | Exact-base tests pin limits, authentication, old closure behavior, single-entry compatibility, cancellation, cleanup, and the deliberate authenticated self-removal flow. | Show rollback and subsequent valid batch, current authenticated media and readiness, and unchanged unrelated lifecycle behavior. |
| `DKIT-10-AC3` | DAVE guide, DocC contract, dated parity records and existing MLS++ harness inspected. | Update all affected contracts and publishable evidence once the reference and exact candidate tests run. |

## Baseline checks

- Local `main`, its tracking ref, GitHub branch discovery and advertised
  `origin` HEAD agreed on `9abd9d2ee0aba8458e93eba67465ac93e869c185`.
  The exact tree was `aca69941e63e53a01e7e0771c1ffaabbb2d525b2`.
  No earlier DKIT-10 record, local or advertised phase ref, attached
  checkout or active competing chat was found.
- Verified the existing exact-base local source-integration receipt
  `dkit-receipts/DKIT-3/20261206T055046Z/integration/validation.json`
  against the companion integration receipt and Git tree. It recorded
  2,740 Swift tests across 342 suites on macOS arm64, Apple Swift 6.4.2
  and Xcode 27.2 (`27B52`) under
  `swift test --force-resolved-versions --jobs 6 --parallel --num-workers 3`.
  The receipt SHA-256 is
  `a7a5f2ba8cfe5f10b573f3016b7c4a067dfacd143f8eacf4905dd7f825a7e889`.
  Its log includes passed `membershipBoundsAndUnauthorizedProposalsClose`,
  `initialCandidateRevocationAndExactSelfEcho`,
  `authenticatedProposalAdmissionRevocationAndBounds` and
  `proposalCapacityWithoutEviction`. It also records passing documentation
  and parity checks. The opt-in MLS++ harness was skipped.
- A fresh planning-time focused baseline uses the same Git tree with Apple
  Swift 6.4.2 and macOS 27.2.1 (`26B131`). The command and final outcome
  are recorded in the post-commit handoff.

## Phase 1 reference and red regressions

- Executed 10 upstream and six supplemental GoogleTest cases against the
  clean libdave `b5463c443df74db75a713c775b09a847621e6d62` and its MLS++
  `1cc50a124a3bc4e143a787ec934280dc70c1034d` overlay on macOS arm64.
  All 16 passed. The native executable SHA-256 was
  `de7e4f4901b8cf51db6b8bb9d02789b169fa1a9713fb4811b4fb2cd1bddeb3d8`.
  The [fixture recipe](../../../../Tools/DAVEInterop/ProposalBatches/README.md)
  records the cases and verified differences. Exact commands and cleanup
  are in Git-common `dkit-receipts/DKIT-10/20261206T142329Z/native-reference.json`.
- Before changing production source, ran
  `swift test --force-resolved-versions --jobs 3 --no-parallel --filter DAVEProposalBatchTests`
  with private scratch on Apple Swift 6.4.2, macOS 27.2.1 arm64. The baseline
  product tree was `9abd9d2ee0aba8458e93eba67465ac93e869c185`; the only Swift
  change was the new test file. The test binary built and the two tests
  exited red with 19 expected assertion or signaling failures. In particular,
  wrong epoch and invalid signature escaped the batch, a late unknown or
  repeated revoke lost the exact earlier candidate, and duplicate appends
  changed the outgoing candidate. These cases distinguish zero output from
  preservation of prior state.

## Phase 2 transaction implementation

- Focused `swift test --force-resolved-versions --jobs 3 --no-parallel
  --filter 'DiscordDAVETests|DiscordMLSTests|DiscordVoiceTests'` passed using
  private scratch on Apple Swift 6.4.2 and macOS 27.2.1 arm64. Swift Testing
  reported 112 Voice, 82 MLS, and 75 DAVE tests in 34 suites, including the
  optional standalone MLS++ case as skipped.
- `DKIT-10-AC1` is covered by the 16 pinned native cases and the DAVE
  regressions that preserve the exact original opcode 28 and accept its
  opcode 29 echo. The late invalid-capabilities case first proves the exact
  decoder failure, then exercises preservation through the live adapter.
- `DKIT-10-AC2` is covered by deterministic encoder cancellation and
  refusal, proposal count and byte bounds, exact-bounds retry, stale
  membership recheck, surviving-peer removal, and unchanged single-entry
  regressions. The Voice adapter exercises real duplex media, and a
  scripted socket exercises zero-command readiness.
- `DKIT-10-AC3` is addressed by the authored DAVE guide and DocC control
  contract. The dated parity record and final candidate documentation
  checks belong to Phase 3.

## Phase 3 candidate checks and acceptance

The implementation source and test inputs are sealed at
`0d781f8ba885c29fe834e2f13746afee6bbd58cf`. The parity documentation
checkpoint `cba0855128dee432c98e1a2fd35ffcaa191abeba` and this run-record
checkpoint change documentation. Verify the intervening diff and the exact
review tip against the Git-common handoff.

| Check | Outcome |
| --- | --- |
| Root Swift build and full suite | Pinned `swift build` passed. Initial `swift test --force-resolved-versions --jobs 3 --no-parallel` ran 34 targets and reported one failure in the existing HTTP read-reuse fixture. The six-test `ReadReuseTests` retry passed. The complete `swift test --force-resolved-versions --skip-build --parallel --num-workers 3` retry passed all 34 targets, reporting 2,750 tests across 344 suites with one opt-in MLS++ skip. Commands ran with private scratch on Swift 6.4.2 and macOS 27.2.1 arm64. |
| HTTP baseline diagnosis | `hundredReadersAndIndependentScopes` observed the exchange counter before its separately scheduled task ran. The final result and exchange-count assertions passed. The fixture and request coalescer match the approved base. |
| Offline example | Pinned VoiceBot build and run passed. The example verified synthetic MLS membership, DAVE Ready/Execute, and authenticated media and cleanup. |
| DocC and callable reference | Strict conversion and archive merge passed across 36 public modules. The rendered signaling guide and parent session reference resolve `receive(_:now:)`, whose rendered contract states the zero-command and retained-state outcomes. The callable audit found 10,784 documented declarations and zero missing comments. |
| Public source API and product graph | Exact-base and candidate symbol graph fingerprints matched for 206 DAVE and 360 MLS public symbols and their relationships. The release product, manifest and import graph audit passed. |
| Parity and repository checks | Inventory validation, parity check, and byte-identical generation check passed. Python CI tests reported 705 with eight skips. Browser bridge passed 38 tests. The 32 DocC examples, local Knowledge Base plan, changed local links and fragments, copyright, and Git whitespace passed. |

The pinned reference and the tested Swift fixtures establish rollback, retry,
bounded admission, media continuity and exact candidate selection
(`DKIT-10-AC1` and `DKIT-10-AC2`). The updated [DocC contract](../../../../Sources/DiscordDAVE/DiscordDAVE.docc/Guides/SignalingAndTransitions.md),
[DAVE guide](../../../DAVE.md), and [dated parity evidence](../../../Parity/changes/2026-12-06-dave-proposal-batches.md)
cover `DKIT-10-AC3`. The archived October record retains its original scope.
The standalone MLS++ initial-Welcome check, complete-client and live Discord
qualification, hosted OS coverage, and independent cryptographic review
remain separate checks.

## Initial candidate handoff

The case entered independent review against the approved base
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The Git-common
`dkit-receipts/DKIT-10/20261206T142329Z/implementation-handoff.json`
records the exact tested candidate, review ref, results, YouTrack read-back,
and retained or retired workspace dispositions. The independent reviewer
uses [the review prompt](../../../Air-Workflow/prompts/discordkit-review.md).

## Review rework

The independent review blocked `2f31a430bdac25dcf4ec2948108b2b41bc635a5a`
against the approved base. The Git-common `independent-review-2f31a430bdac25dcf4ec2948108b2b41bc635a5a.json`
receipt has SHA-256 `152af5915ab3df31dc41c7c794ffb191910306df387d7ebeb18ec4148b05de40`.
The approved plan and original run identity carry through the repaired candidate.

| Finding | Repair and verification | Acceptance |
| --- | --- | --- |
| P2 · Supervised bound checked after publication | The built-in adapter checks the complete opcode-28 frame against the smaller of Voice's configured cap and DAVE's one-MiB limit before MLS publishes. `boundedVoiceRefusesLargerCandidateBeforePublication` runs the real DAVE backend inside `VoiceSession` with scripted transport. It rejects a replacement that exceeds the configured cap, keeps media available, and selects and executes the earlier byte-identical candidate. Direct callers keep the DAVE default, and custom Voice backends keep their existing contract. | `DKIT-10-AC1`, `DKIT-10-AC2` |
| P3 · Partial multi-revoke lacked a paired Swift case | `partialMultiRevokeReplacesCandidateAndSelectsSurvivor` revokes two of three refs, checks that the replacement contains exactly the surviving ref, and exercises selection and Execute on both peers followed by media. The pinned native scenario already covers this behavior. | `DKIT-10-AC1` |
| P3 · Self-removal and empty queue shared the same MLS result | `selfRemovalAwaitsSelectedPeerCommit` distinguishes the package result for self-removal from the successful empty-queue result, verifies the encoder is uncalled, and selects the surviving peer's commit. DAVE returns zero commands and keeps the existing authenticated removal flow. | `DKIT-10-AC2` |

The [DAVE guide](../../../DAVE.md),
[DocC guide](../../../../Sources/DiscordDAVE/DiscordDAVE.docc/Guides/SignalingAndTransitions.md),
[verification matrix](../../../Verification.md), and
[dated parity record](../../../Parity/changes/2026-12-06-dave-proposal-batches.md)
describe the effective bound, equivalent wire outcomes and paired evidence
for `DKIT-10-AC3`.

| Check | Rework result |
| --- | --- |
| Focused Swift suites | The pinned build and tests ran on Apple Swift 6.4.2 and macOS 27.2.1 arm64 using private scratch, `--jobs 4 --parallel --num-workers 3 --filter 'DiscordDAVETests\|DiscordMLSTests\|DiscordVoiceTests'`. Swift Testing reported 112 Voice, 83 MLS and 77 DAVE cases across 35 suites, with one opt-in standalone MLS++ skip. The three new regressions passed. |
| Native reference and pinned inputs | Prior exact-pin libdave evidence remains applicable. All 16 reference cases passed, and the reference fixtures, root package manifest and resolved dependency pins match the rejected candidate. |
| Offline example and bridge | Pinned VoiceBot build and run passed, including direct MLS/DAVE setup and media. The browser bridge passed 38 tests. |
| Public reference and local repository checks | Strict DocC conversion and archive merge passed across 33 root modules. Inspected the rendered signaling guide and session API contract. The product graph, callable documentation audit, parity, generated output, 32 documentation examples, copyright, and Git whitespace checks passed. |

The full Swift run above belongs to the initial candidate. Local rework
validation covered the three affected targets and associated checks.
Hosted and live qualification retain their separate gates. The Git-common
`dkit-receipts/DKIT-10/20261206T142329Z/rework-handoff.json` records the sealed
candidate, exact base and tested revision, current tracker and publication
status, and the pinned workspace for fresh independent review.

## Documentation checkpoint

The [independent review record](../../../Reviews/DKIT-10.md) preserves both
implementation verdicts. Documentation starts at accepted candidate
`74a5b67011fde427efb7dc2681ea8420e3e49115` against base
`9abd9d2ee0aba8458e93eba67465ac93e869c185`.

The [supervisor guide](../../../VoiceSessions.md), Voice and DAVE DocC
contracts, [VoiceBot instructions](../../../../Examples/VoiceBot/README.md),
and [changelog](../../../Changelog-Draft.md) document the configured Voice
limit, the direct DAVE default, and the retained-state behavior. The
existing MLS and DAVE protocol contracts and fixture recipe describe the
package and wire outcomes.

The delta from the accepted implementation changes Swift documentation
comments and Markdown. Product behavior, dependency pins and executable
example inputs remain covered by the accepted implementation evidence.
The scoped native build used Apple Swift 6.4.2 and macOS 27.2.1 arm64.
Strict DocC conversion passed for DiscordDAVE and DiscordVoice. The
curation check verified 58 type pages and 446 member links. Rendered checks
resolved the Voice configuration cap, the supervisor guide, and the
DAVE adapter and protocol receive contracts. The 32 example listings
and 63 local Markdown links and fragments passed. The native compile
reported existing deprecation warnings in unchanged DiscordModels source.
Git-common `dkit-receipts/DKIT-10/20261206T142329Z/documentation-readiness.json`
binds the detailed checks and final independent review to the sealed SHA.
