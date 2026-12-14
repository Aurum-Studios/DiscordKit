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

/// A real 429 response, optionally stalled before the advertised framing completes.
struct HTTPRejectionFixture: Sendable {
    let headers: HTTPHeaders
    let body: Data
    var partial = false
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
