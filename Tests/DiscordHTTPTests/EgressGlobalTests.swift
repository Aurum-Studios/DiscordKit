// File: Tests/DiscordHTTPTests/EgressGlobalTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
import Synchronization
@testable import DiscordHTTP

/// Deterministic outbound-IP global admission, independent of credential-global and invalid-response scopes.
/// Every owned reservation is completed or released without sockets, credentials, wall-clock waits or sleeps.
@Suite struct EgressGlobalTests {
    /// Explicit IP-global admission requires an egress before allocating ownership or metadata.
    /// Defaults retain the existing credential-global behavior and redacted diagnostic contract.
    /// - Throws: Unexpected valid admission failures fail the test; invalid scope errors are asserted.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func requestDefaultsAndRequiredEgress() async throws {
        let identity = RateLimitIdentity(), now = ManualClock.Instant()
        let normal = RateLimitRequest(identity: identity, route: "GET /normal")
        #expect(normal.usesGlobalLimit && !normal.usesEgressGlobalLimit)
        let explicit = RateLimitRequest(identity: identity, route: "GET /private-route", egress: UUID(), usesEgressGlobalLimit: true)
        #expect(explicit.usesEgressGlobalLimit && explicit != normal)
        #expect(!explicit.description.contains("private-route"))
        #expect(!explicit.debugDescription.contains("private-route"))
        #expect(Mirror(reflecting: explicit).children.count == 1)
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        for global in [false, true] {
            await #expect(throws: RateLimitFailure.invalidRequest) {
                try await store.reserve(.init(identity: identity, route: "GET /invalid", usesGlobalLimit: global,
                    usesEgressGlobalLimit: true), now: now)
            }
        }
        #expect(await store.snapshot().activeCount == 0)
        #expect(await store.snapshot().metadataCount == 0)
    }

    /// Different webhook identities sharing one IP consume one startup allowance, with independent IP/bot/exempt scopes.
    /// Completion/release clears all concurrency so the entire next one-second allowance becomes available.
    /// - Throws: Unexpected admission, refusal or cleanup failures fail the test.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func startupBudgetSharesEgressAndSeparatesOtherScopes() async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(initialGlobalRequestsPerSecond: 2))
        let now = ManualClock.Instant(), egress = UUID(), identity = RateLimitIdentity()
        let first = try await Self.admit(store, request: .init(identity: identity, route: "POST /first", egress: egress,
            usesEgressGlobalLimit: true), now: now)
        let second = try await Self.admit(store, request: .init(identity: .init(), route: "POST /second", egress: egress,
            usesEgressGlobalLimit: true), now: now)
        try await Self.expectBlocked(store, request: .init(identity: .init(), route: "POST /third", egress: egress,
            usesEgressGlobalLimit: true), now: now, until: now.advanced(by: .seconds(1)))
        let bot = try await Self.admit(store, request: .init(identity: identity, route: "GET /bot", egress: egress), now: now)
        let independent = try await Self.admit(store, request: .init(identity: identity, route: "POST /other-ip", egress: UUID(),
            usesEgressGlobalLimit: true), now: now)
        let exempt = try await Self.admit(store, request: .init(identity: identity, route: "POST /interaction", egress: egress,
            usesGlobalLimit: false, usesEgressGlobalLimit: true), now: now)
        for token in [first, second, bot, independent, exempt] { try await store.release(token, outcome: .uncertain, now: now) }
        #expect(await store.snapshot().activeCount == 0)
        let later = now.advanced(by: .seconds(1))
        let nextA = try await Self.admit(store, request: .init(identity: .init(), route: "POST /next-a", egress: egress,
            usesEgressGlobalLimit: true), now: later)
        let nextB = try await Self.admit(store, request: .init(identity: .init(), route: "POST /next-b", egress: egress,
            usesEgressGlobalLimit: true), now: later)
        for token in [nextA, nextB] { try await store.release(token, outcome: .notSent, now: later) }
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Competing independent credentials cannot double-spend one IP window across actor suspension points.
    /// - Throws: Unexpected contender or cleanup failures fail the test; all task-group children are joined.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func concurrentCredentialIdentitiesShareAtomicIPAllowance() async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(initialGlobalRequestsPerSecond: 3))
        let now = ManualClock.Instant(), egress = UUID()
        let admitted = try await withThrowingTaskGroup(of: RateLimitReservation<ManualClock.Instant>?.self) { group in
            for index in 0..<20 {
                group.addTask {
                    let request = RateLimitRequest(identity: .init(), route: "POST /concurrent/\(index)", egress: egress,
                        usesEgressGlobalLimit: true)
                    if case .admitted(let token) = try await store.reserve(request, now: now) { return token }
                    return nil
                }
            }
            var result: [RateLimitReservation<ManualClock.Instant>] = []
            for try await token in group { if let token { result.append(token) } }
            return result
        }
        #expect(admitted.count == 3)
        #expect(await store.snapshot().activeCount == 3)
        #expect(await store.snapshot().metadataCount == 4)
        for token in admitted { try await store.release(token, outcome: .uncertain, now: now) }
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Body/header global 429 evidence blocks every token on the same IP while preserving credential and other-IP limits.
    /// Relative body/header delays compose conservatively and the restriction expires at its inclusive boundary.
    /// - Parameter source: Body flag, X-RateLimit-Global header or global scope header.
    /// - Throws: Unexpected admission, observation or cleanup failures fail the test.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["body", "header", "scope"])
    func globalRejectionUsesIPScope(source: String) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let now = ManualClock.Instant(), egress = UUID(), identity = RateLimitIdentity()
        let first = try await Self.admit(store, request: .init(identity: identity, route: "POST /limited", egress: egress,
            usesEgressGlobalLimit: true), now: now)
        var headers: [HTTPHeader] = [.init(name: "Retry-After", value: "3")]
        if source == "header" { headers.append(.init(name: "x-RATELIMIT-global", value: "TRUE")) }
        if source == "scope" { headers.append(.init(name: "X-RateLimit-Scope", value: "global")) }
        try await store.complete(first, status: 429, headers: headers, retryAfter: .seconds(2), global: source == "body", now: now)
        let rotated = RateLimitRequest(identity: .init(), route: "POST /rotated", egress: egress, usesEgressGlobalLimit: true)
        try await Self.expectBlocked(store, request: rotated, now: now, until: now.advanced(by: .seconds(3)))
        let bot = try await Self.admit(store, request: .init(identity: identity, route: "GET /bot", egress: egress), now: now)
        let otherIP = try await Self.admit(store, request: .init(identity: identity, route: "POST /other", egress: UUID(),
            usesEgressGlobalLimit: true), now: now)
        let exempt = try await Self.admit(store, request: .init(identity: identity, route: "POST /callback", egress: egress,
            usesGlobalLimit: false, usesEgressGlobalLimit: true), now: now)
        for token in [bot, otherIP, exempt] { try await store.release(token, outcome: .notSent, now: now) }
        let deadline = now.advanced(by: .seconds(3))
        let resumed = try await Self.admit(store, request: rotated, now: deadline)
        try await store.release(resumed, outcome: .notSent, now: deadline)
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Bot and IP scopes remain separate. An exempt reporting operation does not debit
    /// either startup budget, but its explicit global 429 restricts the selected scope.
    /// Later exempt operations still bypass global admission while retaining route limits.
    /// - Throws: Unexpected admission/observation/cleanup failures fail the test.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func credentialGlobalAndInteractionExemptionRemainIndependent() async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(initialGlobalRequestsPerSecond: 1))
        let now = ManualClock.Instant(), egress = UUID(), identity = RateLimitIdentity()
        let bot = try await Self.admit(store, request: .init(identity: identity, route: "GET /bot", egress: egress), now: now)
        try await store.complete(bot, status: 429, headers: [], retryAfter: .seconds(5), global: true, now: now)
        let webhook = try await Self.admit(store, request: .init(identity: identity, route: "POST /token", egress: egress,
            usesEgressGlobalLimit: true), now: now)
        try await store.release(webhook, outcome: .notSent, now: now)
        try await Self.expectBlocked(store, request: .init(identity: identity, route: "GET /other-bot"), now: now,
            until: now.advanced(by: .seconds(5)))

        let exemptStore = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(initialGlobalRequestsPerSecond: 1))
        let request = RateLimitRequest(identity: identity, route: "POST /callback", egress: egress,
            usesGlobalLimit: false, usesEgressGlobalLimit: true)
        let exempt = try await Self.admit(exemptStore, request: request, now: now)
        try await exemptStore.complete(exempt, status: 429, headers: [], retryAfter: .seconds(5), global: true, now: now)
        let normal = try await Self.admit(exemptStore, request: .init(identity: identity, route: "GET /normal", egress: egress), now: now)
        try await exemptStore.release(normal, outcome: .uncertain, now: now)
        let ip = RateLimitRequest(identity: identity, route: "POST /ordinary-token", egress: egress,
                                  usesEgressGlobalLimit: true)
        try await Self.expectBlocked(exemptStore, request: ip, now: now, until: now.advanced(by: .seconds(5)))
        try await Self.expectBlocked(exemptStore, request: request, now: now, until: now.advanced(by: .seconds(5)))
        let resumed = try await Self.admit(exemptStore, request: ip, now: now.advanced(by: .seconds(5)))
        try await exemptStore.release(resumed, outcome: .notSent, now: now.advanced(by: .seconds(5)))
        #expect(await store.snapshot().activeCount == 0)
        #expect(await exemptStore.snapshot().activeCount == 0)
    }

    /// A typed interaction may skip ordinary credential-global quota, but an explicit
    /// 429 it reports still restricts normal siblings on the same shared authority.
    /// - Throws: Unexpected ownership, response or recovery failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func exemptReporterPropagatesExplicitGlobalRejection() async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(initialGlobalRequestsPerSecond: 1))
        let now = ManualClock.Instant(), identity = RateLimitIdentity()
        let callback = RateLimitRequest(identity: identity, route: "POST /callback", usesGlobalLimit: false)
        let source = try await Self.admit(store, request: callback, now: now)
        try await store.complete(source, status: 429, headers: [], retryAfter: .seconds(30), global: true, now: now)
        let sibling = RateLimitRequest(identity: identity, route: "GET /bot")
        try await Self.expectBlocked(store, request: sibling, now: now, until: now.advanced(by: .seconds(30)))
        let independent = try await Self.admit(store, request: .init(identity: .init(), route: "GET /other"), now: now)
        try await store.release(independent, outcome: .notSent, now: now)
        let otherCallback = try await Self.admit(store, request: .init(identity: identity, route: "POST /other-callback",
                                                                        usesGlobalLimit: false), now: now)
        try await store.release(otherCallback, outcome: .notSent, now: now)
        let recovered = try await Self.admit(store, request: sibling, now: now.advanced(by: .seconds(30)))
        try await store.release(recovered, outcome: .notSent, now: now.advanced(by: .seconds(30)))
        #expect(await store.snapshot().activeCount == 0)
    }

    /// A globally exempt request reserves room for an explicit 429 restriction without
    /// consuming ordinary global quota. One fewer row rejects before admission.
    /// - Parameter outbound: Select the IP-global response row instead of credential-global.
    /// - Throws: Unexpected exact-cap admission or response-retention failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func exemptGlobalResponseFitsExactMetadataCap(_ outbound: Bool) async throws {
        let required = outbound ? 4 : 3
        let now = ManualClock.Instant(), id = RateLimitIdentity(), ip = UUID()
        let source = RateLimitRequest(identity: id, route: "POST /exempt", egress: outbound ? ip : nil,
                                      usesGlobalLimit: false, usesEgressGlobalLimit: outbound)
        for capacity in [required - 1, required] {
            let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: capacity))
            if capacity < required {
                await #expect(throws: RateLimitFailure.metadataFull) {
                    _ = try await store.reserve(source, now: now)
                }
                #expect(await store.snapshot().activeCount == 0)
                continue
            }
            let token = try await Self.admit(store, request: source, now: now)
            let before = await store.snapshot()
            #expect(before.metadataCount + before.reservedMetadataCount == required)
            try await store.complete(token, status: 429, headers: [
                .init(name: "X-RateLimit-Bucket", value: "response")
            ], retryAfter: .seconds(30), global: true, now: now)
            let sibling = RateLimitRequest(identity: outbound ? .init() : id, route: "GET /normal",
                                           egress: outbound ? ip : nil, usesEgressGlobalLimit: outbound)
            try await Self.expectBlocked(store, request: sibling, now: now,
                                         until: now.advanced(by: .seconds(30)))
            let after = await store.snapshot()
            #expect(after.activeCount == 0 && after.reservedMetadataCount == 0 && after.metadataCount <= required)
        }
    }

    /// Route refusal retains its earlier IP debit but releases concurrency, allowing the entire next IP window.
    /// - Throws: Unexpected reserve, refusal or cleanup failures fail the test.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func routeRefusalRetainsDebitAndClearsEgressConcurrency() async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(initialGlobalRequestsPerSecond: 2))
        let now = ManualClock.Instant(), egress = UUID()
        let request = RateLimitRequest(identity: .init(), route: "POST /same-route", egress: egress, usesEgressGlobalLimit: true)
        let first = try await Self.admit(store, request: request, now: now)
        try await store.release(first, outcome: .notSent, now: now)
        try await Self.expectBlocked(store, request: request, now: now, until: now.advanced(by: .seconds(1)))
        try await Self.expectBlocked(store, request: .init(identity: .init(), route: "POST /fresh", egress: egress,
            usesEgressGlobalLimit: true), now: now, until: now.advanced(by: .seconds(1)))
        #expect(await store.snapshot().activeCount == 0)
        let later = now.advanced(by: .seconds(1))
        var tokens: [RateLimitReservation<ManualClock.Instant>] = []
        for suffix in ["a", "b"] {
            tokens.append(try await Self.admit(store, request: .init(identity: .init(), route: "POST /later-\(suffix)",
                egress: egress, usesEgressGlobalLimit: true), now: later))
        }
        for token in tokens { try await store.release(token, outcome: .uncertain, now: later) }
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Success, both release outcomes and inclusive expired completion/release clear IP concurrency without refunds.
    /// Unknown tokens cannot release a second time, and stale response headers cannot grant fresh allowance.
    /// - Parameter outcome: One normal or expired ownership terminal path.
    /// - Throws: Unexpected reserve/cleanup failures fail the test; expired/unknown failures are asserted.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["complete", "not-sent", "uncertain", "expired-complete", "expired-release"])
    func terminalOwnershipPathsDoNotLeakOrRefund(outcome: String) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(reservationLifetime: .milliseconds(100),
            initialGlobalRequestsPerSecond: 1))
        let now = ManualClock.Instant(), egress = UUID()
        let request = RateLimitRequest(identity: .init(), route: "POST /terminal", egress: egress, usesEgressGlobalLimit: true)
        let token = try await Self.admit(store, request: request, now: now)
        switch outcome {
        case "complete":
            // A route's larger learned allowance cannot replenish the independently consumed IP budget.
            try await store.complete(token, status: 200, headers: [
                .init(name: "X-RateLimit-Limit", value: "100"),
                .init(name: "X-RateLimit-Remaining", value: "99"),
                .init(name: "X-RateLimit-Reset-After", value: "0.1")
            ], now: now)
        case "expired-complete":
            try await store.complete(token, status: 429, headers: [], retryAfter: .seconds(100), global: true, now: token.expiresAt)
        case "expired-release":
            await #expect(throws: RateLimitFailure.reservationExpired) {
                try await store.release(token, outcome: .uncertain, now: token.expiresAt)
            }
        default: try await store.release(token, outcome: outcome == "not-sent" ? .notSent : .uncertain, now: now)
        }
        await #expect(throws: RateLimitFailure.unknownReservation) { try await store.release(token, outcome: .uncertain, now: now) }
        #expect(await store.snapshot().activeCount == 0)
        let fresh = RateLimitRequest(identity: .init(), route: "POST /fresh", egress: egress, usesEgressGlobalLimit: true)
        try await Self.expectBlocked(store, request: fresh, now: token.expiresAt, until: now.advanced(by: .seconds(1)))
        let later = outcome == "expired-complete" ? token.expiresAt.advanced(by: .seconds(100)) : now.advanced(by: .seconds(1))
        if outcome == "expired-complete" {
            try await Self.expectBlocked(store, request: fresh, now: later.advanced(by: .nanoseconds(-1)), until: later)
        }
        let next = try await Self.admit(store, request: fresh, now: later)
        try await store.release(next, outcome: .notSent, now: later)
        #expect(await store.snapshot().activeCount == 0)
    }

    /// An IP reservation needs a route, alias, IP-global row and invalid-response credit.
    /// - Throws: Unexpected valid reserve or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func predictablePressureLeavesAuthorityAvailable() async throws {
        let now = ManualClock.Instant()
        let request = RateLimitRequest(identity: .init(), route: "POST /bounded", egress: UUID(), usesEgressGlobalLimit: true)
        for cap in 1...3 {
            let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: cap))
            await #expect(throws: RateLimitFailure.metadataFull) { try await store.reserve(request, now: now) }
            let snapshot = await store.snapshot()
            #expect(snapshot.activeCount == 0 && snapshot.metadataCount == 0 && snapshot.reservedMetadataCount == 0)
            if cap >= 3 {
                let replacement = try await Self.admit(store, request: .init(identity: .init(), route: "POST /exempt",
                                                                             usesGlobalLimit: false), now: now)
                try await store.release(replacement, outcome: .notSent, now: now)
            }
        }
    }

    /// Two schedulers race for the final four entries after deduplicating their common major and IP.
    /// Reverse completion learns a shared block without sacrificing the independently tracked invalid count.
    /// - Throws: Unexpected denial or cleanup error at exact capacity.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func overlappingCompletionCredits() async throws {
        let policy = SchedulingPolicy(maximumMetadata: 8, invalidRequestThreshold: 1)
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: policy)
        let clock = ManualClock(), ip = UUID()
        let left = RateLimitCoordinator(clock: clock, store: store)
        let right = RateLimitCoordinator(clock: clock, store: store)
        let a = RateLimitRequest(identity: .init(), route: "POST /a", majorResource: "1", egress: ip,
                                 usesGlobalLimit: false)
        let b = RateLimitRequest(identity: .init(), route: "POST /b", majorResource: "1", egress: ip,
                                 usesGlobalLimit: false)
        async let first = left.acquire(a)
        async let second = right.acquire(b)
        let (one, two) = try await (first, second)
        let pending = await store.snapshot()
        #expect(pending.metadataCount + pending.reservedMetadataCount == 8)
        await #expect(throws: RateLimitFailure.metadataFull) {
            _ = try await store.reserve(.init(identity: .init(), route: "POST /other", usesGlobalLimit: false), now: clock.now)
        }
        let header = HTTPHeader(name: "X-RateLimit-Bucket", value: "opaque")
        try await right.complete(two, status: 429, headers: [header, .init(name: "X-RateLimit-Scope", value: "shared")],
                                 retryAfter: .seconds(5))
        try await left.complete(one, status: 401, headers: [header])
        let end = await store.snapshot()
        #expect(end.activeCount == 0 && end.metadataCount == 6 && end.reservedMetadataCount == 0)
        try await Self.expectBlocked(store, request: b, now: clock.now, until: clock.now.advanced(by: .seconds(5)))
        await left.close()
        await right.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// Cancellation at each suspension releases all credits while keeping already applied debits.
    /// - Parameter point: Last completed stage before synchronously cancelling the acquiring task.
    /// - Throws: Unexpected authority errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [RateLimitStage.acquiring, .prepared, .egressDebited, .routeDebited])
    func cancellationUnwindsClaims(_ point: RateLimitStage) async throws {
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 5)) { stage in
            if stage == point { withUnsafeCurrentTask { $0?.cancel() } }
        }
        let request = RateLimitRequest(identity: .init(), route: "POST /a", majorResource: "a", egress: UUID(),
                                       usesEgressGlobalLimit: true)
        let operation = Task { try await store.reserve(request, now: .init()) }
        await #expect(throws: CancellationError.self) { _ = try await operation.value }
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0)
        #expect(snapshot.metadataCount == (point == .routeDebited ? 2 : point == .egressDebited ? 1 : 0))
    }

    /// Reentrant observation between the final debit and grant must fence both competing schedulers.
    /// - Throws: Unexpected setup or release failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func observationInvalidatesUnpublishedGrant() async throws {
        let ready = TestBarrier(), resume = TestBarrier(), armed = Mutex(false)
        let now = ManualClock.Instant()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: 7)) { stage in
            if stage == .routeDebited && armed.withLock({ $0 }) {
                ready.open()
                try await resume.wait()
            }
        }
        let request = RateLimitRequest(identity: .init(), route: "POST /a", majorResource: "a", usesGlobalLimit: false)
        let first = try await Self.admit(store, request: request, now: now)
        armed.withLock { $0 = true }
        let other = RateLimitRequest(identity: .init(), route: "POST /b", majorResource: "a", usesGlobalLimit: false)
        let attempt = Task { try await store.reserve(other, now: now) }
        defer { resume.open(); attempt.cancel() }
        try await ready.wait()
        try await store.complete(first, status: 429, headers: [.init(name: "X-RateLimit-Scope", value: "shared"),
            .init(name: "X-RateLimit-Bucket", value: "shared")], retryAfter: .seconds(5), now: now)
        resume.open()
        guard case .retry = try await attempt.value else { Issue.record("Stale grant escaped"); return }
        try await Self.expectBlocked(store, request: other, now: now, until: now.advanced(by: .seconds(5)))
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0)
    }

    /// A 429 head arriving after debit but before publication invalidates that unpublished grant.
    /// - Throws: Unexpected setup, retry, observation or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pendingResponseInvalidatesUnpublishedGrant() async throws {
        let ready = TestBarrier(), resume = TestBarrier(), armed = Mutex(false)
        let now = ManualClock.Instant(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init()) { stage in
            if stage == .routeDebited && armed.withLock({ $0 }) {
                ready.open()
                try await resume.wait()
            }
        }
        let firstRequest = RateLimitRequest(identity: identity, route: "POST /first")
        let secondRequest = RateLimitRequest(identity: identity, route: "POST /second")
        let first = try await Self.admit(store, request: firstRequest, now: now)
        armed.withLock { $0 = true }
        let second = Task { try await store.reserve(secondRequest, now: now) }
        defer { resume.open(); second.cancel(); store.responseFence.finish(first.id) }
        try await ready.wait()
        store.responseFence.begin(first.id)
        resume.open()
        switch try await second.value {
        case .retry(let until): #expect(until > now)
        case .admitted(let grant):
            try await store.release(grant, outcome: .notSent, now: now)
            Issue.record("Grant published after the 429 head")
        }
        try await store.complete(first, status: 429, headers: [], retryAfter: .seconds(5),
                                 global: true, now: now)
        store.responseFence.finish(first.id)
        try await Self.expectBlocked(store, request: secondRequest,
                                     now: now.advanced(by: .seconds(2)), until: now.advanced(by: .seconds(5)))
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0)
    }

    /// A success without cross-credential restrictions cannot park an unrelated acquisition
    /// on an otherwise quiet manual clock. Shared 429 coverage uses the same interleaving above.
    /// - Throws: Unexpected admission or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func independentCompletionDoesNotParkForeignRead() async throws {
        let ready = TestBarrier(), resume = TestBarrier(), armed = Mutex(false)
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init()) { stage in
            if stage == .routeDebited && armed.withLock({ $0 }) {
                ready.open()
                try await resume.wait()
            }
        }
        let a = RateLimitRequest(identity: .init(), route: "GET /read", majorResource: "1")
        let b = RateLimitRequest(identity: .init(), route: a.route, majorResource: a.majorResource)
        let now = ManualClock.Instant()
        let owner = try await Self.admit(store, request: a, now: now)
        armed.withLock { $0 = true }
        let foreign = Task { try await store.reserve(b, now: now) }
        defer { resume.open(); foreign.cancel() }
        try await ready.wait()
        try await store.complete(owner, status: 200, headers: [.init(name: "X-RateLimit-Remaining", value: "99")], now: now)
        resume.open()
        guard case .admitted(let token) = try await foreign.value else {
            Issue.record("Unrelated success invalidated the foreign grant"); return
        }
        try await store.release(token, outcome: .notSent, now: now)
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Losing an observation after transport must disable both the observing and independent users.
    /// - Throws: Unexpected admission errors before the injected storage failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func lostObservationDisablesSharedAuthority() async throws {
        let clock = ManualClock()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init()) { stage in
            if stage == .observing { throw TestSupportFailure.scripted("observation unavailable") }
        }
        let first = RateLimitCoordinator(clock: clock, store: store)
        let other = RateLimitCoordinator(clock: clock, store: store)
        let token = try await first.acquire(.init(identity: .init(), route: "POST /lost", egress: UUID(),
                                                  usesEgressGlobalLimit: true))
        await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
            try await first.complete(token, status: 429, headers: [], global: true)
        }
        try clock.advance(by: .seconds(86_400))
        for scheduler in [first, other] {
            await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                _ = try await scheduler.acquire(.init(identity: .init(), route: "GET /unrelated"))
            }
            await scheduler.close()
        }
        let snapshot = await store.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.reservedMetadataCount == 0)
    }

    /// Cancellation before reservation allocates nothing; cancellation exactly during IP-window allocation releases both actors.
    /// A test instant triggers cancellation synchronously at the one-second IP reset calculation, without scheduler races.
    /// - Throws: Unexpected admission/cleanup failures fail the test; cooperative cancellation and retained debit are asserted.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cancellationBeforeAndAfterIPDebitCleansUp() async throws {
        let store = InProcessRateLimitStore<EgressCancellationInstant>(policy: .init(initialGlobalRequestsPerSecond: 1))
        let egress = UUID()
        let request = RateLimitRequest(identity: .init(), route: "POST /cancelled", egress: egress, usesEgressGlobalLimit: true)
        let before = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await store.reserve(request, now: .init())
        }
        await #expect(throws: CancellationError.self) { try await before.value }
        let initial = await store.snapshot()
        #expect(initial.activeCount == 0 && initial.metadataCount == 0)
        let during = Task {
            do {
                _ = try await store.reserve(request, now: .init(cancelAtOneSecondAdvance: true))
                return false
            } catch is CancellationError { return true }
        }
        #expect(try await during.value)
        #expect(await store.snapshot().activeCount == 0)
        switch try await store.reserve(.init(identity: .init(), route: "POST /another", egress: egress,
            usesEgressGlobalLimit: true), now: .init()) {
        case .retry(let instant): #expect(instant.offset >= .seconds(1))
        case .admitted(let token):
            Issue.record("Cancellation must not refund IP debit")
            try await store.release(token, outcome: .uncertain, now: .init())
        }
        guard case .admitted(let next) = try await store.reserve(.init(identity: .init(), route: "POST /after-reset",
            egress: egress, usesEgressGlobalLimit: true), now: .init(offset: .seconds(1))) else {
            Issue.record("Cancellation leaked IP concurrency"); return
        }
        try await store.release(next, outcome: .notSent, now: .init(offset: .seconds(1)))
        #expect(await store.snapshot().activeCount == 0)
    }

    /// Requires an immediately eligible owned token while leaving its terminal cleanup with the test.
    /// - Parameters:
    ///   - store: Independent scenario authority with finite budgets.
    ///   - request: Exact expected eligible identity/route/IP scopes.
    ///   - now: Explicit virtual time shared by all contenders.
    /// - Returns: Single-use reservation requiring completion/release.
    /// - Throws: Store failures or a recorded failed requirement if admission is unexpectedly refused.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private static func admit(_ store: InProcessRateLimitStore<ManualClock.Instant>, request: RateLimitRequest,
                              now: ManualClock.Instant) async throws -> RateLimitReservation<ManualClock.Instant> {
        guard case .admitted(let token) = try await store.reserve(request, now: now) else {
            Issue.record("Expected eligible reservation")
            throw RateLimitFailure.coordinatorUnavailable
        }
        return token
    }

    /// Asserts a blocked scope and cleans up an unexpected admission to avoid leaking test ownership.
    /// - Parameters:
    ///   - store: Scenario authority with a known consumed or rejected budget.
    ///   - request: Scope that must remain ineligible.
    ///   - now: Virtual attempt time before reset.
    ///   - minimum: Earliest permissible reset; conservative later retry values are accepted.
    /// - Throws: Unexpected store or cleanup failures fail the test.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private static func expectBlocked(_ store: InProcessRateLimitStore<ManualClock.Instant>, request: RateLimitRequest,
                                      now: ManualClock.Instant, until minimum: ManualClock.Instant) async throws {
        switch try await store.reserve(request, now: now) {
        case .retry(let instant): #expect(instant >= minimum && instant > now)
        case .admitted(let token):
            Issue.record("Expected blocked reservation")
            try await store.release(token, outcome: .uncertain, now: now)
        }
    }
}

/// Scenario-local virtual instant whose optional synchronous cancellation targets the IP-window calculation.
/// The flag affects test execution only; equality/ordering use offset so all instants share one virtual domain.
private struct EgressCancellationInstant: InstantProtocol {
    let offset: Duration
    let cancelAtOneSecondAdvance: Bool

    /// Constructs an explicit virtual time and optional one-second-advance cancellation hook.
    /// - Parameters:
    ///   - offset: Duration from this scenario's origin, zero by default.
    ///   - cancelAtOneSecondAdvance: True cancels only the current task during a one-second advance; default false.
    init(offset: Duration = .zero, cancelAtOneSecondAdvance: Bool = false) {
        self.offset = offset; self.cancelAtOneSecondAdvance = cancelAtOneSecondAdvance
    }

    /// Computes a new virtual instant and optionally cancels the current logical reservation task.
    /// - Parameter duration: Exact relative advance; one second identifies IP-global startup reset construction.
    /// - Returns: New offset in the same domain, retaining the deterministic hook.
    func advanced(by duration: Duration) -> Self {
        if cancelAtOneSecondAdvance && duration == .seconds(1) { withUnsafeCurrentTask { $0?.cancel() } }
        return .init(offset: offset + duration, cancelAtOneSecondAdvance: cancelAtOneSecondAdvance)
    }

    /// Computes the exact signed relative distance in the virtual domain.
    /// - Parameter other: Destination instant; the execution-only cancellation flag does not affect time.
    /// - Returns: Destination offset minus this offset.
    func duration(to other: Self) -> Duration { other.offset - offset }

    /// Compares virtual positions independently of test execution hooks.
    /// - Parameters:
    ///   - lhs: First instant.
    ///   - rhs: Second instant in the same scenario domain.
    /// - Returns: True exactly when both offsets are equal.
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.offset == rhs.offset }

    /// Orders virtual positions independently of test execution hooks.
    /// - Parameters:
    ///   - lhs: Candidate earlier instant.
    ///   - rhs: Candidate later instant.
    /// - Returns: True exactly when the first offset precedes the second.
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.offset < rhs.offset }
}
