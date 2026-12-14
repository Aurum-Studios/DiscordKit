// File: Tests/DiscordFoundationTransportTests/FoundationLoggingTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

#if canImport(Darwin)
import Foundation
import Testing
import DiscordLogging
import DiscordTestSupport
import DiscordTransport
import DiscordFoundationTransport

/// Exercises diagnostics without opening a socket or exposing URL/header credentials.
struct FoundationLoggingTests {
    /// Constructors emit nothing; invalid exchanges and explicit closure remain observable.
    @Test func invalidRequestRedaction() async throws {
        let recorder = LogRecorder()
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let adapter = FoundationHTTPTransport(configuration: try .init())
            let websocket = FoundationWebSocketTransport(configuration: try .init())
            #expect(recorder.entries.isEmpty)
            let request = HTTPRequest(method: "GET", url: URL(string: "https://user:SECRET@example.invalid/SECRET?token=SECRET")!,
                                      headers: [.init(name: "Authorization", value: "SECRET")])
            await #expect(throws: FoundationTransportFailure.invalidRequest) {
                try await adapter.execute(request, context: .init(clock: ContinuousClock()))
            }
            await #expect(throws: FoundationTransportFailure.invalidRequest) {
                try await websocket.connectWebSocket(request, context: .init(clock: ContinuousClock()))
            }
            await adapter.close()
            await websocket.close()
        }
        #expect(recorder.entries.count == 6)
        #expect(recorder.entries.filter { $0.level == .info }.count == 2)
        #expect(recorder.entries.allSatisfy { $0.metadata["dk.event"] != nil })
        #expect(!String(describing: recorder.entries).contains("SECRET"))
    }

    /// A native loopback exchange traces slot ownership, bounded upload, response transfer and body cleanup.
    /// - Throws: Unexpected local peer, request, body collection or native adapter failure.
    @Test func httpBodyTraceShowsOwnershipWithoutContent() async throws {
        let recorder = LogRecorder()
        let peer = try FoundationLoopbackPeer(behavior: .response(Data("HTTP/1.1 200 OK\r\nContent-Length: 7\r\nConnection: close\r\n\r\nPRIVATE".utf8)))
        let url = try await peer.start()
        let adapter = FoundationHTTPTransport(configuration: try .init())
        do {
            try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
                let response = try await adapter.execute(HTTPRequest(method: "GET", url: url,
                    headers: [.init(name: "X-Private", value: "PRIVATE_HEADER")]), context: .init(clock: ContinuousClock()))
                var bytes = Data()
                for try await chunk in try #require(response.body) { bytes.append(chunk) }
                #expect(bytes == Data("PRIVATE".utf8))
                await adapter.close()
            }
        } catch { await adapter.close(); await peer.close(); throw error }
        await peer.close()
        let events = recorder.entries.compactMap { $0.metadata["dk.event"]?.description }
        for event in ["foundation.admission.reserved", "foundation.http.upload.completed", "foundation.http.submitted",
            "foundation.http.body.transferred", "foundation.http.response", "foundation.http.body.cleanup",
            "foundation.admission.released", "foundation.http.closed"] {
            #expect(events.contains(event))
        }
        let cleanup = try #require(recorder.entries.first { $0.metadata["dk.event"] == "foundation.http.body.cleanup" })
        #expect(cleanup.level == .trace && cleanup.metadata["dk.bytes"]?.description == "7")
        #expect(recorder.entries.last?.level == .info)
        let rendered = String(describing: recorder.entries.map { ($0.message, $0.metadata) })
        #expect(!rendered.contains("PRIVATE") && !rendered.contains("127.0.0.1"))
    }

    /// Observes submission only when the gate grants permission after upload collection.
    /// - Parameter outcome: Accept the transfer, expire on the final pull or cancel the transfer from the producer.
    /// - Throws: Unexpected loopback or scripted exchange failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["accepted", "expired", "cancelled"])
    func submissionTraceFollowsGatePermission(_ outcome: String) async throws {
        let recorder = LogRecorder()
        let payload = Data("HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nok".utf8)
        let peer = try FoundationLoopbackPeer(behavior: .response(payload))
        let url = try await peer.start()
        let adapter = FoundationHTTPTransport(configuration: try .init(
            maximumConcurrentOperations: 1, responseChunkBytes: 1))
        let clock = ManualClock()
        let context = TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(5)))
        let gate = HTTPSubmissionGate(context: context, expiresAt: clock.now.advanced(by: .seconds(1)))
        let counter = ResourceCounter()
        do {
            let lease = await counter.acquire()
            let body = try BodyStream(maximumChunkBytes: 1, next: {
                if outcome == "expired" { try clock.advance(by: .seconds(1)) }
                if outcome == "cancelled" { gate.cancel() }
                return nil
            }, close: { await lease.release() })
            let request = HTTPRequest(method: "POST", url: url, body: body)
            try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
                switch outcome {
                case "accepted":
                    let response = try await adapter.execute(request, context: context, submission: gate)
                    #expect(response.status == 200)
                    let responseBody = try #require(response.body)
                    var iterator = responseBody.makeAsyncIterator()
                    // The send permission has expired, while the response context still permits reading.
                    try clock.advance(by: .seconds(1))
                    #expect(try await iterator.next() == Data("o".utf8))
                    try clock.advance(by: .seconds(4))
                    await #expect(throws: TransportFailure.deadlineExceeded) {
                        try await iterator.next()
                    }
                    await responseBody.close()
                case "expired":
                    await #expect(throws: TransportFailure.deadlineExceeded) {
                        try await adapter.execute(request, context: context, submission: gate)
                    }
                default:
                    await #expect(throws: CancellationError.self) {
                        try await adapter.execute(request, context: context, submission: gate)
                    }
                }
                await adapter.close()
            }
        } catch {
            await adapter.close()
            await peer.close()
            throw error
        }
        let accepted = outcome == "accepted"
        let events = recorder.entries.compactMap { $0.metadata["dk.event"]?.description }
        #expect(events.filter { $0 == "foundation.http.upload.completed" }.count == 1)
        #expect(events.filter { $0 == "foundation.http.submitted" }.count == (accepted ? 1 : 0))
        #expect(events.filter { $0 == "foundation.http.body.transferred" }.count == (accepted ? 1 : 0))
        #expect(gate.didBegin == accepted)
        #expect(await peer.requestCount == (accepted ? 1 : 0))
        #expect(await counter.snapshot().live == 0)
        #expect(clock.pendingSleepCount == 0)
        await peer.close()
    }

}
#endif
