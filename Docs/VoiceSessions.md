<!--
File: Docs/VoiceSessions.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Supervised voice sessions

The original supervisor was implemented and verified offline on **2026-10-18**.
`DiscordVoice` provides bounded per-guild
network/media ownership; `DiscordDAVE` supplies the independently selected actual
E2EE adapter. Voice Gateway **v8**, DAVE **v1** and MLS **1.0/ciphersuite 2** are
explicit. Current official source fingerprints are in
[the source record](Parity/voice-sessions-current-sources.json).

## Construction and account ownership

`VoiceManager<C>` starts no work during construction. Inject one shared
main-Gateway command authority and an inert session factory. The sender maps
`VoiceManagerCommand` to `GatewayCommand.updateVoiceState` and the correct owned
shard's `send` API; the manager does not import Gateway, Client or the umbrella.
`GUILD_VOICE_STATES`, current account identity and guild/channel permissions remain
application responsibilities. Rate admission belongs to the shared main-Gateway
owner. No ambiguous control mutation is replayed automatically.

Call `join` or `move` from a task while routing typed `VOICE_STATE_UPDATE` and
`VOICE_SERVER_UPDATE` dispatches. Both event orders work. Capture
`generation(guildID:)` before routing and retain the fence across that delivery.
Discord does not include a request nonce, so arbitrarily delayed upstream events
cannot be authenticated as responses to a particular local request. Return means
the fresh session is owned and running; check its readiness separately before
using media. `leave` closes local ownership and sends one explicit leave command.
`stop` cancels and joins all owned runtime tasks and prevents further joins.
If a managed run ends without an explicit leave, its exact credential owner
reserves one close. That close joins physical cleanup, attempts one main-Gateway
leave and releases the guild slot even when the sender fails. A caller's explicit
`leave` still awaits its sender result and reports a failure to that caller.
Old run completions cannot remove a newer credential generation.

Every changed session ID, token, endpoint, null endpoint, self leave or unsolicited
move suspends/disposes the old owner. Fresh matching event halves are required.
A replacement gets a unique full `VoiceConnectionIdentity`, even when Discord
repeats an endpoint. Never reuse a transport key/counter owner or old DAVE backend
across a new identity. The bounded aggregate guild count includes pending joins
and closing slots; failures retain no historical per-guild metadata. Automatic
replacement retains at most four teardown/factory operations per guild. Excess
overlapping replacements close the slot and report capacity failure. Serialize
normal main-Gateway event routing; stop/leave can interrupt pending replacement.

## Session supervision and secure composition

Construct `VoiceSession<C>` with fresh credentials, a TLS WebSocket adapter, an
owned UDP factory, a monotonic clock, finite policy and an actual
`VoiceSessionE2EE` owner. The existing `NIODatagramTransport.bind` is suitable;
portable consumers may inject another conforming bounded transport. HTTP, Client,
Cache and concrete adapters remain independently adoptable. Constructors open no
sockets or devices. A standalone caller owns and awaits `run`; the manager owns
that task when it creates the session.

The supervisor validates the endpoint authority and requests
`VoiceGatewayFrame.version` (`v=8`) on every socket. Opcode 8 Hello confirms v8
when its `d.v` is 8. If the peer omits the field, the session proceeds with
unconfirmed v8 and sends v8 control frames. A present version must be a
positive JSON integer in the `UInt16` range, written without a fraction or
exponent. A present `null` is malformed. A valid integer other than 8 is
incompatible. Validation happens independently on the initial socket and each
replacement socket. [Discord Voice Gateway versioning](https://docs.discord.com/developers/topics/voice-connections#voice-gateway-versioning)

After accepting Hello, the supervisor schedules heartbeats using its interval,
discovers the external UDP address only from the negotiated peer and installs
the selected RTP-size AEAD key. Initial and resume negotiation and each control
write have finite deadlines. ACK debt, resume sequence acknowledgements and
protocol closure have independent ownership.
After Hello, one socket reader admits controls to a FIFO effect worker. The
active frame and pending controls together are limited to 32 entries and four
times `maximumFrameBytes` in complete wire bytes; overflow throws
`VoiceControlFailure.controlQueueCapacityExceeded` and closes the attempt.
The reader validates heartbeat ACKs while the worker awaits UDP discovery or
backend effects. An ACK clears heartbeat debt immediately, but its sequence
cannot advance `seq_ack` past any earlier unapplied frame. Applied sequences
follow wire order through `UInt16` wrap rather than numeric maximum.
On a retry before Select Protocol, the supervisor joins the old reader and
worker, closes partial UDP discovery, releases early controls and attempted
source bindings, then sends a fresh Identify. An expired or late ACK cannot
revive that old attempt. A genuine Resume retains the established UDP reader,
transport cipher, media pipeline and packet histories.
Resumable socket replacement preserves transport/DAVE nonce authorities and
reauthorizes actual E2EE before enabling media. The selected protocol is retained;
Select Protocol is sent only once. Socket loss after selection but before Session
Description fails with `rejoinRequired` instead of selecting again. Rejoin through
the main Gateway with fresh credentials. Close code 4006 also requires this fresh
[Connecting to Voice flow](https://docs.discord.com/developers/topics/voice-connections#connecting-to-voice).
Session-invalidating/authentication/
terminal peer codes fail closed and require fresh main-Gateway credentials.
The finite retry budget never silently becomes an unbounded reconnect storm.
A protocol or handshake deadline remains the first causal failure when cancelling
sibling receives exposes a later local close status. Only actual socket-loss
results use peer status to replace their generic loss category; a terminal numeric
code never permits a retry. See [DAVE ownership](DAVE.md) for signaling and media boundaries.

DAVE imports Voice; Voice imports no DAVE or MLS. `DAVEVoiceSession` implements the
injected protocol using `DAVEProtocolSession`. Supply the trusted external sender,
a P-256 signing key shared across related sessions, authenticated call/group ID
and a single monotonic-seconds closure shared with the supervisor. SSRC bindings
come from authenticated Ready/Speaking controls; RTP cannot create membership.
The adapter serializes bounded concurrent media and prioritizes queued controls,
reserving control admission capacity. No crypto overlap flag is bypassed.

When you inject `DAVEVoiceSession` directly, it checks the complete outbound
Commit/Welcome against the smaller of `VoiceSessionConfiguration.maximumFrameBytes`
and one MiB before publishing the proposal queue or tentative commit. If a
valid incoming batch would produce an oversized result, the adapter returns
no command. The earlier queue, candidate and live epoch remain available, so
the supervisor can restore media readiness. Custom backends still receive
controls through `VoiceSessionE2EE` and own their own state and output bounds.
[DAVE proposal behavior](DAVE.md#session-admission-and-signaling)

Early authenticated DAVE controls are retained in order under both count and
aggregate byte bounds until Session Description starts DAVE. Membership changes
revoke media until actual epoch/membership state reauthorizes it. Readiness merges
only the authorized phase, preserving heartbeat/sequence state changed during
cross-actor suspension. Old media references remain revocation-gated; late async
results cannot recreate removed sources or restore closed state.
The supervisor validates a backend-authorized reducer without publishing it,
confirms the required Speaking command on the exact socket, applies the current
receive and outbound gates, then publishes `.ready`. The authorization epoch
changes on revocation; delayed writes and gate updates from an older epoch cannot
reopen a retained pipeline. A pipeline returned by `VoiceSession` is session-managed:
its public standalone `setAuthorized` and `setSendingAllowed` calls have no effect,
including on retained references. Change Speaking through the owning session.
A held or failed initial Speaking write therefore
leaves `mediaPipeline()` unavailable. Heartbeats and server sequence continue
to advance while the Speaking write is pending.

`VoiceSessionE2EE.authorizeGateway(_:)` may report a temporary absence of a
usable epoch by throwing a `VoiceAuthorizationFailure` whose `isPending` is true.
Only that result leaves the session suspended for later authenticated controls.
Cancellation, closure, unknown errors and classified terminal errors propagate
through `run()` after joined cleanup. Custom backends must adopt this explicit
classification for recoverable authorization waits; an unclassified error is
terminal. The built-in DAVE adapter classifies only `mediaUnavailable` as pending.
An authenticated local self-disconnect closes DAVE and makes later authorization
terminal even if the Voice socket continues to acknowledge heartbeats.

The supervisor starts one `handshakeTimeout` deadline after Hello for initial
or Resume negotiation. Successful readiness joins that sleeper. Any later
continuous period without authorization gets a fresh deadline when media is
revoked, including when there is no playback caller. Repeated pending responses
and heartbeat ACKs never extend it. Success, Stop and socket replacement cancel
and join the current sleeper; an obsolete timeout cannot close a newer epoch.
Expiry gates receive and send before `run()` reports the deadline. A playback
caller retains its own bounded source wait, but no playback is needed to enforce
the session deadline.

### Diagnose a rejected Hello

A malformed or incompatible version ends the session before the affected
socket sends Identify, Resume or a heartbeat. A standalone `run()` throws
`VoiceControlFailure.invalidPayload` after releasing owned resources.
A managed `join()` returns when ownership is installed. A subsequent Hello
rejection is recorded in the manager's aggregate `snapshot().failedSessionCount`,
and the manager retires the affected session if its generation is still current.

Look for `voice.session.hello.version_rejected` in `dk.event`. The event carries
`dk.reason` as `malformed_version` or `incompatible_version`,
`dk.expected_version` as 8, and `dk.connection` as `initial` or `reconnect`.
These fields omit credentials and raw peer data. Check that the session
connects to the intended v8-capable endpoint. Once the endpoint and version
are compatible, obtain fresh credentials through a main-Gateway voice join.
The rejected session ends even when its reconnect budget has room.

## Selecting received streams

Call `setMediaSinkWants(_:)` on the concrete `VoiceSession`. With a
`VoiceManager`, use the session returned by `join` or `move` when its
factory supplies that concrete owner. The manager runs the session. Its
return precedes some connection negotiation, so wait for a valid Voice
Gateway Ready before submitting a selection. On initial negotiation,
`snapshot().phase` enters `.awaitingProtocolSelection` as soon as Ready is
accepted. A caller with current SSRCs can submit the map during UDP
discovery or DAVE authorization. Waiting for `.ready` also waits for media
authorization. A snapshot reports the phase at the time it was taken.
Handle `unavailable` if the socket retires before the write starts. [Voice Gateway Media Sink Wants](https://docs.discord.com/developers/topics/voice-connections#media-sink-wants)

`VoiceMediaSinkWants(fallback:overrides:)` validates integer levels
from 0 through 100. The fallback applies to every SSRC absent from the
map. For audio, use 0 to suppress and 100 to request delivery. Levels 1
through 99 express video quality preferences. Each call replaces the
entire map on the current socket. With no request Discord sends every
stream by default.

| Receive selection | Fallback | Overrides |
| --- | --- | --- |
| Only selected streams | 0 | Set each selected SSRC to 100 |
| All streams except selected ones | 100 | Set each excluded SSRC to 0 |
| No streams | 0 | Empty |
| All streams | 100 | Empty |

For per-user selection, keep a caller-owned `UserID` to `UInt32` SSRC
table scoped to the current `VoiceConnectionIdentity`. Incoming Voice
Gateway Speaking controls supply the remote user and SSRC. In the session
factory, wrap the real `VoiceSessionE2EE` backend and forward every call.
After a successful `bindSSRC(_:userID:)`, replace the remote user's entry.
Exclude the local account's Ready binding. Drop departed users when
forwarding `removeParticipant(_:)` and clear the table when closing the
wrapper. Guard updates after suspension so late completions cannot restore
a closed owner's entries. Give each replacement owner an empty table.
Build the full selection from the current entries whenever you submit it.
`snapshot().mappedSources` provides a count. [Discord Speaking payloads](https://docs.discord.com/developers/topics/voice-connections#speaking)

The session permits one outstanding selection write and applies
`operationTimeout` and the configured control frame limit. A call made
before Ready, while reconnecting or awaiting Resumed, or during another
selection write throws `VoiceSessionFailure.unavailable`. A closed
session throws `VoiceControlFailure.closed`. A write that completes on
an invalidated socket can throw `VoiceControlFailure.staleGeneration`.
Invalid levels, oversized frames, cancellation, and transport failures
surface to the caller. If a write fails after dispatch, Discord may have
already applied the map. A successful return confirms local transport
completion. Incoming Opcode 15 is opaque and conveys no typed
acknowledgement.

Cancellation or deadline expiry during an admitted write can close the
shared Voice Gateway socket when using the Foundation or NIO adapter. If
the socket closes, wait for accepted Resumed on a resumed socket or Ready
on a fresh handshake before reapplying the full map. If the session
terminates, join again with fresh credentials and wait for Ready on the
new owner. Rebuild the map from the current owner's SSRCs before sending.
Discord's documented Resume behavior leaves selection persistence
unspecified. Reapplication is caller-driven, and a new session uses the
receive-all default until its caller sets a selection.

## Sending, receiving and recording

`mediaPipeline()` returns the owned pipeline only while the session is ready.
Before enabling outgoing media the supervisor publishes Speaking with the local
SSRC. Encoded-pipeline clients begin with explicit on intent. A successful
`setSpeaking(false)` immediately gates sending independently of receive/playout;
the off intent survives membership changes and Resume. During a pending renewal,
off records the intent and the supervisor confirms any necessary off command
before republishing readiness. If an on write is already in flight, off returns
after closing the gate; the sole writer sends the off command after that on
write completes. Only a later explicit on or a new intentional
`play` starts another talkspurt. A premature `play` returns `unavailable` without
closing a healthy session; a second admitted playback returns `concurrentPlayback`.
`play` consumes a cancellation-aware PCM
AsyncSequence with a Sendable iterator, matching the owned encoder's frame size
and 48-kHz format. `PCMFrameStream` provides bounded source/sink composition.
Completion sends five securely transformed 20ms Opus silence frames before
clearing Speaking. Resumable socket loss or an authenticated key transition pauses
source consumption until media is actually reauthorized, within the finite session
handshake budget. A frame invalidated while waiting to send is discarded; playback
continues with the next source frame without replay. The retained pipeline resets
its pacing origin while preserving nonce and RTP authorities. Cancellation, stalled
reauthorization, source/device disappearance, format/cryptographic/transport failure,
or any partial termination-silence failure closes the session.
Stop/disconnect cancels and awaits the one owned playback task, releasing a parked
cooperative PCM source. The injected source must cooperate with cancellation; no library can forcibly
interrupt arbitrary user code.

`VoiceMediaPipeline.sendOpus` accepts complete ordinary Opus packets and paces their
parsed durations. PCM sends use the owned encoder. First/restarted talkspurts
anchor pacing to the current monotonic instant; lateness of a full packet period
reanchors the next slot, preventing an arbitrary burst after idle or reconnect.
Both paths perform
encode/validate -> DAVE complete-frame transform -> RTP packetization -> transport
AEAD -> one UDP send. Failed/ambiguous sends consume reservations and are not
replayed. RTP sequence/timestamps wrap normally; cryptographic counters never reset
at wrap. Zero-DAVE/transport-only fallback is forbidden.

Receive performs the inverse authenticated path. Register only authenticated
sources; each has independent bounded jitter/decoder history. Unknown sources,
wrong peer/type, malformed packets, duplicate/replayed frames and failed tags yield
no plaintext delivery. A session counts rejected datagrams without logging media.
Caller-paced `playout` returns authenticated encoded Opus for recording plus PCM,
or explicit PLC for a missing slot. Optional `PCMSink` playback/recording sinks are
bounded caller-owned consumers. Their suspension never blocks heartbeats.
Encoded storage and stream counts have aggregate caps; per-stream buffers have
independent count/byte caps. Caller-owned source/sink queues remain separately
budgeted. No consent, retention, file format or recording storage policy is inferred.

During empty-buffer PLC, playout advances media time while retaining the next RTP
sequence. Authenticated returning packets remain within a bounded sequence span
and the existing byte budgets; playout resumes at the earliest buffered sequence
when its timestamp is due. This preserves reversed arrival batches, long loss
gaps and DTX without playing future media early. Byte accounting includes the
complete validated plaintext RTP header, CSRCs, extensions, payload and padding
without serializing packets solely to count bytes. [Phase 9](Tasks/performance-improvements/PHASE-9.md)
records the regressions, local measurements and remaining qualification gates.

## Validation and remaining gates

[Deterministic tests](../Tests/DiscordVoiceTests/VoiceSessionTests.swift) exercise
handshake/discovery, both main-event orders, replacement, deadlines, heartbeat debt,
resume sequence wrap, peer-close policy, early DAVE, membership, cancellation,
injected source disappearance and repeated cleanup. Scripted peers cover
explicit and omitted v8 Hello on both socket generations, rejected versions,
redacted diagnostics and terminal cleanup. [DKIT-8 test evidence](Tasks/DKIT-8/20261206T142317Z/EVIDENCE.md#acceptance-coverage)
Scripted WebSockets also exercise Media Sink Wants frame maps, replacement,
write failures and the selection lifecycle across Ready, Resume and fresh
Identify.

Real MLS/DAVE adapter tests
exercise complete PCM/Opus/RTP/AEAD duplex, replay/tamper and bounded admission.
[The qualification harness](../Tools/VoiceSessionQualification/README.md) performs
actual localhost UDP with synthetic PCM and a two-member owned MLS/DAVE exchange.
[The validation record](Parity/voice-sessions-validation.json) states results and limits.

The final release measurement on the published Mac15,10 reference host completed
600 measured seconds after a separate two-second warmup: 60,000 packets sent and
received, 57,600,000 decoded sample frames, no concealed packets, empty final
jitter buffers and all reported owners closed. Two-direction tick p99 was
18.473ms against a 20ms frame period, with three ticks above 20ms and no late
main-loop schedule slots. Tick wall time includes pipeline pacing suspension and
UDP latency; it is not pure codec/crypto CPU cost. Actual RSS rose from 15,319,040
to 20,021,248 bytes after warmup, so **zero resource growth was not demonstrated**.
The raw [final report](Parity/voice-sessions-local-duplex.json) and
[hardware/source provenance](Parity/voice-sessions-local-duplex-environment.json) retain
these observations. The measurements do not establish full hardware, live-service or production
qualification.

An authorized Discord smoke is still required: use an application-owned bot/shard,
a permitted test guild/channel and a consenting peer; inject verified participant
keys/external sender, run join/move/replacement/leave, bidirectional audio, participant
change and reconnect, and retain sanitized results. No credentials or trusted
peer material are available here, so this is explicitly **not run**. Standalone
local peers cannot substitute for the service. Independent cryptographic review,
complete-client interoperability, actual device hot-unplug during a Discord call,
minimum-OS/mobile/Windows/Android and production qualification remain open. Native
Apple permission/routing/duplex evidence remains in [Voice.md](Voice.md); this
release does not convert injected source failures into device qualification.

The current [official Voice guide](https://docs.discord.com/developers/topics/voice-connections),
[opcode/close table](https://docs.discord.com/developers/topics/opcodes-and-status-codes#voice)
and [DAVE whitepaper](https://daveprotocol.com/) were rechecked on **2026-10-18**.
Grouped upstream introduction/announcement dates remain unknown. DAVE's eligible
voice enforcement date **2026-03-01** is distinct from local support introduction.
