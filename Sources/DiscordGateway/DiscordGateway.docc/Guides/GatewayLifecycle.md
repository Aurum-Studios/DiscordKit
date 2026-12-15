[//]: # "File: Sources/DiscordGateway/DiscordGateway.docc/Guides/GatewayLifecycle.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Owning Gateway discovery, sharding and session lifetime

Use explicit topology, shared Identify authority and bounded heartbeat/resume supervision.

## Overview

### Separate pure state from effects

``GatewaySessionState`` is a synchronous transition reducer. It returns the action the owner should perform and rejects invalid edges without changing state.

```swift
import DiscordGateway

var state = GatewaySessionState()
let connect = try state.apply(.start)
let receive = try state.apply(.connected)
let authenticate = try state.apply(.hello(resumable: false))
let ready = try state.apply(.ready)
assert(connect == .connect)
assert(receive == .receive)
assert(authenticate == .authenticate(resume: false))
assert(ready == .receive)
assert(state.phase == .ready)
```

This example opens no connection. ``GatewayShard`` owns actual injected socket work and applies generation fences around reconnects. Constructors remain inert; the run owner starts and supervises work and stop closes it.

### Discover before allocating sessions

``GatewayEndpoints`` exposes authenticated discovery, and ``GatewayDiscovery`` validates the recommended shard count and session-start limit. Choose a fixed subset of indices and a finite local maximum. Public bot identity, topology generation, shard index and shard count form a complete source identity.

All workers for a bot credential share startup admission and opcode authority. Identify consumes server allowance before the write and is not refunded after uncertain submission. Resume follows its distinct retained-session path. A failed dial before any socket is established keeps the validated session ID, sequence and Resume URL, so bounded replacements still target Resume. An established generic socket continues to require fresh Identify after close; explicit invalidation and close codes 4007/4009 retain their existing reset rule. A discovery reset is not an indefinitely recurring replenishment timer; refresh current discovery when required by the coordinator.

``GatewayShardSnapshot/awaitingReadyFor`` measures time since a successful Identify
or Resume adapter write while that generation awaits READY or RESUMED. Heartbeat
ACKs alone leave the phase identifying or resuming and do not trigger another
Identify or replenish its start allowance. Call
``GatewayShardSnapshot/isReadinessDelayed(after:)`` with a positive threshold
for an operator alert; equality qualifies. Before write, after readiness, and
at retirement the age is nil. A quiet ready shard therefore stays ready with
no waiting age, while reconnecting and draining shards report degraded state.
The snapshot is sampled, so inspect live ownership again before admitting work.

Use one lease authority to prevent duplicate shard ownership. Distributed workers need a common atomic, fail-closed store with expiry and fencing. Before changing shard count/topology, drain old owners explicitly; assigning another generation label alone does not stop an old socket.

The shard renews by half of the issued ticket's actual remaining lifetime when
that is shorter than the configured half-life. While a renewal is in progress,
local frame, heartbeat and application fences wait for its replacement and
validate it before work continues. A late old-ticket validation retries only
after that run's exact replacement. Inclusive old-ticket expiry withdraws
READY and wakes waiters even when a store has committed N+1 but has not yet
returned it. Stop joins that store call and releases the committed ticket;
an unresolved remote commit remains a visible handoff failure. Injected
`ShardLeaseStore` implementations must return a committed replacement after
cancellation or compensate it before throwing. The in-process store and
scripted peers establish local behavior; external coordinators need separate
qualification.

### Keep control work independent

The shard bounds received envelopes, queued bytes, pending requests and sends. Heartbeats, acknowledgements and connection supervision do not run through user handlers or cache I/O. Missing heartbeat acknowledgement, invalid sessions, reconnect requests and close codes select documented bounded recovery rather than an infinite retry loop.

At the first terminal signal, the current shard generation withdraws READY and
invalidates trusted interaction admission before awaiting a peer-code lookup,
socket close or child join. Correlated waiters receive disconnection with any
bounded partial observations. A queued raw event remains available for
inspection, but it cannot authorize new business work after retirement.
Stop wakes a held dial or retry sleep and joins the losing child. A dial
winner stays locally owned through that join: cancellation or Stop before
shard adoption closes and joins it, and a late dial result after Stop is
closed before the race returns. An already submitted application write
retains its existing uncertain delivery status.

``GatewayCloseDisposition`` classifies authentication/configuration errors as fatal, invalid-session/normal closures as requiring Identify and other recoverable closures as candidates for Resume when retained state permits it. Do not restart a fatal configuration unchanged or reset shared quotas by constructing new authorities.

### Choose a reconnect budget explicitly

``GatewayShardConfiguration/reconnectBudgetPolicy`` defaults to ``GatewayReconnectBudgetPolicy/totalRun``, preserving the finite replacement-attempt budget for one run. An explicit ``GatewayReconnectBudgetPolicy/afterHealthySession(minimumDuration:minimumScheduledHeartbeatACKs:)`` can renew retries and backoff after a qualifying same-generation session, only when its next failure is recoverable. Health time stops before cleanup; disconnected time and unrelated ACKs cannot qualify it. Fatal failures, ownership loss, coordinator failures, malformed input and overflow remain terminal. See <doc:GatewayReconnectBudgets> for the conservative ACK evidence rules and an opt-in configuration example.

### End ownership explicitly

Cancellation must stop discovery/connect/read/write work, close the active connection and release leases before handoff. Inspect the run task's failure after shutdown, because cancellation of a sibling does not make another cleanup failure irrelevant. Sessions and credentials can be sensitive; snapshots and ordinary error descriptions avoid exposing them.

Use [GatewayBot](https://github.com/CarsonAurum/DiscordKit/tree/main/Examples/GatewayBot) for complete host composition, and the [Gateway contract](https://github.com/CarsonAurum/DiscordKit/blob/main/Docs/Gateway.md) for protocol bounds and recovery behavior. Local scripted peers validate state ownership; they do not establish live Discord or fleet qualification.

## Observe admission and joined shutdown

Pass an optional DiscordTransport `OperationTiming` to the dispatcher to separate
local retained-queue residence from shared-authority admission. Local queue timing
excludes earlier private-hub residence. Enabled timing retains only numeric offsets
under the existing event bound; nil keeps the original pending-event storage and
adds no timing-clock read, task or scope. The whole-run joined sample is emitted
after children and the subscription close; a cancelled outcome proves that milestone
and does not isolate cancellation overhead. FIFO, shard ordering, concurrency,
backpressure and cancellation ownership remain unchanged.

An independent `DiscordLogging.DiscordIntervalTiming` can also be supplied to the
shard and event hub. It observes actual supported-JSON receipt/decode, retained
ingestion and per-subscription residence, confirmed-write heartbeat ACK,
reconnect-ready and joined cleanup. Direct waiter delivery has no retained queue
interval. The reconnect interval begins after the previous generation has joined
and passed retry eligibility, immediately before the bounded retry wait. The
shard's reconnecting phase begins earlier, at the first terminal signal, so
readiness is already withdrawn while cleanup joins. The interval ends at
accepted READY/RESUMED and excludes the previous generation's shutdown. Frame
timing cannot establish earlier kernel/network arrival. These
hooks preserve control-lane independence and private interaction receipt trust.
