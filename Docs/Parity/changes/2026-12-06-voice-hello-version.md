<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-voice-hello-version.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Voice Gateway Hello version validation

The Voice Gateway reports the version used on the socket in Opcode 8 Hello.
The December source review records the written contract and the previously
open validation gap. [December source review](../reviewed-source-refresh-2026-12-06.json) · [Pinned Voice connections guide](https://github.com/discord/discord-api-docs/blob/bb6484953b729f0ce67e80caa5509e9ec25796ae/developers/topics/voice-connections.mdx) · [Discord Voice Gateway versioning](https://docs.discord.com/developers/topics/voice-connections#voice-gateway-versioning)

## Supported behavior

The supervisor requests `v=8` on the initial socket and every replacement.
An explicit `d.v` of 8 confirms v8. Omitting the field proceeds with
unconfirmed v8, including for scripted peers that omit the advertisement.
A present value must be a positive JSON integer in the `UInt16` range,
written without a fraction or exponent. Any other integer in that range
is incompatible with the v8 session.

The reducer rejects malformed or incompatible versions before committing
Hello state or producing Identify or Resume. Direct callers receive
`VoiceControlFailure.invalidPayload` and own closure of the rejected socket
and reducer. A supervised session emits a bounded rejection reason, closes
its owned resources and returns the same failure. The rejected socket sends
no Identify, Resume or heartbeat. Each rejected advertisement ends the
session even if its retry budget allows more attempts.
[Supervised voice sessions](../../VoiceSessions.md#session-supervision-and-secure-composition)

Successful negotiation uses v8 heartbeat nonce acknowledgements and
buffered Resume sequence acknowledgements, including the initial sentinel and
sequence wrap. A successful Resume retains the transport and media counters
and revalidates E2EE readiness before media resumes. Voice Gateway version
confirmation and negotiated DAVE authorization are separate checks.
[Discord heartbeating](https://docs.discord.com/developers/topics/voice-connections#heartbeating) · [Discord buffered resume](https://docs.discord.com/developers/topics/voice-connections#buffered-resume)

## Offline coverage and remaining qualification

The reducer and scripted-session suites cover explicit and omitted versions,
malformed and incompatible advertisements, initial and replacement sockets,
outbound v8 frames and terminal cleanup. The manager and DAVE suites cover
the existing ownership and fail-closed media boundaries. The task run
records execution results for the candidate revision.
[Reducer tests](../../../Tests/DiscordVoiceTests/VoiceStateMachineTests.swift) · [Session tests](../../../Tests/DiscordVoiceTests/VoiceSessionTests.swift) · [Manager tests](../../../Tests/DiscordVoiceTests/VoiceManagerTests.swift) · [DAVE tests](../../../Tests/DiscordDAVETests/VoiceSessionDAVETests.swift) · [DKIT-8 run evidence](../../Tasks/DKIT-8/20261206T142317Z/EVIDENCE.md)

Voice control remains partial. Typed Opcode 15 Media Sink Wants support
and independent review, hosted certification, platform qualification,
full-client interoperability and authorized live Discord acceptance require
their own evidence. [Voice capability inventory](../voice-media-capabilities.json) · [Coverage and qualification](../coverage.md)
