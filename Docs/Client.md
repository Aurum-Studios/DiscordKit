<!--
File: Docs/Client.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Consumer client, state and event delivery

Implemented **2026-10-16** for the existing REST/Gateway **v10** JSON session.
`DiscordClient` and `DiscordCache` are independent SwiftPM products. The umbrella
exposes `BotClient`, `BotConfiguration` and `EventHub`. REST-only adoption remains
independent of Gateway, cache, client, handlers and concrete transports.

## Construction and lifetime

`DiscordClient` construction stores dependencies and starts no network operation or
task. `run()` reserves one shared client slot before discovery, fetches current
`GET /gateway/bot` data, validates the selected topology, reserves its raw queue
ceilings and supervises all selected shards and ingestion children. Package-owned
split interaction intake additionally reserves an equal-sized ordered queue for
each selected shard. The caller supplies explicit intents, a token matching the
public bot ID, services, transport,
clock, leases and authorities. Privileged intents still require Discord approval.

`shutdown()` is idempotent and awaits discovery cancellation, socket close, child
completion, lease release, subscriber cleanup and the optional owner cleanup.
Cancelled shutdown callers cannot abandon shared cleanup. Noncancellation cleanup
failures remain visible through `run()`, including when another child cancelled
first. Await that run to inspect the failure before a worker handoff. A stopped or
failed client cannot run again; construct another client while retaining shared
admission authorities. Shutdown before run performs no discovery or leasing.

The client owns its active socket connections. Injected REST transports, rates,
caches and connectors may be shared; they close only through an explicitly supplied
cleanup closure when the client owns their complete lifetime. Cleanup and refresh
loaders must cooperate with cancellation. A state reducer or owner cleanup callback
must not await shutdown of its own run. Handler tasks are separate consumers and may
call shutdown.

`ClientAuthority` retains one startup ledger and opcode authority for one bot
credential. Reuse it across client instances and topology handoffs; discovery does
not reset consumed budgets. Share external startup/opcode coordinators and lease
stores across processes. Coordinator failure never creates replacement independent
budgets. Rotate cache identity when credentials change. `ClientResourceBudget` can
be shared across bot identities; defaults reserve at most 16 clients, 256 actual
sessions, 32,768 reserved events and 1 GiB of reserved envelope bytes across raw
and any selected ordered queues. A split client charges twice its configured
per-shard raw event and byte ceilings before startup; a failed topology resize
leaves its previous reservation intact. These are local
admission limits, not measured deployment capacity or Discord quotas.

`snapshot()` exposes client phase, per-shard phases/generations/sequences, resume
availability, pending requests/writes and queue accounting without secrets. Shard
snapshots are sequential observations; readiness may change immediately afterward.
The client sample has its own run generation, monotonic offset and saturating
sample sequence. It reports raw and additional split ordered queue counts/bytes,
the oldest available unprojected receipt age, last successful reducer duration,
accepted private offers and completed public publication **calls**. Private
delivery, ordered transfer, reducer and public-subscriber overflow counters
remain separate. A public call may deliver to zero or several subscribers;
the overflow counter counts calls that terminated at least one subscriber,
not terminated copies. These are sequential actor reads, not an atomic view
of all shard queues. A nil age means empty or unavailable input provenance,
never an inferred zero wait.
`send`/`request` use explicit local shard indices and the existing typed Gateway
admission/correlation contracts. `services.execute` accepts every typed REST
descriptor before or after Gateway readiness. Models remain independent values.

## Broadcast subscriptions and handlers

Subscribe to `client.events` before `run` to receive initial events. Every
subscription owns its own queue. Default limits are 128 events/1 MiB per subscriber,
64 subscribers, 4,096 queued copies and 16 MiB per hub. Inject one
`GatewayEventHubAuthority` across hubs to impose process aggregate limits. Queue
bytes count each retained envelope copy; events already transferred to consumers
are consumer-owned and outside queue accounting. First-created subscribers have
priority when aggregate admission is exhausted.

The authority maintains creation order and exact per-hub counters, so publication
visits only that hub's subscriptions and actual evictions; snapshots and capacity
checks do not rescan other hubs. Actor-owned circular queues release consumed
payloads immediately, grow within the effective individual/hub/shared count limit,
and free slot storage when empty. Queue slots, subscriber/order metadata and
allocator overhead are additional to the envelope-byte accounting above; live
queues can retain their bounded slot high-water capacity. See the
[phase 3 record](Tasks/performance-improvements/PHASE-3.md) for evidence and limits.

Default overflow terminates only that subscription with
`resynchronizationRequired`; it discards queued data and retains a bounded terminal
metadata slot until observed, cancelled or finished. `.dropNewest` and `.dropOldest`
are explicit lossy alternatives. Abandoning an iterator requires `cancel()`. A
suspended cancelled `next()` removes its queue; overlapping iteration on one
subscription fails rather than accumulating waiters. `finish()` permanently closes
admission, terminates subscriptions and awaits racing registrations.

Publication never runs user callbacks. Per-shard publication order survives; no
global order, completeness, durable delivery or exactly-once guarantee is offered.
Discord itself documents eventual consistency and missing/duplicate events in its
[API reference](https://docs.discord.com/developers/reference#consistency).
Raw `GatewayShard.nextEvents` is a single-consumer ingestion adapter, not broadcast;
do not mix it with `drainEvents`. It retains only one coalesced wake-up signal and
rejects overlapping consumers. The client is its sole owner.

The package-owned split interaction path has one raw intake child and one ordered
projection child per opted-in shard. Intake reserves one event and its exact
envelope bytes in the extra queue, offers an authenticated interaction to the
private receiver, then commits that entry for projection. The projection child
processes committed entries in arrival order and publishes public copies once.
An active projection and an uncommitted private offer count toward the same
per-shard 128-event/4-MiB defaults. Failure or Stop invalidates private
admission, closes the queue and joins both children; normal input completion
drains committed entries before exit. The control reader never runs projections,
callbacks or REST work. The existing serial path remains the compatibility
behavior until the separate deadline-aware policy opts into split intake.

Every private split interaction carries a run-local predecessor ordinal and a
read of completed projection and current socket generation. Completion advances
only after projection and public publication; public copies have no admission
capability. Socket receipt age still includes raw and private queue residence.
An interaction received before READY or RESUMED is projection-only under split
intake, even if its sequence is greater than the prior session's. The client
records the fixed `recoveryAgeUnknown` reason and never offers that event later.
This keeps the dependency direction explicit: trusted socket receipt feeds
private admission, while ordered projection feeds public observations and
state-dependent application work. The latter must wait for its predecessor or
refuse under the later deadline policy; it must not use stale projected state.

## Diagnose continuity by owning queue

The limits below are independent. Each failure closes only its stated owner;
increasing a later queue does not repair loss at an earlier one.

| Boundary | Closed failure or diagnostic | Result |
| --- | --- | --- |
| NIO receive buffer, eight messages or 1 MiB payload | `NIOAdapterFailure.capacityExceeded` for count, `.messageTooLarge` for bytes; direct wire stage | The socket closes; Gateway may make a bounded reconnect. Its eventual `retryLimitExceeded` does not identify the earlier wire cause. |
| Raw shard queue, 128 events or 4 MiB | `GatewayFailure.eventCapacityExceeded`; `raw_queue` stage | Terminal run continuity loss; no replay. |
| Split ordered transfer, an additional 128 events or 4 MiB | `OrderedProjectionFailure.capacityExceeded`; `transfer` stage | Closes the queue, invalidates private admission and joins intake/projection. |
| Injected reducer | `OrderedProjectionFailure.projectionFailed`; `projection` stage | No public copy of the failed event; both children join. |
| Trusted private subscriber | `GatewayEventDeliveryFailure.resynchronizationRequired`; `private_delivery` stage | Ends this client owner without relabeling the failure as malformed input. |
| Public broadcast subscriber | The same `resynchronizationRequired`; `public_subscription` stage when observed by the event child | Only that subscription loses continuity; another subscriber may continue. |
| Invalid Gateway input | `GatewayFailure.invalidPayload`; `invalid_input` stage | Terminal protocol/input failure, separate from reducer and queue pressure. |

`BotFailureStage` names the fixed source boundary only when its typed error and
supervised owner prove it. Unknown private receiver failures become
`ClientFailure.privateReceiverFailed`; arbitrary error text never enters
diagnostics. `OrderedProjectionFailure` is package-only; external hosts use
the fixed diagnostic stage/category rather than naming that internal type in
their own source. A source-level wire error is visible at the NIO adapter. The
Gateway retry budget can replace it with `retryLimitExceeded`, so runtime
diagnostics retain the observing client stage rather than inventing a wire
cause. Reconcile remote state and start a new owner after terminal continuity
loss; public subscription resynchronization requires a fresh subscriber.

Ordered projection claims public publication while its run is valid. A racing
close invalidates new claims immediately. One copy already claimed can finish
its nonthrowing hub publication, but the client joins that child and releases
its retained bytes before reporting the continuity break. No later event is
claimed or replayed after closure.

`GatewayEventHandlerDispatcher.run` owns callback tasks in a structured group. Its
default caps are four concurrent handlers and 128 retained events/4 MiB including
active and pending work. Callbacks execute serially per complete shard identity;
different shards may overlap. A hot shard can fill the bounded lookahead and apply
backpressure to this subscription. Other subscribers and Gateway control work remain
independent. A shared `GatewayHandlerAuthority` bounds aggregate running callbacks
and FIFO permit waiters across dispatchers. Callback errors propagate to the owner;
concurrent completed side effects are not rolled back. Reentrant and MainActor
consumers are exercised deterministically.

Shared permit handoff clears consumed continuation slots and periodically reclaims
the consumed prefix. Cancellation still searches the bounded live suffix by
invocation identity. Allocated slot capacity can retain its bounded high-water
mark. The dispatcher's pending lookahead preserves its first-eligible-shard policy;
the default concurrency and retention limits remain four and 128 events/4 MiB.

## Optional entity projections

`EntityCache` imports models/core/bits and never Gateway, HTTP or concrete adapters.
One shared cache actor enforces aggregate limits across scopes. Scope equality
includes an opaque credential-generation label, exact intents and a visibility
generation. Per-identity limits include every intent/visibility partition. Rotate
visibility generation for fresh client sequence domains; the bridge uses local
socket generation and shard sequence within one client. A resumed session or a
replacement client must never make an old cached snapshot authoritative.

| Policy | Aggregate entries/bytes | Per-identity entries/bytes | Maximum TTL |
| --- | --- | --- | --- |
| `.noCache` | zero retained | zero retained | explicit reads only |
| `.minimal` | 64 / 256 KiB | 16 / 64 KiB | 30 seconds |
| `.bounded(CacheLimits)` defaults | 1,024 / 4 MiB | 256 / 1 MiB | five minutes |

Larger retention is opt-in through finite limits. TTL is positive and at most 30
days, expires inclusively and is pruned lazily. LRU eviction applies both per
identity and globally. Accounted bytes include serialized JSON, field metadata and
scope/key sizes; Swift heap/index/task/allocator overhead requires actual RSS
measurement. A missing, expired, evicted or oversized value yields a miss or an
explicit not-retained result; the cache never grows to satisfy a desired working set.

Fresh lookups check the earliest retained expiry and promote exact global and
per-identity LRU links without scanning the working set. One indexed expiry record
per retained entry is removed immediately on replacement, expiry, invalidation or
eviction. Identity count/byte and admitted-refresh counters are exact. Each expired
entry costs logarithmic index maintenance; broad projection and
event invalidation still inspect bounded retained state. Serialization for byte
charging remains part of writes. These indices bound logical metadata cardinality;
array/dictionary capacity and allocator overhead remain separate memory costs.
See the [Phase 4 record](Tasks/performance-improvements/PHASE-4.md).

Snapshots record provenance, completeness, redacted fields, nullable fields,
availability/deletion and optional source ordering. Sparse patches preserve omitted
fields; explicit null is accepted only for declared nullable keys. Nested JSON is
replaced as a unit. Redaction removes old values. Duplicate/stale observations are
ignored while bounded ordering evidence remains retained. Eviction/expiry may remove
that evidence. Child arrays are not silently treated as complete guild state.
An available sparse patch that may inherit prior fields or completeness retains the
older snapshot's deadline when it is sooner than the patch's TTL. At inclusive
expiry the old snapshot cannot confer completeness; a full replacement starts a
new freshness window. Repeated topic-only updates therefore do not renew an
unobserved channel name. Applications can request a joined explicit refresh for
required fields after that deadline.

The Gateway reducer projects selected guild, channel/thread, member, role, user,
message and interaction observations. Unknown events remain available in broadcast
but are ignored by this optional reducer. Guild unavailability and removals clear
child projections and retain explicit tombstones. Protected message data is
conservatively redacted without MESSAGE_CONTENT; explicitly supplied usable exception
data can satisfy reads without a redundant fetch. These JSON projections are partial
and do not expand typed child-resource parity. See the current
[Gateway events](https://docs.discord.com/developers/events/gateway-events) contract.

`refresh` uses eligible fresh event/interaction data first. Otherwise equivalent
explicit scoped reads share one loader. Defaults cap 32 aggregate/eight per-identity
refreshes and 512 aggregate/128 per-refresh waiters. Overload fails immediately;
there is no automatic refresh loop. Cancelling one waiter preserves the others;
the last cancellation and `close()` await loader cleanup. Loader errors are not
cached. A conservative global revision prevents any older fetch completion from
overwriting newer accepted state/invalidation, including after eviction. Unrelated
observations can supersede a fetch; callers decide whether to retry explicitly.

Observed role/member/overwrite/ownership changes, guild loss/unavailability and
channel deletions invalidate the identity's other visibility projections.
`ClientCacheProjection.services` invalidates every partition
of that identity before and after local writes, including failed/ambiguous outcomes.
Direct `RESTClient` calls require explicit entity invalidation; HTTP response-byte
reuse retains its separate existing invalidation policy. Unobserved changes remain
possible until TTL or explicit revalidation. Cached data never establishes current
authorization. `EntityCachePersistence` is an opt-in adapter contract; no persistence
or disk I/O happens implicitly, and monotonic expiry cannot survive process restart.

## Permission resolution

`PermissionResolver` is synchronous and accepts explicit independently acquired guild,
member, channel and parent-thread facts. It unions arbitrary-width role bitsets,
recognizes owner/admin bypass without inventing a finite all-bits mask, applies
everyone/aggregate-role/member overwrites in order, then thread and implicit-denial/
timeout rules. Unknown high bits survive the supported calculation within finite
input bounds. Defaults cap 1,024 roles/overwrites, 65,536 bits per supplied mask and
1,048,576 supplied bits in total.

Missing ownership, roles, timeout state, complete overwrites, thread parent/member/
lock/archive facts, unsupported kinds or obfuscated metadata return a typed
indeterminate reason. An empty set of known permissions is distinct from unknown.
The caller supplies timeout state at its chosen instant and coherent source
freshness. The result models permission bits, not every endpoint-specific prerequisite,
account restriction or Discord's current authorization decision. Sources verified
2026-10-16: [Permissions](https://docs.discord.com/developers/topics/permissions),
[Threads](https://docs.discord.com/developers/topics/threads) and the
[change log](https://docs.discord.com/developers/change-log), including channel
obfuscation announced 2026-08-12 for mandatory behavior on 2026-11-16.

## Example and validation

The independent [Gateway bot example](../Examples/GatewayBot/README.md) starts,
receives READY, calls a typed service and awaits cleanup. Build it without real
tokens or authenticated calls. The separate [load harness](../Tools/DiscordKitLoadTests/README.md)
records actual RSS alongside accounted cache bytes. Local scripted tests and
measurements do not establish live Discord behavior, distributed storage conformance,
other-host/device runtime, background execution or production deployment capacity.

## Optional lifecycle timing

`DiscordClient` accepts a default-nil `intervals` observer from DiscordLogging.
It observes initializer-body construction, actual shard discovery/preparation,
per-event ingestion/projection/publication, accepted-run entry to the local-ready
milestone, complete joined lifecycle and each caller's awaited shutdown. Caller
dependency allocation and the actor hop before `run` are excluded from owner
intervals. Local-ready timing never establishes live Discord qualification.

`EntityCache` accepts the same independent default-nil observer for owner lookup,
sparse apply, event projection, explicit invalidation, refresh callers and actual
shared loader invocations. Runtime products retain their existing dependency
boundaries. Nil observers read no instrumentation clock. Applications own sinks
and storage; callbacks must remain prompt, concurrent-safe and nonrecursive.
The [phase 7 suites](Tasks/latency-timing/PHASE-7.md) wrap cache calls before their
actor hop and keep caller, owner and loader populations distinct. Never subtract
histogram percentiles to manufacture actor queue residence or a waterfall.
