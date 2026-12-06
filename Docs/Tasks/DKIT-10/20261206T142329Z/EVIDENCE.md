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

## Reference and documentation checks

Source and tests were reviewed at libdave `v1.3.0/cpp`
`b5463c443df74db75a713c775b09a847621e6d62`, with MLS++ overlay
`1cc50a124a3bc4e143a787ec934280dc70c1034d`. The existing repository
native harness uses standalone MLS++ `fc724c3100ce3b5d8565dbd6d93648a440991a8c`
and qualifies initial Commit/Welcome only. Runtime libdave fixtures, Swift
batch regressions, live Discord, and other platform evidence await later
checks. [Reference change](https://github.com/discord/libdave/commit/b5463c443df74db75a713c775b09a847621e6d62) ·
[Existing harness](../../../../Tools/DAVEInterop/README.md)

The plan scopes the documentation edits and actual rendering/example checks
to affected behavior. Planning checks cover file links, referenced anchors,
copyright and whitespace. Exact outcomes and scope are in the plan handoff.

## External receipts, review and resources

YouTrack confirmed Planning for the canonical issue. Approval-waiting
read-back follows the plan-only commit. No implementation, independent
candidate review, hosted build, delivery or service acceptance belongs to
this checkpoint. See the [run state](STATE.md) for approval and workspace
ownership. The Git-common handoff receipt records tracker synchronization,
the verified plan tip, closure of owned scratch and the retained planning
workspace.
