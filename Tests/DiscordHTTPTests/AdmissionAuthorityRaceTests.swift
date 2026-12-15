// File: Tests/DiscordHTTPTests/AdmissionAuthorityRaceTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordHTTP

/// Reentrant authority boundaries preserve local ownership and clean up late grants.
@Suite(.timeLimit(.minutes(1))) struct AdmissionAuthorityRaceTests {
    /// A permission granted before a 429 head cannot begin its first write after that head.
    /// - Throws: Unexpected reservation, fence, restriction or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pendingResponseInvalidatesPregrantedWrite() async throws {
        let clock = ManualClock(), now = clock.now, identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let a = RateLimitRequest(identity: identity, route: "POST /first")
        let b = RateLimitRequest(identity: identity, route: "POST /second")
        guard case .admitted(let first) = try await store.reserve(a, now: now),
              case .admitted(let second) = try await store.reserve(b, now: now) else {
            throw TestSupportFailure.scripted("Pre-head grants were refused")
        }
        let fence = store.responseFence
        let context = TransportContext(clock: clock, deadline: now.advanced(by: .seconds(60)))
        let received = HTTPSubmissionGate(context: context, expiresAt: first.expiresAt)
        received.captureResponseHead(onFinal429: { fence.begin(first.id) }, authority: fence.authority(for: first.id))
        try received.begin()
        received.recordResponseHead(status: 429, headers: [])
        let delayed = HTTPSubmissionGate(context: context, expiresAt: second.expiresAt)
        delayed.captureResponseHead(onFinal429: { fence.begin(second.id) }, authority: fence.authority(for: second.id))
        #expect(received.didBegin)
        #expect((received.takeResponseHead()?.status) == 429)
        #expect(throws: HTTPSubmissionAuthorityChanged.self) { try delayed.begin() }
        #expect(!delayed.didBegin)
        try await store.release(second, outcome: .notSent, now: now)
        try await store.complete(first, status: 429, headers: [], retryAfter: .seconds(5),
                                 global: true, now: now)
        fence.finish(first.id)
        let probe = RateLimitRequest(identity: identity, route: "GET /other")
        switch try await store.reserve(probe, now: now.advanced(by: .seconds(2))) {
        case .retry(let until): #expect(until == now.advanced(by: .seconds(5)))
        case .admitted(let grant):
            try await store.release(grant, outcome: .notSent, now: now.advanced(by: .seconds(2)))
            Issue.record("Global hold disappeared after fenced write")
        }
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Finishing one of two overlapping 429 heads cannot reopen admission for the other.
    /// - Throws: Unexpected grant, response or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func overlappingResponseHeadsRetainBothFences() async throws {
        let clock = ManualClock(), now = clock.now, identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let fence = store.responseFence
        let a = RateLimitRequest(identity: identity, route: "POST /a")
        let b = RateLimitRequest(identity: identity, route: "POST /b")
        guard case .admitted(let first) = try await store.reserve(a, now: now),
              case .admitted(let second) = try await store.reserve(b, now: now) else {
            throw TestSupportFailure.scripted("Overlapping grants were refused")
        }
        let context = TransportContext(clock: clock, deadline: now.advanced(by: .seconds(60)))
        let firstGate = HTTPSubmissionGate(context: context, expiresAt: first.expiresAt)
        let secondGate = HTTPSubmissionGate(context: context, expiresAt: second.expiresAt)
        firstGate.captureResponseHead(onFinal429: { fence.begin(first.id) }, authority: fence.authority(for: first.id))
        secondGate.captureResponseHead(onFinal429: { fence.begin(second.id) }, authority: fence.authority(for: second.id))
        try firstGate.begin()
        try secondGate.begin()
        firstGate.recordResponseHead(status: 429, headers: [])
        secondGate.recordResponseHead(status: 429, headers: [])
        try await store.complete(first, status: 429, headers: [], retryAfter: .seconds(5),
                                 global: true, now: now)
        fence.finish(first.id)
        let probe = RateLimitRequest(identity: identity, route: "GET /other")
        switch try await store.reserve(probe, now: now.advanced(by: .seconds(10))) {
        case .retry(let until): #expect(until > now.advanced(by: .seconds(10)))
        case .admitted(let grant):
            try await store.release(grant, outcome: .notSent, now: now.advanced(by: .seconds(10)))
            Issue.record("Finishing one head cleared another pending 429")
        }
        try await store.complete(second, status: 429, headers: [], retryAfter: .seconds(5),
                                 global: true, now: now)
        fence.finish(second.id)
        guard case .admitted(let recovered) = try await store.reserve(probe,
            now: now.advanced(by: .seconds(10))) else {
            throw TestSupportFailure.scripted("Settled response fences did not release admission")
        }
        try await store.release(recovered, outcome: .notSent, now: now.advanced(by: .seconds(10)))
        #expect(await store.snapshot().activeCount == 0)
    }

    /// A pregranted wire cannot begin after an unreadable 429 permanently closes shared authority.
    /// - Throws: Unexpected grant, failure latch or token cleanup error.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func unavailableAuthorityKeepsPregrantedWireClosed() async throws {
        let clock = ManualClock(), now = clock.now, identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let fence = store.responseFence
        let a = RateLimitRequest(identity: identity, route: "POST /a")
        let b = RateLimitRequest(identity: identity, route: "POST /b")
        guard case .admitted(let first) = try await store.reserve(a, now: now),
              case .admitted(let second) = try await store.reserve(b, now: now) else {
            throw TestSupportFailure.scripted("Pre-closure grants were refused")
        }
        let context = TransportContext(clock: clock, deadline: now.advanced(by: .seconds(60)))
        let received = HTTPSubmissionGate(context: context, expiresAt: first.expiresAt)
        received.captureResponseHead(onFinal429: { fence.begin(first.id) }, authority: fence.authority(for: first.id))
        try received.begin()
        received.recordResponseHead(status: 429, headers: [])
        let delayed = HTTPSubmissionGate(context: context, expiresAt: second.expiresAt)
        delayed.captureResponseHead(onFinal429: { fence.begin(second.id) }, authority: fence.authority(for: second.id))
        await store.invalidateAuthority()
        try await store.complete(first, status: 429, headers: [], retryAfter: .seconds(30),
                                 global: true, now: now)
        fence.finish(first.id)
        #expect(throws: HTTPSubmissionAuthorityChanged.self) { try delayed.begin() }
        #expect(!delayed.didBegin)
        try await store.release(second, outcome: .notSent, now: now)
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            _ = try await store.reserve(.init(identity: identity, route: "GET /other"), now: now)
        }
        #expect(await store.snapshot().activeCount == 0)
    }

    /// A complete restrictive 429 invalidates an older grant whose first write has not begun.
    /// - Throws: Unexpected grant, response, first-write or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func completedResponseInvalidatesPregrantedWrite() async throws {
        let clock = ManualClock(), now = clock.now, identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let fence = store.responseFence
        let a = RateLimitRequest(identity: identity, route: "POST /a")
        let b = RateLimitRequest(identity: identity, route: "POST /b")
        let c = RateLimitRequest(identity: .init(), route: "POST /unrelated")
        guard case .admitted(let first) = try await store.reserve(a, now: now),
              case .admitted(let second) = try await store.reserve(b, now: now),
              case .admitted(let independent) = try await store.reserve(c, now: now) else {
            throw TestSupportFailure.scripted("Pre-response grants were refused")
        }
        let context = TransportContext(clock: clock, deadline: now.advanced(by: .seconds(60)))
        let received = HTTPSubmissionGate(context: context, expiresAt: first.expiresAt)
        received.captureResponseHead(onFinal429: { fence.begin(first.id) }, authority: fence.authority(for: first.id))
        try received.begin()
        received.recordResponseHead(status: 429, headers: [])
        let delayed = HTTPSubmissionGate(context: context, expiresAt: second.expiresAt)
        delayed.captureResponseHead(onFinal429: { fence.begin(second.id) }, authority: fence.authority(for: second.id))
        let unrelated = HTTPSubmissionGate(context: context, expiresAt: independent.expiresAt)
        unrelated.captureResponseHead(onFinal429: { fence.begin(independent.id) },
                                       authority: fence.authority(for: independent.id))
        try await store.complete(first, status: 429, headers: [], retryAfter: .seconds(5),
                                 global: true, now: now)
        fence.finish(first.id)
        #expect(throws: HTTPSubmissionAuthorityChanged.self) { try delayed.begin() }
        #expect(!delayed.didBegin)
        try unrelated.begin()
        #expect(unrelated.didBegin)
        try await store.release(second, outcome: .notSent, now: now)
        try await store.release(independent, outcome: .notSent, now: now)
        let probe = RateLimitRequest(identity: identity, route: "GET /other")
        switch try await store.reserve(probe, now: now.advanced(by: .seconds(2))) {
        case .retry(let until): #expect(until == now.advanced(by: .seconds(5)))
        case .admitted(let grant):
            try await store.release(grant, outcome: .notSent, now: now.advanced(by: .seconds(2)))
            Issue.record("Global restriction disappeared after the completed 429")
        }
        #expect(await store.snapshot().activeCount == 0)
    }

    /// A shared first-write check cannot revive a grant at its inclusive deadline.
    /// - Throws: Clock or gate failure outside the expected local expiry.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func submissionAuthorityRechecksDeadlineAtClaim() throws {
        let clock = ManualClock()
        let cutoff = clock.now.advanced(by: .seconds(1))
        let context = TransportContext(clock: clock, deadline: cutoff)
        let gate = HTTPSubmissionGate(context: context, expiresAt: cutoff)
        gate.captureResponseHead(authority: AdvancingSubmissionAuthority(clock: clock, by: .seconds(1)))
        #expect(throws: TransportFailure.deadlineExceeded) { try gate.begin() }
        #expect(!gate.didBegin)
    }

    /// A delayed authority return must recheck the grant itself even with a later queue deadline.
    /// - Parameter milliseconds: Delay around the exact one-second grant cutoff.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [999, 1_000, 1_001])
    func delayedGrantExpiry(_ milliseconds: Int) async throws {
        let clock = ManualClock(), gate = AdmissionAuthorityGate()
        let store = AdmissionRaceStore(reserveRoute: "POST /slow", reserveGate: gate, lifetime: .seconds(1))
        let scheduler = RateLimitCoordinator(clock: clock, store: store)
        let request = RateLimitRequest(identity: .init(), route: "POST /slow")
        let acquisition = Task { try await scheduler.acquire(request) }
        try await gate.entered.wait()
        try clock.advance(by: .milliseconds(milliseconds))
        gate.open()
        if milliseconds < 1_000 {
            let token = try await acquisition.value
            try await scheduler.release(token, outcome: .notSent)
        } else {
            await #expect(throws: RateLimitFailure.reservationExpired) { _ = try await acquisition.value }
        }
        #expect(await store.notSentReleases == 1)
        #expect(await scheduler.snapshot().activeCount == 0)
        await scheduler.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// Even a backend ignoring cancellation cannot leak a grant after admission ends.
    /// - Parameter termination: The condition occurring while reserve is suspended.
    /// - Throws: Unexpected fixture or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: AdmissionAuthorityTermination.allCases)
    func lateGrantIsReleasedWithoutSending(_ termination: AdmissionAuthorityTermination) async throws {
        let clock = ManualClock()
        let gate = AdmissionAuthorityGate()
        let store = AdmissionRaceStore(reserveRoute: "GET /slow", reserveGate: gate,
                                       failingReserveRoute: "GET /unavailable")
        let coordinator = RateLimitCoordinator(clock: clock, store: store)
        let request = RateLimitRequest(identity: .init(), route: "GET /slow", queuedBytes: 3)
        let pending = Task { try await coordinator.acquire(request, deadline: clock.now.advanced(by: .milliseconds(5))) }
        defer { pending.cancel(); gate.open() }
        try await gate.entered.wait()
        switch termination {
        case .cancellation: pending.cancel()
        case .close: await coordinator.close()
        case .deadline: try clock.advance(by: .milliseconds(5))
        case .unavailable:
            await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                _ = try await coordinator.acquire(.init(identity: .init(), route: "GET /unavailable"))
            }
        }
        gate.open()
        switch termination {
        case .cancellation:
            await #expect(throws: CancellationError.self) { _ = try await pending.value }
        case .close:
            await #expect(throws: RateLimitFailure.closed) { _ = try await pending.value }
        case .deadline:
            await #expect(throws: RateLimitFailure.deadlineExceeded) { _ = try await pending.value }
        case .unavailable:
            await #expect(throws: RateLimitFailure.coordinatorUnavailable) { _ = try await pending.value }
        }
        #expect(await store.notSentReleases == 1)
        #expect(await store.snapshot().activeCount == 0)
        #expect(await coordinator.snapshot().queuedCount == 0)
        #expect(await coordinator.snapshot().queuedBytes == 0)
        #expect(clock.pendingSleepCount == 0)
        await coordinator.close()
    }

    /// Clearing a suspended local admission immediately makes unrelated capacity useful.
    /// - Parameter refusal: A retry retains its authority deadline; a validation error removes its head.
    /// - Throws: Unexpected fixture, admission or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [AdmissionAuthorityRefusal.retry, .invalidRequest])
    func clearedAdmissionWakesIndependentPartition(_ refusal: AdmissionAuthorityRefusal) async throws {
        let sleeping = TestBarrier()
        let clock = ManualClock(onSleepScheduled: { sleeping.open() })
        let gate = AdmissionAuthorityGate()
        let store = AdmissionRaceStore(reserveRoute: "GET /slow", reserveGate: gate, refusal: refusal)
        let coordinator = RateLimitCoordinator(clock: clock, store: store,
                                              policy: .init(maximumConcurrentRequests: 1))
        let slow = Task { try await coordinator.acquire(.init(identity: .init(), route: "GET /slow")) }
        defer { slow.cancel(); gate.open() }
        try await gate.entered.wait()
        let independent = Task { try await coordinator.acquire(.init(identity: .init(), route: "GET /independent")) }
        defer { independent.cancel() }
        try await sleeping.wait()
        #expect(await coordinator.snapshot().queuedCount == 2)
        gate.open()
        if refusal == .invalidRequest {
            await #expect(throws: RateLimitFailure.invalidRequest) { _ = try await slow.value }
        }
        let token = try await independent.value
        #expect(clock.now == ManualClock.Instant())
        #expect(await store.attempts(for: "GET /slow") == 1)
        try await coordinator.release(token, outcome: .notSent)
        if refusal == .retry {
            #expect(await coordinator.snapshot().queuedCount == 1)
            slow.cancel()
            await #expect(throws: CancellationError.self) { _ = try await slow.value }
        }
        #expect(await coordinator.snapshot().queuedCount == 0)
        #expect(await coordinator.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
        await coordinator.close()
    }

    /// A local partition remains held until shared completion or release has finished.
    /// - Parameter complete: Whether ownership ends through response learning or a failed-send release.
    /// - Throws: Unexpected fixture, admission or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func finalizationRetainsPartitionUntilAuthorityReturns(_ complete: Bool) async throws {
        let sleeping = TestBarrier()
        let clock = ManualClock(onSleepScheduled: { sleeping.open() })
        let gate = AdmissionAuthorityGate()
        let store = AdmissionRaceStore(finalizationGate: gate)
        let coordinator = RateLimitCoordinator(clock: clock, store: store)
        let request = RateLimitRequest(identity: .init(), route: "POST /partition")
        let first = try await coordinator.acquire(request)
        let finalization = Task {
            if complete { try await coordinator.complete(first, status: 204, headers: []) }
            else { try await coordinator.release(first, outcome: .uncertain) }
        }
        defer { finalization.cancel(); gate.open() }
        try await gate.entered.wait()
        let next = Task { try await coordinator.acquire(request) }
        defer { next.cancel() }
        try await sleeping.wait()
        #expect(await store.attempts(for: request.route) == 1)
        #expect(await coordinator.snapshot().queuedCount == 1)
        #expect(await coordinator.snapshot().activeCount == 1)
        gate.open()
        try await finalization.value
        let successor = try await next.value
        #expect(clock.now == ManualClock.Instant())
        #expect(await store.attempts(for: request.route) == 2)
        try await coordinator.release(successor, outcome: .notSent)
        #expect(await coordinator.snapshot().queuedCount == 0)
        #expect(await coordinator.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
        await coordinator.close()
    }

    /// Authority failure wakes either local queue immediately and permanently blocks new admission.
    /// - Parameter ordering: Whether the parked follower is a whole-operation or rate waiter.
    /// - Throws: Unexpected fixture, admission or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func authorityFailureWakesParkedWaiter(_ ordering: Bool) async throws {
        let sleeping = TestBarrier()
        let clock = ManualClock(onSleepScheduled: { sleeping.open() })
        let store = AdmissionRaceStore(failCompletion: true)
        let coordinator = RateLimitCoordinator(clock: clock, store: store)
        let request = RateLimitRequest(identity: .init(), route: "POST /owned")
        let token = try await coordinator.acquire(request)
        let entered = TestBarrier()
        let operationGate = TestBarrier()
        let owner: Task<Int, any Error>?
        let pending: Task<Void, any Error>
        if ordering {
            owner = Task {
                try await coordinator.withOrdering(request: request) {
                    entered.open()
                    try await operationGate.wait()
                    return 1
                }
            }
            try await entered.wait()
            pending = Task { _ = try await coordinator.withOrdering(request: request) { 2 } }
        } else {
            owner = nil
            pending = Task { _ = try await coordinator.acquire(request) }
        }
        defer { pending.cancel(); owner?.cancel(); operationGate.open() }
        try await sleeping.wait()
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            try await coordinator.complete(token, status: 204, headers: [])
        }
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) { try await pending.value }
        operationGate.open()
        if let owner { #expect(try await owner.value == 1) }
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            _ = try await coordinator.acquire(.init(identity: .init(), route: "GET /later"))
        }
        #expect(clock.now == ManualClock.Instant())
        #expect(await coordinator.snapshot().queuedCount == 0)
        #expect(await coordinator.snapshot().activeCount == 0)
        #expect(await coordinator.snapshot().orderedOperationsCount == 0)
        #expect(clock.pendingSleepCount == 0)
        await coordinator.close()
    }
}

/// Advances virtual time between an initial gate check and its shared authority claim.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct AdvancingSubmissionAuthority: HTTPSubmissionAuthority {
    /// Clock whose inclusive send cutoff changes during the claim.
    let clock: ManualClock
    /// Deterministic time advance before the gate can mark submission.
    let by: Duration

    /// Stores a bounded synchronous advance without starting background work.
    /// - Parameters:
    ///   - clock: Injected operation clock.
    ///   - by: Positive advance performed before first-write claim.
    init(clock: ManualClock, by: Duration) { self.clock = clock; self.by = by }

    /// Invokes the claim after virtual time advances to or beyond its cutoff.
    /// - Parameter claim: Single-use gate transition under test.
    /// - Throws: Invalid clock advance or the gate's expected deadline failure.
    func withPermission(_ claim: () throws -> Void) throws {
        try clock.advance(by: by)
        try claim()
    }
}

/// Independent termination conditions applied while an authority call ignores cancellation.
enum AdmissionAuthorityTermination: CaseIterable, Sendable {
    case cancellation, close, deadline, unavailable
}

/// Recoverable results that free an in-progress local admission slot.
enum AdmissionAuthorityRefusal: Sendable {
    case retry, invalidRequest
}

/// Deliberately cancellation-insensitive backend gate for testing cleanup of late grants.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class AdmissionAuthorityGate: @unchecked Sendable {
    let entered = TestBarrier()
    private let lock = NSLock()
    private var opened = false
    private var continuation: CheckedContinuation<Void, Never>?

    /// Suspends one authority operation until the test opens the gate, even if canceled.
    func wait() async {
        await withCheckedContinuation { continuation in
            let resume = lock.withLock {
                if opened { return true }
                precondition(self.continuation == nil)
                self.continuation = continuation
                return false
            }
            if resume { continuation.resume() }
            entered.open()
        }
    }

    /// Releases the pending authority callback and makes subsequent calls immediate.
    func open() {
        let continuation = lock.withLock {
            opened = true
            let continuation = self.continuation
            self.continuation = nil
            return continuation
        }
        continuation?.resume()
    }
}

/// Minimal external authority whose boundaries are controlled independently of its caller.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor AdmissionRaceStore: RateLimitStore {
    typealias Instant = ManualClock.Instant
    private let reserveRoute: String?
    private let reserveGate: AdmissionAuthorityGate?
    private let refusal: AdmissionAuthorityRefusal?
    private let failingReserveRoute: String?
    private let finalizationGate: AdmissionAuthorityGate?
    private let failCompletion: Bool
    private let lifetime: Duration
    private var delayed = false
    private var reserved: [UUID: RateLimitReservation<Instant>] = [:]
    private var reserveAttempts: [String: Int] = [:]
    private(set) var notSentReleases = 0

    /// Configures the first delayed reserve and optional completion/release boundary.
    /// - Parameters:
    ///   - reserveRoute: Route whose first reserve waits at the supplied gate.
    ///   - reserveGate: Explicit gate that ignores caller cancellation.
    ///   - refusal: Optional retry or safe validation error after that gate opens.
    ///   - failingReserveRoute: Route that reports permanent authority unavailability.
    ///   - finalizationGate: Optional gate shared by completion and release callbacks.
    ///   - failCompletion: Whether a completed token reports authority unavailability.
    ///   - lifetime: Grant lifetime counted from reserve entry, including backend delay.
    init(reserveRoute: String? = nil, reserveGate: AdmissionAuthorityGate? = nil,
         refusal: AdmissionAuthorityRefusal? = nil, failingReserveRoute: String? = nil,
         finalizationGate: AdmissionAuthorityGate? = nil, failCompletion: Bool = false,
         lifetime: Duration = .seconds(60)) {
        self.lifetime = lifetime
        self.reserveRoute = reserveRoute
        self.reserveGate = reserveGate
        self.refusal = refusal
        self.failingReserveRoute = failingReserveRoute
        self.finalizationGate = finalizationGate
        self.failCompletion = failCompletion
    }

    /// Returns a controlled first result and otherwise grants a unique bounded-lifetime token.
    /// - Parameters:
    ///   - request: Scope retained unchanged in the token.
    ///   - now: Supplied virtual authority time.
    /// - Returns: A grant or the scripted one-second retry boundary.
    /// - Throws: The scripted closed authority or validation failure.
    func reserve(_ request: RateLimitRequest, now: Instant) async throws -> RateLimitAdmission<Instant> {
        reserveAttempts[request.route, default: 0] += 1
        if request.route == failingReserveRoute { throw RateLimitFailure.coordinatorUnavailable }
        if request.route == reserveRoute, !delayed, let reserveGate {
            delayed = true
            await reserveGate.wait()
            switch refusal {
            case .retry: return .retry(at: now.advanced(by: .seconds(1)))
            case .invalidRequest: throw RateLimitFailure.invalidRequest
            case nil: break
            }
        }
        let token = RateLimitReservation(id: UUID(), request: request, expiresAt: now.advanced(by: lifetime))
        reserved[token.id] = token
        return .admitted(token)
    }

    /// Waits at the backend boundary before consuming ownership and optionally failing closed.
    /// - Parameters:
    ///   - reservation: Token to consume once.
    ///   - status: Unused fixture response status.
    ///   - headers: Unused fixture metadata.
    ///   - retryAfter: Unused fixture retry body.
    ///   - global: Unused fixture global body.
    ///   - now: Unused fixture observation time.
    /// - Throws: Unknown ownership or configured permanent authority failure.
    func complete(_ reservation: RateLimitReservation<Instant>, status: Int, headers: [HTTPHeader],
                  retryAfter: Duration?, global: Bool, now: Instant) async throws {
        if let finalizationGate { await finalizationGate.wait() }
        guard reserved.removeValue(forKey: reservation.id) != nil else { throw RateLimitFailure.unknownReservation }
        if failCompletion { throw RateLimitFailure.coordinatorUnavailable }
    }

    /// Consumes ownership exactly once and records no-send cleanup without refund behavior.
    /// - Parameters:
    ///   - reservation: Token to consume once.
    ///   - outcome: Explicit no-send or uncertain outcome.
    ///   - now: Unused fixture release time.
    /// - Throws: Unknown ownership.
    func release(_ reservation: RateLimitReservation<Instant>, outcome: RateLimitReleaseOutcome, now: Instant) async throws {
        if let finalizationGate { await finalizationGate.wait() }
        guard reserved.removeValue(forKey: reservation.id) != nil else { throw RateLimitFailure.unknownReservation }
        if outcome == .notSent { notSentReleases += 1 }
    }

    /// Returns how many times a route reached the external reserve boundary.
    /// - Parameter route: The fixed test route to count.
    /// - Returns: Exact callback count for that route.
    func attempts(for route: String) -> Int { reserveAttempts[route, default: 0] }

    /// Reports owned tokens without adding independent queue or metadata state.
    /// - Returns: Exact active reservation count for cleanup assertions.
    func snapshot() -> SchedulingSnapshot {
        .init(queuedCount: 0, queuedBytes: 0, activeCount: reserved.count, metadataCount: 0)
    }
}
