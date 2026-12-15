[//]: # "File: Sources/DiscordDAVE/DiscordDAVE.docc/Guides/SignalingAndTransitions.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Coordinating authenticated DAVE transitions

Keep Voice control identity, MLS candidate selection and media readiness in one owner.

## Overview

### Bind to an exact authenticated session

``DAVEProtocolSession`` requires the full Voice connection identity, authenticated call/group ID, trusted external sender and shared P-256 signing identity. Membership controls come from the authenticated Voice socket. Untrusted media, a key package or an arbitrary endpoint cannot introduce participants.

Related sessions share the signing identity when continuity is required. Recovery replaces HPKE/init material rather than silently creating a different signing identity. Group IDs are exact authenticated bytes, ordinarily an eight-byte big-endian snowflake, not a display name.

The constructor starts no transport or timers. `start(protocolVersion:)` accepts version one and emits ordered key-package commands. Version zero or unsupported negotiation does not enable a plaintext fallback.

### Follow delivery selection and execution

The owner decodes authenticated DAVE controls, updates expected membership and exchanges bounded MLS proposals, Commit candidates and Welcome messages. The MLS group retains up to 16 local candidates for the current epoch and evicts the oldest when a successful prepare exceeds that limit. The delivery service may select an earlier Commit when its exact authenticated bytes are retained and its references match the current unrevoked proposal set. Deliver the Welcome paired with the selected Commit.

``DAVEProtocolSession`` validates the selected local or remote Commit, or joins its paired Welcome. For a nonzero transition, the session sends Ready (opcode 23) and switches sending epochs on Execute (opcode 22). An established sender continues using its active epoch while Execute is pending. Transition zero activates immediately without Ready.

A change to trusted membership clears retained MLS candidates. Receive admission checks that updated membership immediately, including for an older epoch. An invalid Commit or Welcome produces an invalid-selection notification followed by a fresh KeyPackage. Fatal signaling failures and downgrade fail closed.

```swift
import DiscordDAVE
import DiscordVoice
import Foundation

/// Processes one exact-session authenticated control and returns once-only outbound controls.
func processDAVEControl(
    _ frame: VoiceGatewayFrame,
    session: DAVEProtocolSession,
    monotonicSeconds: TimeInterval
) async throws -> [VoiceGatewayFrame] {
    try await session.receive(frame, now: monotonicSeconds)
}
```

The application sends returned commands once, in order, on the same authenticated Voice socket. The helper does not validate a socket source or retry writes. Time must be finite, nonnegative and nondecreasing in the one monotonic domain shared with frame expiry; wall-clock changes are not a suitable source.

### Process complete proposal batches

``DiscordDAVE/DAVEProtocolSession/receive(_:now:)`` applies each authenticated
opcode 27 append or revoke as one batch. An admitted batch refusal returns zero
commands and preserves the proposal queue and retained candidates. Readiness can
continue through the active epoch, and the next valid control can proceed. The
owner checks the trusted external sender's proposal signatures, group, epoch
and authorized membership. Both operations enforce reference uniqueness and
configured count and byte limits.

A successful revocation can empty the queue and return zero commands. An empty
batch with queued proposals reuses the current exact candidate when available.
When a valid batch removes the local member and another current member remains,
the transaction reports a distinct outcome while it awaits a peer commit. DAVE
returns zero commands. The authenticated delivery service must still select a
peer commit that passes the existing coverage and acceptance checks.

### Prefer the supervised Voice adapter

``DAVEVoiceSession`` implements the injected Voice E2EE contract while preserving the dependency direction from DAVE to Voice. Supply the same monotonic-seconds closure to the adapter and Voice supervisor. The adapter registers SSRC bindings only from authenticated Ready/Speaking controls. RTP cannot create membership or reassign another participant's source.

The supervised adapter checks the size of the complete outbound Commit/Welcome
frame before publishing the queue or retaining a new candidate. It uses the smaller of
the supervisor's configured `maximumFrameBytes` and DAVE's one-MiB limit. An
oversized Commit/Welcome returns zero commands and preserves the active epoch
and tentative state. Direct DAVE calls use the one-MiB limit. Custom Voice
backends continue to use the public Voice E2EE interface.

The protocol owner rejects overlapping operations. The adapter adds bounded serialization, prioritizes queued controls over media and reserves one queue position for control admission. Do not bypass its overlap gate or create a parallel protocol writer to work around overload. Stop/close must revoke admission and await cleanup.

A fresh Voice identity gets a fresh DAVE backend. Resuming the same authorized connection preserves appropriate crypto owners rather than resetting counters. The supervisor rechecks actual DAVE readiness after resumable socket replacement before enabling media.
``DAVESessionError/mediaUnavailable`` alone is a pending Voice authorization
result. Closed or otherwise invalid DAVE state is terminal, including a local
authenticated disconnect. The supervisor applies one finite deadline to each
uninterrupted authorization epoch; ACKs and repeated pending responses do not
restart it.

### Exercise recovery and failure

Use scripted authenticated controls with an owned MLS peer to test external sender mismatch, unauthorized members, earlier and later winners, revoked or evicted candidates, remote selection, selected Welcome, Ready-before-Execute, unsupported version, early controls, replay and removal. Bound both count and bytes for retained control frames, attempts and pending operations.

The [offline DAVE example](https://github.com/Aurum-Studios/DiscordKit/blob/main/Examples/VoiceBot/Sources/VoiceBot/DAVEExample.swift) models a trusted synthetic delivery service and has no network/device I/O. It does not establish independent cryptographic review, complete external-client interoperability or live Discord acceptance.
