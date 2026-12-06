<!-- copyright:begin
File: Docs/Tasks/DKIT-13/20261206T142423Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-13 evidence

## Planning baseline

- On December 6, 2026, `git fetch origin`, `git ls-remote --symref origin HEAD`
  and local ref reads agreed on default `main` at
  `9abd9d2ee0aba8458e93eba67465ac93e869c185`.
- `git diff --exit-code 69a1fb0cffd0b8b6bd39ce26c72f667d420b2a3c..9abd9d2ee0aba8458e93eba67465ac93e869c185 -- Sources/DiscordMLS Sources/DiscordDAVE Tests/DiscordMLSTests Tests/DiscordDAVETests Tools/DAVEInterop Docs/Parity/dave-validation.json`
  exited 0. Source inspection located the single-slot loss and the DAVE
  lifecycle test asserting the older B-only selection recovers after C is revoked.
  [Callers and baseline](../../../Plans/DKIT-13.md#baseline-and-scope)
- `git merge-base --is-ancestor 2ecbd4e2ded4b5fcba716a3700ef2ad8dc797819 HEAD`
  passed. DKIT-12 is included. DKIT-10 has its own task scope and planning
  activity. The pinned base still has single-entry proposal mutation.
- The official GitHub release and repository reads verified
  `v1.3.0/cpp` at `b5463c443df74db75a713c775b09a847621e6d62`. The current
  pinned code and test sources establish retention, exact message selection,
  queue validation and candidate expiry. The older Cisco MLS++ oracle has a
  separate, narrower contract. [Reference links](../../../Plans/DKIT-13.md#baseline-and-scope)
- Host observations were macOS 27.2.1 (26B131), arm64, Xcode 27.2 (27B52),
  Apple Swift 6.4.2 and Python 3.14.0. This baseline is from source inspection.
  Fresh Swift execution, libdave builds, rendered DocC and hosted/live
  qualification are pending. The historical DKIT-12 Swift result applies to
  its own revision. [Verification record](../../../Verification.md)

## Acceptance coverage

| ID | Evidence |
| --- | --- |
| AC-1 | Both pinned libdave cases passed after the baseline's earlier-only failure. Selected Commit and Welcome agree with the native peers on roster and authenticator. Replay and competing local selections advance MLS at most once. |
| AC-2 | Focused MLS and DAVE tests cover exact wire and queue checks, reappend, eviction at 17, changed membership, failed preparation, remote selection, close and removal. Earlier/latest DAVE selections gate media on Ready/Execute. The obsolete B+C echo produces fresh-key recovery. |
| AC-3 | Swift declaration contracts, DAVE/MLS DocC guides and the focused parity receipt describe candidate lifetime and validation limits. Exact-candidate documentation validation is in the review handoff. |

## Planning checkpoint

The plan-only diff, link and copyright checks, exact Git parent and SHA,
tracker read-back, and resource disposition are recorded in the Git-common
planning handoff. The [run state](STATE.md#current-identity) and
[independent review](../../../Reviews/DKIT-13.md) record the later approval and
accepted implementation checkpoint.

## Phase 1 reference and baseline

- On macOS 27.2.1 arm64 with Swift 6.4.2 (Xcode 27.2), the existing focused
  root suite passed with 143 tests in 13 suites reported. It exercised the
  approved plan's unchanged product source from `0b669f122012a11418fed17d74bde7ffbb605eee`.
  The existing Cisco MLS++ test was opt-in and skipped for this baseline.
- The mixed-peer test on the same product source, with the new fixture in the
  index, ran both cases. The latest candidate passed. The earlier candidate
  reached successful native peer acceptance and Welcome join, then Swift's
  local selection reported `invalidCommit`. This is the expected red baseline
  for AC-1. See `02-libdave-baseline.log` in the Git-common receipts.
- A Release static native build from libdave `b5463c443df74db75a713c775b09a847621e6d62`
  and the release's MLS++ overlay `1cc50a124a3bc4e143a787ec934280dc70c1034d`
  passed all four shipped GoogleTest earlier, revoked, FIFO and latest selection
  cases. The executed filter used the shipped name
  `SessionOwnLatestPreparedCommitUsesCachedState`. The opt-in adapter SHA-256
  was `773aa4b508338ffdcb67cb53d31e4840ac214e81c998d6879a6cec7d4ca040fd`.
  Exact pins, provisioning and build commands, and sanitized test status are in
  `native-libdave-build.json` and `native-libdave-gtest-status.log` in the
  Git-common receipts. [Reproduction guide](../../../../Tools/DAVEInterop/README.md#offline-libdave-same-epoch-selection)
- The seven native-group tests and 45 workflow coverage tests passed with
  both declared opt-in test exclusions. Ordinary Swift runs need no native
  library. The exact bound and DAVE recovery still require candidate evidence.

The baseline Swift commands used `--force-resolved-versions --build-system
native --disable-experimental-prebuilts --jobs 2`. The first filtered
`MLSGroupTests|MLSPolicyTests|MLSRemoteCommitTests|MLSNativeDAVEInteropTests|DAVESessionLifecycleTests|DAVEProtocolSessionTests|DiscordVoiceTests`.
The second set `DISCORDKIT_LIBDAVE_SESSION_ORACLE` to the verified adapter and
filtered `MLSLibDAVESelectionTests`.

## Phase 2 MLS retention

- `swift build --force-resolved-versions --build-system native
  --disable-experimental-prebuilts --jobs 2 --target DiscordMLS` passed on the
  phase 2 source. The log records the existing SwiftPM native build flag
  deprecation warning.
- The focused MLS regression run reported 28 tests in six suites, including
  both libdave earlier/latest cases and five Cisco MLS++ initial-candidate
  cases. Exact logs are `04-mls-regressions-final.log` in the Git-common
  receipts. Both FIFO branches rejected the first candidate at entry 17 and
  selected a retained earlier candidate with its full current proposal set.
  The branch selecting the second entry verifies that the limit retains all
  16 newest candidates.
- Offline actor coverage includes proposal reappend, failed preparation,
  exact wire and epoch fences, membership invalidation, close, competing
  local winners and a fully authenticated remote winner. The MLS declaration
  and delivery guide document replay, cap, applicability and cleanup.
- The compatible baseline symbol graphs were exported before source edits.
  The resulting source API snapshot covers 14,888 symbols in 33 root modules
  from the approved base product tree. The exact candidate comparison follows
  the final DocC build.

## Phase 3 DAVE delivery and candidate checks

- The combined focused run reported 153 tests in 15 suites on macOS arm64.
  Both native oracles ran. The DAVE epoch-zero regression executed three
  independent choices, with Ready/Execute and an authenticated frame for both
  B-only candidates and `[31, 26]` for the obsolete B+C candidate. Recovery
  retained the signer, renewed HPKE keys and kept media closed. Existing
  established-epoch tests exercised remote winner, removal and recovery.
- The repository Python CI suite ran 705 tests with eight skips. The
  `05-voice-dave-mls.log` and `05-python-ci.log` receipts preserve the focused
  working-tree results before sealing. Exact-candidate checks use the same
  root pins, native execution and offline fixtures.
- [Parity evidence](../../../Parity/changes/2026-12-06-dave-candidate-selection.md)
  binds the reference version and both earlier/latest scenarios to their
  offline scope. The Git-common `review-handoff.json` and `qualification.tsv`
  record exact candidate checks and retained or removed resources. Hosted
  certification, live Discord and independent cryptographic review require
  separate evidence.

## Documentation checkpoint

The [accepted implementation review](../../../Reviews/DKIT-13.md) covers
`081b91f4d9d0be89983715179504434cb62159f4` against base
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The documentation checkpoint
clarifies the wrapped Commit and Welcome contracts, the proposal-candidate
limit and the difference between pending receive keys and active sending.
It also documents the opt-in watchdog as implemented and preserves the offline
VoiceBot example with its exact paired Welcome.

The checkpoint changes Markdown and declaration comments. The implementation
review evidence supplies the test and sample coverage for the resulting code.
The documentation checks record the source comparison, newly emitted MLS graph,
strict DocC conversion, example snapshots and exact-candidate local links and
Knowledge Base render. See the Git-common receipt locations in [state](STATE.md#handoff).
