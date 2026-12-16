// File: Sources/DiscordHTTP/RateLimitCoordinator.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordTransport
import Foundation

/// Cancellable bounded FIFO admission above a shared injectable rate authority.
///
/// The oldest locally eligible partition head receives the next available slot.
/// Local completion resumes only the oldest eligible partition head, so unrelated
/// identities/resources can proceed without polling. Parked waiters share one
/// cancellable clock sleeper for queue deadlines and authority retry instants.
/// FIFO covers one coordinator's identity/route/major
/// resource/class, including holding that partition until completion. Share the
/// coordinator when mutation ordering must span clients; a distributed store alone
/// coordinates rate admission, not cross-process application mutation ordering.
/// An uncertain authority failure permanently closes local admission and emits one
/// critical event. Replace the coordinator after restoring authority; it never resets
/// the safety latch or silently grants local fallback admission.
public actor RateLimitCoordinator<C: Clock> where C.Duration == Duration {
    private struct QueuePartition: Hashable {
        let identity: RateLimitIdentity
        let route: String
        let majorResource: String
        let schedulingClass: SchedulingClass

        /// Derives a FIFO ownership key containing no credential or raw URL.
        /// - Parameter request: Request's explicitly supplied rate scopes.
        init(_ request: RateLimitRequest) {
            identity = request.identity; route = request.route
            majorResource = request.majorResource; schedulingClass = request.schedulingClass
        }
    }
    private struct Waiter {
        let request: RateLimitRequest
        let deadline: C.Instant
        /// A nested attempt references an already charged whole-operation payload.
        let ordered: Bool
        /// Actual queue charge. Preserve the request's original size for the shared store.
        var charge: Int { ordered ? 0 : request.queuedBytes }
        var blockedUntil: C.Instant
        var continuation: CheckedContinuation<Void, Never>?
    }
    private let clock: C
    private let store: any RateLimitStore<C.Instant>
    /// Shared built-in head-to-completion exclusion available at the synchronous wire boundary.
    nonisolated let responseFence: RateLimitResponseFence?
    private let policy: SchedulingPolicy
    private var queue: [UUID] = []
    private var waiters: [UUID: Waiter] = [:]
    private var queuedBytes = 0
    private var orderingQueue: [UUID] = []
    private var orderingWaiters: [UUID: Waiter] = [:]
    /// Updated atomically with the held FIFO map, independent of active exchanges.
    private var orderedBytes = 0
    private var orderedOperations: [UUID: RateLimitRequest] = [:]
    private var active: [UUID: RateLimitReservation<C.Instant>] = [:]
    /// Same bounded keys as `active`; the clock stamp measures local grant ownership only.
    private var activeGrantStarted: [UUID: C.Instant] = [:]
    private var preflightDenials: UInt64 = 0
    private var lastRateHeadersPresent: Bool?
    private var samplingOrigin: C.Instant?
    private var samplingSequence: UInt64 = 0
    /// Active owners stay in their FIFO partitions while the authority is suspended.
    private var finalizing: Set<UUID> = []
    private var admitting: Set<QueuePartition> = []
    private var timerDriver: Task<Void, Never>?
    private var timerSleeper: Task<Void, Error>?
    private var timerDeadline: C.Instant?
    private var closed = false
    private var unavailable = false

    /// Creates a scheduler without spawning background work.
    /// - Parameters:
    ///   - clock: Monotonic clock used for queue/deadline/fairness decisions.
    ///   - store: Shared in-process or external authority; nil creates an owned local store.
    ///   - policy: Finite queue, byte, concurrency and age budgets. If supplying a
    ///     store, configure its aggregate limits independently for all clients sharing it.
    public init(clock: C, store: (any RateLimitStore<C.Instant>)? = nil, policy: SchedulingPolicy = .init()) {
        self.clock = clock
        self.policy = policy
        let authority = store ?? InProcessRateLimitStore<C.Instant>(policy: policy)
        self.store = authority
        responseFence = (authority as? InProcessRateLimitStore<C.Instant>)?.responseFence
    }

    /// Waits for ordered admission while respecting every applicable finite budget.
    /// Cancellation removes the waiter and its notification without advancing virtual time.
    /// - Parameters:
    ///   - request: Nonnegative request-byte estimate and opaque authority scopes.
    ///   - deadline: Inclusive clock-local deadline; nil still applies maximumQueueAge.
    /// - Returns: Single-use token whose owner must call complete or release exactly once.
    /// - Throws: Cancellation, closed/unavailable authority, overload, deadline or store failure.
    public func acquire(_ request: RateLimitRequest, deadline: C.Instant? = nil) async throws -> RateLimitReservation<C.Instant> {
        try await acquire(request, deadline: deadline, interactionExpiresAt: nil)
    }

    /// Acquires one permission bounded by both the caller deadline and original interaction receipt.
    /// - Parameters:
    ///   - request: Opaque admission scopes for this attempt.
    ///   - deadline: Caller cutoff in this coordinator's clock domain.
    ///   - interactionExpiresAt: Original optional token cutoff, preserved across retry waits.
    /// - Returns: Single-use permission to complete or release.
    /// - Throws: The same admission failures as ordinary acquisition, including inclusive expiry.
    public func acquire(_ request: RateLimitRequest, deadline: C.Instant?,
                        interactionExpiresAt: C.Instant?) async throws -> RateLimitReservation<C.Instant> {
        try await acquireAttempt(request, deadline: deadline, interactionExpiresAt: interactionExpiresAt, ordered: false)
    }

    /// Acquires a wire ticket without charging an already retained FIFO payload twice.
    /// - Parameters:
    ///   - request: Original request including its full byte estimate.
    ///   - deadline: Caller and exchange cutoff.
    ///   - interactionExpiresAt: Original token cutoff for an interaction.
    ///   - ordered: True only inside the matching whole-operation lease, one nested ticket per owner.
    /// - Returns: The shared store's single-use grant.
    /// - Throws: Any ordinary admission failure, including queue exhaustion and expiry.
    func acquireAttempt(_ request: RateLimitRequest, deadline: C.Instant?,
                        interactionExpiresAt: C.Instant?, ordered: Bool) async throws -> RateLimitReservation<C.Instant> {
        try Task.checkCancellation()
        try ensureOpen()
        guard request.queuedBytes >= 0 else {
            countPreflightDenial()
            throw RateLimitFailure.invalidRequest
        }
        let now = clock.now
        let limit = now.advanced(by: policy.maximumQueueAge)
        let effectiveDeadline = min(deadline ?? limit, interactionExpiresAt ?? limit, limit)
        guard effectiveDeadline > now else {
            countPreflightDenial()
            throw RateLimitFailure.deadlineExceeded
        }
        let waiter = Waiter(request: request, deadline: effectiveDeadline, ordered: ordered, blockedUntil: now)
        try validateQueueCapacity(request, ordered: ordered)
        let id = UUID()
        queue.append(id)
        waiters[id] = waiter
        queuedBytes += waiter.charge
        DiscordLog.makeLogger("http.ratelimit").trace("REST admission queued", metadata: ["dk.event": "http.admission.queued", "dk.queued": .stringConvertible(queue.count)])
        let result: Result<RateLimitReservation<C.Instant>, any Error>
        do {
            result = .success(try await withTaskCancellationHandler {
                while true {
                    try Task.checkCancellation()
                    try ensureOpen()
                    guard var waiter = waiters[id] else { throw CancellationError() }
                    let current = clock.now
                    guard current < waiter.deadline else { throw RateLimitFailure.deadlineExceeded }
                    if eligibleHead(at: current) == id {
                        let partition = QueuePartition(request)
                        admitting.insert(partition)
                        notifyEligibleWaiters()
                        let result: RateLimitAdmission<C.Instant>
                        DiscordLog.makeLogger("http.ratelimit").trace("REST shared authority reservation started", metadata: ["dk.event": "http.admission.reserve", "dk.active": .stringConvertible(active.count)])
                        do { result = try await store.reserve(request, now: current, interactionExpiresAt: interactionExpiresAt) }
                        catch {
                            admitting.remove(partition)
                            if let failure = error as? RateLimitFailure {
                                if failure == .coordinatorUnavailable || failure == .unknownReservation || failure == .reservationExpired {
                                    failClosed()
                                }
                            } else if !(error is CancellationError) { failClosed() }
                            notifyEligibleWaiters()
                            throw authorityFailure(error)
                        }
                        switch result {
                        case .admitted(let reservation):
                            let returned = clock.now
                            if closed || unavailable || Task.isCancelled || returned >= min(waiter.deadline, reservation.expiresAt) {
                                do { try await store.release(reservation, outcome: .notSent, now: returned) }
                                catch RateLimitFailure.reservationExpired where returned >= reservation.expiresAt {
                                    // A legacy authority consumed the matched unsent owner at expiry.
                                } catch {
                                    admitting.remove(partition)
                                    failClosed()
                                    throw authorityFailure(error)
                                }
                                admitting.remove(partition)
                                notifyEligibleWaiters()
                                try Task.checkCancellation()
                                try ensureOpen()
                                throw reservation.expiresAt < waiter.deadline
                                    ? RateLimitFailure.reservationExpired : RateLimitFailure.deadlineExceeded
                            }
                            active[reservation.id] = reservation
                            activeGrantStarted[reservation.id] = returned
                            admitting.remove(partition)
                            notifyEligibleWaiters()
                            DiscordLog.makeLogger("http.ratelimit").trace("REST admission granted", metadata: ["dk.event": "http.admission.granted"])
                            return reservation
                        case .retry(let instant):
                            DiscordLog.makeLogger("http.ratelimit").trace("REST shared authority deferred admission", metadata: ["dk.event": "http.admission.deferred"])
                            waiter.blockedUntil = max(instant, current.advanced(by: policy.fairnessInterval))
                            waiters[id]?.blockedUntil = waiter.blockedUntil
                            admitting.remove(partition)
                            notifyEligibleWaiters()
                        }
                    }
                    DiscordLog.makeLogger("http.ratelimit").trace("REST admission waiting for eligibility", metadata: ["dk.event": "http.admission.wait", "dk.queued": .stringConvertible(waiters.count), "dk.active": .stringConvertible(active.count)])
                    await waitForNotification(id, ordering: false)
                }
            } onCancel: {
                Task { await self.cancelWaiter(id) }
            })
        } catch { result = .failure(error) }
        removeWaiter(id)
        await joinIdleTimer()
        let granted = try result.get()
        // Timer cancellation can suspend after the store returned a valid grant.
        if closed || unavailable || Task.isCancelled || clock.now >= min(effectiveDeadline, granted.expiresAt) {
            try await release(granted, outcome: .notSent)
            try Task.checkCancellation()
            try ensureOpen()
            throw granted.expiresAt < effectiveDeadline ? RateLimitFailure.reservationExpired : RateLimitFailure.deadlineExceeded
        }
        return granted
    }

    /// Holds local mutation ordering across a complete operation, including every
    /// rejected-attempt retry and backoff. This lease consumes no Discord quota.
    /// Whole-operation and rate waiters share finite count/byte queue caps, and
    /// held operations have separate finite total/per-identity concurrency limits.
    ///
    /// Callers must consistently use this helper for operations whose ordering must
    /// be preserved and share this coordinator across clients. The operation must
    /// cooperate with cancellation and must not recursively acquire the same key.
    /// External rate stores do not supply cross-process mutation ordering.
    /// - Parameters:
    ///   - request: Identity/route/major-resource/class ordering partition and byte estimate.
    ///   - deadline: Inclusive acquisition deadline; nil still bounds queue age.
    ///   - operation: Structured caller-owned operation, invoked exactly once after
    ///     obtaining FIFO ownership. Its suspension points retain that ownership.
    /// - Returns: The operation result, after releasing local ordering ownership.
    /// - Throws: Queue/deadline/authority/cancellation failures or the operation's error.
    public func withOrdering<Value: Sendable>(request: RateLimitRequest, deadline: C.Instant? = nil,
                                              operation: @Sendable () async throws -> Value) async throws -> Value {
        try Task.checkCancellation()
        try ensureOpen()
        guard request.queuedBytes >= 0 else {
            countPreflightDenial()
            throw RateLimitFailure.invalidRequest
        }
        let now = clock.now
        let effectiveDeadline = min(deadline ?? now.advanced(by: policy.maximumQueueAge),
                                    now.advanced(by: policy.maximumQueueAge))
        guard effectiveDeadline > now else {
            countPreflightDenial()
            throw RateLimitFailure.deadlineExceeded
        }
        try validateQueueCapacity(request)
        let id = UUID()
        DiscordLog.makeLogger("http.ordering").trace("REST ordered operation queued", metadata: ["dk.event": "http.ordering.queued", "dk.queued": .stringConvertible(orderingWaiters.count + 1)])
        orderingQueue.append(id)
        orderingWaiters[id] = Waiter(request: request, deadline: effectiveDeadline, ordered: false, blockedUntil: now)
        queuedBytes += request.queuedBytes
        let result: Result<Value, any Error>
        do {
            result = .success(try await withTaskCancellationHandler {
                while true {
                    try Task.checkCancellation()
                    try ensureOpen()
                    guard let waiter = orderingWaiters[id] else { throw CancellationError() }
                    guard clock.now < waiter.deadline else { throw RateLimitFailure.deadlineExceeded }
                    if eligibleOrderingHead(at: clock.now) == id {
                        removeOrderingWaiter(id, notify: false)
                        orderedOperations[id] = request
                        orderedBytes += request.queuedBytes
                        notifyEligibleWaiters()
                        DiscordLog.makeLogger("http.ordering").trace("REST ordered operation admitted", metadata: ["dk.event": "http.ordering.admitted", "dk.active": .stringConvertible(orderedOperations.count)])
                        return try await operation()
                    }
                    await waitForNotification(id, ordering: true)
                }
            } onCancel: {
                Task { await self.removeOrderingWaiter(id) }
            })
        } catch { result = .failure(error) }
        removeOrderingWaiter(id)
        if let held = orderedOperations.removeValue(forKey: id) { orderedBytes -= held.queuedBytes }
        notifyEligibleWaiters()
        DiscordLog.makeLogger("http.ordering").trace("REST ordered operation released", metadata: ["dk.event": "http.ordering.released", "dk.active": .stringConvertible(orderedOperations.count)])
        await joinIdleTimer()
        return try result.get()
    }

    /// Learns response rate metadata before releasing the local FIFO partition.
    /// - Parameters:
    ///   - reservation: Token acquired from this coordinator.
    ///   - status: HTTP response status.
    ///   - headers: Bounded response metadata from the transport.
    ///   - retryAfter: Optional decoded 429 body delay; headers also participate.
    ///   - global: Decoded 429 body flag, false when absent.
    /// - Throws: Ownership, metadata or external authority failure; authority errors
    ///   stop new local admissions until the consumer replaces the coordinator.
    public func complete(_ reservation: RateLimitReservation<C.Instant>, status: Int, headers: [HTTPHeader],
                         retryAfter: Duration? = nil, global: Bool = false) async throws {
        guard let owned = active[reservation.id], reservation.request == owned.request,
              reservation.expiresAt == owned.expiresAt,
              reservation.observationExpiresAt == owned.observationExpiresAt,
              finalizing.insert(reservation.id).inserted else {
            throw RateLimitFailure.unknownReservation
        }
        defer {
            finalizing.remove(reservation.id)
            active.removeValue(forKey: reservation.id)
            activeGrantStarted.removeValue(forKey: reservation.id)
            recheckRelatedWaiters(after: reservation.request)
            notifyEligibleWaiters()
        }
        lastRateHeadersPresent = headers.contains { header in
            let name = header.name.lowercased()
            return name.hasPrefix("x-ratelimit-") || name == "retry-after"
        }
        let now = clock.now
        do {
            try await store.complete(reservation, status: status, headers: headers,
                                     retryAfter: retryAfter, global: global, now: now)
            DiscordLog.makeLogger("http.ratelimit").trace("REST response rate observation completed", metadata: ["dk.event": "http.admission.completed", "dk.status": .stringConvertible(status), "dk.global": .stringConvertible(global), "dk.retry_after_present": .stringConvertible(retryAfter != nil)])
        } catch RateLimitFailure.reservationExpired where now >= reservation.expiresAt && status != 429 {
            throw RateLimitFailure.reservationExpired
        } catch { failClosed(); throw authorityFailure(error) }
    }

    /// Clears owned concurrency after a failed/canceled send while retaining rate debits.
    /// - Parameters:
    ///   - reservation: Token acquired from this coordinator.
    ///   - outcome: Explicit uncertainty; neither value refunds server quota.
    /// - Throws: A rejected ownership token reports `unknownReservation` and leaves local
    ///   admission available. A matched uncertain release at expiry reports `reservationExpired`
    ///   after cleanup. A matched unsent release succeeds at expiry. Unexpected store failures
    ///   indicate authority loss and stop new admissions.
    public func release(_ reservation: RateLimitReservation<C.Instant>, outcome: RateLimitReleaseOutcome) async throws {
        guard let owned = active[reservation.id], reservation.request == owned.request,
              reservation.expiresAt == owned.expiresAt,
              reservation.observationExpiresAt == owned.observationExpiresAt,
              finalizing.insert(reservation.id).inserted else {
            throw RateLimitFailure.unknownReservation
        }
        defer {
            finalizing.remove(reservation.id)
            active.removeValue(forKey: reservation.id)
            activeGrantStarted.removeValue(forKey: reservation.id)
            recheckRelatedWaiters(after: reservation.request)
            notifyEligibleWaiters()
        }
        let now = clock.now
        do {
            try await store.release(reservation, outcome: outcome, now: now)
            DiscordLog.makeLogger("http.ratelimit").trace("REST admission released without response", metadata: ["dk.event": "http.admission.released", "dk.uncertain": .stringConvertible(outcome == .uncertain)])
        }
        catch RateLimitFailure.reservationExpired where now >= reservation.expiresAt {
            if outcome == .uncertain { throw RateLimitFailure.reservationExpired }
        } catch { failClosed(); throw authorityFailure(error) }
    }

    /// Stops new admission and wakes every queued task immediately without sending.
    /// Already acquired tokens retain caller ownership and must still be completed
    /// or released. This operation joins the owned timer, is idempotent, and does
    /// not close an injected store.
    public func close() async {
        DiscordLog.makeLogger("http.ratelimit").info("REST admission closed", metadata: ["dk.event": "http.admission.closed"])
        closed = true
        notifyEligibleWaiters()
        await timerDriver?.value
    }

    /// Quarantines admission when a final 429 body cannot be read or parsed completely.
    /// The built-in shared store closes to every coordinator before completion can
    /// suspend. An injected store must honor the following conservative completion
    /// across its clients; this coordinator refuses new local work until replacement.
    func invalidateRateEvidence() async {
        if let local = store as? InProcessRateLimitStore<C.Instant> {
            await local.invalidateAuthority()
        }
        failClosed()
        await timerDriver?.value
    }

    /// Captures queue bytes/count and authority-wide active/metadata ownership.
    /// - Returns: Aggregate counters with no unbounded diagnostic label cardinality.
    public func snapshot() async -> SchedulingSnapshot {
        let now = clock.now
        if samplingOrigin == nil { samplingOrigin = now }
        if samplingSequence < UInt64.max { samplingSequence += 1 }
        let sampleSequence = samplingSequence
        let sampleAt = samplingOrigin.flatMap { origin -> Duration? in
            let elapsed = origin.duration(to: now)
            return elapsed >= .zero ? elapsed : nil
        }
        let authority: SchedulingSnapshot
        if let local = store as? InProcessRateLimitStore<C.Instant> {
            authority = await local.detailedSnapshot(at: now)
        } else {
            authority = await store.snapshot()
        }
        var result = SchedulingSnapshot(queuedCount: waiters.count + orderingWaiters.count, queuedBytes: queuedBytes,
                                  activeCount: authority.activeCount, metadataCount: authority.metadataCount,
                                  orderedOperationsCount: orderedOperations.count)
        result.reservedMetadataCount = authority.reservedMetadataCount
        result.observedAt = sampleAt
        result.sampleSequence = sampleSequence
        result.orderedBytes = orderedBytes
        result.parkedAttemptCount = waiters.values.count { $0.continuation != nil && $0.blockedUntil > now }
        result.maximumPartitionOccupancy = authority.maximumPartitionOccupancy
        result.learnedRows = authority.learnedRows
        result.reclaimableRows = authority.reclaimableRows
        result.pinnedRows = authority.pinnedRows
        result.rateHeadersPresent = lastRateHeadersPresent
        let grantAges = activeGrantStarted.values.map { $0.duration(to: now) }
        result.oldestGrantAge = grantAges.allSatisfy { $0 >= .zero } ? grantAges.max() : nil
        result.preflightDenials = preflightDenials
        result.authorityUnavailable = unavailable
        result.closed = closed
        return result
    }

    /// Replaces untrusted external authority errors with a closed diagnostic category.
    /// - Parameter error: Injected storage failure, potentially containing credentials in its description.
    /// - Returns: A known safe rate failure, standard cancellation, or coordinatorUnavailable.
    private func authorityFailure(_ error: any Error) -> any Error {
        if let failure = error as? RateLimitFailure { return failure }
        if error is CancellationError { return CancellationError() }
        return RateLimitFailure.coordinatorUnavailable
    }

    /// Rejects new work after shutdown or uncertain authority failure.
    /// - Throws: Closed or coordinatorUnavailable; these never permit local fallback.
    private func ensureOpen() throws {
        if closed { throw RateLimitFailure.closed }
        if unavailable { throw RateLimitFailure.coordinatorUnavailable }
    }

    /// Finds the oldest eligible FIFO partition head, bypassing blocked partitions.
    /// Control and ordinary classes have equal scheduling weight, so neither can
    /// permanently starve the other; a class does not bypass total resource caps.
    /// - Parameter now: Instant used to exclude future-blocked and expired requests.
    /// - Returns: Oldest eligible waiter ID, or nil if all partitions are blocked/full.
    private func eligibleHead(at now: C.Instant) -> UUID? {
        guard active.count + admitting.count < policy.maximumConcurrentRequests else { return nil }
        var seen: Set<QueuePartition> = []
        let activePartitions = Set(active.values.map { QueuePartition($0.request) }).union(admitting)
        for id in queue {
            guard let waiter = waiters[id] else { continue }
            let partition = QueuePartition(waiter.request)
            guard seen.insert(partition).inserted else { continue }
            guard waiter.deadline > now, waiter.blockedUntil <= now, !activePartitions.contains(partition) else { continue }
            let identityActive = active.values.filter { $0.request.identity == waiter.request.identity }.count
                + admitting.filter { $0.identity == waiter.request.identity }.count
            if identityActive < policy.maximumConcurrentRequestsPerIdentity { return id }
        }
        return nil
    }

    /// Checks aggregate/per-identity capacity across both ordering and rate queues.
    /// - Parameters:
    ///   - request: Candidate's nonnegative byte estimate and opaque identity.
    ///   - ordered: Tickets under a held lease have a separate count cap and zero additional payload.
    /// - Throws: queueFull before changing accounting when any finite cap is exceeded.
    private func validateQueueCapacity(_ request: RateLimitRequest, ordered: Bool = false) throws {
        let all = waiters.values.filter { $0.ordered == ordered } + (ordered ? [] : Array(orderingWaiters.values))
        let sameIdentity = all.filter { $0.request.identity == request.identity }
        let identityBytes = sameIdentity.reduce(0) { $0 + $1.charge }
        let charge = ordered ? 0 : request.queuedBytes
        guard all.count < policy.maximumQueuedRequests,
              sameIdentity.count < policy.maximumQueuedRequestsPerIdentity,
              charge <= policy.maximumQueuedBytes - queuedBytes,
              charge <= policy.maximumQueuedBytesPerIdentity - identityBytes else {
            countPreflightDenial()
            DiscordLog.makeLogger("http.ratelimit").debug("REST admission queue exhausted", metadata: ["dk.event": "http.admission.overloaded", "dk.queued": .stringConvertible(all.count)])
            throw RateLimitFailure.queueFull
        }
    }

    /// Selects FIFO heads for whole-operation locks while bypassing unrelated locks.
    /// - Parameter now: Current clock-local instant, excluding expired queue entries.
    /// - Returns: Oldest unlocked, within-budget ordering waiter, or nil.
    private func eligibleOrderingHead(at now: C.Instant) -> UUID? {
        guard orderedOperations.count < policy.maximumQueuedRequests else { return nil }
        let held = Set(orderedOperations.values.map(QueuePartition.init))
        var seen: Set<QueuePartition> = []
        for id in orderingQueue {
            guard let waiter = orderingWaiters[id] else { continue }
            let key = QueuePartition(waiter.request)
            guard seen.insert(key).inserted, !held.contains(key), waiter.deadline > now else { continue }
            let owned = orderedOperations.values.filter { $0.identity == waiter.request.identity }
            guard owned.count < policy.maximumQueuedRequestsPerIdentity,
                  waiter.charge <= policy.maximumQueuedBytes - orderedBytes,
                  waiter.charge <= policy.maximumQueuedBytesPerIdentity - owned.reduce(0, { $0 + $1.queuedBytes })
            else { continue }
            return id
        }
        return nil
    }

    /// Parks one caller without creating a task for subsequent local notifications.
    /// Registration and eligible-head selection occur in the same actor turn, so a
    /// completion cannot be lost between checking eligibility and suspending.
    /// - Parameters:
    ///   - id: Existing pending registration, or an already canceled registration.
    ///   - ordering: Whether the registration belongs to whole-operation ordering.
    private func waitForNotification(_ id: UUID, ordering: Bool) async {
        await withCheckedContinuation { continuation in
            if ordering {
                guard orderingWaiters[id] != nil else { continuation.resume(); return }
                orderingWaiters[id]?.continuation = continuation
            } else {
                guard waiters[id] != nil else { continuation.resume(); return }
                waiters[id]?.continuation = continuation
            }
            notifyEligibleWaiters()
        }
    }

    /// Resumes one parked registration exactly once while retaining its FIFO position.
    /// A resumed head remains selected until its caller consumes eligibility; later
    /// arrivals therefore cannot overtake a notified caller that has not run yet.
    /// - Parameters:
    ///   - id: Candidate registration; nil and already resumed callers are harmless.
    ///   - ordering: Which bounded queue owns the continuation.
    private func signal(_ id: UUID?, ordering: Bool) {
        guard let id else { return }
        let continuation: CheckedContinuation<Void, Never>?
        if ordering {
            continuation = orderingWaiters[id]?.continuation
            orderingWaiters[id]?.continuation = nil
        } else {
            continuation = waiters[id]?.continuation
            waiters[id]?.continuation = nil
        }
        continuation?.resume()
    }

    /// Rechecks parked callers when a local observation settles a possible sibling debit.
    /// The previous retry instant can reflect a provisional association that a later
    /// response disproved. Only the shared store can grant new permission; this
    /// notification never changes a measured zero or an uncertain rate restriction.
    /// - Parameter request: Settled request whose identity may share a rate bucket.
    private func recheckRelatedWaiters(after request: RateLimitRequest) {
        let now = clock.now
        for id in queue {
            guard var waiter = waiters[id], waiter.request.identity == request.identity,
                  waiter.blockedUntil > now else { continue }
            waiter.blockedUntil = now
            waiters[id] = waiter
        }
    }

    /// Notifies eligible FIFO heads directly, retaining every authority retry bound.
    /// Expiry and terminal closure wake affected callers only to reject admission.
    /// At most one eligible caller in each queue is resumed per state transition;
    /// consuming its slot continues the bounded handoff chain without a herd.
    private func notifyEligibleWaiters() {
        let now = clock.now
        for id in queue {
            if let waiter = waiters[id], closed || unavailable || waiter.deadline <= now {
                signal(id, ordering: false)
            }
        }
        for id in orderingQueue {
            if let waiter = orderingWaiters[id], closed || unavailable || waiter.deadline <= now {
                signal(id, ordering: true)
            }
        }
        if !closed && !unavailable {
            signal(eligibleHead(at: now), ordering: false)
            signal(eligibleOrderingHead(at: now), ordering: true)
        }
        updateTimer()
    }

    /// Finds the next useful clock wake among parked queue and authority deadlines.
    /// Locally held slots need only completion notifications. An external store's
    /// retry instant remains authoritative even after an unrelated local release.
    /// A retry can become eligible before the timer task first runs. Such a parked
    /// head needs an immediate wake. Locally held capacity still waits for completion.
    /// - Returns: Nearest necessary wake, or nil when no parked caller needs a timer.
    private func nextTimerDeadline() -> C.Instant? {
        guard !closed && !unavailable else { return nil }
        let now = clock.now
        if let head = eligibleHead(at: now), waiters[head]?.continuation != nil { return now }
        var deadline: C.Instant?
        for waiter in waiters.values where waiter.continuation != nil {
            let wake = waiter.blockedUntil > now ? min(waiter.deadline, waiter.blockedUntil) : waiter.deadline
            deadline = min(deadline ?? wake, wake)
        }
        for waiter in orderingWaiters.values where waiter.continuation != nil {
            deadline = min(deadline ?? waiter.deadline, waiter.deadline)
        }
        return deadline
    }

    /// Starts a single timer driver on demand or interrupts its current sleep when
    /// an earlier deadline appears. Completion notifications themselves spawn no
    /// tasks. The driver joins its canceled child before creating another sleeper.
    private func updateTimer() {
        let deadline = nextTimerDeadline()
        if timerDriver == nil, deadline != nil {
            timerDriver = Task { await self.runTimer() }
        } else if let current = timerDeadline {
            if let deadline {
                if deadline < current { timerSleeper?.cancel() }
            } else {
                timerSleeper?.cancel()
            }
        }
    }

    /// Joins obsolete clock registration before the final waiting caller returns.
    /// Only the captured canceled child is joined: a new caller may legitimately
    /// keep the persistent driver alive during this suspension. Other parked
    /// callers retain their shared timer and are never delayed by this cleanup.
    private func joinIdleTimer() async {
        guard nextTimerDeadline() == nil, let sleeper = timerSleeper else { return }
        sleeper.cancel()
        _ = try? await sleeper.value
    }

    /// Owns at most one clock-sleep child for all rate and ordering waiters.
    /// Every interrupted child is joined before replacement, preventing stale timer
    /// callbacks and bounding live tasks even during cancellation/enqueue churn.
    /// The driver exits when queues drain or admission closes; it never polls local
    /// ownership and never grants permission without a fresh authority reservation.
    /// A non-cancellation clock failure latches coordinatorUnavailable for every
    /// queue because deadlines can no longer be enforced; held ownership remains
    /// releasable through the authority and must still be cleaned up by its caller.
    private func runTimer() async {
        while let deadline = nextTimerDeadline() {
            let clock = self.clock
            let sleeper = Task { try await clock.sleep(until: deadline, tolerance: nil) }
            timerDeadline = deadline
            timerSleeper = sleeper
            do { try await sleeper.value }
            catch {
                if !(error is CancellationError) { failClosed() }
            }
            timerSleeper = nil
            timerDeadline = nil
            notifyEligibleWaiters()
        }
        timerDriver = nil
    }

    /// Clears pending ordering accounting and its continuation exactly once.
    /// - Parameters:
    ///   - id: Pending ordering registration; active operation leases are unaffected.
    ///   - notify: False only while atomically transferring this waiter into ownership.
    private func removeOrderingWaiter(_ id: UUID, notify: Bool = true) {
        guard let waiter = orderingWaiters.removeValue(forKey: id) else { return }
        queuedBytes -= waiter.charge
        orderingQueue.removeAll { $0 == id }
        waiter.continuation?.resume()
        if notify { notifyEligibleWaiters() }
    }

    /// Removes queue accounting and its notification exactly once.
    /// - Parameter id: Waiter identifier, possibly already removed after cancellation.
    private func removeWaiter(_ id: UUID) {
        guard let waiter = waiters.removeValue(forKey: id) else { return }
        queuedBytes -= waiter.charge
        queue.removeAll { $0 == id }
        waiter.continuation?.resume()
        notifyEligibleWaiters()
        DiscordLog.makeLogger("http.ratelimit").trace("REST admission waiter removed", metadata: ["dk.event": "http.admission.waiter.removed", "dk.queued": .stringConvertible(waiters.count), "dk.bytes": .stringConvertible(queuedBytes)])
    }

    /// Runs prompt cancellation cleanup from the cancellation handler's small task.
    /// - Parameter id: Canceled queue registration.
    private func cancelWaiter(_ id: UUID) { removeWaiter(id) }

    /// Permanently latches authority failure and wakes queued tasks without granting admission.
    /// The one critical transition requires application intervention and coordinator replacement.
    private func failClosed() {
        if !unavailable {
            DiscordLog.makeLogger("http.ratelimit").critical("REST authority permanently unavailable; replace coordinator", metadata: ["dk.event": "http.admission.unavailable"])
        }
        unavailable = true
        notifyEligibleWaiters()
    }

    /// Saturates the local refusal count without changing the existing admission outcome.
    private func countPreflightDenial() {
        if preflightDenials < UInt64.max { preflightDenials += 1 }
    }
}
