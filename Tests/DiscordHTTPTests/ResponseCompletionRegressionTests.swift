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
        if mode == "closed" { await stream.close() }
        if mode == "absent" { await stream.close() }
        let peer = try ScriptedHTTPTransport(steps: [{ _ in
            try clock.advance(by: .milliseconds(mode == "late" ? 1_001 : 999))
            var fields = [HTTPHeader(name: "X-RateLimit-Global", value: "true"), HTTPHeader(name: "Retry-After", value: "5")]
            if mode != "unframed" {
                let length = mode == "short" ? "3" : mode == "long" ? "1" : "2"
                fields.append(.init(name: "Content-Length", value: length))
            }
            if mode == "conflict" { fields.append(.init(name: "content-length", value: "3")) }
            return HTTPResponse(status: 429, headers: fields, body: mode == "absent" ? nil : stream)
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
            switch try await store.reserve(probe, now: clock.now) {
            case .admitted(let grant):
                try await store.release(grant, outcome: .notSent, now: clock.now)
                Issue.record("Lost global restriction")
            case .retry(let until): #expect(until == clock.now.advanced(by: .seconds(5)))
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
            let stream = try RequestBody(bytes: Data("{}".utf8), contentType: "application/json").makeStream()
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
}
