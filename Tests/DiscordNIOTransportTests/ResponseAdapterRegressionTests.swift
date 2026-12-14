// File: Tests/DiscordNIOTransportTests/ResponseAdapterRegressionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordFoundationTransport
import DiscordHTTP
import DiscordNIOTransport
import DiscordTestSupport
import DiscordTransport
import Foundation
import NIOConcurrencyHelpers
import NIOHTTP1
import Testing

/// Scripted final HTTP response, including deliberate truncation by a stall or a peer FIN.
struct HTTPRejectionFixture: Sendable {
    let headers: HTTPHeaders
    let body: Data
    /// Withhold the end of the message until the client shuts down.
    var partial = false
    /// End the connection after flushing the offered bytes, even if the declared length is larger.
    var finishConnection = false
    /// The same peer can deliver rate metadata on ordinary and invalid responses.
    var status: HTTPResponseStatus = .tooManyRequests
}

/// Rewrites the destination for the local peer without forwarding credentials or replacing the gate.
private struct ResponseLoopbackAdapter: HTTPTransport {
    let adapter: any HTTPTransport & TransportResource
    let local: URL
    let onReturn: @Sendable (Bool) async throws -> Void

    /// Rejects fallback dispatch so that every test exercises the native submission gate.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws -> HTTPResponse
    where C.Duration == Duration {
        throw TransportFailure.scriptExhausted
    }

    /// Sends one request locally, then runs the fixture hook before delivering the response or error.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>,
                           submission: HTTPSubmissionGate<C>) async throws -> HTTPResponse where C.Duration == Duration {
        let routed = HTTPRequest(method: request.method, url: local, body: request.body)
        let reply: HTTPResponse
        do { reply = try await adapter.execute(routed, context: context, submission: submission) }
        catch { try await onReturn(false); throw error }
        do { try await onReturn(true); return reply }
        catch { await reply.body?.close(); throw error }
    }
}

/// Proves that native response limits and shutdown cannot erase a known restriction or prove rejection.
@Suite(.timeLimit(.minutes(2)))
struct ResponseAdapterRegressionTests {
    /// Chooses a single-operation adapter with one chunk large enough for the declared limit.
    /// - Parameters:
    ///   - platform: The adapter to exercise on this host.
    ///   - limit: Maximum number of response bytes permitted.
    /// - Returns: A new owner for the caller to close on every exit.
    /// - Throws: Invalid configuration or local setup failure.
    private func owner(_ platform: String, limit: Int) throws -> any HTTPTransport & TransportResource {
        #if canImport(Darwin)
        if platform == "foundation" {
            return FoundationHTTPTransport(configuration: try .init(maximumConcurrentOperations: 1,
                maximumResponseBodyBytes: limit, responseChunkBytes: limit, networkTimeout: 10))
        }
        #endif
        precondition(platform == "nio")
        return try NIOHTTPTransport(configuration: .init(maximumConnections: 1, maximumConnectionsPerOrigin: 1,
                                                         maximumResponseBytes: limit, chunkBytes: min(limit, 8_192)))
    }

    /// Every supported native adapter runs identical wire fixtures.
    static var platforms: [String] {
        #if canImport(Darwin)
        ["nio", "foundation"]
        #else
        ["nio"]
        #endif
    }

    /// Exercises a real peer FIN. A coding field cannot turn a truncated rejection into retry permission.
    /// - Parameters:
    ///   - platform: Native owner used for the entire operation.
    ///   - mode: Raw byte, content coding or a real gzip payload, with complete and short controls.
    /// - Throws: Unexpected setup, transfer, registration or quota failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms,
          ["plain", "identity", "repeated", "blank", "unknown", "gzip", "complete", "decoded", "trailer", "equalDecoded"])
    func peerFINRequiresCompleteRejection(_ platform: String, _ mode: String) async throws {
        // gzip.compress(b"{}", mtime=0) and gzip.compress(b"a" * 25, mtime=0).
        // The latter expands 23 wire bytes to 25, deliberately matching the *wrong* declared count.
        let compressed = try #require(Data(base64Encoded: "H4sIAAAAAAAC/6uuBQBDv6ajAgAAAA=="))
        var data = Data([123])
        var length = mode == "complete" ? 1 : 2
        var fields = HTTPHeaders([("Retry-After", "5"), ("X-RateLimit-Global", "true"), ("Connection", "close")])
        switch mode {
        case "plain", "complete": break
        case "identity", "repeated":
            fields.add(name: "Content-Encoding", value: "identity")
            if mode == "repeated" { fields.add(name: "Content-Encoding", value: "identity") }
        case "blank": fields.add(name: "Content-Encoding", value: "")
        case "unknown": fields.add(name: "Content-Encoding", value: "x-test")
        default:
            fields.add(name: "Content-Encoding", value: "gzip")
            if mode == "decoded" || mode == "trailer" {
                data = mode == "decoded" ? compressed : Data(compressed.dropLast())
                length = 22
            } else if mode == "equalDecoded" {
                data = try #require(Data(base64Encoded: "H4sIAAAAAAAC/0tMxAEAAPuEAhkAAAA="))
                length = 25
            }
        }
        fields.add(name: "Content-Length", value: String(length))
        let fixture = HTTPRejectionFixture(headers: fields, body: data, finishConnection: true)
        for retries in [false, true] {
            try await endedResponse(platform, fixture, complete: mode == "complete" || mode == "decoded", retries: retries)
        }
    }

    /// Observes the actual request count and verifies the retained global block before advancing to a retry.
    /// Each public or one-shot call uses an isolated peer and closes its task, adapter, scheduler and listener.
    /// - Throws: A missing registration, unexpected completion, transport or teardown failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func endedResponse(_ platform: String, _ fixture: HTTPRejectionFixture, complete: Bool, retries: Bool) async throws {
        let input = try Endpoint(method: "POST", path: ["write"], authentication: .none, retrySafety: .unsafe, decode: { $0 })
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let peer = try await HTTPTestPeer.open(rejection: fixture)
        let adapter: any HTTPTransport & TransportResource
        do { adapter = try owner(platform, limit: 128) }
        catch { await peer.close(); throw error }
        let hop = ResponseLoopbackAdapter(adapter: adapter, local: peer.url(), onReturn: { _ in })
        let client = RESTClient(credential: .none, identity: identity, transport: hop, coordinator: rates,
                                clock: clock, retryPolicy: .init(maximumAttempts: 2))
        let evidence = HTTPSubmissionEvidence(), finished = NIOLockedValueBox(false)
        let operation = Task {
            defer { finished.withLockedValue { $0 = true } }
            if retries { return try await client.execute(input) }
            return try await client.executeSingleAttempt(input, deadline: .init(offset: .seconds(20)), evidence: evidence)
        }
        do {
            let end = ContinuousClock.now.advanced(by: .seconds(5))
            while !finished.withLockedValue({ $0 }) {
                try Task.checkCancellation()
                if await rates.snapshot().parkedAttemptCount == 1 { break }
                guard ContinuousClock.now < end else { throw TestSupportFailure.scripted("Missing terminal FIN or retry") }
                await Task.yield()
            }
            let probe = RateLimitRequest(identity: identity, route: "GET /other")
            switch try await store.reserve(probe, now: .init(offset: .seconds(2))) {
            case .retry(let until): #expect(until.offset == .seconds(5))
            case .admitted(let token):
                try await store.release(token, outcome: .notSent, now: .init(offset: .seconds(2)))
                Issue.record("Lost a known global restriction")
            }
            try clock.advance(by: .seconds(5))
            switch await operation.result {
            case .failure(let api as APIResponseError):
                #expect(complete && api.status == 429)
                if complete && platform == "foundation" && fixture.body.count == 22 {
                    #expect(api.withUnsafeBody { $0 == Data("{}".utf8) })
                }
            case .failure(DiscordError.unknownMutationOutcome): #expect(!complete)
            case .failure(let error): throw error
            case .success: Issue.record("Rejection reported as success")
            }
            if !retries { #expect(evidence.snapshot() == (complete ? .rateRejected : .possiblySubmitted)) }
            #expect(peer.requests.withLockedValue { $0 } == (complete && retries ? 2 : 1))
        } catch {
            operation.cancel()
            await rates.close()
            await adapter.close()
            await peer.close()
            _ = await operation.result
            throw error
        }
        await adapter.close()
        await rates.close()
        await peer.close()
        let snapshot = await rates.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.queuedCount == 0 && snapshot.orderedOperationsCount == 0)
        #expect(snapshot.reservedMetadataCount == 0 && clock.pendingSleepCount == 0)
    }

    /// Compares refusal at the declared size, a streaming overflow and the caller's collection cap.
    /// - Parameters:
    ///   - platform: Loopback HTTP adapter.
    ///   - milliseconds: Delivery just before or after the one-second submission grant expires.
    /// - Throws: Native setup, unexpected REST classification or authority failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms, [999, 1_001])
    func retainedRestrictions(_ platform: String, _ milliseconds: Int) async throws {
        for scope in ["shared", "bot", "egress"] {
            for mode in ["declared", "chunked", "caller"] {
                try await sample(platform: platform, milliseconds: milliseconds, scope: scope, mode: mode,
                                 fields: HTTPHeaders([("Retry-After", "30")]), payload: Data("{}".utf8), horizon: 30)
            }
        }
    }

    /// A forwarding adapter can lose ownership after receiving the final head but before
    /// transferring the stream to REST. The joined failure must retain the known restriction.
    /// - Parameter platform: Native transport which observes the response before interruption.
    /// - Throws: Unexpected response classification or quota accounting failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms)
    func interruptedHeaderTransfer(_ platform: String) async throws {
        try await sample(platform: platform, milliseconds: 999, scope: "bot", mode: "handoff",
                         fields: HTTPHeaders([("Retry-After", "30")]), payload: Data("{}".utf8), horizon: 30)
    }

    /// Shutdown after the head or while pulling the missing byte keeps delivery uncertain.
    /// - Parameters:
    ///   - platform: Loopback HTTP adapter.
    ///   - mode: Whether shutdown precedes the first pull or interrupts a pending one.
    /// - Throws: Unexpected classification, unobserved registration or owner cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms, ["before", "during"])
    func shutdownIsNotEOF(_ platform: String, _ mode: String) async throws {
        // Foundation buffers a small response before handing over its headers. Send enough bytes
        // for a native handoff while leaving a full second half unavailable until shutdown.
        let prefix = Data(repeating: 97, count: platform == "foundation" ? 65_536 : 1)
        try await sample(platform: platform, milliseconds: 999, scope: "bot", mode: mode,
                         fields: HTTPHeaders([("Retry-After", "30")]), payload: prefix, horizon: 30)
    }

    /// Runs an unsafe POST, checks its evidence and probes the same store from a different route.
    /// - Parameters:
    ///   - platform: Selected native adapter.
    ///   - milliseconds: Delay at return to REST relative to t=0.
    ///   - scope: Shared major, bot identity or egress IP.
    ///   - mode: Complete rejection, interrupted transfer or byte limit under test.
    ///   - fields: Additional response headers in wire order.
    ///   - payload: Bytes delivered by the peer before EOF or a forced stall.
    ///   - horizon: Expected block in seconds measured from receipt.
    /// - Throws: Unexpected transport, registration, clock or authority errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    func sample(platform: String, milliseconds: Int, scope: String, mode: String,
                fields: HTTPHeaders, payload: Data, horizon: Int) async throws {
        let partial = mode == "before" || mode == "during"
        var headers = fields
        headers.add(name: "X-RateLimit-Scope", value: scope == "shared" ? "shared" : "global")
        if mode == "chunked" { headers.add(name: "Transfer-Encoding", value: "chunked") }
        else { headers.add(name: "Content-Length", value: String(partial ? 2 * payload.count : payload.count)) }
        let peer = try await HTTPTestPeer.open(rejection: .init(headers: headers, body: payload, partial: partial))
        let maximum = partial ? 2 * payload.count : 128
        let adapter = try owner(platform, limit: mode == "declared" || mode == "chunked" ? 1 : maximum)
        let returned = NIOLockedValueBox(false), reading = NIOLockedValueBox(false)
        let clock = ManualClock(onSleepScheduled: {
            if returned.withLockedValue({ $0 }) { reading.withLockedValue { $0 = true } }
        })
        let identity = RateLimitIdentity(), ip: UUID? = scope == "egress" ? UUID() : nil
        let major = scope == "shared" ? "m" : ""
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(reservationLifetime: .seconds(1)))
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let hop = ResponseLoopbackAdapter(adapter: adapter, local: peer.url(), onReturn: { receivedHead in
            try clock.advance(by: .milliseconds(milliseconds))
            if partial || mode == "handoff" { #expect(receivedHead) }
            if mode == "handoff" { throw TransportFailure.closed }
            if mode == "before" { await adapter.close() }
            returned.withLockedValue { $0 = receivedHead }
        })
        let evidence = HTTPSubmissionEvidence()
        let operation = Task {
            let credential: Credential = ip == nil ? .bot(try BotToken("offline")) : .none
            let client = RESTClient(credential: credential, identity: identity, transport: hop, coordinator: rates,
                                    clock: clock, maximumResponseBytes: mode == "caller" ? 1 : maximum, egress: ip)
            let input = try Endpoint(method: "POST", path: ["write"], authentication: ip == nil ? .bot : .none,
                                     majorParameter: major, retrySafety: .unsafe, decode: { $0 })
            return try await client.executeSingleAttempt(input, deadline: .init(offset: .seconds(60)), evidence: evidence)
        }
        do {
            if mode == "during" {
                let end = ContinuousClock.now.advanced(by: .seconds(5))
                while !reading.withLockedValue({ $0 }) {
                    try Task.checkCancellation()
                    guard ContinuousClock.now < end else { throw TestSupportFailure.scripted("body pull did not register") }
                    await Task.yield()
                }
                await adapter.close()
            }
            switch await operation.result {
            case .failure(let error as APIResponseError): #expect(mode == "complete" && error.status == 429)
            case .failure(DiscordError.unknownMutationOutcome): #expect(mode != "complete")
            case .failure(let error): throw error
            case .success: Issue.record("Unexpected successful POST")
            }
            #expect(evidence.snapshot() == (mode == "complete" ? .rateRejected : .possiblySubmitted))
            #expect(peer.requests.withLockedValue { $0 } == 1)
            let probe = RateLimitRequest(identity: scope == "bot" ? identity : .init(), route: "GET /second",
                                         majorResource: major, egress: ip, usesEgressGlobalLimit: ip != nil)
            let instant = clock.now.advanced(by: .seconds(2))
            switch try await store.reserve(probe, now: instant) {
            case .admitted(let grant):
                try await store.release(grant, outcome: .notSent, now: instant)
                Issue.record("Early grant on \(platform), \(scope), \(mode), at \(milliseconds) ms")
            case .retry(let until): #expect(until == clock.now.advanced(by: .seconds(horizon)))
            }
        } catch {
            operation.cancel()
            await adapter.close()
            await rates.close()
            await peer.close()
            _ = await operation.result
            throw error
        }
        await adapter.close()
        await rates.close()
        await peer.close()
        let snapshot = await rates.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.queuedCount == 0 && snapshot.orderedOperationsCount == 0)
        #expect(snapshot.reservedMetadataCount == 0 && clock.pendingSleepCount == 0)
    }
}
/// Repeated relative delays must retain their longest bound through each adapter and typed REST.
extension ResponseAdapterRegressionTests {
    /// The scripted peer sends separate fields. Foundation may combine them before returning
    /// the response, whereas NIO preserves their wire representation.
    /// - Parameters:
    ///   - platform: Loopback adapter selected from those available on this host.
    ///   - milliseconds: Receipt just before or after expiry of a one-second reservation.
    /// - Throws: Unexpected fixture, adapter, rate authority or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms, [999, 1_001])
    func duplicateRelativeDelays(_ platform: String, _ milliseconds: Int) async throws {
        let payload = Data(#"{"retry_after":2}"#.utf8)
        for name in ["X-RateLimit-Reset-After", "Retry-After"] {
            for (scope, first, second) in [("shared", "1", "30"), ("bot", "30", "1"), ("egress", "bad", "30")] {
                try await sample(platform: platform, milliseconds: milliseconds, scope: scope, mode: "complete",
                                 fields: HTTPHeaders([(name, first), (name, second)]), payload: payload, horizon: 30)
            }
        }
    }
}
