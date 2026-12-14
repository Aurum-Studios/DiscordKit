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

    /// Retires a whole major and its hints by holding four two-row claims in one eight-row partition.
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
        let store = Store(policy: .init(maximumMetadata: 8))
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
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0 && snapshot.metadataCount <= 8)
    }

    /// A stale hash cannot confine a late zero to the named bucket while another is plausible.
    /// - Parameter status: Both invalid statuses and the explicit rejection control.
    /// - Throws: Admission, observation or recovery failure in the original partition.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429])
    func lateZeroOutlastsSiblingResets(_ status: Int) async throws {
        let store = Store(policy: .init(maximumMetadata: 8, reservationLifetime: .seconds(1)))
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
}
