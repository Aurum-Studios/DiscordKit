[//]: # "File: Sources/DiscordTransport/DiscordTransport.docc/Guides/ImplementingAdapters.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Implementing adapters and deterministic peers

Honor single-send semantics, finite admission and cleanup contracts in production and test backends.

## Overview

Implement the submission overload of ``HTTPTransport`` for exact first-write evidence. After validation
and upload preparation call ``HTTPSubmissionGate/begin()`` once next to the write. Cancellation must
close the gate synchronously as well as unblocking pending I/O. After submission retain the original
context for response reads. The compatibility implementation treats the legacy call as submission
and tightens the whole exchange deadline to the send cutoff.

Signal natural end only after receiving the complete body. On owner shutdown, close the
transferred stream before stopping its producer so a pending pull cannot report a false end.
For chunked or transformed responses, preserve proof of the original message end;
decoded bytes, a returned stream and native EOF alone do not establish it. A
forwarding wrapper must retain the producer's incomplete-body failure rather than
turning that prefix into a new request.
When a known response head precedes a body or handoff failure, preserve its status and fields
for rate accounting. With a shared in-process store, NIO marks a final 429 in its
event-loop parser before delivering the head. Foundation marks only after
[`URLSession.bytes(for:delegate:)`](https://developer.apple.com/documentation/foundation/urlsession/bytes%28for%3Adelegate%3A%29)
returns the asynchronous response tuple. That API specifies no synchronous head callback
before return, so strict pre-return native-head exclusion is unqualified for Foundation.
From its first observable tuple return, Foundation's pending marker excludes new reserve,
grant-publication and first-write claims through rate completion. NIO's marker starts at
its parser callback. A parseable complete body settles the restriction; unreadable evidence
latches shared authority unavailable. A complete restrictive response revokes only
pregranted, unspent reservation IDs with overlapping scopes before clearing the head
marker; unrelated scopes remain usable. Revocation is a proven local refusal unless
caller cancellation races and wins. Already in-flight writes cannot be recalled.
The unavailable latch survives removal of the pending-head marker. This is not a guarantee
of the current injected external `RateLimitStore` protocol: an external authority needs an
explicit shared head fence or out-of-band integration and racing-sibling qualification.
Any unreadable known 429 may hide body-only global fields: the REST owner must close
built-in shared admission before another grant and retain a conservative 30-day
global hold. An incomplete transfer leaves a submitted unsafe mutation uncertain and
unable to retry. A body that reaches trustworthy EOF but exceeds REST's bounded JSON
parser proves rejection and reports an API error; the same hold and closure apply without
retry. A complete body cancelled only after natural EOF commits its actual fields before
cancellation returns.

Preserve this distinction inside upload wrappers as well. If a source closes independently,
fail collection before the submission gate, including after a partial file. A naturally empty
producer is valid. If your adapter decodes content, verify the original length before
reporting completion and normalize the delivered length. A coding header by itself cannot
prove that a byte count changed. Bodyless replies can still describe a selected representation.
For HEAD, 204, 205 and 304, transfer no payload bytes even when metadata describes a representation.
Report every known 429 with an incomplete body transfer, including early FIN, missing
chunk end, pre-EOF cancellation, head handoff failure and receive bounds, so REST can
quarantine shared rate admission before another caller is granted. REST handles its own
bounded JSON parser failure after a complete transfer.
Forward the original stream when rebuilding response metadata. An adapter that replaces
the stream must propagate any producer failure, even after delivering a prefix.

### HTTP and WebSocket boundaries

``HTTPTransport`` accepts a complete `HTTPRequest` and returns an `HTTPResponse` with a transferred body. Preserve duplicate header fields where the backend supports them, reject invalid framing and never follow redirects or retry internally. The policy layer must see the original status and decide what it means. Credential origin policy belongs above a generic transport, so do not copy authentication to a redirect destination.

``WebSocketTransport`` creates an owned connection. `WebSocketConnection` exchanges complete text/binary messages; `WebSocketSessionConnection` adds session information needed by protocols such as Gateway. Bound message bytes, pending reads, application writers and control replies independently. Ping/pong, heartbeat and close traffic must remain serviceable when application consumers are slow.

Datagram transport preserves packet and peer boundaries, including empty datagrams. IPC is an ordered byte stream and supplies no message framing by itself. HTTP ingress transfers accepted exchanges and exactly-once response ownership. Higher products add Voice, RPC and signed interaction semantics; a generic adapter should not guess them.

### Bound the entire resource graph

Cap connecting and live resources, queued messages, per-message bytes, aggregate bytes and pending writers. Define fail-fast overload or a finite queue; an unlimited collection of suspended tasks is still an unlimited queue. Cancellation must remove waiting work and close resources that have not been transferred. Shared cleanup callers should await one retained cleanup operation.

Use sanitized error categories rather than retaining native error objects with URLs, headers, request bodies or TLS paths. Continue validating TLS certificates and hostnames. Explicit test trust roots can select a local test authority without disabling verification.

### Test observable ownership

Supply a scripted HTTP peer that records request method, path, repeated query items and permitted headers, then returns bounded body chunks or a chosen failure. Count opens, pulls, sends and closes. Assert that invalid descriptors send nothing, redirects send only once, early consumer termination closes the body and cancellation releases admission. Test malformed framing, oversize chunks, repeated close, concurrent readers, late producer completion and deadline cleanup.

For WebSockets, script complete frames, connection close codes, heartbeat acknowledgements and cancellation barriers. For datagrams, assert exact peer and packet boundaries. Use synthetic credentials and never print the recorded full request by default.

### Shard ownership is a separate authority

``ShardIdentity`` validates fixed topology. `ShardLeaseStore` defines atomic leases with expiry and fencing, while `InProcessShardLeaseStore` is a process-local bounded implementation. Distributed deployments need a common external store that rejects stale fences and fails closed during outages. A new topology generation does not by itself stop old owners; explicitly drain the old topology before starting replacements.
