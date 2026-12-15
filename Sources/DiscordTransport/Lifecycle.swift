// File: Sources/DiscordTransport/Lifecycle.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Foundation
import DiscordLogging

/// Failures owned by transport infrastructure rather than Discord endpoint policy.
public enum TransportFailure: Error, Equatable, Sendable {
    case deadlineExceeded
    case closed
    case concurrentRead
    case invalidLimit
    case chunkTooLarge(limit: Int, actual: Int)
    case scriptExhausted
}

/// An injected monotonic clock and optional absolute deadline for one operation.
///
/// Instants belong to the supplied clock. Adapters must propagate cancellation,
/// release operation-owned resources on failure, and never replay a request.
public struct TransportContext<C: Clock>: Sendable where C.Duration == Duration {
    public let clock: C
    public let deadline: C.Instant?

    /// Creates a context without starting work or consulting wall time.
    /// - Parameters:
    ///   - clock: Clock whose instants define the operation's time domain.
    ///   - deadline: Inclusive expiration instant; `nil` imposes no deadline.
    public init(clock: C, deadline: C.Instant? = nil) {
        self.clock = clock
        self.deadline = deadline
    }

    /// Checks cooperative cancellation before checking the inclusive deadline.
    /// - Throws: `CancellationError` for a cancelled task, or
    ///   `TransportFailure.deadlineExceeded` when the clock has reached the deadline.
    public func check() throws {
        try Task.checkCancellation()
        if let deadline, clock.now >= deadline {
            DiscordLog.makeLogger("transport.deadline").trace("Transport operation deadline expired", metadata: ["dk.event": "transport.deadline.expired"])
            throw TransportFailure.deadlineExceeded
        }
    }

    /// Runs an operation with a structured deadline race and awaits both children.
    ///
    /// The losing child is cancelled and awaited before returning. The operation
    /// must cooperate with cancellation; this cannot forcibly interrupt blocking
    /// code. Simultaneous operation/deadline completion has no ordering guarantee.
    /// ContinuousClock deadlines use at most 100 ms sleep checkpoints, bounding
    /// cancelled native timer retention on affected runtimes while preserving
    /// continuous time across suspension. Long waits incur up to ten wakeups per
    /// second. Injected clocks retain their own sleep/cancellation semantics.
    /// An operation yielding a transferable resource must keep it under its
    /// original cleanup owner until this outer race returns and the caller
    /// completes its final cancellation/deadline check and synchronous handoff.
    /// The outer race can still throw after the operation child produces a value.
    /// - Parameter operation: Work owned by this call; must clean up before exiting.
    /// - Returns: The operation result when it completes before expiration.
    /// - Throws: Cancellation, expiration, or the operation's original error.
    public func run<Value: Sendable>(
        _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try check()
        guard let deadline else {
            let value = try await operation()
            try Task.checkCancellation()
            return value
        }
        return try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await sleepForTransportDeadline(clock: clock, until: deadline)
                throw TransportFailure.deadlineExceeded
            }
            defer { group.cancelAll() }
            guard let value = try await group.next() else { throw CancellationError() }
            try Task.checkCancellation()
            return value
        }
    }
}

/// Ownership of a resource whose close operation is safe to repeat concurrently.
public protocol TransportResource: Sendable {
    /// Discards pending input, prevents further operations, and releases ownership.
    ///
    /// Implementations reserve closure before suspending, unblock pending operations,
    /// and release each resource exactly once. Returning means cleanup has completed;
    /// closing an already closed resource succeeds without additional effects.
    func close() async
}

/// Package-local synchronous authority check at the physical first-write claim.
/// The implementation invokes the claim once while holding the same lock used by
/// response-head registration; it must not suspend or call application code.
package protocol HTTPSubmissionAuthority: Sendable {
    /// Runs a single-use first-write transition only while shared authority permits it.
    /// - Parameter claim: Synchronous state transition invoked under the authority lock.
    /// - Throws: A safe local refusal before any write or the claim's own failure.
    func withPermission(_ claim: () throws -> Void) throws
}

/// A shared response observation invalidated an unspent first-write permission.
/// Native adapters preserve this marker so REST can report a proven local refusal.
package struct HTTPSubmissionAuthorityChanged: Error, Sendable {
    /// True when shared authority closed permanently; false for a pending response.
    package let unavailable: Bool

    /// Creates a content-free local refusal at the shared first-write fence.
    /// - Parameter unavailable: Whether the authority is permanently unavailable.
    package init(unavailable: Bool = false) { self.unavailable = unavailable }
}

/// Single-use permission to begin an HTTP exchange. The original context still governs the response.
/// Cancellation and submission race under one lock. Once begun, cancellation cannot prove zero writes.
public final class HTTPSubmissionGate<C: Clock>: @unchecked Sendable where C.Duration == Duration {
    /// Protected by the lock. There is no transition back to pending.
    private enum State { case pending, cancelled, begun, expired }
    private var state = State.pending
    /// Only a rate-accounting caller opts in. A failed transfer can still have a final head.
    private var capturesHead = false
    /// One final status and header collection, without body ownership or public error payloads.
    private var responseHead: HTTPResponse?
    /// Fixed internal hook installed before adapter entry; invoked once for a final 429 head.
    private var onFinal429: (@Sendable () -> Void)?
    /// Shared first-write check, absent for ordinary callers without rate ownership.
    private var submissionAuthority: (any HTTPSubmissionAuthority)?
    private let lock = NSLock()
    private let clock: C
    /// Inclusive cutoff for a new send. Nil permits an unbounded caller-owned exchange.
    public let deadline: C.Instant?

    /// Combines the exchange deadline and a potentially shorter reservation or token lifetime.
    /// - Parameters:
    ///   - context: Original exchange clock and optional caller deadline.
    ///   - expiresAt: Last permissible boundary for beginning a new write, exclusive.
    public init(context: TransportContext<C>, expiresAt: C.Instant? = nil) {
        clock = context.clock
        deadline = [context.deadline, expiresAt].compactMap { $0 }.min()
    }

    /// Records whether submission ever won. Read after joining the adapter for definitive evidence.
    public var didBegin: Bool { lock.withLock { state == .begun } }

    /// Enables metadata capture and an optional shared rate fence before adapter entry.
    /// - Parameters:
    ///   - onFinal429: Fixed synchronous marker for the first final 429 head.
    ///   - authority: Optional shared check for the first-write claim.
    package func captureResponseHead(onFinal429: (@Sendable () -> Void)? = nil,
                                     authority: (any HTTPSubmissionAuthority)? = nil) {
        lock.withLock {
            if state == .pending {
                capturesHead = true
                self.onFinal429 = onFinal429
                submissionAuthority = authority
            }
        }
    }

    /// Records the final head before checking advertised size or transferring body ownership.
    /// - Parameters:
    ///   - status: Final status received for this attempt.
    ///   - headers: Adapter-validated metadata, with its native header limits already applied.
    package func recordResponseHead(status: Int, headers: [HTTPHeader]) {
        lock.withLock {
            guard capturesHead, state == .begun, responseHead == nil else { return }
            responseHead = HTTPResponse(status: status, headers: headers)
            if status == 429 { onFinal429?() }
        }
    }

    /// Consumes the retained response head after the adapter has joined.
    /// - Returns: Status and headers for restriction accounting only. This never proves full delivery.
    package func takeResponseHead() -> HTTPResponse? {
        lock.withLock {
            defer { responseHead = nil; capturesHead = false; onFinal429 = nil }
            return responseHead
        }
    }

    /// Closes an unspent gate synchronously. Safe from cancellation handlers and repeated cleanup.
    public func cancel() {
        lock.withLock { if state == .pending { state = .cancelled } }
    }

    /// Claims the first write synchronously. Call once at transfer, without suspending before the write.
    /// - Throws: Cancellation, inclusive deadline expiry, a package-local shared
    ///   authority change before first write, or closed for a consumed permission.
    public func begin() throws {
        try lock.withLock {
            switch state {
            case .begun: throw TransportFailure.closed
            case .expired: throw TransportFailure.deadlineExceeded
            case .cancelled: throw CancellationError()
            case .pending: break
            }
            if Task.isCancelled { state = .cancelled; throw CancellationError() }
            if let deadline, clock.now >= deadline {
                state = .expired
                throw TransportFailure.deadlineExceeded
            }
            if let submissionAuthority {
                do {
                    try submissionAuthority.withPermission {
                        try Task.checkCancellation()
                        if let deadline, clock.now >= deadline {
                            state = .expired
                            throw TransportFailure.deadlineExceeded
                        }
                        state = .begun
                    }
                }
                catch {
                    if case .pending = state { state = .cancelled }
                    throw error
                }
            } else {
                state = .begun
            }
        }
    }
}
