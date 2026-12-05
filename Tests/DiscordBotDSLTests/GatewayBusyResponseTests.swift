// File: Tests/DiscordBotDSLTests/GatewayBusyResponseTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordDSL
import DiscordHTTP
import DiscordInteractions
import DiscordLogging
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordBotDSL
@testable import DiscordGateway

/// Exercises opt-in busy replies through the real offline Gateway socket and HTTP owners.
@Suite("Gateway busy response", .timeLimit(.minutes(1)))
struct GatewayBusyResponseTests {
    /// Selects the normal gate that is saturated by the four held commands.
    enum Pressure: CaseIterable, Sendable {
        /// Four occupied local slots with one aggregate permit still available.
        case local
        /// Four occupied aggregate permits with one local dispatcher slot still available.
        case shared

        /// Bounds normal handler tasks without including the single refusal task.
        var localLimit: Int { self == .local ? 4 : 5 }
        /// Bounds shared normal work without including the single refusal task.
        var sharedLimit: Int { self == .shared ? 4 : 5 }
    }

    /// Selects one alternate input for the saturated fifth arrival.
    enum FifthInput: Equatable, Sendable {
        /// An ordinary slash command eligible for a busy reply.
        case command
        /// A valid focused autocomplete interaction that keeps its normal route.
        case autocomplete
        /// A complete interaction owned by a different application.
        case wrongApplication
        /// A trusted dispatch whose interaction body has no mandatory fields.
        case malformed
        /// One user or message menu invocation with the specified target and options shape.
        case contextMenu(ApplicationCommandType, MenuPayload)
    }

    /// Context-menu shape variants that otherwise have a valid route key and application identity.
    enum MenuPayload: Equatable, Sendable {
        /// A decimal target identifier and no command options.
        case valid
        /// No target identifier field.
        case missingTarget
        /// An explicitly null target identifier.
        case nullTarget
        /// A valid target identifier with an unexpected slash-style option.
        case unexpectedOptions
    }

    /// How a callback is interrupted while waiting for REST ordering.
    enum BeforeSubmission: CaseIterable, Sendable {
        /// Stop joins the parked callback without transmitting it.
        case stop
        /// The original receipt deadline expires with the mutation partition still held.
        case expiry
    }

    /// The fifth cross-guild command gets one private response while the first four remain held.
    /// A sixth arrival cannot queue behind it, and a later seventh command can execute normally.
    /// - Parameter pressure: The independently saturated normal admission gate.
    /// - Throws: Fixture failures or unexpected transport or runtime failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: Pressure.allCases)
    func privateReplyUsesOneIndependentSlot(_ pressure: Pressure) async throws {
        let fixture = try BusyFixture(pressure: pressure)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            #expect(await fixture.authority.snapshot().activeHandlers == 4)
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()

            fixture.socket.allowSixth.open()
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.capacityExceeded])
            #expect(await fixture.initialHTTP.executionCount == 1)
            #expect(await fixture.authority.snapshot().activeHandlers == 4)
            #expect(await fixture.authority.snapshot().waitingHandlers == 0)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])

            fixture.releaseHTTP.open()
            try await fixture.evidence.twoDispositions.wait()
            #expect(fixture.evidence.outcomes == [.capacityExceeded, .responded])
            #expect(await fixture.authority.snapshot().activeHandlers == 4)

            fixture.releaseNormal.open()
            while await fixture.authority.snapshot().activeHandlers != 0 {
                try Task.checkCancellation()
                await Task.yield()
            }
            fixture.socket.allowSeventh.open()
            try await fixture.evidence.seventhRouted.wait()
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 7])
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// The old initializer queues a fifth command and skips the busy callback.
    /// - Throws: Fixture failures or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func legacyInitializationKeepsTheQueue() async throws {
        let fixture = try BusyFixture(pressure: .local, enableBusy: false)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.socket.fifthRead.wait()
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
            #expect(await fixture.initialHTTP.executionCount == 0)
            fixture.releaseNormal.open()
            try await fixture.evidence.fifthRouted.wait()
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 5])
        #expect(fixture.evidence.outcomes.isEmpty)
        #expect(await fixture.initialHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// The real receive loop stamps the fifth event before a virtual three-second delay.
    /// Expiry then consumes no callback attempt even with all four normal tasks held.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func expiredReceiptConsumesNoHTTPAttempt() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .expireBeforeDispatch)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.expired])
            #expect(await fixture.initialHTTP.executionCount == 0)
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// A refusal that entered REST ordering has positive no-submit evidence on Stop and expiry.
    /// - Parameter termination: Interrupts the queued callback while its exact partition is still held.
    /// - Throws: Fixture failures or an unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: BeforeSubmission.allCases)
    func interruptionBeforeSubmissionReportsNoDelivery(_ termination: BeforeSubmission) async throws {
        let fixture = try BusyFixture(pressure: .local)
        try await fixture.withInitialOrderingHeld {
            try await fixture.withRuntime {
                try await fixture.evidence.firstFourRouted.wait()
                fixture.socket.allowFifth.open()
                try await fixture.expectCallbackWaitingForOrdering()
                if termination == .expiry {
                    try fixture.clock.advance(by: .seconds(3))
                    try await fixture.evidence.oneDisposition.wait()
                    #expect(fixture.evidence.outcomes == [.expired])
                }
            }
            let expected: GatewayInteractionOverloadOutcome = termination == .stop ? .cancelled : .expired
            #expect(fixture.evidence.outcomes == [expected])
            #expect(await fixture.initialHTTP.executionCount == 0)
        }
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// The same receipt deadline expires while one callback is already submitted.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineAfterSubmissionKeepsDeliveryUncertain() async throws {
        let fixture = try BusyFixture(pressure: .local)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            try fixture.clock.advance(by: .seconds(3))
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.uncertain])
        }
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// A saturated autocomplete event waits for normal admission and sends its own type-8 response.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func autocompleteKeepsItsNormalResponseUnderSaturation() async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: .autocomplete)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.fifthQueued.wait()
            #expect(await fixture.initialHTTP.executionCount == 0)
            #expect(fixture.evidence.outcomes.isEmpty)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])

            fixture.releaseHTTP.open()
            fixture.releaseNormal.open()
            try await fixture.evidence.autocompleteDelivered.wait()
        }
        #expect(fixture.evidence.outcomes.isEmpty)
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 5])
        await fixture.expectJoined()
    }

    /// Trusted but invalid saturated input remains terminal before any callback is attempted.
    /// - Parameter input: A wrong application or a malformed body.
    /// - Throws: Fixture construction or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [FifthInput.wrongApplication, .malformed])
    func invalidSaturatedInputDoesNotGetABusyReply(_ input: FifthInput) async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: input)
        do {
            try await fixture.withRuntime {
                try await fixture.evidence.firstFourRouted.wait()
                fixture.socket.allowFifth.open()
                try await fixture.socket.didClose.wait()
            }
            Issue.record("Invalid saturated input must terminate the owned runtime.")
        } catch {
            if input == .wrongApplication {
                #expect((error as? GatewayInteractionFailure) == .wrongApplication)
            } else {
                #expect((error as? DiscordError) == .transport(.invalidResponse))
            }
        }
        #expect(fixture.evidence.outcomes.isEmpty)
        #expect(await fixture.initialHTTP.executionCount == 0)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// A malformed context-menu request fails closed before it can create a busy callback.
    /// - Parameters:
    ///   - type: User or message context-menu family.
    ///   - payload: Missing/null target or an unsupported slash-style option.
    /// - Throws: Fixture construction or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [ApplicationCommandType.user, .message],
          [MenuPayload.missingTarget, .nullTarget, .unexpectedOptions])
    func malformedContextMenuDoesNotGetABusyReply(_ type: ApplicationCommandType, _ payload: MenuPayload) async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: .contextMenu(type, payload))
        do {
            try await fixture.withRuntime {
                try await fixture.evidence.firstFourRouted.wait()
                fixture.socket.allowFifth.open()
                // A rejected envelope closes the socket. A regression instead enters HTTP and
                // also releases this wait, so it cannot hide behind the blocked normal handlers.
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask { try await fixture.socket.didClose.wait() }
                    group.addTask { try await fixture.evidence.httpEntered.wait() }
                    defer { group.cancelAll() }
                    _ = try await group.next()
                }
                #expect(await fixture.initialHTTP.executionCount == 0)
            }
            Issue.record("Malformed context-menu input must terminate the owned runtime.")
        } catch {
            // A null snowflake fails frame decoding before command-shape validation.
            let expected: DiscordError = payload == .nullTarget ? .transport(.invalidResponse) : .validation(.invalidValue)
            #expect((error as? DiscordError) == expected)
        }
        #expect(fixture.evidence.outcomes.isEmpty)
        #expect(await fixture.initialHTTP.executionCount == 0)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// Both context-menu families remain eligible when they supply a valid target and no options.
    /// - Parameter type: User or message context-menu family.
    /// - Throws: Fixture failures or an unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [ApplicationCommandType.user, .message])
    func validContextMenuGetsABusyReply(_ type: ApplicationCommandType) async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: .contextMenu(type, .valid))
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.releaseHTTP.open()
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.responded])
        }
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// A connection loss after callback admission is reported once with no fallback or replay.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func unknownDeliveryNeverRetriesOrRoutes() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .connectionLost)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.releaseHTTP.open()
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.uncertain])
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// Definitive rate limiting preserves the provider delay without replaying the busy callback.
    /// - Throws: Fixture errors or unexpected joined-runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func rateLimitedBusyReplyDoesNotUseTheDefaultRetryPolicy() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .rateLimited)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.releaseHTTP.open()
            while fixture.evidence.outcomes.isEmpty {
                try Task.checkCancellation()
                // If a regression enqueues a retry with the default REST policy, it must
                // remain parked under this manual clock and fail promptly, not hang the test.
                try await #require(fixture.initialRates.snapshot().queuedCount == 0)
                await Task.yield()
            }
            #expect(fixture.evidence.outcomes == [.rateLimited])
        }
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// Stop joins the submitted callback and preserves possible delivery as uncertain.
    /// - Throws: Fixture errors or unexpected joined-runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func shutdownJoinsInFlightBusyReply() async throws {
        let fixture = try BusyFixture(pressure: .local)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            #expect(await fixture.admission.snapshot().activeCount == 1)
        }
        #expect(fixture.evidence.outcomes == [.uncertain])
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }
}

/// Finite, task-free composition that preserves socket provenance and uses real callback serialization.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct BusyFixture: Sendable {
    /// Selects when to introduce an isolated failure in the trusted response path.
    enum Reply: Sendable {
        /// Acknowledge after the explicit HTTP release gate opens.
        case acknowledge
        /// Lose the connection after entering the only HTTP attempt.
        case connectionLost
        /// Return a complete provider 429 with a retry delay.
        case rateLimited
        /// Advance the shared clock after capturing the fifth original receipt.
        case expireBeforeDispatch
    }

    /// Shared virtual time for Gateway receipt and callback transport deadlines.
    let clock = ManualClock()
    /// Synchronized fixed-size assertions for this isolated runtime.
    let evidence = BusyEvidence()
    /// One test-owned Gateway socket fed by finite external gates.
    let socket: BusySocket
    /// Suspends all four normal handlers until release or joined cancellation.
    let releaseNormal = TestBarrier()
    /// Suspends the sole callback once the real POST passes shape validation.
    let releaseHTTP = TestBarrier()
    /// The finite callback transport for the busy response.
    let initialHTTP: ScriptedHTTPTransport
    /// The empty ordinary continuation transport catches accidental follow-ups.
    let continuationHTTP: ScriptedHTTPTransport
    /// Tracks actual shared normal dispatcher permits.
    let authority: GatewayHandlerAuthority
    /// Tracks exact initial-response reservations.
    let admission: InteractionAcknowledgementAdmission
    /// Real supervised client, trust bridge and joined teardown.
    let runtime: BotRuntime
    /// Runtime-owned adapter whose finite queue and subscription must be empty after Stop.
    let adapter: GatewayInteractionAdapter<ManualClock>
    /// Shared callback REST admission that would retain a wrongly scheduled retry.
    let initialRates: RateLimitCoordinator<ManualClock>
    /// Exact initial callback ordering partition for the fixture's credential.
    private let initialOrderingRequest: RateLimitRequest
    /// Rate owners live outside the runtime and are joined by this test.
    private let rates: [RateLimitCoordinator<ManualClock>]

    /// Composes an inert runtime with two independently selectable normal admission limits.
    /// - Parameters:
    ///   - pressure: Whether local or aggregate capacity fills first.
    ///   - enableBusy: Whether to opt in using the additive adapter initializer.
    ///   - reply: Explicit response fault or cutoff selected by this test.
    ///   - fifthInput: Alternate fifth interaction, defaulting to an ordinary application command.
    /// - Throws: Invalid finite peer or runtime configuration.
    init(pressure: GatewayBusyResponseTests.Pressure, enableBusy: Bool = true,
         reply: Reply = .acknowledge, fifthInput: GatewayBusyResponseTests.FifthInput = .command) throws {
        socket = BusySocket(fifthInput: fifthInput)
        let clock = self.clock, evidence = self.evidence
        let releaseHTTP = self.releaseHTTP, releaseNormal = self.releaseNormal
        let botHTTP = try ScriptedHTTPTransport(steps: [{ _ in
            let json = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#
            return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(json.utf8),
                contentType: "application/json").makeStream())
        }])
        initialHTTP = try ScriptedHTTPTransport(steps: [{ request in
            let bytes = try await ResponseBody.collect(request.body, maximumBytes: 4096)
            let value = try JSONValue.parse(bytes)
            guard case .object(let response) = value,
                  case .object(let message) = response["data"] else {
                throw TestSupportFailure.scripted("Missing finite callback payload")
            }
            #expect(request.method == "POST")
            #expect(request.url.path == "/api/v10/interactions/5/busy-test-test-only/callback")
            #expect(request.headers.allSatisfy { $0.name.lowercased() != "authorization" })
            if fifthInput == .autocomplete {
                #expect(response["type"] == .number(try JSONNumber(rawValue: "8")))
                #expect(message["choices"] == .array([]))
            } else {
                guard case .object(let mentions) = message["allowed_mentions"] else {
                    throw TestSupportFailure.scripted("Missing explicit busy callback mentions policy")
                }
                #expect(response["type"] == .number(try JSONNumber(rawValue: "4")))
                #expect(message["flags"] == .number(try JSONNumber(rawValue: "64")))
                #expect(mentions["parse"] == .array([]))
                #expect(message["content"] == .string("The bot is busy. Try again shortly."))
            }
            evidence.httpEntered.open()
            try await releaseHTTP.wait()
            switch reply {
            case .connectionLost:
                throw DiscordError.transport(.disconnected)
            case .rateLimited:
                let json = #"{"code":0,"message":"rate limited","retry_after":0.25,"global":false}"#
                return HTTPResponse(status: 429, body: try RequestBody(bytes: Data(json.utf8),
                    contentType: "application/json").makeStream())
            case .acknowledge, .expireBeforeDispatch:
                return HTTPResponse(status: 204)
            }
        }])
        continuationHTTP = try ScriptedHTTPTransport(steps: [])
        let botRates = RateLimitCoordinator(clock: clock)
        let initialRates = RateLimitCoordinator(clock: clock)
        let continuationRates = RateLimitCoordinator(clock: clock)
        self.initialRates = initialRates
        rates = [botRates, initialRates, continuationRates]
        let botToken = try BotToken("offline-busy-gateway")
        let bot = RESTClient(credential: .bot(botToken), identity: RateLimitIdentity(),
            transport: botHTTP, coordinator: botRates, clock: clock)
        let token = try InteractionToken("busy-test-test-only"), identity = RateLimitIdentity()
        let endpoint = try InteractionEndpoints.createResponse(interactionID: .init(rawValue: 5),
            token: token, response: .deferredMessage(ephemeral: true), interactionType: .applicationCommand)
        initialOrderingRequest = RateLimitRequest(identity: identity, route: endpoint.method + " " + endpoint.route,
            majorResource: endpoint.majorParameter ?? "", usesGlobalLimit: endpoint.usesGlobalLimit)
        let initial = RESTClient(credential: .interaction(token), identity: identity,
            transport: initialHTTP, coordinator: initialRates, clock: clock)
        let continuation = RESTClient(credential: .interaction(token), identity: identity,
            transport: continuationHTTP, coordinator: continuationRates, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: bot), clock: clock,
            initialClient: { _ in initial }, continuationServices: { _ in ServiceContext(rest: continuation) })

        let observationStart = clock.now
        let timing = DiscordIntervalTiming(clockDomain: 17, sink: { interval in
            guard interval.kind == .began else { return }
            if interval.operation == .gatewayFrame && interval.stage == .socketReceipt {
                // Hello precedes receive-loop instrumentation. READY and the first four dispatches
                // contribute the first five intervals. The fifth command's receipt is already stamped.
                if evidence.countReceipt() == 6 && reply == .expireBeforeDispatch {
                    do { try clock.advance(by: .seconds(3)) }
                    catch { Issue.record("A fixed positive ManualClock advance failed: \(error)") }
                }
            }
            if fifthInput == .autocomplete && interval.operation == .gatewayDispatch &&
                interval.stage == .localQueue && evidence.fifthWasReceived {
                evidence.fifthQueued.open()
            }
        }, now: { observationStart.duration(to: clock.now) })
        let client = DiscordClient(token: botToken,
            configuration: try ClientConfiguration(intents: [], maximumShards: 1,
                shard: .init(maximumReconnectAttempts: 0)),
            services: ServiceContext(rest: bot), transport: ScriptedWebSocketTransport(connection: socket),
            clock: clock, leases: try InProcessShardLeaseStore(clock: clock, maximumLeases: 1),
            authority: try ClientAuthority(botID: .init(rawValue: 42), clock: clock,
                budget: ClientResourceBudget()), events: GatewayEventHub(configuration: try .init()),
            intervals: timing)
        let catalog = try CommandCompilation.compile(ExistingCommandFamily(id: "busy-fixture", definitions: [
            .slash(name: "probe", description: "Offline busy-response test") {
                try ApplicationCommandOptionCreate(type: .string, name: "query",
                    description: "Offline autocomplete query", autocomplete: true)
            }
        ], routes: [
            CommandRoute(key: .command(name: "probe"), handler: { context in
                let id = context.interaction.id.rawValue
                evidence.observeRoute(id)
                if id <= 4 { try await releaseNormal.wait() }
            }),
            CommandRoute(key: try .autocomplete(name: "probe", focusedOption: "query"), handler: { context in
                evidence.observeRoute(context.interaction.id.rawValue)
                try await context.responder.respond(.autocomplete([]))
                evidence.autocompleteDelivered.open()
            })
        ]))
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: pressure.sharedLimit,
            maximumWaitingHandlers: 2)
        let admission = try InteractionAcknowledgementAdmission()
        let configuration = try GatewayEventHandlerConfiguration(maximumConcurrentHandlers: pressure.localLimit)
        self.authority = authority
        self.admission = admission
        if enableBusy {
            adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: catalog,
                services: services, clock: clock, admission: admission,
                configuration: configuration, authority: authority, serializesPerShard: false,
                overloadPolicy: .busy(observer: evidence.observeOutcome), failurePolicy: .continueInvocations,
                intervals: timing)
        } else {
            adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: catalog,
                services: services, clock: clock, admission: admission,
                configuration: configuration, authority: authority, serializesPerShard: false)
        }
        let events = try EventCompilation.compile(Module(id: "offline-busy-events") {}, intents: [])
        runtime = try BotRuntime(client: client, events: events, handlerConfiguration: .init(),
            handlerAuthority: authority, interactions: adapter)
    }

    /// Runs the fixture and joins the runtime and all test-owned rate coordinators on every path.
    /// - Parameter check: Assertions while the runtime owns the scripted socket.
    /// - Throws: The original fixture assertion or recorded runtime error.
    func withRuntime(_ check: () async throws -> Void) async throws {
        let running = Task { try await runtime.run() }
        do {
            try await check()
            try await runtime.shutdown()
            try await running.value
        } catch {
            running.cancel()
            try? await runtime.shutdown()
            _ = await running.result
            for owner in rates { await owner.close() }
            throw error
        }
        for owner in rates { await owner.close() }
    }

    /// Holds the real REST callback partition without claiming a request or touching the transport.
    /// - Parameter check: Test work that observes a parked callback, including joined runtime shutdown.
    /// - Throws: Ordering admission, fixture assertion or runtime failure after releasing the held partition.
    func withInitialOrderingHeld(_ check: () async throws -> Void) async throws {
        let entered = TestBarrier()
        let release = TestBarrier()
        async let ordered: Void = initialRates.withOrdering(request: initialOrderingRequest) {
            entered.open()
            try await release.wait()
        }
        defer { release.open() }
        try await entered.wait()
        try await check()
        release.open()
        try await ordered
    }

    /// Waits for actual REST queue ownership before allowing Stop or virtual expiry.
    /// - Throws: Cancellation or an unexpected wire attempt instead of the queued callback.
    func expectCallbackWaitingForOrdering() async throws {
        while true {
            let scheduling = await initialRates.snapshot()
            try await #require(initialHTTP.executionCount == 0)
            if scheduling.queuedCount == 1 && scheduling.orderedOperationsCount == 1 {
                #expect(scheduling.activeCount == 0)
                #expect(await admission.snapshot().activeCount == 1)
                return
            }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// Proves shutdown returned all normal, callback, socket and virtual timer ownership.
    func expectJoined() async {
        let permits = await authority.snapshot()
        let snapshot = await adapter.snapshot()
        #expect(permits.activeHandlers == 0)
        #expect(permits.waitingHandlers == 0)
        #expect(snapshot.bufferedEvents == 0)
        #expect(snapshot.subscriptions == 0)
        #expect(await admission.snapshot().activeCount == 0)
        let scheduling = await initialRates.snapshot()
        #expect(scheduling.queuedCount == 0)
        #expect(scheduling.activeCount == 0)
        #expect(scheduling.orderedOperationsCount == 0)
        #expect(await socket.closed)
        #expect(releaseNormal.waitingCount == 0)
        #expect(releaseHTTP.waitingCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }
}

/// Stores only one finite fixture's synthetic route IDs and closed adapter outcomes.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class BusyEvidence: @unchecked Sendable {
    /// Serializes synchronous observer writes with assertions across test owners.
    private let lock = NSLock()
    /// The ordered synthetic IDs that reached the normal route callback.
    private var routed: [UInt64] = []
    /// Closed refusal outcomes from the adapter's synchronous observer.
    private var observed: [GatewayInteractionOverloadOutcome] = []
    /// Receive-loop progress, excluding the unauthenticated Hello.
    private var receipts = 0
    /// Opens when all four normal handlers have entered.
    let firstFourRouted = TestBarrier()
    /// Opens when the legacy queue eventually routes the fifth command.
    let fifthRouted = TestBarrier()
    /// Opens when the sole ineligible autocomplete interaction enters the normal pending queue.
    let fifthQueued = TestBarrier()
    /// Opens on completion of the original autocomplete response after normal admission.
    let autocompleteDelivered = TestBarrier()
    /// Opens after the seventh command sees newly available normal capacity.
    let seventhRouted = TestBarrier()
    /// Opens on the first admitted HTTP callback request.
    let httpEntered = TestBarrier()
    /// Opens at the first terminal overload outcome.
    let oneDisposition = TestBarrier()
    /// Opens when the held refusal and its concurrent excess have both resolved.
    let twoDispositions = TestBarrier()

    /// Reports synthetic IDs that entered normal routing.
    var routes: [UInt64] { lock.withLock { routed } }

    /// Reports terminal overload outcomes in actual observation order.
    var outcomes: [GatewayInteractionOverloadOutcome] { lock.withLock { observed } }

    /// Reports whether the receive loop has stamped the fifth interaction after READY.
    var fifthWasReceived: Bool { lock.withLock { receipts >= 6 } }

    /// Counts one post-handshake original socket receipt.
    /// - Returns: The new finite receive-loop frame ordinal.
    func countReceipt() -> Int { lock.withLock { receipts += 1; return receipts } }

    /// Records one real route invocation and signals the applicable assertion barrier.
    /// - Parameter id: The scenario's synthetic interaction identifier.
    func observeRoute(_ id: UInt64) {
        let heldCount = lock.withLock {
            routed.append(id)
            return routed.count { $0 <= 4 }
        }
        if heldCount == 4 { firstFourRouted.open() }
        if id == 5 { fifthRouted.open() }
        if id == 7 { seventhRouted.open() }
    }

    /// Records one closed refusal disposition without retaining the underlying event.
    /// - Parameter outcome: Content-free completion returned by the opted-in adapter.
    func observeOutcome(_ outcome: GatewayInteractionOverloadOutcome) {
        let count = lock.withLock { observed.append(outcome); return observed.count }
        if count == 1 { oneDisposition.open() }
        if count == 2 { twoDispositions.open() }
    }
}

/// A finite test peer that feeds actual Gateway dispatches through the trusted socket.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor BusySocket: WebSocketConnection {
    /// Advances READY only after observing Identify output from the real client.
    private let identified = TestBarrier()
    /// Cooperative idle suspension after the final frame.
    private let idle = TestBarrier()
    /// Releases the first overloaded command after four other handlers enter.
    nonisolated let allowFifth = TestBarrier()
    /// Releases the excess arrival while the fifth callback is still held.
    nonisolated let allowSixth = TestBarrier()
    /// Releases the normal recovery probe after the existing handlers complete.
    nonisolated let allowSeventh = TestBarrier()
    /// Signals the return to reading after the fifth raw frame was consumed.
    nonisolated let fifthRead = TestBarrier()
    /// Signals actual owned socket closure after a terminal invalid-input failure.
    nonisolated let didClose = TestBarrier()
    /// Exact variant supplied in the controlled saturated fifth receive.
    private let fifthInput: GatewayBusyResponseTests.FifthInput
    /// Current ordinal of the sole receive loop.
    private var next = 0
    /// Records actual owned peer closure.
    private(set) var closed = false

    /// Stores one inert alternate fifth-frame variant.
    /// - Parameter fifthInput: The synthetic interaction variant supplied after the fifth gate opens.
    init(fifthInput: GatewayBusyResponseTests.FifthInput) {
        self.fifthInput = fifthInput
    }

    /// Accepts the SDK's control writes and advances the offline handshake.
    /// - Parameters:
    ///   - message: Complete finite outbound control message.
    ///   - context: Transport deadline and cancellation authority.
    /// - Throws: Cancellation, deadline expiration, or malformed synthetic control data.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        if case .text(let text) = message, case .object(let envelope) = try JSONValue.parse(text),
           envelope["op"] == .number(try JSONNumber(rawValue: "2")) { identified.open() }
    }

    /// Delivers Hello, READY and one controlled test interaction per relevant slot.
    /// - Parameter context: Transport deadline and cancellation authority.
    /// - Returns: The next complete scripted frame, or EOF after explicit closure.
    /// - Throws: Cancellation, deadline expiration or a bounded scripted gate failure.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        guard !closed else { return nil }
        let index = next
        next += 1
        switch index {
        case 0: return .text(#"{"op":10,"d":{"heartbeat_interval":10000}}"#)
        case 1:
            try await identified.wait()
            return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"offline-busy","resume_gateway_url":"wss://gateway.discord.gg"}}"#)
        case 2...5: return Self.command(id: index - 1)
        case 6:
            try await allowFifth.wait()
            return Self.command(id: 5, input: fifthInput)
        case 7:
            fifthRead.open()
            try await allowSixth.wait()
            return Self.command(id: 6)
        case 8:
            try await allowSeventh.wait()
            return Self.command(id: 7)
        default:
            try await idle.wait()
            return nil
        }
    }

    /// Builds a bounded command variation with synthetic identifiers and token.
    /// - Parameters:
    ///   - id: Monotonic finite fixture identifier.
    ///   - input: Variant to encode, defaulting to an eligible slash command.
    /// - Returns: A real Gateway frame carrying the synthetic cross-guild command.
    private static func command(id: Int, input: GatewayBusyResponseTests.FifthInput = .command) -> WebSocketMessage {
        if input == .malformed {
            return .text(#"{"op":0,"s":\#(id + 1),"t":"INTERACTION_CREATE","d":{}}"#)
        }
        let guild = id > 4 ? 101 : 100
        let application = input == .wrongApplication ? 99 : 9
        let type = input == .autocomplete ? 4 : 2
        let commandType: Int
        let fields: String
        switch input {
        case .contextMenu(let menuType, let payload):
            commandType = menuType.rawValue
            fields = switch payload {
            case .valid: #","target_id":"200""#
            case .missingTarget: ""
            case .nullTarget: #","target_id":null"#
            case .unexpectedOptions: #","target_id":"200","options":[{"name":"query","type":3,"value":"a"}]"#
            }
        case .autocomplete:
            commandType = 1
            fields = #","options":[{"name":"query","type":3,"value":"a","focused":true}]"#
        default:
            commandType = 1
            fields = ""
        }
        return .text(#"{"op":0,"s":\#(id + 1),"t":"INTERACTION_CREATE","d":{"id":"\#(id)","application_id":"\#(application)","type":\#(type),"token":"busy-test-test-only","version":1,"guild_id":"\#(guild)","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":\#(commandType)\#(fields)},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#)
    }

    /// Releases all fixture gates after the runtime closes its only connection.
    func close() {
        closed = true
        didClose.open()
        identified.open()
        allowFifth.open()
        allowSixth.open()
        allowSeventh.open()
        idle.open()
    }
}
