// copyright:begin
// File: Tests/DiscordHTTPTests/RateTurnoverTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordCore
import DiscordLogging
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordHTTP

/// Exercises a single production authority over many synthetic credential and resource lifetimes.
@Suite struct RateTurnoverTests {
    /// Shared bucket metadata makes learned versus provisional storage observable.
    static let bucket = HTTPHeader(name: "X-RateLimit-Bucket", value: "offline")
    /// One observed unit is enough to mark a budget as learned.
    static let remaining = HTTPHeader(name: "X-RateLimit-Remaining", value: "1")
    /// A one-second reset expires before the next response in the churn experiment.
    static let reset = HTTPHeader(name: "X-RateLimit-Reset-After", value: "1")

    /// Checks all four header shapes at one minute per fresh interaction identity.
    /// - Parameter shape: Presence of a bucket hash, remaining allowance, both or neither.
    /// - Throws: Unexpected admission and transport failures, including any uncertain outcome.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["both", "bucket", "remaining", "neither"])
    func callbackTurnover(_ shape: String) async throws {
        let headers = [shape == "both" || shape == "bucket" ? Self.bucket : nil,
                       shape == "both" || shape == "remaining" ? Self.remaining : nil,
                       shape == "neither" ? nil : Self.reset].compactMap { $0 }
        try await DiscordLog.$loggerFactory.withValue({ name in
            var logger = Logger(label: name)
            logger.logLevel = .critical
            return logger
        }) {
            try await callbacks(headers: headers, count: 6_144, cap: 4_096)
        }
    }

    /// Replays the original three-slot cadence with explicit receipt expiry and legacy idle reclamation.
    /// - Parameter known: Whether the caller retained the original 900-second token deadline.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func tinyCadence(known: Bool) async throws {
        try await callbacks(headers: [Self.bucket, Self.remaining, Self.reset], count: 20, cap: 3, known: known)
    }

    /// Requires one wire confirmation per eligible command and no leaked ordering or response owners.
    /// - Parameters:
    ///   - headers: Unmodified scripted response metadata.
    ///   - count: Exact number of fresh callback identities.
    ///   - cap: Store capacity, including response credits.
    ///   - known: Supply the original token expiry instead of the legacy nil hint.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func callbacks(headers: [HTTPHeader], count: Int, cap: Int, known: Bool = false) async throws {
        let clock = ManualClock()
        let rates = RateLimitCoordinator(clock: clock, policy: .init(maximumMetadata: cap))
        let step: ScriptedHTTPTransport.Step = { _ in HTTPResponse(status: 204, headers: headers) }
        let http = try ScriptedHTTPTransport(steps: Array(repeating: step, count: count), maximumSteps: count)
        var ok = 0, full = 0
        for i in 1...count {
            let token = try InteractionToken("offline-review-\(i)")
            let rest = RESTClient(credential: .interaction(token), identity: RateLimitIdentity(),
                                  transport: http, coordinator: rates, clock: clock)
            let response = try InteractionEndpoints.createResponse(interactionID: .init(rawValue: UInt64(i)),
                token: token, response: .deferredMessage(ephemeral: true), interactionType: .applicationCommand)
            do {
                let now = clock.now
                _ = try await rest.execute(response, deadline: now.advanced(by: .seconds(3)),
                                           interactionExpiresAt: known ? now.advanced(by: .seconds(900)) : nil)
                ok += 1
            } catch RateLimitFailure.metadataFull {
                full += 1
            }
            try clock.advance(by: .seconds(60))
        }
        let s = await rates.snapshot(), calls = await http.executionCount
        print("headers=\(headers.count) confirmed=\(ok) denied=\(full) posts=\(calls) retained=\(s.metadataCount)")
        // A three-entry partition holds one known token until second 900. Nil permits idle reclamation.
        let expected = known && cap == 3 ? 2 : count
        #expect(ok == expected && full == count - expected && calls == expected)
        #expect(s.metadataCount <= cap && s.reservedMetadataCount == 0)
        await rates.close()
        #expect(s.queuedCount == 0 && s.activeCount == 0 && s.orderedOperationsCount == 0 && clock.pendingSleepCount == 0)
    }

    /// A short-lived token cannot make a longer outstanding route restriction disappear.
    /// - Throws: Unexpected setup, admission or cleanup errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func allLiveThenExpiry() async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock, policy: .init(maximumMetadata: 5))
        let headers = [Self.bucket, HTTPHeader(name: "X-RateLimit-Remaining", value: "0"),
                       HTTPHeader(name: "X-RateLimit-Reset-After", value: "10")]
        let step: ScriptedHTTPTransport.Step = { _ in HTTPResponse(status: 204, headers: headers) }
        let peer = try ScriptedHTTPTransport(steps: [step, step, step])
        for index in 1...4 {
            if index == 3 { try clock.advance(by: .seconds(9)) }
            if index == 4 { try clock.advance(by: .seconds(1)) }
            let token = try InteractionToken("live-\(index)")
            let client = RESTClient(credential: .interaction(token), identity: .init(), transport: peer,
                                    coordinator: rates, clock: clock)
            let endpoint = try InteractionEndpoints.createResponse(interactionID: .init(rawValue: UInt64(index)),
                token: token, response: .deferredMessage(ephemeral: true))
            let expiry = clock.now.advanced(by: .seconds(2))
            if index == 3 {
                await #expect(throws: RateLimitFailure.metadataFull) {
                    try await client.execute(endpoint, deadline: nil, interactionExpiresAt: expiry)
                }
                #expect(await peer.executionCount == 2)
            } else {
                _ = try await client.execute(endpoint, deadline: nil, interactionExpiresAt: expiry)
            }
        }
        #expect(await peer.executionCount == 3)
        await rates.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// A discarded hint cannot let an unknown sibling probe while a related send is unresolved or depleted.
    /// - Throws: Unexpected authority or cleanup errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func conservativeRediscovery() async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 8))
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let a = RateLimitRequest(identity: identity, route: "GET /a", majorResource: "one", usesGlobalLimit: false)
        let b = RateLimitRequest(identity: identity, route: "GET /b", majorResource: "one", usesGlobalLimit: false)
        let c = RateLimitRequest(identity: identity, route: "GET /c", majorResource: "two", usesGlobalLimit: false)
        for request in [a, b, c] {
            let token = try await rates.acquire(request)
            try await rates.complete(token, status: 200, headers: [Self.bucket, Self.remaining, Self.reset])
        }
        try clock.advance(by: .seconds(1))
        // Force the first learned groups through retirement, then spend the entire partition.
        let pressure = try await rates.acquire(.init(identity: .init(), route: "GET /pressure",
                                                      majorResource: "cold", egress: UUID()))
        let second = try await rates.acquire(.init(identity: .init(), route: "GET /other", usesGlobalLimit: false))
        try await rates.release(pressure, outcome: .uncertain)
        try await rates.release(second, outcome: .notSent)
        try clock.advance(by: .seconds(1))
        let first = try await rates.acquire(a)
        guard case .retry = try await store.reserve(b, now: clock.now) else {
            Issue.record("Parallel sibling probe escaped"); return
        }
        let unrelated = try await rates.acquire(c)
        try await rates.release(unrelated, outcome: .uncertain)
        try await rates.complete(first, status: 429, headers: [Self.bucket], retryAfter: .seconds(5))
        guard case .retry(let retry) = try await store.reserve(b, now: clock.now) else {
            Issue.record("Depleted sibling allowed a send"); return
        }
        #expect(retry >= clock.now.advanced(by: .seconds(5)))
        try clock.advance(by: .seconds(5))
        let next = try await rates.acquire(b)
        try await rates.release(next, outcome: .notSent)
        await rates.close()
        #expect(await store.snapshot().activeCount == 0)
    }

    /// The original deadline applies across distinct routes and follow-ups on the same opaque identity.
    /// - Parameter capacity: Force a sweep during the follow-up or leave ample idle room.
    /// - Throws: Unexpected setup or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [3, 4_096])
    func earlierReceiptWins(_ capacity: Int) async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock, policy: .init(maximumMetadata: capacity))
        let token = try InteractionToken("original")
        let peer = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 204) }])
        let client = RESTClient(credential: .interaction(token), identity: .init(), transport: peer,
                                coordinator: rates, clock: clock)
        let expiry = clock.now.advanced(by: .seconds(900))
        _ = try await client.execute(InteractionEndpoints.createResponse(interactionID: .init(rawValue: 1),
            token: token, response: .deferredMessage(ephemeral: true)), deadline: nil, interactionExpiresAt: expiry)
        try clock.advance(by: .seconds(900))
        let next = try InteractionEndpoints.deleteOriginalResponse(applicationID: .init(rawValue: 1), token: token)
        await #expect(throws: RateLimitFailure.deadlineExceeded) {
            try await client.execute(next, deadline: nil, interactionExpiresAt: expiry.advanced(by: .seconds(900)))
        }
        await #expect(throws: RateLimitFailure.invalidRequest) {
            try await client.execute(ChannelEndpoints.get(channelID: .init(rawValue: 1)), deadline: nil,
                                     interactionExpiresAt: expiry.advanced(by: .seconds(900)))
        }
        #expect(await peer.executionCount == 1)
        await rates.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// A token cutoff stops new writes while an already submitted callback retains its response budget.
    /// - Throws: Unexpected admission, response, deadline or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func submittedCallbackCompletesAfterTokenCutoff() async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock)
        let entered = TestBarrier(), finish = TestBarrier()
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            entered.open()
            try await finish.wait()
            return HTTPResponse(status: 204)
        }])
        let token = try InteractionToken("cutoff")
        let client = RESTClient(credential: .interaction(token), identity: .init(),
                                transport: peer, coordinator: rates, clock: clock)
        let endpoint = try InteractionEndpoints.createResponse(interactionID: .init(rawValue: 1),
            token: token, response: .deferredMessage(ephemeral: true))
        let tokenCutoff = clock.now.advanced(by: .seconds(1))
        let responseDeadline = clock.now.advanced(by: .seconds(5))
        let operation = Task {
            try await client.execute(endpoint, deadline: responseDeadline, interactionExpiresAt: tokenCutoff)
        }
        do {
            try await entered.wait()
            try clock.advance(by: .seconds(1))
            finish.open()
            _ = try await operation.value
            await #expect(throws: RateLimitFailure.deadlineExceeded) {
                try await client.execute(endpoint, deadline: responseDeadline, interactionExpiresAt: tokenCutoff)
            }
            #expect(await peer.executionCount == 1)
        } catch {
            finish.open()
            operation.cancel()
            _ = await operation.result
            await rates.close()
            throw error
        }
        await rates.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// A send cutoff does not discard a complete response received under the original store lease.
    /// - Throws: Unexpected grant, observation or token-reuse failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func tokenCutoffKeepsTimelyObservation() async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let identity = RateLimitIdentity()
        let request = RateLimitRequest(identity: identity, route: "POST /callback", usesGlobalLimit: false)
        let start = ManualClock.Instant(), cutoff = start.advanced(by: .seconds(1))
        guard case .admitted(let grant) = try await store.reserve(request, now: start,
                                                                   interactionExpiresAt: cutoff) else {
            throw TestSupportFailure.scripted("Initial interaction was refused")
        }
        #expect(grant.expiresAt == cutoff)
        try await store.complete(grant, status: 200, headers: [Self.bucket, Self.remaining, Self.reset], now: cutoff)
        #expect(await store.snapshot().activeCount == 0)
        await #expect(throws: RateLimitFailure.deadlineExceeded) {
            _ = try await store.reserve(request, now: cutoff,
                                        interactionExpiresAt: cutoff.advanced(by: .seconds(900)))
        }
    }

    /// An unresolved send still owns its group after a reset. A joined uncertain send must consume
    /// an allowance in that new window even when no competing caller refreshed the row first.
    /// - Throws: Unexpected preflight or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func unresolvedAcrossReset() async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 3))
        let now = ManualClock.Instant(), later = now.advanced(by: .seconds(2))
        let a = RateLimitRequest(identity: .init(), route: "POST /a", usesGlobalLimit: false)
        let b = RateLimitRequest(identity: .init(), route: "POST /b", usesGlobalLimit: false)
        guard case .admitted(let token) = try await store.reserve(a, now: now) else {
            Issue.record("No initial permission"); return
        }
        await #expect(throws: RateLimitFailure.metadataFull) { _ = try await store.reserve(b, now: later) }
        try await store.release(token, outcome: .uncertain, now: later)
        guard case .retry(let horizon) = try await store.reserve(a, now: later) else {
            Issue.record("A delayed uncertain effect was refunded"); return
        }
        #expect(horizon >= later.advanced(by: .seconds(1)))
        guard case .admitted(let next) = try await store.reserve(b, now: horizon) else {
            Issue.record("No recovery after the carried debit expired"); return
        }
        try await store.release(next, outcome: .notSent, now: horizon)
    }

    /// Two shard schedulers share the last rows through global, invalid and resource restrictions.
    /// - Parameter scope: The independently owned block under pressure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["global", "shared", "invalid"])
    func crossShardPressure(scope: String) async throws {
        let clock = ManualClock(), ip = UUID(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 7,
            invalidRequestThreshold: 1, invalidRequestWindow: .seconds(5)))
        let shards = (0..<2).map { _ in RateLimitCoordinator(clock: clock, store: store) }
        let request = RateLimitRequest(identity: identity, route: "GET /one", majorResource: "a", egress: ip)
        let granted = try await shards[0].acquire(request)
        try await shards[0].complete(granted, status: scope == "invalid" ? 403 : 429,
                                    headers: [Self.bucket, .init(name: "X-RateLimit-Scope", value: scope)],
                                    retryAfter: .seconds(5))
        for _ in 0..<12 {
            try clock.advance(by: .milliseconds(300))
            let independent = try await shards[1].acquire(.init(identity: .init(), route: "GET /other", usesGlobalLimit: false))
            try await shards[1].complete(independent, status: 200, headers: [Self.bucket,
                .init(name: "X-RateLimit-Reset-After", value: "0.1")])
        }
        let blocked = RateLimitRequest(identity: scope == "global" ? identity : .init(), route: "GET /two",
                                       majorResource: scope == "shared" ? "a" : "", egress: scope == "invalid" ? ip : nil)
        guard case .retry(let horizon) = try await store.reserve(blocked, now: clock.now) else {
            Issue.record("Restriction lost during turnover"); return
        }
        #expect(horizon.offset >= .seconds(5))
        try clock.advance(by: .seconds(2))
        let fresh = try await shards[1].acquire(blocked)
        try await shards[1].release(fresh, outcome: .notSent)
        for shard in shards { await shard.close() }
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.metadataCount <= 7 && snapshot.reservedMetadataCount == 0)
    }

    /// When a route changes its learned hash after retirement, a stale sibling hint cannot prove
    /// independence from the newly depleted bucket.
    /// - Throws: Unexpected admission or cleanup failures at the exact single-partition cap.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func hashChangeAfterRetirementFencesSibling() async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 11))
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let a = RateLimitRequest(identity: identity, route: "GET /first", majorResource: "one", usesGlobalLimit: false)
        let b = RateLimitRequest(identity: identity, route: "GET /second", majorResource: "one", usesGlobalLimit: false)
        for request in [a, b] {
            let grant = try await rates.acquire(request)
            try await rates.complete(grant, status: 200, headers: [Self.bucket, Self.remaining, Self.reset])
        }
        try clock.advance(by: .seconds(1))
        var held: [RateLimitReservation<ManualClock.Instant>] = []
        for index in 1...3 {
            held.append(try await rates.acquire(.init(identity: .init(), route: "POST /pressure/\(index)",
                                                      usesGlobalLimit: false)))
        }
        for grant in held { try await rates.release(grant, outcome: .notSent) }
        try clock.advance(by: .seconds(1))
        let changed = try await rates.acquire(a)
        try await rates.complete(changed, status: 429, headers: [.init(name: "X-RateLimit-Bucket", value: "changed")],
                                 retryAfter: .seconds(5))
        switch try await store.reserve(b, now: clock.now) {
        case .admitted(let token):
            try await store.release(token, outcome: .notSent, now: clock.now)
            Issue.record("An obsolete grouping hint bypassed a depleted sibling")
        case .retry(let horizon): #expect(horizon >= clock.now.advanced(by: .seconds(5)))
        }
        await rates.close()
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Crosses the 256th channel boundary without disabling unrelated identities after expiry.
    /// - Parameter distinct: Rotate major resources or keep the same channel throughout.
    /// - Throws: Unexpected execution or authority errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func stableMajorTurnover(distinct: Bool) async throws {
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let step: ScriptedHTTPTransport.Step = { request in
            let value = #"{"id":"\#(request.url.lastPathComponent)","type":0}"#
            return HTTPResponse(status: 200, headers: [
                .init(name: "X-RateLimit-Bucket", value: "channel-read"),
                .init(name: "X-RateLimit-Limit", value: "2"),
                .init(name: "X-RateLimit-Remaining", value: "1"),
                .init(name: "X-RateLimit-Reset-After", value: "1")],
                body: try RequestBody(bytes: Data(value.utf8), contentType: "application/json").makeStream())
        }
        let http = try ScriptedHTTPTransport(steps: Array(repeating: step, count: 300))
        let rest = RESTClient(credential: .bot(try BotToken("offline")), identity: .init(), transport: http,
                              coordinator: coordinator, clock: clock)
        var completed = 0, full = 0, closed = 0
        for i in 1...300 {
            let channel = ChannelID(rawValue: distinct ? UInt64(i) : 1)
            do {
                let value = try await rest.execute(ChannelEndpoints.get(channelID: channel))
                try #require(value.id == channel)
                completed += 1
            } catch RateLimitFailure.metadataFull { full += 1 }
              catch RateLimitFailure.coordinatorUnavailable { closed += 1 }
            try clock.advance(by: .seconds(60))
        }
        try clock.advance(by: .seconds(86400))
        var other = "admitted"
        do {
            let reservation = try await coordinator.acquire(.init(identity: .init(), route: "GET /elsewhere"))
            try await coordinator.release(reservation, outcome: .notSent)
        } catch RateLimitFailure.coordinatorUnavailable { other = "unavailable" }
        let s = await coordinator.snapshot()
        let requests = await http.executionCount
        print("distinct=\(distinct) success=\(completed) requests=\(requests) refused=\(full) closed=\(closed)")
        #expect(completed == 300 && requests == 300 && other == "admitted")
        #expect(s.activeCount == 0 && s.reservedMetadataCount == 0 && s.metadataCount <= 4096)
        await coordinator.close()
        #expect(clock.pendingSleepCount == 0)
    }
}
