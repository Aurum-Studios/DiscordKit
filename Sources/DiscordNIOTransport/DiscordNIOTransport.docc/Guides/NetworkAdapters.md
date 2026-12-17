[//]: # "File: Sources/DiscordNIOTransport/DiscordNIOTransport.docc/Guides/NetworkAdapters.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Owning HTTP and WebSocket adapters

Choose explicit transport budgets, retain response bodies correctly and shut down native resources.

## Overview

For HTTP the channel event loop checks the submission gate after connection validation and upload
collection, just before the first request head. Reused channels take the same path. Expiration closes
the unsent exchange. Once a write begins, caller cancellation cannot establish non-delivery. Keep the
original exchange deadline for response reads.

Pool exhaustion before submission surfaces as `NIOAdapterFailure.capacityExceeded` through
typed REST. If the declared body exceeds the configured limit, the adapter rejects it and
retains the bounded response head for rate accounting. Closing a partial body cannot authorize
a retry of an unsafe operation. The adapter delivers raw bytes, so a content coding cannot
excuse a short response. If an upload producer closes before natural EOF, the adapter returns
`NIOAdapterFailure.invalidRequest` without entering the submission gate or writing a prefix.
With a shared in-process store, the NIO event-loop parser records a final 429
through its head callback before delivering the response head. Its marker holds
new reserve, grant-publication and first-write claims through rate completion.
Foundation has a different observation boundary: it can mark only after
[`URLSession.bytes(for:delegate:)`](https://developer.apple.com/documentation/foundation/urlsession/bytes%28for%3Adelegate%3A%29)
returns its asynchronous response tuple. Strict pre-return native-head exclusion
is unqualified for that adapter.
A complete, parseable 429 commits actual restrictions and revokes affected pregranted,
unspent first-write reservations before releasing the hold. Unrelated identity and
major scopes remain usable when unaffected. Revocation is a proven local refusal;
caller cancellation wins its race. Already in-flight writes cannot be recalled.
Unreadable evidence permanently latches shared authority unavailable before the
pending-head marker clears.
The injectable external store protocol has no pre-completion head hook and needs separate
shared fencing and racing-sibling qualification. For a known 429 whose body is unreadable
or incomplete, typed REST applies a conservative 30-day global hold. Head handoff
failure, pre-EOF cancellation, receive limits and a chunked reply whose decoder never observes the message end leave an unsafe submitted request
uncertain and unable to retry. A peer close after a data chunk without the terminator
leaves that reply incomplete even if its JSON looks valid. If the body reaches trustworthy
EOF but bounded JSON parsing fails, the complete 429 proves rejection and reports an API
error without retry against the closed authority. Post-EOF cancellation still commits
actual rate fields. A forwarded incomplete body retains its failure and cannot become
a new upload.

### Select one shared transport authority

``NIOHTTPTransport`` pools HTTP/1.1 connections within the total and per-origin limits in ``NIOHTTPConfiguration``. Reuse an instance when several clients must share the same connection budget. Separate instances have separate limits; a bot fleet still needs a shared rate coordinator above HTTP.

The following factory performs no network requests. It does allocate the transport's event loop and TLS context, so its eventual owner must await `close()`.

```swift
import DiscordNIOTransport

/// Creates one shared pool with explicit upload, response and connection limits.
func makeHTTPTransport() throws -> NIOHTTPTransport {
    let limits = try NIOHTTPConfiguration(
        maximumConnections: 16,
        maximumConnectionsPerOrigin: 4,
        maximumRequestBytes: 8_388_608,
        maximumResponseBytes: 8_388_608
    )
    return try NIOHTTPTransport(configuration: limits)
}
```

HTTP uploads are collected within the configured request bound before sending. A producer failure therefore sends no upload. Responses preserve duplicate headers and expose a single-use pull body. Consume that body to EOF or explicitly close it on every exit; an abandoned body retains its pool slot. Cancellation or expiration during body reading discards the connection. The deadline supplied to execution covers both the exchange and later response reads.

Ordinary HTTP socket reads follow body demand and emit chunks no larger than `chunkBytes`. When a peer closes, SwiftNIO may synchronously drain all remaining socket bytes before the asynchronous consumer resumes. The transport can therefore retain the whole unread response, bounded by `maximumResponseBytes`, rather than a fixed number of read chunks. This same cumulative cap applies to Content-Length and EOF-delimited responses, and an excess byte fails the response before retention. Choose response and connection limits together to bound aggregate retained payload; per-chunk limits do not establish a smaller response-memory ceiling. Explicit body or transport closure discards retained bytes and joins native cleanup.

Redirect responses are returned to the caller. There is no automatic redirect, decompression, cookie jar, proxy configuration or retry. Higher-level code decides whether an operation is safe to repeat after a transport failure, especially when the server may have applied a mutation.

### Keep WebSocket control independent of consumers

``NIOWebSocketTransport`` validates an RFC 6455 upgrade and returns a connection over the portable WebSocket contract. ``NIOWebSocketConfiguration`` independently limits connections, full messages, pending application writes, control replies and upgrade headers. Count limits alone are insufficient: the receive queue also shares a total payload-byte cap.

```swift
import DiscordNIOTransport

/// Creates a bounded adapter; the caller later opens and closes its connections.
func makeWebSocketTransport() throws -> NIOWebSocketTransport {
    let limits = try NIOWebSocketConfiguration(
        maximumConnections: 4,
        maximumMessageBytes: 1_048_576,
        maximumBufferedMessages: 8,
        maximumPendingWrites: 4
    )
    return try NIOWebSocketTransport(configuration: limits)
}
```

Fragmented frames become one bounded message. Ping/pong processing remains independent of a slow application reader. If the bounded receive queue overflows, the connection closes; the adapter does not silently lose messages or accumulate producer tasks. Gateway compression, reconnect, resume and protocol heartbeat policy belong to their respective protocol clients.

A connect context covers connection and upgrade only. Every returned connection operation takes its own context. Await connection cleanup and then transport cleanup when retiring an owner; transport closure also drains its connecting work.
When NIO races address-family candidates, it binds HTTP wire state and WebSocket
upgrade completion to the channel returned by the connector. Cancellation before
selection closes every initialized candidate; after selection it closes the
winner and joins initializer and native closure before releasing the connection
slot. A losing candidate cannot complete the selected upgrade. Its own upgrade
completion settles on channel close, including a refused connection before HTTP
upgrade observation begins. A failed or inactive peer is
reported as `NIOAdapterFailure.connectionFailed`; explicit adapter shutdown uses
`TransportFailure.closed`. An operating-system DNS lookup already in progress can
outlive cancellation, so an outage involving a blocked resolver needs separate
host qualification.

### Preserve certificate and hostname verification

``TLSPolicy`` performs full verification and uses default trust roots unless the caller explicitly supplies PEM roots. Despite the parameter name `additionalTrustRootsPEM`, supplied roots replace the defaults. Use that parameter only for a deliberately selected private PKI or controlled test trust store. It does not disable hostname verification, and there is no insecure verification setting.

NIO HTTP and WebSocket reject hostnames containing ASCII whitespace or control bytes, including bytes exposed by percent decoding, before DNS lookup or socket admission.

Do not place bearer credentials in diagnostic URLs or manually supply adapter-owned Host, framing or WebSocket upgrade headers. Adapter failures are deliberately redacted because native errors can contain private request details.

### Test ownership, limits and failure

Use a local HTTP/WebSocket peer to verify duplicate headers, arbitrary body chunking, close-before-EOF, rejected upgrades, cancellation and terminal overflow. Use a private local trust root when testing TLS. A loopback test establishes behavior on that host; real proxy, mobile lifecycle, minimum OS and remote service behavior need their own evidence. See the [transport ownership guide](https://github.com/CarsonAurum/DiscordKit/blob/main/Docs/Transport.md) for the repository's current adapter scope.
