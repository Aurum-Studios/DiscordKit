// File: Tests/DiscordNIOTransportTests/HTTPAdapterTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordHTTP
import DiscordLogging
import Foundation
import Testing
import DiscordTransport
import DiscordFoundationTransport
import DiscordTestSupport
@testable import DiscordNIOTransport
import NIOCore
import NIOPosix
import NIOHTTP1
import NIOConcurrencyHelpers
import NIOSSL

/// Local HTTP/HTTPS peer with controlled malformed, delayed and bounded responses.
struct HTTPTestPeer: Sendable {
    let group: MultiThreadedEventLoopGroup
    let channel: any Channel
    let requests: NIOLockedValueBox<Int>
    let arrived: EventLoopPromise<Void>
    let arrivalCompleted: NIOLockedValueBox<Bool>

    /// Opens an ephemeral IPv4 loopback listener, optionally using the public test key.
    /// - Parameters:
    ///   - tls: Whether to install TLS with the committed localhost fixture.
    ///   - rejection: Optional 429 script replacing ordinary fixture routing.
    /// - Returns: Owned local peer; caller must await close on every test exit path.
    /// - Throws: Fixture decoding, bind, TLS or pipeline construction failures.
    static func open(tls: Bool = false, rejection: HTTPRejectionFixture? = nil) async throws -> HTTPTestPeer {
        let ssl: NIOSSLContext?
        if tls {
            let certificate = try NIOSSLCertificate.fromPEMFile(fixtureURL(named: "localhost-cert").path)
            let key = try NIOSSLPrivateKey(file: fixtureURL(named: "localhost-key").path, format: .pem)
            ssl = try NIOSSLContext(configuration: .makeServerConfiguration(certificateChain: certificate.map { .certificate($0) }, privateKey: .privateKey(key)))
        } else { ssl = nil }
        // Resolve fallible TLS fixtures before allocating loop and promise ownership.
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        let requests = NIOLockedValueBox(0)
        let arrived = group.next().makePromise(of: Void.self)
        let arrivalCompleted = NIOLockedValueBox(false)
        do {
            let channel = try await ServerBootstrap(group: group).childChannelInitializer { channel in
                channel.eventLoop.makeCompletedFuture {
                    if let ssl { try channel.pipeline.syncOperations.addHandler(NIOSSLServerHandler(context: ssl)) }
                    // Fixtures supply their own framing. Preserve legal 304
                    // representation metadata that NIO's automatic framing strips.
                    var encoder = HTTPResponseEncoder.Configuration()
                    encoder.automaticallySetFramingHeaders = false
                    try channel.pipeline.syncOperations.configureHTTPServerPipeline(withEncoderConfiguration: encoder)
                    try channel.pipeline.syncOperations.addHandler(HTTPTestHandler(requests: requests, arrived: arrived, arrivalCompleted: arrivalCompleted, rejection: rejection))
                }
            }.bind(host: "127.0.0.1", port: 0).get()
            return HTTPTestPeer(group: group, channel: channel, requests: requests, arrived: arrived, arrivalCompleted: arrivalCompleted)
        } catch {
            if !arrivalCompleted.withLockedValue({ old in let previous = old; old = true; return previous }) { arrived.succeed(()) }
            try? await group.shutdownGracefully()
            throw error
        }
    }

    /// Locates copied fixtures through Bundle so Linux and Apple resource layouts agree.
    /// - Parameter name: PEM fixture basename without its extension.
    /// - Returns: The packaged fixture URL.
    /// - Throws: A test issue when the fixture is missing.
    static func fixtureURL(named name: String) throws -> URL {
        try #require(Bundle.module.url(forResource: name, withExtension: "pem", subdirectory: "Resources"))
    }

    /// Builds a valid loopback origin with a caller-selected request target.
    /// - Parameters:
    ///   - path: Test route including optional query; default /ok.
    ///   - tls: Selects HTTPS with localhost hostname for positive certificate tests.
    /// - Returns: URL to this listener's ephemeral port.
    func url(_ path: String = "/ok", tls: Bool = false) -> URL {
        URL(string: "\(tls ? "https://localhost" : "http://127.0.0.1"):\(channel.localAddress!.port!)\(path)")!
    }

    /// Closes the listener and all child sockets through event-loop group shutdown.
    /// Returning establishes no fixture socket/thread remains owned by this test.
    func close() async {
        if !arrivalCompleted.withLockedValue({ old in let previous = old; old = true; return previous }) { arrived.succeed(()) }
        try? await channel.close().get(); try? await group.shutdownGracefully()
    }
}

/// Deterministic responder that never contacts an external service.
private final class HTTPTestHandler: ChannelInboundHandler {
    typealias InboundIn = HTTPServerRequestPart
    typealias OutboundOut = HTTPServerResponsePart
    let requests: NIOLockedValueBox<Int>
    let arrived: EventLoopPromise<Void>
    let arrivalCompleted: NIOLockedValueBox<Bool>
    let rejection: HTTPRejectionFixture?
    var path = ""
    var method = HTTPMethod.GET
    var body = Data()

    /// Stores peer-owned observations and the first-request barrier.
    /// - Parameters:
    ///   - requests: Locked count safe for async test assertions.
    ///   - arrived: Completed once when the /hold request reaches the wire.
    ///   - arrivalCompleted: Shared exactly-once reservation including teardown.
    ///   - rejection: If supplied, replies with the specified rejection to every request.
    init(requests: NIOLockedValueBox<Int>, arrived: EventLoopPromise<Void>, arrivalCompleted: NIOLockedValueBox<Bool>,
         rejection: HTTPRejectionFixture?) {
        self.rejection = rejection
        self.requests = requests; self.arrived = arrived; self.arrivalCompleted = arrivalCompleted
    }

    /// Echoes body/query, returns redirects, emits bodyless HEAD/304 metadata and
    /// holds selected headers or bodies until cancellation. All routes remain local fixtures.
    /// - Parameters:
    ///   - context: Sole event-loop owner of parser and outbound write ordering.
    ///   - data: Decoded request part, including chunked upload data.
    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        switch unwrapInboundIn(data) {
        case .head(let head): path = head.uri; method = head.method; body = Data(); requests.withLockedValue { $0 += 1 }
        case .body(let bytes): body.append(contentsOf: bytes.readableBytesView)
        case .end:
            if let rejection {
                let head = HTTPResponseHead(version: .http1_1, status: rejection.status, headers: rejection.headers)
                context.write(wrapOutboundOut(.head(head)), promise: nil)
                let bytes = context.channel.allocator.buffer(bytes: rejection.body)
                if rejection.terminateWithoutEnd {
                    let channel = context.channel
                    let flushed = context.eventLoop.makePromise(of: Void.self)
                    flushed.futureResult.whenComplete { _ in channel.close(promise: nil) }
                    context.writeAndFlush(wrapOutboundOut(.body(.byteBuffer(bytes))), promise: flushed)
                } else if rejection.partial {
                    context.writeAndFlush(wrapOutboundOut(.body(.byteBuffer(bytes))), promise: nil)
                } else if rejection.finishConnection {
                    context.write(wrapOutboundOut(.body(.byteBuffer(bytes))), promise: nil)
                    let channel = context.channel
                    let flushed = context.eventLoop.makePromise(of: Void.self)
                    flushed.futureResult.whenComplete { _ in channel.close(promise: nil) }
                    context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: flushed)
                } else {
                    context.write(wrapOutboundOut(.body(.byteBuffer(bytes))), promise: nil)
                    context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: nil)
                }
                return
            }
            if path.hasPrefix("/closed/") { writeClosedResponse(context: context); return }
            if path == "/callback", method == .POST {
                context.write(wrapOutboundOut(.head(HTTPResponseHead(version: .http1_1, status: .noContent))), promise: nil)
                context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: nil)
                return
            }
            if path == "/hold" {
                if !arrivalCompleted.withLockedValue({ old in let previous = old; old = true; return previous }) { arrived.succeed(()) }; return
            }
            let payload = path.hasPrefix("/echo") ? body : Data("hello\0world".utf8)
            if path == "/info" {
                context.write(wrapOutboundOut(.head(HTTPResponseHead(version: .http1_1, status: .continue))), promise: nil)
            }
            let status: HTTPResponseStatus = path == "/not-modified" ? .notModified : path == "/redirect" ? .temporaryRedirect : .ok
            let length = path == "/metadata" || path == "/not-modified" ? 1_000_000_000 : path == "/large" ? 100_000 : payload.count
            var headers = HTTPHeaders([("Content-Length", String(length)),
                                       ("X-Duplicate", "one"), ("X-Duplicate", "two")])
            if path == "/redirect" { headers.add(name: "Location", value: "/ok") }
            context.write(wrapOutboundOut(.head(HTTPResponseHead(version: .http1_1, status: status, headers: headers))), promise: nil)
            if path == "/hold-body" { context.flush(); return }
            if method != .HEAD, status != .notModified {
                var bytes = context.channel.allocator.buffer(capacity: payload.count); bytes.writeBytes(payload)
                context.write(wrapOutboundOut(.body(.byteBuffer(bytes))), promise: nil)
            }
            context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: nil)
        }
    }

    /// Flushes a bounded backlog and closes before releasing the test's consumption barrier.
    /// - Parameter context: Owning event loop; length and EOF routes use identical body bytes.
    /// The overflow suffix adds exactly one byte. Pattern routes vary every byte
    /// so backlog tests detect reordered or duplicated slices. Completion and
    /// teardown resolve the barrier once.
    private func writeClosedResponse(context: ChannelHandlerContext) {
        let count = 262_144 + (path.hasSuffix("/overflow") ? 1 : 0)
        var headers = HTTPHeaders([("Connection", "close")])
        if path.contains("/length/") { headers.add(name: "Content-Length", value: String(count)) }
        context.write(wrapOutboundOut(.head(HTTPResponseHead(version: .http1_1, status: .ok, headers: headers))), promise: nil)
        let payload = path.contains("/pattern/")
            ? Data((0..<count).map { UInt8(truncatingIfNeeded: $0 ^ ($0 >> 8) ^ ($0 >> 16)) })
            : Data(repeating: 165, count: count)
        let bytes = context.channel.allocator.buffer(bytes: payload)
        context.write(wrapOutboundOut(.body(.byteBuffer(bytes))), promise: nil)
        let channel = context.channel
        let completion = context.eventLoop.makePromise(of: Void.self)
        let arrived = self.arrived, arrivalCompleted = self.arrivalCompleted
        completion.futureResult.whenComplete { _ in
            channel.close(promise: nil)
            channel.closeFuture.whenComplete { _ in
                if !arrivalCompleted.withLockedValue({ old in let previous = old; old = true; return previous }) {
                    arrived.succeed(())
                }
            }
        }
        context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: completion)
    }
}

/// HTTP/1.1 adapter conformance with real loopback sockets and injected deadlines.
@Suite struct HTTPAdapterTests {
    /// Separate bounded pools share a single 2 + 62 rate authority. Retained ordinary response
    /// streams cannot consume the last initial connection, nor can initial traffic borrow ordinary slots.
    /// - Throws: Unexpected construction, transport, saturation or shutdown failures.
    @Test func splitPoolsKeepCallbacksAndOrdinaryProgress() async throws {
        let peer = try await HTTPTestPeer.open()
        let initial = try NIOHTTPTransport(configuration: .init(maximumConnections: 2, maximumConnectionsPerOrigin: 1))
        let ordinary = try NIOHTTPTransport(configuration: .init(maximumConnections: 30, maximumConnectionsPerOrigin: 7))
        let clock = ContinuousClock()
        let policy = try SchedulingPolicy(reservedInitialRequests: 2)
        let store = InProcessRateLimitStore<ContinuousClock.Instant>(policy: policy)
        let callbacks = RateLimitCoordinator(clock: clock, store: store)
        let general = RateLimitCoordinator(clock: clock, store: store)
        let context = TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(30)))
        do {
            var held: [HTTPResponse] = []
            let get = HTTPRequest(method: "GET", url: peer.url())
            for _ in 0..<7 { held.append(try await ordinary.execute(get, context: context)) }
            #expect(await ordinary.connectionCounts().active == 7)
            await #expect(throws: NIOAdapterFailure.capacityExceeded) { try await ordinary.execute(get, context: context) }
            let occupied = try await initial.execute(get, context: context)
            await #expect(throws: NIOAdapterFailure.capacityExceeded) { try await initial.execute(get, context: context) }
            _ = try await collect(occupied)
            let route = PoolPeer(transport: initial, destination: peer.url("/callback"))
            for index in 1...16 {
                let token = try InteractionToken("loopback-\(index)")
                let client = RESTClient(credential: .interaction(token), identity: .init(), transport: route,
                                        coordinator: callbacks, clock: clock)
                _ = try await client.execute(InteractionEndpoints.createResponse(interactionID: .init(rawValue: UInt64(index)),
                    token: token, response: .deferredMessage(ephemeral: true)), deadline: clock.now.advanced(by: .seconds(3)))
                #expect(await initial.connectionCounts().idle == 1)
                if index == 8 {
                    _ = try await collect(held.removeLast())
                    let client = RESTClient(credential: .none, identity: .init(),
                                            transport: PoolPeer(transport: ordinary, destination: peer.url()),
                                            coordinator: general, clock: clock)
                    let read = try Endpoint(method: "GET", path: ["test"], authentication: .none, decode: { $0 })
                    #expect(try await client.execute(read) == Data("hello\0world".utf8))
                }
            }
            for response in held { _ = try await collect(response) }
            #expect(peer.requests.withLockedValue { $0 } == 25)
            #expect(await ordinary.connectionCounts().idle == 7)
            #expect(await store.snapshot().activeCount == 0)
        } catch {
            await callbacks.close(); await general.close()
            await ordinary.close(); await initial.close(); await peer.close()
            throw error
        }
        await callbacks.close(); await general.close()
        await ordinary.close(); await initial.close(); await peer.close()
        for transport in [initial, ordinary] {
            let final = await transport.connectionCounts()
            #expect(final.active == 0 && final.idle == 0)
        }
    }

    /// Upload collection runs after fresh connect or idle reuse. Count actual request heads at the peer.
    /// - Parameters:
    ///   - milliseconds: One millisecond before, at or after the send cutoff.
    ///   - reuse: Prewarm the single channel before advancing the injected clock.
    /// - Throws: Unexpected loopback, validation or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [999, 1_000, 1_001], [false, true])
    func uploadGrantExpiry(_ milliseconds: Int, _ reuse: Bool) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: .init(maximumConnections: 1, maximumConnectionsPerOrigin: 1))
        let clock = ManualClock(), resources = ResourceCounter()
        let context = TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(5)))
        let gate = HTTPSubmissionGate(context: context, expiresAt: clock.now.advanced(by: .seconds(1)))
        do {
            if reuse {
                _ = try await collect(transport.execute(HTTPRequest(method: "GET", url: peer.url()), context: context))
                #expect(await transport.connectionCounts().idle == 1)
            }
            let lease = await resources.acquire()
            let body = try BodyStream(maximumChunkBytes: 1, next: {
                try clock.advance(by: .milliseconds(milliseconds))
                return nil
            }, close: { await lease.release() })
            let request = HTTPRequest(method: "POST", url: peer.url("/echo"), body: body)
            if milliseconds < 1_000 {
                _ = try await collect(transport.execute(request, context: context, submission: gate))
            } else {
                await #expect(throws: TransportFailure.deadlineExceeded) {
                    try await transport.execute(request, context: context, submission: gate)
                }
            }
            #expect(gate.didBegin == (milliseconds < 1_000))
            #expect(peer.requests.withLockedValue { $0 } == (reuse ? 1 : 0) + (milliseconds < 1_000 ? 1 : 0))
            #expect(await resources.snapshot().live == 0)
            #expect(await transport.connectionCounts().active == 0)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close()
        await peer.close()
        #expect(clock.pendingSleepCount == 0)
    }

    /// A peer may close with its entire bounded response still unread by the caller.
    /// - Parameter framing: Explicit Content-Length or EOF-delimited HTTP response framing.
    /// - Throws: Loopback setup, unexpected parser overflow or body mismatch.
    /// Consumption begins only after server close, with no scheduling sleeps or larger read chunks.
    @Test(arguments: ["length", "eof"])
    func closedResponseRetainsExactAggregateLimit(_ framing: String) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: .init(maximumResponseBytes: 262_144, chunkBytes: 8_192))
        let clock = ContinuousClock()
        do {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/closed/\(framing)/exact")),
                context: .init(clock: clock, deadline: clock.now.advanced(by: .seconds(10))))
            #expect(response.status == 200)
            #expect(response.headers.first { $0.name.lowercased() == "content-length" }?.value == (framing == "length" ? "262144" : nil))
            #expect(!response.headers.contains { $0.name.lowercased() == "transfer-encoding" })
            #expect(response.headers.first { $0.name.lowercased() == "connection" }?.value == "close")
            try await peer.arrived.futureResult.get()
            #expect(try await collect(response, bound: 8_192) == Data(repeating: 165, count: 262_144))
            let counts = await transport.connectionCounts()
            #expect(counts.active == 0 && counts.idle == 0)
            #expect(peer.requests.withLockedValue { $0 } == 1)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// Drains varied native slices in wire order after a peer has closed with a
    /// complete unread response. Small odd chunks create a substantial FIFO backlog;
    /// partial final chunks and repeated EOF retain the same ownership contract.
    /// A later request must succeed through a fresh connection without a stale lease.
    /// - Parameters:
    ///   - framing: Explicit Content-Length or EOF-delimited response framing.
    ///   - chunkBytes: Positive maximum output size, including odd byte boundaries.
    /// - Throws: Local peer, parser, chunk ordering or cleanup assertion failures.
    @Test(arguments: ["length", "eof"], [257, 4_096])
    func closedPatternBacklogPreservesOrder(_ framing: String, _ chunkBytes: Int) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: .init(maximumConnections: 1,
            maximumConnectionsPerOrigin: 1, maximumResponseBytes: 262_144, chunkBytes: chunkBytes))
        let expected = Data((0..<262_144).map { UInt8(truncatingIfNeeded: $0 ^ ($0 >> 8) ^ ($0 >> 16)) })
        let clock = ContinuousClock()
        do {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/closed/\(framing)/pattern/exact")),
                context: .init(clock: clock, deadline: clock.now.advanced(by: .seconds(10))))
            try await peer.arrived.futureResult.get()
            let body = try #require(response.body)
            var iterator = body.makeAsyncIterator()
            var offset = 0
            while let chunk = try await iterator.next() {
                #expect(!chunk.isEmpty && chunk.count <= chunkBytes)
                #expect(offset + chunk.count <= expected.count)
                guard offset + chunk.count <= expected.count else { break }
                #expect(chunk == expected.subdata(in: offset..<(offset + chunk.count)))
                offset += chunk.count
            }
            #expect(offset == expected.count)
            #expect(try await iterator.next() == nil)
            await body.close(); await body.close()
            let drained = await transport.connectionCounts()
            #expect(drained.active == 0 && drained.idle == 0)
            let following = try await transport.execute(HTTPRequest(method: "GET", url: peer.url()),
                context: .init(clock: clock, deadline: clock.now.advanced(by: .seconds(10))))
            #expect(try await collect(following, bound: chunkBytes) == Data("hello\0world".utf8))
            let reused = await transport.connectionCounts()
            #expect(reused.active == 0 && reused.idle == 1)
            #expect(peer.requests.withLockedValue { $0 } == 2)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// Advertised and unadvertised responses exceeding the same aggregate budget by one byte fail closed.
    /// - Parameter framing: Explicit Content-Length rejects at headers; EOF framing rejects while reading.
    /// - Throws: Loopback setup or unexpected response/cleanup failure.
    @Test(arguments: ["length", "eof"])
    func closedResponseRejectsOneByteOverAggregateLimit(_ framing: String) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: .init(maximumResponseBytes: 262_144, chunkBytes: 8_192))
        let clock = ContinuousClock()
        await #expect(throws: NIOAdapterFailure.responseTooLarge) {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/closed/\(framing)/overflow")),
                context: .init(clock: clock, deadline: clock.now.advanced(by: .seconds(10))))
            #expect(!response.headers.contains { ["content-length", "transfer-encoding"].contains($0.name.lowercased()) })
            try await peer.arrived.futureResult.get()
            _ = try await collect(response, bound: 8_192)
        }
        let counts = await transport.connectionCounts()
        #expect(counts.active == 0 && counts.idle == 0)
        #expect(peer.requests.withLockedValue { $0 } == 1)
        await transport.close(); await peer.close()
    }

    /// Closing a caller-owned unread EOF backlog releases its lease without consuming or reusing the socket.
    /// - Throws: Local setup or unexpected ownership-transfer failure.
    @Test func closeUnreadClosedResponseReleasesLease() async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: .init(maximumResponseBytes: 262_144, chunkBytes: 8_192))
        let clock = ContinuousClock()
        do {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/closed/eof/exact")),
                context: .init(clock: clock, deadline: clock.now.advanced(by: .seconds(10))))
            try await peer.arrived.futureResult.get()
            await response.body?.close(); await response.body?.close()
            let counts = await transport.connectionCounts()
            #expect(counts.active == 0 && counts.idle == 0)
            #expect(peer.requests.withLockedValue { $0 } == 1)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// Consumes a caller-owned body and verifies every emitted chunk fits its budget.
    /// - Parameters:
    ///   - response: Response whose body ownership transfers into this helper.
    ///   - bound: Positive expected output chunk ceiling.
    /// - Returns: Concatenated body, empty when absent.
    /// - Throws: Body producer errors; cleanup runs on both success and failure.
    private func collect(_ response: HTTPResponse, bound: Int = 16_384) async throws -> Data {
        guard let body = response.body else { return Data() }
        do {
            var output = Data()
            for try await chunk in body { #expect(chunk.count <= bound); output.append(chunk) }
            await body.close(); return output
        } catch { await body.close(); throw error }
    }

    /// Confirms exact body bytes, duplicate headers, informational response handling
    /// and pool reuse over repeated exchanges without leaked active reservations.
    /// - Parameter route: Valid path selecting ordinary or informational response.
    /// - Throws: Bind, execute or body-read failure.
    @Test(arguments: ["/ok", "/info"])
    func roundTripAndReuse(_ route: String) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration(chunkBytes: 4))
        do {
            for _ in 0..<3 {
                let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url(route)), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
                #expect(response.status == 200)
                #expect(response.headers.filter { $0.name.lowercased() == "x-duplicate" }.map(\.value) == ["one", "two"])
                #expect(try await collect(response, bound: 4) == Data("hello\0world".utf8))
                let counts = await transport.connectionCounts()
                #expect(counts.active == 0); #expect(counts.idle == 1)
            }
            #expect(peer.requests.withLockedValue { $0 } == 3)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await transport.close(); await peer.close()
        let counts = await transport.connectionCounts(); #expect(counts.active == 0 && counts.idle == 0)
    }


    /// Captures connection allocation, response transfer, reuse and disposal while keeping request data private.
    /// - Throws: Unexpected loopback setup, bounded body collection or adapter failure.
    @Test func httpTraceSeparatesPoolAndBodyOwnership() async throws {
        let recorder = LogRecorder()
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        do {
            try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
                for _ in 0..<2 {
                    let request = HTTPRequest(method: "GET", url: peer.url("/ok?token=PRIVATE_QUERY"),
                        headers: [.init(name: "X-Private", value: "PRIVATE_HEADER")])
                    let response = try await transport.execute(request, context: TransportContext(clock: ContinuousClock()))
                    #expect(try await collect(response) == Data("hello\0world".utf8))
                }
                await transport.close()
            }
        } catch { await transport.close(); await peer.close(); throw error }
        await peer.close()
        let entries = recorder.entries
        let reservations = entries.filter { $0.metadata["dk.event"] == "nio.http.pool.reserved" }
        #expect(reservations.map { $0.metadata["dk.reused"]?.description } == ["false", "true"])
        #expect(entries.filter { $0.metadata["dk.event"] == "nio.http.connection.connected" }.count == 1)
        #expect(entries.filter { $0.label == "discordkit.nio.http.body" && $0.level == .trace }.count == 2)
        #expect(entries.filter { $0.metadata["dk.event"] == "nio.http.pool.returned" }.count == 2)
        #expect(entries.last?.level == .info && entries.last?.metadata["dk.event"] == "nio.http.closed")
        let counts = await transport.connectionCounts()
        #expect(counts.active == 0 && counts.idle == 0)
        let rendered = String(describing: entries.map { ($0.message, $0.metadata) })
        #expect(!rendered.contains("PRIVATE_QUERY") && !rendered.contains("PRIVATE_HEADER"))
        #expect(!rendered.contains("127.0.0.1") && !rendered.contains("hello"))
    }

    /// Verifies send-once uploads, zero-length chunks and no automatic redirect replay.
    /// - Throws: Local transport/fixture failure or an unexpected byte mismatch.
    @Test func uploadAndRedirect() async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        let source = HTTPUploadSource()
        let body = try BodyStream(maximumChunkBytes: 3, next: { await source.next() }, close: { await source.close() })
        do {
            let response = try await transport.execute(HTTPRequest(method: "POST", url: peer.url("/echo?q=secret"), body: body), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            #expect(try await collect(response) == Data([0, 128, 255]))
            #expect(await source.closeCount == 1)
            let redirect = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/redirect"), headers: [HTTPHeader(name: "Authorization", value: "sensitive")]), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            #expect(redirect.status == 307); await redirect.body?.close()
            #expect(peer.requests.withLockedValue { $0 } == 2)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// Exercises total/per-origin overload and response ownership; closing an unread
    /// body releases admission so a subsequent request succeeds.
    /// - Throws: Fixture/transport failures.
    @Test func boundedAdmission() async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration(maximumConnections: 1, maximumConnectionsPerOrigin: 1))
        do {
            let first = try await transport.execute(HTTPRequest(method: "GET", url: peer.url()), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            await #expect(throws: NIOAdapterFailure.capacityExceeded) {
                try await transport.execute(HTTPRequest(method: "GET", url: peer.url()), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            }
            await first.body?.close()
            let second = try await transport.execute(HTTPRequest(method: "GET", url: peer.url()), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            #expect(try await collect(second) == Data("hello\0world".utf8))
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// Parent shutdown closes a retained unread stream before stopping its event
    /// loop, including concurrent body/parent close callers. Later reads return EOF
    /// and repeated closes finish without registering callbacks on a stopped loop.
    /// - Parameter concurrentBodyClose: Whether body closure races the first parent close.
    /// - Throws: Local setup, execution or unexpected retained-body read failures.
    @Test(arguments: [false, true])
    func retainedResponseAfterParentClose(_ concurrentBodyClose: Bool) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        do {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url()),
                context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            let body = try #require(response.body)
            if concurrentBodyClose {
                async let first: Void = transport.close()
                async let second: Void = body.close()
                async let third: Void = transport.close()
                async let fourth: Void = body.close()
                _ = await (first, second, third, fourth)
            } else { await transport.close() }
            var iterator = body.makeAsyncIterator()
            #expect(try await iterator.next() == nil)
            #expect(try await iterator.next() == nil)
            async let parentAgain: Void = transport.close()
            async let bodyAgain: Void = body.close()
            _ = await (parentAgain, bodyAgain)
            let counts = await transport.connectionCounts()
            #expect(counts.active == 0 && counts.idle == 0)
            #expect(peer.requests.withLockedValue { $0 } == 1)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// A registered response-body operation remains owned until its native read
    /// ends. A virtual-clock registration barrier starts shutdown, cancellation or
    /// expiration without sleeps; every path releases its slot and later reads yield EOF.
    /// - Parameter termination: Parent close, caller cancellation or clock expiration.
    /// - Throws: Fixture setup, deterministic barrier or unexpected read failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["close", "cancel", "deadline"])
    func pendingBodyReadTermination(_ termination: String) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        let reading = TestBarrier()
        let registrations = NIOLockedValueBox(0)
        let clock = ManualClock(onSleepScheduled: {
            if registrations.withLockedValue({ count in count += 1; return count }) == 2 { reading.open() }
        })
        do {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/hold-body")),
                context: TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(60))))
            let body = try #require(response.body)
            let operation = Task {
                var iterator = body.makeAsyncIterator()
                return try await iterator.next()
            }
            try await reading.wait()
            if termination == "close" {
                async let first: Void = transport.close()
                async let second: Void = transport.close()
                _ = await (first, second)
            } else if termination == "cancel" { operation.cancel() }
            else { try clock.advance(by: .seconds(60)) }
            do {
                let value = try await operation.value
                #expect(termination == "close")
                #expect(value == nil)
            } catch {
                if termination == "cancel" { #expect(error is CancellationError) }
                else if termination == "deadline" { #expect(error as? TransportFailure == .deadlineExceeded) }
                else { throw error }
            }
            #expect(clock.pendingSleepCount == 0)
            var iterator = body.makeAsyncIterator()
            #expect(try await iterator.next() == nil)
            await body.close()
            let counts = await transport.connectionCounts()
            #expect(counts.active == 0 && counts.idle == 0)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// Parent shutdown joins a pending header exchange before releasing its native
    /// event loop. The uncancelled caller observes closure and retains no pool slot.
    /// - Throws: Fixture setup or unexpected exchange completion failures.
    @Test func closePendingHeaderRead() async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        let operation = Task {
            try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/hold")),
                context: TransportContext(clock: ContinuousClock()))
        }
        try await peer.arrived.futureResult.get()
        async let first: Void = transport.close()
        async let second: Void = transport.close()
        _ = await (first, second)
        await #expect(throws: TransportFailure.closed) { try await operation.value }
        let counts = await transport.connectionCounts()
        #expect(counts.active == 0 && counts.idle == 0)
        await transport.close(); await peer.close()
    }

    /// Uses a virtual clock/barrier to terminate a real pending header read without
    /// sleeps, and proves failed exchanges return all active resource slots.
    /// - Parameter deadline: Whether virtual expiration or task cancellation wins.
    /// - Throws: Fixture setup or cancellation assertion failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func cancelPendingRead(_ deadline: Bool) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        let clock = ManualClock()
        let context = TransportContext(clock: clock, deadline: deadline ? clock.now.advanced(by: .seconds(1)) : nil)
        let gate = HTTPSubmissionGate(context: context)
        let task = Task {
            try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/hold")), context: context, submission: gate)
        }
        try await peer.arrived.futureResult.get()
        #expect(gate.didBegin)
        if deadline { try clock.advance(by: .seconds(1)) } else { task.cancel() }
        do { _ = try await task.value; Issue.record("Pending read unexpectedly succeeded") }
        catch {
            if deadline { #expect(error as? TransportFailure == .deadlineExceeded) }
            else { #expect(error is CancellationError) }
        }
        let counts = await transport.connectionCounts(); #expect(counts.active == 0)
        await transport.close(); await peer.close()
    }

    /// Ensures known oversized bodies fail before ownership transfer and oversized
    /// uploads close their single-use source while sending no bytes.
    /// - Throws: Local setup/transport failures.
    @Test func byteLimits() async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration(maximumRequestBytes: 2, maximumResponseBytes: 16))
        do {
            await #expect(throws: NIOAdapterFailure.responseTooLarge) {
                try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/large")), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            }
            let source = HTTPUploadSource()
            let body = try BodyStream(maximumChunkBytes: 3, next: { await source.next() }, close: { await source.close() })
            await #expect(throws: NIOAdapterFailure.requestTooLarge) {
                try await transport.execute(HTTPRequest(method: "POST", url: peer.url("/echo"), body: body), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            }
            #expect(await source.closeCount == 1)
            #expect(peer.requests.withLockedValue { $0 } == 1)
        }
        await transport.close(); await peer.close()
    }

    /// Accepts HEAD/304 representation length metadata beyond the body byte cap,
    /// preserves that header, emits an empty body and safely reuses the connection.
    /// The following ordinary GET still enforces the same finite response budget.
    /// - Parameters:
    ///   - method: HEAD or GET, selecting bodyless method/status semantics.
    ///   - route: Matching fixture path advertising a one-billion-byte representation.
    ///   - status: Expected final HTTP status, 200 for HEAD or 304 for GET.
    /// - Throws: Fixture, response parsing or unexpected body failures.
    @Test(arguments: [("HEAD", "/metadata", 200), ("GET", "/not-modified", 304)])
    func bodylessLengthMetadata(_ method: String, _ route: String, _ status: Int) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration(maximumResponseBytes: 16))
        do {
            let clock = ContinuousClock()
            let context = TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(5)))
            let response = try await transport.execute(HTTPRequest(method: method, url: peer.url(route)), context: context)
            #expect(response.status == status)
            #expect(response.headers.contains { $0.name.lowercased() == "content-length" && $0.value == "1000000000" })
            #expect(try await collect(response).isEmpty)
            let counts = await transport.connectionCounts()
            #expect(counts.active == 0 && counts.idle == 1)
            let ordinary = try await transport.execute(HTTPRequest(method: "GET", url: peer.url()), context: context)
            #expect(try await collect(ordinary) == Data("hello\0world".utf8))
            await #expect(throws: NIOAdapterFailure.responseTooLarge) {
                try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/large")), context: context)
            }
            #expect(peer.requests.withLockedValue { $0 } == 3)
        } catch { await transport.close(); await peer.close(); throw error }
        await transport.close(); await peer.close()
    }

    /// Suspends a producer before any HTTP bytes are sent, then terminates its
    /// exchange by pool close, cancellation or a virtual deadline. Producer cleanup
    /// must unblock the pull exactly once, with zero retained slots or wire requests.
    /// - Parameter termination: `close`, `cancel` or `deadline`, each using barriers
    ///   rather than timing-dependent sleeps. Older hosts skip unavailable test clocks.
    /// - Throws: Fixture setup, barrier or unexpected operation completion failure.
    @Test(arguments: ["close", "cancel", "deadline"])
    func pendingUploadTermination(_ termination: String) async throws {
        guard #available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *) else { return }
        let peer = try await HTTPTestPeer.open()
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        let pulling = TestBarrier()
        let unblock = TestBarrier(onWaitScheduled: { pulling.open() })
        let closeCount = NIOLockedValueBox(0)
        let body = try BodyStream(maximumChunkBytes: 1, next: {
            try await unblock.wait()
            return nil
        }, close: {
            closeCount.withLockedValue { $0 += 1 }
            unblock.open()
        })
        let clock = ManualClock()
        let context = TransportContext(clock: clock, deadline: termination == "deadline" ? clock.now.advanced(by: .seconds(1)) : nil)
        let gate = HTTPSubmissionGate(context: context)
        let operation = Task {
            try await transport.execute(HTTPRequest(method: "POST", url: peer.url("/echo"), body: body),
                                        context: context, submission: gate)
        }
        try await pulling.wait()
        if termination == "close" { await transport.close() }
        else if termination == "cancel" { operation.cancel() }
        else { try clock.advance(by: .seconds(1)) }
        do {
            let response = try await operation.value
            await response.body?.close()
            Issue.record("Terminated upload unexpectedly returned a response")
        } catch {
            if termination == "close" { #expect(error as? TransportFailure == .closed) }
            else if termination == "cancel" { #expect(error is CancellationError) }
            else { #expect(error as? TransportFailure == .deadlineExceeded) }
        }
        #expect(!gate.didBegin)
        #expect(closeCount.withLockedValue { $0 } == 1)
        #expect(clock.pendingSleepCount == 0)
        var iterator = body.makeAsyncIterator()
        #expect(try await iterator.next() == nil)
        #expect(peer.requests.withLockedValue { $0 } == 0)
        let counts = await transport.connectionCounts()
        #expect(counts.active == 0 && counts.idle == 0)
        await transport.close(); await transport.close(); await peer.close()
    }

    /// Qualifies full trust-chain/hostname validation using a local public test cert.
    /// - Parameters:
    ///   - trusted: Whether the explicit test root is installed.
    ///   - hostname: Whether the requested host matches the localhost certificate.
    /// - Throws: Fixture or positive TLS exchange failure.
    @Test(arguments: [(true, true), (false, true), (true, false)])
    func tlsVerification(_ trusted: Bool, _ hostname: Bool) async throws {
        let peer = try await HTTPTestPeer.open(tls: true)
        let bytes = try Data(contentsOf: HTTPTestPeer.fixtureURL(named: "localhost-cert"))
        let policy = try TLSPolicy(additionalTrustRootsPEM: trusted ? Array(bytes) : nil)
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration(), tls: policy)
        let url = hostname ? peer.url(tls: true) : URL(string: "https://127.0.0.1:\(peer.channel.localAddress!.port!)/ok")!
        do {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: url), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            #expect(trusted && hostname)
            #expect(try await collect(response) == Data("hello\0world".utf8))
        } catch {
            if trusted && hostname { await transport.close(); await peer.close(); throw error }
            #expect(error as? NIOAdapterFailure == .connectionFailed)
        }
        await transport.close(); await peer.close()
    }

    /// Rejects request injection, unsupported schemes, embedded credentials and
    /// framing overrides before network activity, preserving redacted failures.
    /// - Parameter input: Malformed request shape.
    /// - Throws: Adapter setup errors.
    @Test(arguments: ["scheme", "userinfo", "fragment", "method", "name", "value", "framing", "hostCRLF", "hostNUL"])
    func requestValidation(_ input: String) async throws {
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        let url = URL(string: input == "scheme" ? "file:///tmp/a" : input == "userinfo" ? "https://user:secret@example.com" : input == "fragment" ? "https://example.com/#secret" : input == "hostCRLF" ? "http://foo%0d%0abar/" : input == "hostNUL" ? "http://foo%00bar/" : "http://127.0.0.1:1/")!
        let headers: [HTTPHeader] = input == "name" ? [HTTPHeader(name: "Bad Name", value: "x")] : input == "value" ? [HTTPHeader(name: "X-Key", value: "secret\r\nInjected: true")] : input == "framing" ? [HTTPHeader(name: "Content-Length", value: "0")] : []
        await #expect(throws: NIOAdapterFailure.invalidRequest) {
            try await transport.execute(HTTPRequest(method: input == "method" ? "BAD METHOD" : "GET", url: url, headers: headers), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
        }
        let counts = await transport.connectionCounts(); #expect(counts.active == 0 && counts.idle == 0)
        await transport.close()
    }

    /// Rejects an encoded host control byte before either transport reserves a connection.
    /// - Parameter scheme: The scheme for the HTTP or WebSocket request target.
    /// - Throws: A fixture failure if the URL cannot be constructed.
    @Test(arguments: ["http", "ws"])
    func encodedHostControlFailsDuringRequestValidation(_ scheme: String) throws {
        let url = try #require(URL(string: "\(scheme)://foo%00bar/"))
        let request = HTTPRequest(method: "GET", url: url)
        #expect(throws: NIOAdapterFailure.invalidRequest) {
            try NIORequestTarget(request, webSocket: scheme == "ws", headerLimit: 1024)
        }
    }

    /// Rejects invalid numeric configurations and malformed custom trust roots.
    /// No invalid configuration allocates an event loop or opens a network socket.
    @Test func configurationValidation() {
        #expect(throws: TransportFailure.invalidLimit) { try NIOHTTPConfiguration(maximumConnections: 0) }
        #expect(throws: TransportFailure.invalidLimit) { try NIOHTTPConfiguration(maximumConnectionsPerOrigin: 33) }
        #expect(throws: TransportFailure.invalidLimit) { try NIOHTTPConfiguration(maximumRequestBytes: -1) }
        #expect(throws: TransportFailure.invalidLimit) { try NIOHTTPConfiguration(maximumResponseBytes: -1) }
        #expect(throws: TransportFailure.invalidLimit) { try NIOHTTPConfiguration(maximumHeaderBytes: 0) }
        #expect(throws: TransportFailure.invalidLimit) { try NIOHTTPConfiguration(chunkBytes: 0) }
        #expect(throws: NIOAdapterFailure.connectionFailed) { try TLSPolicy(additionalTrustRootsPEM: [1, 2, 3]) }
    }
}

/// A finite producer with empty and binary chunks plus observable exactly-once close.
private actor HTTPUploadSource {
    var chunks = [Data(), Data([0, 128, 255])]
    var closeCount = 0

    /// Returns one chunk per demand without timers or external I/O.
    /// - Returns: Next chunk, including empty first chunk, or nil at EOF.
    func next() -> Data? { chunks.isEmpty ? nil : chunks.removeFirst() }

    /// Records source release so producer errors and successful EOF can be asserted.
    func close() { closeCount += 1 }
}

/// Reuses the same observable HTTP contract against every published client backend.
private enum HTTPBackend: CaseIterable, Sendable {
    case nio
    #if canImport(Darwin)
    case foundation
    #endif

    /// Creates a backend with identical caller-visible 16 KiB chunk limits.
    /// - Returns: Owned send-once transport, requiring explicit close after the test.
    /// - Throws: Invalid configuration or TLS initialization errors.
    func make() throws -> any HTTPTransport & TransportResource {
        switch self {
        case .nio: try NIOHTTPTransport(configuration: NIOHTTPConfiguration())
        #if canImport(Darwin)
        case .foundation: FoundationHTTPTransport(configuration: try FoundationTransportConfiguration())
        #endif
        }
    }
}

/// Shared success, redirect and resource-close contract, independent of wire details.
@Suite private struct SharedHTTPConformanceTests {
    /// Holding the only response slot must expose the same refusal to raw and typed callers.
    /// - Parameter backend: The adapter whose one-operation pool remains occupied.
    /// - Throws: Unexpected peer, setup, exchange or cleanup errors.
    @Test(arguments: HTTPBackend.allCases)
    func typedPoolRefusal(_ backend: HTTPBackend) async throws {
        let peer = try await HTTPTestPeer.open()
        do {
            switch backend {
            case .nio:
                let transport = try NIOHTTPTransport(configuration: .init(maximumConnections: 1,
                    maximumConnectionsPerOrigin: 1))
                try await checkRefusal(peer, transport, expected: NIOAdapterFailure.capacityExceeded)
                let counts = await transport.connectionCounts()
                #expect(counts.active == 0 && counts.idle == 0)
            #if canImport(Darwin)
            case .foundation:
                let transport = FoundationHTTPTransport(configuration: try .init(maximumConcurrentOperations: 1))
                try await checkRefusal(peer, transport, expected: FoundationTransportFailure.admissionRejected)
            #endif
            }
        } catch { await peer.close(); throw error }
        await peer.close()
    }

    /// Exercises a typed callback and a replay-safe read. Neither may enter the gate or retry.
    /// - Parameters:
    ///   - peer: Loopback listener counting all incoming request heads.
    ///   - transport: One-operation adapter closed on every exit path.
    ///   - expected: Payload-free native admission error exposed at both boundaries.
    /// - Throws: Unexpected setup, exchange or descriptor validation failures.
    private func checkRefusal<Failure: Error & Equatable>(_ peer: HTTPTestPeer,
        _ transport: any HTTPTransport & TransportResource, expected: Failure) async throws {
        let clock = ContinuousClock()
        let rates = RateLimitCoordinator(clock: clock)
        let deadline = clock.now.advanced(by: .seconds(10))
        let context = TransportContext(clock: clock, deadline: deadline)
        do {
            let token = try InteractionToken("loopback")
            let callback = try InteractionEndpoints.createResponse(interactionID: .init(rawValue: 1),
                token: token, response: .deferredMessage(ephemeral: true))
            let read = try Endpoint(method: "GET", path: ["read"], authentication: .none,
                                    retrySafety: .safe, decode: { $0 })
            let route = PoolPeer(transport: transport, destination: peer.url("/callback"))
            let client = RESTClient(credential: .interaction(token), identity: .init(), transport: route,
                                    coordinator: rates, clock: clock)
            let reader = RESTClient(credential: .none, identity: .init(), transport: route,
                                    coordinator: rates, clock: clock, retryPolicy: .init(initialBackoff: .zero))
            let get = HTTPRequest(method: "GET", url: peer.url())
            let held = try await transport.execute(get, context: context)
            await #expect(throws: expected) {
                let unexpected = try await transport.execute(get, context: context)
                await unexpected.body?.close()
            }
            await #expect(throws: expected) { try await client.execute(callback, deadline: deadline) }
            await #expect(throws: expected) { try await reader.execute(read, deadline: deadline) }
            #expect(route.submissions.withLockedValue { $0 } == [false, false])
            #expect(peer.requests.withLockedValue { $0 } == 1)
            await held.body?.close()
            let state = await rates.snapshot()
            #expect(state.activeCount == 0 && state.queuedCount == 0 && state.orderedOperationsCount == 0)
            #expect(state.reservedMetadataCount == 0)
        } catch { await rates.close(); await transport.close(); throw error }
        await rates.close(); await transport.close()
    }

    /// Sends ordinary and redirect exchanges through the identical local peer and
    /// verifies EOF/explicit close ownership and absence of hidden redirect replay.
    /// - Parameter backend: Published concrete adapter selected by parameterization.
    /// - Throws: Local setup, execution or body iteration failure.
    @Test(arguments: HTTPBackend.allCases)
    func conformance(_ backend: HTTPBackend) async throws {
        let peer = try await HTTPTestPeer.open()
        let transport = try backend.make()
        do {
            let response = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/ok?token=private")), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(10))))
            #expect(response.status == 200)
            var output = Data()
            if let body = response.body {
                for try await chunk in body { #expect(chunk.count <= 16_384); output.append(chunk) }
                await body.close()
            }
            #expect(output == Data("hello\0world".utf8))
            let redirect = try await transport.execute(HTTPRequest(method: "GET", url: peer.url("/redirect")), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            #expect(redirect.status == 307); await redirect.body?.close()
            #expect(peer.requests.withLockedValue { $0 } == 2)
            await transport.close(); await transport.close()
            await #expect(throws: TransportFailure.closed) {
                try await transport.execute(HTTPRequest(method: "GET", url: peer.url()), context: TransportContext(clock: ContinuousClock(), deadline: ContinuousClock().now.advanced(by: .seconds(5))))
            }
        } catch { await transport.close(); await peer.close(); throw error }
        await peer.close()
    }
}

/// Test-only origin substitution. Routes only synthetic payloads to the fixture's loopback listener.
private struct PoolPeer: HTTPTransport {
    let transport: any HTTPTransport
    let destination: URL
    /// One observation per attempt, including local failures before first submission.
    let submissions = NIOLockedValueBox([Bool]())

    /// Legacy calls share the same transfer path and original deadline.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws -> HTTPResponse
    where C.Duration == Duration {
        try await execute(request, context: context, submission: .init(context: context))
    }

    /// Replaces the fixed API origin while preserving method, upload, grant and ownership.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>,
                           submission: HTTPSubmissionGate<C>) async throws -> HTTPResponse where C.Duration == Duration {
        defer { submissions.withLockedValue { $0.append(submission.didBegin) } }
        let local = HTTPRequest(method: request.method, url: destination, body: request.body)
        return try await transport.execute(local, context: context, submission: submission)
    }
}

/// Uploads must finish at their original producer before the destination obtains permission.
@Suite(.timeLimit(.minutes(1)))
private struct UploadCompletionTests {
    /// A body can yield the same bytes before either EOF or an unrelated owner's forced close.
    /// - Parameters:
    ///   - backend: Destination adapter, distinct from the source owner.
    ///   - mode: Terminal outcome on an empty or two-chunk producer.
    /// - Throws: Unexpected setup, cancellation or resource cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: HTTPBackend.allCases, ["empty", "complete", "before", "during", "throw", "cancel"])
    func uploadRequiresNaturalEnd(_ backend: HTTPBackend, _ mode: String) async throws {
        for typed in [false, true] {
            let pulls = NIOLockedValueBox(0), closes = NIOLockedValueBox(0)
            let barrier = TestBarrier()
            let source = try BodyStream(maximumChunkBytes: 1, next: {
                let step = pulls.withLockedValue { $0 += 1; return $0 }
                if mode == "empty" || step > 2 { return nil }
                if step == 1 { return Data([97]) }
                if mode == "throw" { throw TestSupportFailure.scripted("Producer failed") }
                if mode == "during" || mode == "cancel" { try await barrier.wait() }
                return Data([98])
            }, close: { closes.withLockedValue { $0 += 1 }; barrier.open() })
            if mode == "before" { await source.close() }
            let expected = mode == "empty" ? Data() : mode == "complete" ? Data([97, 98]) : nil
            try await upload(source, to: backend, typed: typed, expected: expected, cancel: mode == "cancel",
                             throwing: mode == "throw",
                             interrupt: mode == "during" || mode == "cancel" ? { @Sendable in barrier.waitingCount == 1 } : nil)
            #expect(closes.withLockedValue { $0 } == 1)
            #expect(barrier.waitingCount == 0)
        }
    }

    /// Shut down the independent source pool before consuming its response or while awaiting its first byte.
    /// - Parameters:
    ///   - backend: Destination owner whose submission gate must stay closed.
    ///   - during: Wait until the native read deadline is registered before shutting down the source.
    /// - Throws: Unobserved registration, unexpected native failure or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: HTTPBackend.allCases, [false, true])
    func independentSourceShutdown(_ backend: HTTPBackend, _ during: Bool) async throws {
        for typed in [false, true] {
            let clock = ManualClock()
            let incoming = try NIOHTTPTransport(configuration: .init(maximumConnections: 1, maximumConnectionsPerOrigin: 1))
            let peer: HTTPTestPeer
            do { peer = try await HTTPTestPeer.open() }
            catch { await incoming.close(); throw error }
            do {
                let get = HTTPRequest(method: "GET", url: peer.url(during ? "/hold-body" : "/ok"))
                let response = try await incoming.execute(get, context: .init(clock: clock, deadline: .init(offset: .seconds(60))))
                let source = try #require(response.body)
                #expect(clock.pendingSleepCount == 0)
                if !during { await incoming.close() }
                try await upload(source, to: backend, typed: typed, expected: nil, owner: incoming,
                                 interrupt: during ? { @Sendable in clock.pendingSleepCount == 1 } : nil)
            } catch {
                await incoming.close()
                await peer.close()
                throw error
            }
            await incoming.close()
            await peer.close()
            let counts = await incoming.connectionCounts()
            #expect(counts.active == 0 && counts.idle == 0 && clock.pendingSleepCount == 0)
        }
    }

    #if canImport(Darwin)
    /// A Foundation response can become a raw or typed upload. Its producer must enforce
    /// the original wire length before a different adapter may send it, including after decoding.
    /// - Parameters:
    ///   - backend: The destination owner, separate from the source session.
    ///   - mode: Complete gzip, missing trailer byte or one byte of two declared raw bytes.
    /// - Throws: Fixture, response transfer or teardown failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: HTTPBackend.allCases, ["complete", "trailer", "plain", "chunkedNoEnd"])
    func responseAsUploadKeepsFraming(_ backend: HTTPBackend, _ mode: String) async throws {
        let encoded = try #require(Data(base64Encoded: "H4sIAAAAAAAC/6uuBQBDv6ajAgAAAA=="))
        var fields = HTTPHeaders([("Connection", "close")])
        if mode == "chunkedNoEnd" { fields.add(name: "Transfer-Encoding", value: "chunked") }
        else { fields.add(name: "Content-Length", value: mode == "plain" ? "2" : "22") }
        if mode != "plain" && mode != "chunkedNoEnd" { fields.add(name: "Content-Encoding", value: "gzip") }
        let data = mode == "plain" ? Data([97]) : mode == "trailer" ? Data(encoded.dropLast()) :
            mode == "chunkedNoEnd" ? Data("{}".utf8) : encoded
        for typed in [false, true] {
            // Use the same 429 and POST as the FIN witness. Foundation can instead reject
            // a short successful GET before returning any stream to forward.
            let peer = try await HTTPTestPeer.open(rejection: .init(headers: fields, body: data, finishConnection: true,
                                                                  terminateWithoutEnd: mode == "chunkedNoEnd"))
            let incoming = FoundationHTTPTransport(configuration: try .init(responseChunkBytes: 1, networkTimeout: 3))
            do {
                let response = try await incoming.execute(HTTPRequest(method: "POST", url: peer.url()),
                                                          context: .init(clock: ContinuousClock()))
                try #require(response.status == 429)
                let source = try #require(response.body)
                try await upload(source, to: backend, typed: typed, expected: mode == "complete" ? Data("{}".utf8) : nil,
                                 throwing: mode != "complete")
                #expect(peer.requests.withLockedValue { $0 } == 1)
            } catch {
                await incoming.close()
                await peer.close()
                throw error
            }
            await incoming.close()
            await peer.close()
        }
    }
    #endif

    /// Forwards the original stream directly or through the typed request factory. The local echo verifies
    /// every byte of an accepted upload. Setup failure cancels and joins the child before releasing its peers.
    /// - Parameters:
    ///   - source: Owned single-use producer.
    ///   - backend: Native adapter for the destination.
    ///   - typed: Whether to exercise the bounded REST wrapper and single-attempt disposition.
    ///   - expected: Exact successful echo, or nil for a definite preflight failure.
    ///   - cancel: Cancel the caller at registration instead of closing the source independently.
    ///   - throwing: The source has its own independent failure instead of an interrupted EOF.
    ///   - owner: Optional source transport to shut down while its read is registered.
    ///   - interrupt: Reports registration of the precise pending read, if one is required.
    /// - Throws: Unexpected transport, registration or teardown errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func upload(_ source: BodyStream, to backend: HTTPBackend, typed: Bool, expected: Data?,
                        cancel: Bool = false, throwing: Bool = false, owner: NIOHTTPTransport? = nil,
                        interrupt: (@Sendable () -> Bool)? = nil) async throws {
        let clock = ContinuousClock(), rates = RateLimitCoordinator(clock: clock)
        let deadline = clock.now.advanced(by: .seconds(10))
        let context = TransportContext(clock: clock, deadline: deadline)
        let adapter = try backend.make()
        let peer: HTTPTestPeer
        do { peer = try await HTTPTestPeer.open() }
        catch { await adapter.close(); await source.close(); throw error }
        let route = PoolPeer(transport: adapter, destination: peer.url("/echo"))
        let evidence = HTTPSubmissionEvidence()
        let post = Task {
            if typed {
                let body = try RequestBody.stream(contentType: "application/octet-stream", maximumBytes: 16) { source }
                let endpoint = try Endpoint(method: "POST", path: ["upload"], authentication: .none,
                                            body: body, retrySafety: .unsafe, decode: { $0 })
                let client = RESTClient(credential: .none, identity: .init(), transport: route, coordinator: rates, clock: clock)
                return try await client.executeSingleAttempt(endpoint, deadline: deadline, evidence: evidence)
            }
            let request = HTTPRequest(method: "POST", url: route.destination, body: source)
            let result = try await route.execute(request, context: context, submission: .init(context: context))
            return try await ResponseBody.collect(result.body, maximumBytes: 16)
        }
        do {
            if let interrupt {
                let end = clock.now.advanced(by: .seconds(5))
                while !interrupt() {
                    try Task.checkCancellation()
                    guard clock.now < end else { throw TestSupportFailure.scripted("Upload did not register") }
                    await Task.yield()
                }
                if cancel { post.cancel() }
                else if let owner { await owner.close() }
                else { await source.close() }
            }
            switch await post.result {
            case .success(let bytes): #expect(expected == bytes)
            case .failure(DiscordError.unknownMutationOutcome): Issue.record("An incomplete upload was submitted")
            case .failure(let error):
                #expect(expected == nil)
                #expect((error is CancellationError) == cancel)
                if !cancel && !throwing {
                    switch backend {
                    case .nio: #expect(error as? NIOAdapterFailure == .invalidRequest)
                    #if canImport(Darwin)
                    case .foundation: #expect(error as? FoundationTransportFailure == .invalidRequest)
                    #endif
                    }
                }
            }
            #expect(route.submissions.withLockedValue { $0 } == [expected != nil])
            #expect(peer.requests.withLockedValue { $0 } == (expected == nil ? 0 : 1))
            if typed { #expect(evidence.snapshot() == (expected == nil ? .notSubmitted : .possiblySubmitted)) }
        } catch {
            post.cancel()
            await source.close()
            await adapter.close()
            await rates.close()
            await peer.close()
            _ = await post.result
            throw error
        }
        async let first: Void = source.close()
        async let second: Void = source.close()
        _ = await (first, second)
        await rates.close()
        await adapter.close()
        await peer.close()
        let state = await rates.snapshot()
        #expect(state.activeCount == 0 && state.reservedMetadataCount == 0)
        #expect(state.queuedCount == 0 && state.orderedOperationsCount == 0)
        if let nio = adapter as? NIOHTTPTransport {
            let counts = await nio.connectionCounts()
            #expect(counts.active == 0 && counts.idle == 0)
        }
    }
}
