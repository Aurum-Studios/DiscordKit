// File: Sources/DiscordBotDSL/BotServiceAdapter.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordClient
import DiscordCore
import DiscordHTTP
import DiscordInteractions
import DiscordModels
import DiscordTransport

/// Clock-independent typed REST access for explicitly injected command/event dependencies.
/// Implementations preserve existing endpoint authentication, mutation and cancellation ownership.
public protocol BotServiceProviding: Sendable {
    /// Executes an existing typed descriptor with an optional relative monotonic timeout.
    /// - Parameters:
    ///   - endpoint: Existing API v10 service contract; no hidden hydration or batching is introduced.
    ///   - timeout: Positive total duration no greater than one day, or nil for the executor's normal bounded lifetime.
    /// - Returns: Descriptor's decoded immutable response, including its empty/null semantics.
    /// - Throws: Invalid timeout or existing service, API, cancellation and uncertain mutation failures.
    func execute<Response: Sendable>(_ endpoint: Endpoint<Response>, timeout: Duration?) async throws -> Response
}

/// Explicit service composition over existing REST authorities. Ordinary authenticated operations
/// use the supplied `ServiceContext`; interaction-token clients are separately scoped and injected.
/// Construction starts no work, owns no transport cleanup and creates no per-token registry.
public struct BotServiceAdapter<C: Clock>: BotServiceProviding where C.Duration == Duration {
    public let services: ServiceContext<C>
    private let clock: C
    private let initialClient: @Sendable (Interaction) -> RESTClient<C>
    private let continuationServices: @Sendable (Interaction) -> ServiceContext<C>
    /// Optional aggregate reads; observation never invokes per-token client factories.
    private let initialScheduling: (@Sendable () async -> SchedulingSnapshot)?
    private let continuationScheduling: (@Sendable () async -> SchedulingSnapshot)?
    /// Optional real transport-pool reads; rate grants are never treated as sockets.
    private let ordinaryPool: (@Sendable () async -> BotHTTPPoolSnapshot?)?
    private let initialPool: (@Sendable () async -> BotHTTPPoolSnapshot?)?
    private let continuationPool: (@Sendable () async -> BotHTTPPoolSnapshot?)?

    /// Binds explicit bot services and per-interaction HTTP response authorities without invoking factories.
    /// - Parameters:
    ///   - services: Existing shared authenticated REST/cache-invalidation authority, usable before READY.
    ///   - clock: Same monotonic clock domain as response clients; remaining lifetimes become deadlines.
    ///   - initialClient: Factory for the exact interaction-token credential and dedicated callback
    ///     admission/coordinator. Its queue must be independent of ordinary REST; token/resource/server
    ///     rate authorities still require coordination across workers. Reuse one stable opaque rate identity
    ///     per token with `continuationServices`, and share the rate store. No factory is called at construction.
    ///   - continuationServices: Factory for that exact token's ordinary continuation REST executor and
    ///     shared entity invalidation callback. Share authority for matching tokens; never use a bot
    ///     credential for interaction path-token endpoints. The adapter retains no token-indexed state.
    ///   - initialScheduling: Optional read of the shared initial-callback authority. Nil reports unavailable.
    ///   - continuationScheduling: Optional independent edit/follow-up authority read. Nil reports unavailable.
    ///   - ordinaryPool: Optional actual ordinary transport-pool count reader, default unavailable.
    ///   - initialPool: Optional actual initial-callback transport-pool reader, default unavailable.
    ///   - continuationPool: Optional actual edit/follow-up transport-pool reader, default unavailable.
    ///     NIO owners may adapt `connectionCounts()`; Foundation/custom owners must supply their own facts.
    public init(services: ServiceContext<C>, clock: C,
        initialClient: @escaping @Sendable (Interaction) -> RESTClient<C>,
        continuationServices: @escaping @Sendable (Interaction) -> ServiceContext<C>,
        initialScheduling: (@Sendable () async -> SchedulingSnapshot)? = nil,
        continuationScheduling: (@Sendable () async -> SchedulingSnapshot)? = nil,
        ordinaryPool: (@Sendable () async -> BotHTTPPoolSnapshot?)? = nil,
        initialPool: (@Sendable () async -> BotHTTPPoolSnapshot?)? = nil,
        continuationPool: (@Sendable () async -> BotHTTPPoolSnapshot?)? = nil) {
        self.services = services
        self.clock = clock
        self.initialClient = initialClient
        self.continuationServices = continuationServices
        self.initialScheduling = initialScheduling
        self.continuationScheduling = continuationScheduling
        self.ordinaryPool = ordinaryPool
        self.initialPool = initialPool
        self.continuationPool = continuationPool
    }

    /// Samples independent HTTP authorities without creating a token client or claiming atomicity.
    /// - Returns: Ordinary REST state and optional initial/continuation states in read order.
    package func schedulingSnapshots() async -> (ordinary: SchedulingSnapshot,
        initial: SchedulingSnapshot?, continuation: SchedulingSnapshot?) {
        let ordinary = await services.rest.schedulingSnapshot()
        let initial = await initialScheduling?()
        let continuation = await continuationScheduling?()
        return (ordinary, initial, continuation)
    }

    /// Reads optional physical connection counts from each distinct transport owner in order.
    /// - Returns: Independent actual pool samples; nil retains explicit unavailability.
    package func poolSnapshots() async -> (ordinary: BotHTTPPoolSnapshot?,
        initial: BotHTTPPoolSnapshot?, continuation: BotHTTPPoolSnapshot?) {
        let ordinary = await ordinaryPool?()
        let initial = await initialPool?()
        let continuation = await continuationPool?()
        return (ordinary, initial, continuation)
    }

    /// Executes a typed API v10 operation through the existing bot service owner.
    /// - Parameters:
    ///   - endpoint: Existing typed descriptor with its authentication, retry and resource contract.
    ///   - timeout: Positive relative monotonic timeout at most one day, or nil for ordinary REST bounds, default nil.
    /// - Returns: Decoded immutable result with the descriptor's empty/null semantics.
    /// - Throws: Invalid-value validation for zero, negative or greater-than-one-day timeout; otherwise existing validation,
    ///   admission, API, cancellation, transport or uncertain mutation errors.
    /// Mutation invalidation and request coalescing remain owned by `ServiceContext` and REST.
    public func execute<Response: Sendable>(_ endpoint: Endpoint<Response>, timeout: Duration? = nil) async throws -> Response {
        guard timeout.map({ $0 > .zero && $0 <= .seconds(86_400) }) ?? true else {
            throw DiscordError.validation(.invalidValue)
        }
        return try await services.execute(endpoint, deadline: timeout.map { clock.now.advanced(by: $0) })
    }

    /// Creates exact-token HTTP callback and continuation mechanics after trusted dispatch admission.
    /// - Parameters:
    ///   - interaction: Validated application-owned snapshot from the private Gateway bridge.
    ///   - deadlines: Trusted socket cutoffs; nil preserves the responder's remaining duration as a ceiling.
    ///   - progress: Optional fixed aggregate; nil performs no ledger work.
    ///   - progressClock: Matching adapter clock for aggregate active ages when progress is enabled.
    /// - Returns: Sink retaining one initial client and one continuation context for this invocation.
    /// All callbacks preserve receipt-relative responder deadlines and existing REST uncertainty.
    /// Factories must be inert and terminating; they execute off client ingestion and control work.
    package func responseSink(for interaction: Interaction,
                              deadlines: InteractionDeadlines<C.Instant>? = nil,
                              progress: BotProgressLedger? = nil,
                              progressClock: InteractionClock? = nil) -> InteractionResponseSink {
        let initial = initialClient(interaction)
        let continuations = continuationServices(interaction)
        let clock = self.clock
        return InteractionResponseSink(encodedInitialWithEvidence: { bytes, timeout, evidence in
            _ = try await Self.observeEffect(.initial, progress: progress, progressClock: progressClock,
                evidence: evidence) {
                let now = clock.now
                let deadline = min(deadlines?.initial ?? now.advanced(by: timeout), now.advanced(by: timeout))
                let token = deadlines?.token
                let endpoint = try InteractionEndpoints.createValidatedResponse(interactionID: interaction.id,
                    token: interaction.token, encodedResponse: bytes)
                return try await initial.executeCallback(endpoint, deadline: deadline,
                    interactionExpiresAt: token, allowsRetries: true, evidence: evidence)
            }
        }, editOriginal: { request, timeout in
            try await Self.observeEffect(.originalEdit, progress: progress, progressClock: progressClock) {
                let now = clock.now, deadline = min(deadlines?.token ?? now.advanced(by: timeout), now.advanced(by: timeout))
                return try await continuations.execute(InteractionEndpoints.editOriginalResponse(
                    applicationID: interaction.applicationID, token: interaction.token, request: request),
                    deadline: deadline, interactionExpiresAt: deadlines?.token)
            }
        }, followup: { request, timeout in
            try await Self.observeEffect(.followup, progress: progress, progressClock: progressClock) {
                let now = clock.now, deadline = min(deadlines?.token ?? now.advanced(by: timeout), now.advanced(by: timeout))
                return try await continuations.execute(InteractionEndpoints.createFollowup(
                    applicationID: interaction.applicationID, token: interaction.token, request: request),
                    deadline: deadline, interactionExpiresAt: deadlines?.token)
            }
        }, deleteOriginal: { timeout in
            let now = clock.now, deadline = min(deadlines?.token ?? now.advanced(by: timeout), now.advanced(by: timeout))
            _ = try await continuations.execute(InteractionEndpoints.deleteOriginalResponse(
                applicationID: interaction.applicationID, token: interaction.token),
                deadline: deadline, interactionExpiresAt: deadlines?.token)
        })
    }

    /// Binds only one initial callback attempt, without constructing any continuation capability.
    /// - Parameters:
    ///   - interaction: Trusted, validated application-owned interaction.
    ///   - deadlines: Both absolute original receipt cutoffs in the shared transport clock.
    ///   - evidence: Fresh submission evidence retained across the joined response deadline.
    ///   - progress: Optional fixed aggregate; nil performs no ledger work.
    ///   - progressClock: Matching adapter clock for aggregate active ages when progress is enabled.
    /// - Returns: An inert sink which asks for the exact-token client only after responder admission.
    /// A definitive 429 still updates the existing coordinator and never starts another attempt.
    package func refusalSink(for interaction: Interaction, deadlines: InteractionDeadlines<C.Instant>,
                             evidence: HTTPSubmissionEvidence, progress: BotProgressLedger? = nil,
                             progressClock: InteractionClock? = nil) -> InteractionResponseSink {
        InteractionResponseSink(encodedInitial: { bytes, _ in
            _ = try await Self.observeEffect(.initial, progress: progress, progressClock: progressClock,
                evidence: evidence) {
                guard clock.now < deadlines.initial else { throw TransportFailure.deadlineExceeded }
                let endpoint = try InteractionEndpoints.createValidatedResponse(interactionID: interaction.id,
                    token: interaction.token, encodedResponse: bytes)
                return try await initialClient(interaction).executeCallback(endpoint, deadline: deadlines.initial,
                    interactionExpiresAt: deadlines.token, allowsRetries: false, evidence: evidence)
            }
        }, interactionType: interaction.type.knownValue, initialSubmissionEvidence: evidence)
    }

    /// Records only logical outcome and optional exact initial-submission retry evidence.
    /// - Parameters:
    ///   - kind: Fixed effect family, separate for initial, original edit and follow-up.
    ///   - progress: Optional run ledger; nil leaves effect execution unchanged.
    ///   - progressClock: Shared adapter offset for current active age.
    ///   - evidence: Optional initial callback submission proof; continuation remains conservative.
    ///   - operation: Existing single logical REST effect with its own joined cleanup.
    /// - Returns: The unchanged operation result.
    /// - Throws: The original effect failure after recording a closed certainty category.
    private static func observeEffect<Result: Sendable>(_ kind: BotEffectKind,
        progress: BotProgressLedger?, progressClock: InteractionClock?, evidence: HTTPSubmissionEvidence? = nil,
        operation: @Sendable () async throws -> Result) async throws -> Result {
        let id = progress.map { $0.beginEffect(kind, at: progressClock?.now ?? .zero) }
        do {
            let result = try await operation()
            if let evidence {
                let attempts = evidence.attemptCount()
                progress?.recordRetries(kind, additional: attempts > 0 ? attempts - 1 : 0)
            }
            progress?.endEffect(kind, id: id ?? nil, outcome: .confirmed, at: progressClock?.now ?? .zero)
            return result
        } catch {
            if let evidence {
                let attempts = evidence.attemptCount()
                progress?.recordRetries(kind, additional: attempts > 0 ? attempts - 1 : 0)
            }
            let outcome = effectOutcome(error, evidence: evidence)
            progress?.endEffect(kind, id: id ?? nil, outcome: outcome, at: progressClock?.now ?? .zero,
                reason: effectReason(error, evidence: evidence))
            throw error
        }
    }

    /// Classifies only proved response/submission facts, treating unknown continuation failures as uncertain.
    /// - Parameters:
    ///   - error: Original error, inspected only by fixed typed cases.
    ///   - evidence: Joined initial-response submission state, absent for continuations.
    /// - Returns: Closed certainty with no retry authorization or arbitrary error formatting.
    private static func effectOutcome(_ error: any Error, evidence: HTTPSubmissionEvidence?) -> BotEffectOutcome {
        if evidence?.snapshot() == .rateRejected { return .definiteRejection }
        if let response = error as? APIResponseError, (400...499).contains(response.status) {
            return .definiteRejection
        }
        if evidence?.snapshot() == .notSubmitted {
            if (error as? TransportFailure) == .deadlineExceeded { return .expired }
            if (error as? RateLimitFailure) == .deadlineExceeded { return .expired }
            return .definitelyUnsent
        }
        return .uncertain
    }

    /// Refines a proven no-send terminal result without inspecting dependency descriptions.
    /// - Parameters:
    ///   - error: Typed local authority or transport failure.
    ///   - evidence: Initial callback's joined submission proof, absent for continuations.
    /// - Returns: Specific preflight or unavailable category only when no send is proved.
    private static func effectReason(_ error: any Error,
        evidence: HTTPSubmissionEvidence?) -> BotProgressFailure? {
        guard evidence?.snapshot() == .notSubmitted, let rate = error as? RateLimitFailure else { return nil }
        switch rate {
        case .queueFull, .metadataFull: return .preflightDenied
        case .coordinatorUnavailable: return .authorityUnavailable
        default: return nil
        }
    }
}
