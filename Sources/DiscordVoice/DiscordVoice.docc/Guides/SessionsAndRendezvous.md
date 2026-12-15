[//]: # "File: Sources/DiscordVoice/DiscordVoice.docc/Guides/SessionsAndRendezvous.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Joining and supervising voice sessions

Bind main-Gateway rendezvous, exact connection identity and cleanup to explicit owners.

## Overview

### Supply the account's main-Gateway authority

``VoiceManager`` owns finite per-guild session slots. Inject the authenticated account ID, shared monotonic clock, one main-Gateway command sender and an inert session factory. The sender maps ``VoiceManagerCommand`` to the correct owned shard's voice-state update and shared rate admission. Guild permissions and the voice-state intent remain application responsibilities.

```swift
import DiscordCore
import DiscordVoice

/// Creates an inert account-scoped voice owner with application-supplied control and session factories.
func makeVoiceManager(
    userID: UserID,
    sendCommand: @escaping VoiceManager<ContinuousClock>.SendCommand,
    makeSession: @escaping VoiceManager<ContinuousClock>.MakeSession
) throws -> VoiceManager<ContinuousClock> {
    try VoiceManager(
        userID: userID,
        clock: ContinuousClock(),
        maximumGuilds: 32,
        sendCommand: sendCommand,
        makeSession: makeSession
    )
}
```

The factory must return a fresh inert session for every credential replacement. It must cooperate with cancellation, avoid logging credentials and never reuse a transport key/counter or stale E2EE backend for a new ``VoiceConnectionIdentity``.

### Route both event halves with a generation fence

Call `join` or `move` in an owned task while forwarding typed main-Gateway voice state/server updates. Either event order works. Capture `generation(guildID:)` before routing and retain that fence across delivery. Normally serialize this event routing.

Discord supplies no request nonce for this rendezvous. An arbitrarily delayed upstream event cannot be proven to answer a particular local request just by its arrival time. The local generation prevents stale application delivery from silently crossing ownership, but does not invent a remote correlation guarantee.

Changed session IDs, tokens, endpoints, null endpoints, self leave or unsolicited moves suspend/dispose old ownership. Fresh matching halves are required. Even an unchanged endpoint can belong to a new exact identity. Pending joins, closing slots and automatic replacement operations count toward finite aggregate limits; overload fails rather than retaining unbounded guild history.

The returned managed session is running under the manager's task, not necessarily network/E2EE ready. Do not call `run()` on it yourself. `leave` closes local ownership and sends an explicit leave. `stop` cancels and joins all owned work and prevents new joins.

A managed run that finishes on its own reserves the guild's shared close before
returning from its task. The close joins its physical cleanup, sends at most one
main-Gateway leave and releases admission even if that command fails. An explicit
``VoiceManager/leave(guildID:)`` caller observes the shared sender failure; a
terminal run reports the failure through a bounded diagnostic. A stale run cannot
close a newer credential generation.

### Construct one supervised connection

``VoiceSession`` takes fresh ``VoiceConnectionCredentials``, a TLS WebSocket adapter, an owned UDP factory, real E2EE readiness, finite configuration and a monotonic clock. Initialization opens no socket or device. A direct caller owns and awaits `run()`; terminal return means acquired network/media/E2EE resources have closed. `stop()` is idempotent and unblocks owned work.

The supervisor validates the endpoint and requests ``VoiceGatewayFrame/version``
(`v=8`) on each socket. ``VoiceGatewaySessionState/receive(_:)`` validates Opcode
8 Hello before the handshake advances. An explicit integer `d.v` value of 8
confirms v8. Omission proceeds with unconfirmed v8. A present `d.v` must be
a positive JSON integer in the `UInt16` range, written without a fraction or
exponent. A present `null` or any value outside that contract is malformed.
An integer in range other than 8 is incompatible.

A malformed or incompatible version ends the session before that socket sends
Identify, Resume or a heartbeat. A standalone ``VoiceSession/run()`` throws
``VoiceControlFailure/invalidPayload`` after cleanup. For managed sessions,
the manager observes a later failure in its owned run task. DAVE readiness
separately gates media, including after Resume. The supervisor checks a
backend-authorized reducer without publishing it, confirms the current
Speaking intent on the exact socket, applies receive and send gates, and only
then reports `.ready` or exposes ``VoiceSession/mediaPipeline()``. A held or
failed first Speaking write cannot admit playback. Media revocation advances
an authorization epoch so delayed old writes cannot reopen retained pipelines.
For a pipeline returned by the session, the public standalone gate setters have
no effect; use the owning session's Speaking API for outbound intent.
An injected backend marks only temporarily unavailable epochs with
``VoiceAuthorizationFailure/isPending``. Unclassified failures and cancellation
terminate the session. The one joined authorization deadline covers initial
negotiation and each later uninterrupted renewal, even without playback;
heartbeat ACKs and repeated pending results never extend it. An obsolete
deadline cannot close a newly authorized or replaced owner.

After accepting Hello, the supervisor schedules heartbeats using its interval,
discovers UDP only from the negotiated peer and installs the accepted RTP-size
transport key. Handshake, control writes and reconnect policy have finite
bounds. Heartbeat and control tasks run independently of application PCM handling.
One Voice Gateway socket reader admits at most 32 active/pending controls and
four complete-frame byte budgets to a joined FIFO worker. Valid heartbeat ACKs
clear debt while UDP setup waits, but `seq_ack` follows only the contiguous
applied arrival prefix, including sequence wrap. Queue overflow ends the
attempt with ``VoiceControlFailure/controlQueueCapacityExceeded``. A retry
before Select Protocol closes partial UDP and starts fresh Identify after the
old reader and worker join; a selected but incomplete handshake still needs
fresh main-Gateway credentials. True Resume retains its UDP and media owners.

Resumable socket replacement preserves the exact transport nonce authority and reauthorizes E2EE before media resumes. Authentication/session-invalidating/terminal closures require fresh main-Gateway credentials. A retry budget does not become an unbounded reconnect storm, and ambiguous main-Gateway mutations are not replayed.

``VoiceSession/play(_:)`` pauses PCM source consumption while a resumable socket loss or authenticated key transition revokes media. The wait uses the finite session handshake budget and remains cancellation-aware. If revocation invalidates a frame already waiting for its send slot, playback discards that consumed frame and resumes with the next source frame after actual authorization. The retained pipeline resets pacing while preserving nonce and RTP authorities; no frame is replayed. Source, format, cryptographic and transport failures, and any partial termination-silence failure, still close the session.

The encoded pipeline starts with explicit Speaking on intent. ``VoiceSession/setSpeaking(_:)``
off closes outbound admission while leaving receive available. Off intent persists
through membership renewal and Resume; only a new explicit on or intentional
play starts a later talkspurt. A play call before readiness returns `unavailable`
without closing a healthy session. A second admitted play call returns
`concurrentPlayback`. Off accepted during an in-flight on write closes the gate
immediately; the same writer confirms the off command after on completes.
Normal finite playback sends five protected termination
silence frames before signaling off.

DiscordDAVE's adapter implements ``VoiceSessionE2EE`` from a separate product. Share its monotonic-seconds closure with the supervisor and supply the trusted external sender, authenticated group ID and shared signing identity. See the [secure session composition guide](https://github.com/Aurum-Studios/DiscordKit/blob/main/Docs/VoiceSessions.md) for the complete boundary.

### Select which streams to receive

Pass the value returned by `VoiceManager.join` or `move` when your factory
returns a `VoiceSession<ContinuousClock>`. On initial negotiation, the
session snapshot enters `.awaitingProtocolSelection` after Voice Gateway
Ready. On that socket, call ``VoiceSession/setMediaSinkWants(_:)`` during
UDP discovery or DAVE media authorization if you already have current SSRCs.
Waiting for `.ready` also waits for media authorization. Handle `unavailable`
if the socket retires after you observe the phase.

Incoming Voice Gateway Speaking controls supply remote user and SSRC
bindings. In the session factory, wrap the real ``VoiceSessionE2EE`` backend
and forward its calls. Update the current owner's caller-owned stream table
after each successful `bindSSRC(_:userID:)` for a remote user. Drop entries
on `removeParticipant(_:)` and clear them on `close()`. Give each replacement
owner its own table and ignore late completions from closed owners.
[Discord Speaking payloads](https://docs.discord.com/developers/topics/voice-connections#speaking)

This example takes two SSRCs from that current table. It requests only
the first stream, then replaces the map to request only the second. The
manager owns the run task throughout.

```swift
import DiscordVoice

/// Requests one remote stream, then replaces the map to request another in the managed session.
/// - Parameters:
///   - managed: Owner returned by the manager. Call after initial Ready or accepted Resumed.
///   - firstSSRC: Current SSRC of the first requested stream.
///   - secondSSRC: Current SSRC of the replacement stream.
/// - Throws: `VoiceSessionFailure.unavailable` if the owner type or socket admission is
///   unavailable. Selection validation and write errors propagate to the caller.
func replaceReceivedStream(
    in managed: any VoiceManagedSession,
    firstSSRC: UInt32,
    secondSSRC: UInt32
) async throws {
    guard let session = managed as? VoiceSession<ContinuousClock> else {
        throw VoiceSessionFailure.unavailable
    }

    let initial = try VoiceMediaSinkWants(fallback: 0, overrides: [firstSSRC: 100])
    try await session.setMediaSinkWants(initial)

    let replacement = try VoiceMediaSinkWants(fallback: 0, overrides: [secondSSRC: 100])
    try await session.setMediaSinkWants(replacement)
}
```

``VoiceMediaSinkWants`` uses 0 to suppress delivery and 100 to request
delivery. The fallback applies to omitted streams. An empty override map with
fallback 0 requests no streams. An empty map with fallback 100 requests all
streams. Discord sends every stream by default until a call changes the
selection. Each successful call completes one local control write.

Cancellation or deadline expiry during an admitted write can close the
shared socket in the Foundation or NIO adapter. A failed dispatched write
may already have changed the server's selection. If the socket closes,
wait for accepted Resumed on a resumed socket or Ready on a fresh handshake.
If the owner terminates, join again with fresh credentials and wait for
Ready on the new owner. Rebuild and reapply the full map from the current
SSRC table. Reapplication is caller-driven. [Voice Gateway Media Sink Wants](https://docs.discord.com/developers/topics/voice-connections#media-sink-wants)

When injected directly, the built-in DAVE adapter checks the full outbound
Commit/Welcome against the smaller of ``VoiceSessionConfiguration/maximumFrameBytes``
and one MiB before it publishes a proposal batch. If the output exceeds that
limit, the adapter emits no command and preserves the live epoch and tentative
commit. The supervisor can restore readiness from the retained epoch. Custom
backends continue to process controls through ``VoiceSessionE2EE``.

### Verify supervision without credentials

Use injected transports and clocks to test both event orders, null endpoint, replacement, stale generation, deadlines, ACK debt, resume, canceled factory, early E2EE controls and repeated cleanup. Scripted sockets cover explicit and omitted Hello versions, rejection before handshake traffic, redacted diagnostics and cleanup on both generations. Live Discord, physical route changes, independent crypto review and platform or device qualification require their own evidence.
