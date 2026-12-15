// File: Tests/DiscordHTTPTests/ResponseCompletionRegressionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordHTTP
import DiscordTestSupport
import DiscordTransport
import Foundation
import Synchronization
import Testing

/// Polls for a fixture registration without changing the operation's injected time.
/// - Parameters:
///   - event: Missing observation reported on timeout.
///   - timeout: Wall-clock watchdog, independent of virtual deadlines.
///   - registered: Returns true once the desired transition is observable.
/// - Throws: Cancellation or a bounded fixture failure when registration stalls.
func waitForRESTEvent(_ event: String, timeout: Duration = .seconds(5),
                      registered: () async -> Bool) async throws {
    let end = ContinuousClock.now.advanced(by: timeout)
    while ContinuousClock.now < end {
        try Task.checkCancellation()
        if await registered() { return }
        await Task.yield()
    }
    throw TestSupportFailure.scripted(event)
}

/// A failed or interrupted response must protect quota without proving rejection of a mutation.
@Suite(.timeLimit(.minutes(1)))
struct ResponseCompletionRegressionTests {
    /// Exercises the public retry loop and the single-attempt evidence consumed by interaction delivery.
    /// - Parameters:
    ///   - mode: Complete control, interrupted stream or invalid message length.
    ///   - retries: Enable ordinary retries instead of requesting the single-attempt evidence.
    /// - Throws: Unexpected setup, scheduling or teardown failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["complete", "closed", "during", "unframed", "late", "throw", "short", "absent", "long", "conflict"], [false, true])
    func rejectionRequiresCompleteBody(_ mode: String, _ retries: Bool) async throws {
        try await exerciseRejection(mode, retries: retries, milliseconds: mode == "late" ? 1_001 : 999)
    }

    /// A coding label cannot prove that a missing or short body was decoded by the transport.
    /// - Parameters:
    ///   - encoding: Synthetic coding, including a coalesced no-op and an unsupported value.
    ///   - milliseconds: Receipt before, exactly at or after the one-second grant expires.
    /// - Throws: Fixture, admission or unexpected response failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["identity", "identity, identity", " \t", "x-test", "gzip"], [999, 1_000, 1_001])
    func codingDoesNotProveCompletion(_ encoding: String, _ milliseconds: Int) async throws {
        for mode in ["absent", "short"] {
            for retries in [false, true] {
                try await exerciseRejection(mode, retries: retries, milliseconds: milliseconds, encoding: encoding)
            }
        }
    }

    /// A chunked reply needs the transport's end-of-message evidence even when no bytes were delivered.
    /// - Throws: Unexpected delivery or fixture failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func missingChunkedBodyIsUncertain() async throws {
        for retries in [false, true] {
            try await exerciseRejection("missingChunked", retries: retries, milliseconds: 999)
        }
    }

    /// Cancellation while joining cleanup cannot discard a completed body's global delay.
    /// The original mutation reports cancellation with definite 429 rejection evidence and is never replayed.
    /// - Throws: Fixture, completion or rate-accounting failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cancellationAfterEOFStillCommitsBodyRestriction() async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let cleanup = TestBarrier(), pulls = Mutex(0)
        let payload = Data(#"{"global":true,"retry_after":30}"#.utf8)
        let stream = try BodyStream(maximumChunkBytes: payload.count, next: {
            let index = pulls.withLock { value in defer { value += 1 }; return value }
            return index == 0 ? payload : nil
        }, close: { try? await cleanup.wait() })
        let peer = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 429, body: stream) }])
        let client = RESTClient(credential: .none, identity: identity, transport: peer, coordinator: rates, clock: clock)
        let endpoint = try Endpoint(method: "POST", path: ["write"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        let evidence = HTTPSubmissionEvidence()
        let operation = Task {
            try await client.executeSingleAttempt(endpoint, deadline: .init(offset: .seconds(60)), evidence: evidence)
        }
        do {
            try await waitForRESTEvent("completed body cleanup") {
                guard cleanup.waitingCount == 1 else { return false }
                return await stream.reachedEOF
            }
            #expect(evidence.snapshot() == .possiblySubmitted)
            operation.cancel()
            cleanup.open()
            switch await operation.result {
            case .failure(let error) where error is CancellationError: break
            case .failure(let error): throw error
            case .success: Issue.record("Cancelled mutation reported a definite rejection")
            }
            #expect(evidence.snapshot() == .rateRejected)
            #expect(await peer.executionCount == 1)
            let other = RateLimitRequest(identity: identity, route: "GET /other")
            switch try await store.reserve(other, now: .init(offset: .seconds(2))) {
            case .retry(let until): #expect(until.offset == .seconds(30))
            case .admitted(let grant):
                try await store.release(grant, outcome: .notSent, now: .init(offset: .seconds(2)))
                Issue.record("Cancelled cleanup lost the completed global restriction")
            }
        } catch {
            operation.cancel()
            cleanup.open()
            _ = await operation.result
            await rates.close()
            throw error
        }
        await rates.close()
        #expect(await store.snapshot().activeCount == 0 && clock.pendingSleepCount == 0)
    }

    /// Runs one rejection and checks complete-response delay or incomplete-response authority closure.
    /// - Parameters:
    ///   - mode: Framing or producer termination under test. Only the complete control can retry.
    ///   - retries: Use the public retry loop or inspect the single-attempt receipt.
    ///   - milliseconds: Virtual receipt time from the original grant.
    ///   - encoding: Optional wire field without corresponding evidence of transformation.
    /// - Throws: Unexpected authority, fixture or cleanup errors after joining the operation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func exerciseRejection(_ mode: String, retries: Bool, milliseconds: Int, encoding: String? = nil) async throws {
        let clock = ManualClock(), id = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(reservationLifetime: .seconds(1)))
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let gate = TestBarrier(), started = Mutex(false), finished = Mutex(false), closed = Mutex(0)
        let interrupted = ["during", "unframed", "late"].contains(mode)
        let stream = try BodyStream(maximumChunkBytes: 2, next: {
            guard started.withLock({ flag in defer { flag = true }; return !flag }) else { return nil }
            if interrupted { try await gate.wait() }
            if mode == "throw" { throw TransportFailure.closed }
            return Data("{}".utf8)
        }, close: { closed.withLock { $0 += 1 }; gate.open() })
        let absent = mode == "absent" || mode == "missingChunked"
        if mode == "closed" || absent { await stream.close() }
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            try clock.advance(by: .milliseconds(milliseconds))
            var fields = [HTTPHeader(name: "X-RateLimit-Global", value: "true"), HTTPHeader(name: "Retry-After", value: "5")]
            if let encoding { fields.append(.init(name: "Content-Encoding", value: encoding)) }
            if mode == "missingChunked" {
                fields.append(.init(name: "Transfer-Encoding", value: "chunked"))
            } else if mode != "unframed" {
                let length = mode == "short" ? "3" : mode == "long" ? "1" : "2"
                fields.append(.init(name: "Content-Length", value: length))
            }
            if mode == "conflict" { fields.append(.init(name: "content-length", value: "3")) }
            return HTTPResponse(status: 429, headers: fields, body: absent ? nil : stream)
        }, { _ in HTTPResponse(status: 200) }])
        let client = RESTClient(credential: .none, identity: id, transport: peer, coordinator: rates, clock: clock)
        let input = try Endpoint(method: "POST", path: ["write"], authentication: .none, retrySafety: .unsafe, decode: { $0 })
        let evidence = HTTPSubmissionEvidence()
        let operation = Task {
            defer { finished.withLock { $0 = true } }
            if retries { return try await client.execute(input) }
            return try await client.executeSingleAttempt(input, deadline: .init(offset: .seconds(30)), evidence: evidence)
        }
        do {
            if interrupted {
                try await waitForRESTEvent("response pull") { gate.waitingCount == 1 }
                await stream.close()
            }
            try await waitForRESTEvent("terminal response or parked retry") {
                if finished.withLock({ $0 }) { return true }
                return await rates.snapshot().parkedAttemptCount == 1
            }
            let probe = RateLimitRequest(identity: id, route: "GET /different")
            if mode == "complete" {
                switch try await store.reserve(probe, now: clock.now) {
                case .admitted(let grant):
                    try await store.release(grant, outcome: .notSent, now: clock.now)
                    Issue.record("Lost global restriction")
                case .retry(let until): #expect(until == clock.now.advanced(by: .seconds(5)))
                }
            } else {
                do {
                    let decision = try await store.reserve(probe, now: clock.now)
                    if case .admitted(let grant) = decision {
                        try await store.release(grant, outcome: .notSent, now: clock.now)
                    }
                    Issue.record("Incomplete 429 left shared admission available")
                } catch RateLimitFailure.coordinatorUnavailable {
                }
            }
            if !finished.withLock({ $0 }) { try clock.advance(by: .seconds(5)) }
            try await waitForRESTEvent("joined retry") { finished.withLock { $0 } }
            switch await operation.result {
            case .success: #expect(mode == "complete" && retries)
            case .failure(let failure as APIResponseError):
                #expect(mode == "complete" && !retries && failure.status == 429)
            case .failure(DiscordError.unknownMutationOutcome): #expect(mode != "complete")
            case .failure(let error): throw error
            }
            #expect(await peer.executionCount == (mode == "complete" && retries ? 2 : 1))
            if !retries { #expect(evidence.snapshot() == (mode == "complete" ? .rateRejected : .possiblySubmitted)) }
        } catch {
            operation.cancel()
            await stream.close()
            await rates.close()
            _ = await operation.result
            throw error
        }
        await rates.close()
        let snapshot = await rates.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.orderedOperationsCount == 0 && snapshot.queuedCount == 0)
        #expect(closed.withLock { $0 } == 1 && clock.pendingSleepCount == 0)
    }

    /// Content-Length can describe a selected or encoded representation. Equal repeated values
    /// remain valid, while malformed or ambiguous framing cannot establish a rejection.
    /// - Parameter mode: Representation or framing variant at the adapter boundary.
    /// - Throws: Unexpected setup, response classification or teardown failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["head", "notModified", "decoded", "equal", "malformed", "ambiguous"])
    func responseFraming(_ mode: String) async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock)
        let status = mode == "notModified" ? 304 : 429
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            let value: String
            switch mode {
            case "equal": value = "2, 2"
            case "malformed": value = "+2"
            case "ambiguous": value = "2"
            default: value = "100"
            }
            var fields = [HTTPHeader(name: "Content-Length", value: value)]
            if mode == "ambiguous" { fields.append(.init(name: "Transfer-Encoding", value: "chunked")) }
            if mode == "decoded" { fields.append(.init(name: "Content-Encoding", value: "gzip")) }
            if mode == "head" || mode == "notModified" { return HTTPResponse(status: status, headers: fields) }
            var stream = try RequestBody(bytes: Data("{}".utf8), contentType: "application/json").makeStream()
            if mode == "decoded" {
                // Model the native adapter's proof of a complete 100-byte encoded representation.
                // A real gzip transfer and the same metadata without proof have separate controls.
                stream.encodedBodyLength = { delivered in delivered == 2 ? 100 : nil }
            }
            return HTTPResponse(status: status, headers: fields, body: stream)
        }])
        let client = RESTClient(credential: .none, identity: .init(), transport: peer, coordinator: rates, clock: clock)
        let endpoint = try Endpoint(method: mode == "head" ? "HEAD" : "POST", path: ["reply"],
                                    authentication: .none, retrySafety: .unsafe, decode: { $0 })
        let evidence = HTTPSubmissionEvidence()
        let invalid = mode == "ambiguous" || mode == "malformed"
        do {
            _ = try await client.executeSingleAttempt(endpoint, deadline: .init(offset: .seconds(5)), evidence: evidence)
            Issue.record("Unexpected success")
        } catch let failure as APIResponseError {
            #expect(!invalid && failure.status == status)
        } catch DiscordError.unknownMutationOutcome {
            #expect(invalid)
        } catch {
            await rates.close()
            throw error
        }
        #expect(evidence.snapshot() == (!invalid && status == 429 ? .rateRejected : .possiblySubmitted))
        await rates.close()
        #expect(await peer.executionCount == 1 && clock.pendingSleepCount == 0)
    }

    /// HEAD, 204, 205 and 304 cannot make a custom adapter's payload a complete bodyless reply.
    /// - Parameter mode: Response status and replay-safety variant at the transport boundary.
    /// - Throws: Unexpected construction, classification or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["head", "noContent", "resetContent", "notModified", "unsafeNoContent"])
    func bodylessResponseRejectsPayload(_ mode: String) async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock)
        let status = mode == "head" ? 200 : mode == "notModified" ? 304 : mode == "resetContent" ? 205 : 204
        let method = mode == "head" ? "HEAD" : mode == "notModified" ? "GET" : "POST"
        let unsafe = mode == "unsafeNoContent"
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            let stream = try RequestBody(bytes: Data("x".utf8), contentType: "text/plain").makeStream()
            let fields = mode == "head" || mode == "notModified"
                ? [HTTPHeader(name: "Content-Length", value: "100")] : []
            return HTTPResponse(status: status, headers: fields, body: stream)
        }])
        let client = RESTClient(credential: .none, identity: .init(), transport: peer,
                                coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let endpoint = try Endpoint(method: method, path: ["bodyless"], authentication: .none,
                                    successStatuses: [status == 304 ? 200 : status],
                                    retrySafety: unsafe ? .unsafe : .safe, decode: { $0 })
        do {
            _ = try await client.execute(endpoint)
            Issue.record("Accepted payload bytes on a bodyless response")
        } catch DiscordError.transport(.invalidResponse) where !unsafe {
        } catch DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission) where unsafe {
        } catch {
            await rates.close()
            throw error
        }
        #expect(await peer.executionCount == 1)
        await rates.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// A response chunk larger than its declared receive bound can hide body-only global 429 fields.
    /// - Throws: Unexpected transport, rate observation or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func oversized429ResponseChunkClosesAuthority() async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let stream = try BodyStream(maximumChunkBytes: 1, next: { Data("{}".utf8) }, close: {})
        let peer = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 429, body: stream) }])
        let client = RESTClient(credential: .none, identity: identity, transport: peer,
                                coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let endpoint = try Endpoint(method: "POST", path: ["bounded"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) {
            try await client.execute(endpoint)
        }
        do {
            let decision = try await store.reserve(.init(identity: identity, route: "GET /other"),
                                                   now: clock.now.advanced(by: .seconds(2)))
            if case .admitted(let grant) = decision {
                try await store.release(grant, outcome: .notSent, now: clock.now.advanced(by: .seconds(2)))
            }
            Issue.record("Oversized response chunk left shared admission available")
        } catch RateLimitFailure.coordinatorUnavailable {
        } catch {
            await rates.close()
            throw error
        }
        #expect(await peer.executionCount == 1)
        await rates.close()
        #expect(await store.snapshot().activeCount == 0 && clock.pendingSleepCount == 0)
    }

    /// Cancellation before a 429 body's EOF leaves its body-only global scope unknown.
    /// - Throws: Unexpected body, cancellation, authority or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cancelledIncomplete429ClosesAuthority() async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let finish = TestBarrier(), pulls = Mutex(0)
        let payload = Data(#"{"global":true,"retry_after":30}"#.utf8)
        let stream = try BodyStream(maximumChunkBytes: payload.count, next: {
            let index = pulls.withLock { value in defer { value += 1 }; return value }
            if index == 0 { return payload }
            try await finish.wait()
            return nil
        }, close: { finish.open() })
        let peer = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 429, body: stream) }])
        let client = RESTClient(credential: .none, identity: identity, transport: peer,
                                coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let endpoint = try Endpoint(method: "POST", path: ["cancelled"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        let operation = Task { try await client.execute(endpoint) }
        do {
            try await waitForRESTEvent("incomplete 429 body pull") { finish.waitingCount == 1 }
            operation.cancel()
            finish.open()
            switch await operation.result {
            case .failure(DiscordError.unknownMutationOutcome(.cancelledAfterSubmission)): break
            case .failure(let error): throw error
            case .success: Issue.record("Incomplete response became a definite rejection")
            }
            #expect(await peer.executionCount == 1)
            let probe = RateLimitRequest(identity: identity, route: "GET /other")
            let later = clock.now.advanced(by: .seconds(2))
            do {
                let decision = try await store.reserve(probe, now: later)
                if case .admitted(let grant) = decision {
                    try await store.release(grant, outcome: .notSent, now: later)
                }
                Issue.record("Cancelled 429 left shared admission available")
            } catch RateLimitFailure.coordinatorUnavailable {
            }
        } catch {
            operation.cancel()
            finish.open()
            _ = await operation.result
            await rates.close()
            throw error
        }
        await rates.close()
        #expect(await store.snapshot().activeCount == 0 && clock.pendingSleepCount == 0)
    }

    /// A known 429 head fences sibling grants while its body is still unresolved.
    /// - Parameter complete: Whether the held body ends naturally with actual global fields.
    /// - Throws: Unexpected fixture, response, shared admission or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [true, false])
    func pending429HeadBlocksSiblingBeforeBodyEOF(complete: Bool) async throws {
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let finish = TestBarrier(), pulls = Mutex(0)
        let payload = Data(#"{"global":true,"retry_after":30}"#.utf8)
        let body = try BodyStream(maximumChunkBytes: payload.count, next: {
            let index = pulls.withLock { value in defer { value += 1 }; return value }
            if index == 0 { return payload }
            try await finish.wait()
            if complete { return nil }
            throw TransportFailure.closed
        }, close: { finish.open() })
        let peer = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 429, body: body) }])
        let client = RESTClient(credential: .none, identity: identity, transport: peer,
                                coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let endpoint = try Endpoint(method: "POST", path: ["pending"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        let probe = RateLimitRequest(identity: identity, route: "GET /other")
        let operation = Task { try await client.execute(endpoint) }
        do {
            try await waitForRESTEvent("pending 429 body pull") { finish.waitingCount == 1 }
            switch try await store.reserve(probe, now: clock.now) {
            case .retry(let until): #expect(until > clock.now)
            case .admitted(let grant):
                try await store.release(grant, outcome: .notSent, now: clock.now)
                Issue.record("Sibling grant escaped while 429 body was pending")
            }
            finish.open()
            switch await operation.result {
            case .failure(let error as APIResponseError): #expect(complete && error.status == 429)
            case .failure(DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)):
                #expect(!complete)
            case .failure(let error): throw error
            case .success: Issue.record("429 was accepted as a successful mutation")
            }
            let later = clock.now.advanced(by: .seconds(2))
            if complete {
                switch try await store.reserve(probe, now: later) {
                case .retry(let until): #expect(until == clock.now.advanced(by: .seconds(30)))
                case .admitted(let grant):
                    try await store.release(grant, outcome: .notSent, now: later)
                    Issue.record("Completed body-only global block was lost")
                }
                guard case .admitted(let recovered) = try await store.reserve(probe,
                    now: clock.now.advanced(by: .seconds(30))) else {
                    throw TestSupportFailure.scripted("Global block did not recover at its horizon")
                }
                try await store.release(recovered, outcome: .notSent,
                                        now: clock.now.advanced(by: .seconds(30)))
            } else {
                await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                    _ = try await store.reserve(probe, now: later)
                }
            }
        } catch {
            finish.open()
            operation.cancel()
            _ = await operation.result
            await rates.close()
            throw error
        }
        #expect(await peer.executionCount == 1)
        #expect(await store.snapshot().activeCount == 0)
        await rates.close()
        #expect(clock.pendingSleepCount == 0)
    }
}

extension ResponseCompletionRegressionTests {
    /// If a decoder cannot attest to the transfer, equal delivered and declared counts prove nothing.
    /// - Throws: Unexpected setup or response classification errors after joining the owner.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func unavailableMeasurementPreservesUncertainty() async throws {
        let clock = ManualClock(), rates = RateLimitCoordinator(clock: clock)
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            var stream = try RequestBody(bytes: Data("{}".utf8), contentType: "application/json").makeStream()
            stream.encodedBodyLength = { _ in nil }
            return HTTPResponse(status: 429, headers: [.init(name: "Content-Length", value: "2"),
                .init(name: "Content-Encoding", value: "gzip")], body: stream)
        }])
        let endpoint = try Endpoint(method: "POST", path: ["uncertain"], authentication: .none,
                                    retrySafety: .unsafe, decode: { $0 })
        let client = RESTClient(credential: .none, identity: .init(), transport: peer, coordinator: rates, clock: clock)
        let evidence = HTTPSubmissionEvidence()
        await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) {
            try await client.executeSingleAttempt(endpoint, deadline: .init(offset: .seconds(5)), evidence: evidence)
        }
        await rates.close()
        #expect(evidence.snapshot() == .possiblySubmitted)
        #expect(await peer.executionCount == 1 && clock.pendingSleepCount == 0)
    }
}
