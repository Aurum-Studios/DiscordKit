[//]: # "File: Sources/DiscordBotDSL/DiscordBotDSL.docc/HostingModules.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Host modules with an explicit supervised lifetime

Compile intent-checked events and commands, then start one owner for the client and its pipelines.

## Overview

### Compile before starting work

`EventCompilation` validates explicit intent requirements, handler identities and
finite group admission without executing handlers. The
[DSLEvents example](https://github.com/CarsonAurum/DiscordKit/tree/main/Examples/DSLEvents)
uses a custom typed selector and two ordered modules over one bounded subscription.
It explicitly runs the pipelines with a synthetic `RESUMED` envelope and starts no
client. Same-shard handling is serialized; separately selected independent groups
provide cross-group progress with no global ordering guarantee.

The [DSLBot example](https://github.com/CarsonAurum/DiscordKit/tree/main/Examples/DSLBot)
imports independently compiled command/event extensions and injects local peers
into the real client. Its application factory captures shared services, intents,
startup/lease/resource authorities, compiled plans and the trusted interaction
adapter. Constructors and compilation start no subscriptions, tasks, client,
registration or I/O. Dependency values retain the exact injected actors.

### Start and join one supervised owner

`BotApplication.makeRuntime` is the explicit composition root. `BotRuntime.run`
subscribes before starting the existing client, then supervises client, event and
optional interaction children. It closes and joins admitted work on stop,
cancellation, setup failure and child failure. Underlying cleanup errors remain
observable. A stopped runtime is single-use.

Handlers request nonjoining `requestStop`; external owners await `run` or joining
`shutdown`. A handler must not await a shutdown that joins itself. User callbacks
must cooperate with cancellation and keep child work structured. Closing a runtime
does not infer ownership of every injected shared transport; the composition root
retains the existing client's explicit dependency cleanup contract.

### Admit interactions through the existing trust boundary

Only the client's package-internal ingestion boundary supplies trusted Gateway
interaction provenance. Normal event-hub publication cannot authenticate a command.
The bridge checks exact application identity and existing malformed/family input
admission before handlers. A synthetic peer exercises local composition without
proving Discord provenance.

Gateway receipt preserves existing HTTP callback delivery. Initial response
admission remains independent of ordinary REST; immediate, deferred and manual
adapters retain one acknowledgement, receipt-relative deadlines, continuation
expiry and uncertainty. `BotServiceAdapter` delegates typed REST with relative
timeouts through the existing shared service context. Registration is explicit;
constructing, compiling or ordinarily running a bot synchronizes zero commands.

### Send a busy reply under dispatcher pressure

The default ``GatewayInteractionOverloadPolicy/queue`` preserves queued
admission. A host can explicitly select the busy policy for trusted slash,
user context-menu, and message context-menu commands addressed to its
application. Context menus must supply a valid target and no options before
they can receive a busy reply. Autocomplete, components, and modals keep
their existing admission behavior.

In the DSLBot example's application factory, use this initializer with the
same compiled commands, service adapter, clock, and shared handler authority.
This example keeps the host's per-shard serialization and existing invocation
failure policy. Those choices are independent of busy replies.

```swift
let interactions = try GatewayInteractionAdapter(
    applicationID: .init(rawValue: 2),
    commands: commands,
    services: services,
    clock: clock,
    admission: InteractionAcknowledgementAdmission(),
    authority: handlerAuthority,
    serializesPerShard: true,
    overloadPolicy: .busy(observer: { outcome in
        // Feed only the closed outcome to a prompt, concurrency-safe metrics sink.
        _ = outcome
    }),
    failurePolicy: .continueInvocations
)
```

The adapter checks immediate normal admission against local slots, per-shard
ordering, and the shared handler authority. An eligible command that cannot
start normally may get the ephemeral reply “The bot is busy. Try again
shortly.” with mentions disabled. The adapter joins its one in-flight refusal
on shutdown. Refusals have no wait queue and count toward existing retained
event and byte limits. Normal work retains the shared permit FIFO.

The existing responder uses the original three-second receipt deadline and
shared acknowledgement and HTTP rate limits. A refused command ends at that
disposition. It bypasses the command route and constructs only the initial
callback client. It makes at most one HTTP attempt. An HTTP 429 still updates
the rate authority and ends the refusal.
An eligible command that needs an occupied refusal slot, or a refusal that
cannot acquire shared acknowledgement capacity, yields
``GatewayInteractionOverloadOutcome/capacityExceeded``. Input retention
exhaustion follows the existing dispatcher limits. Rate admission rejection
or a complete HTTP 429 yields ``GatewayInteractionOverloadOutcome/rateLimited``.
A selected refusal that reaches the receipt deadline before HTTP transport submission yields
``GatewayInteractionOverloadOutcome/expired``. A Stop that interrupts the
callback before submission yields ``GatewayInteractionOverloadOutcome/cancelled``.
After submission, cancellation or expiry can leave delivery
``GatewayInteractionOverloadOutcome/uncertain``.
Owner failure and joined shutdown continue through the runtime's existing
supervision.

The synchronous observer receives only a closed
``GatewayInteractionOverloadOutcome``. Completion and drop observations
may overlap, so the observer must be concurrency-safe and return promptly.
``GatewayInteractionOverloadOutcome/responded`` means the initial callback
succeeded at the delivery boundary. Track expiry, rate limits, and uncertain
delivery separately when evaluating responsiveness.

From the repository root on a compatible Swift toolchain, run the scripted
socket and HTTP callback fixture. It uses synthetic inputs and requires no
Discord credential.

```sh
swift test --filter GatewayBusyResponseTests
```

The fixture holds normal work and checks that an eligible command can receive
a busy reply over the injected transport while the held work is still running.

### Admit only live ordered interactions

Use ``GatewayInteractionDeadlinePolicy`` as a separate explicit initializer
choice when initial responses must keep progressing while an earlier cache
projection or acknowledged handler cleanup is held. This selects the client's
package-owned split intake and its separately budgeted ordered projection
queue. Public broadcast copies cannot become private interaction offers.

```swift
let interactions = try GatewayInteractionAdapter(
    applicationID: .init(rawValue: 2), commands: commands,
    services: services, clock: clock,
    admission: InteractionAcknowledgementAdmission(maximumConcurrent: 1, maximumBytes: 4_096),
    configuration: .init(maximumConcurrentHandlers: 4),
    authority: handlerAuthority, serializesPerShard: true,
    deadlinePolicy: .init(maximumInitialHandlers: 2, observer: { result in
        // Keep only the closed reason and joined delivery category in host metrics.
        _ = result
    }),
    failurePolicy: .continueInvocations
)
```

The policy's initial-handler maximum must fit the configured local task cap.
The normal application task keeps local, shard, shared, router and policy
ownership until its work joins; only the initial ticket is released after a
confirmed callback. A blocked valid slash, user-menu or message-menu command
can use the single private ephemeral busy response. A full refusal slot,
unsupported interaction or expired receipt is counted without a new callback.
``GatewayInteractionDeadlineOutcome`` retains the first closed blocking reason
and the later confirmed, expired, rate-limited or uncertain delivery result.
Normal response and refusal paths still share the original callback/token
deadlines and injected HTTP rate authority. The [offline DSLBot example](../../../Examples/DSLBot/README.md)
uses one stable opaque identity for its one synthetic interaction token across
initial and continuation clients, a shared rate store and a protected initial
REST lane. A production host with several tokens must assign each token its
own stable opaque identity and keep that mapping outside the library.

The client reads one original socket receipt age, validates READY at frame
receipt and requires a package-private ordered-projection capability. Pending
business work is fenced at three seconds; confirmed defer work may continue
until the original 900-second token cutoff. Generation is rechecked at every
available effect boundary. A generation change between the last async check
and a physical callback write remains a later socket-to-wire fence qualification.

### Retain shared authority and actual evidence

Share credential, startup, lease, event, handler, REST and resource authorities
across modules and client replacements. Inject externally coordinated authorities
for multiple workers. Namespaces qualify structural installation identity without
renaming command routes or handler IDs. Queue overflow/freshness changes require
explicit bounded recovery; reconnecting does not replay handler effects.

Test subscribe-before-startup, stop-before-run, cancellation during startup,
handler-requested stop, child and cleanup failures, public-publication rejection,
exact callback JSON and zero final owned counters. The independent examples
provide deterministic offline references; handler/compiler benchmarks and
cache/broadcast soak cover separate workloads. Live Discord, other platforms,
devices and production/fleet capacity remain distinct qualification gates.

The [adoption guide](https://github.com/CarsonAurum/DiscordKit/blob/main/Docs/DSLAdoption.md)
and [bot lifetime guide](https://github.com/CarsonAurum/DiscordKit/blob/main/Docs/BotApplications.md)
give the full host, response and deployment contracts. This selected product
composes Client/CommandDSL while shared and command-only products keep independent
graphs. Concrete adapters, macros, Voice, Social and OAuth remain application choices.

### Measure trusted interaction delivery

`GatewayInteractionAdapter` accepts an optional DiscordTransport `OperationTiming`
and shares it with its dispatcher/responders. Existing socket receipt provenance
allows separate receive-to-admission, receive-to-confirmed-acknowledgement and
admission-to-confirmed-acknowledgement observations. Public replay cannot supply
that provenance. Pass the same observer separately to response REST clients when
HTTP admission/header/body intervals are also needed. The observer supplies fixed
phases, outcomes and durations only; it has no identifiers, history or registry.
Keep its synchronous sink prompt and bounded. Use the overload observer for
busy-reply outcomes. The Gateway admission-to-acknowledgement samples describe
normal callbacks. None of these samples authorizes
registration, replay, a fallback response or a larger dispatcher capacity.
