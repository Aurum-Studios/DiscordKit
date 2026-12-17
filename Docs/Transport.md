<!--
File: Docs/Transport.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Owned transport adapters

Implementation date: **2026-10-15**, Swift 6.4, macOS arm64. DiscordKit provides real
network adapters without implementing any Discord endpoint, Gateway session,
interaction handler, OAuth flow, voice protocol or desktop RPC framing. Protocol
versions and operation statuses in the discovery inventory remain unchanged.

## Adoption and ownership

Choose a concrete adapter and inject it through `DiscordTransport` protocols.
`DiscordKit`, Bits, Core and Transport retain their independent product graphs;
none imports a concrete adapter. Foundation users do not link NIO. The NIO and
Unix products use the audited Apple NIO/TLS graph in `Package.resolved`.

```swift
import DiscordNIOTransport
import DiscordTransport
import Foundation

let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
do {
    let clock = ContinuousClock()
    let response = try await transport.execute(
        HTTPRequest(method: "GET", url: URL(string: "https://example.com/")!),
        context: TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(10)))
    )
    // Consume the bounded body, or explicitly await response.body?.close().
    if let body = response.body {
        do { for try await chunk in body { /* consume chunk */ } }
        catch { await body.close(); throw error }
        await body.close()
    }
} catch {
    await transport.close()
    throw error
}
await transport.close()
```

The example sends no Discord credentials. Endpoint authentication/origin checks,
rate admission, retries and caching are future higher-layer responsibilities.
Transport calls send once. After an ambiguous failure, the caller cannot infer
that a mutation did not reach its peer. Redirect responses are returned without
following them, including same-origin redirects. No adapter transfers credential
headers to a redirected URL. CDN operations must use a credential-free higher-layer
request policy; no generic transport can infer whether arbitrary supplied headers
are appropriate for a destination.

Every resource has an explicit owner. Consume or close response bodies; close
WebSocket/datagram/IPC connections and ingress responders; close adapters after
use. Failure/cancellation closes untransferred resources. Shared cleanup tasks
are retained and awaited; cancelling a caller does not cancel cleanup. A new
adapter instance is the explicit network-replacement boundary. There is no
transparent request replay or socket migration.

## HTTP submission and completion

A rate grant controls when a new send may begin. The earliest caller, exchange, grant or interaction
cutoff wins for that new send. The gate closes at equality. A timely interaction send can finish
after token expiry under its separate caller and exchange response deadline. After upload
collection NIO claims the gate on the event loop immediately before submitting the first
request head. Foundation claims it at transfer to URLSession,
the last observable boundary. That cannot establish when a physical packet left the device.
Neither adapter shortens the remaining response read budget to the grant lifetime.

Implement `HTTPTransport.execute(_:context:submission:)` to check the gate once at the actual
handoff. Cancellation must close an unclaimed gate, unblock pending work and join cleanup. The
compatibility implementation treats entry to the opaque adapter as possible submission and supplies
the earlier cutoff for completion as well. Only joined pre-handoff failure proves no write. Reconcile
unconfirmed mutations. A complete late 429 retains its restrictive delay across clients and ends the
attempt without an automatic retry.

A forced upload close can look like an empty body or an ordinary end after a prefix.
Before claiming the gate, both native HTTP adapters join the producer and require natural EOF.
The bounded request wrapper checks its source, and multipart uploads check each active file
before writing its closing boundary or opening the next file. A natural empty upload is valid.
An interrupted producer fails locally with the adapter's `invalidRequest`. Caller cancellation
keeps its cancellation result. Neither path permits the adapter to transmit a prefix.

A closed iterator can return `nil` after either natural completion or forced termination. Only
a natural end can establish completion. REST also checks framing. A bodyless HEAD or 304 can
describe another representation; 204 and [205](https://www.rfc-editor.org/rfc/rfc9110.html#section-15.3.6)
also transfer no content. Otherwise a positive `Content-Length` requires a stream,
and raw bytes must match the declared count even if a coding is present. A chunked response
needs proof of its final boundary from the original producer. URLSession can normalize a
chunked response to an identity-coded stream with no declared length and return EOF after
the final chunk is missing. Foundation treats such bodyful, unknown-length replies as
unverified, including a complete chunked reply when it cannot prove its original end.
An unsafe request stays uncertain and the stream cannot be forwarded as a new upload.
NIO accepts a chunked reply only after its decoder observes the message end. If an adapter rejects an oversized
advertised length, it retains one response head for the matching grant. REST applies its restrictions
before releasing ownership, without treating the response as complete. The body cap still applies.
NIO bounds headers at the decoder. Foundation exposes URLSession's normalized fields.

Foundation requests `Accept-Encoding: identity` unless the caller sets a preference. This avoids
requesting a transformation by default and can increase transfer size. URLSession may still
decode a response. For a coded response with a declared length, the producer checks the wire
count against the header and the decoded count against the bytes it read. It uses an available
single HTTP/1 transaction measurement when framing permits a byte comparison. It retains
counts and the task identifier only. Protocol framing can make other measurements incomparable.

URLSession may surface a network failure first. If it reports EOF on a short stream or
the producer cannot verify the declared size, the read fails with
`FoundationTransportFailure.invalidResponse`. A caller forwarding that stream as an upload
must abandon the new request. Rebuilding an `HTTPResponse` with that same stream
preserves its measurement for typed REST. An unsafe operation with an unverified reply stays
uncertain. Custom decoders must validate the original framing and supply metadata consistent
with the bytes transferred to REST.

When `URLSession.bytes(for:delegate:)` throws before returning a head, REST retains the debit
and uncertainty. A separate metrics observer may see response metadata on some systems.
The metrics callback alone cannot authorize replay or create a second rate observation.
A timeout without a known 429 head supplies no global delay. A 429 head already exposed
to the adapter goes to the authority even if the handoff fails; its unreadable body
requires the conservative global hold and shared-admission closure described below.

With NIO and a shared in-process rate store, the event-loop parser marks a final
429 before delivering the response head. Foundation can mark it only after
[`URLSession.bytes(for:delegate:)`](https://developer.apple.com/documentation/foundation/urlsession/bytes%28for%3Adelegate%3A%29)
returns its asynchronous `(AsyncBytes, URLResponse)` tuple. That API specifies no
synchronous response-head callback before the return. Strict exclusion of sibling
grants between native head receipt and tuple return is therefore unqualified for
Foundation. From its first observable tuple return, Foundation marks the head
before body processing; the shared fence then holds through rate completion.
For either built-in adapter, once the head is marked, the store refuses new reserve
and grant-publication decisions and unspent first-write claims while that body's
restrictions are unresolved. A complete, parseable 429 applies its actual
restrictions and revokes affected pregranted,
unspent first-write owners by reservation ID before releasing the head hold. Owners
on unrelated identity or major scopes remain usable when the restriction does not
affect them. The revoked owner has a proven local refusal (`reservationExpired`),
with caller cancellation taking precedence in a race. A write already in flight
cannot be recalled. Unreadable evidence latches shared authority permanently
unavailable before releasing the marker; admission remains closed afterward.

For a fully received 429, REST parses body-derived `retry_after` and `global` fields
within the configured response-byte limit, eight MiB by default. The separate one MiB
error-diagnostic retention limit does not truncate this rate observation. If cancellation
arrives after natural EOF while producer cleanup joins, REST commits the complete
restriction before returning the caller's cancellation outcome.

A known 429 with incomplete or unverified body transfer may hide body-only global
fields. Premature FIN, a missing chunk terminator, cancellation before natural EOF,
failed response-head handoff and receive-size limits leave a submitted unsafe request
uncertain. A visible 429 head alone does not prove complete rejection. A body that reaches
trustworthy EOF but exceeds bounded JSON parser limits proves rejection, so REST reports
an API error if the caller was not cancelled; it still cannot retry against the closed
authority. In both cases REST retains trustworthy head restrictions, adds the maximum
supported 30-day global hold and closes the built-in shared authority before another
grant. The current `RateLimitStore` protocol has no pre-completion head hook for an
injected external store. Such a store is not qualified for the head-to-body race without
an explicit shared head fence or out-of-band integration and racing-sibling tests. A
response without a known 429 head cannot supply this global evidence.
For HEAD, 204, 205 and 304, a returned body stream must reach natural EOF with zero
bytes. A representation `Content-Length` on HEAD or 304 does not authorize
payload delivery from a custom adapter.

Report a full pool before entering the gate. Typed REST preserves the built-in pool error without
retrying. Once submission begins, the same certainty about non-delivery is unavailable.

## Implemented behavior and budgets

| Adapter | Behavior | Default bounds and limits |
| --- | --- | --- |
| `NIOHTTPTransport` | HTTP/1.1 pool keyed by scheme/host/port, duplicate fields, bounded upload collection, demand-driven response reads, keep-alive reuse after complete framing | 32 active+idle slots, 8 per origin, 8 MiB request/response, 32 KiB headers, 16 KiB chunks; fail-fast admission, no waiter queue |
| `NIOWebSocketTransport` | RFC 6455 upgrade validation, masked client frames, fragmented text/binary assembly, UTF-8 checking, ping/pong, close handling | 32 live+connecting sockets, 1 MiB complete message and aggregate received payload, 8 queued messages, 8 application sends and 8 independent pong writes; one terminal close reply; overflow closes, application writes reserve count/bytes before suspension |
| `NIODatagramTransport` | Numeric IPv4/IPv6 bind/send, preserves empty/binary datagrams and peer boundaries | 65,507-byte application datagram cap, 64 queued datagrams and 1 MiB queued payload; native socket limits also apply; rejects oversized input/overflow and concurrent receives |
| `NIOHTTPIngress` | HTTP/1.1 local listener, one request per connection, exactly-once responder reservation after the outer deadline race and final cancellation check | 128 sockets, 64 complete queued requests, 1 MiB request/response body, 16 KiB headers; bounded whole-body buffering |
| `UnixIPCTransport` | Unix-domain byte streams with ordered writes, bounded reads and explicit close | 1 MiB buffered input and per-write cap; one reader, fail-fast overlapping writes, no Discord RPC framing |
| `FoundationHTTPTransport` | Ephemeral URLSession, bounded upload collection and native byte pulls, no redirects/cookies/cache/credential persistence | 32 admitted operations including owned bodies, 8 MiB request/consumed response, 16 KiB emitted chunks |
| `FoundationWebSocketTransport` | Apple URLSession WebSocket, native complete-message framing and explicit cancellation/close | Shared admission settings, 1 MiB message cap, bounded writer reservations; ordinary watchOS use rejected |

NIO materializes each emitted response chunk directly from its native buffer and
retains queued chunks in a FIFO with constant-time removal. Consumed chunks release
their queued payload immediately. The cumulative response cap still bounds EOF
backlogs; neither upload collection nor deadline-child ownership changes. These
[Phase 2 refinements](Tasks/performance-improvements/PHASE-2.md) make no DNS, TLS,
pool-capacity or Foundation bulk-delivery claim.

NIO's HTTP response parser bounds headers separately from body bytes. Ordinary
socket reads follow body demand and use the configured fixed read size. When a
peer closes, SwiftNIO may synchronously drain all remaining response bytes before
the asynchronous body consumer resumes. Retained unread payload is bounded by
the existing cumulative `maximumResponseBytes` limit in either case, and emitted
chunks retain their configured size. Callers budgeting memory must account for
up to that response ceiling per admitted exchange, including unread closed-peer
responses. Explicit body/transport close discards retained payload and joins
owned reads. HTTP uploads are
collected within the configured cap before transmission; these adapters do not
provide streaming uploads. NIO does not implement automatic decompression,
HTTP/2, proxies, cookies, client TLS identities or TLS verification bypasses.

`TLSPolicy` always validates certificate chains and hostnames and requires at least
TLS 1.2. By default NIOSSL uses system trust roots. Explicit PEM trust anchors
replace system roots for private PKI and local fixture tests; they do not disable
hostname verification. Native errors are sanitized rather than retaining URLs,
headers, bodies or certificate paths. An NIO dial can initialize more than one
candidate channel while address families race. The adapter registers each candidate
before its initializer suspends, selects the exact channel returned by the connector,
and closes losing channels. Cancellation before selection closes every candidate;
after selection it closes the selected live channel. An inactive or stale connector
result fails as `NIOAdapterFailure.connectionFailed`, while explicit transport-owner
shutdown reports `TransportFailure.closed`. HTTP response and WebSocket upgrade
completion are bound to the selected channel, so a losing candidate cannot supply a
wire or settle the winner's upgrade. Each candidate's upgrade completion also
settles when its channel closes, including a refused dial that closes before an
HTTP observer is active. HTTP idle reuse selects its existing channel.
The selected wire and pending reads or body cleanup close and join before the pool
slot is released. A losing channel's initializer also joins before a successful
HTTP wire becomes idle, so a delayed initializer cannot outlive its pool lease.
DNS uses NIO's resolver; cancellation cannot forcibly terminate an OS resolver
call already in progress. This limitation is distinct from socket cleanup.

Foundation owns protocol negotiation, proxy/decompression behavior, private
buffering and pooling; those platform details are not configured as NIO features.
Its public API does not promise an exact internal socket-buffer or connection ceiling: configured
admission/consumed-body limits are application limits. Foundation response
metadata collapses duplicate header fields; duplicate request names are rejected
rather than silently normalized. Choose NIO when exact duplicate fields and
owned socket buffering matter. Foundation has no production Linux WebSocket
qualification.
The WebSocket adapter marks local cancellation/disposal before native cancellation.
Later native close callbacks cannot manufacture peer status from the requested
local code; peer evidence already observed before cleanup remains available.
[Voice sessions](VoiceSessions.md) preserve the first causal protocol failure
when cancellation later closes a signaling socket.

Ingress does not terminate TLS, negotiate upgrades, accept trailers/Expect,
reuse keep-alive connections or run application handlers on its event loop.
Deploy behind an appropriately configured TLS proxy when public ingress is
needed. Its process-owned NIO singleton outlives listeners: listener close cleans
unaccepted sockets, while accepted exchanges remain independently caller-owned.
The connection budget includes both queued and accepted sockets until close.

## Lifecycle and shard coordination

`AppleLifecycle` takes app-reported lifecycle transitions and an explicit set of
qualified capabilities. It bounds resource registrations, stops admission before
draining invalid resources, and supports explicit foreground restart. It does
not observe UI notifications, request OS permissions, grant background execution,
or implement browser/authentication/audio/video UI. Those adapters belong with
their later feature implementations. watchOS socket restrictions remain explicit;
simulator success cannot override physical-device policy.

`ShardIdentity` implements validated shard topology/routing. `ShardLeaseStore`
defines injectable atomic ownership with inclusive expiry and fencing generations;
`InProcessShardLeaseStore` supplies a bounded actor implementation with an injected
clock, no background timers and fail-closed stale-ticket validation. Renewal
replaces the fence. The Gateway owner schedules against the actual ticket expiry
when a store caps the requested lifetime, blocks local fences during renewal,
validates the strictly newer returned ticket and retires readiness at the old
ticket's inclusive expiry. A store that commits N+1 must return N+1 despite
cancellation or compensate its own commit before throwing. Unknown remote
commit outcomes remain unreconciled release failures; old-ticket release does
not remove a hidden replacement. External fleet stores must persist issuance,
reject stale owners and fail closed on coordinator loss. The process-local
actor cannot coordinate other processes or preserve fencing across its own
restart. Separate topology generations require an orchestrated old-topology
drain; keys alone do
not stop overlapping deployments. These contracts do not implement Identify,
Gateway discovery, heartbeat/session lifecycle or distributed infrastructure.

## Qualification and remaining gates

Root Swift Testing suites use local loopback/raw peers, virtual clocks and
barriers, never Discord credentials or live Discord requests. A reusable HTTP
contract runs against both HTTP adapters. Backend suites additionally cover
protocol-specific fields, fragmentation, limits, malformed input, cancellations,
ownership, repeated close and overload. The committed localhost key is public
fixture data, never a production credential.

Exact results and the local transport baseline are recorded in
[platform support](PlatformSupport.md) and the separate
[load harness](../Tools/DiscordKitLoadTests/README.md). Logical served-account
profiles select bounded active cohorts; they do not create one task/socket per
account or qualify millions of simultaneous connections.

whole-platform completion gate remains **open**. This host cannot execute
Linux, Windows, Android or physical Apple-device qualification. Windows named
pipes, Android JNI/lifecycle/browser/media integration, native authentication and
media UI adapters, IPv6 beyond local UDP/DNS/network-change/minimum-OS coverage,
cancellation during blocked HTTP/WebSocket writes and connect handshakes,
expired certificate coverage, Foundation-specific TLS rejection and writer-overflow
checks, and long soak/allocation profiling need their own evidence before those capabilities are
advertised. No empty targets or unavailable stubs count toward those gates.

Local UDP tests qualify IPv4 payloads up to 8 KiB and basic IPv6 loopback. This macOS
host reports a 9,216-byte native UDP send ceiling, below the configurable
application maximum; larger sends can fail with a redacted I/O error. Unix tests
also qualify cancellation of a blocked write to a deliberately nonreading peer.
