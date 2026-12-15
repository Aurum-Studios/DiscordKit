// File: Tests/DiscordInteractionsTests/InteractionRESTSinkTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordHTTP
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
import DiscordInteractions

/// Executes normalized interaction response ownership through the existing real REST policy pipeline.
@Suite(.timeLimit(.minutes(1))) struct InteractionRESTSinkTests {
    /// A local rate queue byte refusal never enters HTTP and keeps the callback claim reusable until expiry.
    /// - Throws: Unexpected callback fixture or policy setup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func localRefusalLeavesPending() async throws {
        let clock = ManualClock(), input = try InteractionLifecycleTests.interaction()
        let transport = try ScriptedHTTPTransport(steps: [{ _ in
            Issue.record("Locally refused callback reached transport")
            return HTTPResponse(status: 204)
        }])
        let coordinator = RateLimitCoordinator(clock: clock,
            policy: .init(maximumQueuedBytes: 0, maximumQueuedBytesPerIdentity: 0))
        let client = RESTClient(credential: .interaction(input.token), identity: RateLimitIdentity(),
            transport: transport, coordinator: coordinator, clock: clock)
        let responder = InteractionResponder(interaction: input, deliveryMode: .gateway, clock: InteractionClock(clock),
            sink: .rest(interaction: input, initialClient: client, continuationClient: client, clock: clock),
            admission: try InteractionAcknowledgementAdmission())
        await #expect(throws: RateLimitFailure.queueFull) { try await responder.deferResponse() }
        #expect(await transport.executionCount == 0)
        #expect(await responder.snapshot() == .pending)
        try clock.advance(by: .seconds(3))
        #expect(await responder.snapshot() == .expired)
        await coordinator.close()
    }

    /// A definite pre-send transport refusal permits an explicit new claim with fresh proof.
    /// - Throws: Unexpected submission, callback or fixture failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func manualRetryAfterDefinitelyUnsentCall() async throws {
        let clock = ManualClock(), input = try InteractionLifecycleTests.interaction()
        let peer = CallbackHandoffPeer(mode: .refuseThenAccept)
        let rates = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .interaction(input.token), identity: .init(),
            transport: peer, coordinator: rates, clock: clock)
        let responder = InteractionResponder(interaction: input, deliveryMode: .gateway, clock: InteractionClock(clock),
            sink: .rest(interaction: input, initialClient: client, continuationClient: client, clock: clock),
            admission: try InteractionAcknowledgementAdmission())
        await #expect(throws: (any Error).self) { try await responder.deferResponse() }
        #expect(await responder.snapshot() == .pending)
        #expect(await peer.posts == 0)
        // The unsent attempt still consumed its provisional rate credit; permit that finite window to pass.
        try clock.advance(by: .seconds(1))
        try await responder.deferResponse()
        #expect(await responder.snapshot() == .acknowledged(.deferredChannelMessageWithSource))
        #expect(await peer.posts == 1)
        #expect(await peer.attempts == 2)
        #expect(await rates.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
        await rates.close()
    }

    /// Cancellation before the first write retains pending; cancellation after it retains uncertainty.
    /// - Parameter before: Selects which side of the transport submission gate is held.
    /// - Throws: Unexpected gate, cleanup or responder failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [true, false]) func cancellationAroundCallbackHandoff(before: Bool) async throws {
        let clock = ManualClock(), input = try InteractionLifecycleTests.interaction()
        let peer = CallbackHandoffPeer(mode: before ? .holdBefore : .holdAfter)
        let rates = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .interaction(input.token), identity: .init(),
            transport: peer, coordinator: rates, clock: clock)
        let responder = InteractionResponder(interaction: input, deliveryMode: .gateway, clock: InteractionClock(clock),
            sink: .rest(interaction: input, initialClient: client, continuationClient: client, clock: clock),
            admission: try InteractionAcknowledgementAdmission())
        let owner = Task { try await responder.deferResponse() }
        try await peer.arrived.wait()
        owner.cancel()
        peer.resume.open()
        await #expect(throws: (any Error).self) { try await owner.value }
        #expect(await responder.snapshot() == (before ? .pending : .indeterminate))
        #expect(await peer.posts == (before ? 0 : 1))
        #expect(await rates.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
        await rates.close()
    }

    /// A complete 429 remains a rejection through a canceled retry wait; a lost second write is uncertain.
    /// - Parameter secondWrite: True advances the rate retry and loses the next submitted exchange.
    /// - Throws: Unexpected rate, callback or barrier failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func completed429RetainsPerAttemptCertainty(secondWrite: Bool) async throws {
        let clock = ManualClock(), input = try InteractionLifecycleTests.interaction()
        let first = TestBarrier()
        let transport = try ScriptedHTTPTransport(steps: [{ _ in
            first.open()
            return try Self.response(Data(#"{"retry_after":1,"global":false}"#.utf8), status: 429)
        }, { _ in
            throw DiscordError.transport(.disconnected)
        }])
        let rates = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .interaction(input.token), identity: .init(),
            transport: transport, coordinator: rates, clock: clock, retryPolicy: .init(maximumAttempts: 2))
        let responder = InteractionResponder(interaction: input, deliveryMode: .gateway, clock: InteractionClock(clock),
            sink: .rest(interaction: input, initialClient: client, continuationClient: client, clock: clock),
            admission: try InteractionAcknowledgementAdmission())
        let owner = Task { try await responder.deferResponse() }
        do {
            try await first.wait()
            try await Self.waitForParkedRetry(rates)
            if secondWrite { try clock.advance(by: .seconds(1)) } else { owner.cancel() }
            await #expect(throws: (any Error).self) { try await owner.value }
            #expect(await responder.snapshot() == (secondWrite ? .indeterminate : .pending))
            #expect(await transport.executionCount == (secondWrite ? 2 : 1))
            #expect(await rates.snapshot().activeCount == 0)
            #expect(clock.pendingSleepCount == 0)
        } catch {
            owner.cancel()
            _ = await owner.result
            await rates.close()
            throw error
        }
        await rates.close()
    }

    /// Waits for the first completed 429 to park the bounded normal retry, without advancing virtual time.
    /// - Parameter rates: The test's isolated rate coordinator.
    /// - Throws: A finite fixture failure if the retry never reaches its observable wait.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    static func waitForParkedRetry(_ rates: RateLimitCoordinator<ManualClock>) async throws {
        for _ in 0..<10_000 {
            if await rates.snapshot().parkedAttemptCount == 1 { return }
            await Task.yield()
        }
        throw TestSupportFailure.scripted("Callback retry did not park")
    }
    /// Gateway receipt sends initial callbacks through dedicated HTTP admission and subsequent mutations through
    /// a different coordinator, preserving path credentials, no Authorization header and typed decoded messages.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func gatewayHTTPResponseAndContinuation() async throws {
        let clock = ManualClock(), input = try InteractionLifecycleTests.interaction()
        let initialTransport = try ScriptedHTTPTransport(steps: [{ request in
            #expect(request.method == "POST")
            #expect(request.url.path == "/api/v10/interactions/18446744073709551615/test-token/callback")
            #expect(!request.headers.contains { $0.name.lowercased() == "authorization" })
            #expect(try JSONValue.parse(await ResponseBody.collect(request.body, maximumBytes: 1024)) ==
                .object(["type": .number(JSONNumber(rawValue: "5")), "data": .object(["flags": .number(JSONNumber(rawValue: "64"))])]))
            return try HTTPResponse(status: 204)
        }])
        let responseBytes = Data(InteractionLifecycleTests.messageJSON.utf8)
        let continuationTransport = try ScriptedHTTPTransport(steps: [
            { request in
                #expect(request.method == "PATCH")
                #expect(request.url.path == "/api/v10/webhooks/9/test-token/messages/@original")
                #expect(!request.headers.contains { $0.name.lowercased() == "authorization" })
                let body = try await ResponseBody.collect(request.body, maximumBytes: 1024)
                #expect(try JSONValue.parse(body) == .object(["content": .string("done")]))
                return try Self.response(responseBytes)
            },
            { request in
                #expect(request.method == "POST")
                #expect(request.url.path == "/api/v10/webhooks/9/test-token")
                let body = try await ResponseBody.collect(request.body, maximumBytes: 1024)
                #expect(try JSONValue.parse(body) == .object(["content": .string("followup")]))
                return try Self.response(responseBytes)
            },
            { request in
                #expect(request.method == "DELETE")
                #expect(request.url.path == "/api/v10/webhooks/9/test-token/messages/@original")
                return try HTTPResponse(status: 204)
            },
        ])
        let initialCoordinator = RateLimitCoordinator(clock: clock), continuationCoordinator = RateLimitCoordinator(clock: clock)
        let identity = RateLimitIdentity()
        let initial = RESTClient(credential: .interaction(input.token), identity: identity,
            transport: initialTransport, coordinator: initialCoordinator, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let continuation = RESTClient(credential: .interaction(input.token), identity: identity,
            transport: continuationTransport, coordinator: continuationCoordinator, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let responder = InteractionResponder(interaction: input, deliveryMode: .gateway, clock: InteractionClock(clock),
            sink: .rest(interaction: input, initialClient: initial, continuationClient: continuation, clock: clock),
            admission: try InteractionAcknowledgementAdmission())
        try await responder.deferResponse(ephemeral: true)
        #expect(await initialTransport.executionCount == 1)
        #expect(await continuationTransport.executionCount == 0)
        #expect(try await responder.editOriginal(InteractionMessageEdit(content: .value("done"))).id.rawValue == UInt64.max)
        #expect(try await responder.followup(InteractionMessageCreate(content: .value("followup"))).content == "response")
        try await responder.deleteOriginal()
        #expect(await initialTransport.executionCount == 1)
        #expect(await continuationTransport.executionCount == 3)
        #expect(await initialCoordinator.snapshot().activeCount == 0)
        #expect(await continuationCoordinator.snapshot().activeCount == 0)
        #expect(clock.pendingSleepCount == 0)
        await initialCoordinator.close(); await continuationCoordinator.close()
    }

    /// REST 4xx rejection reopens the local initial slot while 5xx/connection loss remain explicitly indeterminate.
    /// - Parameter status: Definitive API rejection or ambiguous server response; zero injects transport loss.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [400, 500, 0]) func initialRESTFailures(status: Int) async throws {
        let clock = ManualClock(), input = try InteractionLifecycleTests.interaction()
        let transport = try ScriptedHTTPTransport(steps: [{ request in
            await request.body?.close()
            if status == 0 { throw DiscordError.transport(.disconnected) }
            return try Self.response(Data(#"{"code":50035}"#.utf8), status: status)
        }])
        let coordinator = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .interaction(input.token), identity: RateLimitIdentity(),
            transport: transport, coordinator: coordinator, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let responder = InteractionResponder(interaction: input, deliveryMode: .gateway, clock: InteractionClock(clock),
            sink: .rest(interaction: input, initialClient: client, continuationClient: client, clock: clock),
            admission: try InteractionAcknowledgementAdmission())
        await #expect(throws: (any Error).self) { try await responder.deferResponse() }
        #expect(await responder.snapshot() == (status == 400 ? .pending : .indeterminate))
        #expect(await transport.executionCount == 1)
        #expect(clock.pendingSleepCount == 0)
        await coordinator.close()
    }

    /// Builds a finite owned response body with generous explicit bucket metadata so virtual time never advances implicitly.
    /// - Parameters:
    ///   - bytes: Complete scripted JSON response, bounded by RequestBody's fixture size limit.
    ///   - status: HTTP response status, default success 200.
    /// - Returns: Independently owned body closed by the REST execution pipeline.
    /// - Throws: Request-body or stream validation errors for invalid fixtures.
    static func response(_ bytes: Data, status: Int = 200) throws -> HTTPResponse {
        HTTPResponse(status: status, headers: [.init(name: "X-RateLimit-Limit", value: "100"),
            .init(name: "X-RateLimit-Remaining", value: "99"), .init(name: "X-RateLimit-Reset-After", value: "1")],
            body: try RequestBody(bytes: bytes, contentType: "application/json").makeStream())
    }
}

/// Gate-aware callback transport with one known pre-send refusal or a controlled cancellation boundary.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor CallbackHandoffPeer: HTTPTransport {
    /// Selects a definite local refusal or one side of the first-write handoff.
    enum Mode: Equatable, Sendable { case refuseThenAccept, holdBefore, holdAfter }
    let mode: Mode
    let arrived = TestBarrier(), resume = TestBarrier()
    private(set) var attempts = 0
    private(set) var posts = 0

    /// Stores the fixture behavior without opening a connection.
    /// - Parameter mode: Selected no-send, pre-write or post-write control.
    init(mode: Mode) { self.mode = mode }

    /// Rejects accidental use of the legacy transport path.
    /// - Parameters:
    ///   - request: Callback request whose body is closed on failure.
    ///   - context: Unused shared transport context.
    /// - Returns: Never; this fixture requires the submission gate.
    /// - Throws: Script exhaustion for a wrong transport path.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws -> HTTPResponse
        where C.Duration == Duration {
        await request.body?.close()
        throw TransportFailure.scriptExhausted
    }

    /// Claims the wire boundary only after any first-call local refusal or pre-write wait.
    /// - Parameters:
    ///   - request: Bounded callback request.
    ///   - context: Shared deadline authority.
    ///   - submission: Single-use wire gate.
    /// - Returns: Empty 204 when the second explicit claim succeeds.
    /// - Throws: Local preflight refusal or joined cancellation.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>,
                           submission: HTTPSubmissionGate<C>) async throws -> HTTPResponse where C.Duration == Duration {
        attempts += 1
        if mode == .refuseThenAccept && attempts == 1 { throw TransportFailure.deadlineExceeded }
        if mode == .holdBefore { arrived.open(); try? await resume.wait() }
        try submission.begin()
        posts += 1
        if mode == .holdAfter { arrived.open(); try await resume.wait() }
        try Task.checkCancellation()
        return HTTPResponse(status: 204)
    }
}
