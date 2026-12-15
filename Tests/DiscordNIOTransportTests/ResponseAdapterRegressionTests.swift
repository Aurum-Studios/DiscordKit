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
    /// Close after a complete data chunk without sending the HTTP chunk terminator.
    var terminateWithoutEnd = false
    /// The same peer can deliver rate metadata on ordinary and invalid responses.
    var status: HTTPResponseStatus = .tooManyRequests
}

/// Rewrites the destination for the local peer without forwarding credentials or replacing the gate.
private struct ResponseLoopbackAdapter: HTTPTransport {
    let adapter: any HTTPTransport & TransportResource
    let local: URL
    let onReturn: @Sendable (Bool) async throws -> Void
    /// A public wrapper may forward the exact stream inside a new metadata value.
    var rebuild = false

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
        do {
            try await onReturn(true)
            return rebuild ? HTTPResponse(status: reply.status, headers: reply.headers, body: reply.body) : reply
        }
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
          ["plain", "identity", "repeated", "blank", "unknown", "gzip", "complete", "decoded", "trailer", "equalDecoded",
           "chunkedComplete", "chunkedNoEnd"])
    func peerFINRequiresCompleteRejection(_ platform: String, _ mode: String) async throws {
        // gzip.compress(b"{}", mtime=0) and gzip.compress(b"a" * 25, mtime=0).
        // The latter expands 23 wire bytes to 25, deliberately matching the *wrong* declared count.
        let compressed = try #require(Data(base64Encoded: "H4sIAAAAAAAC/6uuBQBDv6ajAgAAAA=="))
        var data = Data([123])
        var length = mode == "complete" ? 1 : 2
        var fields = HTTPHeaders([("Retry-After", "5"), ("X-RateLimit-Global", "true"), ("Connection", "close")])
        switch mode {
        case "plain", "complete": break
        case "chunkedComplete", "chunkedNoEnd":
            data = Data("{}".utf8)
            fields.add(name: "Transfer-Encoding", value: "chunked")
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
        if !mode.hasPrefix("chunked") { fields.add(name: "Content-Length", value: String(length)) }
        let fixture = HTTPRejectionFixture(headers: fields, body: data, finishConnection: true,
                                           terminateWithoutEnd: mode == "chunkedNoEnd")
        for retries in [false, true] {
            let complete = mode == "complete" || mode == "decoded" ||
                (mode == "chunkedComplete" && platform == "nio")
            try await endedResponse(platform, fixture, complete: complete, retries: retries)
        }
    }

    /// Both native adapters must preserve contradictory bucket fields regardless of wire order.
    /// The shared store charges the disputed send against both later learned sibling windows.
    /// - Parameters:
    ///   - platform: Native adapter receiving the real loopback response.
    ///   - scenario: Index across field order and response observation order.
    /// - Throws: Peer, adapter, authority or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms, Array(0..<4))
    func conflictingBucketFieldsRetainBothSiblingWindows(_ platform: String, _ scenario: Int) async throws {
        let reverse = scenario % 2 == 1
        let disputedFirst = scenario / 2 == 1
        let identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let a = RateLimitRequest(identity: identity, route: "POST /a", majorResource: "m", usesGlobalLimit: false)
        let b = RateLimitRequest(identity: identity, route: "POST /b", majorResource: "m", usesGlobalLimit: false)
        let c = RateLimitRequest(identity: identity, route: "POST /c", majorResource: "m", usesGlobalLimit: false)
        let zero = ManualClock.Instant()
        guard case .admitted(let first) = try await store.reserve(a, now: zero),
              case .admitted(let second) = try await store.reserve(b, now: zero),
              case .admitted(let unknown) = try await store.reserve(c, now: zero) else {
            throw TestSupportFailure.scripted("three cold grants were refused")
        }
        let fields = HTTPHeaders([("X-RateLimit-Bucket", reverse ? "J" : "H"),
                                  ("X-RateLimit-Bucket", reverse ? "H" : "J"),
                                  ("Content-Length", "0"), ("Connection", "close")])
        let peer = try await HTTPTestPeer.open(rejection: .init(headers: fields, body: Data(),
                                                                finishConnection: true, status: .ok))
        let adapter: any HTTPTransport & TransportResource
        do { adapter = try owner(platform, limit: 128) }
        catch { await peer.close(); throw error }
        do {
            let clock = ContinuousClock()
            let response = try await adapter.execute(HTTPRequest(method: "POST", url: peer.url()),
                context: TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(5))))
            let body = try await ResponseBody.collect(response.body, maximumBytes: 128)
            #expect(body.isEmpty && peer.requests.withLockedValue { $0 } == 1)
            let disputed = response.headers
            let h = [HTTPHeader(name: "X-RateLimit-Bucket", value: "H"),
                     .init(name: "X-RateLimit-Limit", value: "2"),
                     .init(name: "X-RateLimit-Remaining", value: "1"),
                     .init(name: "X-RateLimit-Reset-After", value: "30")]
            var j = h
            j[0] = .init(name: "X-RateLimit-Bucket", value: "J")
            if disputedFirst {
                try await store.complete(unknown, status: 200, headers: disputed,
                                         now: .init(offset: .milliseconds(100)))
            }
            try await store.complete(first, status: 200, headers: h,
                                     now: .init(offset: .milliseconds(200)))
            try await store.complete(second, status: 200, headers: j,
                                     now: .init(offset: .milliseconds(200)))
            if !disputedFirst {
                try await store.complete(unknown, status: 200, headers: disputed,
                                         now: .init(offset: .milliseconds(300)))
            }
            let early = ManualClock.Instant(offset: .seconds(2))
            let reset = ManualClock.Instant(offset: .milliseconds(30_200))
            /// Requires the exact learned horizon without keeping an accidental grant alive.
            func blocked(_ request: RateLimitRequest) async throws {
                switch try await store.reserve(request, now: early) {
                case .retry(let until): #expect(until == reset)
                case .admitted(let token):
                    try await store.release(token, outcome: .notSent, now: early)
                    Issue.record("Contradictory native bucket fields lost a possible sibling debit")
                }
            }
            try await blocked(a)
            try await blocked(b)
            try await blocked(c)
            let unrelated = RateLimitRequest(identity: identity, route: "POST /other", majorResource: "other",
                                             usesGlobalLimit: false)
            guard case .admitted(let independent) = try await store.reserve(unrelated, now: early) else {
                throw TestSupportFailure.scripted("independent major lost progress")
            }
            try await store.release(independent, outcome: .notSent, now: early)
            for request in [a, b] {
                guard case .admitted(let recovered) = try await store.reserve(request, now: reset) else {
                    throw TestSupportFailure.scripted("sibling did not recover at reset")
                }
                try await store.release(recovered, outcome: .notSent, now: reset)
            }
        } catch {
            for token in [first, second, unknown] { try? await store.release(token, outcome: .uncertain, now: zero) }
            await adapter.close()
            await peer.close()
            throw error
        }
        await adapter.close()
        await peer.close()
        #expect(await store.snapshot().activeCount == 0)
    }

    #if canImport(Darwin)
    /// Rebuilding public response metadata must neither strip a gzip proof nor accept
    /// an encoded prefix whose expanded bytes happen to match the declared wire length.
    /// - Parameter complete: The compressed payload contains 23 bytes, expanding to 25.
    /// - Throws: Failure to deliver a real response, preserve the block or join the local peer.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [true, false])
    func rebuildingHeadRetainsWireProof(_ complete: Bool) async throws {
        let data = try #require(Data(base64Encoded: "H4sIAAAAAAAC/0tMxAEAAPuEAhkAAAA="))
        let fields = HTTPHeaders([("Retry-After", "5"), ("X-RateLimit-Global", "true"),
                                  ("Content-Encoding", "gzip"), ("Connection", "close"),
                                  ("Content-Length", complete ? "23" : "25")])
        let fixture = HTTPRejectionFixture(headers: fields, body: data, finishConnection: true)
        for retries in [false, true] {
            try await endedResponse("foundation", fixture, complete: complete, retries: retries, rebuild: true)
        }
    }
    #endif

    /// Observes the actual request count and distinguishes a complete global block from
    /// shared quarantine after an unreadable rejection body.
    /// Each public or one-shot call uses an isolated peer and closes its task, adapter, scheduler and listener.
    /// - Throws: A missing registration, unexpected completion, transport or teardown failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func endedResponse(_ platform: String, _ fixture: HTTPRejectionFixture, complete: Bool,
                               retries: Bool, rebuild: Bool = false) async throws {
        let input = try Endpoint(method: "POST", path: ["write"], authentication: .none, retrySafety: .unsafe, decode: { $0 })
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let peer = try await HTTPTestPeer.open(rejection: fixture)
        let adapter: any HTTPTransport & TransportResource
        do { adapter = try owner(platform, limit: 128) }
        catch { await peer.close(); throw error }
        let hop = ResponseLoopbackAdapter(adapter: adapter, local: peer.url(), onReturn: { _ in }, rebuild: rebuild)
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
            if complete {
                switch try await store.reserve(probe, now: .init(offset: .seconds(2))) {
                case .retry(let until): #expect(until.offset == .seconds(5))
                case .admitted(let token):
                    try await store.release(token, outcome: .notSent, now: .init(offset: .seconds(2)))
                    Issue.record("Lost a known global restriction")
                }
                try clock.advance(by: .seconds(5))
            } else {
                await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                    _ = try await store.reserve(probe, now: .init(offset: .seconds(2)))
                }
            }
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
    /// A caller cap cannot interpret body-only rate fields and now closes shared admission.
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

    /// A native receive cap cannot hide body-only global 429 fields from the shared rate authority.
    /// - Parameters:
    ///   - platform: Built-in adapter with its own smaller response cap.
    ///   - mode: Refusal at the declared length or while consuming a streamed body.
    /// - Throws: Unexpected peer, adapter, authority or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms, ["declared", "streamed"])
    func nativeCapClosesBodyOnlyGlobalEvidence(_ platform: String, _ mode: String) async throws {
        let payload = Data(#"{"global":true,"retry_after":30}"#.utf8)
        let fields = HTTPHeaders([
            (mode == "declared" ? "Content-Length" : "Transfer-Encoding",
             mode == "declared" ? String(payload.count) : "chunked"),
            ("Connection", "close")
        ])
        let peer = try await HTTPTestPeer.open(rejection: .init(headers: fields, body: payload, finishConnection: true))
        let adapter: any HTTPTransport & TransportResource
        do { adapter = try owner(platform, limit: 16) }
        catch { await peer.close(); throw error }
        let hop = ResponseLoopbackAdapter(adapter: adapter, local: peer.url(), onReturn: { _ in })
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let other = RateLimitCoordinator(clock: clock, store: store)
        let client = RESTClient(credential: .none, identity: identity, transport: hop,
                                coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let input = try Endpoint(method: "POST", path: ["limited"], authentication: .none,
                                 retrySafety: .unsafe, decode: { $0 })
        do {
            await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) {
                try await client.execute(input)
            }
            #expect(peer.requests.withLockedValue { $0 } == 1)
            let probe = RateLimitRequest(identity: identity, route: "GET /unrelated")
            var unavailable = false
            do {
                let decision = try await store.reserve(probe, now: clock.now.advanced(by: .seconds(2)))
                if case .admitted(let grant) = decision {
                    try await store.release(grant, outcome: .notSent, now: clock.now.advanced(by: .seconds(2)))
                }
                Issue.record("Native response limit lost the body-only global restriction")
            } catch RateLimitFailure.coordinatorUnavailable {
                unavailable = true
            }
            #expect(unavailable)
            if unavailable {
                await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                    _ = try await other.acquire(probe)
                }
            }
        } catch {
            await other.close(); await rates.close(); await adapter.close(); await peer.close()
            throw error
        }
        await other.close(); await rates.close(); await adapter.close(); await peer.close()
        let snapshot = await rates.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.queuedCount == 0 && snapshot.reservedMetadataCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// An incomplete 429 can hide body-only global fields without hitting any byte limit.
    /// - Parameters:
    ///   - platform: Built-in adapter receiving the actual loopback response.
    ///   - mode: Missing chunk terminator or a forwarding failure after the final head.
    /// - Throws: Unexpected peer, owner, authority or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms, ["missingEnd", "handoff"])
    func incompleteBodyOnlyGlobalClosesAuthority(_ platform: String, _ mode: String) async throws {
        let payload = Data(#"{"global":true,"retry_after":30}"#.utf8)
        let fields = HTTPHeaders([("Transfer-Encoding", "chunked"), ("Connection", "close")])
        let peer = try await HTTPTestPeer.open(rejection: .init(headers: fields, body: payload,
            finishConnection: true, terminateWithoutEnd: mode == "missingEnd"))
        let adapter: any HTTPTransport & TransportResource
        do { adapter = try owner(platform, limit: 128) }
        catch { await peer.close(); throw error }
        let hop = ResponseLoopbackAdapter(adapter: adapter, local: peer.url(), onReturn: { returned in
            if mode == "handoff" {
                #expect(returned)
                throw TransportFailure.closed
            }
        })
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let other = RateLimitCoordinator(clock: clock, store: store)
        let client = RESTClient(credential: .none, identity: identity, transport: hop,
                                coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let input = try Endpoint(method: "POST", path: ["incomplete"], authentication: .none,
                                 retrySafety: .unsafe, decode: { $0 })
        let evidence = HTTPSubmissionEvidence()
        do {
            await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) {
                try await client.executeSingleAttempt(input, deadline: clock.now.advanced(by: .seconds(60)),
                                                      evidence: evidence)
            }
            #expect(evidence.snapshot() == .possiblySubmitted)
            #expect(peer.requests.withLockedValue { $0 } == 1)
            let probe = RateLimitRequest(identity: identity, route: "GET /unrelated")
            var unavailable = false
            do {
                let decision = try await store.reserve(probe, now: clock.now.advanced(by: .seconds(2)))
                if case .admitted(let grant) = decision {
                    try await store.release(grant, outcome: .notSent, now: clock.now.advanced(by: .seconds(2)))
                }
                Issue.record("Incomplete 429 left shared admission available")
            } catch RateLimitFailure.coordinatorUnavailable {
                unavailable = true
            }
            #expect(unavailable)
            if unavailable {
                await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                    _ = try await other.acquire(probe)
                }
            }
        } catch {
            await other.close(); await rates.close(); await adapter.close(); await peer.close()
            throw error
        }
        await other.close(); await rates.close(); await adapter.close(); await peer.close()
        let snapshot = await rates.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.queuedCount == 0 && snapshot.reservedMetadataCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// The native final-head hook blocks a sibling before REST can finish reading its held body.
    /// - Parameter platform: Built-in adapter that receives the loopback 429 head and open body.
    /// - Throws: Unexpected peer, admission, body ownership or shutdown failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms)
    func nativeHeadParksSiblingBeforeBodyReturn(_ platform: String) async throws {
        let prefix = Data(#"{"global":true,"retry_after":30}"#.utf8)
        let payload = prefix + Data(repeating: 32, count: 65_536 - prefix.count)
        let fields = HTTPHeaders([("Transfer-Encoding", "chunked"), ("Connection", "close")])
        let peer = try await HTTPTestPeer.open(rejection: .init(headers: fields, body: payload, partial: true))
        let adapter: any HTTPTransport & TransportResource
        do { adapter = try owner(platform, limit: 131_072) }
        catch { await peer.close(); throw error }
        let returned = NIOLockedValueBox(false)
        let hop = ResponseLoopbackAdapter(adapter: adapter, local: peer.url(), onReturn: { receivedHead in
            returned.withLockedValue { $0 = receivedHead }
        })
        let clock = ManualClock(), identity = RateLimitIdentity()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let other = RateLimitCoordinator(clock: clock, store: store)
        let client = RESTClient(credential: .none, identity: identity, transport: hop,
                                coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let input = try Endpoint(method: "POST", path: ["held"], authentication: .none,
                                 retrySafety: .unsafe, decode: { $0 })
        let operation = Task { try await client.execute(input) }
        do {
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while !returned.withLockedValue({ $0 }) {
                try Task.checkCancellation()
                guard ContinuousClock.now < deadline else { throw TestSupportFailure.scripted("Native head did not return") }
                await Task.yield()
            }
            let probe = RateLimitRequest(identity: identity, route: "GET /other")
            switch try await store.reserve(probe, now: clock.now) {
            case .retry(let until): #expect(until > clock.now)
            case .admitted(let grant):
                try await store.release(grant, outcome: .notSent, now: clock.now)
                Issue.record("Native 429 head allowed an early sibling grant")
            }
            await adapter.close()
            switch await operation.result {
            case .failure(DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)): break
            case .failure(let error): throw error
            case .success: Issue.record("Held 429 body became a successful mutation")
            }
            await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                _ = try await other.acquire(probe)
            }
            #expect(peer.requests.withLockedValue { $0 } == 1)
        } catch {
            operation.cancel()
            await adapter.close()
            _ = await operation.result
            await other.close(); await rates.close(); await peer.close()
            throw error
        }
        await other.close(); await rates.close(); await peer.close()
        let snapshot = await rates.snapshot()
        #expect(snapshot.activeCount == 0 && snapshot.queuedCount == 0 && snapshot.reservedMetadataCount == 0)
        #expect(clock.pendingSleepCount == 0)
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
            if mode != "complete" {
                // Any unreadable final 429 body, including a receive cap, failed
                // handoff or forced close, may hide body-only global fields.
                await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                    _ = try await store.reserve(probe, now: instant)
                }
            } else {
                switch try await store.reserve(probe, now: instant) {
                case .admitted(let grant):
                    try await store.release(grant, outcome: .notSent, now: instant)
                    Issue.record("Early grant on \(platform), \(scope), \(mode), at \(milliseconds) ms")
                case .retry(let until): #expect(until == clock.now.advanced(by: .seconds(horizon)))
                }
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

/// Drive repeated singleton fields through actual native normalization before exercising the authority.
extension ResponseAdapterRegressionTests {
    /// Test single and repeated facts on complete replies and through the failed-head handoff.
    /// - Parameters:
    ///   - platform: Foundation may coalesce fields that NIO delivers separately.
    ///   - mode: Exact restriction or stale-success control to observe after the exchange.
    /// - Throws: Unexpected admission, classification or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ResponseAdapterRegressionTests.platforms,
          ["shared", "bot", "egress", "global", "remaining", "forbidden", "invalid", "stale", "bucket"])
    func repeatedRateFacts(_ platform: String, _ mode: String) async throws {
        for times in 1...2 {
            if mode == "bucket" {
                try await metadata(platform, mode, times: times, milliseconds: 0, cap: 64)
            } else {
                for ms in [999, 1_000, 1_001] {
                    for cap in [1, 64] {
                        try await metadata(platform, mode, times: times, milliseconds: ms, cap: cap)
                    }
                }
            }
        }
    }

    /// Builds one synthetic response and checks the exact blocked scope and equality recovery.
    /// - Parameters:
    ///   - platform: Native adapter that owns the loopback request.
    ///   - mode: One field varied independently of the other metadata.
    ///   - times: Number of identical copies sent on the wire.
    ///   - milliseconds: Virtual delivery time from the submitted grant.
    ///   - cap: Either one byte for a refused body or adequate space for the whole response.
    /// - Throws: An unexpected native, REST or rate-authority error.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func metadata(_ platform: String, _ mode: String, times: Int, milliseconds: Int, cap: Int) async throws {
        let clock = ManualClock(), id = RateLimitIdentity()
        let ip = mode == "egress" || mode == "invalid" ? UUID() : nil
        let major = ["shared", "bucket", "remaining", "forbidden", "stale"].contains(mode) ? "m" : ""
        let status: HTTPResponseStatus
        let field: (String, String)
        switch mode {
        case "shared", "bot", "egress":
            status = .tooManyRequests
            field = ("X-RateLimit-Scope", mode == "shared" ? "shared" : "global")
        case "global":
            status = .tooManyRequests
            field = ("X-RateLimit-Global", "true")
        case "bucket":
            status = .ok
            field = ("X-RateLimit-Bucket", "H")
        default:
            status = mode == "stale" ? .ok : mode == "forbidden" ? .forbidden : .unauthorized
            field = ("X-RateLimit-Remaining", "0")
        }
        let payload = Data(#"{"retry_after":2}"#.utf8)
        var fields = HTTPHeaders(Array(repeating: field, count: times))
        if mode != "bucket" {
            fields.add(name: status == .tooManyRequests ? "Retry-After" : "X-RateLimit-Reset-After", value: "30")
        }
        fields.add(name: "Content-Length", value: String(payload.count))
        // Four held exempt pads promise three rows each; the fourth still
        // forces retirement of the expired three-row learned group.
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: .init(maximumMetadata: mode == "bucket" ? 12 : 4_096,
            reservationLifetime: .seconds(1), invalidRequestThreshold: mode == "invalid" ? 1 : 9_000))
        let request = RateLimitRequest(identity: id, route: "POST /b", majorResource: major, usesGlobalLimit: false)
        let sibling = RateLimitRequest(identity: id, route: "POST /a", majorResource: major, usesGlobalLimit: false)
        /// Obtain a real setup permission, leaving its completion or release to the caller.
        func grant(_ item: RateLimitRequest) async throws -> RateLimitReservation<ManualClock.Instant> {
            guard case .admitted(let token) = try await store.reserve(item, now: clock.now) else {
                throw TestSupportFailure.scripted("Metadata setup refused")
            }
            return token
        }
        /// Supply an explicit count to distinguish the current response from startup depletion.
        func seed(_ item: RateLimitRequest, limit: Int, reset: Int) async throws {
            let token = try await grant(item)
            try await store.complete(token, status: 200, headers: [
                .init(name: "X-RateLimit-Bucket", value: "H"),
                .init(name: "X-RateLimit-Limit", value: String(limit)),
                .init(name: "X-RateLimit-Remaining", value: String(limit - 1)),
                .init(name: "X-RateLimit-Reset-After", value: String(reset))
            ], now: clock.now)
        }
        if mode == "bucket" {
            try await seed(sibling, limit: 2, reset: 1)
            try await seed(request, limit: 2, reset: 1)
            try clock.advance(by: .seconds(1))
            var held: [RateLimitReservation<ManualClock.Instant>] = []
            do {
                for i in 0..<4 { held.append(try await grant(.init(identity: .init(), route: "pad\(i)", usesGlobalLimit: false))) }
            } catch {
                for token in held { try? await store.release(token, outcome: .notSent, now: clock.now) }
                throw error
            }
            for token in held { try await store.release(token, outcome: .notSent, now: clock.now) }
            try clock.advance(by: .seconds(1))
            try await seed(sibling, limit: 2, reset: 30)
        } else if status != .tooManyRequests {
            try await seed(request, limit: 3, reset: 10)
        }
        let endpoint = try Endpoint(method: "POST", path: ["b"], route: "/b", authentication: .none,
                                    majorParameter: major.isEmpty ? nil : major, usesGlobalLimit: status == .tooManyRequests,
                                    retrySafety: .unsafe, decode: { $0 })
        let rates = RateLimitCoordinator(clock: clock, store: store)
        let peer = try await HTTPTestPeer.open(rejection: .init(headers: fields, body: payload, status: status))
        let adapter: any HTTPTransport & TransportResource
        do { adapter = try owner(platform, limit: cap) }
        catch { await peer.close(); throw error }
        let hop = ResponseLoopbackAdapter(adapter: adapter, local: peer.url(), onReturn: { _ in
            try clock.advance(by: .milliseconds(milliseconds))
        })
        let client = RESTClient(credential: .none, identity: id, transport: hop, coordinator: rates, clock: clock, egress: ip)
        let evidence = HTTPSubmissionEvidence()
        do {
            _ = try await client.executeSingleAttempt(endpoint, deadline: .init(offset: .seconds(60)), evidence: evidence)
            #expect(status == .ok && cap > 1 && milliseconds < 1_000)
        } catch let error as APIResponseError {
            #expect(error.status == Int(status.code) && cap > 1 && (milliseconds < 1_000 || status == .tooManyRequests))
        } catch DiscordError.unknownMutationOutcome {
            #expect(cap == 1 || (status != .tooManyRequests && milliseconds >= 1_000))
        } catch {
            await adapter.close()
            await rates.close()
            await peer.close()
            throw error
        }
        await adapter.close()
        await rates.close()
        await peer.close()
        #expect(evidence.snapshot() == (status == .tooManyRequests && cap > 1 ? .rateRejected : .possiblySubmitted))
        #expect(peer.requests.withLockedValue { $0 } == 1)
        let probe: RateLimitRequest
        switch mode {
        case "bucket": probe = sibling
        case "invalid": probe = .init(identity: .init(), route: "GET /ip", egress: ip, usesGlobalLimit: false)
        case "remaining", "forbidden", "stale": probe = request
        default:
            probe = .init(identity: mode == "shared" || mode == "egress" ? .init() : id, route: "GET /other",
                          majorResource: mode == "shared" ? major : "other", egress: ip, usesEgressGlobalLimit: ip != nil)
        }
        let early = clock.now.advanced(by: .seconds(mode == "bucket" ? 1 : 2))
        let end = clock.now.advanced(by: .seconds(mode == "invalid" ? 600 : 30))
        let ignored = mode == "stale" && milliseconds >= 1_000
        if status == .tooManyRequests && cap == 1 {
            // A native receive cap leaves 429 body fields unknown even when
            // the head contains its own restriction.
            await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                _ = try await store.reserve(probe, now: early)
            }
            await #expect(throws: RateLimitFailure.coordinatorUnavailable) {
                _ = try await store.reserve(probe, now: end)
            }
        } else {
            switch try await store.reserve(probe, now: early) {
            case .retry(let until): #expect(!ignored && until == end)
            case .admitted(let token):
                try await store.release(token, outcome: .notSent, now: early)
                #expect(ignored, "Early grant for \(mode) repeated \(times) at \(milliseconds) ms with cap \(cap)")
            }
            switch try await store.reserve(probe, now: end) {
            case .admitted(let token): try await store.release(token, outcome: .notSent, now: end)
            case .retry: Issue.record("Lost recovery at the exact restriction boundary")
            }
        }
        let state = await rates.snapshot()
        #expect(state.queuedCount == 0 && state.activeCount == 0 && state.orderedOperationsCount == 0)
        #expect(state.reservedMetadataCount == 0 && clock.pendingSleepCount == 0)
    }
}
