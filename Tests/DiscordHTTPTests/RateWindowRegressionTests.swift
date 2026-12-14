// copyright:begin
// File: Tests/DiscordHTTPTests/RateWindowRegressionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordCore
import DiscordTestSupport
import DiscordTransport
import Foundation
import Synchronization
import Testing
@testable import DiscordHTTP

/// Compares independent evidence about a route when grants or sibling windows expire.
@Suite(.timeLimit(.minutes(1)))
struct RateWindowRegressionTests {
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    typealias Instant = ManualClock.Instant
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    typealias Store = InProcessRateLimitStore<Instant>

    /// Creates a route with no unrelated global or IP limit masking the observed permission.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func route(_ identity: RateLimitIdentity, _ name: String, major: String = "m") -> RateLimitRequest {
        .init(identity: identity, route: "POST /" + name, majorResource: major, usesGlobalLimit: false)
    }

    /// Requires an actual grant at the supplied monotonic time. The caller owns its completion.
    /// - Throws: The store's refusal or a fixture failure for an unexpected wait.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func grant(_ store: Store, _ request: RateLimitRequest, at now: Instant) async throws -> RateLimitReservation<Instant> {
        guard case .admitted(let token) = try await store.reserve(request, now: now) else {
            throw TestSupportFailure.scripted("Expected a grant at \(now.offset)")
        }
        return token
    }

    /// Records the indicated response metadata without advancing the manual clock.
    /// - Parameters:
    ///   - hash: Server bucket to associate with the request.
    ///   - remaining: Omit the remaining field entirely when nil.
    ///   - reset: Relative seconds until the next refill.
    /// - Throws: Setup admission or observation errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func learn(_ store: Store, _ request: RateLimitRequest, _ hash: String,
                       limit: Int, remaining: Int?, reset: Int, at now: Instant = .init()) async throws {
        let token = try await grant(store, request, at: now)
        var fields = [HTTPHeader(name: "X-RateLimit-Bucket", value: hash),
                      HTTPHeader(name: "X-RateLimit-Limit", value: String(limit)),
                      HTTPHeader(name: "X-RateLimit-Reset-After", value: String(reset))]
        if let remaining { fields.append(.init(name: "X-RateLimit-Remaining", value: String(remaining))) }
        try await store.complete(token, status: 200, headers: fields, now: now)
    }

    /// Consumes a late observation, checking the distinct expiry and definitive rejection results.
    /// - Throws: Unexpected completion failure or invalid fixture setup.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func observe(_ store: Store, _ token: RateLimitReservation<Instant>, _ status: Int,
                         _ headers: [HTTPHeader], at now: Instant) async throws {
        if status == 429 || now < token.expiresAt {
            try await store.complete(token, status: status, headers: headers, now: now)
        } else {
            await #expect(throws: RateLimitFailure.reservationExpired) {
                try await store.complete(token, status: status, headers: headers, now: now)
            }
        }
    }

    /// Returns the actual retry horizon or nil after releasing a granted permission.
    /// - Throws: Admission or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func retry(_ store: Store, _ request: RateLimitRequest, at now: Instant) async throws -> Instant? {
        switch try await store.reserve(request, now: now) {
        case .retry(let until): return until
        case .admitted(let token):
            try await store.release(token, outcome: .notSent, now: now)
            return nil
        }
    }

    /// A missing count must not erase a longer absolute reset on either side of migration.
    /// - Parameters:
    ///   - status: A late restriction or stale success control.
    ///   - source: Whether the partial observation is the source of the hash change.
    /// - Throws: Setup, response accounting or recovery failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [200, 401, 403, 429], [false, true])
    func partialResetSurvivesMigration(_ status: Int, _ source: Bool) async throws {
        let store = Store(policy: .init(reservationLifetime: .seconds(1)))
        let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
        let start = Instant(offset: .seconds(source ? 10 : 0))
        if source {
            try await learn(store, a, "H", limit: 1, remaining: nil, reset: 10)
            try await learn(store, b, "J", limit: 2, remaining: 1, reset: 2, at: start)
        } else {
            try await learn(store, b, "J", limit: 1, remaining: nil, reset: 30)
            try await learn(store, a, "H", limit: 2, remaining: 1, reset: 2)
        }
        let token = try await grant(store, a, at: start)
        try await observe(store, token, status, [.init(name: "X-RateLimit-Bucket", value: "J"),
            .init(name: "X-RateLimit-Reset-After", value: "1")], at: start.advanced(by: .milliseconds(1_001)))
        let end = Instant(offset: .seconds(source ? 20 : 30))
        let probe = source ? a : b
        #expect(try await retry(store, probe, at: start.advanced(by: .seconds(3))) == end)
        #expect(try await retry(store, probe, at: end) == nil)
    }

    /// After migration the first refill cannot adopt a larger capacity or a shorter interval.
    /// - Parameters:
    ///   - status: A matched late response allowed to restrict the route.
    ///   - sourceTighter: Put the two-send limit on either the source or destination.
    /// - Throws: Unexpected store or observation errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429], [false, true])
    func stricterRecurringLimitSurvivesMigration(_ status: Int, _ sourceTighter: Bool) async throws {
        let store = Store(policy: .init(reservationLifetime: .seconds(1)))
        let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
        try await learn(store, a, "H", limit: sourceTighter ? 2 : 10, remaining: 1, reset: 10)
        try await learn(store, b, "J", limit: sourceTighter ? 10 : 2, remaining: sourceTighter ? 9 : 1, reset: 2)
        let token = try await grant(store, a, at: .init())
        try await observe(store, token, status, [.init(name: "X-RateLimit-Bucket", value: "J"),
            .init(name: "X-RateLimit-Reset-After", value: "1")], at: .init(offset: .milliseconds(1_001)))
        let first = Instant(offset: .seconds(10)), next = Instant(offset: .seconds(20))
        #expect(try await retry(store, a, at: first) == nil)
        #expect(try await retry(store, b, at: first) == nil)
        #expect(try await retry(store, a, at: .init(offset: .seconds(11))) == next)
        #expect(try await retry(store, b, at: next) == nil)
    }

    /// Expired 401/403 responses may exhaust a window but cannot acknowledge a debit or add quota.
    /// - Parameters:
    ///   - status: Include a stale success which must learn nothing.
    ///   - receipt: Milliseconds from grant, including the inclusive expiry boundary.
    /// - Throws: Unexpected admission or completion errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [200, 401, 403], [999, 1_000, 1_001])
    func restrictiveRemaining(_ status: Int, _ receipt: Int) async throws {
        for remaining in [0, 99] {
            let store = Store(policy: .init(reservationLifetime: .seconds(1)))
            let request = route(.init(), "a")
            try await learn(store, request, "H", limit: 3, remaining: 2, reset: 10)
            let token = try await grant(store, request, at: .init())
            let now = Instant(offset: .milliseconds(receipt))
            try await observe(store, token, status, [
                .init(name: "X-RateLimit-Remaining", value: String(remaining)),
                .init(name: "X-RateLimit-Reset-After", value: "10")
            ], at: now)
            let until = receipt < 1_000 || status != 200 ? now.advanced(by: .seconds(10)) : .init(offset: .seconds(10))
            let sample = Instant(offset: .seconds(2))
            if remaining > 0 || (status == 200 && receipt >= 1_000) {
                #expect(try await retry(store, request, at: sample) == nil)
            }
            #expect(try await retry(store, request, at: sample) == until)
            #expect(try await retry(store, request, at: until) == nil)
        }
    }

    /// Retires a whole major and its hints by holding four claims in one twelve-row partition.
    /// - Throws: Failed setup or release. Partial acquisition is unwound on failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func retire(_ store: Store, _ id: RateLimitIdentity) async throws {
        for name in ["a", "b"] {
            try await learn(store, route(id, name), "H", limit: 2, remaining: 1, reset: 1)
        }
        let now = Instant(offset: .seconds(1))
        var claims = [RateLimitReservation<Instant>]()
        do {
            for index in 0..<4 {
                claims.append(try await grant(store, route(.init(), "cold\(index)", major: ""), at: now))
            }
        } catch {
            for token in claims { try? await store.release(token, outcome: .notSent, now: now) }
            throw error
        }
        for token in claims { try await store.release(token, outcome: .notSent, now: now) }
    }

    /// A POST admitted before either refill can actually arrive between the two sibling resets.
    /// - Parameters:
    ///   - milliseconds: Physical submission relative to the 11 s and 12 s refill instants.
    ///   - outcome: Missing hash, joined uncertainty or a timely confirmation naming J.
    /// - Throws: Unexpected admission, transport classification or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [10_500, 11_000, 11_500, 12_000], ["absent", "uncertain", "confirmed"])
    func mixedSiblingResets(_ milliseconds: Int, _ outcome: String) async throws {
        let clock = ManualClock(), id = RateLimitIdentity()
        let store = Store(policy: .init(maximumMetadata: 12))
        let rates = RateLimitCoordinator(clock: clock, store: store)
        try await retire(store, id)
        try clock.advance(by: .seconds(2))
        let c = route(id, "c")
        try await learn(store, route(id, "a"), "H", limit: 2, remaining: 1, reset: 10, at: clock.now)
        try await learn(store, c, "J", limit: 2, remaining: 1, reset: 9, at: clock.now)
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            #expect(clock.now.offset == .milliseconds(milliseconds))
            if outcome == "uncertain" { throw TransportFailure.closed }
            return HTTPResponse(status: 200, headers: outcome == "confirmed"
                ? [.init(name: "X-RateLimit-Bucket", value: "J")] : [])
        }])
        let timing = RESTTiming(sink: { sample in
            if sample.phase == .construction { try! clock.advance(by: .milliseconds(milliseconds - 2_000)) }
        })
        let client = RESTClient(credential: .none, identity: id, transport: peer, coordinator: rates, clock: clock,
                                phaseTiming: timing)
        let input = try Endpoint(method: "POST", path: ["b"], route: "/b", authentication: .none,
                                 majorParameter: "m", usesGlobalLimit: false, retrySafety: .unsafe, decode: { $0 })
        do {
            _ = try await client.execute(input)
            #expect(outcome != "uncertain")
        } catch DiscordError.unknownMutationOutcome { #expect(outcome == "uncertain") }
        catch { await rates.close(); throw error }
        await rates.close()
        #expect(await peer.executionCount == 1 && clock.pendingSleepCount == 0)
        let now = Instant(offset: .seconds(12))
        let first = try await retry(store, c, at: now)
        let second = try await retry(store, c, at: now)
        if milliseconds < 11_000 { #expect(first == nil && second == nil) }
        else {
            #expect(second != nil, "The unresolved POST and both C grants could spend three units in J")
            if outcome == "confirmed" { #expect(first == nil) }
        }
        #expect(try await retry(store, route(id, "a", major: "other"), at: now) == nil)
        #expect(try await retry(store, c, at: .init(offset: .seconds(22))) == nil)
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0 && snapshot.metadataCount <= 12)
    }

    /// A stale hash cannot confine a late zero to the named bucket while another is plausible.
    /// - Parameter status: Both invalid statuses and the explicit rejection control.
    /// - Throws: Admission, observation or recovery failure in the original partition.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429])
    func lateZeroOutlastsSiblingResets(_ status: Int) async throws {
        let store = Store(policy: .init(maximumMetadata: 12, reservationLifetime: .seconds(1)))
        let id = RateLimitIdentity(), start = Instant(offset: .seconds(2))
        try await retire(store, id)
        let a = route(id, "a")
        try await learn(store, a, "H", limit: 2, remaining: 1, reset: 10, at: start)
        try await learn(store, route(id, "c"), "J", limit: 2, remaining: 1, reset: 9, at: start)
        let token = try await grant(store, route(id, "b"), at: start)
        let now = Instant(offset: .milliseconds(3_001))
        try await observe(store, token, status, [
            .init(name: "X-RateLimit-Bucket", value: "J"),
            .init(name: "X-RateLimit-Remaining", value: "0"),
            .init(name: "X-RateLimit-Reset-After", value: "30")
        ], at: now)
        let end = now.advanced(by: .seconds(30))
        #expect(try await retry(store, a, at: .init(offset: .seconds(12))) == end)
        #expect(try await retry(store, a, at: end) == nil)
    }

    /// A disputed cold reply can spend either sibling even when it arrives before either
    /// sibling teaches its thirty-second window. Identical hashes resolve only H.
    /// - Parameter scenario: Index across reply order, contradictory or repeated hash,
    ///   and intermediate metadata-pressure control.
    /// - Throws: Unexpected admission, response or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: Array(0..<8))
    func disputedDebitFollowsLaterSiblingWindows(_ scenario: Int) async throws {
        let before = scenario % 2 == 1
        let disputed = (scenario / 2) % 2 == 1
        let pressure = scenario / 4 == 1
        let store = Store(policy: .init(maximumMetadata: pressure ? 8 : 4_096))
        let id = RateLimitIdentity(), major = pressure ? "" : "m"
        let a = route(id, "a", major: major), b = route(id, "b", major: major)
        let c = route(id, "c", major: major)
        let start = Instant()
        if pressure {
            for index in 0..<1 {
                let old = try await grant(store, route(.init(), "old\(index)", major: "other"), at: start)
                try await store.release(old, outcome: .notSent, now: start)
            }
        }
        let first = try await grant(store, a, at: start)
        let second = try await grant(store, b, at: start)
        let unknown = try await grant(store, c, at: start)
        let competing = [HTTPHeader(name: "X-RateLimit-Bucket", value: "H"),
                         .init(name: "X-RateLimit-Bucket", value: disputed ? "J" : "H")]
        if before { try await store.complete(unknown, status: 200, headers: competing,
                                             now: .init(offset: .milliseconds(100))) }
        let h = [HTTPHeader(name: "X-RateLimit-Bucket", value: "H"),
                 .init(name: "X-RateLimit-Limit", value: "2"),
                 .init(name: "X-RateLimit-Remaining", value: "1"),
                 .init(name: "X-RateLimit-Reset-After", value: "30")]
        var j = h
        j[0] = .init(name: "X-RateLimit-Bucket", value: "J")
        let learned = Instant(offset: .milliseconds(200))
        try await store.complete(first, status: 200, headers: h, now: learned)
        try await store.complete(second, status: 200, headers: j, now: learned)
        if !before { try await store.complete(unknown, status: 200, headers: competing,
                                              now: .init(offset: .milliseconds(300))) }
        let early = Instant(offset: .seconds(2)), reset = Instant(offset: .milliseconds(30_200))
        if pressure {
            let replacement = try await grant(store, route(.init(), "replacement", major: ""), at: early)
            try await store.release(replacement, outcome: .notSent, now: early)
        }
        #expect(try await retry(store, a, at: early) == reset)
        #expect(try await retry(store, b, at: early) == (disputed ? reset : nil))
        #expect(try await retry(store, c, at: early) == reset)
        if !pressure {
            #expect(try await retry(store, route(id, "other", major: "unrelated"), at: early) == nil)
        }
        #expect(try await retry(store, a, at: reset) == nil)
        #expect(try await retry(store, b, at: reset) == nil)
        await expectSettled(store, cap: pressure ? 8 : 4_096)
    }

    /// A possible send reported after both sibling resets consumes one unit in whichever
    /// new window received it. Its debit leaves the next complete refill untouched.
    /// - Parameters:
    ///   - admittedEarly: Hold the original grant across both resets.
    ///   - target: Check H and J on separate stores so one probe cannot alter the other.
    /// - Throws: Unexpected setup, response or grant failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true], ["H", "J"])
    func disputedDebitChargesElapsedSiblingWindows(_ admittedEarly: Bool, _ target: String) async throws {
        let store = Store()
        let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b"), c = route(id, "c")
        try await learn(store, a, "H", limit: 2, remaining: 1, reset: 10)
        try await learn(store, b, "J", limit: 2, remaining: 1, reset: 9)
        let sent = try await grant(store, c, at: .init(offset: .milliseconds(admittedEarly ? 500 : 10_500)))
        try await store.complete(sent, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "H"),
            .init(name: "X-RateLimit-Bucket", value: "J")
        ], now: .init(offset: .milliseconds(10_500)))
        let selected = target == "H" ? a : b
        let next = Instant(offset: .milliseconds(target == "H" ? 20_500 : 19_500))
        try await expectAllowance(store, selected, at: .init(offset: .seconds(12)), count: 1, until: next)
        #expect(try await retry(store, route(id, "other", major: "unrelated"),
                                at: .init(offset: .seconds(12))) == nil)
        #expect(try await retry(store, selected, at: .init(offset: .seconds(22))) == nil)
        await expectSettled(store)
    }
}

/// Keep reset, capacity and spend independent even when the server omits one of the three.
extension RateWindowRegressionTests {
    /// A rejection that identifies an existing bucket cannot replace its measured 30-second horizon.
    /// - Parameters:
    ///   - milliseconds: Receipt relative to the one-second grant.
    ///   - field: No delay, a short retry, or a short reset.
    /// - Throws: Unexpected setup or authority failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [0, 999, 1_000, 1_001], ["none", "Retry-After", "X-RateLimit-Reset-After"])
    func coldRejectionPreservesReset(_ milliseconds: Int, _ field: String) async throws {
        for count in [nil, 0] as [Int?] {
            let store = Store(policy: .init(reservationLifetime: .seconds(1)))
            let id = RateLimitIdentity(), a = route(id, "a")
            try await learn(store, a, "H", limit: 1, remaining: count, reset: 30)
            let token = try await grant(store, route(id, "b"), at: .init())
            var fields = [HTTPHeader(name: "X-RateLimit-Bucket", value: "H")]
            if field != "none" { fields.append(.init(name: field, value: "1")) }
            try await observe(store, token, 429, fields, at: .init(offset: .milliseconds(milliseconds)))
            let end = Instant(offset: .seconds(30))
            #expect(try await retry(store, a, at: .init(offset: .milliseconds(2_100))) == end)
            #expect(try await retry(store, a, at: end) == nil)
            await expectSettled(store)
        }
    }

    /// The same short rejection must preserve either longer-lived side with or without a remaining header.
    /// - Parameters:
    ///   - status: A zero on a 401/403 or an explicit 429 without a remaining count.
    ///   - milliseconds: Receipt one millisecond before, at or after expiry.
    /// - Throws: Unexpected setup, response accounting or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429], [999, 1_000, 1_001])
    func migrationKeepsEitherReset(_ status: Int, _ milliseconds: Int) async throws {
        for source in [false, true] {
            for remaining in [nil, 0] as [Int?] {
                let store = Store(policy: .init(reservationLifetime: .seconds(1)))
                let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
                let start = Instant(offset: .seconds(source ? 10 : 0))
                let longer = source ? a : b
                try await learn(store, longer, source ? "H" : "J", limit: 1, remaining: remaining, reset: source ? 10 : 30)
                try await learn(store, source ? b : a, source ? "J" : "H", limit: 2, remaining: 1, reset: 2, at: start)
                let token = try await grant(store, a, at: start)
                var fields = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J"),
                              HTTPHeader(name: "X-RateLimit-Reset-After", value: "1")]
                if status != 429 { fields.append(.init(name: "X-RateLimit-Remaining", value: "0")) }
                try await observe(store, token, status, fields, at: start.advanced(by: .milliseconds(milliseconds)))
                let end = Instant(offset: .seconds(source ? 20 : 30))
                #expect(try await retry(store, longer, at: start.advanced(by: .seconds(3))) == end)
                #expect(try await retry(store, longer, at: end) == nil)
                await expectSettled(store)
            }
        }
    }

    /// Two spent units cannot become a third just because neither original observation included a count.
    /// - Parameters:
    ///   - counts: Original rows carrying a remaining header.
    ///   - outcome: Whether the second send is still pending, settled uncertain or past grant expiry.
    /// - Throws: Unexpected setup, release or authority failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["", "H", "J", "HJ"], ["pending", "uncertain", "late"])
    func mergedDebitsStayCharged(_ counts: String, _ outcome: String) async throws {
        for migrate in [true, false] {
            let store = Store(policy: .init(reservationLifetime: .seconds(1)))
            let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
            for (request, hash) in [(a, "H"), (b, "J")] {
                try await learn(store, request, hash, limit: 2, remaining: counts.contains(hash) ? 1 : nil, reset: 10)
            }
            let start = Instant(offset: .seconds(10)), end = Instant(offset: .seconds(20))
            let p = try await grant(store, a, at: start)
            let q = try await grant(store, b, at: start)
            let now = start.advanced(by: .milliseconds(outcome == "late" ? 1_001 : 200))
            if outcome == "uncertain" { try await store.release(q, outcome: .uncertain, now: start.advanced(by: .milliseconds(100))) }
            try await observe(store, p, outcome == "late" ? 401 : 200,
                              [.init(name: "X-RateLimit-Bucket", value: migrate ? "J" : "H")], at: now)
            #expect(try await retry(store, b, at: now) == (migrate ? end : nil))
            if outcome == "late" {
                await #expect(throws: RateLimitFailure.reservationExpired) {
                    try await store.release(q, outcome: .uncertain, now: now)
                }
            } else if outcome == "pending" { try await store.release(q, outcome: .uncertain, now: now) }
            #expect(try await retry(store, a, at: now) == (migrate ? end : nil))
            #expect(try await retry(store, b, at: end) == nil)
            await expectSettled(store)
        }
    }

    /// An already-admitted success cannot shorten a partially learned destination's reset in either order.
    /// - Parameters:
    ///   - status: Late rejection or invalid response moving H to J.
    ///   - before: Whether the overlapping reply arrives before the migration.
    /// - Throws: Unexpected owner, expiry or admission failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429], [true, false])
    func priorReplyCannotShortenMigration(_ status: Int, _ before: Bool) async throws {
        for known in [false, true] {
            for extra in ["none", "reset", "zero"] {
                let store = Store(policy: .init(reservationLifetime: .seconds(1)))
                let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
                try await learn(store, a, "H", limit: 2, remaining: known ? 1 : nil, reset: 10)
                try await learn(store, b, "J", limit: 1, remaining: known ? 0 : nil, reset: 30)
                let p = try await grant(store, a, at: .init(offset: .seconds(10)))
                let q = try await grant(store, a, at: .init(offset: .milliseconds(10_500)))
                let short = HTTPHeader(name: "X-RateLimit-Reset-After", value: "1")
                let fields = extra == "none" ? [] : [short]
                if before { try await observe(store, q, 200, fields, at: .init(offset: .milliseconds(10_900))) }
                var movement = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J"), short]
                if extra == "zero" { movement.append(.init(name: "X-RateLimit-Remaining", value: "0")) }
                try await observe(store, p, status, movement, at: .init(offset: .milliseconds(11_001)))
                if !before { try await observe(store, q, 200, fields, at: .init(offset: .milliseconds(11_200))) }
                let end = Instant(offset: .seconds(30))
                #expect(try await retry(store, b, at: .init(offset: .seconds(13))) == end)
                #expect(try await retry(store, b, at: end) == nil)
                await expectSettled(store)
            }
        }
    }

    /// Reverse the two replies with measured and uncounted windows. A reset-only reply must keep
    /// ten seconds and a limit-only reply must keep two units, whichever bucket supplied the tighter bound.
    /// - Parameters:
    ///   - status: Late status that moves H to J.
    ///   - field: Overlapping partial metadata with or without the older operation's bucket label.
    /// - Throws: Unexpected setup, expiry or cleanup errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429], ["none", "reset", "limit", "oldReset", "oldLimit"])
    func priorReplyCannotRaiseRefill(_ status: Int, _ field: String) async throws {
        for sourceTighter in [false, true] {
            for before in [false, true] {
                for counted in [false, true] {
                    let store = Store(policy: .init(reservationLifetime: .seconds(1)))
                    let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
                    let start = Instant(offset: .seconds(counted ? 0 : 10))
                    let low = sourceTighter ? 2 : 10, high = sourceTighter ? 10 : 2
                    try await learn(store, a, "H", limit: low, remaining: counted ? 1 : nil, reset: 10)
                    try await learn(store, b, "J", limit: high, remaining: counted ? high - 1 : nil, reset: 2,
                                    at: .init(offset: .seconds(counted ? 0 : 8)))
                    let p = try await grant(store, a, at: start)
                    let q = try await grant(store, b, at: start.advanced(by: .milliseconds(500)))
                    var extra = [HTTPHeader]()
                    if field.hasPrefix("old") { extra.append(.init(name: "X-RateLimit-Bucket", value: "J")) }
                    if field == "reset" || field == "oldReset" {
                        extra.append(.init(name: "X-RateLimit-Reset-After", value: "0.8"))
                    }
                    if field == "limit" || field == "oldLimit" {
                        extra.append(.init(name: "X-RateLimit-Limit", value: String(high)))
                    }
                    if before { try await observe(store, q, 200, extra, at: start.advanced(by: .milliseconds(900))) }
                    try await observe(store, p, status, [.init(name: "X-RateLimit-Bucket", value: "J"),
                        .init(name: "X-RateLimit-Reset-After", value: "1")], at: start.advanced(by: .milliseconds(1_001)))
                    if !before { try await observe(store, q, 200, extra, at: start.advanced(by: .milliseconds(1_200))) }
                    let refill = start.advanced(by: .seconds(10)), next = start.advanced(by: .seconds(20))
                    #expect(try await retry(store, b, at: refill) == nil)
                    #expect(try await retry(store, a, at: refill) == nil)
                    #expect(try await retry(store, a, at: start.advanced(by: .seconds(11))) == next)
                    #expect(try await retry(store, b, at: next) == nil)
                    await expectSettled(store)
                }
            }
        }
    }

    /// A rediscovery reply without a hash cannot seed a future confirmed bucket with spare quota.
    /// - Parameter confirmed: A timely hash can establish the reported limit for later refills.
    /// - Throws: Unexpected admission, settlement or recovery failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func onlyConfirmedProbeTeachesRefill(_ confirmed: Bool) async throws {
        let store = Store(policy: .init(maximumMetadata: 12))
        let id = RateLimitIdentity(), b = route(id, "b")
        try await retire(store, id)
        let start = Instant(offset: .seconds(2))
        try await learn(store, route(id, "a"), "H", limit: 2, remaining: 1, reset: 10, at: start)
        let token = try await grant(store, b, at: start)
        let j = HTTPHeader(name: "X-RateLimit-Bucket", value: "J")
        var fields = [HTTPHeader(name: "X-RateLimit-Limit", value: "9"),
                      HTTPHeader(name: "X-RateLimit-Remaining", value: "8"),
                      HTTPHeader(name: "X-RateLimit-Reset-After", value: "10")]
        if confirmed { fields.append(j) }
        try await store.complete(token, status: 200, headers: fields, now: start)
        let next = Instant(offset: .seconds(12))
        let later = try await grant(store, b, at: next)
        try await store.complete(later, status: 200, headers: [j], now: next)
        try await expectAllowance(store, b, at: .init(offset: .seconds(22)), count: confirmed ? 9 : 1,
                                  until: .init(offset: .seconds(32)))
        await expectSettled(store, cap: 12)
    }

    /// Even when the startup guard is the only prior interval, a late reply cannot speed its refill.
    /// - Parameter status: Late rejection or invalid response with just a shorter relative reset.
    /// - Throws: Incorrect expiry handling or lost authority.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429])
    func lateReplyCannotAccelerateStartup(_ status: Int) async throws {
        let store = Store(policy: .init(reservationLifetime: .seconds(1), provisionalWindow: .seconds(10)))
        let item = route(.init(), "cold")
        let token = try await grant(store, item, at: .init())
        try await observe(store, token, status, [.init(name: "X-RateLimit-Reset-After", value: "1")],
                          at: .init(offset: .milliseconds(1_001)))
        let start = Instant(offset: .seconds(10)), end = Instant(offset: .seconds(20))
        #expect(try await retry(store, item, at: .init(offset: .seconds(3))) == start)
        #expect(try await retry(store, item, at: start) == nil)
        #expect(try await retry(store, item, at: .init(offset: .seconds(11))) == end)
        #expect(try await retry(store, item, at: end) == nil)
        await expectSettled(store)
    }

    /// An outstanding cold request can recreate the hash abandoned by a late migration.
    /// - Parameters:
    ///   - status: Late zero, explicit rejection, or ignored stale success.
    ///   - before: Order the original-hash reply on either side of the migration.
    /// - Throws: Unexpected setup, response or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [200, 401, 403, 429], [true, false])
    func recreatedFormerHashKeepsZero(_ status: Int, _ before: Bool) async throws {
        for count in [0, 99] {
            let store = Store(policy: .init(reservationLifetime: .seconds(1)))
            let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b"), c = route(id, "c")
            try await learn(store, a, "H", limit: 3, remaining: 2, reset: 10)
            try await learn(store, b, "J", limit: 3, remaining: 2, reset: 10)
            let p = try await grant(store, a, at: .init())
            let q = try await grant(store, c, at: .init(offset: .milliseconds(500)))
            let fields = [HTTPHeader(name: "X-RateLimit-Bucket", value: "H"),
                          HTTPHeader(name: "X-RateLimit-Limit", value: "3"),
                          HTTPHeader(name: "X-RateLimit-Remaining", value: "1"),
                          HTTPHeader(name: "X-RateLimit-Reset-After", value: before ? "9.1" : "8.8")]
            if before { try await observe(store, q, 200, fields, at: .init(offset: .milliseconds(900))) }
            try await observe(store, p, status, [.init(name: "X-RateLimit-Bucket", value: "J"),
                .init(name: "X-RateLimit-Remaining", value: String(count)),
                .init(name: "X-RateLimit-Reset-After", value: "30")], at: .init(offset: .milliseconds(1_001)))
            if !before { try await observe(store, q, 200, fields, at: .init(offset: .milliseconds(1_200))) }
            let early = Instant(offset: .seconds(2)), end = Instant(offset: .milliseconds(31_001))
            let first = try await retry(store, a, at: early)
            let second = try await retry(store, b, at: early)
            let third = try await retry(store, c, at: early)
            if status == 200 {
                // The 8.8-second field can round a fraction of a nanosecond above the
                // existing 10-second deadline. Neither order can shorten that deadline.
                let until = try #require(first)
                #expect(until.offset >= .seconds(10) && until.offset < .seconds(10) + .nanoseconds(1))
                #expect(second == nil && third == first)
            } else if status == 429 || count == 0 || before {
                #expect(first == end && second == end && third == end)
            } else {
                #expect(first == nil && second == end && third == nil)
            }
            #expect(try await retry(store, route(id, "c", major: "other"), at: early) == nil)
            #expect(try await retry(store, c, at: end) == nil)
            await expectSettled(store)
        }
    }

    /// Two expired replies from H must preserve its original association even after the
    /// first reply moves A to J and the second reports zero against that current alias.
    /// - Parameter scenario: Index across status, late-reply order and former-hash recreation order.
    /// - Throws: Unexpected admission, expiry or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: Array(0..<12))
    func overlappingLateRepliesKeepFormerHashZero(_ scenario: Int) async throws {
        let status = [401, 403, 429][scenario / 4]
        let zeroFirst = scenario % 2 == 1
        let recreatedFirst = (scenario / 2) % 2 == 1
        let store = Store(policy: .init(reservationLifetime: .seconds(1)))
        let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b"), c = route(id, "c")
        try await learn(store, a, "H", limit: 4, remaining: 3, reset: 10)
        try await learn(store, b, "J", limit: 4, remaining: 3, reset: 10)
        let first = try await grant(store, a, at: .init())
        let second = try await grant(store, a, at: .init(offset: .milliseconds(100)))
        let former = try await grant(store, c, at: .init(offset: .milliseconds(500)))
        let h = [HTTPHeader(name: "X-RateLimit-Bucket", value: "H"),
                 .init(name: "X-RateLimit-Limit", value: "4"),
                 .init(name: "X-RateLimit-Remaining", value: "1"),
                 .init(name: "X-RateLimit-Reset-After", value: "9")]
        if recreatedFirst { try await store.complete(former, status: 200, headers: h,
                                                     now: .init(offset: .milliseconds(900))) }
        let noZero = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J")]
        let zero = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J"),
                    .init(name: "X-RateLimit-Remaining", value: "0"),
                    .init(name: "X-RateLimit-Reset-After", value: "30")]
        let firstLate = Instant(offset: .milliseconds(1_101))
        let secondLate = Instant(offset: .milliseconds(1_201))
        try await observe(store, zeroFirst ? second : first, status, zeroFirst ? zero : noZero, at: firstLate)
        try await observe(store, zeroFirst ? first : second, status, zeroFirst ? noZero : zero, at: secondLate)
        if !recreatedFirst { try await store.complete(former, status: 200, headers: h,
                                                      now: .init(offset: .milliseconds(1_300))) }
        let early = Instant(offset: .seconds(2))
        let end = zeroFirst ? firstLate.advanced(by: .seconds(30)) : secondLate.advanced(by: .seconds(30))
        #expect(try await retry(store, a, at: early) == end)
        #expect(try await retry(store, b, at: early) == end)
        #expect(try await retry(store, c, at: early) == end)
        #expect(try await retry(store, route(id, "c", major: "unrelated"), at: early) == nil)
        #expect(try await retry(store, c, at: end) == nil)
        await expectSettled(store)
    }

    /// Only a real limit of one can constrain a measured ten-unit refill. Without that evidence,
    /// nine remaining less the possible alias submission leaves eight permits in the current window.
    /// - Parameters:
    ///   - status: Expired successes are ignored. Invalid responses can restrict, and 429s always block.
    ///   - milliseconds: Either side of grant expiry, including equality.
    /// - Throws: Unexpected setup, response or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [200, 401, 403, 429], [999, 1_000, 1_001])
    func startupIsNotMeasuredQuota(_ status: Int, _ milliseconds: Int) async throws {
        for measured in [false, true] {
            for zero in [false, true] {
                let store = Store(policy: .init(reservationLifetime: .seconds(1)))
                let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
                try await learn(store, b, "J", limit: 10, remaining: 9, reset: 30)
                if measured { try await learn(store, a, "H", limit: 1, remaining: nil, reset: 1) }
                let start = Instant(offset: .seconds(measured ? 1 : 0))
                let token = try await grant(store, a, at: start)
                var fields = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J")]
                if zero { fields.append(.init(name: "X-RateLimit-Remaining", value: "0")) }
                try await observe(store, token, status, fields, at: start.advanced(by: .milliseconds(milliseconds)))
                let ignored = status == 200 && milliseconds >= 1_000
                let expected = ignored ? 9 : measured || zero || status == 429 ? 0 : 8
                let refill = Instant(offset: .seconds(30))
                let early = Instant(offset: .seconds(3))
                try await expectAllowance(store, b, at: early, count: expected, until: refill)
                try await expectAllowance(store, b, at: refill, count: measured && !ignored ? 1 : 10,
                                          until: .init(offset: .seconds(60)))
                await expectSettled(store)
            }
        }
    }

    /// A lower limit reported by a late error is restrictive evidence. Higher limits
    /// cannot teach capacity to a cold row or undo a previously measured bound.
    /// - Parameters:
    ///   - status: Matched rejection or invalid status, with the expired-success control.
    ///   - milliseconds: Receipt either side of expiry or at equality.
    /// - Throws: Unexpected grant, completion or release errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [200, 401, 403, 429], [999, 1_000, 1_001])
    func reportedLimitOnlyTightensLateMigration(_ status: Int, _ milliseconds: Int) async throws {
        for limit in [1, 99] {
            let store = Store(policy: .init(reservationLifetime: .seconds(1)))
            let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
            try await learn(store, b, "J", limit: 10, remaining: 9, reset: 30)
            let token = try await grant(store, a, at: .init())
            let fields = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J"),
                          HTTPHeader(name: "X-RateLimit-Limit", value: String(limit))]
            try await observe(store, token, status, fields, at: .init(offset: .milliseconds(milliseconds)))
            let ignored = status == 200 && milliseconds >= 1_000
            let next = Instant(offset: .seconds(30))
            try await expectAllowance(store, b, at: .init(offset: .seconds(3)),
                                      count: ignored ? 9 : status == 429 || limit == 1 ? 0 : 8, until: next)
            try await expectAllowance(store, b, at: next, count: !ignored && limit == 1 ? 1 : 10,
                                      until: .init(offset: .seconds(60)))
            await expectSettled(store)
        }
        if milliseconds >= 1_000 && status != 200 {
            let store = Store(policy: .init(reservationLifetime: .seconds(1)))
            let cold = route(.init(), "unknown")
            let token = try await grant(store, cold, at: .init())
            let receipt = Instant(offset: .milliseconds(milliseconds))
            try await observe(store, token, status, [.init(name: "X-RateLimit-Limit", value: "99"),
                .init(name: "X-RateLimit-Reset-After", value: "10")], at: receipt)
            try await expectAllowance(store, cold, at: receipt.advanced(by: .seconds(10)), count: 1,
                                      until: receipt.advanced(by: .seconds(20)))
            await expectSettled(store)
        }
    }

    /// A count without a limit expires at the one-second boundary even while its
    /// original owner remains open. Only an actual four-unit limit constrains J.
    /// - Parameter scenario: Index across admission boundary, receipt age, status and measured-limit control.
    /// - Throws: Unexpected admission, response, expiry or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: Array(0..<24))
    func countOnlyOwnerDoesNotBecomeMeasuredZero(_ scenario: Int) async throws {
        let admission = scenario % 2 == 0 ? 999 : 1_000
        let receipt = (scenario / 2) % 2 == 0 ? 1_100 : 2_001
        let status = [200, 401, 403][(scenario / 4) % 3]
        let measured = scenario / 12 == 1
        let store = Store(policy: .init(reservationLifetime: .seconds(1)))
        let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
        try await learn(store, b, "J", limit: 10, remaining: 9, reset: 30)
        let first = try await grant(store, a, at: .init())
        var initial = [HTTPHeader(name: "X-RateLimit-Bucket", value: "H"),
                       .init(name: "X-RateLimit-Remaining", value: "3"),
                       .init(name: "X-RateLimit-Reset-After", value: "1")]
        if measured { initial.append(.init(name: "X-RateLimit-Limit", value: "4")) }
        try await store.complete(first, status: 200, headers: initial, now: .init())
        let token = try await grant(store, a, at: .init(offset: .milliseconds(admission)))
        var fields = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J")]
        if status == 200 { fields.append(.init(name: "X-RateLimit-Remaining", value: "8")) }
        try await observe(store, token, status, fields, at: .init(offset: .milliseconds(receipt)))
        let stale = status == 200 && receipt >= 2_000
        try await expectAllowance(store, b, at: .init(offset: .seconds(3)), count: stale ? 9 : measured ? 3 : 8,
                                  until: .init(offset: .seconds(30)))
        try await expectAllowance(store, b, at: .init(offset: .seconds(30)), count: measured && !stale ? 4 : 10,
                                  until: .init(offset: .seconds(60)))
        await expectSettled(store)
    }

    /// A count from an elapsed window supplies no recurring limit. The next provisional
    /// send must cost exactly one unit if it joins a measured ten-unit bucket.
    /// - Parameters:
    ///   - count: Earlier zero or positive headroom, both stale after one second.
    ///   - milliseconds: Receipt time relative to the second grant, including exact expiry.
    /// - Throws: Unexpected setup, grant, finalization or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [0, 3], [999, 1_000, 1_001])
    func priorCountDoesNotTurnStartupIntoQuota(_ count: Int, _ milliseconds: Int) async throws {
        let store = Store(policy: .init(reservationLifetime: .seconds(1)))
        let id = RateLimitIdentity(), a = route(id, "a"), b = route(id, "b")
        try await learn(store, b, "J", limit: 10, remaining: 9, reset: 30)
        let first = try await grant(store, a, at: .init())
        try await store.complete(first, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "H"),
            .init(name: "X-RateLimit-Remaining", value: String(count)),
            .init(name: "X-RateLimit-Reset-After", value: "1")
        ], now: .init())
        let start = Instant(offset: .seconds(1))
        let next = try await grant(store, a, at: start)
        try await observe(store, next, 401, [.init(name: "X-RateLimit-Bucket", value: "J")],
                          at: start.advanced(by: .milliseconds(milliseconds)))
        try await expectAllowance(store, b, at: .init(offset: .seconds(3)), count: 8, until: .init(offset: .seconds(30)))
        try await expectAllowance(store, b, at: .init(offset: .seconds(30)), count: 10, until: .init(offset: .seconds(60)))
        await expectSettled(store)
    }

    /// Spends a bounded ten-unit allowance, then checks both the count and the first refusal horizon.
    /// - Throws: Unexpected authority or grant cleanup errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func expectAllowance(_ store: Store, _ request: RateLimitRequest, at now: Instant,
                                 count: Int, until end: Instant) async throws {
        for spent in 0...10 {
            if let until = try await retry(store, request, at: now) {
                #expect(spent == count)
                #expect(until == end)
                return
            }
        }
        Issue.record("Exceeded the measured limit of ten")
    }

    /// Verifies the public authority has returned every concurrency slot and response credit.
    /// - Parameters:
    ///   - store: Same instance used throughout the test, including its recovery probe.
    ///   - cap: Configured maximum for the partition under test.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func expectSettled(_ store: Store, cap: Int = 4_096) async {
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0 && snapshot.metadataCount <= cap)
    }
}

/// Cross-major hints can exclude a collision only while every retained mapping remains consistent.
extension RateWindowRegressionTests {
    /// Retire the old major under one partition's worth of claims, then release every claim.
    /// - Parameters:
    ///   - store: Authority containing exactly the previously seeded learning.
    ///   - count: Number of distinct three-credit cold owners needed to force retirement.
    ///   - cap: Expected peak including promised credits and any retained hint.
    /// - Throws: Unexpected setup or authority failure. A partial acquisition unwinds its owners.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func applyPressure(_ store: Store, count: Int, cap: Int) async throws {
        let now = Instant(offset: .seconds(1))
        var held = [RateLimitReservation<Instant>]()
        do {
            for i in 0..<count {
                held.append(try await grant(store, route(.init(), "pad\(i)", major: ""), at: now))
            }
            let peak = await store.snapshot()
            let charged = peak.metadataCount + peak.reservedMetadataCount
            #expect(charged <= cap && charged >= 12)
            if count == 4 { #expect(charged == (cap == 13 ? 12 : cap)) }
        } catch {
            for token in held { try? await store.release(token, outcome: .notSent, now: now) }
            throw error
        }
        for token in held { try await store.release(token, outcome: .notSent, now: now) }
    }

    /// Compare the reporting alias with an indirectly retargeted one under both hint-retention policies.
    /// - Parameters:
    ///   - cap: Thirteen rows discard both hints. Fourteen retain them in one partition.
    ///   - reporter: Either alias can report the move from H to J.
    /// - Throws: Unexpected setup, cleanup or admission failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [13, 14], ["a", "b"])
    func movingAliasesReconcilesHints(_ cap: Int, _ reporter: String) async throws {
        for hash in ["H", "J"] {
            for count in [0, 3] {
                let store = Store(policy: .init(maximumMetadata: cap))
                let id = RateLimitIdentity(), ax = route(id, "a", major: "x")
                let now = Instant(offset: .seconds(2)), early = Instant(offset: .seconds(3)), end = Instant(offset: .seconds(32))
                try await learn(store, ax, "H", limit: 2, remaining: 1, reset: 1)
                try await learn(store, route(id, "retired", major: "x"), "K", limit: 2, remaining: 1, reset: 1)
                try await applyPressure(store, count: 4, cap: cap)
                try await learn(store, route(id, "a", major: "y"), "H", limit: 5, remaining: 4, reset: 30, at: now)
                try await learn(store, route(id, "b", major: "y"), "H", limit: 5, remaining: 3, reset: 30, at: now)
                try await learn(store, route(id, reporter, major: "y"), hash, limit: 5, remaining: 2, reset: 30, at: now)
                try await learn(store, route(id, "c", major: "x"), "J", limit: 5, remaining: count, reset: 30, at: now)
                let blocked = count == 0 && (cap == 13 || hash == "J")
                #expect(try await retry(store, ax, at: early) == (blocked ? end : nil))
                #expect(try await retry(store, route(id, "a", major: "z"), at: early) == nil)
                #expect(try await retry(store, ax, at: end) == nil)
                await expectSettled(store, cap: cap)
            }
        }
    }

    /// An unpublished debit relying on a retained hint must be reconsidered when another
    /// major invalidates that hint. A distinct major with no live sibling must still publish.
    /// - Parameter reliesOnHint: Whether J is depleted on the acquiring major.
    /// - Throws: Unexpected authority failure or registration timeout after joining the child.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func aliasChangeFencesUnpublishedDiscovery(_ reliesOnHint: Bool) async throws {
        try await competingDiscovery(reliesOnHint, suspendMove: false)
    }

    /// The ownership actor has already accepted a response but the partition has not seen its hash.
    /// - Parameter reliesOnHint: Require a new admission only if a hint excluded the depleted row.
    /// - Throws: Unexpected observation, admission or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func pendingMoveFencesHintUse(_ reliesOnHint: Bool) async throws {
        try await competingDiscovery(reliesOnHint, suspendMove: true)
    }

    /// Pauses discovery before publication and starts a cross-major hash move on a separate owner.
    /// - Parameters:
    ///   - reliesOnHint: The acquiring major has a depleted sibling or is completely independent.
    ///   - suspendMove: Publish during finalization or after the partition has applied the move.
    /// - Throws: A failed registration or unexpected authority result after joining both children.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func competingDiscovery(_ reliesOnHint: Bool, suspendMove: Bool) async throws {
        let hold = Mutex(false), parked = TestBarrier(), observing = TestBarrier()
        let store = Store(policy: .init(maximumMetadata: 14)) { stage in
            guard hold.withLock({ $0 }) else { return }
            if case .routeDebited = stage { try await parked.wait() }
            if case .observing = stage, suspendMove { try await observing.wait() }
        }
        let id = RateLimitIdentity(), ax = route(id, "a", major: "x")
        let now = Instant(offset: .seconds(2)), at = Instant(offset: .seconds(3))
        let by = route(id, "b", major: "y")
        try await learn(store, ax, "H", limit: 2, remaining: 1, reset: 1)
        try await learn(store, route(id, "retired", major: "x"), "K", limit: 2, remaining: 1, reset: 1)
        try await applyPressure(store, count: 4, cap: 14)
        try await learn(store, route(id, "a", major: "y"), "H", limit: 5, remaining: 4, reset: 30, at: now)
        try await learn(store, by, "H", limit: 5, remaining: 3, reset: 30, at: now)
        try await learn(store, route(id, "c", major: "x"), "J", limit: 5, remaining: 0, reset: 30, at: now)
        let token = try await grant(store, by, at: at)
        hold.withLock { $0 = true }
        let request = reliesOnHint ? ax : route(id, "a", major: "z")
        let child = Task { try await retry(store, request, at: at) }
        var moving: Task<Void, any Error>?
        do {
            try await waitForRESTEvent("unpublished cross-major discovery") { parked.waitingCount == 1 }
            let movement = Task {
                try await store.complete(token, status: 200, headers: [.init(name: "X-RateLimit-Bucket", value: "J")], now: at)
            }
            moving = movement
            if suspendMove {
                try await waitForRESTEvent("registered cross-major move") { observing.waitingCount == 1 }
            } else { try await movement.value }
            parked.open()
            let wait = try await child.value
            #expect((wait != nil) == reliesOnHint)
            observing.open()
            try await movement.value
        } catch {
            child.cancel()
            parked.open()
            observing.open()
            _ = await child.result
            if let moving { _ = await moving.result }
            else { try? await store.release(token, outcome: .notSent, now: at) }
            throw error
        }
        #expect(parked.waitingCount == 0 && observing.waitingCount == 0)
        if reliesOnHint {
            #expect(try await retry(store, ax, at: .init(offset: .seconds(4))) == .init(offset: .seconds(32)))
        }
        #expect(try await retry(store, ax, at: .init(offset: .seconds(32))) == nil)
        await expectSettled(store, cap: 14)
    }

    /// A published send still owns its possible debit if another major later discredits the hint
    /// used at admission. An actual timely H response confirms separation from J.
    /// - Parameters:
    ///   - settlement: Missing hash, uncertain release or distinct hash confirmation.
    ///   - before: Whether the send settles before the conflicting move or after it.
    /// - Throws: Unexpected setup, release, admission or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["absent", "uncertain", "confirmed"], [true, false])
    func withdrawnHintKeepsPossibleSpend(_ settlement: String, _ before: Bool) async throws {
        let store = Store(policy: .init(maximumMetadata: 14))
        let id = RateLimitIdentity(), ax = route(id, "a", major: "x")
        let by = route(id, "b", major: "y"), cx = route(id, "c", major: "x")
        let start = Instant(offset: .seconds(2)), now = Instant(offset: .seconds(3)), end = Instant(offset: .seconds(32))
        try await learn(store, ax, "H", limit: 2, remaining: 1, reset: 1)
        try await learn(store, route(id, "retired", major: "x"), "K", limit: 2, remaining: 1, reset: 1)
        try await applyPressure(store, count: 4, cap: 14)
        try await learn(store, route(id, "a", major: "y"), "H", limit: 5, remaining: 4, reset: 30, at: start)
        try await learn(store, by, "H", limit: 5, remaining: 3, reset: 30, at: start)
        try await learn(store, cx, "J", limit: 2, remaining: 1, reset: 30, at: start)
        let token = try await grant(store, ax, at: now)
        /// Resolve the original owner once at the same virtual instant in either ordering.
        func settleProbe() async throws {
            if settlement == "uncertain" { try await store.release(token, outcome: .uncertain, now: now) }
            else {
                let fields = settlement == "confirmed" ? [HTTPHeader(name: "X-RateLimit-Bucket", value: "H")] : []
                try await store.complete(token, status: 200, headers: fields, now: now)
            }
        }
        if before { try await settleProbe() }
        try await learn(store, by, "J", limit: 5, remaining: 2, reset: 29, at: now)
        if !before { try await settleProbe() }
        let early = Instant(offset: .seconds(4))
        #expect(try await retry(store, cx, at: early) == (settlement == "confirmed" ? nil : end))
        if settlement == "confirmed" {
            // H's own one-second startup interval has elapsed. J's 30-second interval
            // cannot continue to hold either direction after timely separation.
            #expect(try await retry(store, ax, at: early) == nil)
        }
        #expect(try await retry(store, route(id, "a", major: "z"), at: early) == nil)
        #expect(try await retry(store, cx, at: end) == nil)
        await expectSettled(store, cap: 14)
    }

    /// Retirement itself may be the first point at which two majors disagree about a template.
    /// - Throws: Authority errors, failed setup or unexpected early admission.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func retirementChecksStillLiveAliases() async throws {
        let store = Store(policy: .init(maximumMetadata: 14))
        let id = RateLimitIdentity(), ax = route(id, "a", major: "x")
        try await learn(store, ax, "H", limit: 2, remaining: 1, reset: 1)
        try await learn(store, route(id, "a", major: "y"), "J", limit: 2, remaining: 1, reset: 30)
        try await applyPressure(store, count: 4, cap: 14)
        try await learn(store, route(id, "c", major: "x"), "J", limit: 2, remaining: 0, reset: 30,
                        at: .init(offset: .seconds(2)))
        let end = Instant(offset: .seconds(32))
        #expect(try await retry(store, ax, at: .init(offset: .seconds(3))) == end)
        #expect(try await retry(store, ax, at: end) == nil)
        await expectSettled(store, cap: 14)
    }

    /// A transient sibling can clear well before its reset. Keep the clock still until the queued
    /// operation has either rechecked the authority or finished, then advance to its deadline.
    /// - Parameters:
    ///   - outcome: Timely spare capacity, actual depletion or unresolved debit.
    ///   - waiterFirst: Whether the cold route already waits when the sibling finishes.
    /// - Throws: Unexpected setup, registration or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["clear", "depleted", "uncertain"], [true, false])
    func siblingConfirmationWakesParkedOwner(_ outcome: String, _ waiterFirst: Bool) async throws {
        for pressure in [false, true] {
            let clock = ManualClock(), id = RateLimitIdentity()
            let policy = SchedulingPolicy(maximumMetadata: pressure ? 5 : 9)
            let store = Store(policy: policy)
            let rates = RateLimitCoordinator(clock: clock, store: store, policy: policy)
            for old in ["old1", "old2"] {
                try await learn(store, route(.init(), old, major: ""), "old", limit: 2, remaining: 1, reset: 1)
            }
            try clock.advance(by: .seconds(1))
            let b = route(id, "b", major: ""), c = route(id, "c", major: "")
            try await learn(store, b, "B", limit: 10, remaining: 9, reset: 60, at: clock.now)
            let token = try await rates.acquire(b)
            /// Finish the original sibling once, using its own reservation in every ordering.
            func finishSibling() async throws {
                if outcome == "uncertain" { try await rates.release(token, outcome: .uncertain) }
                else {
                    try await rates.complete(token, status: 200, headers: [.init(name: "X-RateLimit-Bucket", value: "B"),
                        .init(name: "X-RateLimit-Remaining", value: outcome == "clear" ? "8" : "0"),
                        .init(name: "X-RateLimit-Reset-After", value: "60")])
                }
            }
            if !waiterFirst { try await finishSibling() }
            let done = Mutex(false)
            let child = Task {
                defer { done.withLock { $0 = true } }
                let permit = try await rates.acquire(c, deadline: .init(offset: .seconds(4)))
                let at = clock.now
                try await rates.release(permit, outcome: .notSent)
                return at
            }
            /// Requires either a completed child or an actual suspended registration with its timer.
            func settle() async throws {
                try await waitForRESTEvent("sibling recheck") {
                    if done.withLock({ $0 }) { return true }
                    return await rates.snapshot().parkedAttemptCount == 1 && clock.pendingSleepCount == 1
                }
            }
            do {
                try await settle()
                if waiterFirst {
                    if pressure { #expect(!done.withLock { $0 }) }
                    try await finishSibling()
                }
                try clock.advance(by: .milliseconds(20))
                try await settle()
                let eligible = !pressure || outcome == "clear"
                #expect(done.withLock { $0 } == eligible)
                try clock.advance(by: .milliseconds(2_980))
                switch await child.result {
                case .success(let at): #expect(eligible && at.offset <= .milliseconds(1_020))
                case .failure(let error): #expect(!eligible && error as? RateLimitFailure == .deadlineExceeded)
                }
                let end = Instant(offset: .seconds(61))
                // A successful C already spent its sole provisional unit. Its release never refunds it.
                #expect(try await retry(store, c, at: clock.now) == (pressure ? end : nil))
                #expect(try await retry(store, c, at: end) == nil)
            } catch {
                child.cancel()
                if waiterFirst { try? await rates.release(token, outcome: .notSent) }
                await rates.close()
                _ = await child.result
                throw error
            }
            await rates.close()
            let state = await rates.snapshot()
            #expect(state.queuedCount == 0 && state.orderedOperationsCount == 0 && clock.pendingSleepCount == 0)
            await expectSettled(store, cap: policy.maximumMetadata)
        }
    }
}

/// Exercise conflicting field groups in separate and coalesced representations, in both orders.
extension RateWindowRegressionTests {
    /// Builds either a single normalized field or ordered wire duplicates, including HTTP whitespace.
    /// - Returns: Synthetic fields suitable for the public completion API.
    private func repeated(_ name: String, _ values: [String], combined: Bool) -> [HTTPHeader] {
        let fields = combined ? [values.joined(separator: ",\t ")] : values
        return fields.map { HTTPHeader(name: name, value: $0) }
    }

    /// Conflicting scope evidence must preserve each restriction and cannot claim a shared-only exemption.
    /// - Parameters:
    ///   - combined: Whether a platform combined the wire fields.
    ///   - reverse: Deliver the competing values in reverse order.
    /// - Throws: Setup, completion or release errors on the same store.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true], [false, true])
    func conflictingScopesRetainEachRestriction(_ combined: Bool, _ reverse: Bool) async throws {
        for mode in ["scope", "flag", "shared"] {
            let store = Store(policy: .init(invalidRequestThreshold: 1))
            let id = RateLimitIdentity(), ip = UUID()
            let request = RateLimitRequest(identity: id, route: "POST /a", majorResource: "m", egress: ip)
            let token = try await grant(store, request, at: .init())
            var scopes = ["ShArEd", mode == "scope" ? "GLOBAL" : "shared"]
            var global = ["false", mode == "flag" ? "TRUE" : "false"]
            if reverse { scopes.reverse(); global.reverse() }
            let fields = repeated("X-RateLimit-Scope", scopes, combined: combined)
                + repeated("X-RateLimit-Global", global, combined: combined)
            try await store.complete(token, status: 429, headers: fields, retryAfter: .seconds(30), now: .init())
            let early = Instant(offset: .seconds(2)), end = Instant(offset: .seconds(30))
            let shared = route(.init(), "b"), other = RateLimitRequest(identity: id, route: "GET /x", majorResource: "x")
            let invalid = RateLimitRequest(identity: .init(), route: "GET /ip", egress: ip, usesGlobalLimit: false)
            #expect(try await retry(store, shared, at: early) == end)
            #expect(try await retry(store, other, at: early) == (mode == "shared" ? nil : end))
            let quiet = Instant(offset: .seconds(600))
            #expect(try await retry(store, invalid, at: early) == (mode == "shared" ? nil : quiet))
            #expect(try await retry(store, shared, at: end) == nil)
            #expect(try await retry(store, other, at: end) == nil)
            #expect(try await retry(store, invalid, at: quiet) == nil)
            await expectSettled(store)
        }
    }

    /// A zero wins against a positive count, conflicting counts cannot bootstrap allowance and
    /// disagreeing valid limits retain the smaller capacity at the next refill.
    /// - Parameters:
    ///   - combined: Use combined or separate fields.
    ///   - reverse: Reverse count and limit order together.
    /// - Throws: Unexpected admission, response or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true], [false, true])
    func repeatedCountsCannotCreateCredit(_ combined: Bool, _ reverse: Bool) async throws {
        for mode in ["equal", "zero", "different", "malformed"] {
            let store = Store(), request = route(.init(), "a")
            let token = try await grant(store, request, at: .init())
            var limits = [mode == "equal" ? "2" : "10", "2"]
            var counts = ["1", mode == "equal" ? "1" : mode == "zero" ? "0" : mode == "different" ? "2" : "bad"]
            if reverse { limits.reverse(); counts.reverse() }
            let fields = repeated("X-RateLimit-Limit", limits, combined: combined)
                + repeated("X-RateLimit-Remaining", counts, combined: combined)
                + [HTTPHeader(name: "X-RateLimit-Reset-After", value: "10")]
            try await store.complete(token, status: 200, headers: fields, now: .init())
            let end = Instant(offset: .seconds(10))
            try await expectAllowance(store, request, at: .init(), count: mode == "equal" ? 1 : 0, until: end)
            try await expectAllowance(store, request, at: end, count: 2, until: .init(offset: .seconds(20)))
            await expectSettled(store)
        }
    }

    /// A contradictory hash cannot prove separation from either possible sibling or donate headroom.
    /// - Parameters:
    ///   - combined: Use Foundation-shaped or NIO-shaped duplicates.
    ///   - reverse: Exchange the apparent first choice of hash.
    /// - Throws: Unexpected setup, admission or release failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true], [false, true])
    func contradictoryHashesKeepPossibleDebit(_ combined: Bool, _ reverse: Bool) async throws {
        let store = Store(), id = RateLimitIdentity()
        let a = route(id, "a"), b = route(id, "b"), c = route(id, "c")
        try await learn(store, a, "H", limit: 2, remaining: 1, reset: 10)
        try await learn(store, b, "J", limit: 2, remaining: 1, reset: 20)
        let token = try await grant(store, c, at: .init())
        let fields = repeated("X-RateLimit-Bucket", reverse ? ["J", "H"] : ["H", "J"], combined: combined)
            + [HTTPHeader(name: "X-RateLimit-Remaining", value: "9"),
               HTTPHeader(name: "X-RateLimit-Reset-After", value: "1")]
        try await store.complete(token, status: 200, headers: fields, now: .init())
        let hReset = Instant(offset: .seconds(10)), jReset = Instant(offset: .seconds(20))
        let early = Instant(offset: .seconds(2))
        #expect(try await retry(store, a, at: early) == hReset)
        #expect(try await retry(store, b, at: early) == jReset)
        #expect(try await retry(store, c, at: early) == jReset)
        #expect(try await retry(store, route(id, "c", major: "other"), at: early) == nil)
        #expect(try await retry(store, a, at: hReset) == nil)
        #expect(try await retry(store, b, at: hReset) == jReset)
        #expect(try await retry(store, c, at: hReset) == jReset)
        #expect(try await retry(store, c, at: jReset) == nil)
        await expectSettled(store)
    }
}
