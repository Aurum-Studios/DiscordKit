// File: Sources/DiscordHTTP/RequestCoalescer.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import Foundation

/// Explicit bounded admission failures shared by read reuse components.
public enum HTTPReadFailure: Error, Equatable, Sendable {
    case capacityExceeded
    case closed
    /// A successful local mutation or explicit scope change replaced this read's authority.
    case superseded
}

/// Bounded single-flight reads with independently cancellable subscribers.
///
/// An exchange is owned by this actor until completion, supersession, final waiter
/// cancellation, or close. Each caller receives its own continuation; cancelling one subscriber
/// cannot cancel another's exchange. Operations must cooperate with cancellation.
/// Only explicitly eligible endpoint descriptors may enter this component.
public actor RequestCoalescer {
    private struct Flight {
        let generation: UUID
        let task: Task<Void, Never>
        var tags: Set<String>?
        var waiters: [UUID: CheckedContinuation<Data, any Error>]
    }
    /// Detached flights remain charged until their physical operations finish and are joined.
    private struct RetiringFlight {
        let identity: RateLimitIdentity
        let tags: Set<String>?
        let task: Task<Void, Never>
    }
    private let maximumFlights: Int
    private let maximumFlightsPerIdentity: Int
    private let maximumWaiters: Int
    private let maximumWaitersPerFlight: Int
    private var flights: [HTTPReadKey: Flight] = [:]
    private var retiring: [UUID: RetiringFlight] = [:]
    private var waiterCount = 0
    private var closed = false

    /// Creates an idle coalescer with finite active-exchange and subscriber bounds.
    /// - Parameters:
    ///   - maximumFlights: Aggregate active exchanges, default 128.
    ///   - maximumFlightsPerIdentity: Active exchanges for one scope, default 32.
    ///   - maximumWaiters: Aggregate subscribers, default 1,024.
    ///   - maximumWaitersPerFlight: Subscribers to one representation, default 256.
    /// - Precondition: Every bound is positive.
    public init(maximumFlights: Int = 128, maximumFlightsPerIdentity: Int = 32,
                maximumWaiters: Int = 1_024, maximumWaitersPerFlight: Int = 256) {
        precondition(min(maximumFlights, maximumFlightsPerIdentity, maximumWaiters, maximumWaitersPerFlight) > 0)
        self.maximumFlights = maximumFlights
        self.maximumFlightsPerIdentity = maximumFlightsPerIdentity
        self.maximumWaiters = maximumWaiters
        self.maximumWaitersPerFlight = maximumWaitersPerFlight
    }

    /// Joins or creates one exchange, preserving individual cancellation and failure delivery.
    /// - Parameters:
    ///   - key: Exact authentication-scoped representation identity.
    ///   - operation: Replay-free exchange, invoked once only for the first subscriber.
    /// - Returns: Shared successful bytes, independently decoded by each caller.
    /// - Throws: Operation failure, cancellation, closed ownership or bounded overload.
    public func run(key: HTTPReadKey, operation: @escaping @Sendable () async throws -> Data) async throws -> Data {
        try await run(key: key, tags: [], operation: operation)
    }

    /// Joins or creates one exchange with finite invalidation dependencies.
    /// - Parameters:
    ///   - key: Exact authentication-scoped representation identity.
    ///   - tags: Resource dependencies; empty or over-budget sets mean unknown dependencies.
    ///   - operation: Replay-free exchange invoked once for the first subscriber.
    /// - Returns: Shared bytes only while this flight remains current.
    /// - Throws: Original operation failure, caller cancellation, or an explicit supersession/owner failure.
    public func run(key: HTTPReadKey, tags: Set<String>,
                    operation: @escaping @Sendable () async throws -> Data) async throws -> Data {
        try Task.checkCancellation()
        let waiter = UUID()
        do {
            let data = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    register(key: key, tags: Self.bounded(tags), waiter: waiter,
                             continuation: continuation, operation: operation)
                }
            } onCancel: {
                Task { await self.cancel(key: key, waiter: waiter) }
            }
            try Task.checkCancellation()
            return data
        } catch {
            try Task.checkCancellation()
            throw error
        }
    }

    /// Cancels and awaits every owned exchange before resuming subscribers and returning.
    /// Repeated close calls reject new work and wait for the same active cleanups.
    public func close() async {
        closed = true
        let tasks = flights.values.map(\.task) + retiring.values.map(\.task)
        for task in tasks { task.cancel() }
        for task in tasks { await task.value }
    }

    /// Reports bounded owned exchanges/subscribers, with no credential labels.
    /// - Returns: Current active-flight and waiter counts.
    public func snapshot() -> (flights: Int, waiters: Int) { (flights.count + retiring.count, waiterCount) }

    /// Cancels and awaits all old reads for one changed credential/visibility scope.
    /// - Parameter identity: Scope whose successful local writes or observed permissions changed.
    /// Existing subscribers fail explicit supersession; callers may fetch again after invalidation returns.
    public func invalidate(identity: RateLimitIdentity) async {
        await invalidate(identity: identity, tags: [])
    }

    /// Supersedes matching scoped flights before cancellation, then joins old physical work.
    /// - Parameters:
    ///   - identity: Credential and visibility scope owning the affected reads.
    ///   - tags: Changed resource tags; empty selects every flight in this identity.
    /// Unknown read dependencies intersect every nonempty mutation; disjoint known tags survive.
    public func invalidate(identity: RateLimitIdentity, tags: Set<String>) async {
        let tasksAlreadyRetiring = retiring.values.filter { $0.identity == identity && Self.matches($0.tags, tags) }.map(\.task)
        guard !closed else {
            for task in flights.values.map(\.task) + retiring.values.map(\.task) { await task.value }
            return
        }
        let keys = flights.filter { $0.key.identity == identity && Self.matches($0.value.tags, tags) }.map(\.key)
        var tasks = tasksAlreadyRetiring
        for key in keys {
            guard let flight = flights.removeValue(forKey: key) else { continue }
            retiring[flight.generation] = RetiringFlight(identity: identity, tags: flight.tags, task: flight.task)
            waiterCount -= flight.waiters.count
            for continuation in flight.waiters.values { continuation.resume(throwing: HTTPReadFailure.superseded) }
            tasks.append(flight.task)
        }
        for task in tasks { task.cancel() }
        for task in tasks { await task.value }
    }

    /// Retains only finite, meaningful tag sets; nil is the conservative unknown dependency.
    /// - Parameter tags: Caller-declared resource dependencies.
    /// - Returns: Bounded tags or nil for empty/over-budget input.
    private nonisolated static func bounded(_ tags: Set<String>) -> Set<String>? {
        guard !tags.isEmpty, tags.count <= 128 else { return nil }
        var bytes = 0
        for tag in tags {
            let count = tag.utf8.count
            guard count <= 65_536 - bytes else { return nil }
            bytes += count
        }
        return tags
    }

    /// Evaluates whether a changed tag set affects one known or unknown dependency set.
    /// - Parameters:
    ///   - dependencies: Frozen flight tags, or nil for unknown dependencies.
    ///   - changed: Mutation tags; empty means broad invalidation.
    /// - Returns: True if the flight must retire.
    private nonisolated static func matches(_ dependencies: Set<String>?, _ changed: Set<String>) -> Bool {
        changed.isEmpty || dependencies.map { !$0.isDisjoint(with: changed) } != false
    }

    /// Registers atomically before launching work; pre-cancelled callers never reserve capacity.
    /// - Parameters:
    ///   - key: Scoped representation.
    ///   - waiter: Unique subscriber token.
    ///   - continuation: Exactly-once completion owned until removal.
    ///   - operation: Exchange closure for a new flight only.
    private func register(key: HTTPReadKey, tags: Set<String>?, waiter: UUID, continuation: CheckedContinuation<Data, any Error>,
                          operation: @escaping @Sendable () async throws -> Data) {
        guard !Task.isCancelled else { continuation.resume(throwing: CancellationError()); return }
        guard !closed else { continuation.resume(throwing: HTTPReadFailure.closed); return }
        guard key.representation.utf8.count <= 131_072 else {
            continuation.resume(throwing: HTTPReadFailure.capacityExceeded); return
        }
        guard waiterCount < maximumWaiters else { continuation.resume(throwing: HTTPReadFailure.capacityExceeded); return }
        if var flight = flights[key] {
            guard !flight.waiters.isEmpty, flight.waiters.count < maximumWaitersPerFlight else {
                continuation.resume(throwing: HTTPReadFailure.capacityExceeded); return
            }
            flight.waiters[waiter] = continuation
            if let current = flight.tags, let tags {
                flight.tags = Self.bounded(current.union(tags))
            } else { flight.tags = nil }
            flights[key] = flight
            waiterCount += 1
            DiscordLog.makeLogger("http.coalescing").trace("REST subscriber joined an existing read flight", metadata: ["dk.event": "http.coalescing.joined", "dk.waiters": .stringConvertible(flight.waiters.count), "dk.flights": .stringConvertible(flights.count)])
            return
        }
        guard flights.count + retiring.count < maximumFlights,
              flights.keys.filter({ $0.identity == key.identity }).count +
                retiring.values.filter({ $0.identity == key.identity }).count < maximumFlightsPerIdentity else {
            continuation.resume(throwing: HTTPReadFailure.capacityExceeded); return
        }
        let generation = UUID()
        let task = Task {
            let result: Result<Data, any Error>
            do {
                let data = try await operation()
                try Task.checkCancellation()
                result = .success(data)
            }
            catch { result = .failure(error) }
            finish(key: key, generation: generation, result: result)
        }
        flights[key] = Flight(generation: generation, task: task, tags: tags, waiters: [waiter: continuation])
        waiterCount += 1
        DiscordLog.makeLogger("http.coalescing").trace("REST shared read flight created", metadata: ["dk.event": "http.coalescing.created", "dk.flights": .stringConvertible(flights.count), "dk.waiters": .stringConvertible(waiterCount)])
    }

    /// Removes one cancelled subscriber; final cancellation awaits exchange cleanup.
    /// - Parameters:
    ///   - key: Scoped flight identity.
    ///   - waiter: Subscriber token; completion/cancellation races are harmless.
    private func cancel(key: HTTPReadKey, waiter: UUID) async {
        guard var flight = flights[key], let continuation = flight.waiters.removeValue(forKey: waiter) else { return }
        waiterCount -= 1
        DiscordLog.makeLogger("http.coalescing").trace("REST shared read subscriber cancelled", metadata: ["dk.event": "http.coalescing.cancelled", "dk.waiters": .stringConvertible(flight.waiters.count), "dk.cancel_flight": .stringConvertible(flight.waiters.isEmpty)])
        if flight.waiters.isEmpty {
            // Retain the empty flight until cleanup completes so close also awaits it.
            flights[key] = flight
            flight.task.cancel()
            await flight.task.value
        } else { flights[key] = flight }
        continuation.resume(throwing: CancellationError())
    }

    /// Publishes only the matching generation, releasing every retained continuation once.
    /// - Parameters:
    ///   - key: Scoped representation.
    ///   - generation: Fence against stale completion from an earlier flight.
    ///   - result: Exchange bytes or original safe pipeline error.
    private func finish(key: HTTPReadKey, generation: UUID, result: Result<Data, any Error>) {
        if retiring.removeValue(forKey: generation) != nil { return }
        guard let flight = flights[key], flight.generation == generation else { return }
        flights.removeValue(forKey: key)
        waiterCount -= flight.waiters.count
        DiscordLog.makeLogger("http.coalescing").trace("REST shared read flight completed and released", metadata: ["dk.event": "http.coalescing.completed", "dk.subscribers": .stringConvertible(flight.waiters.count), "dk.flights": .stringConvertible(flights.count), "dk.waiters": .stringConvertible(waiterCount)])
        for continuation in flight.waiters.values { continuation.resume(with: result) }
    }
}
