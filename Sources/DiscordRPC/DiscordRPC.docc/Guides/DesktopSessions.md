[//]: # "File: Sources/DiscordRPC/DiscordRPC.docc/Guides/DesktopSessions.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Connecting a desktop RPC session

Keep desktop discovery, application identity and user authorization separate.

## Overview

### Inject the local connection boundary

``RPCClient`` takes an ``RPCConnector`` and a monotonic clock. ``RPCIPCConnector`` supports bounded candidate selection through an injected opener; ``RPCWebSocketConnector`` takes an explicit approved loopback port and origin. A connector creates a fresh connection for each session generation. No remote Gateway connection substitutes for this local host.

For a native Unix opener, pass a raw write allowance that includes the eight-byte
IPC header. `try RPCFrame.requiredWriteBytes(maximumPayloadBytes: 1_048_576)`
returns 1,048,584; the Unix adapter's default one-megabyte write cap is too small
for a maximum-sized RPC payload. Set `maximumWriteBytes` on
`UnixIPCTransport.connect` to that returned value when the full default payload
is required. A smaller explicit raw cap still rejects a complete oversized write.

```swift
import DiscordCore
import DiscordRPC

/// Builds an unconnected desktop RPC owner without opening native resources.
func makeDesktopClient(
    applicationID: ApplicationID,
    connector: any RPCConnector
) throws -> RPCClient<ContinuousClock> {
    try RPCClient(
        applicationID: applicationID,
        clock: ContinuousClock(),
        connector: connector,
        maximumPendingRequests: 32,
        maximumPendingBytes: 262_144,
        maximumEvents: 64,
        maximumEventBytes: 524_288
    )
}
```

``RPCDiscovery`` constructs candidate paths from explicit platform/environment inputs. On Unix, an application may implement ``RPCIPCOpening`` using its selected native Unix transport. Windows path discovery is not Windows named-pipe I/O; that host requires its own qualified opener. Do not treat a path existing or port answering as an authenticated user session.

### Separate READY from consent

`connect(context:)` sends an RPC v1 handshake and validates READY. READY proves the selected protocol exchange completed, not that requested OAuth scopes are granted. Project the result using ``RPCReady`` when nested schema validation is needed.

```swift
import DiscordRPC
import DiscordTransport

/// Connects once and returns validated READY data; the caller retains session ownership.
func connectDesktop(
    client: RPCClient<ContinuousClock>,
    clock: ContinuousClock
) async throws -> RPCReady {
    let context = TransportContext(
        clock: clock,
        deadline: clock.now.advanced(by: .seconds(10))
    )
    return try RPCReady(value: await client.connect(context: context))
}
```

### Request an authorization code

Build a request with ``RPCRequest/authorizeWithScope(clientID:scope:options:)`` and
send it after READY. Provide the same registered application ID used for the
handshake. The request below asks for two scopes and uses a caller-prepared
S256 challenge. Use a caller-owned deadline that allows time for consent.

```swift
import DiscordCore
import DiscordRPC
import DiscordTransport

/// Builds a Desktop RPC authorization request from caller-owned OAuth inputs.
/// - Parameters:
///   - applicationID: The registered application ID used for the desktop session.
///   - challenge: The canonical 43-character unpadded base64url S256 challenge for the retained verifier.
///   - state: The caller-generated OAuth state for this authorization attempt.
///   - nonce: The caller’s OAuth authorization nonce.
/// - Returns: A bounded, validated AUTHORIZE request.
/// - Throws: Argument validation or JSON bounds errors.
func makeDesktopAuthorization(
    applicationID: ApplicationID,
    challenge: String,
    state: String,
    nonce: String
) throws -> RPCRequest {
    try RPCRequest.authorizeWithScope(
        clientID: applicationID,
        scope: .value(.array(["rpc", "identify"])),
        options: RPCAuthorizeOptions(
            responseType: .value("code"),
            codeChallenge: .value(challenge),
            codeChallengeMethod: .value("S256"),
            state: .value(state),
            prompt: .value("consent"),
            nonce: .value(nonce)
        )
    )
}

/// Sends the prepared AUTHORIZE request and projects the correlated reply.
/// - Parameters:
///   - request: The validated request from `makeDesktopAuthorization`.
///   - client: The caller-owned desktop client after READY.
///   - context: The caller's cancellation and deadline context for the consent attempt.
/// - Returns: The authorization result for caller-owned code exchange.
/// - Throws: A request failure or an invalid authorization response.
func requestDesktopAuthorization(
    _ request: RPCRequest,
    using client: RPCClient<ContinuousClock>,
    context: TransportContext<ContinuousClock>
) async throws -> RPCAuthorization {
    let data = try await client.request(request, context: context)
    return try RPCAuthorization(value: data)
}
```

The canonical builder writes `scope` as an array with `.value(.array(...))`
or as a space-delimited string with `.value(.string("rpc identify"))`.
Omit `scope` with `.absent` or send JSON null with `.null`. The legacy
builder, ``RPCRequest/authorize(clientID:scopes:rpcToken:username:)``,
continues to send a `scopes` array. For a legacy string or a payload
containing both names, use the raw ``RPCRequest`` initializer. Both names
accept a string or array, and a nonnull `scopes` value takes precedence.
A null `scopes` falls back to `scope`. With both fields omitted or null,
no scopes are requested. A supplied string uses one ASCII space between
scope names and rejects Unicode whitespace scalars within a name, including
whitespace inside a grapheme cluster. Empty strings, empty arrays and
malformed elements are rejected, including in an alias shadowed by precedence.

The effective scopes cannot include `bot`. A one-time `rpc_token` cannot be
used when the effective scopes include `messages.read`. Supply a nonempty
string for `rpc_token` and the guest `username` when using those arguments.
Discord controls testing access, consent and the scopes it grants.

In ``RPCAuthorizeOptions``, response type, PKCE, state, prompt and nonce
support omission and explicit null. Discord defaults the response type to `code`.
The allowed prompts are `consent` and `none`. For PKCE, supply the canonical
43-character unpadded base64url encoding of the SHA-256 digest with the
`S256` method. The final character must have zero unused bits. Retain the
verifier for code exchange.
State and the OAuth nonce remain caller-owned. The OAuth `args.nonce` does
not affect the independent frame nonce used to match replies.

Pass `authorization.code` and the retained verifier to your trusted OAuth
exchanger promptly. Discord controls code and token expiry, and the application
owns secure token storage and refresh. Keep direct access to the code,
`rawFields`, and the request's `arguments` out of logs. Their containing
descriptors redact diagnostic output. Use ``RPCUserAccessToken`` to wrap the
resulting user token for AUTHENTICATE.

If you previously supplied OAuth options through the raw initializer, check
your arguments before upgrading. Known keys now reject invalid types and
values, including `response_type: "token"`, unsupported prompts, and incomplete
or invalid PKCE pairs.

### Own reconnect and shutdown

After connecting, the client owns one reader and a demand-driven ordered writer. It bounds pending requests and queued events by both count and bytes. `close()` cancels owned runtime work, resolves waiters and awaits connection cleanup. Call it on every exit, including startup failure in a surrounding application owner.

Each physical send, including handshake and pre-READY PONG, also has a
session-owned 30-second progress limit, independent of a request's context
deadline. The explicit `maximumWriteDuration` initializer
sets another positive limit. Expiry closes the physical connection before the
startup or writer task is joined; no ambiguous command is replayed. A new
generation starts only after the previous session is joined. The configured
duration must be strictly positive and at most one day.

`reconnect(context:)` creates a fresh generation. Authenticate and subscribe again; neither subscriptions nor ambiguous mutations are silently restored or replayed. A canceled request can have already executed in Discord, so refresh authoritative state before deciding whether to submit a replacement mutation.

Loopback scripted peers can verify handshake, bounded framing, mismatched READY, reconnect generations and cleanup. Desktop-host approval, actual Discord behavior and Windows pipe support remain separate qualification. See the [independent desktop example](https://github.com/CarsonAurum/DiscordKit/tree/main/Examples/RPCApp).
