<!-- copyright:begin
File: Docs/Plans/DKIT-8.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-8 · Validate the negotiated Voice Gateway version from Hello

## Identity and approval

| Field | Value |
| --- | --- |
| Issue | [DKIT-8](https://issues.aurum-studios.com/issue/DKIT-8), read at issue revision `2026-12-06 02:04:07` as displayed by YouTrack |
| Run and workspace key | `20261206T142317Z` / `DKIT8` |
| Repository and base | [Aurum-Studios/DiscordKit](https://github.com/Aurum-Studios/DiscordKit), `origin/main` at `9abd9d2ee0aba8458e93eba67465ac93e869c185` |
| Planning ref and relative checkout | `plan/DKIT8` |
| Approval | Pending approval of the verified plan commit in the handoff |
| Dependencies | Existing DiscordVoice/DiscordDAVE implementation, Swift 6 and pinned SwiftPM graph |

[Run state](../Tasks/DKIT-8/20261206T142317Z/STATE.md) · [Evidence](../Tasks/DKIT-8/20261206T142317Z/EVIDENCE.md)

## Callers and baseline

- `VoiceSession` builds one endpoint URL and opens it for every socket generation.
  Its URL builder independently hardcodes 8 despite the existing
  `VoiceGatewayFrame.version` constant. Each attempt expects Opcode 8 and
  consumes it before starting the control, heartbeat and handshake-deadline
  children. [Session supervisor](../../Sources/DiscordVoice/VoiceSession.swift) ·
  [Frame codec](../../Sources/DiscordVoice/VoiceGateway.swift)
- The frame codec preserves the JSON body and exact number lexemes. The public
  reducer `VoiceGatewaySessionState.receive(_:)` feeds both initial Identify
  and reconnect Resume through Opcode 8. It currently validates only the
  positive heartbeat interval and ignores any `v`, including malformed or
  incompatible values. It commits the accepted frame and sequence atomically.
  [Reducer](../../Sources/DiscordVoice/VoiceStateMachine.swift)
- Heartbeat sends `{t, seq_ack}` and waits for the matching nonce in Opcode 6.
  Buffered Resume carries the last received sequence in arrival order, including
  wrap, and uses -1 before the first numbered frame. A successful Resume
  retains the selected mode, negotiated DAVE version and media counters, then
  revalidates E2EE readiness without a second Select Protocol. Existing tests exercise these shapes with omitted Hello
  `v`. [Reducer tests](../../Tests/DiscordVoiceTests/VoiceStateMachineTests.swift) ·
  [Scripted session tests](../../Tests/DiscordVoiceTests/VoiceSessionTests.swift)
- The constraint applies to direct reducer callers as well as supervised sessions.
  The DAVE tests and localhost Voice qualification tool construct Hello without
  `v`. The load timing runner feeds the same shape into initial and replacement
  sockets. `VoiceManager.join` returns the installed session while its owned run
  task observes later terminal failure and clears the matching generation.
  [DAVE adapter tests](../../Tests/DiscordDAVETests/VoiceSessionDAVETests.swift) ·
  [Qualification harness](../../Tools/VoiceSessionQualification/Sources/VoiceSessionQualification/VoiceSessionQualification.swift) ·
  [Load timing runner](../../Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/VoiceLifecycleTimingRunner.swift) ·
  [Manager](../../Sources/DiscordVoice/VoiceManager.swift)

Discord documents Hello `d.v` as the version used on that connection and
defines the buffered acknowledgement fields for v8. This plan retains v8 as
the sole supported version, which the client explicitly requests on every
generation. A missing Hello `v` proceeds as unconfirmed v8 to support
existing peers and fixtures. A present value must be a positive exact JSON
integer representable as `UInt16`. A valid integer other than 8 is an
incompatible advertisement. Null, non-numbers, negatives, zero, overflow,
and fraction or exponent forms fail validation. Hello validation applies
independently on every socket. [Discord voice versioning](https://docs.discord.com/developers/topics/voice-connections#voice-gateway-versioning) ·
[Heartbeating](https://docs.discord.com/developers/topics/voice-connections#heartbeating) ·
[Buffered resume](https://docs.discord.com/developers/topics/voice-connections#buffered-resume)

## Acceptance criteria

| ID | Required outcome | Evidence |
| --- | --- | --- |
| DKIT-8-AC1 | The requested URL version and Hello check use `VoiceGatewayFrame.version`. Both initial and reconnect Hello confirm explicit v8 or accept an absent field under the unconfirmed v8 rule. Each attempt validates its own Hello. | Scripted sockets record `v=8` on both opens. Cover explicit and omitted versions through the reducer and supervisor, including across mixed generations. |
| DKIT-8-AC2 | Reject malformed and mismatched advertisements before changing reducer phase, interval or sequence, and before sending Identify, Resume or heartbeat. Report the cause as a bounded malformed-version or incompatible-version diagnostic and preserve the public `VoiceControlFailure.invalidPayload` result. | Parameterized reducer and wire-level injected-peer cases cover lower/higher versions, present null, strings, booleans, containers, zero, negatives, fraction/exponent forms and overflow. Check unchanged reducer state, zero sends on the rejected socket, and redacted fixed diagnostic categories for both connection paths. |
| DKIT-8-AC3 | Successful v8 and omission-compatible paths retain Identify and its DAVE advertisement, object heartbeat and matching ACK, and buffered Resume with v8 sequence semantics. Resume retains the media pipeline and counters, revalidates E2EE readiness and preserves one-shot Select Protocol. | Check outbound opcodes and fields, sentinel and wrapped acknowledgements, matching nonce behavior, media continuity, and no re-identification or repeated discovery on successful Resume. Keep existing invalid interval, missed ACK and retry coverage. |
| DKIT-8-AC4 | A rejected Hello terminates that supervised session with joined cleanup and no protocol downgrade or further connection attempt. Preserve the existing DAVE gate and manager failure ownership. | First rejection closes the acquired socket without UDP discovery, media readiness or DAVE negotiation. Reconnect rejection after a ready session closes the replacement socket and releases retained UDP, media/cipher and E2EE resources after suspension. Verify no extra opens even with spare retry budget, no pending sleeps, the original cause, and idempotent stop. Run existing DAVE fail-closed and manager lifecycle tests. |
| DKIT-8-AC5 | Voice guides, affected symbol contracts and the capability inventory describe requested v8, explicit confirmation, omission and rejection, with evidence and remaining qualification gaps. | Verify the affected documents and reference navigation, parse and inspect the inventory entry, and record candidate-specific offline coverage and evidence. |

## Ordered implementation phases

### 1. Validate Hello before handshake effects

**Prerequisite.** Approve the exact plan SHA. Open `impl/DKIT8` from that
commit and reconcile the base and pinned toolchain. Run the existing focused
Voice tests, and demonstrate the reported-version regression with the new
targeted assertion against the original behavior before applying the fix.

**Owned scope.** `Sources/DiscordVoice/VoiceStateMachine.swift`,
`VoiceSession.swift`, the existing frame version declaration if its comment
needs clarification, and focused `VoiceStateMachineTests.swift` coverage.
Use one exact version projection in the reducer's shared Opcode 8 path.
Validate it before heartbeat interval/phase changes or creation of the
Identify/Resume effect. Reuse the existing exact integer decoder. Share a
bounded internal rejection reason with the supervisor so it can emit a
fixed diagnostic using the expected version and initial/reconnect context
without duplicating projection or logging peer payloads, credentials or
endpoint data. Keep the public error and existing joined failure path. Do
not add a public version setting, stored confirmation or alternate wire
encoder. If useful, record the observed integer only after bounded validation.

**Documentation.** Update the direct reducer contract in `Docs/Voice.md`,
the connection and retry sections in `Docs/VoiceSessions.md`, and
`Sources/DiscordVoice/DiscordVoice.docc/Guides/SessionsAndRendezvous.md`.
Document affected symbols and private helpers and tests, including direct
caller error/termination guidance and per-socket supervisor behavior.
Reflect the user-visible change in the changelog draft.

**Checks and exit.** Run the focused frame and reducer suites. Show atomic
rejection for initial/reconnect and positive coverage of explicit and omitted
Hello. Candidate sends only after acceptable Hello and derives the request
from the same constant. Check the touched Markdown and symbol contracts.
Commit the behavior and its documentation as a coherent phase. Covers
AC1–AC2 at the reducer boundary.

### 2. Prove supervised wire behavior and cleanup

**Prerequisite.** Phase 1 passes with the public API and DAVE policy intact.

**Owned scope.** Extend `Tests/DiscordVoiceTests/VoiceSessionTests.swift`
using the scripted socket/UDP transports, recording logger, controllable
E2EE owner and manual clock. Cover initial and resumed v8 flows, omission in
both roles, malformed and incompatible Hello on both paths, sequence
continuity, DAVE gating and causal cleanup. Keep the budget open for one
further attempt in the rejected-reconnect case to demonstrate immediate
termination. Use readiness and transport barriers to check cancellation
and cleanup without timing sleeps. Exercise existing manager and DAVE
suites and change their fixtures only if coverage needs it.

**Documentation.** Update the `voice-control` row in
`Docs/Parity/voice-media-capabilities.json` with the checked behavior, source
paths and deterministic test evidence. Keep its partial status for Opcode
15 and existing interoperability/platform gates. Add the dated change entry
required by the [parity ledger](../Parity/README.md#validation-and-updates)
without replacing the November or December review records. Record the
verification summary and check outcomes in `Docs/Verification.md` and the
run evidence.

**Checks and exit.** Run
`swift test --force-resolved-versions --filter 'VoiceGatewayTests|VoiceStateMachineTests|VoiceSessionTests|VoiceManagerTests|VoiceSessionDAVETests|DAVEProtocolSessionTests'`.
Require observable outbound frames and cleanup for AC1–AC4, and verify
that the inventory wording matches those results. Parse the inventory
directly with `python3 -m json.tool Docs/Parity/voice-media-capabilities.json`.
Commit the supervised coverage and tested evidence.

### 3. Validate and seal the candidate

**Prerequisite.** The phase commits cover AC1–AC5 and the working candidate
has no unresolved affected behavior or documentation failures.

**Owned scope and documentation.** Record exact source and final candidate
revisions, toolchain, results, limitations and any inherited failures in
the run. Refresh the verification summary as needed. Resolve documentation
diagnostics and inspect rendered Voice guide and symbol links. Leave a
clean candidate ready for independent review on the approved lineage.

**Checks and exit.** Use the seven commands in
[`.air/project.json`](../../.air/project.json), including the pinned SwiftPM
build and full suite, Python CI, browser tests, DocC examples and strict
archive, and offline Knowledge Base verification. Run the
[`DiscordKitTools` inventory, generation and parity checks](../Parity/README.md#validation-and-updates)
at the current UTC date. Confirm unchanged public declarations and inspect
the affected compiled API comparison if any declaration differs. Run
`python3 Scripts/sync_copyright.py` and `git diff --check`. Record distinct
passes, skips and baseline failures. Reconcile the complete acceptance map,
commit owned evidence, and hand off the exact candidate and base for review.
Hosted certification and live acceptance require their own evidence.

## Compatibility and resources

The present-version validation deliberately stops sessions that previously
sent v8 control traffic to a peer reporting another protocol. Accepting an
omitted field keeps historical fixtures and gateways that omit only the
advertisement working under the explicitly requested v8 wire shape.
Voice Gateway `v` is independent of DAVE's version negotiation. The existing
requirement for media authorization and authenticated reauthorization after
Resume applies. This plan needs no public API change, dependency upgrade,
persistent migration or runtime deployment. It leaves Opcode 15 and
pre-v8 Voice support outside DKIT-8. A source revert is sufficient rollback
before release if validation reveals a regression.

Planning observed Apple Swift 6.4.2 and about 315 GiB free on the host
volume, with concurrent Swift activity. It allocated only the isolated Git
checkout and read-only research. Implementation must measure actual
aggregate cache/build/scratch use and forecast the additional peak before
admitting a build. Use the 20 GiB aggregate ceiling and 10 GiB free reserve
from the [cache policy](../Dependencies.md#cache-budgets-and-cleanup), with
review at 16 GiB. Use one owned mutable SwiftPM build root, compatible shared
dependency caches, and bounded jobs. Serialize heavy SwiftPM and DocC
work against competing users if needed, and record peak estimates and
dispositions in the run before allocating. Release owned temporary outputs
after verification. Live Discord, device and release qualification remain
separate from the offline gate.
