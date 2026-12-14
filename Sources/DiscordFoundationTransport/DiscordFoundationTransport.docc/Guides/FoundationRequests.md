[//]: # "File: Sources/DiscordFoundationTransport/DiscordFoundationTransport.docc/Guides/FoundationRequests.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Sending requests with an owned Foundation adapter

Create the adapter explicitly, consume response bodies and await session cleanup.

## Overview

Upload collection precedes the single submission claim immediately before URLSession receives the
request. This identifies possible submission at the URLSession boundary. Physical network timing
remains opaque. A cancelled or expired claim closes the upload and returns admission without transfer.
The `foundation.http.submitted` trace records that the claim succeeded and the native call was
entered. It is emitted when that call returns or throws, before processing its result.

If all operation slots are in use, typed REST preserves `FoundationTransportFailure.admissionRejected`.
If an advertised body exceeds the cap after submission, the adapter retains the normalized response
head for rate accounting. REST considers each numeric delay when URLSession combines repeated fields.
For a 429 at the native receive cap, REST applies the maximum supported global hold and
closes shared built-in admission because unread body fields may be more restrictive.
Closing the session while a response is incomplete leaves a submitted mutation uncertain.
Closing the upload source before natural EOF fails locally with `FoundationTransportFailure.invalidRequest`.

The adapter requests `identity` by default. An explicit `Accept-Encoding` takes precedence.
For encoded responses with a declared size, URLSession can report decoded bytes even on a
short transfer. The response producer checks the original byte count against a matching
single HTTP/1 transaction when available and verifies the decoded count before signaling EOF.
A short or unverifiable stream fails even when reused as an upload. Typed REST also checks
the final framing. Rebuilding metadata around the same stream preserves the measurement.
URLSession can normalize a chunked response into an identity-coded stream without a
declared length. Its EOF then does not prove the original message included the final
chunk. The adapter treats a bodyful unknown-length reply as unverified, including
when its decoded bytes look complete. An explicit zero length or protocol-bodyless
reply remains valid. A submitted unsafe mutation still needs reconciliation.
A timeout before the native call returns a head never permits an unsafe replay, even if a
separate observer saw a status.

### Configure before performing I/O

``FoundationTransportConfiguration`` validates finite operation, body, chunk, message and timeout limits. ``FoundationHTTPTransport`` stores configuration; actual requests begin through its transport operation. The product does not implement Discord authentication, rate admission or REST retries.

```swift
import DiscordFoundationTransport
import DiscordTransport
import Foundation

let configuration = try FoundationTransportConfiguration(
    maximumConcurrentOperations: 8,
    maximumResponseBodyBytes: 1_024 * 1_024,
    responseChunkBytes: 8 * 1_024)
let transport = FoundationHTTPTransport(configuration: configuration)
let clock = ContinuousClock()
do {
    let response = try await transport.execute(
        HTTPRequest(method: "GET", url: URL(string: "https://example.com/")!),
        context: TransportContext(clock: clock,
            deadline: clock.now.advanced(by: .seconds(10))))
    if let body = response.body {
        do {
            for try await chunk in body { _ = chunk.count }
            await body.close()
        } catch {
            await body.close()
            throw error
        }
    }
} catch {
    await transport.close()
    throw error
}
await transport.close()
```

Running this snippet sends one public example request. It carries no credentials. The application decides how to interpret the status before consuming bytes. Use the separate DiscordHTTP RESTClient for Discord API requests instead of adding bot headers to arbitrary URLs.

### Inject into a REST consumer

The [RESTOnly example](https://github.com/CarsonAurum/DiscordKit/tree/main/Examples/RESTOnly) constructs a bot credential, one shared rate authority and this adapter, then executes typed current-user/application descriptors. Its host owns the transport and coordinator and closes both after all clients finish. Building the example does not execute authenticated requests.

A returned body retains its operation admission slot until EOF or close. Do not retain unconsumed responses while issuing more requests: those bodies are live resources and can exhaust the configured operation budget. On early exit, explicitly await `body.close()`.

### WebSocket ownership

``FoundationWebSocketTransport`` is a separate adapter over native complete-message framing. Close every transferred connection and then close the adapter. Supply protocol framing, authentication and session supervision in the higher product. Ordinary watchOS socket use is rejected where the required capability is unavailable.

### Test the integration locally

Use local HTTP/WebSocket peers to verify requests, redirects, oversize bodies, cancellation and repeated close without a Discord token. A successful loopback exchange does not qualify every platform's Foundation implementation or physical device policy.
