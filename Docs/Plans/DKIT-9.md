<!-- copyright:begin
File: Docs/Plans/DKIT-9.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-9 · Add Voice Gateway Media Sink Wants receive selection

## Identity and approval

| Field | Value |
| --- | --- |
| Issue and run | [DKIT-9](https://issues.aurum-studios.com/issue/DKIT-9) / `20261206T142416Z` |
| Repository and base | [Aurum-Studios/DiscordKit](https://github.com/Aurum-Studios/DiscordKit), `origin/main` at `9abd9d2ee0aba8458e93eba67465ac93e869c185` |
| Workspace key | `DKIT9` |
| Planning ref and relative worktree | `plan/DKIT9` |
| Tracker input | YouTrack displayed revision `2026-12-06 02:04:07` in Backlog, advanced to Planning for this run |
| Approval | Pending user approval of the exact plan commit |
| Records | [State](../Tasks/DKIT-9/20261206T142416Z/STATE.md) and [evidence](../Tasks/DKIT-9/20261206T142416Z/EVIDENCE.md) |

Interpret the base placeholder as the repository default, `main`. The related
[DKIT-12](https://issues.aurum-studios.com/issue/DKIT-12) maintenance issue is
Done and included in the base. DKIT-8 owns Voice Hello version negotiation.
DKIT-9 uses the existing v8 session and applies independently of DKIT-8.

## Current callers and behavior

- `VoiceGatewayFrame` accepts raw numeric opcode 15. `VoiceGatewayOpcode`
  currently has no matching enum case. `VoiceGatewaySessionState.receive`
  advances the server sequence and yields the original raw event. The
  supervised membership path handles Speaking and join/leave controls.
  [Framing](../../Sources/DiscordVoice/VoiceGateway.swift) ·
  [Reducer](../../Sources/DiscordVoice/VoiceStateMachine.swift) ·
  [Session](../../Sources/DiscordVoice/VoiceSession.swift)
- `VoiceManager.join` and `move` return the configured factory's
  `any VoiceManagedSession` while the manager owns `run` and replacement.
  The protocol's requirements are `run` and `stop`. The load harness
  already calls `managed.owner.setSpeaking` on its concrete session after
  supervised join. The application-facing example will use that same
  ownership path. Factory wrappers can forward selection to their concrete
  owner. Use SSRCs from the caller's current stream metadata. Incoming
  Speaking contributes authenticated mappings to the session.
  [Manager](../../Sources/DiscordVoice/VoiceManager.swift) ·
  [Load harness](../../Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/VoiceLifecycleTimingRunner.swift)
- Validating Opcode 2 Ready moves the reducer to `awaitingProtocolSelection`
  before UDP discovery. It reaches `ready` after Session Description and
  DAVE authorization. An established loss can send Opcode 7 and receive
  Opcode 9 on a replacement socket for the same identity. Loss before
  Select Protocol can lead to a fresh Identify on the same actor. Loss after
  Select Protocol but before Session Description requires a fresh join.
  `VoiceManager` also replaces owners when credentials change.
  [Reducer](../../Sources/DiscordVoice/VoiceStateMachine.swift) ·
  [Session](../../Sources/DiscordVoice/VoiceSession.swift) ·
  [Manager](../../Sources/DiscordVoice/VoiceManager.swift)

The November review identified the outbound gap. The December review carried
it forward. Discord's guide describes the client payload and lists Voice
Gateway v5 as the minimum. The opcode table lists both directions. Treat
inbound opcode 15 as an opaque event, independent of client request success.
[November review](../Parity/changes/2026-11-21-upstream-review.md) ·
[December review](../Parity/changes/2026-12-06-upstream-review.md) ·
[Media Sink Wants](https://docs.discord.com/developers/topics/voice-connections#media-sink-wants) ·
[Voice opcodes](https://docs.discord.com/developers/topics/opcodes-and-status-codes#voice)

## Acceptance criteria

| ID | Observable requirement and evidence |
| --- | --- |
| DKIT-9-AC1 | A typed request writes text JSON opcode 15 with integer `d.any` and canonical decimal `UInt32` SSRC keys. Both fallback and overrides accept 0 through 100 inclusive. Verify 0, 1, 99, 100 and SSRC boundaries, reject negative and over-100 inputs, and exercise count/serialization limits. Verify inbound opcode 15 reaches the existing raw path with its original body, siblings and sequence. |
| DKIT-9-AC2 | With no call, the session sends zero opcode-15 frames and uses Discord's receive-all default. A caller can send after validated Gateway Ready on that same socket, including during gated UDP discovery or DAVE authorization. Assert wire maps for allow-only, deny-list, receive-none and explicit receive-all, plus a repeated identical call. Each call sends the entire submitted map. The following request omits old overrides that the caller removed, with no reconnect. |
| DKIT-9-AC3 | Reject invalid, too-large, premature, overlapping and closed submissions with an observable failure and zero new opcode-15 frames. Verify pre-admission cancellation, admitted failure/cancellation propagation without a library retry, and a stale completion after loss or stop. A later eligible submission can succeed after the in-flight write unwinds. |
| DKIT-9-AC4 | Reconnecting and waiting for Resumed both reject requests. After accepted Resumed, the same owner permits caller reapplication using the current socket and preserves its separately authorized media lifecycle. The library retains no desired map and emits no automatic replay. A fresh Identify on the same owner or a new manager-owned session begins with zero selection frames. Verify buffered sequence handling and absence of a new Select Protocol on Resume. |
| DKIT-9-AC5 | A supervised caller can use the concrete returned owner through the existing factory/join route. A checked guide example, generated API navigation, updated voice capability inventory and release notes describe the same contract. Compare the candidate API against reviewed baselines and verify existing Voice tests. |

Discord defines zero as suppressing delivery and 100 as requesting delivery.
Values 1 through 99 express video quality preferences. Audio callers use
0 and 100. Each new payload replaces the preceding map. An explicit
receive-none request is `{"any":0}`; explicit receive-all is `{"any":100}`.
An allow-list uses `any: 0` with overrides of 100. A deny-list uses
`any: 100` with overrides of zero.
[Media Sink Wants](https://docs.discord.com/developers/topics/voice-connections#media-sink-wants)

## Ordered phases

### 1. Model and validate the outbound request

**Prerequisite.** Approve the exact plan commit and open `impl/DKIT9` from
that commit. Confirm the base and current toolchain and retain the baseline
receipt.

**Scope.** Add an immutable `Sendable` `VoiceMediaSinkWants` value to
`DiscordVoice`. Use a throwing initializer with explicit `fallback: Int`
and `overrides: [UInt32: Int] = [:]`. Validate each level in `0...100`
and normalize keys by formatting the typed SSRC in decimal. Use a typed
client frame initializer on `VoiceGatewayFrame` with the existing
`JSONLimits` and integer serialization. Use the existing
`VoiceControlFailure.invalidPayload` for invalid preference levels. Bound
entry count before validating all levels using the default JSON node ceiling, then
apply the active frame and node bounds before constructing the JSON map.
Verify the complete encoded envelope against those limits.
The RTP receive-stream capacity applies to authenticated media ownership
separately from the control map.

Own `Sources/DiscordVoice/VoiceMediaSinkWants.swift`, outbound construction
and its source contract in `VoiceGateway.swift`, and focused cases in
`Tests/DiscordVoiceTests/VoiceGatewayTests.swift` and
`VoiceStateMachineTests.swift`. The new typed construction uses numeric
opcode 15 and keeps the public raw-value enum and its `allCases` contract
source-compatible for existing exhaustive switches. The inbound decoder and
reducer continue to hand through opaque opcode-15 frames with their original
sequence. Use SwiftPM's pinned graph and the existing Swift Testing suite.
[Swift guidance](../Languages/swift.md)

**Checks and exit.** Complete AC1 using exact parsed wire snapshots, invalid
levels, a realistic serialized size boundary and raw inbound JSON/reducer
fixtures. Prefer semantic JSON assertions to dictionary iteration order.
Document the levels, keys, errors, size limits and direction in the outbound
value and frame APIs, including helpers and tests. Commit the model and
framing changes after the focused tests and scoped diff pass.

### 2. Wire the supervised session and prove lifecycle behavior

**Prerequisite.** Phase 1 passes. Use the current `VoiceSession<C>` actor
and transport ownership contracts.

**Scope.** Add `VoiceSession.setMediaSinkWants(_:) async throws`. Adopt a
socket-attempt admission marker driven by accepted Ready or Resumed. Set it
after reducer validation and before acting on the corresponding effects.
Invalidate it synchronously when the owner observes loss, terminal
disposal or a fresh Identify, before suspension in cleanup. Reject before
admission while identifying, reconnecting or awaiting Resumed. The marker
remains independent of UDP, Speaking and DAVE media authorization.

Use one outstanding selection write per owner with the existing finite
operation deadline, current socket and transport send ordering. The caller
owns and awaits its call. Supervisor teardown closes the captured transport. Check
cancellation before dispatch and after the awaited write. Release the
reservation on every exit and check attempt identity after suspension. A stale completion fails
the call and cannot affect the successor socket. Reuse existing
`VoiceSessionFailure.unavailable` for unavailable or busy admission,
`VoiceControlFailure.closed` for terminal closure and
`VoiceControlFailure.staleGeneration` for an invalidated in-flight
attempt. Propagate admitted cancellation, serialization or transport
failures. A failed or cancelled call can leave delivery ambiguous after
dispatch. The caller owns any retry or reapplication. Socket loss continues
through the supervisor's existing handling.

Own the new method and its local admission state in `VoiceSession.swift`.
Use the existing `SessionTestSocket`, `SessionTestConnector`,
`SessionTestDatagram`, `SessionTestClock` and barriers in
`VoiceSessionTests.swift`. Park UDP discovery and the selection write
deterministically. Assert exact per-socket opcodes and full maps for AC2–AC4,
including a raw inbound 15 before disconnect with its sequence in the
subsequent Resume. Use the existing manager replacement harness as the
starting point for an offline join fixture with a real concrete owner.
Exercise the public call on the returned owner and verify that replacement
closes the old reference and starts with the default on the new owner.

**Checks and exit.** The focused Voice suite passes. Observe zero automatic
writes at initial join, reconnect, Resume, fresh Identify and credential
replacement. Document admission, deadline, completion, error and
reapplication behavior beside the new API and update the supervised guide
and inventory alongside these changes. Commit the supervised behavior with
its tests and affected guide and parity text.

### 3. Qualify the public contract and hand off for independent review

**Prerequisite.** Phases 1 and 2 are committed with AC1–AC4 verified.

**Scope.** Complete AC5 and record exact candidate evidence under this run.
Update [Voice sessions](../VoiceSessions.md), [DocC sessions and rendezvous](../../Sources/DiscordVoice/DiscordVoice.docc/Guides/SessionsAndRendezvous.md)
and the generated DiscordVoice API references as affected. The example
starts from a supervised join result for a configuration whose factory
returns `VoiceSession<C>`, uses caller-known SSRCs for this session, then
replaces the map and explains reapplication after Resumed. Describe how
to refresh SSRCs when the authenticated stream mapping changes. Check the
existing [VoiceBot example](../../Examples/VoiceBot/README.md),
[Voice application entry point](../../Sources/DiscordKit/DiscordKit.docc/VoiceApplications.md)
and [roadmap](../Roadmap.md) for accuracy. Record the feature in
[Changelog Draft](../Changelog-Draft.md) and exact qualification in
[Verification](../Verification.md).

Update the [voice capability inventory](../Parity/voice-media-capabilities.json)
`voice-control` evidence, and adjust relevant `supervised-session-pipeline`
language to describe the new opt-in command. Preserve the partial status
while Hello version validation, broader interoperability and release/platform
evidence are still pending. Leave historical review observations tied to their
original revisions.

**Checks and exit.** Run the command set below and inspect the exact final
diff, generated API navigation and example compile result. Record failures
and establish whether each reproduces at the approved base. Commit the
documentation and verification evidence and hand off the exact candidate
and base for independent review per the repository workflow. Platform,
live Discord and release qualification require their applicable receipts
and authorization.

## Validation and exit evidence

Run from the root of the named checkout with the locked SwiftPM graph.
Start with the focused Voice regression suite, then run the configured
full Swift checks on the implementation candidate.

```sh
swift test --force-resolved-versions --jobs 4 --filter 'VoiceGatewayTests|VoiceStateMachineTests|VoiceSessionTests|VoiceSessionDAVETests|VoiceManagerTests'
swift build --force-resolved-versions
swift test --force-resolved-versions
swift run --package-path Tools/DiscordKitTools DiscordKitTools parity check --repository .
swift run --package-path Tools/DiscordKitTools DiscordKitTools documentation audit --repository .
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/emit_symbol_graphs.py --jobs 4
python3 Tools/ci/curate_docc.py --check
python3 Tools/ci/build_documentation_site.py --archive-only --skip-symbol-graphs --jobs 4
git diff --check
```

Use `curate_docc.py --write --module DiscordVoice` with the emitted graphs
to regenerate affected reference pages. Inspect rendered navigation to the
request and supervised method, resolve DocC warnings and check file links
and anchors. Compile the new guide snippet against the candidate
`DiscordVoice` module with the existing documentation example tooling
where supported, or a temporary Swift consumer with synthetic inputs.
Run the public API snapshot/check procedure in
[`teamcity_native.py`](../../Tools/ci/teamcity_native.py) and
[release validation](../Release/README.md) against the root candidate
version `0.20.0` and the reviewed versioned baselines. Record additions
and compatibility outcomes. Preserve the reviewed historical baselines.

## Compatibility and operations

The feature is opt-in and uses the existing Swift module, transport,
configuration and negotiated session path. No storage migration is
required. Callers can return to default delivery with a new
`{"any":100}` map or a fresh session. Each session owns its own admission
state and the caller owns desired selection. Discord documents server
message buffering for Resume. Selection persistence is unspecified.
Reapply from current SSRCs after Resumed when selection matters. An
adapter's successful send only confirms local transport completion.
Scripted peers establish client behavior. Live Discord delivery remains
unverified at this gate.
[Resuming voice](https://docs.discord.com/developers/topics/voice-connections#resuming-voice-connection)

## Disk and cache budget

Use one compiler owner with four jobs for the focused check. Start later
build and DocC work serially and lower job counts if measured CPU, memory
or shared activity requires it. Use the approved phase worktree's private
`.build` with SwiftPM's compatible shared repository cache. Before
implementation builds, remeasure aggregate usage, including active
sibling work, and account for compiler and DocC peaks and copies against
the 20 GiB shared ceiling, 16 GiB review threshold and 10 GiB free reserve.
Release owned disposable output at phase handoff after preserving compact
evidence. [Cache and cleanup policy](../Dependencies.md#cache-budgets-and-cleanup)
