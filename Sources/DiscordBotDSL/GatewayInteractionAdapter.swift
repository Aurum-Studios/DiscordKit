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
    let activeHandlers: Int
    let bufferedEvents: Int
    let bufferedBytes: Int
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
    /// Stored opt-in policy used only by the private trusted interaction subscription.
    private let overloadPolicy: GatewayInteractionOverloadPolicy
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
        self.applicationID = applicationID
        self.services = services
        self.clock = InteractionClock(clock)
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
        dispatcher = GatewayEventHandlerDispatcher(configuration: configuration, authority: authority, timing: timing, intervals: intervals)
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
        self.applicationID = applicationID
        self.services = services
        self.clock = InteractionClock(clock)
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
        dispatcher = GatewayEventHandlerDispatcher(configuration: configuration, authority: authority,
            serializesPerShard: serializesPerShard, timing: timing, intervals: intervals)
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
            try await client.setInteractionHandler { event in try await self.receive(event) }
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
        guard event.elapsedSinceReceipt != nil else { throw GatewayInteractionFailure.untrustedEvent }
        guard event.opcode == 0, event.name == "INTERACTION_CREATE" else { return }
        let publication = await hub.publish(event)
        guard publication.delivered == 1, publication.terminated == 0 else {
            DiscordLog.makeLogger("bot.interactions").warning("Trusted interaction queue cannot preserve continuity", metadata: ["dk.event": "bot_dsl.interactions.delivery_failed"])
            throw GatewayEventDeliveryFailure.resynchronizationRequired
        }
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
            let overload = try makeOverload()
            let task = Task {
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
                        DiscordLog.makeLogger("bot.interactions").trace("Trusted interaction provenance and application validated", metadata: ["dk.event": "bot_dsl.interactions.validated"])
                        let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway,
                            clock: clock, sink: services.responseSink(for: interaction, deadlines: deadlines), admission: admission,
                            receivedAt: receivedAt, timing: timing, intervals: intervals)
                        if timing != nil, let admittedAt = OperationTimingScope.gatewayAdmission {
                            await responder.installGatewayTiming(receiptAge: { clock.now - receivedAt }, admittedAt: admittedAt)
                        }
                        let context = try InteractionContext(interaction: interaction, deliveryMode: .gateway, responder: responder)
                        DiscordLog.makeLogger("bot.interactions").trace("Gateway response ownership normalized for routing", metadata: ["dk.event": "bot_dsl.interactions.normalized"])
                        do {
                            try await InteractionFailureScope.$captureOperationFailures.withValue(true) {
                                guard try await router.route(context) else { throw GatewayInteractionFailure.unmatchedCommand }
                            }
                            DiscordLog.makeLogger("bot.interactions").debug("Trusted Gateway interaction completed", metadata: ["dk.event": "bot_dsl.interactions.completed"])
                        } catch {
                            let operation = error as? InteractionOperationFailure
                            let original = operation?.underlying ?? error
                            if original is CancellationError { throw original }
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
                        if error is CancellationError { throw error }
                        if error is BotFailureObservationError { throw error }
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
            if !reportingStage, let failure = error as? BotFailureObservationError { throw failure.original }
            throw error
        }
        await cancel()
        DiscordLog.makeLogger("bot.interactions").info("Trusted Gateway interaction dispatcher stopped", metadata: ["dk.event": "bot_dsl.interactions.stopped"])
    }

    /// Creates a refusal policy for this single run, retaining only the existing immutable service authorities.
    /// - Returns: Nil for the legacy queue, or a policy for trusted overloaded application commands.
    /// - Throws: A model validation error if the fixed reply cannot be constructed.
    private func makeOverload() throws -> GatewayEventHandlerOverload? {
        guard case .busy(let observe) = overloadPolicy else { return nil }
        let applicationID = self.applicationID, services = self.services
        let clock = self.clock, transportClock = self.transportClock
        let admission = self.admission, limits = self.limits
        let intervals = self.intervals, observer = failureObserver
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
                sink: services.refusalSink(for: interaction, deadlines: deadlines, evidence: evidence), admission: admission,
                receivedAt: responseNow - age, intervals: intervals)
            try await Self.sendBusy(message, responder: responder, evidence: evidence, clock: transportClock,
                                    deadline: deadlines.initial, observe: observe, failureObserver: observer)
        }, drop: { _ in observe?(.capacityExceeded) })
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

    /// Reads aggregate router and private queue ownership for package regression evidence.
    /// - Returns: Current bounded counts; values are separate actor observations, not a transactional snapshot.
    internal func snapshot() async -> GatewayInteractionSnapshot {
        let queue = await hub.snapshot()
        return GatewayInteractionSnapshot(activeHandlers: await router.activeHandlerCount,
            bufferedEvents: queue.bufferedEvents, bufferedBytes: queue.bufferedBytes, subscriptions: queue.subscriptions)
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
