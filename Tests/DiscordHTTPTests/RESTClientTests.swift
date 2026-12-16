// File: Tests/DiscordHTTPTests/RESTClientTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordHTTP

/// End-to-end HTTP policy tests use finite scripts and virtual time; no credentials or Discord requests.
@Suite(.timeLimit(.minutes(1)))
struct RESTClientTests {
    /// A grant can expire inside a construction hook or a synchronous upload factory.
    /// - Parameters:
    ///   - milliseconds: One tick before expiry, equality or one tick late.
    ///   - factory: Advance during body opening instead of the construction observer.
    /// - Throws: Unexpected construction, delivery or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [999, 1_000, 1_001], [false, true])
    func grantExpiresAtHandoff(_ milliseconds: Int, _ factory: Bool) async throws {
        let clock = ManualClock(), counter = ResourceCounter()
        let rates = RateLimitCoordinator(clock: clock, policy: .init(reservationLifetime: .seconds(1)))
        let peer = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 204) }])
        let lease = await counter.acquire()
        let body = try RequestBody.stream(contentType: "application/json", maximumBytes: 1) {
            if factory { try clock.advance(by: .milliseconds(milliseconds)) }
            return try BodyStream(maximumChunkBytes: 1, next: { nil }, close: { await lease.release() })
        }
        let endpoint = try Endpoint(method: "POST", path: ["test"], authentication: .none,
                                    successStatuses: [204], body: body, retrySafety: .unsafe, decode: { $0 })
        let timing = RESTTiming(sink: { event in
            if !factory && event.phase == .construction { try! clock.advance(by: .milliseconds(milliseconds)) }
        })
        let client = RESTClient(credential: .none, identity: .init(), transport: peer, coordinator: rates,
                                clock: clock, phaseTiming: timing)
        let evidence = HTTPSubmissionEvidence()
        do {
            _ = try await client.executeSingleAttempt(endpoint, deadline: clock.now.advanced(by: .seconds(3)), evidence: evidence)
            #expect(milliseconds < 1_000)
        } catch {
            #expect(milliseconds >= 1_000)
            #expect(error as? RateLimitFailure == .reservationExpired)
        }
        let posts = await peer.executionCount
        #expect(posts == (milliseconds < 1_000 ? 1 : 0))
        #expect(evidence.snapshot() == (milliseconds < 1_000 ? .possiblySubmitted : .notSubmitted))
        #expect(await counter.snapshot().live == 0)
        let next = try await rates.acquire(.init(identity: .init(), route: "GET /other"))
        try await rates.release(next, outcome: .notSent)
        await rates.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// A submitted request may be rejected just after its permission expires. Both local queues
    /// must retain the shared restriction from receipt, without replay or an unavailable latch.
    /// - Throws: Unexpected admission or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func lateRejectionRestrictsBothCoordinators() async throws {
        let clock = ManualClock()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(reservationLifetime: .seconds(1)))
        let first = RateLimitCoordinator(clock: clock, store: store)
        let other = RateLimitCoordinator(clock: clock, store: store)
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            #expect(clock.now.offset == .milliseconds(999))
            try clock.advance(by: .milliseconds(2))
            return HTTPResponse(status: 429, headers: [.init(name: "X-RateLimit-Bucket", value: "common"),
                .init(name: "X-RateLimit-Scope", value: "shared"), .init(name: "Retry-After", value: "5")])
        }])
        let timing = RESTTiming(sink: { event in
            if event.phase == .construction { try! clock.advance(by: .milliseconds(999)) }
        })
        let client = RESTClient(credential: .none, identity: .init(), transport: peer, coordinator: first,
                                clock: clock, phaseTiming: timing)
        let endpoint = try Endpoint(method: "POST", path: ["late"], authentication: .none,
                                    majorParameter: "shared", retrySafety: .unsafe, decode: { $0 })
        do {
            _ = try await client.execute(endpoint)
            Issue.record("Accepted a rejected mutation")
        } catch { #expect((error as? APIResponseError)?.status == 429) }
        #expect(await peer.executionCount == 1)
        let probe = RateLimitRequest(identity: .init(), route: "POST /different", majorResource: "shared")
        let end = clock.now.advanced(by: .seconds(5))
        do {
            switch try await store.reserve(probe, now: clock.now) {
            case .retry(let until): #expect(until == end)
            case .admitted(let grant):
                try await store.release(grant, outcome: .notSent, now: clock.now)
                throw TestSupportFailure.scripted("Second coordinator bypassed the late shared restriction")
            }
            for queue in [first, other] {
                let allowed = try await queue.acquire(.init(identity: .init(), route: "GET /unrelated"))
                try await queue.release(allowed, outcome: .notSent)
                let waiting = Task {
                    let unexpected = try await queue.acquire(probe)
                    try await queue.release(unexpected, outcome: .notSent)
                }
                do {
                    try await waitForRESTEvent("shared restriction waiter") { await queue.snapshot().queuedCount == 1 }
                } catch {
                    waiting.cancel()
                    _ = await waiting.result
                    throw error
                }
                waiting.cancel()
                await #expect(throws: CancellationError.self) { try await waiting.value }
            }
            try clock.advance(by: .milliseconds(4_999))
            if case .admitted(let grant) = try await store.reserve(probe, now: clock.now) {
                try await store.release(grant, outcome: .notSent, now: clock.now)
                throw TestSupportFailure.scripted("Early eligibility")
            }
            try clock.advance(by: .milliseconds(1))
            let eligible = try await other.acquire(probe)
            try await other.release(eligible, outcome: .notSent)
        } catch {
            await first.close()
            await other.close()
            throw error
        }
        await first.close()
        await other.close()
        #expect(await store.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Repeated cancellation cannot undo an entered write or permit an unentered one.
    /// - Parameter cancelFirst: Which side wins the single-use transfer.
    /// - Throws: Unexpected transport permission failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [true, false])
    func cancellationAndHandoff(_ cancelFirst: Bool) async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock)
        let peer = HandoffPeer(cancelFirst: cancelFirst)
        let client = RESTClient(credential: .none, identity: .init(), transport: peer, coordinator: rates, clock: clock)
        let evidence = HTTPSubmissionEvidence()
        let endpoint = try Endpoint(method: "POST", path: ["effect"], authentication: .none, decode: { $0 })
        let task = Task {
            try await client.executeSingleAttempt(endpoint, deadline: clock.now.advanced(by: .seconds(3)), evidence: evidence)
        }
        try await peer.arrived.wait()
        task.cancel()
        task.cancel()
        peer.resume.open()
        do { _ = try await task.value; Issue.record("Cancelled exchange succeeded") }
        catch {
            if cancelFirst { #expect(error is CancellationError) }
            else if case DiscordError.unknownMutationOutcome = error {} else { Issue.record("Lost submission uncertainty") }
        }
        #expect(evidence.snapshot() == (cancelFirst ? .notSubmitted : .possiblySubmitted))
        #expect(await peer.posts == (cancelFirst ? 0 : 1))
        #expect(await rates.snapshot().activeCount == 0)
        await rates.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// A legacy conformer receives the earlier cutoff and cannot enter a spent or cancelled gate.
    /// - Throws: Unexpected setup or fallback execution failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func legacyGateIsSingleUse() async throws {
        let clock = ManualClock(), legacy = LegacyDeadlinePeer()
        let context = TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(5)))
        let request = HTTPRequest(method: "GET", url: URL(string: "https://example.invalid")!)
        let gate = HTTPSubmissionGate(context: context, expiresAt: clock.now.advanced(by: .seconds(1)))
        _ = try await legacy.execute(request, context: context, submission: gate)
        gate.cancel()
        #expect(gate.didBegin)
        await #expect(throws: TransportFailure.closed) {
            try await legacy.execute(request, context: context, submission: gate)
        }
        let cancelled = HTTPSubmissionGate(context: context)
        cancelled.cancel()
        cancelled.cancel()
        await #expect(throws: CancellationError.self) {
            try await legacy.execute(request, context: context, submission: cancelled)
        }
        #expect(await legacy.transfers == 1)
    }

    /// A parked non-global 429 retains A's FIFO partition without starving a three-second mutation.
    /// - Parameters:
    ///   - slots: Active exchange ceiling, independent of retained ordering owners.
    ///   - sameIdentity: Vary only the major on one credential, or also rotate the credential.
    /// - Throws: Unexpected execution, cleanup or fixture ordering error.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [1, 2], [false, true])
    func parkedMutationDoesNotOwnWire(_ slots: Int, _ sameIdentity: Bool) async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let rates = RateLimitCoordinator(clock: clock, policy: .init(maximumConcurrentRequests: slots,
                                                                    maximumConcurrentRequestsPerIdentity: 1))
        let events = MutationOrder()
        let reply: ScriptedHTTPTransport.Step = { request in
            let name = request.url.lastPathComponent
            await events.append(name)
            if name != "B" { #expect(clock.now.offset >= .seconds(5)) }
            if slots == 1 { #expect(await rates.snapshot().activeCount == 1) }
            return HTTPResponse(status: 204, headers: [.init(name: "X-RateLimit-Remaining", value: "1")])
        }
        let peer = try ScriptedHTTPTransport(steps: [{ request in
            #expect(request.url.lastPathComponent == "A")
            await events.append("A429")
            return HTTPResponse(status: 429, headers: [.init(name: "Retry-After", value: "5")])
        }, reply, reply, reply])
        let a = RESTClient(credential: .none, identity: identity, transport: peer, coordinator: rates, clock: clock)
        let b = RESTClient(credential: .none, identity: sameIdentity ? identity : .init(), transport: peer,
                           coordinator: rates, clock: clock)
        /// Builds distinct wire paths, sharing only the ordering key intended by this case.
        @Sendable func endpoint(_ name: String) throws -> Endpoint<Data> {
            try Endpoint(method: "POST", path: [name], route: "/items/{id}", authentication: .none,
                         successStatuses: [204], majorParameter: name == "B" ? "2" : "1", decode: { $0 })
        }
        // Structured children cancel and join on every failed observation before the scheduler closes.
        do {
            async let first = a.execute(endpoint("A"))
            try await waitForParking(rates, count: 1)
            async let second = a.execute(endpoint("A2"))
            try await waitForParking(rates, count: 2)
            let deadline = clock.now.advanced(by: .seconds(3))
            async let independent = b.execute(endpoint("B"), deadline: deadline)
            try await waitForRESTEvent("independent peer arrival or three parked waiters") {
                if await events.values.count > 1 { return true }
                let state = await rates.snapshot()
                return state.queuedCount == 3 && state.orderedOperationsCount == 1
            }
            if await events.values.count == 1 { try clock.advance(by: .seconds(3)) }
            do { _ = try await independent } catch { Issue.record("B missed its deadline") }
            #expect(await events.values == ["A429", "B"])
            try clock.advance(by: clock.now.duration(to: .init(offset: .milliseconds(4_999))))
            #expect(await peer.executionCount == 2)
            try clock.advance(by: .milliseconds(1))
            try await waitForRESTEvent("FIFO drain") { await events.values.count == 4 }
            _ = try await (first, second)
            let order = await events.values
            #expect(order == ["A429", "B", "A", "A2"])
        } catch {
            await rates.close()
            throw error
        }
        await rates.close()
        let state = await rates.snapshot()
        #expect(state.orderedOperationsCount == 0 && state.activeCount == 0 && state.queuedBytes == 0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Waits for exactly one parked retry plus any queued followers before advancing the manual clock.
    /// - Parameters:
    ///   - rates: The shared FIFO and wire scheduler.
    ///   - count: Number of expected pending registrations.
    ///   - active: Other held wire grants in the shared store.
    ///   - timeout: Real-time registration watchdog independent of the test clock.
    /// - Throws: Cancellation or a fixture error if the expected queue state never appears.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func waitForParking(_ rates: RateLimitCoordinator<ManualClock>, count: Int, active: Int = 0,
                                timeout: Duration = .seconds(5)) async throws {
        try await waitForRESTEvent("parked REST request", timeout: timeout) {
            let state = await rates.snapshot()
            return state.orderedOperationsCount == 1 && state.activeCount == active &&
                state.queuedCount == count && state.parkedAttemptCount == 1
        }
    }

    /// Forces the registration watchdog to fail while an actual retry is waiting, then verifies
    /// the structured child and its timer have joined without moving the virtual clock.
    /// - Throws: Unexpected scheduler setup, queue state or teardown errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func failedParkingObservationJoinsWaiter() async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock)
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 429, headers: [.init(name: "Retry-After", value: "5")])
        }])
        let client = RESTClient(credential: .none, identity: .init(), transport: peer, coordinator: rates, clock: clock)
        let endpoint = try Endpoint(method: "POST", path: ["park"], authentication: .none, decode: { $0 })
        var registered = false
        do {
            async let pending = client.execute(endpoint)
            try await waitForParking(rates, count: 1)
            registered = true
            try await waitForParking(rates, count: 2, timeout: .zero)
            _ = try await pending
            Issue.record("Missing registration went unnoticed")
        } catch TestSupportFailure.scripted("parked REST request") where registered {
            #expect(await peer.executionCount == 1)
        } catch {
            await rates.close()
            throw error
        }
        await rates.close()
        let state = await rates.snapshot()
        #expect(state.orderedOperationsCount == 0 && state.activeCount == 0 && state.queuedCount == 0)
        #expect(clock.now.offset == .zero && clock.pendingSleepCount == 0)
    }

    /// A typed initial response retains its own slot under ordinary saturation, but the same token's
    /// continuation and an arbitrary public control cannot use it. Both clients share one authority.
    /// - Throws: Unexpected configuration or admission failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func initialCapacityUnderOrdinaryLoad() async throws {
        let policy = try SchedulingPolicy(maximumConcurrentRequests: 2, reservedInitialRequests: 1)
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: policy), clock = ManualClock()
        let ordinary = RateLimitCoordinator(clock: clock, store: store)
        let initial = RateLimitCoordinator(clock: clock, store: store)
        let held = try await ordinary.acquire(.init(identity: .init(), route: "GET /load"))
        var released = false
        do {
            let step: ScriptedHTTPTransport.Step = { _ in HTTPResponse(status: 204) }
            let peer = try ScriptedHTTPTransport(steps: Array(repeating: step, count: 17))
            for index in 1...16 {
                let token = try InteractionToken("callback-\(index)")
                let endpoint = try InteractionEndpoints.createResponse(interactionID: .init(rawValue: UInt64(index)),
                    token: token, response: .deferredMessage(ephemeral: true))
                let client = RESTClient(credential: .interaction(token), identity: .init(), transport: peer,
                                        coordinator: initial, clock: clock)
                _ = try await client.execute(endpoint)
                if index == 16 {
                    let follow = RESTClient(credential: .interaction(token), identity: client.identity, transport: peer,
                                            coordinator: ordinary, clock: clock)
                    let continuation = try InteractionEndpoints.deleteOriginalResponse(applicationID: .init(rawValue: 1), token: token)
                    async let pending = follow.execute(continuation)
                    try await waitForParking(ordinary, count: 1, active: 1)
                    #expect(await peer.executionCount == 16)
                    try await ordinary.release(held, outcome: .notSent)
                    released = true
                    try clock.advance(by: policy.fairnessInterval)
                    try await waitForRESTEvent("continuation peer arrival") { await peer.executionCount == 17 }
                    _ = try await pending
                }
            }
            #expect(await peer.executionCount == 17)
        } catch {
            if !released { try? await ordinary.release(held, outcome: .notSent) }
            await initial.close()
            await ordinary.close()
            throw error
        }
        await initial.close()
        await ordinary.close()
        #expect(await store.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Verifies MainActor adoption, v10 routing, default library identification, bot auth, decoding and ownership.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @MainActor @Test func typedUserAndApplication() async throws {
        let transport = try ScriptedHTTPTransport(steps: [ { request in
            #expect(request.url.absoluteString == "https://discord.com/api/v10/users/@me")
            #expect(request.headers.filter { $0.name == "User-Agent" }.map(\.value) ==
                ["DiscordBot (https://github.com/CarsonAurum/DiscordKit, 2.0.0)"])
            #expect(request.headers.contains { $0.name == "Authorization" && $0.value == "Bot synthetic_token" })
            return try response("{\"id\":\"18446744073709551615\",\"username\":\"test\",\"discriminator\":\"0\",\"global_name\":null,\"avatar\":null}")
        }, { request in
            #expect(request.url.path == "/api/v10/applications/@me")
            return try response("{\"id\":\"1\",\"name\":\"test\",\"icon\":null,\"description\":\"\",\"bot_public\":true,\"bot_require_code_grant\":false,\"verify_key\":\"test\",\"team\":null}")
        } ])
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .bot(try BotToken("synthetic_token")), identity: RateLimitIdentity(),
            transport: transport, coordinator: coordinator, clock: clock)
        let user = try await client.execute(DiscordEndpoints.currentUser())
        #expect(user.id.rawValue == UInt64.max)
        #expect(user.username == "test")
        let app = try await client.execute(DiscordEndpoints.currentApplication())
        #expect(app.id.rawValue == 1)
        #expect(await coordinator.snapshot().activeCount == 0)
        #expect(String(reflecting: client) == "RESTClient(redacted)")
        #expect(client.customMirror.children.count == 1)
        await coordinator.close()
    }

    /// Keeps a caller-supplied identification value ahead of the library's versioned default.
    /// - Throws: Unexpected local request, header, decoding or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func explicitUserAgentOverridesDefault() async throws {
        let transport = try ScriptedHTTPTransport(steps: [{ request in
            #expect(request.headers.filter { $0.name == "User-Agent" }.map(\.value) == ["DiscordKit-Test/2.0"])
            return HTTPResponse(status: 204)
        }])
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .none, identity: .init(), transport: transport,
                                coordinator: coordinator, clock: clock, userAgent: "DiscordKit-Test/2.0")
        let endpoint = try Endpoint(method: "GET", path: ["custom"], authentication: .none,
                                    successStatuses: [204], decode: { $0 })
        _ = try await client.execute(endpoint)
        #expect(await transport.executionCount == 1)
        await coordinator.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// Preserves HTTP status, unknown Discord codes and nested error evidence without unsafe diagnostics.
    /// - Parameter status: Scripted 401/403/404/429/500/503 status exercising one nonretrying exchange.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 404, 429, 500, 503])
    func apiFailures(status: Int) async throws {
        let transport = try ScriptedHTTPTransport(steps: [{ _ in
            try response("{\"code\":987654,\"message\":\"synthetic_secret\",\"errors\":{\"token\":{\"_errors\":[{\"code\":\"UNKNOWN\",\"message\":\"synthetic_secret\"}]}}}", status: status)
        }])
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: coordinator, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        do {
            _ = try await client.execute(bytesEndpoint())
            Issue.record("Expected API failure")
        } catch let error as APIResponseError {
            #expect(error.status == status)
            #expect(error.code == 987654)
            #expect(!String(reflecting: error).contains("synthetic_secret"))
            #expect(error.withUnsafePayload { $0 != nil })
        }
        #expect(await transport.executionCount == 1)
        #expect(await coordinator.snapshot().activeCount == 0)
    }

    /// Empty/204 responses decode explicitly, malformed successes fail safely, and byte caps close bodies.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func emptyMalformedAndBoundedBodies() async throws {
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let transport = try ScriptedHTTPTransport(steps: [ { _ in HTTPResponse(status: 204) },
            { _ in try response("malformed") }, { _ in try response("12345") } ])
        let client = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: coordinator, clock: clock, retryPolicy: .init(maximumAttempts: 1), maximumResponseBytes: 4)
        let empty = try Endpoint(method: "DELETE", path: ["empty"], authentication: .none,
            successStatuses: [204], decode: { try EmptyResponse(data: $0) })
        #expect(try await client.execute(empty) == EmptyResponse(data: Data()))
        let malformed = try Endpoint(method: "GET", path: ["malformed"], authentication: .none,
            retrySafety: .safe, decode: { data in try User(data: data) })
        // The body cap is enforced before decoding and still releases authority ownership.
        await #expect(throws: DiscordError.transport(.limitExceeded)) { try await client.execute(malformed) }
        let large = try bytesEndpoint(path: "large")
        await #expect(throws: DiscordError.transport(.limitExceeded)) { try await client.execute(large) }
        #expect(await coordinator.snapshot().activeCount == 0)
    }

    /// Ambiguous POST transport failure executes once and reports an indeterminate mutation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func unsafeMutationNeverBlindlyReplays() async throws {
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let transport = try ScriptedHTTPTransport(steps: [{ _ in throw TestSupportFailure.scripted("synthetic_secret") }])
        let client = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: coordinator, clock: clock)
        let endpoint = try Endpoint(method: "POST", path: ["mutation"], authentication: .none, decode: { $0 })
        await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) {
            try await client.execute(endpoint)
        }
        #expect(await transport.executionCount == 1)
        #expect(await coordinator.snapshot().activeCount == 0)
        #expect(await coordinator.snapshot().orderedOperationsCount == 0)
    }

    /// A safe retry honors fractional 429 admission and preserves the original request representation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func rateLimitedRetryAndSafeServerRetry() async throws {
        let slept = TestBarrier()
        let clock = ManualClock(onSleepScheduled: { slept.open() })
        let coordinator = RateLimitCoordinator(clock: clock)
        let transport = try ScriptedHTTPTransport(steps: [{ _ in
            try response("{\"retry_after\":0.25,\"global\":true}", status: 429)
        }, { _ in try response("done") }])
        let client = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: coordinator, clock: clock)
        let task = Task { try await client.execute(bytesEndpoint()) }
        // Exchange lifetime creates a deadline sleeper too; inspect the transport before advancing.
        while await transport.executionCount == 0 { try Task.checkCancellation(); await Task.yield() }
        while await coordinator.snapshot().activeCount > 0 { try Task.checkCancellation(); await Task.yield() }
        try clock.advance(by: .milliseconds(249))
        #expect(await transport.executionCount == 1)
        try clock.advance(by: .seconds(1))
        #expect(try await task.value == Data("done".utf8))
        #expect(await transport.executionCount == 2)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Eligible concurrent callers share one exchange; cache hits, invalidation and scopes preserve isolation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func integratedCoalescingCacheAndInvalidation() async throws {
        let gate = TestBarrier()
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let cache = ReadCache(clock: clock)
        let coalescer = RequestCoalescer()
        let identity = RateLimitIdentity()
        let transport = try ScriptedHTTPTransport(steps: [{ _ in try await gate.wait(); return try response("first") },
            { _ in try response("second") }])
        let client = RESTClient(credential: .none, identity: identity, transport: transport,
            coordinator: coordinator, clock: clock, cache: cache, coalescer: coalescer)
        let endpoint = try bytesEndpoint(readPolicy: .init(timeToLive: .seconds(10), tags: ["snapshot"]))
        let tasks = (0..<100).map { _ in Task { try await client.execute(endpoint) } }
        while await coalescer.snapshot().waiters < 100 { try Task.checkCancellation(); await Task.yield() }
        while gate.waitingCount == 0 { try Task.checkCancellation(); await Task.yield() }
        #expect(await transport.executionCount == 1)
        gate.open()
        for task in tasks { #expect(try await task.value == Data("first".utf8)) }
        #expect(try await client.execute(endpoint) == Data("first".utf8))
        #expect(await transport.executionCount == 1)
        await client.invalidate(tags: ["snapshot"])
        try clock.advance(by: .seconds(1))
        #expect(try await client.execute(endpoint) == Data("second".utf8))
        #expect(await transport.executionCount == 2)
        #expect(await coordinator.snapshot().activeCount == 0)
        #expect(await coalescer.snapshot().waiters == 0)
        await coalescer.close()
    }

    /// Pre-cancellation and past deadlines send nothing; in-flight unsafe cancellation remains uncertain.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cancellationAndDeadlineEvidence() async throws {
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let gate = TestBarrier()
        let transport = try ScriptedHTTPTransport(steps: [{ _ in try await gate.wait(); return try response("") }])
        let client = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: coordinator, clock: clock)
        await #expect(throws: TransportFailure.deadlineExceeded) {
            try await client.execute(bytesEndpoint(), deadline: clock.now)
        }
        #expect(await transport.executionCount == 0)
        let endpoint = try Endpoint(method: "POST", path: ["cancel"], authentication: .none, decode: { $0 })
        let task = Task { try await client.execute(endpoint) }
        while gate.waitingCount < 1 { try Task.checkCancellation(); await Task.yield() }
        task.cancel()
        await #expect(throws: DiscordError.unknownMutationOutcome(.cancelledAfterSubmission)) { try await task.value }
        #expect(await coordinator.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// One subscriber deadline expires independently while another subscriber receives the shared result.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func subscriberDeadlinesAreIndependent() async throws {
        let clock = ManualClock()
        let gate = TestBarrier()
        let coordinator = RateLimitCoordinator(clock: clock)
        let coalescer = RequestCoalescer()
        let transport = try ScriptedHTTPTransport(steps: [{ _ in try await gate.wait(); return try response("shared") }])
        let client = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: coordinator, clock: clock, coalescer: coalescer)
        let endpoint = try bytesEndpoint(readPolicy: .init())
        let short = Task { try await client.execute(endpoint, deadline: clock.now.advanced(by: .milliseconds(100))) }
        while await coalescer.snapshot().waiters < 1 { try Task.checkCancellation(); await Task.yield() }
        let long = Task { try await client.execute(endpoint, deadline: clock.now.advanced(by: .seconds(2))) }
        while await coalescer.snapshot().waiters < 2 { try Task.checkCancellation(); await Task.yield() }
        while gate.waitingCount == 0 { try Task.checkCancellation(); await Task.yield() }
        try clock.advance(by: .milliseconds(100))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await short.value }
        #expect(await coalescer.snapshot().waiters == 1)
        gate.open()
        #expect(try await long.value == Data("shared".utf8))
        #expect(await transport.executionCount == 1)
        #expect(clock.pendingSleepCount == 0)
        await coalescer.close()
    }

    /// Decoder failures are sanitized and never inserted into an opted-in response cache.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func malformedSuccessIsNotCached() async throws {
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let cache = ReadCache(clock: clock)
        let transport = try ScriptedHTTPTransport(steps: [{ _ in try response("synthetic_private_response") }])
        let client = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: coordinator, clock: clock, cache: cache)
        let endpoint = try Endpoint(method: "GET", path: ["malformed"], authentication: .none,
            retrySafety: .safe, readPolicy: .init(timeToLive: .seconds(10)), decode: { try User(data: $0) })
        await #expect(throws: DiscordError.transport(.invalidResponse)) { try await client.execute(endpoint) }
        #expect(await cache.snapshot().entries == 0)
        #expect(await coordinator.snapshot().activeCount == 0)
    }

    /// Capped exponential backoff stops at its finite attempt budget and handles invalid attempt indices.
    @Test func finiteRetryPolicy() {
        let policy = RetryPolicy(maximumAttempts: 5, initialBackoff: .milliseconds(100), maximumBackoff: .milliseconds(300))
        #expect(policy.delay(after: 0) == nil)
        #expect(policy.delay(after: 1) == .milliseconds(100))
        #expect(policy.delay(after: 2) == .milliseconds(200))
        #expect(policy.delay(after: 3) == .milliseconds(300))
        #expect(policy.delay(after: 4) == .milliseconds(300))
        #expect(policy.delay(after: 5) == nil)
    }
}

/// Constructs a safe descriptor with no authentication and explicit byte-level semantics.
/// - Parameters:
///   - path: Single route segment, default `bytes`.
///   - readPolicy: Optional opt-in reuse; nil disables read reduction.
/// - Returns: Descriptor returning exact bounded response bytes.
/// - Throws: Descriptor validation failures.
private func bytesEndpoint(path: String = "bytes", readPolicy: ReadPolicy? = nil) throws -> Endpoint<Data> {
    try Endpoint(method: "GET", path: [path], authentication: .none, retrySafety: .safe, readPolicy: readPolicy, decode: { $0 })
}

/// Constructs one replayable test response without sockets or a producer queue.
/// - Parameters:
///   - text: Exact UTF-8 body text.
///   - status: Wire status, default200.
/// - Returns: Response whose consumer owns a fresh single-use body.
/// - Throws: Materialized body validation failures.
private func response(_ text: String, status: Int = 200) throws -> HTTPResponse {
    HTTPResponse(status: status, body: try RequestBody(bytes: Data(text.utf8), contentType: "application/json").makeStream())
}

/// A legacy implementation with no gate-aware overload, used to observe its effective context.
private actor LegacyDeadlinePeer: HTTPTransport {
    private(set) var transfers = 0

    /// Counts transfers and requires the grant to tighten the original five-second deadline.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws -> HTTPResponse
    where C.Duration == Duration {
        transfers += 1
        #expect(context.deadline == context.clock.now.advanced(by: .seconds(1)))
        return HTTPResponse(status: 204)
    }
}

/// Suspends on either side of first submission without real transport or timer dependencies.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor HandoffPeer: HTTPTransport {
    let arrived = TestBarrier(), resume = TestBarrier()
    private(set) var posts = 0
    let cancelFirst: Bool

    /// Chooses whether to pause before or after beginning submission.
    init(cancelFirst: Bool) { self.cancelFirst = cancelFirst }

    /// Rejects unintended legacy dispatch so the gate-aware witness cannot silently pass.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws -> HTTPResponse
    where C.Duration == Duration {
        arrived.open()
        throw TransportFailure.scriptExhausted
    }

    /// Claims the permission adjacent to the counted effect and joins cancellation at the chosen barrier.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>,
                           submission: HTTPSubmissionGate<C>) async throws -> HTTPResponse where C.Duration == Duration {
        if cancelFirst { arrived.open(); try? await resume.wait() }
        try submission.begin()
        posts += 1
        if !cancelFirst { arrived.open(); try await resume.wait() }
        try Task.checkCancellation()
        return HTTPResponse(status: 204)
    }
}

/// Records only the finite synthetic mutation names observed at the script boundary.
private actor MutationOrder {
    private(set) var values: [String] = []
    /// Appends one joined wire attempt in actual arrival order.
    func append(_ name: String) { values.append(name) }
}
