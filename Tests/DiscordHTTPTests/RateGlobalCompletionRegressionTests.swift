// copyright:begin
// File: Tests/DiscordHTTPTests/RateGlobalCompletionRegressionTests.swift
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

/// Exercises shared rate authority with delayed submission and separately owned coordinators.
@Suite(.timeLimit(.minutes(1))) struct RateGlobalCompletionRegressionTests {
    /// Selects the authority and whether a competing lookup rolls its window before completion.
    enum Scope: CaseIterable, Sendable {
        case bot, botWithProbe, outboundIP, outboundIPWithProbe
    }

    /// A completed POST that crossed the global reset retains its debit until the current window ends.
    /// - Parameters:
    ///   - delay: Milliseconds between the first admission and submission.
    ///   - scope: Bot credential or shared IP, optionally with an intervening matching lookup.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [999, 1_000, 1_100], Scope.allCases)
    func successfulCompletionCarriesGlobalDebit(delay: Int, scope: Scope) async throws {
        let outbound = scope == .outboundIP || scope == .outboundIPWithProbe
        let intervening = scope == .botWithProbe || scope == .outboundIPWithProbe
        let clock = ManualClock()
        let policy = SchedulingPolicy(reservationLifetime: .seconds(10), initialGlobalRequestsPerSecond: 1)
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: policy)
        let first = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let second = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let firstIdentity = RateLimitIdentity()
        let secondIdentity = outbound ? RateLimitIdentity() : firstIdentity
        let ip = outbound ? UUID() : nil
        let credential = outbound ? Credential.none : .bot(try BotToken("global-test"))
        let authentication: AuthenticationPolicy = outbound ? .none : .bot
        let a = try Endpoint(method: "POST", path: ["first"], authentication: authentication, decode: { $0 })
        let b = try Endpoint(method: "POST", path: ["second"], authentication: authentication, decode: { $0 })
        let matching = RateLimitRequest(identity: secondIdentity, route: "POST " + b.route, egress: ip,
                                        usesEgressGlobalLimit: outbound)
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            if intervening {
                switch try await store.reserve(matching, now: clock.now) {
                case .retry: break
                case .admitted(let token):
                    try await store.release(token, outcome: .notSent, now: clock.now)
                    Issue.record("A live first POST lost its current global debit")
                }
            }
            return HTTPResponse(status: 200)
        }, { _ in HTTPResponse(status: 200) }])
        let timing = RESTTiming(sink: { sample in
            if sample.phase == .construction { try! clock.advance(by: .milliseconds(delay)) }
        })
        let clientA = RESTClient(credential: credential, identity: firstIdentity, transport: peer, coordinator: first,
                                 clock: clock, egress: ip, phaseTiming: timing)
        let clientB = RESTClient(credential: credential, identity: secondIdentity, transport: peer, coordinator: second,
                                 clock: clock, egress: ip)
        _ = try await clientA.execute(a)
        let start = clock.now
        let firstSafe = delay < 1_000 ? ManualClock.Instant(offset: .seconds(1)) : start.advanced(by: .seconds(1))
        let waiter = Task { try await clientB.execute(b, deadline: firstSafe.advanced(by: .seconds(1))) }
        do {
            // Wait for a transport arrival or a registered authority retry before moving virtual time.
            for _ in 0..<20_000 {
                if await peer.executionCount > 1 { break }
                if await second.snapshot().parkedAttemptCount == 1 { break }
                try Task.checkCancellation()
                await Task.yield()
            }
            let sent = await peer.executionCount
            #expect(sent == 1, "Two POSTs sent at the same instant")
            if sent == 1 {
                try await #require(second.snapshot().parkedAttemptCount == 1)
                try clock.advance(by: start.duration(to: max(firstSafe, start.advanced(by: policy.fairnessInterval))))
            }
            _ = try await waiter.value
        } catch {
            waiter.cancel()
            _ = await waiter.result
            await first.close()
            await second.close()
            throw error
        }
        #expect(await peer.executionCount == 2)
        #expect(await store.snapshot().activeCount == 0)
        await first.close()
        await second.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// Forces an identity, major, and egress onto separately selected partitions, then cancels
    /// immediately after each partial claim. No response capacity or concurrency may leak.
    /// - Parameter stopAfter: Number of distinct partition claims granted before cancellation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [1, 2, 3])
    func splitPartialClaimCancels(stopAfter: Int) async throws {
        let cases = Mutex(0)
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 24)) { stage in
            if stage == .prepared {
                let count = cases.withLock { value in
                    value += 1
                    return value
                }
                if count == stopAfter { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        let identity = try #require((0..<4096).lazy.map { _ in RateLimitIdentity() }.first { Self.index($0, 3) == 0 })
        let major = try #require((0..<4096).lazy.map { "major-\($0)" }.first { Self.index($0, 3) == 1 })
        let ip = try #require((0..<4096).lazy.map { _ in UUID() }.first { Self.index($0, 3) == 2 })
        let request = RateLimitRequest(identity: identity, route: "POST /split", majorResource: major,
                                       egress: ip, usesEgressGlobalLimit: true)
        let now = ManualClock.Instant()
        let task = Task { try await store.reserve(request, now: now) }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(cases.withLock { $0 } == stopAfter)
        let cancelled = await store.snapshot()
        #expect(cancelled.activeCount == 0 && cancelled.metadataCount == 0 && cancelled.reservedMetadataCount == 0)
        guard case .admitted(let grant) = try await store.reserve(request, now: now) else {
            Issue.record("Partial acquisition leaked capacity")
            return
        }
        try await store.complete(grant, status: 429, headers: [.init(name: "X-RateLimit-Scope", value: "shared")],
                                 retryAfter: .seconds(1), global: false, now: now)
        #expect(await store.snapshot().activeCount == 0)
        #expect(await store.snapshot().reservedMetadataCount == 0)
    }

    /// Holds separate identity and egress claims at one below, exactly at and one above their
    /// response budget. Pressure in either partition must refuse before transport permission.
    /// - Parameter egressCredits: Four, five or six route/alias credits, plus one
    ///   response-only global credit while the exempt padding claims remain active.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [4, 5, 6])
    func splitCapacityThreshold(egressCredits: Int) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 18))
        let id = try #require((0..<4096).lazy.map { _ in RateLimitIdentity() }.first { Self.index($0, 2) == 0 })
        let other = try #require((0..<4096).lazy.map { _ in RateLimitIdentity() }.first { Self.index($0, 2) == 1 })
        let major = try #require((0..<4096).lazy.map { "major-\($0)" }.first { Self.index($0, 2) == 1 })
        let ip = try #require((0..<4096).lazy.map { _ in UUID() }.first { Self.index($0, 2) == 1 })
        let now = ManualClock.Instant()
        var held: [RateLimitReservation<ManualClock.Instant>] = []
        // Six identity-side pad credits plus one shared response-only global pin
        // leave exactly two rows for the candidate's route and alias in partition zero.
        for (identity, occupancy) in [(id, 6), (other, egressCredits)] {
            for spin in 0..<((occupancy + 1) / 2) {
                let padding = RateLimitRequest(identity: identity, route: "POST /held/\(spin)", usesGlobalLimit: false)
                guard case .admitted(let token) = try await store.reserve(padding, now: now) else {
                    throw TestSupportFailure.scripted("Padding was not admitted")
                }
                if spin == 0 && occupancy.isMultiple(of: 2) == false {
                    try await store.release(token, outcome: .notSent, now: now)
                } else {
                    held.append(token)
                }
            }
        }
        let candidate = RateLimitRequest(identity: id, route: "POST /split", majorResource: major,
                                         egress: ip, usesEgressGlobalLimit: true)
        if egressCredits == 6 {
            await #expect(throws: RateLimitFailure.metadataFull) { _ = try await store.reserve(candidate, now: now) }
        } else {
            guard case .admitted(let token) = try await store.reserve(candidate, now: now) else {
                throw TestSupportFailure.scripted("Exact completion credits were not admitted")
            }
            let usage = await store.snapshot()
            #expect(usage.metadataCount + usage.reservedMetadataCount == 13 + egressCredits)
            try await store.complete(token, status: 429, headers: [
                .init(name: "X-RateLimit-Bucket", value: "split"),
                .init(name: "X-RateLimit-Scope", value: "shared")
            ], retryAfter: .seconds(5), global: false, now: now)
        }
        for token in held { try await store.release(token, outcome: .notSent, now: now) }
        let joined = await store.snapshot()
        #expect(joined.activeCount == 0 && joined.reservedMetadataCount == 0)
    }

    /// Reproduces the store's local partition mapping without assuming seeded Swift hash values.
    private static func index<Key: Hashable>(_ key: Key, _ partitions: Int) -> Int {
        Int(UInt(bitPattern: key.hashValue) % UInt(partitions))
    }
}
