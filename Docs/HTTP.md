<!--
File: Docs/HTTP.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# HTTP execution and request reuse

Implemented 2026-10-16 with Swift 6.4. REST **v10** is explicit and verified against
the [API reference](https://docs.discord.com/developers/reference) and
[change log](https://docs.discord.com/developers/change-log). `DiscordHTTP` depends
on Models and Transport, and requires no Gateway, voice or concrete network adapter.
The independent [REST-only example](../Examples/RESTOnly/README.md) shows adoption.

## Requests and responses

`Endpoint<Response>` declares encoded path segments, ordered repeated queries,
authentication, success statuses, canonical rate route, major resource, audit
reason, body, replay safety, read policy, invalidation tags and bulk metadata.
The descriptor does no I/O. Paths cannot escape `https://discord.com/api/v10`;
authentication/framing headers cannot override client policy. Raw relative routes
use exactly the same pipeline and establish no typed endpoint parity. Adapters
must send once and reject redirects; the owned adapters satisfy that requirement.

JSON, URL-encoded form and multipart bodies have explicit complete-byte bounds.
Replayable stream factories create a fresh pull source for each attempt, enforcing
a total-byte cap; streaming bodies cannot enter read coalescing/cache keys.
Each retry obtains a newly owned body source. Both native adapters require natural EOF
before submission, including from every wrapped producer and multipart file. An interrupted
upload fails locally with the adapter's `invalidRequest`. A natural zero-byte upload is valid.
Multipart framing validates boundary collisions, names, filenames, byte limits and controls. Response bodies are consumed
or closed on success, cancellation, malformed JSON, overload and errors. Empty/204
responses require an explicit empty decoder. Unknown Discord numeric codes and
nested validation trees survive in `APIResponseError` with bounded raw evidence.
Ordinary diagnostics/reflection redact URLs, headers, bodies and credentials;
explicit unsafe evidence inspectors transfer the logging responsibility to callers.

The first typed descriptors are `DiscordEndpoints.currentUser()` and
`currentApplication()` plus `GatewayEndpoints.bot()` in the optional Gateway product.
DiscordKit provides User/Application owned projections while retaining explicit
partial referenced resources, exact unknown JSON, large string snowflakes and
absent/null/value states. Resource
catalog expansion includes [messages and polls](RESTCatalog.md) and [channels and threads](Channels.md), [guild administration](Guilds.md), and
[audit logs and Auto Moderation](Moderation.md), and [emoji, stickers and soundboard](Expressions.md), and [invites, templates, scheduled events and stages](DiscoveryEvents.md), and [applications, users, linked roles and commands](ApplicationsUsers.md), and [webhooks, interaction responses and voice control](WebhooksInteractionsVoice.md), and [SKUs, entitlements and subscriptions](Monetization.md), and [lobbies and application identity profiles](SocialGame.md);
these initial descriptors do not imply full resource-family parity.

`AssetClient` accepts HTTPS destinations without credential/header customization.
It never attaches API authorization, follows redirects, retries, or uses authenticated
REST budgets. It returns at most its configured byte cap. Custom transports must
honor the same single-send/no-redirect contract.

For avatar decorations the [Discord CDN table](https://docs.discord.com/developers/reference#image-formatting)
lists PNG, JPEG, WebP and AVIF. Supply the desired asset URL; `AssetClient`
neither chooses an extension nor decodes or converts the returned image.
This does not change upload rules or the formats allowed on other CDN paths.

## Shared authority and ordering

Create a `RateLimitIdentity` for an authorization scope and **share it and the same
`RateLimitCoordinator` across clients using that credential**. Across processes,
inject a common atomic `RateLimitStore`; no durable-store dependency is shipped.
The reusable `RateLimitStoreContract` test harness exercises direct and forwarding
adapters through a factory and optional outage hook; consumer backends must run
the same contract plus backend-specific transaction, crash and clock checks.
External adapters must translate process-local instants into a common clock domain,
atomically reserve all applicable quotas and fail closed during outages. Do not
create independent stores after an authority failure. Rotate read scope and invalidate
old snapshots when permissions or credentials change; applicable resource/egress
limits must survive rotation. For unauthenticated requests, share the identity by
outbound IP so the IP global allowance is coordinated. Supply the same `egress` UUID
for shared outbound invalid-request protection across authenticated identities.

The in-process authority partitions credential state across up to eight bounded actors,
with a small aggregate ownership gate. Buckets learn case-insensitive headers,
major-resource identities, relative fractional reset delays and user/shared/global
429 restrictions. Provisional windows are conservative; the initial configurable
50 requests/second is startup policy, not a permanent replacement for server limits.
Documented interaction operations can explicitly opt out of the bot-global limit.
If an exempt operation itself reports an explicit global 429, the store applies that
restriction to normal requests sharing its credential or outbound IP authority.
Other exempt operations continue to bypass ordinary global admission. The reporting
operation's route restriction still applies to that route.
Shared-resource restrictions and invalid-response pressure compose across identities.
The configurable default invalid-response trip threshold is 9,000; the quiet-window
implementation is deliberately conservative relative to Discord's documented limit.

Admission uses bounded cancellable FIFO queues within identity/route/major/class;
blocked partitions cannot stall eligible unrelated identities. Unsafe operations
hold their partition through retries/backoff. Cross-process rate reservation alone
does not serialize application mutations across workers: consumers must assign one
owner/order authority where mutation ordering spans processes. Cancellation removes
queued work. Possible sends never refund quota. Token expiry cannot recall a network
write already in flight, so adapters must honor it before new sends. A response
to a timely send retains its separate caller and exchange deadline.
The shared store retains its original response-observation lease when a shorter
interaction token cutoff governs the send. A response received before that lease
ends can still update rate state after the token stops new writes.

Parked unsafe operations hold FIFO ownership through the entire retry loop. The held count and
byte limits mirror the waiting limits independently, both overall and per identity. Moving a waiter
to a held slot transfers its payload charge atomically. A nested wire ticket uses a separate bounded
count and adds no duplicate payload bytes. `queuedCount` includes both kinds of ticket. Read
`queuedBytes`, `orderedBytes`, `orderedOperationsCount` and `parkedAttemptCount` together. Only active
and admitting wire attempts use the concurrency budget.

Local completion and queue removal notify the oldest eligible waiter directly.
Ordering waiters no longer poll for a released partition. Rate waiters still ask
the shared store for every grant and respect its retry instant. A completion or release
for the same identity also rechecks parked local rate waiters through the
store. A timely distinct bucket confirmation can therefore wake a waiter before its
previous retry bound. A measured zero, unsettled possible debit or shared block still
holds that waiter; the notification itself grants no permission. A local completion
cannot shorten a learned reset or reveal another process's completion. One shared
timer covers queued deadlines and authority retries. While an outstanding sibling
alone prevents discovery, the in-process store requests another check after
`fairnessInterval` (10 ms by default). On each check the store still enforces any
actual depletion, unresolved debit or shared block. The coordinator enforces the caller deadline.
Closing or losing authority wakes queued callers to reject them. Active operations
retain caller ownership and must still finish their cleanup.

Each grant pins its scopes and reserves space for the largest supported response before transport.
A cold exempt callback needs three identity entries: bucket, route alias and a possible explicit
credential-global rejection. That last entry is response capacity only; the callback does not debit
or wait for ordinary global quota on admission. A bot request also needs its global row, but debits
it on admission. A nonempty major needs room for a shared block. Configuring an outbound IP adds
invalid-response accounting and, when applicable, pins the IP-global response row in place of the
bot-global row, even for an exempt reporter. Collocated requirements combine and overlapping owners
share the same keyed credit. Read `metadataCount` and `reservedMetadataCount` together. With three
entries, a second unrelated callback can fail locally with `metadataFull` while the first bucket is
live. No request was sent for that refusal. A different eligible scope can still proceed.

External authorities must make the same guarantee across clients. Fence changes to overlapping scopes
between admission checks and grant publication. Match the full reservation, observe a response once and
retain ownership through finalization. Keep all debits on cancellation. Lost observations require
reconciliation and block further grants. A known 429 head whose body transfer fails
may hide body-only global fields. Premature FIN, a missing chunk end, pre-EOF
cancellation, failed response-head handoff and receive limits require trustworthy
head restrictions plus a conservative 30-day global hold. The submitted unsafe
request remains uncertain and cannot retry. A body that reaches trustworthy EOF but
exceeds bounded JSON parser limits also gets the hold; its complete 429 proves
rejection and reports an API error without retry. With NIO and one shared
`InProcessRateLimitStore`, the event-loop parser marks a final 429 before delivering
the response head. Foundation marks only after
[`URLSession.bytes(for:delegate:)`](https://developer.apple.com/documentation/foundation/urlsession/bytes%28for%3Adelegate%3A%29)
returns its asynchronous `(AsyncBytes, URLResponse)` tuple. The API specifies no
synchronous head callback before that return, so strict pre-return native-head
exclusion is unqualified for Foundation. Its shared fence protects admission from
the first observable tuple return through rate completion. Once either adapter
marks the head, the store refuses new reservations, grant publication and first-write
claims while the body is unresolved. A complete, parseable 429 commits its actual
restrictions and revokes only overlapping pregranted
reservation IDs whose first write has not begun, before releasing the head hold.
Owners on unrelated identity and major scopes remain usable when the restriction
does not affect them. A revoked grant is proven unsent and reports local
`reservationExpired`; caller cancellation wins if it races that refusal. A write
already in flight cannot be recalled. Unreadable evidence latches shared authority
permanently unavailable before releasing the head hold; clearing that pending marker
does not restore admission.
An injected external `RateLimitStore` has no pre-completion head hook in the current
protocol and is not qualified for this guarantee. It needs an explicit shared head fence
or out-of-band integration, plus racing-sibling qualification. Cancellation after
complete-body EOF commits the actual rate fields before returning the caller's outcome.

On pressure the store retires complete identity and major groups only after their debits, pins,
restrictions and any known token lifetime end. Missing lifetime information allows safe idle retirement.
Bounded template hints retain grouping across majors without copying positive quota. The store
compares each retired template with live aliases and rechecks every alias that moves to another hash.
A contradiction discards the hints and requires conservative discovery. A grant that uses a hint
must recheck admission when a conflicting observation is pending or the hint was withdrawn.
A hint can allow one probe. Its possible debit remains charged against plausible sibling windows
until a timely hash confirms where the send belongs. A blank bucket name cannot confirm a mapping.

While a probe is unresolved, the store keeps the sibling group together. If a sibling could have refilled
before the probe finished, its debit stays charged through a full interval from completion or
uncertain release. Contradictory bucket replies and withdrawn hints keep a possible
debit on the existing bounded row. Later sibling observations can extend its applicable
window, while an elapsed sibling window retires that sibling's old charge independently.
Metadata pressure retains the unresolved row through that possible horizon, and another
probe of its own route waits until its bucket association is proven or the horizon ends.
A count without a measured limit expires at its reset even if an owner is still open;
the possible send remains charged once when its bucket is learned. A longer window that
has yet to refill keeps its original horizon. Unrelated majors remain independently eligible.
A completed send carries its open credential-global or egress-global debit into an elapsed window
even when completion observes the reset first. Shared and invalid windows retain their own lifetimes.
See [rate admission and fairness](Scalability.md#rate-admission-and-fairness). Partition skew
may refuse discovery before the aggregate cap. Exhaustion never evicts an exhausted
budget to create new allowance; inability to retain learned restrictions latches the
shared authority unavailable. Operator recovery must preserve/reset only genuinely
expired authority state, rather than silently constructing independent budgets.
Alert on the critical `http.admission.unavailable` event and on
`SchedulingSnapshot.authorityUnavailable` remaining true. Stop new sends that
depend on that coordinator; do not turn its admission back on or retry uncertain
mutations. Reconcile in-flight outcomes and the shared credential, bucket and
global rate restrictions from trustworthy observations. Replace the coordinator
and store only after the replacement has the required unexpired authority state
and all affected clients will use that one shared authority. Replacing one client
with an empty independent store can issue duplicate grants while old limits remain
active.

### Reserve capacity for initial callbacks

The existing initializer keeps one shared active pool. For explicit isolation give two independent
bounded queues and two physical transports the same rate store. For example, an owner with a budget
of 64 active requests and 32 NIO connections (eight per origin) can compose these resources.

```swift
import DiscordHTTP
import DiscordNIOTransport

let clock = ContinuousClock()
let policy = try SchedulingPolicy(reservedInitialRequests: 2)
let store = InProcessRateLimitStore<ContinuousClock.Instant>(policy: policy)
let initial = RateLimitCoordinator(clock: clock, store: store)
let ordinary = RateLimitCoordinator(clock: clock, store: store)
let callbacks = try NIOHTTPTransport(configuration: .init(maximumConnections: 2, maximumConnectionsPerOrigin: 1))
let general = try NIOHTTPTransport(configuration: .init(maximumConnections: 30, maximumConnectionsPerOrigin: 7))
```

Bind the initial REST client to `initial` and `callbacks`, and the continuation and bot clients to
`ordinary` and `general`. Use the same opaque identity for the same interaction token. Close every
body, both transports and both coordinators when their owner exits. Budget both local queues. Idle
channels and caller-held response bodies use real connections. Darwin hosts can likewise split the
total admitted operations between separately owned Foundation adapters.

Only typed initial descriptors, including the validated callback, can spend the two reserved slots.
Their wire attempts use the control class. Manual FIFO holds on the original ordinary ordering key
still cover the whole mutation and every retry.
Ordinary requests retain 62 slots. An arbitrary `control` class, continuation or follow-up gets no
initial privilege. Both shares enforce per-identity ceilings, pressure and all applicable server
restrictions. Shared adapters still work without a spare connection guarantee. For a single active
slot leave the reserve at zero and send competing work through **one coordinator** for fair
serialization. Match that coordinator's total and per-identity active limits to the intended
store limits so it orders the contenders while they wait for capacity. Separate coordinators
share rate decisions but order only their own waiters. There is no FIFO across coordinators.

When a built-in pool refuses an operation before submission, typed REST propagates
`NIOAdapterFailure.capacityExceeded` or `FoundationTransportFailure.admissionRejected` without
automatic retry. Release held bodies and check the pool budget before scheduling more work.

### Retry safety

Retries have finite attempt and exponential-delay budgets. A complete 429 preserves the longest
valid relative delay from `Retry-After`, `retry_after` in the response body and
`X-RateLimit-Reset-After`. All three use the same 30-day validation bound. For a shared or global
restriction identified by the response, using the reset delay is a conservative client policy.
Separate fields and comma-joined values have the same meaning for the supported rate headers.
The in-process authority applies the following rules without parsing arbitrary headers as lists.

| Evidence | Admission decision |
| --- | --- |
| Repeated relative delays | Use the longest valid delay. Ignore malformed competitors and HTTP dates. |
| Scope and global flag | Apply every indicated shared and global restriction. Only an unambiguously shared 429 avoids the invalid-response counter. A 401 or 403 always counts when egress accounting is configured. |
| Remaining and limit | Identical counts agree. A zero wins. Conflicting counts give no new allowance or acknowledgment. Multiple valid limits use the smallest one. |
| Bucket hash | Identical nonblank hashes agree. Contradictory hashes cannot prove separation. Charge the possible debit through each plausible sibling's own applicable window. |

The store tracks remaining allowance, absolute reset and recurring capacity separately. On a
hash change it retains measured bounds from both rows and charges possible sends once, even
without a remaining header. The one-request startup guard cannot become a recurring server
limit. A remaining count expires with its window. The next refill uses a measured limit or
the startup guard. A rediscovery reply missing the hash cannot teach a larger refill, and
a late reset cannot speed up the provisional interval. A later uncontested confirmation
of the current hash can update the refill policy. An older overlapping reply cannot erase
restrictions brought in by migration. A live grant retains its original bucket association
until finalization, so two late replies cannot discard a former hash's zero after another
pending response recreates it.

A late 401 or 403 with zero remaining still exhausts the window. When a late change abandons a
hash, that zero also covers an older request that re-creates the hash. An explicit lower limit
on a late 401, 403 or 429 can tighten a measured bucket. A late reply cannot raise the limit
or supply a cold route with positive refill capacity. A stale 200 cannot teach new allowance.
The authority retains known restrictive headers even if the response body fails.
For any known 429 whose body transfer or bounded JSON parse cannot supply complete rate
fields, it also records the maximum supported global hold and closes shared built-in
admission before another grant.

An eligible retry goes back through admission only after a complete, trustworthy rejection
and available authority. A complete rejection after grant expiry ends the unsafe attempt.
Forced close, inconsistent framing or incomplete transfer keeps a submitted mutation
uncertain, even when its 429 head restricts the store. A complete body rejected by the
bounded JSON parser proves the 429 and reports an API error, with no retry while shared
admission remains closed. A coding name alone cannot explain a length mismatch. See
[HTTP submission and completion](Transport.md#http-submission-and-completion) for decoded
responses and the Foundation evidence boundary. Only explicitly safe operations may replay
transport failures and 5xx responses. Reconcile uncertain mutations before retrying.
Local validation and known HTTP failures remain distinct. Operation deadlines bound admission,
retries, transport and body EOF.

## Coalescing, freshness and bounded ownership

Read reuse is explicitly declared, never inferred from GET. Keys include opaque
authorization identity, method, response type, authentication policy, complete path,
ordered queries, representation headers and eligible materialized body. Keys also
separate the client user-agent, response byte/lifetime/retry bounds, accepted success statuses,
exact endpoint TTL and sorted invalidation tags so a reused result cannot bypass
response limits or satisfy a stricter acceptance/freshness contract. Reuse owners
must only be shared between clients with the same authorization interpretation and
transport backend. Cache snapshots cannot establish current authorization.

`RequestCoalescer` defaults to 128 flights total, 32 per identity, 1,024 subscribers
total and 256 per flight. One cancelled subscriber leaves others intact; the final
subscriber cancels and awaits exchange cleanup. Shared flights have a bounded client
exchange deadline independent of subscriber deadlines. Close awaits owned tasks;
there are no permanently running background loops.
Scoped invalidation matches bounded flight tags and returns `HTTPReadFailure.superseded`
to affected subscribers before cancelling their shared exchange. Disjoint tagged
reads in the same identity and reads in other identities continue. Empty read tags
are unknown dependencies; empty invalidation is broad. Retired physical work
remains charged and joined, so a late completion cannot replace a newer flight.

`ReadCache` is opt-in per descriptor TTL and per injected owner. Defaults are 256
entries/4 MiB payload total and 64 entries/1 MiB payload per identity. LRU eviction,
inclusive monotonic expiry and invalidation fence stale fetch completions.
Request/response no-store/no-cache and response Vary:* prohibit retention; max-age/Expires, Age and
exchange elapsed time can shorten endpoint TTL. Conditional revalidation is not
implemented. These conservative private-cache rules follow
[RFC 9111](https://www.rfc-editor.org/rfc/rfc9111.html). Cache
entries never retain HTTP failures as absence. Successful local writes invalidate
declared tags; observed visibility/scope changes require explicit invalidation.
Untagged entries are conservatively affected by every tagged change. A global
revision fence prevents stale insertion across cache and flight actor handoff.
TTL bounds staleness from unobserved external changes. Every key is capped at 128 KiB,
and invalidation metadata at 128 tags/64 KiB per entry; payload byte counters exclude
that separately bounded metadata and Swift allocator/index overhead.

Fresh cache lookups check the minimum indexed expiry and promote global and
per-identity LRU links without full-cache scans. Each retained entry has exactly one
expiry record and exact identity count/byte charges. Removal erases all memberships
immediately, including repeated replacement; scoped invalidation visits only that
identity's entries. Each expired entry costs logarithmic index maintenance. Index/allocator
memory is separate from the unchanged payload budgets. See the
[Phase 4 record](Tasks/performance-improvements/PHASE-4.md).

The transport, authority, cache and coalescer are separately owned and injected;
a RESTClient never implicitly closes a dependency shared with other clients.
Call coalescer/coordinator close and adapter close after clients finish. Cache has
no tasks; removeAll releases retained snapshots. Counter snapshots expose aggregate
ownership without credentials or per-account labels.
`RESTClient.schedulingSnapshot()` reads its injected coordinator without
starting a request. Coordinator samples identify their own observation time
and saturating sample order; an in-process store also reports current maximum
partition occupancy and learned/pinned/reclaimable row counts. An opaque
injected store leaves unsupported detail nil. Header presence is a boolean,
never a header value. Keep ordinary, initial-callback and continuation
coordinators as separate samples: a shared store does not make their local
queues or physical connection pools identical. The initial callback's joined
submission evidence counts actual possible sends once per adapter handoff,
including a permitted retry after a complete 429; a returned response head
does not create another attempt.
The bot adapter accepts optional ordinary, initial and continuation pool-count
readers from their actual transport owners. An NIO owner can adapt its
`connectionCounts()` active/idle values; no rate coordinator count is a socket
count. Unsupported Foundation or custom adapters leave this sample nil.

Unshared successful exchanges return the decoded value already used to validate
retention; they invoke the endpoint decoder once. Cache hits invoke the current
caller's decoder once. A shared flight validates its bytes before retention and
each subscriber decodes independently. No typed value is shared across callers or
response types. Decoder failures keep their existing sanitized invalid-response
category, and malformed successes never enter the cache. See the
[Phase 2 record](Tasks/performance-improvements/PHASE-2.md).

## Pagination, polling and qualification

`CursorPagination` fetches lazily, preserving operation-selected continuation rules;
it never universally treats a short page as final. Early termination makes no next
request. `PollingOperation` uses caller-defined terminal states, finite poll counts,
injected clocks, cancellation and a shared deadline. Bulk metadata documents concrete
upstream limits without introducing a generic mutation batching API.

Deterministic Swift Testing suites cover wire construction, nullable/unknown fields,
error statuses, request count reduction, shared-worker rate reservations, fractional
windows, cancellation, overload, fail-closed authority and body ownership. Separate
[HTTP load evidence](../Tools/DiscordKitLoadTests/README.md) names measured workloads.
These checks do not establish live Discord conformance, cross-platform qualification,
full resource/event parity, distributed-store certification, or million-socket capacity.
A fixed-working-set 30-minute soak and host-specific allocation traces remain release
capacity gates; no deployment capacity claim is made by this implementation.
