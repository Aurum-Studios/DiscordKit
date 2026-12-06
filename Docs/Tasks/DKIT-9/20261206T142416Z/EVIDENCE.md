<!-- copyright:begin
File: Docs/Tasks/DKIT-9/20261206T142416Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-9 planning evidence

## Acceptance coverage

| ID | Baseline observation | Implementation evidence |
| --- | --- | --- |
| DKIT-9-AC1 | Opcode 15 is currently opaque. The raw frame retains `d`, unknown siblings and sequence, and the reducer returns an event. | Passed. Framing and reducer tests cover map boundaries, explicit fallback, frame caps and opaque inbound sequence. |
| DKIT-9-AC2 | Ready starts UDP discovery. The supervised owner sends Identify, Select Protocol and Speaking as part of the normal scripted handshake. It has no selection call. | Passed. The scripted peer received every complete replacement on the same socket during gated discovery. |
| DKIT-9-AC3 | `setSpeaking` is the closest caller-owned control. The existing send helper uses a finite deadline and checks closure. | Passed. Scripted admission, overlap, size failure, cancellation, transport failure and stale completion tests. |
| DKIT-9-AC4 | Buffered Resume retains the matching media owner and sequence with no repeat Select Protocol. Fresh Identifies and new owners follow the existing rendezvous rules. | Passed. Scripted Resume rejected premature writes and sent only an explicit reapplication. Fresh Identify and manager replacement used the default. |
| DKIT-9-AC5 | `VoiceManager.join` and `move` expose a factory-created session. The load harness accesses its owned concrete instance. | The manager-owned join/move fixture and compiled guide example exercised the public route. Phase 3 records the API and rendered DocC checks. |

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

## Phase 3 qualification for review

The full product checks executed on
`b48eba66ba853874f761358ed3a5bbe63eba5280` using arm64 macOS, Apple Swift
6.4.2 and Xcode 27.2 (27B52). The following documentation commit carries
the same Swift source, tests, dependency pins and runtime configuration.
The exact sealed review candidate and its post-commit checks are recorded
in the Git-common review handoff.

| Check | Result |
| --- | --- |
| Locked Swift build and full tests | `swift build --force-resolved-versions --jobs 2` and `swift test --force-resolved-versions --jobs 2` exited 0. Swift Testing reported 2,749 tests across 342 suites. The opt-in MLS++ interoperability fixture was skipped. |
| Python CI helpers | `python3 -m unittest discover -s Tools/ci` ran 705 cases on the serial retry with eight skips and zero failures. Earlier candidate attempts hit macOS process-group permission errors in the inherited CI supervisor and Linux ABI fixtures. The approved planning checkout passed the same full suite. The candidate changed neither fixture nor its implementation. |
| Browser bridge | `node --test Browser/DiscordActivityBridge/*.test.mjs` passed 38 tests. |
| Parity and documentation source audit | `DiscordKitTools parity check --repository .` passed against the current review ledger. `DiscordKitTools documentation audit --repository .` found no missing comments across 10,765 explicit callables in 998 Swift files. |
| Public API | The runtime snapshot at 0.20.0 passed all six checked-in comparisons for versions 0.14.0 through 0.19.0. Those historical comparisons include earlier breaking changes accepted by the pre-1.0 version policy. A same-toolchain `DiscordVoice` snapshot from the approved base showed seven additions and nine new relationships for DKIT-9, with zero removed or changed symbols or removed relationships. |
| Guide and examples | `python3 Tools/ci/documentation_examples.py` verified 32 maintained listings. The new supervised selection listing type-checked against the compiled candidate module with `swiftc -typecheck`. The VoiceBot example remains applicable as an offline composition example. |
| Native DocC | SwiftPM's default graph sweep returned an error for the generated package test target in each package. The public-product inventory selected complete graphs for 33 root, one macro and two extension modules. Direct Swift extraction reproduced all root public graphs. `curate_docc.py --check` passed, and strict archive-only conversion with validated graphs merged all 36 public DocC modules. Eight rendered navigation links resolved, including the new type, both initializers, both properties and the supervised method. The receive-selection heading and listing rendered in the guide. |

Validation used one Swift build at a time in this run, with two jobs for
build and test, four for the root library graphs and three per authoring
package. The implementation checkout reused its owned SwiftPM build.
The plan checkout's temporary native build was used only to generate the
exact-base `DiscordVoice` graph and is eligible for release with planning
resources. Local evidence establishes the five acceptance criteria against
scripted peers. Hosted, platform and live Discord qualification remain
separate from this review handoff.

The publication runner accepted the committed approval inputs and stopped
at the missing verified Project History receipt. The authenticated issue
also omits its audience fields. Curated local Knowledge Base rendering
and live task article publication have separate receipts.

## Review rework

The user authorized rework from
`1f9f94dea6c930f9c5357f92551573c12d92e0be` on the same base
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The
[first independent review](../../../Reviews/DKIT-9.md#december-6-2026-review-of-the-first-candidate)
keeps its Pending verdict. The original receipt and first review handoff
are preserved alongside the candidate-specific repair handoff in Git-common
`dkit-receipts/DKIT-9/20261206T142416Z/`.

| Finding | Rework and evidence |
| --- | --- |
| P2 · AC4 reconnect admission evidence | The new `mediaSinkWantsRejectsRetiringSocketWithNoWriteInFlight` fixture reports read-side loss while leaving the write path available, then pauses `closeForReconnect` before the session drops its connection. The test awaits the initial selection before triggering loss, checks that physical closure has yet to occur, and verifies `unavailable` and zero additional frames during retirement. It then checks that Resume produces no automatic selection. The prior test still covers a stale completion and rejection while awaiting Resumed. |
| P3 · AC5 SSRC refresh | The supervised session guide and DocC guide describe how to track authenticated Speaking bindings with the factory's forwarding E2EE wrapper and clear departed, closed and replaced owners' metadata. The rendered guide resolves the backend, request and session method links. |
| P3 · Cancellation recovery | Both guides and the method's API documentation explain that the shipped adapters may close the socket after an admitted cancellation or timeout. They explain the uncertain delivery boundary and when to reapply after Resumed or Ready on a fresh handshake or join. |

The locked focused check used Apple Swift 6.4.2 and Xcode 27.2 (27B52)
on arm64 macOS. `swift test --force-resolved-versions --jobs 4 --filter
'VoiceGatewayTests|VoiceStateMachineTests|VoiceSessionTests|VoiceSessionDAVETests|VoiceManagerTests'`
passed 81 cases across five suites, including the new retirement fixture.
The implementation checkout used one compiler with four jobs. The measured
shared SwiftPM and sibling checkout footprint was 2.4 GiB before the build,
with 304 GiB free on the host. The checkout's build is owned by this run.

Direct public extraction from the compiled SwiftBuild module supplied the
`DiscordVoice` symbol graph. The scoped curator check passed and the
repository's strict DocC conversion produced the affected archive. Its
rendered guide and method reference contain the new recovery details and
three verified navigational links. The guide listing type-checked against the
same compiled module, and the 32 maintained example snapshots passed.

The runtime Swift change consists of API documentation comments. The new
test and guides exercise the existing API. The six historical release
baseline comparisons, exact-base public API delta and earlier aggregate
DocC results remain recorded against their original candidate. The new
candidate's exact post-commit checks and review request are in its
candidate-specific handoff.


## Documentation checkpoint

The [independent implementation review](../../../Reviews/DKIT-9.md#review-of-the-repair-candidate)
accepted `2fa2f04cc80fd7e78a1941119fb0c44a0010aadb`. The documentation
checkpoint clarifies the observed phase after Gateway Ready in the
[session guide](../../../VoiceSessions.md#selecting-received-streams), the
DocC guide and the public method contract. The DocC snippet documents the
manager-owned input and propagated failures. The offline VoiceBot README
points to the supervised path. The changelog and partial capability
inventory reflect the current contract and its remaining qualification.

Reconcile the full diff from the accepted implementation before reusing
product tests. The documentation checks cover the Swift source documentation
audit and parity validator, changed links and fragments, example listings,
the local Knowledge Base render, scoped strict DiscordVoice DocC conversion,
rendered API navigation, and the selection snippet against the built module.
The exact check outputs, final independent review and readiness handoff
identify the sealed documentation commit in the run’s Git-common receipts.
