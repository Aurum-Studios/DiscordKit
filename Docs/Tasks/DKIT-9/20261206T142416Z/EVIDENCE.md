<!-- copyright:begin
File: Docs/Tasks/DKIT-9/20261206T142416Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-9 planning evidence

## Acceptance coverage

| ID | Baseline observation | Candidate evidence pending approval |
| --- | --- | --- |
| DKIT-9-AC1 | Opcode 15 is currently opaque. The raw frame retains `d`, unknown siblings and sequence, and the reducer returns an event. | Typed map and bounds fixtures, raw inbound preservation and sequence assertion. |
| DKIT-9-AC2 | Ready starts UDP discovery. The supervised owner sends Identify, Select Protocol and Speaking as part of the normal scripted handshake. It has no selection call. | Exact same-socket full-map replacements after Ready, including before media authorization. |
| DKIT-9-AC3 | `setSpeaking` is the closest caller-owned control. The existing send helper uses a finite deadline and checks closure. | Deterministic selection admission, cancellation, back-to-back writes, transport failure and stale-attempt checks. |
| DKIT-9-AC4 | Buffered Resume retains the matching media owner and sequence with no repeat Select Protocol. Fresh Identifies and new owners follow the existing rendezvous rules. | Reapplication before/after Resume, no automatic replay, and fresh-session default. |
| DKIT-9-AC5 | `VoiceManager.join` and `move` expose a factory-created session. The load harness accesses its owned concrete instance. | A checked supervised example, DocC/API comparison, updated guides and capability inventory. |

## Baseline and inputs

- The configured repository default and Git remote HEAD identify `main`.
  `git ls-remote --symref origin HEAD refs/heads/main` returned
  `9abd9d2ee0aba8458e93eba67465ac93e869c185`. Local `main`,
  `origin/main` and the planning worktree's initial HEAD matched.
- Inspected the actual
  [frame](../../../../Sources/DiscordVoice/VoiceGateway.swift),
  [reducer](../../../../Sources/DiscordVoice/VoiceStateMachine.swift),
  [session](../../../../Sources/DiscordVoice/VoiceSession.swift) and
  [manager](../../../../Sources/DiscordVoice/VoiceManager.swift) paths,
  and the
  [supervised load caller](../../../../Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/VoiceLifecycleTimingRunner.swift).
  Confirmed scripted baseline scenarios in
  [Voice session tests](../../../../Tests/DiscordVoiceTests/VoiceSessionTests.swift)
  and [manager tests](../../../../Tests/DiscordVoiceTests/VoiceManagerTests.swift).
- Rechecked Discord's current client wire guide, v5 introduction, opcode
  direction table and Resume documentation on December 6, 2026. The
  guide describes explicit whole-map replacement after Ready. The official
  sources leave the inbound body and selection persistence unspecified.
  [Media Sink Wants](https://docs.discord.com/developers/topics/voice-connections#media-sink-wants) ·
  [Voice opcodes](https://docs.discord.com/developers/topics/opcodes-and-status-codes#voice) ·
  [Resuming voice](https://docs.discord.com/developers/topics/voice-connections#resuming-voice-connection)
- [DKIT-12](https://issues.aurum-studios.com/issue/DKIT-12) was the sole
  related issue returned by YouTrack and is Done. The
  [December review](../../../Parity/changes/2026-12-06-upstream-review.md)
  carries DKIT-9 forward.

## Checks

The plan baseline uses Apple Swift 6.4.2, Xcode 27.2 (27B52), arm64 macOS.
The worktree began at `9abd9d2ee0aba8458e93eba67465ac93e869c185` with
a clean index and no `.build`.

- Passed at the exact base on December 6, 2026 UTC. The focused
  `swift test --force-resolved-versions --jobs 4 --filter 'VoiceGatewayTests|VoiceStateMachineTests|VoiceSessionTests|VoiceSessionDAVETests|VoiceManagerTests'`
  command exited 0 with 66 Voice tests in four suites and 5 DAVE voice
  tests in one suite. The pinned tests used local scripted peers.
  Compilation emitted existing deprecation warnings in unrelated test
  targets. Candidate coverage begins after approval.
- Verified 48 relative links and their specified anchors across the five
  planning records. The copyright preflight reported no drift after
  staging the owned paths. The staged plan-only diff passed
  `git diff --cached --check`.
- The baseline used one four-job build and 2,600,968 KiB of
  checkout-local `.build` output at completion. Free space stayed above
  300 GiB at the sampled points. The existing shared SwiftPM cache was
  213 MiB before the run. The baseline command exited and its private
  build output was removed before sealing the plan.

## Documentation and independent review

Planning checks cover the plan, index navigation, Air pointer, state and
evidence. Candidate source documentation, guides, examples and rendered
API checks are planned in [Phase 3](../../../Plans/DKIT-9.md#3-qualify-the-public-contract-and-hand-off-for-independent-review).
Independent candidate review and live, platform or release qualification
remain pending their own evidence gates.

## Tracker and preservation

The authenticated issue read-back confirmed `DKIT-9` in the `DKIT` project.
The live schema exposed Backlog, Planning and Awaiting Approval. The
planning admission receipt is in [state](STATE.md). The surviving handoff
under Git-common `dkit-receipts/DKIT-9/20261206T142416Z/` records the
exact plan SHA, scoped staged/committed paths, final tracker read-back and
retained worktree disposition. The plan branch remains available for
approval and later ancestry verification. The scoped validation and
disposable output receipt is recorded there.

## Phase 1 implementation

AC1 passed on the staged product and test tree
`8aa4cf3f2361bbbe47bc9debfef49dd3b58cc42e`. On Apple Swift 6.4.2
with Xcode 27.2, `swift test --force-resolved-versions --jobs 2 --filter
'VoiceGatewayTests|VoiceStateMachineTests'` passed 28 tests in two suites.
The new cases cover decimal SSRC boundaries, integer preference limits,
active envelope bounds and opaque inbound opcode 15 with sequence.
Copyright and staged whitespace checks passed. The product files in the
commit match the tested tree. This evidence entry is the only added file
content beyond that tested tree.

## Phase 2 implementation

The focused locked Swift suite passed 80 tests in five suites on staged
tree `5d16a512713437ba497882383e4daf10c45be670`, using Apple Swift 6.4.2
and two compiler jobs. The staged product and test paths match the commit.
Five new supervised socket scenarios cover exact replacement maps after
Ready during UDP discovery, default delivery, bounds, pre-cancellation,
overlap, admitted cancellation and failure, joined teardown, stale writes
across Resume, raw sequence acknowledgement, same-owner fresh Identify,
and a manager-owned join and move. These checks cover AC2 through AC4
and the concrete supervised caller path for AC5. The session guide and both
partial capability inventory rows record the implemented boundary.

The repository-tooling preflight had one macOS process-group signal error
in unchanged CI code during concurrent compilation. The same targeted
supervisor fixture and the complete 705-case Python suite both passed
from the approved planning checkout, whose tooling matches the base.
The exact-candidate tooling check is part of Phase 3.
