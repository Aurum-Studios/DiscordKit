// File: Tests/DiscordHTTPTests/RateResponseHorizonRegressionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordHTTP

/// Exercises response-derived restrictions across grant expiration with explicit monotonic time.
@Suite(.timeLimit(.minutes(1)))
struct RateResponseHorizonRegressionTests {
    /// A valid body at the one-megabyte parser boundary still supplies a global delay
    /// when it fits the client's separate eight-megabyte response budget.
    /// - Parameter size: Complete JSON byte count, on either side of the old parser cap.
    /// - Throws: Unexpected delivery, authority or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [1_048_576, 1_048_577])
    func bodyDelayWithinResponseBudget(_ size: Int) async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let prefix = Data(#"{"global":true,"retry_after":30}"#.utf8)
        var payload = prefix
        payload.append(Data(repeating: 32, count: size - prefix.count))
        let bodyPayload = payload
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 429, body: try RequestBody(bytes: bodyPayload,
                contentType: "application/json").makeStream())
        }])
        let client = RESTClient(credential: .none, identity: identity, transport: peer, coordinator: rates,
                                clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let endpoint = try Endpoint(method: "POST", path: ["write"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        do {
            _ = try await client.execute(endpoint)
            Issue.record("Expected the complete API rejection")
        } catch let error as APIResponseError { #expect(error.status == 429) }
        #expect(await peer.executionCount == 1)
        let other = RateLimitRequest(identity: identity, route: "GET /other")
        try await expectBlocked(store, other, at: .init(offset: .seconds(2)), until: .init(offset: .seconds(30)))
        let grant = try await admit(store, other, at: .init(offset: .seconds(30)))
        try await store.release(grant, outcome: .notSent, now: .init(offset: .seconds(30)))
        await rates.close()
        #expect(await store.snapshot().activeCount == 0 && clock.pendingSleepCount == 0)
    }

    /// A complete 429 beyond the parser's node bound must retire local admission
    /// after applying its head, rather than silently dropping hidden rate fields.
    /// - Throws: Unexpected body classification, retry or owner cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func oversizedRateJSONClosesAdmission() async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let siblingRates = RateLimitCoordinator(clock: clock, store: store)
        var body = Data(#"{"global":true,"retry_after":30,"padding":["#.utf8)
        for index in 0..<100_001 {
            if index > 0 { body.append(44) }
            body.append(48)
        }
        body.append(contentsOf: Data("]}".utf8))
        let payload = body
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 429, body: try RequestBody(bytes: payload,
                contentType: "application/json").makeStream())
        }])
        let client = RESTClient(credential: .none, identity: identity, transport: peer, coordinator: rates, clock: clock,
                                retryPolicy: .init(maximumAttempts: 2))
        let endpoint = try Endpoint(method: "POST", path: ["write"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        do {
            _ = try await client.execute(endpoint)
            Issue.record("Expected the complete API rejection")
        } catch let error as APIResponseError { #expect(error.status == 429) }
        #expect(await peer.executionCount == 1)
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            try await rates.acquire(.init(identity: identity, route: "GET /other"))
        }
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            try await siblingRates.acquire(.init(identity: identity, route: "GET /other"))
        }
        #expect(await rates.snapshot().activeCount == 0 && clock.pendingSleepCount == 0)
        await siblingRates.close()
    }

    /// An unreadable oversized 429 body keeps mutation uncertainty and refuses
    /// new work because a body-only global restriction may have been lost.
    /// - Throws: Unexpected classification, admission or owner cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func bodyBeyondConfiguredReceiveBoundClosesAdmission() async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let siblingRates = RateLimitCoordinator(clock: clock, store: store)
        let payload = Data(repeating: 32, count: 65)
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 429, body: try RequestBody(bytes: payload,
                contentType: "application/json").makeStream())
        }])
        let client = RESTClient(credential: .none, identity: identity, transport: peer, coordinator: rates, clock: clock,
                                maximumResponseBytes: 64)
        let endpoint = try Endpoint(method: "POST", path: ["write"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        let evidence = HTTPSubmissionEvidence()
        await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) {
            try await client.executeSingleAttempt(endpoint, deadline: .init(offset: .seconds(60)), evidence: evidence)
        }
        #expect(evidence.snapshot() == .possiblySubmitted)
        #expect(await peer.executionCount == 1)
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            try await rates.acquire(.init(identity: identity, route: "GET /other"))
        }
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            try await siblingRates.acquire(.init(identity: identity, route: "GET /other"))
        }
        #expect(await rates.snapshot().activeCount == 0 && clock.pendingSleepCount == 0)
        await siblingRates.close()
    }

    /// Complete body-only global rejections must block other routes for the whole supported delay.
    /// The late rejection remains definitive, and the unsafe POST must never retry automatically.
    /// - Parameter seconds: A delay around the obsolete one-day limit and at two days.
    /// - Throws: Unexpected transport, response accounting or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [86_400, 86_401, 172_800, 2_592_000])
    func lateBodyDelayRestrictsOtherRoutes(_ seconds: Int) async throws {
        let clock = ManualClock()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(reservationLifetime: .seconds(1)))
        let coordinator = RateLimitCoordinator(clock: clock, store: store)
        let identity = RateLimitIdentity()
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            try clock.advance(by: .milliseconds(1_001))
            let body = Data("{\"retry_after\":\(seconds),\"global\":true}".utf8)
            return HTTPResponse(status: 429, body: try RequestBody(bytes: body, contentType: "application/json").makeStream())
        }])
        let endpoint = try Endpoint(method: "POST", path: ["original"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        let client = RESTClient(credential: .none, identity: identity, transport: peer, coordinator: coordinator, clock: clock)
        do {
            _ = try await client.execute(endpoint)
            Issue.record("The unsafe mutation should report the received rejection")
        } catch {
            #expect((error as? APIResponseError)?.status == 429)
        }
        #expect(await peer.executionCount == 1)

        let other = RateLimitRequest(identity: identity, route: "POST /other")
        let end = clock.now.advanced(by: .seconds(seconds))
        try await expectBlocked(store, other, at: .init(offset: .seconds(2)), until: end)
        try await expectBlocked(store, other, at: end.advanced(by: .nanoseconds(-1)), until: end)
        let recovered = try await admit(store, other, at: end)
        try await store.release(recovered, outcome: .notSent, now: end)

        await coordinator.close()
        #expect(await store.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// A late rejection with an incomplete body keeps the original POST uncertain.
    /// Its unknown body-derived scope closes shared admission after the known head is recorded.
    /// - Throws: Fixture setup or unexpected rate observation failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func incompleteLateRejectionDoesNotReplay() async throws {
        let clock = ManualClock()
        let policy = SchedulingPolicy(reservationLifetime: .seconds(1))
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: policy)
        let rates = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let identity = RateLimitIdentity(), owned = ResourceCounter()
        let transport = try ScriptedHTTPTransport(steps: [{ _ in
            #expect(clock.now.offset == .milliseconds(999))
            try clock.advance(by: .milliseconds(2))
            let lease = await owned.acquire()
            let body = try BodyStream(maximumChunkBytes: 1, next: {
                throw TestSupportFailure.scripted("Incomplete rejection body")
            }, close: { await lease.release() })
            return HTTPResponse(status: 429, headers: [
                .init(name: "X-RateLimit-Global", value: "true"),
                .init(name: "Retry-After", value: "5")
            ], body: body)
        }])
        let timing = RESTTiming(sink: { sample in
            if sample.phase == .construction { try! clock.advance(by: .milliseconds(999)) }
        })
        let client = RESTClient(credential: .bot(try BotToken("incomplete-429")), identity: identity,
                                transport: transport, coordinator: rates, clock: clock, phaseTiming: timing)
        let endpoint = try Endpoint(method: "POST", path: ["ambiguous"], authentication: .bot, decode: { $0 })
        do {
            _ = try await client.execute(endpoint, deadline: clock.now.advanced(by: .seconds(3)))
            Issue.record("A partial response cannot confirm a write")
        } catch let error as DiscordError {
            if case .unknownMutationOutcome = error {} else { Issue.record("Unexpected mutation outcome: \(error)") }
        }
        let other = RateLimitRequest(identity: identity, route: "GET /other")
        do {
            let decision = try await store.reserve(other, now: clock.now)
            if case .admitted(let grant) = decision {
                try await store.release(grant, outcome: .notSent, now: clock.now)
            }
            Issue.record("Incomplete 429 left shared admission available")
        } catch RateLimitFailure.coordinatorUnavailable {
        }
        #expect(await transport.executionCount == 1)
        #expect(await owned.snapshot().live == 0)
        await rates.close()
        #expect(await store.snapshot().activeCount == 0 && clock.pendingSleepCount == 0)
    }

    /// Stale restrictions cannot shrink a learned ten-second replenishment interval to one second.
    /// Invalid responses still count against the independent egress budget for its configured window.
    /// - Parameters:
    ///   - status: Late success control or status carrying applicable restrictive information.
    ///   - migrates: Whether late metadata identifies a sibling with a shorter learned interval.
    /// - Throws: Unexpected admission, completion or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [200, 401, 403, 429], [false, true])
    func lateResetDoesNotShortenLearnedInterval(_ status: Int, _ migrates: Bool) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(
            reservationLifetime: .seconds(1), invalidRequestThreshold: 1, invalidRequestWindow: .seconds(3)))
        let egress = UUID()
        let identity = RateLimitIdentity()
        let route = RateLimitRequest(identity: identity, route: "POST /established", egress: egress, usesGlobalLimit: false)
        let sibling = RateLimitRequest(identity: identity, route: "POST /sibling", egress: egress, usesGlobalLimit: false)
        let untouched = RateLimitRequest(identity: .init(), route: "POST /other", egress: egress, usesGlobalLimit: false)
        let start = ManualClock.Instant()
        let first = try await admit(store, route, at: start)
        try await store.complete(first, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "established"),
            .init(name: "X-RateLimit-Limit", value: "2"),
            .init(name: "X-RateLimit-Remaining", value: "1"),
            .init(name: "X-RateLimit-Reset-After", value: "10"),
        ], now: start)
        if migrates {
            let learned = try await admit(store, sibling, at: start)
            try await store.complete(learned, status: 200, headers: [
                .init(name: "X-RateLimit-Bucket", value: "sibling"),
                .init(name: "X-RateLimit-Limit", value: "2"),
                .init(name: "X-RateLimit-Remaining", value: "1"),
                .init(name: "X-RateLimit-Reset-After", value: "2"),
            ], now: start)
        }
        let next = try await admit(store, route, at: start)
        let late = ManualClock.Instant(offset: .milliseconds(1_001))
        var stale: [HTTPHeader] = [.init(name: "X-RateLimit-Reset-After", value: "1")]
        if migrates { stale.append(.init(name: "X-RateLimit-Bucket", value: "sibling")) }
        if status == 429 {
            try await store.complete(next, status: status, headers: stale, now: late)
        } else {
            await #expect(throws: RateLimitFailure.reservationExpired) {
                try await store.complete(next, status: status, headers: stale, now: late)
            }
        }
        if status != 200 {
            try await expectBlocked(store, untouched, at: late.advanced(by: .seconds(1)),
                                    until: late.advanced(by: .seconds(3)))
        }
        let refill = ManualClock.Instant(offset: .seconds(10))
        for _ in 0..<2 {
            let token = try await admit(store, route, at: refill)
            try await store.release(token, outcome: .notSent, now: refill)
        }
        let recovery = ManualClock.Instant(offset: .seconds(20))
        try await expectBlocked(store, route, at: .init(offset: .seconds(11)), until: recovery)
        try await expectBlocked(store, route, at: recovery.advanced(by: .milliseconds(-100)), until: recovery)
        let eligible = try await admit(store, route, at: recovery)
        try await store.release(eligible, outcome: .notSent, now: recovery)
        #expect(await store.snapshot().activeCount == 0)
    }

    /// A reset-only rejection conservatively retains a five-second bound for each declared scope,
    /// whether the response arrives immediately before or just after grant expiration.
    /// - Parameters:
    ///   - offset: Receipt time in milliseconds relative to the one-second grant.
    ///   - scope: The declared shared, credential-global or egress-global restriction.
    /// - Throws: Unexpected admission, completion or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [999, 1_001], ["shared", "credential", "egress"])
    func resetOnlyRejectionRetainsDeclaredScope(_ offset: Int, _ scope: String) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(reservationLifetime: .seconds(1)))
        let identity = RateLimitIdentity()
        let egress: UUID? = scope == "egress" ? UUID() : nil
        let major = scope == "shared" ? "shared-major" : ""
        let sent = RateLimitRequest(identity: identity, route: "POST /original", majorResource: major,
                                    egress: egress, usesEgressGlobalLimit: egress != nil)
        let matching = RateLimitRequest(identity: scope == "credential" ? identity : .init(),
                                        route: "POST /matching", majorResource: major, egress: egress,
                                        usesEgressGlobalLimit: egress != nil)
        let unrelated = RateLimitRequest(identity: .init(), route: "POST /unrelated")
        let token = try await admit(store, sent, at: .init())
        let receipt = ManualClock.Instant(offset: .milliseconds(offset))
        let headers: [HTTPHeader] = [
            .init(name: "X-RateLimit-Scope", value: scope == "shared" ? "shared" : "global"),
            .init(name: "X-RateLimit-Remaining", value: "0"),
            .init(name: "X-RateLimit-Reset-After", value: "invalid"),
            .init(name: "X-RateLimit-Reset-After", value: "1"),
            .init(name: "x-ratelimit-reset-after", value: "5"),
            .init(name: "X-RateLimit-Reset-After", value: "2592001"),
        ]
        try await store.complete(token, status: 429, headers: headers, now: receipt)
        let unaffected = try await admit(store, unrelated, at: receipt)
        try await store.release(unaffected, outcome: .notSent, now: receipt)
        let end = receipt.advanced(by: .seconds(5))
        try await expectBlocked(store, matching, at: receipt.advanced(by: .seconds(2)), until: end)
        try await expectBlocked(store, matching, at: end.advanced(by: .nanoseconds(-1)), until: end)
        let recovered = try await admit(store, matching, at: end)
        try await store.release(recovered, outcome: .notSent, now: end)
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Coalesced fields compete with distinct fields and the decoded body delay. HTTP dates
    /// and arbitrary response metadata must never become relative seconds.
    /// - Parameters:
    ///   - field: Name of the relative duration field to combine.
    ///   - bodyWins: Supply a longer body delay instead of the shorter control.
    /// - Throws: Unexpected authority, grant or release failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["X-RateLimit-Reset-After", "Retry-After"], [false, true])
    func coalescedDelaysRespectBounds(_ field: String, _ bodyWins: Bool) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let identity = RateLimitIdentity()
        let token = try await admit(store, .init(identity: identity, route: "POST /original"), at: .init())
        let matching = RateLimitRequest(identity: identity, route: "GET /other")
        try await store.complete(token, status: 429, headers: [
            .init(name: field, value: "4"),
            .init(name: field, value: "nan, -99, \t5.25 \t, 2592001, invalid, 1"),
            .init(name: "Retry-After", value: "Sun, 06 Nov 1994 08:49:37 GMT"),
            .init(name: "X-RateLimit-Reset", value: "1, 90")
        ], retryAfter: .seconds(bodyWins ? 8 : 2), global: true, now: .init())
        let end = ManualClock.Instant(offset: .milliseconds(bodyWins ? 8_000 : 5_250))
        try await expectBlocked(store, matching, at: end.advanced(by: .nanoseconds(-1)), until: end)
        let grant = try await admit(store, matching, at: end)
        try await store.release(grant, outcome: .notSent, now: end)
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0)
    }

    /// Requires a grant at an explicit instant without driving or waiting on a virtual timer.
    /// - Returns: A reservation the calling scenario must resolve.
    /// - Throws: The fixture fails if the request is blocked instead of admitted.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func admit(_ store: InProcessRateLimitStore<ManualClock.Instant>, _ request: RateLimitRequest,
                       at instant: ManualClock.Instant) async throws -> RateLimitReservation<ManualClock.Instant> {
        switch try await store.reserve(request, now: instant) {
        case .admitted(let token): return token
        case .retry:
            Issue.record("Expected an eligible grant")
            throw TestSupportFailure.scripted("Expected an eligible grant")
        }
    }

    /// Requires a retry horizon and resolves any unexpected grant before recording the violation.
    /// - Throws: Unexpected authority or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func expectBlocked(_ store: InProcessRateLimitStore<ManualClock.Instant>, _ request: RateLimitRequest,
                               at instant: ManualClock.Instant, until end: ManualClock.Instant) async throws {
        switch try await store.reserve(request, now: instant) {
        case .retry(let next): #expect(next == end)
        case .admitted(let token):
            try await store.release(token, outcome: .notSent, now: instant)
            Issue.record("Admitted before the retained response horizon")
        }
    }
}
