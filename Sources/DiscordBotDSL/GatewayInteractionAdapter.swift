// File: Sources/DiscordBotDSL/GatewayInteractionAdapter.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordGateway
import DiscordInteractions
import DiscordHTTP
import DiscordLogging
import DiscordModels
import DiscordTransport

/// Closed bridge failures containing no interaction content, tokens or arbitrary dependency text.
public enum GatewayInteractionFailure: Error, Sendable, Equatable {
    case alreadyPrepared
    case notPrepared
    case alreadyRun
    case untrustedEvent
    case wrongApplication
    case unmatchedCommand
    case expiredBeforeExecution
    case invalidGeneration
}

/// Finite invocation handling choices. Recovery never retries work or sends a replacement response.
/// Security, malformed input, owner/admission continuity and cancellation failures remain terminal.
public enum GatewayInvocationFailurePolicy: Sendable {
    /// Preserves the original supervised fail-fast behavior.
    case failFast
    /// Releases one failed invocation and continues queued work after trusted input admission.
    /// Handler, initial callback, continuation and stale/unmatched command failures are observed only;
    /// no acknowledgement, follow-up, token refresh or compensating mutation is performed.
    case continueInvocations
}

/// Dispatch behavior when a trusted command cannot enter normal handler admission immediately.
public enum GatewayInteractionOverloadPolicy: Sendable {
    /// Keep the established bounded queue, including receipt-relative response expiry.
    case queue

    /// Permit one private busy reply in flight per adapter, within existing retained input bounds.
    /// The dispatcher joins the reply before shutting down. The optional synchronous observer receives
    /// closed terminal outcomes. Completion and drop observations may overlap, so the observer must
    /// be concurrency-safe and return promptly.
    case busy(observer: (@Sendable (GatewayInteractionOverloadOutcome) -> Void)? = nil)
}

/// Closed observation of a refused invocation, with no request, credential or identity fields.
public enum GatewayInteractionOverloadOutcome: Sendable, Equatable {
    /// The initial callback returned a validated HTTP success.
    case responded
    /// The refusal slot or the shared initial acknowledgement limit was reached.
    case capacityExceeded
    /// The original callback window expired or the server reported an expired interaction.
    case expired
    /// Rate admission rejected the callback or Discord returned HTTP 429.
    case rateLimited
    /// The callback failed before transport handoff or a definitive rejection supplied no more specific outcome.
    case failed
    /// The callback may have been accepted or was already acknowledged remotely.
    case uncertain
    /// Cancellation completed before the request was handed to the HTTP transport.
    case cancelled
}

/// Internal aggregate ownership evidence without event, credential or per-interaction labels.
internal struct GatewayInteractionSnapshot: Sendable {
    /// Normal router tasks still executing or cleaning up.
    let activeHandlers: Int
    /// Normal tasks whose original initial response has not confirmed.
    let initialHandlers: Int
    /// Private input copies retained by the bounded subscription.
    let bufferedEvents: Int
    /// Exact retained private envelope bytes.
    let bufferedBytes: Int
    /// Open private subscribers awaiting the run owner.
    let subscriptions: Int
}

/// Trusted Gateway-to-command composition owned by a supervised bot runtime. Only the package's
/// client ingestion callback can publish to its private bounded hub; public hubs/replay events cannot
/// become authenticated interactions. Construction starts no tasks, subscriptions, registration or I/O.
/// Callbacks and continuations use HTTP; no Gateway acknowledgement opcode is invented.
public actor GatewayInteractionAdapter<C: Clock> where C.Duration == Duration {
    private let applicationID: ApplicationID
    private let services: BotServiceAdapter<C>
    private let clock: InteractionClock
    /// Typed view of the shared clock, used to bind the refusal transport to an absolute cutoff.
    private let transportClock: C
    private let admission: InteractionAcknowledgementAdmission
    private let limits: JSONLimits
    private let router: CommandRouter
    private let reconciler: CommandReconciler
    private let hub: GatewayEventHub
    private let dispatcher: GatewayEventHandlerDispatcher
    /// Optional process-wide handler permits, sampled separately from local router tasks.
    private let handlerAuthority: GatewayHandlerAuthority?
    /// Stored opt-in policy used only by the private trusted interaction subscription.
    private let overloadPolicy: GatewayInteractionOverloadPolicy
    /// Optional explicit policy selecting T07's trusted split intake.
    private var deadlinePolicy: GatewayInteractionDeadlinePolicy?
    /// Run-local initial-only credits; normal handler tasks retain all other permits through cleanup.
    private var initialTickets: GatewayInitialHandlerTickets?
    private let failurePolicy: GatewayInvocationFailurePolicy
    private let failureObserver: BotFailureObserver?
    /// Explicit observer shared with dispatcher and responders; nil bypasses timing work.
    private let timing: OperationTiming?
    /// Independent detailed observation of dispatcher and responder ownership boundaries.
    private let intervals: DiscordIntervalTiming?
    private var subscription: GatewayEventSubscription?
    private var prepared = false
    private var started = false
    private var stopped = false
    private var runTask: Task<Void, any Error>?
    /// Sequential client reads are optional until trusted preparation installs its receiver.
    private var sampleClient: (@Sendable () async -> ClientSnapshot?)?
    /// Fixed-size run-local evidence shared with admitted callbacks; never retains input.
    private let progress: BotProgressLedger
    /// Sampling itself is actor serialized and never changes admission or effects.
    private var progressSamples: UInt64 = 0

    /// Preserves legacy complete-shard interaction ordering while retaining all existing finite authorities.
    /// - Parameters:
    ///   - applicationID: Expected application and explicit registration owner.
    ///   - commands: Validated inert command catalog.
    ///   - services: Shared bot services and exact-token response factories.
    ///   - clock: Shared monotonic response clock; original socket receipt age is retained.
    ///   - admission: Shared initial-only acknowledgement authority.
    ///   - guildID: Explicit registration scope; does not filter incoming interactions.
    ///   - configuration: Finite dispatcher task, retained event and retained byte bounds.
    ///   - authority: Optional shared aggregate callback authority.
    ///   - maximumPendingInteractions: Positive private input event cap.
    ///   - maximumPendingBytes: Positive private input byte cap.
    ///   - maximumConcurrentHandlers: Positive router invocation cap.
    ///   - maximumDefinitionBytes: Positive explicit registration JSON bound.
    ///   - limits: Existing interaction model decoding bounds.
    ///   - failurePolicy: Explicit fail-fast or isolated invocation handling.
    ///   - failureObserver: Finite synchronous redacted failure observer.
    ///   - timing: Optional prompt content-free observer; only trusted receipt input supplies receive samples.
    ///   - intervals: Optional detailed owner intervals. Scalar receipt age cannot supply a historical begin,
    ///     so trusted receive-to-response detailed intervals are unavailable at this composition boundary.
    /// - Throws: Existing catalog, router, queue-bound or registration validation errors.
    public init(applicationID: ApplicationID, commands: CompiledCommands, services: BotServiceAdapter<C>,
        clock: C, admission: InteractionAcknowledgementAdmission, guildID: GuildID? = nil,
        configuration: GatewayEventHandlerConfiguration = try! .init(), authority: GatewayHandlerAuthority? = nil,
        maximumPendingInteractions: Int = 256, maximumPendingBytes: Int = 8 * 1_024 * 1_024,
        maximumConcurrentHandlers: Int = 64, maximumDefinitionBytes: Int = 1_048_576,
        limits: JSONLimits = .default, failurePolicy: GatewayInvocationFailurePolicy = .failFast,
        failureObserver: BotFailureObserver? = nil, timing: OperationTiming? = nil, intervals: DiscordIntervalTiming? = nil) throws {
        let progressClock = InteractionClock(clock), progressLedger = BotProgressLedger()
        self.progress = progressLedger
        self.applicationID = applicationID
        self.services = services
        self.clock = progressClock
        self.transportClock = clock
        self.admission = admission
        self.limits = limits
        self.overloadPolicy = .queue
        self.failurePolicy = failurePolicy
        self.failureObserver = failureObserver
        self.timing = timing
        self.intervals = intervals
        router = try commands.makeRouter(maximumConcurrentHandlers: maximumConcurrentHandlers)
        reconciler = try CommandReconciler(applicationID: applicationID, guildID: guildID,
            definitions: commands.definitions, maximumDefinitionBytes: maximumDefinitionBytes)
        hub = GatewayEventHub(configuration: try .init(maximumSubscriptions: 1,
            maximumBufferedEvents: maximumPendingInteractions, maximumBufferedBytes: maximumPendingBytes,
            maximumEventsPerSubscription: maximumPendingInteractions, maximumBytesPerSubscription: maximumPendingBytes))
        handlerAuthority = authority
        dispatcher = GatewayEventHandlerDispatcher(configuration: configuration, authority: authority,
            timing: timing, intervals: intervals,
            admissionObserver: { progressLedger.succeeded(.admission, at: progressClock.now) })
    }

    /// Validates a finite command host and stores shared authorities without invoking injected work.
    /// - Parameters:
    ///   - applicationID: Expected interaction and explicit registration application owner.
    ///   - commands: Complete compiled command/interaction catalog, including route-only families.
    ///   - services: Shared bot REST services and separately admitted exact-token HTTP response factories.
    ///   - clock: Monotonic clock shared with the client and HTTP clients; socket receipt age is preserved.
    ///   - admission: Shared initial-only acknowledgement count/byte authority, independent of ordinary REST.
    ///   - guildID: Explicit registration scope, default nil for global; dispatch still checks application ID.
    ///   - configuration: Existing dispatcher task/retained-event bounds, default four tasks and 128 events.
    ///     Complete-shard serialization is preserved by default; explicit concurrent interaction
    ///     dispatch retains these same task and event bounds.
    ///   - authority: Optional aggregate handler authority, shared explicitly with other event pipelines.
    ///   - maximumPendingInteractions: Positive private input queue cap, default 256, in addition to
    ///     the dispatcher's separately bounded retained events. Overflow fails the supervised host closed.
    ///   - maximumPendingBytes: Positive private queue envelope-byte cap, default 8 MiB.
    ///   - maximumConcurrentHandlers: Positive existing command-router aggregate cap, default 64.
    ///   - maximumDefinitionBytes: Positive explicit registration JSON bound, default 1 MiB.
    ///   - limits: Existing interaction JSON decoding bounds, default standard model limits.
    ///   - serializesPerShard: True preserves legacy complete-shard ordering. False allows independent
    ///     interaction callbacks on one shard to overlap, preventing an already acknowledged slow command
    ///     from consuming a later command's initial-response window. Handlers must support concurrency;
    ///     response ownership, receipt deadlines, shared admission and joined cleanup remain unchanged.
    ///   - failurePolicy: Fail-fast by default; explicit continuation isolates ordinary invocation failures.
    ///     Preparation, untrusted/malformed input, wrong identity, cancellation and host failures stay terminal.
    ///   - failureObserver: Optional synchronous nonthrowing safe diagnostic callback. It runs inline once
    ///     per failed invocation, may run concurrently across shards, and must return promptly. No original
    ///     error or interaction is passed, and the adapter retains no diagnostic history or observer tasks.
    ///   - timing: Optional synchronous content-free observer shared with dispatcher and responders.
    ///     Nil performs no timing-clock reads or timing-scope work; protocol deadline reads are unchanged.
    ///   - intervals: Optional detailed owner intervals, independently enabled from scalar timing. The trusted
    ///     receipt age remains scalar evidence and never becomes a fabricated historical interval start.
    /// - Throws: Existing router/catalog/reconciler or nonpositive queue-bound validation errors.
    /// No application auto-defer timer exists; typed deferred handlers retain their explicit ownership.
    public init(applicationID: ApplicationID, commands: CompiledCommands, services: BotServiceAdapter<C>,
        clock: C, admission: InteractionAcknowledgementAdmission, guildID: GuildID? = nil,
        configuration: GatewayEventHandlerConfiguration = try! .init(), authority: GatewayHandlerAuthority? = nil,
        maximumPendingInteractions: Int = 256, maximumPendingBytes: Int = 8 * 1_024 * 1_024,
        maximumConcurrentHandlers: Int = 64, maximumDefinitionBytes: Int = 1_048_576,
        limits: JSONLimits = .default, serializesPerShard: Bool, failurePolicy: GatewayInvocationFailurePolicy = .failFast,
        failureObserver: BotFailureObserver? = nil, timing: OperationTiming? = nil, intervals: DiscordIntervalTiming? = nil) throws {
        try self.init(applicationID: applicationID, commands: commands, services: services,
            clock: clock, admission: admission, guildID: guildID, configuration: configuration, authority: authority,
            maximumPendingInteractions: maximumPendingInteractions, maximumPendingBytes: maximumPendingBytes,
            maximumConcurrentHandlers: maximumConcurrentHandlers, maximumDefinitionBytes: maximumDefinitionBytes,
            limits: limits, serializesPerShard: serializesPerShard, overloadPolicy: .queue,
            failurePolicy: failurePolicy, failureObserver: failureObserver, timing: timing, intervals: intervals)
    }

    /// Composes the trusted Gateway adapter with an explicit policy for commands that cannot enter normal admission.
    /// - Parameters:
    ///   - applicationID: Exact trusted application and command registration owner.
    ///   - commands: Validated command definitions and bounded routes.
    ///   - services: Existing bot and exact-token callback factories.
    ///   - clock: Same monotonic domain as the client and callback transport.
    ///   - admission: Shared bounded initial callback authority, used by normal and busy responses.
    ///   - guildID: Optional registration scope. Incoming events still verify application identity.
    ///   - configuration: Normal handler concurrency and combined retained event and byte limits.
    ///   - authority: Optional shared normal handler admission. Busy replies own no normal permit.
    ///   - maximumPendingInteractions: Private hub event bound.
    ///   - maximumPendingBytes: Private hub byte bound.
    ///   - maximumConcurrentHandlers: Existing command-router aggregate cap.
    ///   - maximumDefinitionBytes: Existing registration request byte cap.
    ///   - limits: Existing bounds for interaction JSON decoding.
    ///   - serializesPerShard: Preserves normal handler order when true. A busy reply runs outside the normal route.
    ///   - overloadPolicy: Existing queue behavior or one joined private reply with no refusal waiters.
    ///   - failurePolicy: Existing policy for failures of normal invocations. Fatal owner failures still propagate.
    ///   - failureObserver: Optional prompt observer for invocation failures.
    ///   - timing: Optional content-free operation observer.
    ///   - intervals: Optional owner-boundary interval observer.
    /// - Throws: Existing catalog, registration or finite configuration validation failures. Construction is inert.
    public init(applicationID: ApplicationID, commands: CompiledCommands, services: BotServiceAdapter<C>,
        clock: C, admission: InteractionAcknowledgementAdmission, guildID: GuildID? = nil,
        configuration: GatewayEventHandlerConfiguration = try! .init(), authority: GatewayHandlerAuthority? = nil,
        maximumPendingInteractions: Int = 256, maximumPendingBytes: Int = 8 * 1_024 * 1_024,
        maximumConcurrentHandlers: Int = 64, maximumDefinitionBytes: Int = 1_048_576,
        limits: JSONLimits = .default, serializesPerShard: Bool, overloadPolicy: GatewayInteractionOverloadPolicy,
        failurePolicy: GatewayInvocationFailurePolicy = .failFast, failureObserver: BotFailureObserver? = nil,
        timing: OperationTiming? = nil, intervals: DiscordIntervalTiming? = nil) throws {
        let progressClock = InteractionClock(clock), progressLedger = BotProgressLedger()
        self.progress = progressLedger
        self.applicationID = applicationID
        self.services = services
        self.clock = progressClock
        self.transportClock = clock
        self.admission = admission
        self.limits = limits
        self.overloadPolicy = overloadPolicy
        self.failurePolicy = failurePolicy
        self.failureObserver = failureObserver
        self.timing = timing
        self.intervals = intervals
        router = try commands.makeRouter(maximumConcurrentHandlers: maximumConcurrentHandlers)
        reconciler = try CommandReconciler(applicationID: applicationID, guildID: guildID,
            definitions: commands.definitions, maximumDefinitionBytes: maximumDefinitionBytes)
        hub = GatewayEventHub(configuration: try .init(maximumSubscriptions: 1,
            maximumBufferedEvents: maximumPendingInteractions, maximumBufferedBytes: maximumPendingBytes,
            maximumEventsPerSubscription: maximumPendingInteractions, maximumBytesPerSubscription: maximumPendingBytes))
        handlerAuthority = authority
        dispatcher = GatewayEventHandlerDispatcher(configuration: configuration, authority: authority,
            serializesPerShard: serializesPerShard, timing: timing, intervals: intervals,
            admissionObserver: { progressLedger.succeeded(.admission, at: progressClock.now) })
    }

    /// Selects bounded deadline-aware trusted intake while preserving the separate legacy policies.
    /// - Parameters:
    ///   - applicationID: Exact expected application and explicit registration owner.
    ///   - commands: Validated fixed command and interaction routes.
    ///   - services: Shared ordinary and exact-token callback REST authorities.
    ///   - clock: One monotonic receipt, responder and transport clock domain.
    ///   - admission: Shared bounded callback count and byte authority.
    ///   - guildID: Optional registration scope, independent of incoming application checks.
    ///   - configuration: Local normal task and retained event/byte bounds.
    ///   - authority: Optional FIFO-aware aggregate normal handler permits.
    ///   - maximumPendingInteractions: Private input event cap.
    ///   - maximumPendingBytes: Private input byte cap.
    ///   - maximumConcurrentHandlers: Router-wide normal invocation cap.
    ///   - maximumDefinitionBytes: Registration JSON bound.
    ///   - limits: Existing interaction decoder limits.
    ///   - serializesPerShard: Preserves normal shard order when true; private refusals remain independent.
    ///   - deadlinePolicy: Explicit initial-handler ceiling and closed prompt observer.
    ///   - failurePolicy: Existing fail-fast or isolated invocation failure choice.
    ///   - failureObserver: Existing safe failure diagnostic observer.
    ///   - timing: Optional scalar timing sink.
    ///   - intervals: Optional detailed owner timing sink.
    /// - Throws: Invalid deadline/local limit pairing or existing catalog/configuration failure.
    public init(applicationID: ApplicationID, commands: CompiledCommands, services: BotServiceAdapter<C>,
        clock: C, admission: InteractionAcknowledgementAdmission, guildID: GuildID? = nil,
        configuration: GatewayEventHandlerConfiguration = try! .init(), authority: GatewayHandlerAuthority? = nil,
        maximumPendingInteractions: Int = 256, maximumPendingBytes: Int = 8 * 1_024 * 1_024,
        maximumConcurrentHandlers: Int = 64, maximumDefinitionBytes: Int = 1_048_576,
        limits: JSONLimits = .default, serializesPerShard: Bool,
        deadlinePolicy: GatewayInteractionDeadlinePolicy,
        failurePolicy: GatewayInvocationFailurePolicy = .failFast, failureObserver: BotFailureObserver? = nil,
        timing: OperationTiming? = nil, intervals: DiscordIntervalTiming? = nil) throws {
        guard deadlinePolicy.maximumInitialHandlers <= configuration.maximumConcurrentHandlers else {
            throw DiscordError.validation(.invalidValue)
        }
        let progressClock = InteractionClock(clock), progressLedger = BotProgressLedger()
        self.progress = progressLedger
        self.applicationID = applicationID
        self.services = services
        self.clock = progressClock
        transportClock = clock
        self.admission = admission
        self.limits = limits
        overloadPolicy = .queue
        self.deadlinePolicy = deadlinePolicy
        initialTickets = GatewayInitialHandlerTickets(maximum: deadlinePolicy.maximumInitialHandlers)
        self.failurePolicy = failurePolicy
        self.failureObserver = failureObserver
        self.timing = timing
        self.intervals = intervals
        router = try commands.makeRouter(maximumConcurrentHandlers: maximumConcurrentHandlers)
        reconciler = try CommandReconciler(applicationID: applicationID, guildID: guildID,
            definitions: commands.definitions, maximumDefinitionBytes: maximumDefinitionBytes)
        hub = GatewayEventHub(configuration: try .init(maximumSubscriptions: 1,
            maximumBufferedEvents: maximumPendingInteractions, maximumBufferedBytes: maximumPendingBytes,
            maximumEventsPerSubscription: maximumPendingInteractions, maximumBytesPerSubscription: maximumPendingBytes))
        handlerAuthority = authority
        dispatcher = GatewayEventHandlerDispatcher(configuration: configuration, authority: authority,
            serializesPerShard: serializesPerShard, timing: timing, intervals: intervals,
            admissionObserver: { progressLedger.succeeded(.admission, at: progressClock.now) })
    }

    /// Explicitly reconciles this catalog through the existing bot REST service and managed-name owner.
    /// - Parameter deadline: Optional overall deadline in the shared REST clock domain, default nil.
    /// - Returns: Existing unchanged/upsert report; unmanaged commands are preserved.
    /// - Throws: Existing scope/read/schema failures, overlapping reconciliation or partial mutation outcomes.
    /// Construction, preparation and serving never invoke this method or make registration requests.
    public func synchronize(deadline: C.Instant? = nil) async throws -> CommandSyncReport {
        try await reconciler.synchronize(using: services.services.rest, deadline: deadline)
    }

    /// Readies the sole private bounded subscription before installing the trusted client receiver.
    /// - Parameter client: Exact owned client; it must be idle and may admit only one interaction receiver.
    /// - Throws: Cancellation, repeated preparation, stopped owner or client/hub admission errors.
    /// Partial setup closes the subscription; no client, command handler, HTTP operation or factory runs.
    package func prepare<L: ShardLeaseStore>(client: DiscordClient<C, L>) async throws where L.LeaseClock == C {
        guard !prepared else { throw GatewayInteractionFailure.alreadyPrepared }
        prepared = true
        DiscordLog.makeLogger("bot.interactions").debug("Trusted Gateway interaction bridge preparation started", metadata: ["dk.event": "bot_dsl.interactions.preparing"])
        do {
            try Task.checkCancellation()
            guard !stopped else { throw CancellationError() }
            let subscription = try await hub.subscribe()
            self.subscription = subscription
            DiscordLog.makeLogger("bot.interactions").trace("Private Gateway interaction subscription acquired", metadata: ["dk.event": "bot_dsl.interactions.subscription_acquired"])
            try await client.setInteractionHandler({ event in try await self.receive(event) },
                mode: deadlinePolicy == nil ? .serial : .split)
            sampleClient = { [weak client] in await client?.snapshot() }
            DiscordLog.makeLogger("bot.interactions").trace("Private trusted client interaction receiver installed", metadata: ["dk.event": "bot_dsl.interactions.receiver_installed"])
            try Task.checkCancellation()
            guard !stopped else { throw CancellationError() }
            DiscordLog.makeLogger("bot.interactions").debug("Trusted Gateway interaction bridge prepared", metadata: ["dk.event": "bot_dsl.interactions.prepared"])
        } catch {
            await cancel()
            throw error
        }
    }

    /// Admits only client-owned socket input, retaining its original monotonic receipt-age observation.
    /// - Parameter event: Actual client ingestion dispatch, before optional user cache projection.
    /// - Throws: Cancellation, missing receipt provenance, closed input or queue-overflow failure.
    /// This operation only enqueues; it never decodes payloads, invokes response factories or executes handlers.
    internal func receive(_ event: GatewayEvent) async throws {
        DiscordLog.makeLogger("bot.interactions").trace("Gateway interaction input admission started", metadata: ["dk.event": "bot_dsl.interactions.receiving"])
        try Task.checkCancellation()
        guard !stopped else { throw CancellationError() }
        guard event.elapsedSinceReceipt != nil else {
            progress.failed(.interactionReceipt, reason: .untrustedReceipt)
            throw GatewayInteractionFailure.untrustedEvent
        }
        if deadlinePolicy != nil {
            guard event.readyAtReceipt == true, event.projectionAdmission != nil else {
                progress.failed(.interactionReceipt, reason: .untrustedReceipt)
                throw GatewayInteractionFailure.untrustedEvent
            }
        }
        guard event.opcode == 0, event.name == "INTERACTION_CREATE" else { return }
        progress.receipt(at: clock.now)
        let publication = await hub.publish(event)
        guard publication.delivered == 1, publication.terminated == 0 else {
            progress.failed(.privateOffer,
                reason: publication.terminated > 0 ? .privateQueueOverflow : .privateQueueClosed)
            progress.drop(expired: false)
            let previous = progress.snapshot(at: clock.now).lastSuccessfulTransition
            DiscordLog.makeLogger("bot.interactions").warning("Trusted interaction queue cannot preserve continuity", metadata: [
                "dk.event": "bot_dsl.interactions.delivery_failed", "dk.stage": "private_delivery",
                "dk.last_successful_stage": .string(previous?.rawValue ?? "none")])
            throw GatewayEventDeliveryFailure.resynchronizationRequired
        }
        progress.privateOffer(at: clock.now)
        DiscordLog.makeLogger("bot.interactions").trace("Trusted Gateway interaction queued", metadata: ["dk.event": "bot_dsl.interactions.queued"])
    }

    /// Runs the prepared private dispatcher until failure or supervised cancellation, joining all handlers.
    /// - Parameter reportingStage: Internal supervised composition option, default false. True preserves
    ///   an operation-stage envelope for the runtime, which unwraps the original error before public rethrow.
    /// - Throws: Repeated/missing preparation, malformed/wrong-application input, owner/continuity errors
    ///   or cancellation. Fail-fast also propagates invocation failures unchanged. Explicit continuation
    ///   observes handler/response and unmatched-command failures after releasing all invocation ownership.
    /// Cancellation closes the queue and awaits cooperative callbacks; noncooperative injected work cannot
    /// be forcibly terminated. Receipt-relative three-second and fifteen-minute response limits are unchanged.
    package func run(reportingStage: Bool = false) async throws {
        guard !started else { throw GatewayInteractionFailure.alreadyRun }
        started = true
        guard prepared, let subscription else { throw GatewayInteractionFailure.notPrepared }
        DiscordLog.makeLogger("bot.interactions").info("Trusted Gateway interaction dispatcher started", metadata: ["dk.event": "bot_dsl.interactions.started"])
        do {
            try Task.checkCancellation()
            guard !stopped else { throw CancellationError() }
            let dispatcher = self.dispatcher, applicationID = self.applicationID, services = self.services
            let clock = self.clock, transportClock = self.transportClock
            let admission = self.admission, router = self.router, limits = self.limits
            let policy = failurePolicy, observer = failureObserver, timing = self.timing, intervals = self.intervals
            let progress = self.progress
            let overload = try makeOverload()
            let deadline: GatewayEventHandlerDeadline?
            if deadlinePolicy != nil { deadline = try makeDeadline() }
            else { deadline = nil }
            let task = Task {
                if let deadline {
                    try await dispatcher.run(subscription: subscription, deadline: deadline)
                    return
                }
                try await dispatcher.run(subscription: subscription, overload: overload) { event in
                    do {
                        DiscordLog.makeLogger("bot.interactions").trace("Decoding trusted Gateway interaction envelope", metadata: ["dk.event": "bot_dsl.interactions.decoding"])
                        let transportOrigin = transportClock.now
                        let responseNow = clock.now
                        guard let age = event.elapsedSinceReceipt, age >= .zero else {
                            throw GatewayInteractionFailure.untrustedEvent
                        }
                        let deadlines = InteractionDeadlines(
                            initial: transportOrigin.advanced(by: InteractionResponder.initialResponseWindow - age),
                            token: transportOrigin.advanced(by: .seconds(900) - age))
                        let receivedAt = responseNow - age
                        if let timing { timing.record(.gatewayReceiveToAdmission, elapsed: age) }
                        guard let dispatch = try event.decodeDispatch(limits: limits),
                              case .interactionCreate(let interaction) = dispatch else {
                            throw GatewayInteractionFailure.untrustedEvent
                        }
                        guard interaction.applicationID == applicationID else { throw GatewayInteractionFailure.wrongApplication }
                        guard CommandRouteKey.incoming(interaction) != nil else {
                            throw DiscordError.validation(.invalidValue)
                        }
                        progress.succeeded(.validatedInteraction, at: clock.now)
                        DiscordLog.makeLogger("bot.interactions").trace("Trusted interaction provenance and application validated", metadata: ["dk.event": "bot_dsl.interactions.validated"])
                        let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway,
                            clock: clock, sink: services.responseSink(for: interaction, deadlines: deadlines,
                                progress: progress, progressClock: clock), admission: admission,
                            receivedAt: receivedAt, timing: timing, intervals: intervals)
                        if timing != nil, let admittedAt = OperationTimingScope.gatewayAdmission {
                            await responder.installGatewayTiming(receiptAge: { clock.now - receivedAt }, admittedAt: admittedAt)
                        }
                        let context = try InteractionContext(interaction: interaction, deliveryMode: .gateway, responder: responder)
                        DiscordLog.makeLogger("bot.interactions").trace("Gateway response ownership normalized for routing", metadata: ["dk.event": "bot_dsl.interactions.normalized"])
                        do {
                            try await InteractionFailureScope.$captureOperationFailures.withValue(true) {
                                guard try await router.route(context, onAdmitted: {
                                    progress.succeeded(.routeStarted, at: clock.now)
                                }) else { throw GatewayInteractionFailure.unmatchedCommand }
                            }
                            progress.succeeded(.invocationCompleted, at: clock.now)
                            DiscordLog.makeLogger("bot.interactions").debug("Trusted Gateway interaction completed", metadata: ["dk.event": "bot_dsl.interactions.completed"])
                        } catch {
                            let operation = error as? InteractionOperationFailure
                            let original = operation?.underlying ?? error
                            if original is CancellationError {
                                progress.failed(.invocationCompleted, reason: .cancellation)
                                throw original
                            }
                            let missing: BotProgressStage = switch operation?.stage {
                            case .handler: .invocationCompleted
                            case .acknowledgement: .initialResponse
                            case .continuation: .continuation
                            case .preparation, .none: .routeStarted
                            }
                            let reason: BotProgressFailure = operation?.stage == .handler
                                ? .ownerFailure : Self.progressFailure(original)
                            progress.failed(missing, reason: reason)
                            let stage: BotFailureStage = switch operation?.stage {
                            case .preparation, .none: .interactions
                            case .handler: .handler
                            case .acknowledgement: .acknowledgement
                            case .continuation: .continuation
                            }
                            let diagnosticSource: any Error = switch operation?.ownerFailure {
                            case .rateLimit(let failure): failure
                            case .transport(let failure): failure
                            case .none: original
                            }
                            let diagnostic = BotFailureDiagnostic(classifying: diagnosticSource, stage: stage)
                            observer?(diagnostic)
                            if policy == .continueInvocations,
                               operation?.ownerFailure == nil,
                               Self.canContinue(original, stage: operation?.stage), !Task.isCancelled {
                                Self.logInvocation(diagnostic)
                                return
                            }
                            throw BotFailureObservationError(original: original, diagnostic: diagnostic)
                        }
                    } catch {
                        if error is CancellationError {
                            progress.failed(.validatedInteraction, reason: .cancellation)
                            throw error
                        }
                        if error is BotFailureObservationError { throw error }
                        let reason: BotProgressFailure = (error as? GatewayInteractionFailure) == .untrustedEvent
                            ? .malformedInteraction : Self.progressFailure(error)
                        progress.failed(.validatedInteraction, reason: reason)
                        throw BotFailureObservationError(original: error,
                            diagnostic: BotFailureDiagnostic(classifying: error, stage: .interactions))
                    }
                }
            }
            runTask = task
            try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
            runTask = nil
            try Task.checkCancellation()
            if stopped { throw CancellationError() }
        } catch {
            await cancel()
            runTask = nil
            progress.succeeded(.cleanupCompleted, at: clock.now)
            if !reportingStage, let failure = error as? BotFailureObservationError { throw failure.original }
            throw error
        }
        await cancel()
        progress.succeeded(.cleanupCompleted, at: clock.now)
        DiscordLog.makeLogger("bot.interactions").info("Trusted Gateway interaction dispatcher stopped", metadata: ["dk.event": "bot_dsl.interactions.stopped"])
    }

    /// Builds the package's nonqueuing path without changing legacy overload behavior.
    /// - Returns: Bound private preflight, normal execution and one-slot refusal callbacks.
    /// - Throws: Invalid configuration if this method is called without an explicit deadline policy.
    private func makeDeadline() throws -> GatewayEventHandlerDeadline {
        guard let deadlinePolicy, initialTickets != nil else {
            throw DiscordError.validation(.invalidValue)
        }
        let observer = deadlinePolicy.observer
        return GatewayEventHandlerDeadline(preflight: { event in
            do {
                let result = try await self.deadlinePreflight(event)
                switch result {
                case .normal, .refuse:
                    self.progress.succeeded(.validatedInteraction, at: self.clock.now)
                case .unserved: break
                }
                return result
            } catch {
                self.progress.failed(.validatedInteraction, reason: Self.progressFailure(error))
                if (error as? GatewayInteractionFailure) == .unmatchedCommand {
                    try await self.reportDeadlineFailure(error)
                    // An old route has no safe response, but must not end a continuing dispatcher.
                    return .unserved(.unsupportedRefusal)
                }
                throw error
            }
        }, handle: { event in
            try await self.deadlineHandle(event)
        }, refuse: { event, reason in
            self.progress.failed(.admission, reason: Self.progressAdmissionReason(reason))
            self.progress.beginRefusal()
            defer { self.progress.endRefusal() }
            try await self.deadlineRefuse(event, reason: reason)
        }, unserved: { reason in
            self.progress.failed(.admission, reason: Self.progressAdmissionReason(reason))
            self.progress.drop(expired: reason == .expiredBeforeExecution)
            observer?(GatewayInteractionDeadlineOutcome(reason: Self.deadlineReason(reason), delivery: nil))
        })
    }

    /// Validates one private event's immutable route and typed command shape before any normal or busy effect.
    /// - Parameter event: Client-owned split-intake copy with original socket receipt observation.
    /// - Returns: Exact application-owned interaction, progress capability and current age.
    /// - Throws: Untrusted, malformed, foreign or invalid command/menu input without creating a callback.
    private func deadlineInput(_ event: GatewayEvent) throws
        -> (Interaction, GatewayProjectionAdmission, Duration) {
        guard event.opcode == 0, event.name == "INTERACTION_CREATE", event.readyAtReceipt == true,
              let progress = event.projectionAdmission,
              let age = event.elapsedSinceReceipt, age >= .zero else {
            throw GatewayInteractionFailure.untrustedEvent
        }
        guard let dispatch = try event.decodeDispatch(limits: limits),
              case .interactionCreate(let interaction) = dispatch else {
            throw GatewayInteractionFailure.untrustedEvent
        }
        guard interaction.applicationID == applicationID else { throw GatewayInteractionFailure.wrongApplication }
        if interaction.type.knownValue != nil, interaction.type.knownValue != .ping,
           CommandRouteKey.incoming(interaction) == nil {
            throw DiscordError.validation(.invalidValue)
        }
        if interaction.type.knownValue == .applicationCommand,
           case .value(.command(let data)) = interaction.data,
           data.type.knownValue == .user || data.type.knownValue == .message {
            try validateContextMenuInvocation(data)
        }
        return (interaction, progress, age)
    }

    /// Checks whether a validated command has the exact fixed-message refusal shape.
    /// - Parameter interaction: Application-owned typed invocation already checked for menu target shape.
    /// - Returns: True only for slash, user-menu and message-menu commands.
    private nonisolated static func supportsBusyRefusal(_ interaction: Interaction) -> Bool {
        guard interaction.type.knownValue == .applicationCommand,
              case .value(.command(let data)) = interaction.data else { return false }
        switch data.type.knownValue {
        case .chatInput, .user, .message: return true
        default: return false
        }
    }

    /// Makes one prompt receipt and predecessor decision before dispatcher capacity is claimed.
    /// - Parameter event: Private split-ingestion event; public copies have no capability and fail closed.
    /// - Returns: Normal admission, one busy refusal, or a counted unserved result.
    /// - Throws: Untrusted, foreign, malformed or unmatched input before business logic.
    private func deadlinePreflight(_ event: GatewayEvent) async throws -> GatewayEventHandlerPreflight {
        _ = transportClock.now
        _ = clock.now
        let (interaction, progress, age) = try deadlineInput(event)
        guard age < InteractionResponder.initialResponseWindow else { return .unserved(.expiredBeforeExecution) }
        guard interaction.type.knownValue != nil, interaction.type.knownValue != .ping else {
            return .unserved(.unsupportedRefusal)
        }
        guard let key = CommandRouteKey.incoming(interaction), await router.contains(key) else {
            if interaction.type.knownValue == .applicationCommandAutocomplete ||
                interaction.type.knownValue == .modalSubmit {
                return .unserved(.unsupportedRefusal)
            }
            throw GatewayInteractionFailure.unmatchedCommand
        }
        let observed = await progress.observe()
        guard observed.valid else { return .unserved(.invalidGeneration) }
        guard let currentAge = event.elapsedSinceReceipt, currentAge >= .zero else {
            throw GatewayInteractionFailure.untrustedEvent
        }
        guard currentAge < InteractionResponder.initialResponseWindow else {
            return .unserved(.expiredBeforeExecution)
        }
        if observed.completed < progress.requiredPredecessor {
            return Self.supportsBusyRefusal(interaction) ? .refuse(.predecessorIncomplete) :
                .unserved(.unsupportedRefusal)
        }
        return .normal
    }

    /// Executes one already local/shared-admitted task after exact initial and router claims.
    /// - Parameter event: Validated private event carried by the dispatcher.
    /// - Returns: Nil after normal completion, or a reason that requires one refusal/unserved decision.
    /// - Throws: Terminal owner or unrecovered invocation failure after all partial claims unwind.
    private func deadlineHandle(_ event: GatewayEvent) async throws -> GatewayEventHandlerDeadlineReason? {
        let preflight: GatewayEventHandlerPreflight
        do { preflight = try await deadlinePreflight(event) }
        catch {
            if (error as? GatewayInteractionFailure) == .unmatchedCommand {
                try reportDeadlineFailure(error)
                return .unsupportedRefusal
            }
            throw error
        }
        switch preflight {
        case .normal: break
        case .refuse(let reason), .unserved(let reason): return reason
        }
        _ = transportClock.now
        let responseNow = clock.now
        let (interaction, progress, age) = try deadlineInput(event)
        let receivedAt = responseNow - age
        let key = try requireRoute(interaction)
        guard let tickets = initialTickets else { throw DiscordError.validation(.invalidValue) }
        guard let ticket = await tickets.reserve() else { return .initialHandlersFull }
        let reservation: CommandRouterReservation
        do {
            guard let claimed = try await router.reserve(key) else { throw GatewayInteractionFailure.unmatchedCommand }
            reservation = claimed
        } catch {
            await tickets.release(ticket)
            if (error as? DiscordError) == .validation(.limitExceeded) { return .routerFull }
            if (error as? GatewayInteractionFailure) == .unmatchedCommand {
                try reportDeadlineFailure(error)
                return .unsupportedRefusal
            }
            throw error
        }
        let lifetime = GatewayInvocationLifetime()
        do {
            let transportOrigin = transportClock.now
            let responseOffset = clock.now
            guard let currentAge = event.elapsedSinceReceipt, currentAge >= .zero else {
                throw GatewayInteractionFailure.untrustedEvent
            }
            let deadlines = InteractionDeadlines(
                initial: transportOrigin.advanced(by: InteractionResponder.initialResponseWindow - currentAge),
                token: transportOrigin.advanced(by: .seconds(900) - currentAge))
            timing?.record(.gatewayReceiveToAdmission, elapsed: currentAge)
            let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway,
                clock: clock, sink: services.responseSink(for: interaction, deadlines: deadlines,
                    progress: self.progress, progressClock: clock),
                admission: admission, receivedAt: responseOffset - currentAge, timing: timing, intervals: intervals)
            let responseClock = clock
            if timing != nil, let admittedAt = OperationTimingScope.gatewayAdmission {
                await responder.installGatewayTiming(receiptAge: { responseClock.now - receivedAt }, admittedAt: admittedAt)
            }
            await responder.installInitialConfirmation { await tickets.confirm(ticket) }
            let check = Self.executionAdmission(clock: clock, receivedAt: receivedAt,
                progress: progress, responder: responder, lifetime: lifetime)
            let context = try InteractionContext(interaction: interaction, deliveryMode: .gateway,
                responder: responder, executionAdmission: check)
            try await context.checkExecutionAdmission()
            let matched = try await InteractionFailureScope.$captureOperationFailures.withValue(true) {
                try await router.route(context, reserved: reservation, onAdmitted: {
                    self.progress.succeeded(.routeStarted, at: self.clock.now)
                })
            }
            guard matched else {
                throw GatewayInteractionFailure.unmatchedCommand
            }
            lifetime.finish()
            await router.release(reservation)
            await tickets.release(ticket)
            self.progress.succeeded(.invocationCompleted, at: clock.now)
            return nil
        } catch {
            lifetime.finish()
            await router.release(reservation)
            await tickets.release(ticket)
            let original = (error as? InteractionOperationFailure)?.underlying ?? error
            if (original as? GatewayInteractionFailure) == .expiredBeforeExecution { return .expiredBeforeExecution }
            if (original as? GatewayInteractionFailure) == .invalidGeneration { return .invalidGeneration }
            try reportDeadlineFailure(error)
            return (original as? GatewayInteractionFailure) == .unmatchedCommand ? .unsupportedRefusal : nil
        }
    }

    /// Builds the actual repeated effect fence used by policy, router and every typed handler.
    /// - Parameters:
    ///   - clock: Stable responder clock origin shared with original receipt age.
    ///   - receivedAt: Original receipt offset; no queued operation can move it forward.
    ///   - progress: Private run/shard predecessor and generation capability.
    ///   - responder: Unique callback state owner, including confirmed deferral and token expiry.
    ///   - lifetime: Synchronously invalidated bounded handler owner.
    /// - Returns: Sendable recheck with no new effect, timer or replay authority.
    internal nonisolated static func executionAdmission(clock: InteractionClock, receivedAt: Duration,
        progress: GatewayProjectionAdmission, responder: InteractionResponder,
        lifetime: GatewayInvocationLifetime) -> @Sendable () async throws -> Void {
        {
            try Task.checkCancellation()
            guard lifetime.isLive() else { throw CancellationError() }
            let position = await progress.observe()
            guard position.valid, position.completed >= progress.requiredPredecessor else {
                throw GatewayInteractionFailure.invalidGeneration
            }
            let state = await responder.snapshot()
            let now = clock.now
            switch state {
            case .pending:
                guard now < receivedAt + InteractionResponder.initialResponseWindow else {
                    throw GatewayInteractionFailure.expiredBeforeExecution
                }
            case .acknowledged:
                guard now < receivedAt + .seconds(900) else { throw InteractionLifecycleError.tokenExpired }
            case .acknowledging: throw InteractionLifecycleError.initialResponseInFlight
            case .indeterminate: throw InteractionLifecycleError.indeterminateAcknowledgement
            case .expired:
                if now >= receivedAt + .seconds(900) { throw InteractionLifecycleError.tokenExpired }
                throw GatewayInteractionFailure.expiredBeforeExecution
            }
            try Task.checkCancellation()
            guard (await progress.observe()).valid, lifetime.isLive() else {
                throw GatewayInteractionFailure.invalidGeneration
            }
        }
    }

    /// Extracts the exact route key from a previously validated typed interaction.
    /// - Parameter interaction: Application-owned input checked by `deadlineInput`.
    /// - Returns: Complete bounded route identity.
    /// - Throws: Invalid-value if the route shape changed unexpectedly.
    private nonisolated func requireRoute(_ interaction: Interaction) throws -> CommandRouteKey {
        guard let key = CommandRouteKey.incoming(interaction) else { throw DiscordError.validation(.invalidValue) }
        return key
    }

    /// Applies the established isolated-invocation policy only after all normal credits are released.
    /// - Parameter error: Original route, handler or response failure with optional operation stage.
    /// - Throws: Terminal original failure with its safe stage observation.
    private func reportDeadlineFailure(_ error: any Error) throws {
        let operation = error as? InteractionOperationFailure
        let original = operation?.underlying ?? error
        if original is CancellationError {
            progress.failed(.invocationCompleted, reason: .cancellation)
            throw original
        }
        let missing: BotProgressStage = switch operation?.stage {
        case .handler: .invocationCompleted
        case .acknowledgement: .initialResponse
        case .continuation: .continuation
        case .preparation, .none: .routeStarted
        }
        let reason: BotProgressFailure = operation?.stage == .handler
            ? .ownerFailure : Self.progressFailure(original)
        progress.failed(missing, reason: reason)
        let stage: BotFailureStage = switch operation?.stage {
        case .preparation, .none: .interactions
        case .handler: .handler
        case .acknowledgement: .acknowledgement
        case .continuation: .continuation
        }
        let diagnosticSource: any Error = switch operation?.ownerFailure {
        case .rateLimit(let failure): failure
        case .transport(let failure): failure
        case .none: original
        }
        let diagnostic = BotFailureDiagnostic(classifying: diagnosticSource, stage: stage)
        failureObserver?(diagnostic)
        if failurePolicy == .continueInvocations, operation?.ownerFailure == nil,
           Self.canContinue(original, stage: operation?.stage), !Task.isCancelled {
            Self.logInvocation(diagnostic)
            return
        }
        throw BotFailureObservationError(original: original, diagnostic: diagnostic)
    }

    /// Attempts one existing fixed busy callback while retaining the first admission reason.
    /// - Parameters:
    ///   - event: Private interaction already counted by the dispatcher refusal child.
    ///   - reason: First normal admission obstruction, preserved through response delivery.
    /// - Throws: Terminal owner or transport failure after callback cleanup.
    private func deadlineRefuse(_ event: GatewayEvent, reason: GatewayEventHandlerDeadlineReason) async throws {
        guard let policy = deadlinePolicy else { throw DiscordError.validation(.invalidValue) }
        let outcomeReason = Self.deadlineReason(reason)
        if reason == .expiredBeforeExecution || reason == .invalidGeneration || reason == .unsupportedRefusal {
            policy.observer?(GatewayInteractionDeadlineOutcome(reason: outcomeReason, delivery: nil))
            return
        }
        let transportOrigin = transportClock.now
        let responseNow = clock.now
        let (interaction, progress, age) = try deadlineInput(event)
        guard Self.supportsBusyRefusal(interaction) else {
            policy.observer?(GatewayInteractionDeadlineOutcome(reason: outcomeReason, delivery: nil))
            return
        }
        guard age < InteractionResponder.initialResponseWindow else {
            policy.observer?(GatewayInteractionDeadlineOutcome(reason: outcomeReason, delivery: .expired))
            return
        }
        guard (await progress.observe()).valid else {
            policy.observer?(GatewayInteractionDeadlineOutcome(reason: outcomeReason, delivery: nil))
            return
        }
        let deadline = transportOrigin.advanced(by: InteractionResponder.initialResponseWindow - age)
        let tokenDeadline = transportOrigin.advanced(by: .seconds(900) - age)
        let evidence = HTTPSubmissionEvidence()
        let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway, clock: clock,
            sink: services.refusalSink(for: interaction,
                deadlines: InteractionDeadlines(initial: deadline, token: tokenDeadline), evidence: evidence,
                progress: self.progress, progressClock: clock), admission: admission,
            receivedAt: responseNow - age, intervals: intervals)
        let message = try InteractionMessageCreate(content: .value("The bot is busy. Try again shortly."),
            allowedMentions: .value(MessageAllowedMentions(parse: [])), flags: .value(.ephemeral))
        try await Self.sendBusy(message, responder: responder, evidence: evidence, clock: transportClock,
            deadline: deadline, observe: { delivery in
                policy.observer?(GatewayInteractionDeadlineOutcome(reason: outcomeReason, delivery: delivery))
            }, failureObserver: failureObserver)
    }

    /// Converts a package-only scheduler reason to its public content-free observation.
    /// - Parameter reason: First scheduling or proof obstruction.
    /// - Returns: Corresponding stable public category.
    private nonisolated static func deadlineReason(_ reason: GatewayEventHandlerDeadlineReason)
        -> GatewayInteractionDeadlineReason {
        switch reason {
        case .predecessorIncomplete: .predecessorIncomplete
        case .serialShardOccupied: .serialShardOccupied
        case .localHandlersFull: .localHandlersFull
        case .sharedHandlersFull: .sharedHandlersFull
        case .routerFull: .routerFull
        case .initialHandlersFull: .initialHandlersFull
        case .retainedCapacity: .retainedCapacity
        case .expiredBeforeExecution: .expiredBeforeExecution
        case .invalidGeneration: .invalidGeneration
        case .unsupportedRefusal: .unsupportedRefusal
        }
    }

    /// Preserves the first exact admission obstruction without payload or callback text.
    /// - Parameter reason: Package scheduler's closed local/shared/continuity decision.
    /// - Returns: Stable public progress reason at the admission boundary.
    private nonisolated static func progressAdmissionReason(_ reason: GatewayEventHandlerDeadlineReason)
        -> BotProgressFailure {
        switch reason {
        case .predecessorIncomplete: .predecessorIncomplete
        case .serialShardOccupied: .serialShardOccupied
        case .localHandlersFull: .localHandlersFull
        case .sharedHandlersFull: .sharedHandlersFull
        case .routerFull: .routerFull
        case .initialHandlersFull: .initialHandlersFull
        case .retainedCapacity: .retainedCapacity
        case .expiredBeforeExecution: .expiredBeforeEntry
        case .invalidGeneration: .invalidGeneration
        case .unsupportedRefusal: .unsupportedRefusal
        }
    }

    /// Creates a refusal policy for this single run, retaining only the existing immutable service authorities.
    /// - Returns: Nil for the legacy queue, or a policy for trusted overloaded application commands.
    /// - Throws: A model validation error if the fixed reply cannot be constructed.
    private func makeOverload() throws -> GatewayEventHandlerOverload? {
        guard case .busy(let observe) = overloadPolicy else { return nil }
        let applicationID = self.applicationID, services = self.services
        let clock = self.clock, transportClock = self.transportClock
        let admission = self.admission, limits = self.limits
        let intervals = self.intervals, observer = failureObserver, progress = self.progress
        let message = try InteractionMessageCreate(content: .value("The bot is busy. Try again shortly."),
            allowedMentions: .value(MessageAllowedMentions(parse: [])), flags: .value(.ephemeral))
        return GatewayEventHandlerOverload(isEligible: { event in
            let interaction = try Self.busyInteraction(event, applicationID: applicationID, limits: limits)
            guard interaction.type.knownValue == .applicationCommand,
                  case .value(.command(let data)) = interaction.data else { return false }
            switch data.type.knownValue {
            case .chatInput: return true
            case .user, .message:
                try validateContextMenuInvocation(data)
                return true
            default: return false
            }
        }, refuse: { event in
            progress.failed(.admission, reason: .normalAdmissionUnavailable)
            progress.beginRefusal()
            defer { progress.endRefusal() }
            // Sample the typed origin before reading receipt age so scheduling cannot extend the window.
            let transportOrigin = transportClock.now
            let responseNow = clock.now
            guard let age = event.elapsedSinceReceipt, age >= .zero else { throw GatewayInteractionFailure.untrustedEvent }
            let interaction = try Self.busyInteraction(event, applicationID: applicationID, limits: limits)
            let deadlines = InteractionDeadlines(
                initial: transportOrigin.advanced(by: InteractionResponder.initialResponseWindow - age),
                token: transportOrigin.advanced(by: .seconds(900) - age))
            let evidence = HTTPSubmissionEvidence()
            let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway, clock: clock,
                sink: services.refusalSink(for: interaction, deadlines: deadlines, evidence: evidence,
                    progress: progress, progressClock: clock), admission: admission,
                receivedAt: responseNow - age, intervals: intervals)
            try await Self.sendBusy(message, responder: responder, evidence: evidence, clock: transportClock,
                                    deadline: deadlines.initial, observe: observe, failureObserver: observer)
        }, drop: { _ in
            progress.failed(.admission, reason: .retainedCapacity)
            progress.drop(expired: false)
            observe?(.capacityExceeded)
        })
    }

    /// Validates the exact trusted event before any refused callback can acquire a response owner.
    /// - Parameters:
    ///   - event: Event delivered by the sole private subscription.
    ///   - applicationID: Exact expected application owner.
    ///   - limits: Existing JSON and interaction decoder bounds.
    /// - Returns: Validated input without retaining additional copies or executing a route.
    /// - Throws: Untrusted or malformed event, wrong application or invalid route shape.
    private nonisolated static func busyInteraction(_ event: GatewayEvent, applicationID: ApplicationID,
                                                     limits: JSONLimits) throws -> Interaction {
        guard let age = event.elapsedSinceReceipt, age >= .zero,
              let dispatch = try event.decodeDispatch(limits: limits),
              case .interactionCreate(let interaction) = dispatch else { throw GatewayInteractionFailure.untrustedEvent }
        guard interaction.applicationID == applicationID else { throw GatewayInteractionFailure.wrongApplication }
        guard CommandRouteKey.incoming(interaction) != nil else { throw DiscordError.validation(.invalidValue) }
        return interaction
    }

    /// Sends exactly one reply through the original receipt-relative responder and joins its transport.
    /// - Parameters:
    ///   - message: Fixed private response with mentions disabled.
    ///   - responder: Sole initial response owner for the refused invocation.
    ///   - evidence: The linked REST operation's authoritative submission or rejection disposition.
    ///   - clock: Shared monotonic transport clock.
    ///   - deadline: Original receipt cutoff, used to distinguish rate denial from elapsed expiry.
    ///   - observe: Prompt content-free terminal outcome observer.
    ///   - failureObserver: Existing observer for terminal owner failure.
    /// - Throws: Cancellation or terminal host/transport ownership failures with their original diagnostic stage.
    /// Ordinary refusal errors end only the refusal and never fall back to normal routing.
    private nonisolated static func sendBusy(_ message: InteractionMessageCreate, responder: InteractionResponder,
        evidence: HTTPSubmissionEvidence, clock: C, deadline: C.Instant,
        observe: (@Sendable (GatewayInteractionOverloadOutcome) -> Void)?,
        failureObserver: BotFailureObserver?) async throws {
        do {
            try await InteractionFailureScope.$captureOperationFailures.withValue(true) {
                try await InteractionFailureScope.withOperationCapture {
                    do { try await responder.reply(message) }
                    catch { throw await InteractionFailureScope.annotate(error, at: .acknowledgement) }
                }
            }
            observe?(.responded)
        } catch {
            let operation = error as? InteractionOperationFailure
            let original = operation?.underlying ?? error
            let cancelled = original is CancellationError || (original as? DiscordError) == .cancelled
            let deadlineReached = clock.now >= deadline
            let outcome = busyOutcome(original, submission: evidence.snapshot(), cancelled: cancelled,
                                      deadlineReached: deadlineReached)
            observe?(outcome)
            if operation?.ownerFailure == nil {
                if cancelled {
                    try Task.checkCancellation()
                    if deadlineReached { return }
                    throw CancellationError()
                }
                if canContinue(original, stage: .acknowledgement) {
                    try Task.checkCancellation()
                    return
                }
            }
            let diagnosticSource: any Error = switch operation?.ownerFailure {
            case .rateLimit(let failure): failure
            case .transport(let failure): failure
            case .none: original
            }
            let diagnostic = BotFailureDiagnostic(classifying: diagnosticSource, stage: .acknowledgement)
            failureObserver?(diagnostic)
            throw BotFailureObservationError(original: original, diagnostic: diagnostic)
        }
    }

    /// Separates proven rejection and expiry from a callback that may have reached Discord.
    /// - Parameters:
    ///   - error: Original typed failure after joined response execution.
    ///   - submission: Final disposition from the transport handoff and rate authority.
    ///   - cancelled: Whether the failing callback returned a typed cancellation.
    ///   - deadlineReached: Whether the original receipt cutoff has elapsed.
    /// - Returns: A closed diagnostic without any interaction or arbitrary error text.
    private nonisolated static func busyOutcome(_ error: any Error, submission: HTTPSubmissionEvidence.Disposition,
                                                cancelled: Bool, deadlineReached: Bool)
        -> GatewayInteractionOverloadOutcome {
        if submission == .rateRejected { return .rateLimited }
        if cancelled {
            if submission == .possiblySubmitted { return .uncertain }
            return deadlineReached && !Task.isCancelled ? .expired : .cancelled
        }
        if case .unknownMutationOutcome = error as? DiscordError { return .uncertain }
        if let failure = error as? InteractionLifecycleError {
            switch failure {
            case .deadlineExceeded: return submission == .possiblySubmitted ? .uncertain : .expired
            case .tokenExpired: return .expired
            case .acknowledgementCapacityExceeded: return .capacityExceeded
            default: break
            }
        }
        if let response = error as? APIResponseError {
            if response.status == 429 { return .rateLimited }
            if response.code == 10062 { return .expired }
            if response.code == 40060 { return .uncertain }
            if (400...499).contains(response.status) { return .failed }
        }
        if let failure = error as? RateLimitFailure {
            switch failure {
            case .deadlineExceeded where deadlineReached: return .expired
            case .queueFull, .metadataFull, .deadlineExceeded, .reservationExpired: return .rateLimited
            default: return .failed
            }
        }
        if submission == .possiblySubmitted { return .uncertain }
        if (error as? TransportFailure) == .deadlineExceeded { return .expired }
        return .failed
    }

    /// Determines whether a failed, already authenticated invocation may release the dispatcher callback.
    /// - Parameters:
    ///   - error: Original error, inspected only by closed typed cases; no text or reflection is used.
    ///   - stage: Exact route/response stage, or nil only for an unmatched command.
    /// - Returns: False for preparation, cancellation and owner/control failures. Other matched handler
    ///   and response failures may end only their invocation; uncertainty never authorizes replay.
    private nonisolated static func canContinue(_ error: any Error, stage: InteractionOperationStage?) -> Bool {
        if error is CancellationError { return false }
        if let failure = error as? DiscordError, failure == .cancelled { return false }
        if stage == .preparation { return false }
        if let failure = error as? HTTPReadFailure, failure == .closed { return false }
        if let failure = error as? GatewayInteractionFailure { return failure == .unmatchedCommand }
        if error is GatewayFailure || error is GatewayEventDeliveryFailure || error is ClientFailure ||
            error is BotRuntimeFailure || error is BotRuntimeFailures || error is ShardOwnershipFailure ||
            error is RuntimeCleanupFailure { return false }
        if let failure = error as? RateLimitFailure {
            switch failure {
            case .closed, .invalidRequest, .unknownReservation, .coordinatorUnavailable: return false
            case .queueFull, .metadataFull, .deadlineExceeded, .reservationExpired: break
            }
        }
        if let failure = error as? TransportFailure {
            switch failure {
            case .closed, .concurrentRead, .invalidLimit, .scriptExhausted: return false
            case .deadlineExceeded, .chunkTooLarge: break
            }
        }
        if let failure = error as? InteractionLifecycleError {
            switch failure {
            case .invalidConfiguration, .contextMismatch: return false
            default: break
            }
        }
        return stage != nil
    }

    /// Emits one finite fixed diagnostic for an explicitly recovered invocation without retaining input.
    /// - Parameter diagnostic: Closed category/stage and optional numeric protocol evidence only.
    private nonisolated static func logInvocation(_ diagnostic: BotFailureDiagnostic) {
        var metadata = diagnostic.logMetadata
        metadata["dk.event"] = "bot_dsl.invocation.failed"
        DiscordLog.makeLogger("bot.interactions").notice("Gateway invocation failed; dispatcher continues by explicit policy", metadata: metadata)
    }

    /// Maps only typed closed invocation failures to a content-free first-miss reason.
    /// - Parameter error: Original boundary failure, never formatted or reflected.
    /// - Returns: Specific known command shape or a conservative owner failure.
    private nonisolated static func progressFailure(_ error: any Error) -> BotProgressFailure {
        if error is CancellationError { return .cancellation }
        if let bridge = error as? GatewayInteractionFailure {
            switch bridge {
            case .untrustedEvent: return .untrustedReceipt
            case .wrongApplication: return .wrongApplication
            case .unmatchedCommand: return .unmatchedCommand
            case .expiredBeforeExecution: return .expiredEffect
            default: return .ownerFailure
            }
        }
        if let rate = error as? RateLimitFailure {
            switch rate {
            case .queueFull, .metadataFull: return .preflightDenied
            case .coordinatorUnavailable: return .authorityUnavailable
            default: return .ownerFailure
            }
        }
        if let discord = error as? DiscordError, case .validation = discord { return .malformedInteraction }
        return .ownerFailure
    }

    /// Reads aggregate router and private queue ownership for package regression evidence.
    /// - Returns: Current bounded counts; values are separate actor observations, not a transactional snapshot.
    internal func snapshot() async -> GatewayInteractionSnapshot {
        let queue = await hub.snapshot()
        return GatewayInteractionSnapshot(activeHandlers: await router.activeHandlerCount,
            initialHandlers: await initialTickets?.count() ?? 0,
            bufferedEvents: queue.bufferedEvents, bufferedBytes: queue.bufferedBytes, subscriptions: queue.subscriptions)
    }

    /// Samples bounded trusted-input, router, client and ordinary REST ownership without
    /// awaiting a command or taking a cross-actor transaction. Repeated samples change only
    /// `sampleSequence`; no effect or admission decision depends on this method.
    /// - Returns: Local monotonic observation time, finite counters, last transition/reason,
    ///   current gauges and sequential optional client/HTTP authority samples.
    public func progressSnapshot() async -> BotProgressSnapshot {
        let observedAt = clock.now
        if progressSamples < UInt64.max { progressSamples += 1 }
        let sampleSequence = progressSamples
        let state = progress.snapshot(at: observedAt)
        let generation: UInt64 = prepared ? 1 : 0
        let queue = await hub.snapshot()
        let handlers = await router.activeHandlerCount
        let phases = await initialTickets?.snapshot()
        let initial = phases?.pre ?? 0
        let shared = await handlerAuthority?.snapshot()
        let client = await sampleClient?()
        let scheduling = await services.schedulingSnapshots()
        let pools = await services.poolSnapshots()
        var result = BotProgressSnapshot(observedAt: observedAt, sampleSequence: sampleSequence,
            eventSequence: state.eventSequence, interactionReceipts: state.interactionReceipts,
            privateOffers: state.privateOffers, lastSuccessfulTransition: state.lastSuccessfulTransition,
            stageSuccesses: state.stageSuccesses, lastStageSuccessAt: state.lastStageSuccessAt,
            lastFailureStage: state.lastFailureStage, lastFailure: state.lastFailure,
            privateBufferedEvents: queue.bufferedEvents,
            privateBufferedBytes: queue.bufferedBytes, privateSubscriptions: queue.subscriptions,
            activeHandlers: handlers,
            initialHandlers: initial, runGeneration: generation, client: client,
            scheduling: scheduling.ordinary, initialScheduling: scheduling.initial,
            continuationScheduling: scheduling.continuation, diagnosticLoss: nil)
        result.firstMissingStage = state.firstMissingStage
        result.firstMissingReason = state.firstMissingReason
        result.oldestActiveAge = state.oldestActiveAge
        result.activeEffects = state.activeEffects
        result.effects = state.effects
        result.ordinaryPool = pools.ordinary
        result.initialPool = pools.initial
        result.continuationPool = pools.continuation
        result.internalObservationLoss = state.internalObservationLoss
        result.diagnosticLoss = intervals?.droppedObservations
        result.admission = BotAdmissionProgress(attempted: state.interactionReceipts,
            queued: queue.bufferedEvents,
            preResponseActive: phases?.pre,
            postResponseActive: phases?.post,
            sharedHeld: shared?.activeHandlers, sharedWaiting: shared?.waitingHandlers,
            sharedRefused: shared?.refusedHandlers, refusalActive: state.refusalActive,
            refused: state.refused, dropped: state.dropped,
            expiredBeforeEntry: state.expiredBeforeEntry,
            routeStarts: state.stageSuccesses[.routeStarted] ?? 0)
        return result
    }

    /// Stops private input and cancels the owning run without joining a callback that may request stop.
    /// Repeated calls release queued payloads. The runtime must still await `run` for handler cleanup;
    /// shared REST transports, rate/admission authorities and unrelated public subscriptions remain caller-owned.
    package func cancel() async {
        stopped = true
        runTask?.cancel()
        await subscription?.cancel()
        await hub.finish()
    }
}
