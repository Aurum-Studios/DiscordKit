[//]: # "File: Sources/DiscordHTTP/DiscordHTTP.docc/Guides/RateLimitsRetriesAndReuse.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Coordinating rate limits, retries and read reuse

Share server authority across consumers and reduce requests only where the descriptor allows it.

## Overview

### Admission follows credential, route and resource

``RateLimitCoordinator`` learns bucket headers and composes credential-global, route/major-resource, shared-resource and egress restrictions. Startup limits are conservative configuration, not permanent replacements for server-reported limits. FIFO queues and metadata are finite. Cancellation removes queued work; a possibly submitted request does not refund quota.

Unsafe operations retain their ordered partition through retry and backoff. Sharding does not increase REST quotas. Cross-process atomic quota reservation is insufficient to serialize business mutations; assign one ordering owner when multiple workers can update the same resource.

Waiting and held ordered work have independent count and payload ceilings derived from the queue
settings. A parked retry consumes no active wire slot. Its nested ticket does not double-charge
the payload. Watch ``SchedulingSnapshot/orderedBytes`` alongside ``SchedulingSnapshot/queuedBytes``.

For opt-in initial headroom use `try SchedulingPolicy(reservedInitialRequests: 2)` on **one shared
store**. This leaves 62 default active slots for ordinary requests. Give the initial and ordinary
coordinators their own bounded transports within the host connection budget. Only typed initial
callbacks may use the reserved share. Public scheduling labels, edits and follow-ups remain ordinary.
At a one-slot limit use zero and a common coordinator for fair serialization. Match its
active limits to the intended store limits, including per identity. Independent coordinators
order only their own waiters. Shared quotas, per-identity ceilings and metadata
pressure still apply. Before submission, typed REST returns the adapter's pool refusal directly,
without retrying.

Local ownership release notifies the oldest eligible waiter without an ordering poll. One shared timer covers queued deadlines and shared-authority retries. A retry that is already eligible when that timer starts wakes immediately and rechecks the authority; it does not wait for the queue deadline. A completed request also rechecks parked callers on its identity, because a timely distinct bucket can remove a provisional sibling hold. Each caller still re-enters the shared store before sending; a measured zero or uncertain debit remains binding. ``SchedulingPolicy/fairnessInterval`` bounds minimum authority retry spacing, including rechecks for changes outside this coordinator. Close wakes queued callers to reject them while active operations retain cleanup ownership.

Include response capacity in the metadata budget. A new exempt callback can need two rows even before its
first response. While those rows are live a three-row partition cannot fit another cold callback.
``SchedulingSnapshot/reservedMetadataCount`` reports promised growth beyond committed entries.
A local ``RateLimitFailure/metadataFull`` refuses the attempt before submission. External authorities
must pin all applicable scopes until completion, reserve alias and restriction growth together and
reject duplicate completion without touching the live owner.

An unavailable store fails closed. Do not respond by creating an independent fresh coordinator that forgets restrictions. External stores must translate clock domains, reserve applicable quotas atomically and survive crashes without minting allowance. Run the reusable `RateLimitStoreContract` test harness and backend-specific transaction/failure tests.

### Replay only documented safe operations

``RetryPolicy`` bounds attempt count and backoff. Explicit 429 rejection passes through learned admission again. Transport failures and 5xx can replay only descriptors marked safe. Unsafe ambiguous sends and unsafe 5xx return an indeterminate result, even for a familiar PUT or DELETE; HTTP method alone does not prove safe replay.

For a complete 429, the in-process store uses the longest supported relative delay in the body or
headers. If the response identifies a shared or global restriction, the store applies this delay to
that scope as a conservative client policy. A stale response may extend a block while its evidence
cannot shorten the learned replenishment interval or provide positive quota. A late bucket
change preserves the later reset and tighter limit even with a missing remaining count. A zero
on a late 401 or 403 can still exhaust the window. The store evaluates repeated numeric delays
individually, including fields combined by URLSession.
Body-derived delay and global fields are parsed within the client's configured response-byte
limit. If cancellation arrives after a proven body end during cleanup, the complete restriction
is committed before the caller receives its cancellation outcome. A known 429 with incomplete
body transfer contributes trustworthy head fields plus a conservative 30-day global hold.
The same hold applies when the complete body exceeds bounded JSON parser limits; that body
still proves rejection and reports an API error without retry. With a built-in native
adapter and one shared in-process store, the final 429 head synchronously holds new reserve, grant-publication and first-write claims until body
observation applies actual restrictions from a parseable body or unreadable evidence
latches shared authority unavailable. A complete restrictive 429 revokes affected
pregranted reservation IDs whose first write has not begun before releasing the head
hold. Unrelated identity and major scopes remain usable when unaffected. Revocation
reports a proven local `reservationExpired`, unless caller cancellation wins the race.
Already in-flight writes cannot be recalled. An unreadable-body failure permanently
latches shared admission unavailable even after its pending-head marker is removed. The current
injectable `RateLimitStore` protocol has no pre-completion head hook; external stores
need an explicit shared head fence or out-of-band integration and racing-sibling
qualification before claiming the same protection.

Identical repeated bucket, count, scope and global fields keep their meaning when a native
adapter combines them. Conflicting scopes retain each indicated restriction. A zero remaining
count takes precedence and disagreement cannot grant credit. Conflicting bucket hashes hold
the possible debit through each applicable sibling window for that identity and major.
An overlapping response can extend one of those windows. Outstanding requests retain their
admission-time association until their own response has settled, so a late alias move cannot
reopen a former hash that still carries a zero. A count-only window can expire while its
owner is open; its possible debit remains charged once across a measured merge.

A forced close, unverified encoded length or oversized response leaves an unsafe submission
uncertain. For any known 429 with incomplete body transfer, REST retains trustworthy head
restrictions, adds a conservative 30-day global hold and closes built-in shared admission
before another grant. Missing chunk end, pre-EOF cancellation, failed head handoff and receive
bounds leave the unsafe request uncertain and unable to retry. A complete body that exceeds
bounded JSON parser limits also gets the hold and shared closure, but proves rejection and
reports an API error without retry. Cancellation after complete-body EOF commits actual
rate fields before returning. External stores must bind the hold across clients and fail
closed until reconciled. An interrupted upload fails before either native adapter claims
submission, even if its first chunk was valid.

A deadline bounds admission, backoff, transport and body EOF. An expiry or cancellation after possible submission cannot recall network bytes. Preserve that uncertainty in application state and reconcile against a fresh authoritative read.

### Opt into reuse with exact authorization scope

``RequestCoalescer`` shares one eligible in-flight read among subscribers. Cancelling one subscriber preserves others; the final subscriber cancels and awaits the exchange. A shared flight has a finite exchange lifetime independent of one subscriber's shorter deadline.
Each flight carries the endpoint's bounded resource tags. A successful local write
supersedes only intersecting reads in the same authorization identity. Empty or
over-budget read tags mean unknown dependencies and are affected by every scoped
invalidation; empty invalidation affects every read in that identity. A superseded
subscriber receives ``HTTPReadFailure/superseded`` after its flight is detached,
while the old physical exchange remains capacity charged until it finishes. Caller
cancellation and coalescer close retain their distinct outcomes. Mutations are never
replayed to recover a displaced read.

``ReadCache`` stores successful response bytes only when a descriptor supplies a TTL and the host injects a cache. GET alone does not enable reuse. Keys include opaque authorization identity, path, ordered queries, representation, response type and relevant execution/freshness bounds. Streaming bodies cannot enter reuse keys. Share reuse owners only across clients with the same authorization interpretation and transport backend.

The default coalescer caps 128 flights and 1,024 subscribers in aggregate. The default read cache caps 256 entries and four MiB of payload, with smaller per-identity bounds. Those limits describe local retained work, not deployment capacity. Cache directives and response age can shorten endpoint TTL; conditional revalidation is not implemented.

### Invalidate when observations change

Successful local writes invalidate declared tags. Explicitly invalidate when permissions, credentials, visibility or externally observed state changes. Rotate read scope on credential changes. TTL bounds unobserved staleness, and cached bytes never prove current authorization. HTTP response caching and DiscordCache entity projections have distinct ownership and invalidation policies.
Completed untagged entries also have unknown dependencies and are removed by any
tagged change in their identity. Cache revision fencing remains global: an unrelated
invalidation can conservatively decline an in-progress cache insertion without
cancelling that caller's live read.

### Test request reduction and failure boundaries

Use injected peers and clocks to assert one send for concurrent equivalent reads, independent cancellation, expiry, invalidation racing completion, finite retry counts, fractional reset handling, blocked unrelated identities and fail-closed outages. Assert actual send counts and released body ownership rather than merely observing a returned value.

### Retain learned headroom without refunding sends

After metadata retirement, a route probe with a possible shared debit stays charged through its
learned siblings' applicable reset. When a probe spans the earliest possible refill, its
debit covers a full possible interval from the time it joins. Only a timely, nonblank hash
confirms the mapping. A completed request also carries open global ownership into
an elapsed credential or egress window, even when no competing caller has refreshed that window.

A moved alias invalidates a contradictory retired hint, including when a sibling reports the
change. A grant that depended on that hint rechecks admission if the move is pending
or the hint has been withdrawn. A hint can allow an initial probe. Until a timely hash
confirms the bucket, its possible spend still covers the applicable sibling windows. While an
outstanding sibling alone prevents discovery, the authority schedules a bounded recheck after
one ``SchedulingPolicy/fairnessInterval``. A settled uncertain debit or genuine block still
holds through the applicable reset. A late zero also protects a former hash that an older
response brings back.

External authorities can report committed rows and separate response capacity through a
``SchedulingSnapshot`` initialized with `reservedMetadataCount`. The original initializer remains
available and reports zero reserved rows.

A consumed provisional startup token is distinct from learned exhaustion and an
explicit 429 restriction. Discovering another route alias does not import its
startup zero into an existing bucket. Migration retains the longer measured interval and
the smaller measured limit independently of remaining counts. A count expires with its
window. An unresolved probe cannot teach positive refill capacity. A late response may
lower an existing limit but cannot raise it or seed a cold route with spare quota.
An overlapping reply cannot undo the merged bounds. Every possible send not acknowledged by its
own valid remaining header stays charged across alias migration, including
uncertain or not-sent release under the existing no-refund contract. The bounded
store uses scalar counters, not a new send-history registry. Proven elapsed
windows roll before completion metadata is merged. Admission time cannot prove
the server window of a delayed response; ambiguous or out-of-order observations
may conservatively lower allowance or retain a later reset. Existing credential,
major-resource, shared-resource and egress protections and metadata ceilings apply.

### Observe exchange and subscriber ownership

The optional `OperationTiming` observer from DiscordTransport separates rate
admission, headers, body EOF/close, coalesced subscriber wait and joined execution.
A successful headers sample says nothing about final API success. Shared flights
emit one set of wire samples; individual subscribers have independent waits.
Omitting the observer adds no timing-clock reads, tasks or registry. A sink must
be prompt, thread safe and bounded; only fixed categories and numeric durations
are supplied. Timing never changes retry, deadline or single-send policy.
