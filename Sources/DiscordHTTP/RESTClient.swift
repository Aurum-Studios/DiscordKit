// File: Sources/DiscordHTTP/RESTClient.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordTransport
import Foundation

/// An injected REST execution pipeline; construction starts no tasks or network work.
///
/// Clients sharing a credential must share their opaque identity and rate authority.
/// Use a new read scope/coalescer/cache after credential or scope changes, or explicitly
/// invalidate before reuse. Transport, coordinator and reuse components are injected,
/// separately owned resources: this client never closes shared dependencies implicitly.
public final class RESTClient<C: Clock>: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable where C.Duration == Duration {
    private let credential: Credential
    public let identity: RateLimitIdentity
    private let transport: any HTTPTransport
    private let coordinator: RateLimitCoordinator<C>
    private let clock: C
    private let cache: ReadCache<C>?
    private let coalescer: RequestCoalescer?
    private let retryPolicy: RetryPolicy
    private let maximumResponseBytes: Int
    private let maximumExchangeDuration: Duration
    private let userAgent: String
    private let egress: UUID?
    /// Explicit content-free observer; nil reads no instrumentation clock and retains no timing history.
    private let timing: OperationTiming?
    /// Separate opt-in detailed lifecycle observer; nil creates no identities or instrumentation reads.
    private let intervals: DiscordIntervalTiming?
    /// Separate opt-in pipeline attribution; nil reads no instrumentation clock.
    private let phaseTiming: RESTTiming?

    /// Conceals credentials and injected owners from ordinary diagnostic formatting.
    public var description: String { "RESTClient(redacted)" }
    /// Uses the same safe marker for debug formatting.
    public var debugDescription: String { description }
    /// Prevents reflection from walking transport scripts, secrets or caches.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }

    /// Samples the injected shared rate authority without retaining requests or starting an exchange.
    /// Multiple coordinators and their stores require separate samples at their own owners.
    /// - Returns: Current bounded queue, active reservation and metadata accounting.
    public func schedulingSnapshot() async -> SchedulingSnapshot { await coordinator.snapshot() }

    /// Binds one authentication scope to its shared admission and optional read reuse owners.
    /// - Parameters:
    ///   - credential: Accepted bot/bearer header credential or webhook/interaction path credential.
    ///     Path-token endpoints require an exact match; tokens never become Authorization headers.
    ///     Use a separate client and stable identity for each token, shared across its workers.
    ///   - identity: Stable opaque credential/rate scope, shared across clients and workers.
    ///   - transport: Single-send adapter; must not follow redirects or automatically retry.
    ///   - coordinator: Shared fail-closed authority using the same clock domain.
    ///   - clock: Monotonic clock shared with admission and cache.
    ///   - cache: Optional bounded opt-in successful-byte cache; nil disables retention.
    ///   - coalescer: Optional bounded eligible-read single-flight owner.
    ///   - retryPolicy: Finite replay/backoff budget, default three attempts.
    ///   - maximumResponseBytes: Positive total response/error byte bound, default 8 MiB.
    ///   - maximumExchangeDuration: Positive shared-flight lifetime, default 30 seconds.
    ///     One subscriber's deadline cannot shorten another subscriber's exchange.
    ///   - egress: Shared opaque outbound-IP identity for aggregate invalid-response protection.
    ///     With global limits enabled, a nonnil identity selects the outbound-IP budget for a `.none`
    ///     ambient credential policy, including OAuth endpoints that attach their own Basic header.
    ///     Globally limited webhook-token operations require an egress identity. Every client sharing
    ///     the outbound IP must supply the same value, independently of token identity.
    ///   - userAgent: DiscordBot library identification; validated before transmission.
    ///   - timing: Optional prompt synchronous observer. Actual exchanges and coalesced subscriber waits
    ///     are separate fixed phases; cache hits emit no exchange phases. Nil performs no timing work.
    ///   - intervals: Optional detailed caller, attempt and subscriber lifecycle observer. Shared wire work
    ///     has one exchange owner; each caller retains its own logical and subscriber intervals. Detailed
    ///     elapsed values include their start callback, nested callbacks and any preceding scalar callback;
    ///     each boundary timestamp is captured before its own synchronous sink. Nil performs no timing work.
    ///   - phaseTiming: Optional content-free construction, ordering, enabled cache lookup, decoder and
    ///     explicit retry-sleep observer. Terminal endpoints precede their synchronous callback.
    /// - Precondition: Response byte and exchange-duration limits are positive.
    public init(credential: Credential, identity: RateLimitIdentity, transport: any HTTPTransport,
                coordinator: RateLimitCoordinator<C>, clock: C, cache: ReadCache<C>? = nil,
                coalescer: RequestCoalescer? = nil, retryPolicy: RetryPolicy = .init(),
                maximumResponseBytes: Int = 8 * 1_024 * 1_024,
                maximumExchangeDuration: Duration = .seconds(30),
                egress: UUID? = nil, userAgent: String = "DiscordBot (https://github.com/CarsonAurum/DiscordKit, 2.0.0)",
                timing: OperationTiming? = nil, intervals: DiscordIntervalTiming? = nil, phaseTiming: RESTTiming? = nil) {
        precondition(maximumResponseBytes > 0 && maximumExchangeDuration > .zero)
        self.credential = credential; self.identity = identity; self.transport = transport
        self.coordinator = coordinator; self.clock = clock; self.cache = cache; self.coalescer = coalescer
        self.retryPolicy = retryPolicy; self.maximumResponseBytes = maximumResponseBytes
        self.maximumExchangeDuration = maximumExchangeDuration; self.userAgent = userAgent; self.egress = egress
        self.timing = timing; self.intervals = intervals; self.phaseTiming = phaseTiming
    }

    /// Executes a typed or raw descriptor through authentication, admission and bounded decoding.
    /// Trace diagnostics correlate validation, reuse, attempts, rate admission, request/body
    /// ownership and decoding without exposing routes, credentials or content.
    /// Unshared exchanges return their validated decoded value directly. Shared exchanges validate
    /// before retaining bytes, then run each subscriber's decoder independently; cache hits also
    /// run the current caller's decoder. Typed values never enter shared reuse storage.
    /// - Parameters:
    ///   - endpoint: Explicit success, retry, representation and optional read-reuse policy.
    ///   - deadline: Optional inclusive deadline in this client's clock domain.
    /// - Returns: Decoded result; empty/204 semantics follow the descriptor's decoder.
    /// - Throws: Safe API/validation/admission/transport failures, cancellation, deadline expiry,
    ///   or indeterminate mutation outcome when an unsafe send may already have succeeded.
    ///   A built-in adapter's pre-submission pool refusal retains its original typed error
    ///   without an automatic retry. Decoder errors use a safe invalid-response category.
    public func execute<Response: Sendable>(_ endpoint: Endpoint<Response>, deadline: C.Instant? = nil) async throws -> Response {
        try await execute(endpoint, deadline: deadline, allowsRetries: true)
    }

    /// Executes a typed interaction operation with the original token deadline.
    /// - Parameters:
    ///   - endpoint: Descriptor bound to the same interaction credential as this client.
    ///   - deadline: Total caller cutoff, including any shorter initial acknowledgement deadline.
    ///   - interactionExpiresAt: Original receipt plus token lifetime in the client's monotonic domain.
    ///     Nil retains ordinary execution. Never derive a new expiry on a follow-up.
    /// - Returns: The decoded result after joined cleanup.
    /// - Throws: Invalid scope, expiry or the usual REST and mutation-certainty errors.
    public func execute<Response: Sendable>(_ endpoint: Endpoint<Response>, deadline: C.Instant?,
                                            interactionExpiresAt: C.Instant?) async throws -> Response {
        if let expiry = interactionExpiresAt {
            guard endpoint.isInteraction else { throw RateLimitFailure.invalidRequest }
            guard clock.now < expiry else { throw RateLimitFailure.deadlineExceeded }
        }
        return try await execute(endpoint, deadline: deadline, allowsRetries: true, interactionExpiresAt: interactionExpiresAt)
    }

    /// Executes a single unsafe exchange while preserving rate admission and mutation-order ownership.
    /// - Parameters:
    ///   - endpoint: An unsafe descriptor without read reuse.
    ///   - deadline: Original inclusive deadline in the client's clock domain.
    ///   - evidence: Fresh per-callback evidence the caller reads after all of its deadline work joins.
    /// - Returns: The validated response from the sole allowed attempt.
    /// - Throws: Descriptor validation, rate/transport, cancellation or ambiguous submission failures.
    /// A complete 429 is recorded by the rate owner and returned to this caller without another attempt.
    package func executeSingleAttempt<Response: Sendable>(_ endpoint: Endpoint<Response>,
                                                          deadline: C.Instant,
                                                          evidence: HTTPSubmissionEvidence) async throws -> Response {
        guard endpoint.retrySafety == .unsafe, endpoint.readPolicy == nil else {
            throw DiscordError.validation(.invalidValue)
        }
        return try await execute(endpoint, deadline: deadline, allowsRetries: false, evidence: evidence)
    }

    /// Executes one responder-validated initial callback with its original receipt deadlines and claim evidence.
    /// - Parameters:
    ///   - endpoint: Package-created empty-result callback carrying the responder's exact validated bytes.
    ///   - deadline: Exclusive initial acknowledgement cutoff in this client's clock domain.
    ///   - interactionExpiresAt: Original token cutoff when trusted receipt provenance exists. Nil keeps
    ///     unknown-scope reclamation in the rate owner rather than recording a guessed token expiry.
    ///   - allowsRetries: True permits only the existing bounded completed-429 retry; false sends at most once.
    ///   - evidence: Fresh evidence for this responder claim, read only after its execution joins.
    /// - Returns: Confirmed empty callback response.
    /// - Throws: Local validation/admission, definite API rejection or conservative unknown mutation outcome.
    package func executeCallback(_ endpoint: Endpoint<EmptyResponse>, deadline: C.Instant,
                                 interactionExpiresAt: C.Instant?, allowsRetries: Bool,
                                 evidence: HTTPSubmissionEvidence) async throws -> EmptyResponse {
        guard endpoint.isInitialCallback, endpoint.isInteraction, endpoint.retrySafety == .unsafe,
              endpoint.readPolicy == nil else {
            throw RateLimitFailure.invalidRequest
        }
        if let interactionExpiresAt, clock.now >= interactionExpiresAt { throw RateLimitFailure.deadlineExceeded }
        return try await execute(endpoint, deadline: deadline, allowsRetries: allowsRetries,
                                 interactionExpiresAt: interactionExpiresAt, evidence: evidence)
    }

    /// Observes one joined execution while applying the caller's explicit attempt policy.
    /// - Parameters:
    ///   - endpoint: Validated operation descriptor.
    ///   - deadline: Original inclusive caller deadline.
    ///   - allowsRetries: Permits the configured finite retry policy when the operation allows it.
    ///   - interactionExpiresAt: Original token lifetime, if supplied, preserved across attempts.
    ///   - evidence: Submission evidence owned by this execution, shared with a one-shot caller when supplied.
    /// - Returns: The endpoint's decoded response.
    /// - Throws: The unchanged execution failure after owned work joins.
    private func execute<Response: Sendable>(_ endpoint: Endpoint<Response>, deadline: C.Instant?,
                                             allowsRetries: Bool, interactionExpiresAt: C.Instant? = nil,
                                             evidence: HTTPSubmissionEvidence = HTTPSubmissionEvidence()) async throws -> Response {
        phaseTiming?.ownerAdmitted()
        let executionStarted = timing?.instant()
        let interval = intervals?.begin(.rest, stage: .operation)
        do {
            let result: Response
            if let interval {
                result = try await DiscordIntervalScope.$context.withValue(interval.context) {
                    try await executeObserved(endpoint, deadline: deadline, interactionExpiresAt: interactionExpiresAt, allowsRetries: allowsRetries, evidence: evidence)
                }
            } else {
                result = try await executeObserved(endpoint, deadline: deadline, interactionExpiresAt: interactionExpiresAt, allowsRetries: allowsRetries, evidence: evidence)
            }
            if let timing, let executionStarted { timing.record(.httpExecutionJoined, since: executionStarted) }
            interval?.end()
            return result
        } catch {
            if let timing, let executionStarted {
                timing.record(.httpExecutionJoined, since: executionStarted, outcome: OperationTiming.outcome(for: error))
            }
            interval?.end(Self.intervalOutcome(for: error))
            throw error
        }
    }

    /// Preserves the original REST pipeline while the public wrapper observes only its joined result.
    /// - Parameters:
    ///   - endpoint: Descriptor whose existing authentication, reuse and replay contracts remain authoritative.
    ///   - deadline: Original caller deadline, unchanged by instrumentation.
    ///   - allowsRetries: Whether to apply the configured finite retry policy.
    ///   - interactionExpiresAt: Original token lifetime, if supplied, preserved across attempts.
    ///   - evidence: Attempt evidence retained across the joined operation and deadline race.
    /// - Returns: Decoded complete result after existing structured cleanup.
    /// - Throws: The same normalized failures as the unobserved pipeline; no error is swallowed or retried here.
    private func executeObserved<Response: Sendable>(_ endpoint: Endpoint<Response>, deadline: C.Instant?,
                                                      interactionExpiresAt: C.Instant?,
                                                      allowsRetries: Bool, evidence: HTTPSubmissionEvidence) async throws -> Response {
        return try await DiscordLog.withOperation("http.execution", event: "http.operation") {
            DiscordLog.makeLogger("http.execution").debug("REST execution started", metadata: ["dk.event": "http.execute.started"])
            // Token expiry fences a new send, but a timely submitted response keeps
            // the caller's separate completion deadline.
            let context = TransportContext(clock: clock, deadline: deadline)
            try context.check()
            try endpoint.validateCredential(credential)
            if case .webhook = endpoint.pathCredential, endpoint.usesGlobalLimit, egress == nil {
                throw DiscordError.validation(.missingValue)
            }
            DiscordLog.makeLogger("http.execution").trace("REST descriptor and credentials validated", metadata: ["dk.event": "http.execute.validated", "dk.safe_retry": .stringConvertible(endpoint.retrySafety == .safe), "dk.read_reuse": .stringConvertible(endpoint.readPolicy != nil)])
            do {
                let result = try await context.run {
                    let key = self.readKey(endpoint)
                    let cached: Data?
                    if endpoint.readPolicy?.timeToLive != nil, let cache = self.cache {
                        let lookup = self.phaseTiming?.begin(.cacheLookup)
                        cached = await cache.value(for: key)
                        lookup?.end()
                    } else { cached = nil }
                    if let data = cached {
                        try context.check()
                        DiscordLog.makeLogger("http.cache").trace("REST read cache hit", metadata: ["dk.event": "http.cache.hit"])
                        return try self.decode(endpoint, data: data)
                    }
                    DiscordLog.makeLogger("http.cache").trace("REST read reuse lookup completed without a cached response", metadata: ["dk.event": "http.cache.miss", "dk.enabled": .stringConvertible(endpoint.readPolicy?.timeToLive != nil && self.cache != nil)])
                    // A shared flight may outlive its initiating subscriber. Capture the numeric caller
                    // context explicitly instead of inheriting whichever subscriber happens to run later.
                    let exchangeParent = self.intervals == nil ? nil : DiscordIntervalScope.context
                    let exchange: @Sendable () async throws -> (data: Data, value: Response) = {
                        let generation = await self.cache?.generation()
                        let exchangeLimit = self.clock.now.advanced(by: self.maximumExchangeDuration)
                        let shared = endpoint.readPolicy?.coalescing == true && self.coalescer != nil
                        let sharedDeadline = shared ? exchangeLimit : min(deadline ?? exchangeLimit, exchangeLimit)
                        let started = self.clock.now
                        let reply = try await self.perform(endpoint, deadline: sharedDeadline, interactionExpiresAt: interactionExpiresAt, evidence: evidence,
                                                           allowsRetries: allowsRetries)
                        let data = reply.data
                        // Validate before retention so malformed successes never become cached data.
                        let value = try self.decode(endpoint, data: data)
                        if let requested = endpoint.readPolicy?.timeToLive, let generation,
                           let ttl = self.cacheLifetime(requested: requested, headers: reply.headers + endpoint.headers,
                                                        elapsed: started.duration(to: self.clock.now)) {
                            await self.cache?.insert(data, for: key, timeToLive: ttl,
                                                     tags: endpoint.readPolicy?.tags ?? [], generation: generation)
                        }
                        return (data, value)
                    }
                    let operation: @Sendable () async throws -> (data: Data, value: Response) = {
                        guard self.intervals != nil else { return try await exchange() }
                        return try await DiscordIntervalScope.$context.withValue(exchangeParent, operation: exchange)
                    }
                    if endpoint.readPolicy?.coalescing == true, let coalescer = self.coalescer {
                        DiscordLog.makeLogger("http.coalescing").trace("REST read entering shared flight admission", metadata: ["dk.event": "http.coalescing.admission"])
                        let subscriberStarted = self.timing?.instant()
                        let subscriber = self.intervals?.begin(.httpSubscriber, stage: .subscriber)
                        let data: Data
                        do {
                            data = try await coalescer.run(key: key, tags: endpoint.readPolicy?.tags ?? []) {
                                try await operation().data
                            }
                            if let timing = self.timing, let subscriberStarted {
                                timing.record(.httpCoalescedSubscriber, since: subscriberStarted)
                            }
                            subscriber?.end()
                        } catch {
                            if let timing = self.timing, let subscriberStarted {
                                timing.record(.httpCoalescedSubscriber, since: subscriberStarted,
                                    outcome: OperationTiming.outcome(for: error))
                            }
                            subscriber?.end(Self.intervalOutcome(for: error))
                            throw error
                        }
                        try context.check()
                        return try self.decode(endpoint, data: data)
                    }
                    let result = try await operation().value
                    try context.check()
                    return result
                }
                try context.check()
                DiscordLog.makeLogger("http.execution").info("REST execution completed", metadata: ["dk.event": "http.execute.completed"])
                return result
            } catch {
                if error is CancellationError {
                    DiscordLog.makeLogger("http.execution").debug("REST execution cancelled", metadata: ["dk.event": "http.execute.cancelled"])
                } else {
                    DiscordLog.makeLogger("http.execution").debug("REST execution failed", metadata: ["dk.event": "http.execute.failed"])
                }
                if endpoint.retrySafety == .unsafe, evidence.snapshot() == .possiblySubmitted,
                   error is CancellationError || (error as? TransportFailure) == .deadlineExceeded {
                    throw self.submissionFailure(error, safety: .unsafe)
                }
                throw error
            }
        }
    }

    /// Invalidates observed permission, visibility or credential-scope changes and awaits old reads.
    /// - Parameter tags: Matching cache tags, or empty to remove all snapshots for this scope.
    /// TTL alone cannot detect unobserved external changes. Matching coalesced readers
    /// receive explicit supersession after the cache revision is fenced.
    public func invalidate(tags: Set<String> = []) async {
        DiscordLog.makeLogger("http.cache").debug("REST read scope invalidation started", metadata: ["dk.event": "http.cache.invalidation.started", "dk.tags": .stringConvertible(tags.count)])
        await cache?.invalidate(identity: identity, tags: tags)
        await coalescer?.invalidate(identity: identity, tags: tags)
        // A new exchange can begin between these actors. Fence any insertion it
        // made while an old, cancellation-insensitive flight was being joined.
        await cache?.invalidate(identity: identity, tags: tags)
        DiscordLog.makeLogger("http.cache").trace("REST read scope invalidation completed", metadata: ["dk.event": "http.cache.invalidation.completed"])
    }

    /// Performs finite attempts while holding mutation order through each admitted exchange.
    /// - Parameters:
    ///   - endpoint: Validated operation descriptor.
    ///   - deadline: Bounded exchange deadline, separate from individual shared subscribers.
    ///   - interactionExpiresAt: Original token lifetime, if supplied, preserved across attempts.
    ///   - evidence: Operation-local conservative submission evidence for deadline races.
    ///   - allowsRetries: Whether to retry qualifying outcomes within the configured budget.
    /// - Returns: Successful bounded response metadata/bytes after invalidating declared local-write tags.
    /// - Throws: Safe failure categories; 429 replays only explicit server rejection, while
    ///   ambiguous transport and 5xx retries require demonstrably safe operation semantics.
    private func perform<Response: Sendable>(_ endpoint: Endpoint<Response>, deadline: C.Instant,
                                               interactionExpiresAt: C.Instant?,
                                               evidence: HTTPSubmissionEvidence, allowsRetries: Bool) async throws -> WireReply {
        let context = TransportContext(clock: clock, deadline: deadline)
        let operation: @Sendable () async throws -> WireReply = { try await context.run {
            let maximumAttempts = allowsRetries ? self.retryPolicy.maximumAttempts : 1
            var attempt = 0
            while true {
                try context.check()
                attempt += 1
                DiscordLog.makeLogger("http.execution").trace("REST attempt started", metadata: ["dk.event": "http.attempt.started", "dk.attempt": .stringConvertible(attempt), "dk.maximum_attempts": .stringConvertible(maximumAttempts)])
                let reply: WireReply
                do { reply = try await self.send(endpoint, context: context, interactionExpiresAt: interactionExpiresAt, evidence: evidence,
                                                attempt: UInt32(attempt)) }
                catch let error as DiscordError {
                    if allowsRetries, case .transport = error, endpoint.retrySafety == .safe,
                       let delay = self.retryPolicy.delay(after: attempt) {
                        DiscordLog.makeLogger("http.retry").notice("Retrying safe REST transport failure", metadata: ["dk.event": "http.retry.transport", "dk.attempt": .stringConvertible(attempt)])
                        try await self.retrySleep(delay)
                        continue
                    }
                    throw error
                }
                DiscordLog.makeLogger("http.execution").trace("REST attempt response classified", metadata: ["dk.event": "http.attempt.classified", "dk.attempt": .stringConvertible(attempt), "dk.status": .stringConvertible(reply.status), "dk.accepted": .stringConvertible(endpoint.successStatuses.contains(reply.status))])
                if endpoint.successStatuses.contains(reply.status) {
                    if !endpoint.invalidates.isEmpty { await self.invalidate(tags: endpoint.invalidates) }
                    return reply
                }
                let error = APIResponseError(status: reply.status, headers: reply.headers, body: reply.data)
                if allowsRetries, reply.status == 429, !reply.expiredGrant, self.retryPolicy.delay(after: attempt) != nil {
                    DiscordLog.makeLogger("http.retry").notice("Retrying REST server rejection", metadata: ["dk.event": "http.retry.rate_limit", "dk.attempt": .stringConvertible(attempt)])
                    // A complete 429 establishes rejection; queued retry cancellation
                    // must not be misreported as an indeterminate mutation.
                    continue
                }
                if allowsRetries, (500...599).contains(reply.status), endpoint.retrySafety == .safe,
                   let delay = self.retryPolicy.delay(after: attempt) {
                    DiscordLog.makeLogger("http.retry").warning("Retrying safe REST server failure", metadata: ["dk.event": "http.retry.server", "dk.attempt": .stringConvertible(attempt), "dk.status": .stringConvertible(reply.status)])
                    try await self.retrySleep(delay)
                    continue
                }
                if (500...599).contains(reply.status), endpoint.retrySafety == .unsafe {
                    throw DiscordError.unknownMutationOutcome(.serverErrorAfterSubmission)
                }
                throw error
            }
        } }
        if endpoint.retrySafety == .unsafe {
            // The outer FIFO lease may wait for token expiry; an acquired lease
            // does not shorten completion of a send that already began.
            let orderingDeadline = min(deadline, interactionExpiresAt ?? deadline)
            guard let phaseTiming else {
                return try await coordinator.withOrdering(request: rateRequest(endpoint, ordering: true), deadline: orderingDeadline, operation: operation)
            }
            let ordering = phaseTiming.begin(.ordering)
            do {
                return try await coordinator.withOrdering(request: rateRequest(endpoint, ordering: true), deadline: orderingDeadline) {
                    ordering.end()
                    return try await operation()
                }
            } catch {
                ordering.end(error: error)
                throw error
            }
        }
        return try await operation()
    }

    /// Owns one admission token and both body lifetimes; no hidden transport retries occur.
    /// - Parameters:
    ///   - endpoint: Operation providing a fresh replayable body for this attempt.
    ///   - context: Clock/deadline/cancellation context used for admission and transport.
    ///   - interactionExpiresAt: Original token lifetime, if supplied, preserved across attempts.
    ///   - evidence: Records the adapter transfer once the exchange joins.
    ///   - attempt: One-based retry attempt within the existing finite budget of at most sixteen attempts.
    /// - Returns: Complete bounded response metadata/bytes after authority observation.
    /// - Throws: Safe transport/authority failures or conservative unsafe-send uncertainty.
    private func send<Response: Sendable>(_ endpoint: Endpoint<Response>, context: TransportContext<C>, interactionExpiresAt: C.Instant?, evidence: HTTPSubmissionEvidence,
                                          attempt: UInt32) async throws -> WireReply {
        guard let interval = intervals?.begin(.httpExchange, stage: .operation, attempt: attempt) else {
            return try await sendObserved(endpoint, context: context, interactionExpiresAt: interactionExpiresAt, evidence: evidence, attempt: attempt)
        }
        do {
            let reply = try await DiscordIntervalScope.$context.withValue(interval.context) {
                try await sendObserved(endpoint, context: context, interactionExpiresAt: interactionExpiresAt, evidence: evidence, attempt: attempt)
            }
            interval.end()
            return reply
        } catch {
            interval.end(Self.intervalOutcome(for: error))
            throw error
        }
    }

    /// Preserves admission, transport and body ownership while observing the real attempt boundaries.
    /// - Parameters:
    ///   - endpoint: Operation supplying the request and replay policy for this attempt.
    ///   - context: Original bounded exchange context, unchanged by observation.
    ///   - interactionExpiresAt: Original token lifetime, if supplied, preserved across attempts.
    ///   - evidence: Conservative submission evidence shared with the caller's cleanup owner.
    ///   - attempt: One-based attempt identity within this logical wire operation.
    /// - Returns: Complete reply after response cleanup and rate observation.
    /// - Throws: The original normalized admission, transport or body failure.
    private func sendObserved<Response: Sendable>(_ endpoint: Endpoint<Response>, context: TransportContext<C>, interactionExpiresAt: C.Instant?, evidence: HTTPSubmissionEvidence,
                                                  attempt: UInt32) async throws -> WireReply {
        try context.check()
        DiscordLog.makeLogger("http.execution").trace("REST attempt requesting rate admission", metadata: ["dk.event": "http.request.admission"])
        let admissionStarted = timing?.instant()
        let admission = intervals?.begin(.httpExchange, stage: .admission, attempt: attempt)
        let reservation: RateLimitReservation<C.Instant>
        do {
            reservation = try await coordinator.acquireAttempt(rateRequest(endpoint), deadline: context.deadline,
                interactionExpiresAt: interactionExpiresAt, ordered: endpoint.retrySafety == .unsafe)
            if let timing, let admissionStarted { timing.record(.httpAdmission, since: admissionStarted) }
            admission?.end()
        } catch {
            if let timing, let admissionStarted {
                timing.record(.httpAdmission, since: admissionStarted, outcome: OperationTiming.outcome(for: error))
            }
            admission?.end(Self.intervalOutcome(for: error))
            throw error
        }
        let gate = HTTPSubmissionGate(context: context,
            expiresAt: min(reservation.expiresAt, interactionExpiresAt ?? reservation.expiresAt))
        let responseFence = coordinator.responseFence
        gate.captureResponseHead(onFinal429: { responseFence?.begin(reservation.id) },
                                 authority: responseFence?.authority(for: reservation.id))
        // A final head can arrive before the adapter returns. Retain the shared
        // hold through body reading and rate completion, including every error.
        defer { responseFence?.finish(reservation.id) }
        let request: HTTPRequest
        let construction = phaseTiming?.begin(.construction)
        do {
            try context.check()
            guard clock.now < reservation.expiresAt else { throw RateLimitFailure.reservationExpired }
            request = try endpoint.makeRequest(credential: credential, userAgent: userAgent)
            construction?.end()
            DiscordLog.makeLogger("http.execution").trace("REST request encoded", metadata: ["dk.event": "http.request.encoded", "dk.has_body": .stringConvertible(request.body != nil)])
        }
        catch {
            construction?.end(error: error)
            do { try await coordinator.release(reservation, outcome: .notSent) }
            catch { await recordOwnerFailure(error) }
            throw error
        }
        let response: HTTPResponse
        let headersStarted = timing?.instant()
        let headers = intervals?.begin(.httpExchange, stage: .headers, attempt: attempt)
        do {
            try context.check()
            guard clock.now < reservation.expiresAt else { throw RateLimitFailure.reservationExpired }
        } catch {
            if let timing, let headersStarted {
                timing.record(.httpHeaders, since: headersStarted, outcome: OperationTiming.outcome(for: error))
            }
            headers?.end(Self.intervalOutcome(for: error))
            await request.body?.close()
            do { try await coordinator.release(reservation, outcome: .notSent) }
            catch { await recordOwnerFailure(error) }
            throw error
        }
        let previousDisposition = evidence.snapshot()
        do {
            DiscordLog.makeLogger("http.execution").trace("REST request submitted to transport", metadata: ["dk.event": "http.request.submitted"])
            // An earlier complete 429 is only proof about that earlier attempt.
            // Once the next transport call begins, deadline races must conservatively
            // describe this new handoff until the adapter proves it never began.
            evidence.markSubmitted()
            response = try await withTaskCancellationHandler {
                try await transport.execute(request, context: context, submission: gate)
            } onCancel: { gate.cancel() }
            // Custom adapters may return a final head without using the native
            // head hook. Record it before awaiting body collection.
            gate.recordResponseHead(status: response.status, headers: response.headers)
            // The returned response now owns the head. Only a failed handoff needs the copy.
            _ = gate.takeResponseHead()
            evidence.markSubmitted()
            if let timing, let headersStarted { timing.record(.httpHeaders, since: headersStarted) }
            headers?.end()
        }
        catch {
            gate.cancel()
            let submitted = gate.didBegin
            if !submitted { evidence.restore(previousDisposition) }
            await request.body?.close()
            do {
                if let head = gate.takeResponseHead() {
                    // Even an unreadable body can carry a binding restriction in its final head.
                    // Any unreadable 429 body may conceal a body-only global delay.
                    // Close shared admission before another coordinator can use that missing evidence.
                    let unreadable429 = head.status == 429
                    if unreadable429 { await coordinator.invalidateRateEvidence() }
                    try await coordinator.complete(reservation, status: head.status, headers: head.headers,
                                                   retryAfter: unreadable429 ? .seconds(2_592_000) : nil,
                                                   global: unreadable429)
                } else {
                    try await coordinator.release(reservation, outcome: submitted ? .uncertain : .notSent)
                }
            } catch { await recordOwnerFailure(error) }
            await recordOwnerFailure(error)
            let failure: any Error
            if !submitted, (error as? TransportFailure) == .deadlineExceeded,
               context.deadline.map({ reservation.expiresAt < $0 }) ?? true, clock.now >= reservation.expiresAt {
                failure = RateLimitFailure.reservationExpired
            } else if !submitted, let change = error as? HTTPSubmissionAuthorityChanged {
                failure = Task.isCancelled ? CancellationError() :
                    (change.unavailable ? RateLimitFailure.coordinatorUnavailable : RateLimitFailure.reservationExpired)
            } else if !submitted, !Task.isCancelled,
                      (error as? any HTTPTransportAdmissionFailure)?.isPreflightRefusal == true {
                failure = error
            } else {
                failure = submissionFailure(error, safety: submitted ? endpoint.retrySafety : .safe)
            }
            if let timing, let headersStarted {
                timing.record(.httpHeaders, since: headersStarted, outcome: OperationTiming.outcome(for: failure))
            }
            headers?.end(Self.intervalOutcome(for: failure))
            throw failure
        }
        await request.body?.close()
        DiscordLog.makeLogger("http.execution").trace("REST response received", metadata: ["dk.event": "http.response.received", "dk.status": .stringConvertible(response.status)])
        let data: Data
        let bodyStarted = timing?.instant()
        let body = intervals?.begin(.httpExchange, stage: .body, attempt: attempt)
        do {
            DiscordLog.makeLogger("http.execution").trace("REST response body collection started", metadata: ["dk.event": "http.response.body.started", "dk.maximum_bytes": .stringConvertible(maximumResponseBytes)])
            data = try await ResponseBody.collectResponse(response, method: request.method, maximumBytes: maximumResponseBytes)
            if let timing, let bodyStarted { timing.record(.httpBody, since: bodyStarted) }
            body?.end()
            DiscordLog.makeLogger("http.execution").trace("REST response body collection completed", metadata: ["dk.event": "http.response.body.completed", "dk.bytes": .stringConvertible(data.count)])
        }
        catch {
            let failure = submissionFailure(error, safety: endpoint.retrySafety)
            // An incomplete 429 body may conceal a longer or global restriction
            // whether it stopped at a receive bound, cancellation or peer failure.
            let unreadable429 = response.status == 429
            if let timing, let bodyStarted {
                timing.record(.httpBody, since: bodyStarted, outcome: OperationTiming.outcome(for: failure))
            }
            body?.end(Self.intervalOutcome(for: failure))
            // Invalidate shared admission before the next actor hop can grant
            // another request against a body-derived restriction we cannot read.
            if unreadable429 { await coordinator.invalidateRateEvidence() }
            do {
                try await coordinator.complete(reservation, status: response.status, headers: response.headers,
                                               retryAfter: unreadable429 ? .seconds(2_592_000) : nil,
                                               global: unreadable429)
            }
            catch { await recordOwnerFailure(error) }
            await recordOwnerFailure(error)
            throw submissionFailure(error, safety: endpoint.retrySafety)
        }
        var retryAfter: Duration?
        var global = false
        var bodyParseBoundExceeded = false
        if response.status == 429 {
            do {
                if case .object(let object) = try JSONValue.parse(data, limits: .init(maximumBytes: maximumResponseBytes)) {
                    if case .number(let number) = object["retry_after"] {
                        retryAfter = RateLimitDelay.parse(number.rawValue)
                    }
                    if case .bool(let value) = object["global"] { global = value }
                }
            } catch let error as JSONValueError {
                switch error {
                case .maximumBytesExceeded, .maximumDepthExceeded, .maximumNodesExceeded, .invalidLimits:
                    bodyParseBoundExceeded = true
                case .malformed, .duplicateKey, .invalidNumber: break
                }
            } catch {
                // Malformed or unrecognized JSON contributes no body-derived restriction.
            }
        }
        if bodyParseBoundExceeded { await coordinator.invalidateRateEvidence() }
        do {
            try await coordinator.complete(reservation, status: response.status, headers: response.headers,
                                           retryAfter: bodyParseBoundExceeded ? .seconds(2_592_000) : retryAfter,
                                           global: bodyParseBoundExceeded || global)
        } catch {
            if response.status == 429 { await coordinator.invalidateRateEvidence() }
            await recordOwnerFailure(error)
            if endpoint.retrySafety == .unsafe { throw submissionFailure(error, safety: .unsafe) }
            throw error
        }
        DiscordLog.makeLogger("http.execution").trace("REST attempt admission released after response observation", metadata: ["dk.event": "http.request.completed", "dk.status": .stringConvertible(response.status)])
        if bodyParseBoundExceeded {
            // The complete 429 proves rejection, but the configured parser
            // cannot interpret all of its possible rate fields. Shared
            // admission was already invalidated before completion suspended.
            evidence.markRejected()
            if Task.isCancelled { throw submissionFailure(CancellationError(), safety: endpoint.retrySafety) }
            throw APIResponseError(status: response.status, headers: response.headers, body: data)
        }
        // The body can reach natural EOF before cancellation interrupts joined
        // cleanup. Its restriction is now committed, but the caller still owns
        // the cancellation outcome and must not enter the retry path.
        if response.status == 429 { evidence.markRejected() }
        if Task.isCancelled { throw submissionFailure(CancellationError(), safety: endpoint.retrySafety) }
        return WireReply(expiredGrant: clock.now >= reservation.expiresAt,
                         status: response.status, headers: response.headers, data: data)
    }

    /// Observes only the retry policy's existing explicit sleep, including its cancellation return.
    /// - Parameter delay: Accepted finite backoff, unchanged by instrumentation.
    /// - Throws: Original clock sleep failure; no retry or error normalization is added.
    private func retrySleep(_ delay: Duration) async throws {
        let wait = phaseTiming?.begin(.retryWait)
        do { try await clock.sleep(for: delay); wait?.end() }
        catch { wait?.end(error: error); throw error }
    }

    /// Maps the existing finite scalar classification without retaining or formatting the failure.
    /// - Parameter error: Original error whose propagation and retry policy remain unchanged.
    /// - Returns: The same finite result category in the separate detailed interval model.
    private static func intervalOutcome(for error: any Error) -> DiscordIntervalOutcome {
        switch OperationTiming.outcome(for: error) {
        case .succeeded: .succeeded
        case .failed: .failed
        case .cancelled: .cancelled
        case .uncertain: .uncertain
        }
    }

    /// Records closed owner evidence before normalization can erase the source failure.
    /// - Parameter error: Original adapter/body/admission failure; only reviewed safe typed cases are inspected.
    /// This observation does not change public thrown errors, request replay or cleanup behavior.
    private func recordOwnerFailure(_ error: any Error) async {
        let failure: InvocationOwnerFailure
        if let error = error as? RateLimitFailure {
            switch error {
            case .closed: failure = .rateLimitClosed
            case .invalidRequest: failure = .rateLimitInvalidRequest
            case .unknownReservation: failure = .rateLimitUnknownReservation
            case .coordinatorUnavailable: failure = .rateLimitCoordinatorUnavailable
            default: return
            }
        } else if let error = error as? TransportFailure {
            switch error {
            case .closed: failure = .transportClosed
            case .concurrentRead: failure = .transportConcurrentRead
            case .invalidLimit: failure = .transportInvalidLimit
            case .scriptExhausted: failure = .transportScriptExhausted
            default: return
            }
        } else { return }
        await InvocationOwnerFailureScope.record(failure)
    }

    /// Replaces untrusted adapter error descriptions with bounded public categories.
    /// - Parameters:
    ///   - error: Adapter, body or cancellation failure after possible submission.
    ///   - safety: Explicit endpoint replay contract.
    /// - Returns: Safe cancellation/transport or indeterminate-mutation error.
    private func submissionFailure(_ error: any Error, safety: RetrySafety) -> any Error {
        let cancelled = error is CancellationError || Task.isCancelled
        let expired = (error as? TransportFailure) == .deadlineExceeded
        if safety == .unsafe {
            return DiscordError.unknownMutationOutcome(cancelled ? .cancelledAfterSubmission :
                (expired ? .deadlineAfterSubmission : .connectionLostAfterSubmission))
        }
        if cancelled { return CancellationError() }
        if expired { return TransportFailure.deadlineExceeded }
        if let error = error as? DiscordError { return error }
        return DiscordError.transport(.connectionFailed)
    }

    /// Builds the common rate/order partition, including declared global exemptions and egress.
    /// - Parameters:
    ///   - endpoint: Operation carrying normalized route and major-resource identity.
    ///   - ordering: Preserve the existing outer FIFO key used by manual callback holds. The
    ///     initial control class applies to the nested wire attempt only.
    /// - Returns: Nonsecret bounded admission metadata with retained request byte accounting.
    private func rateRequest<Response: Sendable>(_ endpoint: Endpoint<Response>, ordering: Bool = false) -> RateLimitRequest {
        var request = RateLimitRequest(identity: identity, route: endpoint.method + " " + endpoint.route,
            majorResource: endpoint.majorParameter ?? "", egress: egress,
            usesGlobalLimit: endpoint.usesGlobalLimit,
            usesEgressGlobalLimit: endpoint.authentication == .none && endpoint.usesGlobalLimit && egress != nil,
            queuedBytes: (endpoint.body?.accountedBytes ?? 0) + endpoint.accountedMetadataBytes,
            schedulingClass: endpoint.isInitialCallback && !ordering ? .control : .ordinary)
        request.isInitialCallback = endpoint.isInitialCallback
        return request
    }

    /// Separates wire representations and client/endpoint acceptance and freshness contracts.
    /// Length prefixes retain exact tag boundaries, and sorted tags make set order irrelevant.
    /// - Parameter endpoint: Immutable descriptor carrying optional read policy.
    /// - Returns: Scoped representation including user-agent, byte/lifetime/retry bounds, exact TTL,
    ///   sorted tags and coalescing eligibility. Different client limits cannot be bypassed by reuse;
    ///   the representation is empty when read reuse is disabled, avoiding unnecessary body encoding.
    private func readKey<Response: Sendable>(_ endpoint: Endpoint<Response>) -> HTTPReadKey {
        guard endpoint.readPolicy != nil else { return HTTPReadKey(identity: identity, representation: "") }
        let ttl = endpoint.readPolicy?.timeToLive.map { duration in
            "\(duration.components.seconds):\(duration.components.attoseconds)"
        } ?? "none"
        let tags = (endpoint.readPolicy?.tags ?? []).sorted()
        let durations = [maximumExchangeDuration, retryPolicy.initialBackoff, retryPolicy.maximumBackoff].map {
            "\($0.components.seconds):\($0.components.attoseconds)"
        }
        let policy = ["client-policy", userAgent, String(maximumResponseBytes),
                      String(retryPolicy.maximumAttempts)] + durations +
                     ["read-policy", ttl, String(endpoint.readPolicy?.coalescing ?? false), String(tags.count)] + tags
        let suffix = policy.map { "\($0.utf8.count):\($0)" }.joined()
        return HTTPReadKey(identity: identity, representation: endpoint.cacheIdentity + suffix)
    }

    /// Applies conservative private-response freshness before cache insertion.
    /// Requests opt in separately; no-store/no-cache and Vary:* always refuse reuse.
    /// max-age and Expires/Date can shorten the requested TTL, while Age and elapsed
    /// exchange time reduce remaining freshness. Malformed explicit cache directives
    /// refuse insertion. This cache performs no conditional revalidation.
    /// - Parameters:
    ///   - requested: Positive endpoint freshness bound.
    ///   - headers: Successful response metadata, matched case-insensitively.
    ///   - elapsed: Nonnegative complete exchange time in the injected clock domain.
    /// - Returns: Positive remaining TTL, or nil when retention is forbidden/stale.
    private func cacheLifetime(requested: Duration, headers: [HTTPHeader], elapsed: Duration) -> Duration? {
        let directives = headers.filter { $0.name.lowercased() == "cache-control" }
            .flatMap { $0.value.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let names = directives.map {
            ($0.split(separator: "=", maxSplits: 1).first.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
        }
        guard !names.contains("no-store"), !names.contains("no-cache"),
              !headers.filter({ $0.name.lowercased() == "vary" }).flatMap({ $0.value.split(separator: ",") })
                .contains(where: { $0.trimmingCharacters(in: .whitespaces) == "*" }) else { return nil }
        var lifetime = requested
        var hasMaximumAge = false
        for (index, directive) in directives.enumerated() where names[index] == "max-age" {
            let fields = directive.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2 else { return nil }
            let raw = fields[1].trimmingCharacters(in: .whitespaces)
            let number = raw.hasPrefix("\"") && raw.hasSuffix("\"") && raw.count >= 2
                ? String(raw.dropFirst().dropLast()) : raw
            guard let seconds = UInt64(number), seconds <= 2_592_000 else { return nil }
            lifetime = min(lifetime, .seconds(Int64(seconds)))
            hasMaximumAge = true
        }
        if !hasMaximumAge, let expires = headers.first(where: { $0.name.lowercased() == "expires" })?.value {
            guard let date = headers.first(where: { $0.name.lowercased() == "date" })?.value else { return nil }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
            guard let expiryDate = formatter.date(from: expires), let serverDate = formatter.date(from: date) else { return nil }
            let seconds = expiryDate.timeIntervalSince(serverDate)
            guard seconds.isFinite, seconds > 0, seconds <= 2_592_000 else { return nil }
            lifetime = min(lifetime, .seconds(seconds))
        }
        for age in headers.filter({ $0.name.lowercased() == "age" }) {
            guard let seconds = UInt64(age.value), seconds <= 2_592_000 else { return nil }
            lifetime = max(.zero, lifetime - .seconds(Int64(seconds)))
        }
        lifetime = max(.zero, lifetime - max(.zero, elapsed))
        return lifetime > .zero ? lifetime : nil
    }

    /// Normalizes decoder errors so server text, request paths and credentials cannot leak.
    /// - Parameters:
    ///   - endpoint: Synchronous deterministic descriptor decoder.
    ///   - data: Complete response bytes within the configured bound.
    /// - Returns: Typed successful value.
    /// - Throws: `DiscordError.transport(.invalidResponse)` for every decoding failure.
    private func decode<Response: Sendable>(_ endpoint: Endpoint<Response>, data: Data) throws -> Response {
        DiscordLog.makeLogger("http.codec").trace("REST response decoding started", metadata: ["dk.event": "http.decode.started", "dk.bytes": .stringConvertible(data.count)])
        let decoding = phaseTiming?.begin(.decode)
        do {
            let value = try endpoint.decode(data)
            decoding?.end()
            DiscordLog.makeLogger("http.codec").trace("REST response decoding completed", metadata: ["dk.event": "http.decode.completed"])
            return value
        } catch {
            decoding?.end(error: error)
            DiscordLog.makeLogger("http.codec").debug("REST response decoding rejected", metadata: ["dk.event": "http.decode.rejected"])
            throw DiscordError.transport(.invalidResponse)
        }
    }
}

/// Attempt-local bounded wire result, never exposed through default diagnostics.
private struct WireReply: Sendable {
    /// A complete rejection observed after the grant expired is terminal for this operation.
    let expiredGrant: Bool
    let status: Int
    let headers: [HTTPHeader]
    let data: Data
}

/// Retains only the submission disposition for one logical REST execution, including joined deadline races.
/// The lock protects the state alone, so the final submission boundary does not suspend.
package final class HTTPSubmissionEvidence: @unchecked Sendable {
    /// The latest local submission or complete rate-rejection evidence.
    package enum Disposition: Sendable, Equatable {
        /// REST has not handed off an attempt to the transport.
        case notSubmitted
        /// The transport can have sent an attempt whose delivery may be uncertain.
        case possiblySubmitted
        /// The rate owner recorded an explicit complete HTTP 429 rejection for the latest attempt.
        case rateRejected
    }

    /// Serializes primitive disposition reads and writes without performing I/O or invoking callbacks.
    private let lock = NSLock()
    /// The latest evidence, accessed only while holding the lock.
    private var disposition: Disposition = .notSubmitted
    /// Exact possible physical sends after preflight no-send restoration.
    private var submittedAttempts: UInt64 = 0

    /// Creates fresh evidence before the REST operation or its outer timer starts.
    package init() {}

    /// Conservatively records a new adapter handoff before suspension, including a retry after 429.
    fileprivate func markSubmitted() {
        lock.withLock {
            // The same attempt records both adapter entry and a returned response head.
            // Count only its first transition; a complete 429 resets disposition before retry.
            if disposition != .possiblySubmitted, submittedAttempts < UInt64.max {
                submittedAttempts += 1
            }
            disposition = .possiblySubmitted
        }
    }

    /// Restores the preceding proven state only when the transport gate confirms no wire handoff.
    /// - Parameter previous: This execution's disposition immediately before the attempted call.
    fileprivate func restore(_ previous: Disposition) {
        lock.withLock {
            disposition = previous
            if submittedAttempts > 0 { submittedAttempts -= 1 }
        }
    }

    /// Records complete rejection once the shared rate owner has observed the 429.
    fileprivate func markRejected() { lock.withLock { disposition = .rateRejected } }

    /// Reads evidence without suspending. A caller must join the operation before treating it as final.
    /// - Returns: The latest submission or complete rate-rejection disposition.
    package func snapshot() -> Disposition { lock.withLock { disposition } }

    /// Reads the exact count of physical adapter handoffs after the owning operation joined.
    /// Proven no-send preflight restoration removes its provisional handoff.
    /// - Returns: Saturating submission count, including retries after complete 429 responses.
    package func attemptCount() -> UInt64 { lock.withLock { submittedAttempts } }
}
