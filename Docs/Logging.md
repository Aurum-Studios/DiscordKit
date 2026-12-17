<!--
File: Docs/Logging.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Semantic logging and trace diagnostics

DiscordKit uses Apple's [SwiftLog](https://github.com/apple/swift-log) for Swift
runtime diagnostics. Select `DiscordLogging` for the shared entry point and native
`Logging` APIs; select `DiscordLogHandlers` separately for owned output backends.
SwiftLog 1.16.1 is the minimum and resolved version for this change. `DiscordLogging` and existing runtime owners
never bootstrap SwiftLog, open outputs or change process-wide log configuration.
Existing diagnostics, typed errors, cancellation and resource ownership stay authoritative.

The same independent foundation also exposes opt-in detailed runtime intervals through
`DiscordIntervalTiming`. REST, Gateway shard/hub/dispatch, signed ingress, command routing and interaction response owners accept
an `intervals` option independently from scalar `OperationTiming`. See the
[runtime interval guide](../Sources/DiscordLogging/DiscordLogging.docc/Guides/RuntimeIntervals.md)
and [Phase 2 boundaries and evidence](Tasks/latency-timing/PHASE-2.md). The application
owns the synchronous sink, any bounded retention, and its lifetime. Diagnostic UUIDs
and numeric interval IDs remain separate; scalar samples supply no historical endpoints.

Select `DiscordLogHandlers` for optional bounded timing aggregation, fixed SwiftLog
timing records, sampled NDJSON/local timeline export and Apple signposts. These
adapters start no tasks and bootstrap nothing. Join producers, close capture and
export on the application's output path. Numeric aggregation/capture perform no
file output; logging/file/profiler callbacks have synchronous cost and stay outside
realtime audio callbacks. See [timing output ownership](../Sources/DiscordLogHandlers/DiscordLogHandlers.docc/Guides/TimingOutputs.md),
the [overhead executable](../Tools/DiscordTimingBenchmarks/README.md) and
[Phase 3](Tasks/latency-timing/PHASE-3.md). Existing logging scopes retain their
UUID/context work when trace is filtered; no fast-path change is included.

For reproducible workloads and report interpretation, start with the
[measurement guide](Measurements.md). The
[timing output recipes](../Sources/DiscordLogHandlers/DiscordLogHandlers.docc/Guides/TimingOutputs.md)
cover aggregate-only recording, a correlated operation, bounded slow-operation
inspection, trace files and Apple Instruments. The runnable
[LoggingApp](../Examples/LoggingApp/README.md) verifies actual cache projection,
nested lookup/merge, caller lookup and invalidation without credentials. It can
retain aggregate JSON, interval NDJSON, a Chrome timeline and diagnostic NDJSON in
an explicitly selected new directory.

Detailed endpoints, elapsed values, aggregate bounds and `dk.duration_ns` use
nanoseconds from a monotonic origin. Chrome Trace Event `ts`/`dur` convert to
microseconds; exact integer nanoseconds remain in arguments. Observers sharing a
`clockDomain` must use the exact same clock source and origin. Numeric
`DiscordIntervalScope.context` and diagnostic trace/span UUIDs are independent;
structured children inherit scopes while shared readers, callbacks and detached
work require deliberate capture/restoration where their ownership allows it.

Aggregate-only timing retains histogram ranges, not exact percentiles or missing
endpoint history. Keep invalid, dropped, underflow/overflow and workload population
counts beside distributions. Bounded capture selects roots at begin and inherits
that decision for tracked children. A finite all-root window can be inspected for
slow records after close; there is no duration-triggered tail sampler or rolling
history. Sampling can miss slow operations. Keep aggregate and captured populations
separate, and retain capture loss/incomplete counters with exports.

Clock reads, numeric locks, formatting and enabled output callbacks consume the
observed caller's time. Begin/child callbacks can remain inside enclosing
durations; a terminal timestamp excludes its own callback. Export serialization
and writes occur after joined producers and explicit capture close. Close never
joins producers or cancels runtime work. A separate profiler run adds live
callback delivery cost; it cannot backdate Instruments signposts to numeric offsets.

## Logging model

Logging is part of the runtime's operation contract: a trace should explain what was
admitted, which decision was made, what work followed, and how ownership ended.
Events use fixed names and structured counts, states, outcomes and protocol codes.
Higher thresholds retain increasingly significant events. Construction, pure
authoring/compilation and realtime/sample/crypto loops remain quiet.

This is diagnostic integration, not a new metrics, tracing, audit-event or persistence
authority. Events can help investigate behavior; they do not replace returned errors,
protocol security decisions or durable interaction admission.

## Severity policy

The policy follows [Swift's library logging guidance](https://www.swift.org/documentation/server/guides/libraries/log-levels.html).

| SwiftLog level | Meaning in DiscordKit |
| --- | --- |
| `trace` | Each meaningful operation step: admission, waiting, encoding, protocol decisions, dispatch, response handling and joined cleanup. |
| `debug` | Diagnostic summaries, cache decisions, response results and caller-visible failures. |
| `info` | Significant successful operation outcomes and normal owned lifecycle transitions. |
| `notice` | Recovery, authorization/media readiness, reconciliation and operational milestones worth retaining. |
| `warning` | Autonomous degradation/recovery or a documented compatibility fallback. |
| `error` | Failed admitted handler/owned operation, terminal supervised subsystem failure or failed owned cleanup. |
| `critical` | A permanently unusable safety authority: the fail-closed REST coordinator. |

The coordinator emits its critical transition once and rejects future admission;
the application must repair the external authority and replace the coordinator.
Routine request-level HTTP failures, invalid inputs, 429s, overload rejections and
cancellation stay diagnostic. A higher-level owner can report a failed admitted
operation or terminated subsystem at error when recovery requires a caller decision.
Severity does not change control flow.

SwiftLog's default process handler filters below `info`. Significant library lifecycle
events are now visible at that threshold. This deliberately replaces the first logging
attempt's reservation of `info` and `notice`. Applications also use all seven severities.
An individual trace step is not promoted merely to fill the severity ladder.

## Module and component filtering

Labels are dotted components such as `discordkit.http.execution`,
`discordkit.http.ratelimit`, `discordkit.gateway.session`, `discordkit.voice.session`
and `discordkit.interactions.response`. `dk.subsystem` stores the full component;
`dk.module` stores its first segment (`http`, `gateway`, `voice`, `interactions`).
SwiftLog's source field still identifies the actual Swift module. Flat labels from
the first logging attempt have moved to finer categories; update exact-label filters.
Existing event identities are retained where the operation meaning is unchanged.

| Logical module | Component categories |
| --- | --- |
| `http` | `execution`, `codec`, `ratelimit`, `retry`, `cache`, `coalescing`, `ordering` |
| `gateway` | `session`, `protocol`, `authentication`, `heartbeat`, `ownership`, `requests`, `events`, `handlers` |
| `client` / `cache` | `lifecycle`, `discovery`, `ingestion` / `lifecycle`, `storage`, `refresh` |
| `interactions` | `ingress`, `admission`, `http`, `response`, `webhooks` |
| `commands` / `command_dsl` | `router`, `reconciliation` / `http`, `admission`, `policy` |
| `dsl` / `bot` | `policy`, `middleware` / `lifecycle`, `interactions`, `events`, `events.handler` |
| `oauth` / `commerce` | `http`, `tokens`, `device` / `entitlements` |
| `rpc` / `activities` / `social` | `client` |
| `certified_devices` | `http`, `rpc` |
| `voice` / `dave` / `mls` / `media` | `session`, `manager` / `protocol` / `group` / `pcm_stream` |
| `transport` | `deadline`, `leases` |
| `foundation` | `admission`, `http`, `http.upload`, `http.body`, `websocket`, `websocket.handshake`, `websocket.read`, `websocket.write` |
| `nio` | `http`, `http.pool`, `http.connection`, `http.upload`, `http.body`, `websocket`, `websocket.read`, `websocket.write`, `datagram`, `ingress` |
| `unix` / `apple` | `ipc`, `ipc.read`, `ipc.write` / `audio`, `lifecycle` |


Use a policy in the application's bootstrap factory, or scope it around explicit work:

```swift
let policy = DiscordLogConfiguration(defaultLevel: .info, overrides: [
    "http": .debug,
    "http.execution": .trace,
    "gateway": .debug,
    "voice.session": .trace,
])

try await DiscordLog.$configuration.withValue(policy) {
    try await runtime.run()
}
```

The longest matching dotted prefix wins: `http` matches `http.execution` but not
`http2`. A nil scoped configuration preserves the factory's threshold. Setting a
native multiplex logger's level updates every child's level too. Wrap outputs in
`DiscordLevelFilterLogHandler` to retain a fixed minimum, for example an info console
beside a trace file. Set diagnostic outputs to trace when using scoped policies.
Policies hold only application
configuration and never change global logging state.

## Correlated operation timelines

`DiscordLog.withOperation` wraps synchronous or asynchronous work exactly once,
preserves its result/error and restores context on exit. Explicit HTTP execution,
Gateway shard and voice session scopes supply correlation to child components.
Applications may add scopes around their own operations:

```swift
try await DiscordLog.withOperation("application.sync", event: "application.sync") {
    try await synchronize()
}
```

Start and terminal events use `.started`, `.completed`, `.failed` or `.cancelled`
suffixes. Trace records success/cancellation; failures use debug so the owner can
separately identify terminal subsystem failures at error. Terminal events carry
`dk.outcome` and monotonic decimal `dk.duration_ns`. `dk.trace_id` is shared by nested
operations; each scope gets a new `dk.span_id` and optional `dk.parent_span_id`.
These are ephemeral diagnostic UUIDs with no Discord identity or persistence.
Events are observed in emission order; concurrent spans can interleave.

`DiscordLog.context` supplies additional application-owned metadata. Newly created
loggers copy that context; saved logger values retain their original context.
Structured tasks inherit it, detached tasks and later unrelated calls do not.
Apply a scope around the complete supervised lifetime. Calls made by unrelated
external tasks use that caller's scope; a run scope does not implicitly identify every
later call on the same actor. Shared RPC/Activity reader and writer tasks retain their
creation-time factory, configuration and application metadata. They rebind only bounded
request correlation for writes and replies; scope tenant routing around the owner's
complete lifetime. Logging creates no tracing
registry, timer task, network exporter or retries. Fixed event identity describes
the operation; safe metadata explains the current step. Full trace means runtime
control and ownership visibility, without dumping payloads or logging each sample,
media packet, cryptographic primitive or pure model accessor.

## Application setup

The executable chooses outputs and bootstraps once, before starting runtime work:

```swift
import DiscordLogging
import DiscordLogHandlers

LoggingSystem.bootstrap { label in
    var handler = StreamLogHandler.standardError(label: label)
    handler.logLevel = label.hasPrefix("discordkit.") ? .debug : .info
    return handler
}

let appLog = Logger(label: "my.application")
appLog.info("Application started")
appLog.notice("Command catalog synchronized", metadata: ["commands": "12"])
```

Do not bootstrap from a reusable library or repeatedly in unit tests. SwiftLog
handlers and thresholds belong to the executable. A production application can
use any compatible third-party handler without selecting `DiscordLogHandlers`.

For per-operation routing, tests or separate tenants, supply a native logger factory
in a task-local scope:

```swift
try await DiscordLog.$loggerFactory.withValue({ label in
    var logger = Logger(label: label)
    logger[metadataKey: "deployment"] = "staging"
    return logger
}) {
    try await runtime.run()
}
```

Apply the scope around the complete supervised lifetime or explicit operation.
Structured children and ordinary `Task` children inherit it; detached tasks, foreign
callbacks and unrelated later callers do not. Factories are looked up during execution,
not saved by inert constructors or static loggers. Factories must be cheap, concurrent-safe
and nonrecursive. Native `Logger.MetadataProvider` can supply dynamic task-local context;
forward the provider when bootstrapping a custom handler factory. Base metadata is
overridden by provider metadata, then per-call metadata.

## Destinations and ownership

| Destination | Selection and behavior |
| --- | --- |
| Console | SwiftLog `StreamLogHandler.standardOutput` or `.standardError`. |
| File | `DiscordFileLogSink` plus `DiscordFileLogHandler`; explicitly open and close one shared writer. |
| iOS/macOS unified log | Conditional `DiscordOSLogHandler`, available when Apple's `OSLog` module is importable. |
| Other outputs | `DiscordCallbackLogHandler` receives a Sendable structured record synchronously. |
| Multiple outputs | SwiftLog `MultiplexLogHandler`; use `DiscordLevelFilterLogHandler` for fixed destination floors when changing logger thresholds. |

For files, the parent directory must already exist and belong to the application:

```swift
let sink = try DiscordFileLogSink(
    url: applicationLogURL,
    configuration: .init(maximumFileBytes: 5 * 1_024 * 1_024,
                         maximumFiles: 3, maximumRecordBytes: 64 * 1_024)
)
LoggingSystem.bootstrap({ label, provider in
    var console = StreamLogHandler.standardError(label: label)
    console.logLevel = .info
    console.metadataProvider = provider
    return MultiplexLogHandler([
        DiscordLevelFilterLogHandler(console, minimumLevel: .info),
        DiscordFileLogHandler(label: label, sink: sink, logLevel: .debug,
                              metadataProvider: provider),
    ])
}, metadataProvider: .init { ["deployment": "staging"] })

// Stop/join the application's runtime children before closing the shared writer.
try sink.close()
```

These are alternative bootstrap examples; choose one per process. The independently
compiled [LoggingApp](../Examples/LoggingApp/README.md) demonstrates process bootstrap,
console/file multiplexing, dynamic metadata, a synthetic transport deadline and
actual cache timing hooks offline.

The default file budget is three files of at most 5 MiB each, including the active
file; archives use `.1`, `.2`, and so on. A record includes its terminating newline
in the byte budget. Oversized records and excessive metadata are dropped before a
partial line is written or rotation begins. Metadata defaults to depth 16 and
1,024 total values. NDJSON preserves strings, arrays and dictionaries, escapes controls
and Unicode correctly, and includes label, level, message, metadata, source/file/function/
line, Unix epoch milliseconds and an error-presence flag. Attached error descriptions
are intentionally omitted. Custom metadata descriptions remain application code.

Writers synchronize handle/rotation/counters without queues or background tasks.
They block the logging caller; do not use them inside realtime audio callbacks.
Applications own forwarding queues, scheduling and retention for callback handlers.
Serialization limits bound retained output, not allocations already made by an
application's messages, metadata descriptions or concurrent callers.

Opening validates configured existing slots without truncating them, rejects
nonregular files/symlinks, and creates new files with mode 0600. Existing regular
files keep their permissions and content; crash-truncated NDJSON is not repaired.
Use one writer per destination and protect the parent directory from replacement.
The writer is not a cross-process logging service or a defense against concurrent
filesystem tampering. Archives outside the configured numbered slots are untouched;
reducing retention between runs requires deliberate cleanup of previous extra slots.
Successful writes are not crash-durability guarantees.

`snapshot` exposes fixed-size written/dropped/failure/rotation counters and closed
state. `onDiagnostic` receives sanitized errors outside the writer lock; concurrent
or recursive notifications are coalesced and counters remain authoritative. Logging
cannot throw: write/rotation failure closes the writer's admission, while explicit
open/close can throw. There is no retry, fallback, recursive diagnostic logging or
automatic reopening. Close waits for filesystem mutations already holding the writer lock and is idempotent.
Join all producer/log calls first: serialization already in progress can finish later,
drop its record and notify diagnostics after close returns.

Apple unified logging maps trace/debug to debug, info to info, notice/warning to
default, error to error and critical to fault. Original severity is preserved in
the record text. All dynamic message/context/location content is explicitly private;
only the fixed severity spelling is public. On-device capture, retention and viewing
private values follow the embedding application's OS logging configuration.

## Bot progress snapshots

`GatewayInteractionAdapter.progressSnapshot()` reads a fixed local run ledger and then
the private queue, router, client/shards and explicitly supplied HTTP authorities
in sequence. Its monotonic `observedAt`, `sampleSequence`, event sequence and run
generation identify the sample; the embedded actor values are **not** a single
atomic transaction. Success counts and last success offsets are keyed only by the
fixed stage enum. `firstMissingStage` and its closed reason survive later cleanup;
the latest failure may change. No snapshot stores a completed command, token,
route, header, payload or socket session ID. A missing optional initial or
continuation scheduling sample means the host has not supplied that shared
authority; never create a token-scoped client to obtain one.

Optional async scheduling and transport-pool samplers supplied to
`BotServiceAdapter` run during `progressSnapshot()` and are awaited in sequence.
Supply prompt, bounded reads that cooperate with cancellation. A sampler that
does not return can stall the snapshot; the adapter has no per-sampler deadline
or detached fallback. Keep snapshot collection off heartbeat, response and
shutdown control paths, and do not interpret a delayed sample as an idle owner.

For a first missed command, capture the prior successful stage counts and the
first failed stage/reason while the client still reports the same ready socket
generation. Check private offers, buffered bytes and `privateSubscriptions` (an
idle subscription can still own its queue), router/initial owners, and
the separate HTTP authority samples before interpreting a quiet queue as health.
Then await `BotRuntime.shutdown()` from outside owned callbacks and resample
queue, private subscription, handler, rate and shard ownership. `requestStop()`
is the nonjoining operation for an owned callback. A nil diagnostic-loss count
means that the external bounded sink did not provide its own loss reader; zero cannot be
inferred from a full or disabled sink. Hosts own any durable checkpoint,
ring retention, operator access and management authorization.

`BotRuntime.progressSnapshot()` separately identifies the current cleanup owner,
first original failure stage/category, actual caller cancellation, elapsed
joining time, completed owner-close boundaries and terminal join duration.
It samples the runtime's monotonic clock without awaiting the cleanup. A
cancelled shutdown waiter does not clear its retained local owner. A failed
remote lease release can leave external authority retained after the runtime
itself is terminal; check the lease store rather than interpreting the local
`retainedOwners` field as remote release proof. The default supervision clock
uses a local ContinuousClock origin; tests and hosts may inject a matching
monotonic offset reader without affecting stop or child scheduling.

The adapter's `admission` value separates attempted receipts, queued input,
initial-only credit owners, optional shared permit owners/waiters,
refusal-slot occupancy, real route starts, refused callbacks, unserved drops
and expiry before handler entry. Shared refusal counts cover blocking authority
capacity rejections; immediate local misses are recorded by their refusal or
drop path. The explicit deadline policy's pre/post-response counts come from
one bounded ticket owner: confirmed initial responses move a live handler
to post-response until its route exits. Legacy dispatch has no such ticket
and reports both phase gauges as nil. `effects`
groups initial callbacks, original edits and follow-ups.
Each group's terminal outcomes distinguish confirmed, definite rejection,
proved no-send, expiry and uncertainty. Initial callback retry counts use the
joined transport's exact submission evidence; a nil retry count for an edit
or follow-up means the current continuation service did not expose one.
`activeEffects > 0` with nil `oldestActiveAge` means the fixed age ledger filled,
not that work is idle. The separate internal loss counter reports that condition.
Optional `ordinaryPool`, `initialPool` and `continuationPool` fields read actual
transport owners; nil means no pool sampler was supplied. Their active slots
include an owner-held response body where the transport reports it, and are
never inferred from rate grants or queued REST work.
The `.admission` success stage is emitted only after the dispatcher claims its
local and shared normal permits; `.routeStarted` follows only after the exact
router admits its handler. Deadline-mode refusals retain the first closed
local/shared/router/credit/retention/expiry obstruction. The legacy busy path
uses `normalAdmissionUnavailable` when it cannot prove which normal permit
was missing. A refused busy callback may itself confirm an initial response;
that does not erase the original first-miss admission stage. Original edits
and follow-ups remain separate effect families, with an indeterminate result
never authorizing replay.

## Event coverage and privacy

Library events use `discordkit.<component>` labels, `dk.subsystem`, `dk.module` and fixed `dk.event`
metadata. Additional context is limited to safe counts, status codes, finite states
and attempt numbers. Application metadata is application-owned; handlers cannot infer
or sanitize arbitrary secrets an application explicitly logs.

| Owners | Instrumented boundaries |
| --- | --- |
| Transport, Foundation, NIO, Unix | Deadline expiration, lease acquire/renew/release, HTTP responses, WebSocket/IPC connect and local socket binding. |
| ApplePlatform | Explicit audio start/stop and host lifecycle resource draining; no realtime callback logs. |
| HTTP | Execution, response, cache/retry paths, admission and permanently failed coordinator. |
| Gateway, Client, Cache | Shard/socket/recovery lifetime, bounded subscriptions/dispatch, projection and entity refresh/retention. |
| Interactions, Commands | Signed admission, initial-response ownership, routing and explicit reconciliation. |
| DSL, CommandDSL, BotDSL | Explicit policy/middleware execution, HTTP serving and supervised bot/event pipelines. |
| OAuth | Authorization/token/device-poll operations and refresh ownership. |
| Commerce, CertifiedDevices | Entitlement/purchase and complete-array device-publication operations. |
| RPC, Activities, Social | Session/provider lifecycle, command admission, subscriptions and compatibility recovery. |
| Voice, DAVE, MLS, Media | Session/join/resume/control/recovery/epoch ownership, group/commit operations and stream termination. |

Bits/Core/Models and GameServices endpoint descriptors remain pure; the umbrella,
resource catalogs and extension/macro authoring packages inherit diagnostics from their
operation owners. Crypto/codec/DSP primitives, ratchets, exporters, frame transforms,
packet/sample processing and synchronous Social PCM controls emit no per-item logs.
Pure construction and DSL compilation emit none. The JavaScript Activity bridge has
no Swift runtime: its existing typed failures flow through the injected Swift Activity
owner; it gains no independent JavaScript console logger. The Activity host logging command and its wire `ActivityLogLevel` retain their
protocol meaning; they do not change the local SwiftLog severity policy.
Existing executable `print` calls are intentional CLI results/reports. The load,
benchmark and qualification executables explicitly bootstrap stderr diagnostics
at process entry, keeping report destinations separate. Reusable runners never
bootstrap SwiftLog.

No library event includes credentials, application URLs/paths, headers, request/response bodies,
interaction content, persistent user/guild/session identifiers, key material, human verification
codes or arbitrary error descriptions. Handler source locations use compiler-provided
module/file/function identifiers. No persistent identifier or unbounded diagnostic
state is added. Backend configuration never enters independently adopted runtime
product closures. The shared DSL gains only the logging-only dependency alongside
Core/Models; it still owns no runtime or concrete adapter.

## Validation and limits

Native Swift Testing capture suites verify factory inheritance/isolation, all levels,
lazy filtering, inert construction/compilation, event order, retries, cancellation,
redaction and a single permanent critical transition. Backend suites verify metadata
value semantics/provider precedence, multiplexing, bounded concurrent writes, Unicode/
JSON structure, rotation, oversized records, file validation, failures and closure.
The standalone example tests bootstrap/provider propagation in a separate process.

Local macOS compilation/tests, synthetic peers and bounded cache/broadcast soaks
do not qualify Linux/Windows/Android, physical iOS devices, unified-log capture,
live Discord, independent crypto review or production logging throughput. Default
handler semantics and active sink costs are separate from production capacity.
