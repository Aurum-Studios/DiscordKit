// copyright:begin
// File: Tests/DiscordHTTPTests/RateRetiredAliasRegressionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordTestSupport
import DiscordTransport
import Testing
@testable import DiscordHTTP

/// Exercises alias rediscovery in a single partition without relying on the process hash seed.
@Suite struct RateRetiredAliasRegressionTests {
    /// Terminal outcomes of a sibling probe after its old alias may have been retired.
    enum Observation: CaseIterable, Sendable {
        case absent, malformed, emptyBucket, blankBucket, uncertain, confirmed
    }

    /// Keeps a possible sibling debit through the learned bucket's reset, then admits it again.
    /// - Parameters:
    ///   - pressure: Zero preserves aliases, three cold claims retain hints and four discard hints.
    ///   - observation: Peer evidence for the last sibling send, or uncertainty after it joined.
    /// - Throws: Unexpected authority errors or early refusal during scenario setup.
    @Test(arguments: [0, 3, 4], Observation.allCases)
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func missingSiblingObservationCannotRefundLearnedQuota(pressure: Int, observation: Observation) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 12))
        let identity = RateLimitIdentity()
        let routeA = RateLimitRequest(identity: identity, route: "POST /a", majorResource: "one",
                                      usesGlobalLimit: false)
        let routeB = RateLimitRequest(identity: identity, route: "POST /b", majorResource: "one",
                                      usesGlobalLimit: false)
        let other = RateLimitRequest(identity: identity, route: routeA.route, majorResource: "two",
                                      usesGlobalLimit: false)
        let zero = ManualClock.Instant()
        let one = zero.advanced(by: .seconds(1))
        let two = zero.advanced(by: .seconds(2))
        let three = zero.advanced(by: .seconds(3))
        let reset = zero.advanced(by: .seconds(32))
        let bucket = HTTPHeader(name: "X-RateLimit-Bucket", value: "H")
        let limit = HTTPHeader(name: "X-RateLimit-Limit", value: "2")
        let remaining = HTTPHeader(name: "X-RateLimit-Remaining", value: "1")
        for route in [routeA, routeB] {
            let grant = try await admit(store, route, at: zero)
            try await store.complete(grant, status: 200, headers: [bucket, limit, remaining,
                .init(name: "X-RateLimit-Reset-After", value: "1")], now: zero)
        }
        let retiredSibling = RateLimitRequest(identity: identity, route: "POST /retired", majorResource: "one",
                                               usesGlobalLimit: false)
        let older = try await admit(store, retiredSibling, at: zero)
        try await store.complete(older, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "K"), limit, remaining,
            .init(name: "X-RateLimit-Reset-After", value: "1")], now: zero)
        var held: [RateLimitReservation<ManualClock.Instant>] = []
        for index in 0..<pressure {
            let request = RateLimitRequest(identity: .init(), route: "POST /pressure/\(index)",
                                           usesGlobalLimit: false)
            held.append(try await admit(store, request, at: one))
        }
        for grant in held { try await store.release(grant, outcome: .notSent, now: one) }

        let learned = try await admit(store, routeA, at: two)
        try await store.complete(learned, status: 200, headers: [bucket, limit, remaining,
            .init(name: "X-RateLimit-Reset-After", value: "30")], now: two)
        let sibling = try await admit(store, routeB, at: two)
        switch observation {
        case .absent:
            try await store.complete(sibling, status: 200, headers: [], now: two)
        case .malformed:
            try await store.complete(sibling, status: 200, headers: [
                .init(name: "X-RateLimit-Remaining", value: "malformed")], now: two)
        case .emptyBucket, .blankBucket:
            try await store.complete(sibling, status: 200, headers: [
                .init(name: "X-RateLimit-Bucket", value: observation == .emptyBucket ? "" : " \t "),
                .init(name: "X-RateLimit-Remaining", value: "malformed")], now: two)
        case .uncertain:
            try await store.release(sibling, outcome: .uncertain, now: two)
        case .confirmed:
            try await store.complete(sibling, status: 200, headers: [bucket,
                .init(name: "X-RateLimit-Remaining", value: "0")], now: two)
        }

        switch try await store.reserve(routeA, now: three) {
        case .retry(let horizon):
            #expect(horizon >= reset)
        case .admitted(let grant):
            Issue.record("Allowed a new send against the learned bucket before the possible sibling debit expired")
            try await store.release(grant, outcome: .notSent, now: three)
        }

        let independent = try await admit(store, other, at: three)
        try await store.release(independent, outcome: .notSent, now: three)
        let recovered = try await admit(store, routeA, at: reset)
        try await store.release(recovered, outcome: .notSent, now: reset)
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0 && snapshot.metadataCount <= 12)
    }

    /// A late hash retains the probe's possible debit through the original sibling window.
    /// A timely hash establishes a different bucket and releases that sibling restriction.
    /// - Parameter late: Deliver a 429 at inclusive expiry, or confirm the second hash before expiry.
    /// - Throws: Unexpected authority errors, blocked setup or failed recovery.
    @Test(arguments: [false, true])
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func rediscoveredHashRequiresTimelyConfirmation(late: Bool) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 12,
            reservationLifetime: .seconds(1)))
        let identity = RateLimitIdentity()
        let a = RateLimitRequest(identity: identity, route: "POST /a", majorResource: "1", usesGlobalLimit: false)
        let b = RateLimitRequest(identity: identity, route: "POST /b", majorResource: "1", usesGlobalLimit: false)
        let c = RateLimitRequest(identity: identity, route: "POST /c", majorResource: "1", usesGlobalLimit: false)
        let zero = ManualClock.Instant()
        let one = zero.advanced(by: .seconds(1))
        let two = zero.advanced(by: .seconds(2))
        let three = zero.advanced(by: .seconds(3))
        let four = zero.advanced(by: .seconds(4))
        let reset = zero.advanced(by: .seconds(32))
        let h = HTTPHeader(name: "X-RateLimit-Bucket", value: "H")
        let j = HTTPHeader(name: "X-RateLimit-Bucket", value: "J")
        let limit = HTTPHeader(name: "X-RateLimit-Limit", value: "2")
        let remaining = HTTPHeader(name: "X-RateLimit-Remaining", value: "1")
        let short = HTTPHeader(name: "X-RateLimit-Reset-After", value: "1")
        for request in [a, b] {
            let grant = try await admit(store, request, at: zero)
            try await store.complete(grant, status: 200, headers: [h, limit, remaining, short], now: zero)
        }
        let retiredSibling = RateLimitRequest(identity: identity, route: "POST /retired", majorResource: "1",
                                               usesGlobalLimit: false)
        let older = try await admit(store, retiredSibling, at: zero)
        try await store.complete(older, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "K"), limit, remaining, short], now: zero)
        var pressure: [RateLimitReservation<ManualClock.Instant>] = []
        for index in 0..<4 {
            pressure.append(try await admit(store, .init(identity: .init(), route: "POST /pressure/\(index)",
                                                           usesGlobalLimit: false), at: one))
        }
        for grant in pressure { try await store.release(grant, outcome: .notSent, now: one) }

        let first = try await admit(store, a, at: two)
        try await store.complete(first, status: 200, headers: [h, limit, remaining,
            .init(name: "X-RateLimit-Reset-After", value: "30")], now: two)
        let disjoint = try await admit(store, c, at: two)
        try await store.complete(disjoint, status: 200, headers: [j, limit, remaining, short], now: two)
        let probe = try await admit(store, b, at: two)
        if late {
            try await store.complete(probe, status: 429, headers: [j], retryAfter: .seconds(1), now: three)
            switch try await store.reserve(a, now: four) {
            case .retry(let horizon):
                #expect(horizon >= reset)
            case .admitted(let grant):
                Issue.record("Stale hash migration discarded the probe's possible debit against the older bucket")
                try await store.release(grant, outcome: .notSent, now: four)
            }
            let recovered = try await admit(store, a, at: reset)
            try await store.release(recovered, outcome: .notSent, now: reset)
        } else {
            try await store.complete(probe, status: 200, headers: [j,
                .init(name: "X-RateLimit-Remaining", value: "0"),
                .init(name: "X-RateLimit-Reset-After", value: "5")], now: two)
            let eligible = try await admit(store, a, at: four)
            try await store.release(eligible, outcome: .notSent, now: four)
        }
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0 && snapshot.metadataCount <= 12)
    }

    /// A hinted probe may have spent a sibling whose reset is extended after the probe
    /// settles and before a cross-major response withdraws the original hint.
    /// - Parameters:
    ///   - uncertain: Settle without a response instead of with a hash-free response.
    ///   - counted: Include one remaining in the overlapping extension.
    /// - Throws: Unexpected metadata, grant or cleanup failure.
    @Test(arguments: [false, true], [false, true])
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func withdrawnHintKeepsLaterSiblingReset(uncertain: Bool, counted: Bool) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 14))
        let id = RateLimitIdentity()
        let ax = RateLimitRequest(identity: id, route: "POST /a", majorResource: "x", usesGlobalLimit: false)
        let ay = RateLimitRequest(identity: id, route: "POST /a", majorResource: "y", usesGlobalLimit: false)
        let by = RateLimitRequest(identity: id, route: "POST /b", majorResource: "y", usesGlobalLimit: false)
        let cx = RateLimitRequest(identity: id, route: "POST /c", majorResource: "x", usesGlobalLimit: false)
        let zero = ManualClock.Instant()
        let one = zero.advanced(by: .seconds(1))
        let two = zero.advanced(by: .seconds(2))
        let three = zero.advanced(by: .seconds(3))
        let four = zero.advanced(by: .seconds(4))
        let end = zero.advanced(by: .seconds(34))
        let seed = try await admit(store, ax, at: zero)
        try await store.complete(seed, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "H"),
            .init(name: "X-RateLimit-Limit", value: "2"),
            .init(name: "X-RateLimit-Remaining", value: "1"),
            .init(name: "X-RateLimit-Reset-After", value: "1")], now: zero)
        let retiredSibling = RateLimitRequest(identity: id, route: "POST /retired", majorResource: "x",
                                               usesGlobalLimit: false)
        let older = try await admit(store, retiredSibling, at: zero)
        try await store.complete(older, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "K"),
            .init(name: "X-RateLimit-Limit", value: "2"),
            .init(name: "X-RateLimit-Remaining", value: "1"),
            .init(name: "X-RateLimit-Reset-After", value: "1")], now: zero)
        var pressure = [RateLimitReservation<ManualClock.Instant>]()
        for index in 0..<4 {
            pressure.append(try await admit(store, .init(identity: .init(), route: "POST /pad/\(index)",
                                                      usesGlobalLimit: false), at: one))
        }
        for token in pressure { try await store.release(token, outcome: .notSent, now: one) }
        for (request, remaining) in [(ay, 4), (by, 3)] {
            let token = try await admit(store, request, at: two)
            try await store.complete(token, status: 200, headers: [
                .init(name: "X-RateLimit-Bucket", value: "H"),
                .init(name: "X-RateLimit-Limit", value: "5"),
                .init(name: "X-RateLimit-Remaining", value: String(remaining)),
                .init(name: "X-RateLimit-Reset-After", value: "30")], now: two)
        }
        let learned = try await admit(store, cx, at: two)
        try await store.complete(learned, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "J"),
            .init(name: "X-RateLimit-Limit", value: "3"),
            .init(name: "X-RateLimit-Remaining", value: "2"),
            .init(name: "X-RateLimit-Reset-After", value: "10")], now: two)
        let overlapping = try await admit(store, cx, at: two)
        let hinted = try await admit(store, ax, at: three)
        if uncertain { try await store.release(hinted, outcome: .uncertain, now: three) }
        else { try await store.complete(hinted, status: 200, headers: [], now: three) }
        var extensionFields = [HTTPHeader(name: "X-RateLimit-Bucket", value: "J"),
                               .init(name: "X-RateLimit-Limit", value: "3"),
                               .init(name: "X-RateLimit-Reset-After", value: "30")]
        if counted { extensionFields.append(.init(name: "X-RateLimit-Remaining", value: "1")) }
        try await store.complete(overlapping, status: 200, headers: extensionFields, now: four)
        let withdraw = try await admit(store, by, at: four.advanced(by: .milliseconds(200)))
        try await store.complete(withdraw, status: 200, headers: [
            .init(name: "X-RateLimit-Bucket", value: "J"),
            .init(name: "X-RateLimit-Limit", value: "5"),
            .init(name: "X-RateLimit-Remaining", value: "2"),
            .init(name: "X-RateLimit-Reset-After", value: "29")], now: four.advanced(by: .milliseconds(200)))
        switch try await store.reserve(cx, now: .init(offset: .milliseconds(12_100))) {
        case .retry(let until): #expect(until == end)
        case .admitted(let token):
            Issue.record("The withdrawn hint refunded a possible spend before J's extended reset")
            try await store.release(token, outcome: .notSent, now: .init(offset: .milliseconds(12_100)))
        }
        let otherMajor = RateLimitRequest(identity: id, route: "POST /c", majorResource: "z", usesGlobalLimit: false)
        let independent = try await admit(store, otherMajor, at: .init(offset: .milliseconds(12_100)))
        try await store.release(independent, outcome: .notSent, now: .init(offset: .milliseconds(12_100)))
        let recovered = try await admit(store, cx, at: end)
        try await store.release(recovered, outcome: .notSent, now: end)
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0 && snapshot.metadataCount <= 14)
    }

    /// Obtains a required setup or recovery grant without sleeping or automatically retrying.
    /// - Throws: An authority error or a test requirement failure for an unexpected wait.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func admit(_ store: InProcessRateLimitStore<ManualClock.Instant>, _ request: RateLimitRequest,
                       at now: ManualClock.Instant) async throws -> RateLimitReservation<ManualClock.Instant> {
        let result = try await store.reserve(request, now: now)
        let token: RateLimitReservation<ManualClock.Instant>?
        if case .admitted(let admitted) = result { token = admitted }
        else { token = nil }
        return try #require(token)
    }
}
