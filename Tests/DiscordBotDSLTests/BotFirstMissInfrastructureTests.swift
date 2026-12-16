// copyright:begin
// File: Tests/DiscordBotDSLTests/BotFirstMissInfrastructureTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

@testable import DiscordBotDSL
import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordDSL
import DiscordGateway
import DiscordHTTP
import DiscordInteractions
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing

/// One bounded socket carries real Hello, READY, commands and scheduled heartbeats.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor InfrastructureSocket: WebSocketSessionConnection {
    private let input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(8))
    private var firstReceive = true
    private var closed = false
    private var beats = 0
    let identified = TestBarrier()
    let firstHeartbeat = TestBarrier()

    /// Offers one finite frame without retaining an input history.
    /// - Parameter json: Complete synthetic Gateway envelope.
    /// - Throws: A fixture error after stream close or bounded overflow.
    func emit(_ json: String) throws {
        guard case .enqueued = input.continuation.yield(.text(json)) else {
            throw TestSupportFailure.scripted("infrastructure input overflow")
        }
    }

    /// Counts only scheduled control writes and releases explicit test gates.
    /// - Parameters:
    ///   - message: One outbound Gateway frame.
    ///   - context: Transport deadline and cancellation authority.
    /// - Throws: Invalid framing or context failure.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let json) = message,
              case .object(let fields) = try JSONValue.parse(json),
              case .number(let opcode) = fields["op"], let number = Int(opcode.rawValue) else {
            throw TestSupportFailure.scripted("infrastructure outbound opcode")
        }
        if number == 2 { identified.open() }
        if number == 1 {
            beats += 1
            firstHeartbeat.open()
        }
    }

    /// Supplies Hello once, then suspends cooperatively on the single bounded stream.
    /// - Parameter context: Shared caller deadline and cancellation authority.
    /// - Returns: Next frame, or nil after joined close.
    /// - Throws: Context expiry or cancellation.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        if firstReceive {
            firstReceive = false
            return .text(#"{"op":10,"d":{"heartbeat_interval":30000}}"#)
        }
        var iterator = input.stream.makeAsyncIterator()
        return await iterator.next()
    }

    /// Closes the selected connection and wakes its pending read.
    func closeForReconnect() async { close() }

    /// Completes the physical stream close exactly once.
    func close() {
        closed = true
        input.continuation.finish()
    }

    /// No Discord close code is injected by this peer.
    /// - Returns: Nil, independently of local retirement.
    func peerCloseCode() -> Int? { nil }

    /// Advances only when no scheduled heartbeat has entered this socket actor.
    /// The read and clock advance share one actor turn, so a jitter-zero write cannot
    /// slip between them and make this advance trigger an unintended second beat.
    /// - Parameter clock: Same explicitly advanced clock as the selected shard.
    /// - Throws: Invalid synthetic clock advance.
    func advanceToFirstHeartbeatIfNeeded(_ clock: ManualClock) throws {
        if beats == 0 { try clock.advance(by: .seconds(30)) }
    }

    /// Reports physical close, separately from the shard's logical retirement.
    /// - Returns: True after the input stream was finished.
    func isClosed() -> Bool { closed }
}

/// Opens the READY gate only after public publication reaches a real handler.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct InfrastructureReadyHandler: GatewayEventHandler {
    let handlerID = "local2.infrastructure.ready"
    let selector = GatewayEventSelector<GatewayEvent>.raw
    let requiredIntents: GatewayIntents = []
    let ready: TestBarrier

    /// Observes only the fixed READY name and retains no event.
    /// - Parameters:
    ///   - event: Publicly admitted Gateway event.
    ///   - context: Original handler authority; unused by this fixture.
    func handle(_ event: GatewayEvent, context: GatewayEventContext) async throws {
        if event.name == "READY" { ready.open() }
    }
}

/// A confirmed first response precedes the second command's explicit handler hold.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor InfrastructureRoute {
    private var priorConfirmed = false
    let firstConfirmed = TestBarrier()
    let secondEntered = TestBarrier()
    let releaseSecond = TestBarrier()

    /// Uses the real responder before marking the first command complete.
    /// - Parameter context: Trusted command's owned response and route authority.
    /// - Throws: Cancellation from the held second command or the first responder failure.
    func handle(_ context: InteractionContext) async throws {
        if priorConfirmed {
            secondEntered.open()
            try await releaseSecond.wait()
            try Task.checkCancellation()
            return
        }
        try await context.responder.deferResponse(ephemeral: true)
        priorConfirmed = true
        firstConfirmed.open()
    }
}

/// Selects the separately bounded raw or ordered client ingestion path.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
enum InfrastructureQueue: CaseIterable, Equatable, Sendable {
    /// The compatible serial projector is held while the shard raw queue fills.
    case raw
    /// Split intake continues transferring while its ordered projector is held.
    case ordered
}

/// Holds only the second actual interaction projection after one prior callback.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor InfrastructureProject {
    private var interactions = 0
    let entered = TestBarrier()
    let release = TestBarrier()

    /// Preserves real client reducer ownership while later noninteraction frames fill a queue.
    /// - Parameter event: Exact shard-owned event, inspected only for its fixed dispatch name.
    /// - Throws: Cancellation when the client joins this held reducer after queue failure.
    func project(_ event: GatewayEvent) async throws {
        guard event.name == "INTERACTION_CREATE" else { return }
        interactions += 1
        if interactions == 2 {
            entered.open()
            try await release.wait()
        }
    }
}

/// Proves that a live second command is attributable to control-plane loss after
/// a prior confirmed callback, with distinct adapter and runtime failure stages.
@Suite("First missing infrastructure boundary", .timeLimit(.minutes(2)))
struct BotFirstMissInfrastructureTests {
    /// The second eligible route remains held on the same READY generation while
    /// a scheduled heartbeat waits for ACK. Missing the next ACK retires the socket,
    /// cancels and joins that route, and retains the client's original failure.
    /// - Throws: Script, response, barrier, runtime or resource-cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func readyPriorSuccessThenMissedACKJoinsSecondCommand() async throws {
        let clock = ManualClock()
        let ready = TestBarrier(), socket = InfrastructureSocket(), route = InfrastructureRoute()
        let discovery = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#
        let botHTTP = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 200, body: try RequestBody(bytes: Data(discovery.utf8),
                contentType: "application/json").makeStream())
        }])
        let initialHTTP = try ScriptedHTTPTransport(steps: [{ request in
            guard request.method == "POST" else { throw TestSupportFailure.scripted("initial callback method") }
            return HTTPResponse(status: 204)
        }])
        let leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let budget = try ClientResourceBudget()
        let hub = GatewayEventHub(configuration: try .init())
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: 2, maximumWaitingHandlers: 2)
        let admission = try InteractionAcknowledgementAdmission()
        let ordinary = RateLimitCoordinator(clock: clock), initial = RateLimitCoordinator(clock: clock)
        let token = try BotToken("local2-infrastructure-sentinel")
        let bot = RESTClient(credential: .bot(token), identity: .init(),
            transport: botHTTP, coordinator: ordinary, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: bot), clock: clock,
            initialClient: { interaction in RESTClient(credential: .interaction(interaction.token),
                identity: .init(), transport: initialHTTP, coordinator: initial, clock: clock) },
            continuationServices: { interaction in ServiceContext(rest: RESTClient(
                credential: .interaction(interaction.token), identity: .init(),
                transport: initialHTTP, coordinator: ordinary, clock: clock)) },
            initialScheduling: { await initial.snapshot() },
            continuationScheduling: { await ordinary.snapshot() })
        let client = try DiscordClient(token: token,
            configuration: .init(intents: [], shard: .init(maximumReconnectAttempts: 0,
                leaseLifetime: .seconds(600))),
            services: ServiceContext(rest: bot), transport: ScriptedWebSocketTransport(connection: socket),
            clock: clock, leases: leases,
            authority: .init(botID: .init(rawValue: 42), clock: clock, budget: budget), events: hub)
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "local2-infrastructure", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                try await route.handle(context)
            })]))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
            commands: commands, services: services, clock: clock, admission: admission,
            authority: authority, serializesPerShard: false)
        let events = try EventCompilation.compile(Module(id: "local2-infrastructure") {
            InfrastructureReadyHandler(ready: ready)
        }, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), handlerAuthority: authority, interactions: adapter)
        let owner = Task { try await runtime.run() }
        do {
            try await socket.identified.wait()
            try await socket.emit(Self.readyFrame)
            try await ready.wait()
            let quiet = await adapter.progressSnapshot()
            let generation = try #require(quiet.client?.shards.first?.socketGeneration)
            #expect(quiet.client?.ready == true && quiet.interactionReceipts == 0)
            #expect(quiet.firstMissingStage == nil)

            try await socket.emit(Self.commandFrame(sequence: 2, interaction: 100))
            try await route.firstConfirmed.wait()
            let prior = await adapter.progressSnapshot()
            #expect(prior.client?.ready == true)
            #expect(prior.client?.shards.first?.socketGeneration == generation)
            #expect(prior.effects[.initial]?.confirmed == 1)
            #expect(prior.firstMissingStage == nil)

            try await Self.waitForReadyTimers(clock)
            try await socket.advanceToFirstHeartbeatIfNeeded(clock)
            try await socket.firstHeartbeat.wait()
            let pending = try await Self.pendingACKSnapshot(adapter)
            #expect(pending.client?.ready == true)
            #expect(pending.client?.shards.first?.socketGeneration == generation)
            #expect(pending.client?.shards.first?.pendingHeartbeatACKAge != nil)
            #expect(pending.client?.shards.first?.renewalStage == .idle)
            #expect(await leases.retainedLeaseCount() == 1)
            // The socket send can precede the heartbeat loop's next sleep registration.
            // Wait for that owner before moving virtual time toward the missed-ACK boundary.
            try await Self.waitForReadyTimers(clock)

            try await socket.emit(Self.commandFrame(sequence: 3, interaction: 101))
            try await route.secondEntered.wait()
            try clock.advance(by: .seconds(1))
            let held = await adapter.progressSnapshot()
            #expect(held.client?.ready == true)
            #expect(held.client?.shards.first?.socketGeneration == generation)
            #expect(held.effects[.initial]?.confirmed == 1)
            #expect(held.effects[.initial]?.attempted == 1)
            #expect(held.stageSuccesses[.routeStarted] == 2)
            #expect(held.activeHandlers > 0)
            #expect(held.client?.shards.first?.pendingHeartbeatACKAge == .seconds(1))

            try clock.advance(by: .seconds(29))
            do {
                try await owner.value
                Issue.record("Expected a terminal missed-ACK recovery failure")
            } catch { /* Safe runtime category and cleanup are asserted below. */ }
            let terminal = await runtime.progressSnapshot()
            let missed = await adapter.progressSnapshot()
            #expect(terminal.phase == .failed && terminal.failingStage == .client)
            #expect(terminal.originalCategory == .gatewayRetryLimitExceeded)
            #expect(terminal.retainedOwners == 0 && terminal.cleanupOwner == nil)
            #expect(terminal.lastJoinDuration != nil && terminal.releasedResources >= 2)
            #expect(missed.firstMissingStage == .invocationCompleted)
            #expect(missed.firstMissingReason == .cancellation)
            #expect(missed.effects[.initial]?.confirmed == 1)
            #expect(missed.client?.shards.first?.retirementReason == .failure)
            #expect(missed.client?.shards.first?.closeGeneration == generation)
            #expect(missed.client?.shards.first?.closeJoinedAt != nil)
            #expect(await initialHTTP.executionCount == 1)
        } catch {
            route.releaseSecond.open()
            owner.cancel()
            _ = await owner.result
            await initial.close()
            await ordinary.close()
            throw error
        }
        route.releaseSecond.open()
        await initial.close()
        await ordinary.close()
        let budgetState = await budget.snapshot(), queue = await hub.snapshot()
        let privateState = await adapter.snapshot(), handlers = await authority.snapshot()
        let initialState = await initial.snapshot(), ordinaryState = await ordinary.snapshot()
        let acknowledgement = await admission.snapshot()
        #expect(await socket.isClosed())
        #expect(await leases.retainedLeaseCount() == 0 && clock.pendingSleepCount == 0)
        #expect(route.releaseSecond.waitingCount == 0)
        #expect(acknowledgement.activeCount == 0)
        #expect(budgetState.clients == 0 && budgetState.shards == 0)
        #expect(budgetState.rawEvents == 0 && budgetState.rawBytes == 0)
        #expect(queue.subscriptions == 0 && queue.bufferedEvents == 0 && queue.bufferedBytes == 0
            && queue.waitingConsumers == 0)
        #expect(privateState.subscriptions == 0 && privateState.bufferedEvents == 0
            && privateState.bufferedBytes == 0)
        #expect(privateState.activeHandlers == 0 && privateState.initialHandlers == 0)
        #expect(handlers.activeHandlers == 0 && handlers.waitingHandlers == 0)
        #expect(initialState.activeCount == 0 && initialState.queuedCount == 0)
        #expect(ordinaryState.activeCount == 0 && ordinaryState.queuedCount == 0)
    }

    /// A held second command remains on the first READY socket after one confirmed
    /// response. Noninteraction frames then exhaust only the selected raw or ordered
    /// retention; the client keeps its typed cause through joined cancellation.
    /// - Parameter mode: Serial raw queue or split ordered projection queue.
    /// - Throws: Missing scripted stage, unexpected queue cause or retained owner.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: InfrastructureQueue.allCases)
    func readyPriorSuccessThenIngestionQueueFails(mode: InfrastructureQueue) async throws {
        let clock = ManualClock()
        let ready = TestBarrier(), socket = InfrastructureSocket(), route = InfrastructureRoute()
        let project = InfrastructureProject()
        let discovery = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#
        let botHTTP = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 200, body: try RequestBody(bytes: Data(discovery.utf8),
                contentType: "application/json").makeStream())
        }])
        let initialHTTP = try ScriptedHTTPTransport(steps: [{ request in
            guard request.method == "POST" else { throw TestSupportFailure.scripted("prior callback method") }
            return HTTPResponse(status: 204)
        }])
        let leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let budget = try ClientResourceBudget()
        let hub = GatewayEventHub(configuration: try .init())
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: 2, maximumWaitingHandlers: 2)
        let admission = try InteractionAcknowledgementAdmission()
        let ordinary = RateLimitCoordinator(clock: clock), initial = RateLimitCoordinator(clock: clock)
        let token = try BotToken("local2-ingestion-sentinel")
        let bot = RESTClient(credential: .bot(token), identity: .init(),
            transport: botHTTP, coordinator: ordinary, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: bot), clock: clock,
            initialClient: { interaction in RESTClient(credential: .interaction(interaction.token),
                identity: .init(), transport: initialHTTP, coordinator: initial, clock: clock) },
            continuationServices: { interaction in ServiceContext(rest: RESTClient(
                credential: .interaction(interaction.token), identity: .init(),
                transport: initialHTTP, coordinator: ordinary, clock: clock)) })
        let client = try DiscordClient(token: token,
            configuration: .init(intents: [], shard: .init(maximumBufferedEvents: 2,
                maximumReconnectAttempts: 0, leaseLifetime: .seconds(600))),
            services: ServiceContext(rest: bot), transport: ScriptedWebSocketTransport(connection: socket),
            clock: clock, leases: leases,
            authority: .init(botID: .init(rawValue: 42), clock: clock, budget: budget),
            events: hub, project: { event in try await project.project(event) })
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "local2-ingestion", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                try await route.handle(context)
            })]))
        let adapter: GatewayInteractionAdapter<ManualClock>
        if mode == .ordered {
            adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
                commands: commands, services: services, clock: clock, admission: admission,
                authority: authority, serializesPerShard: false,
                deadlinePolicy: try .init(maximumInitialHandlers: 2))
        } else {
            adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
                commands: commands, services: services, clock: clock, admission: admission,
                authority: authority, serializesPerShard: false)
        }
        let events = try EventCompilation.compile(Module(id: "local2-ingestion") {
            InfrastructureReadyHandler(ready: ready)
        }, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), handlerAuthority: authority, interactions: adapter)
        let owner = Task { try await runtime.run() }
        do {
            try await socket.identified.wait()
            try await socket.emit(Self.readyFrame)
            try await ready.wait()
            let quiet = await adapter.progressSnapshot()
            let generation = try #require(quiet.client?.shards.first?.socketGeneration)
            #expect(quiet.client?.ready == true && quiet.firstMissingStage == nil)

            try await socket.emit(Self.commandFrame(sequence: 2, interaction: 100))
            try await route.firstConfirmed.wait()
            try await Self.waitForPublications(adapter, count: 2)
            let prior = await adapter.progressSnapshot()
            #expect(prior.client?.ready == true)
            #expect(prior.client?.shards.first?.socketGeneration == generation)
            #expect(prior.effects[.initial]?.confirmed == 1 && prior.firstMissingStage == nil)

            try await socket.emit(Self.commandFrame(sequence: 3, interaction: 101))
            try await project.entered.wait()
            try await route.secondEntered.wait()
            if mode == .raw {
                try await socket.emit(Self.futureFrame(sequence: 4))
                try await Self.waitForQueue(adapter, mode: mode) { $0.rawBufferedEvents == 1 }
                try await socket.emit(Self.futureFrame(sequence: 5))
                try await Self.waitForQueue(adapter, mode: mode) { $0.rawBufferedEvents == 2 }
            } else {
                try await socket.emit(Self.futureFrame(sequence: 4))
                try await Self.waitForQueue(adapter, mode: mode) {
                    $0.orderedBufferedEvents == 2 && $0.rawBufferedEvents == 0
                }
            }
            try clock.advance(by: .seconds(1))
            let held = await adapter.progressSnapshot()
            #expect(held.client?.ready == true)
            #expect(held.client?.shards.first?.socketGeneration == generation)
            #expect(held.effects[.initial]?.confirmed == 1)
            #expect(held.stageSuccesses[.routeStarted] == 2)
            #expect((held.client?.oldestUnprojectedAge ?? .zero) >= .seconds(1))
            if mode == .raw {
                #expect(held.client?.rawBufferedEvents == 2 && held.client?.orderedBufferedEvents == 0)
                try await socket.emit(Self.futureFrame(sequence: 6))
            } else {
                #expect(held.client?.orderedBufferedEvents == 2 && held.client?.rawBufferedEvents == 0)
                try await socket.emit(Self.futureFrame(sequence: 5))
            }
            do {
                try await owner.value
                Issue.record("Expected the selected ingestion queue to fail closed")
            } catch { /* The safe original category and cleanup are checked below. */ }
            let terminal = await runtime.progressSnapshot()
            let missed = await adapter.progressSnapshot()
            let expectedStage: BotFailureStage = mode == .raw ? .rawQueue : .transfer
            #expect(terminal.phase == .failed && terminal.failingStage == expectedStage)
            #expect(terminal.originalCategory == (mode == .raw
                ? .gatewayEventCapacityExceeded : .clientOrderedTransferCapacityExceeded))
            #expect(terminal.retainedOwners == 0 && terminal.cleanupOwner == nil)
            #expect(missed.firstMissingStage == .invocationCompleted)
            #expect(missed.firstMissingReason == .cancellation)
            #expect(missed.effects[.initial]?.confirmed == 1)
            #expect(missed.client?.shards.first?.socketGeneration == generation)
            if mode == .ordered {
                #expect(missed.client?.orderedTransferFailures == 1)
            } else {
                #expect(missed.client?.orderedTransferFailures == 0)
            }
            #expect(await initialHTTP.executionCount == 1)
        } catch {
            project.release.open()
            route.releaseSecond.open()
            owner.cancel()
            _ = await owner.result
            await initial.close()
            await ordinary.close()
            throw error
        }
        project.release.open()
        route.releaseSecond.open()
        await initial.close()
        await ordinary.close()
        let budgetState = await budget.snapshot(), queue = await hub.snapshot()
        let privateState = await adapter.snapshot(), handlers = await authority.snapshot()
        let initialState = await initial.snapshot(), ordinaryState = await ordinary.snapshot()
        let acknowledgement = await admission.snapshot()
        #expect(await socket.isClosed())
        #expect(await leases.retainedLeaseCount() == 0 && clock.pendingSleepCount == 0)
        #expect(project.release.waitingCount == 0 && route.releaseSecond.waitingCount == 0)
        #expect(acknowledgement.activeCount == 0)
        #expect(budgetState.clients == 0 && budgetState.shards == 0)
        #expect(budgetState.rawEvents == 0 && budgetState.rawBytes == 0)
        #expect(queue.subscriptions == 0 && queue.bufferedEvents == 0 && queue.bufferedBytes == 0
            && queue.waitingConsumers == 0)
        #expect(privateState.subscriptions == 0 && privateState.bufferedEvents == 0
            && privateState.bufferedBytes == 0)
        #expect(privateState.activeHandlers == 0 && privateState.initialHandlers == 0)
        #expect(handlers.activeHandlers == 0 && handlers.waitingHandlers == 0)
        #expect(initialState.activeCount == 0 && initialState.queuedCount == 0)
        #expect(ordinaryState.activeCount == 0 && ordinaryState.queuedCount == 0)
    }

    /// Waits for the first READY and confirmed command public copies.
    /// - Parameters:
    ///   - adapter: Exact trusted adapter whose client is sampled sequentially.
    ///   - count: Two completed publications in this finite fixture.
    /// - Throws: A fixture failure when public projection never catches up.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private static func waitForPublications(
        _ adapter: GatewayInteractionAdapter<ManualClock>, count: UInt64) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while ContinuousClock.now < deadline {
            if (await adapter.progressSnapshot().client?.publicPublications ?? 0) >= count { return }
            try Task.checkCancellation()
            await Task.yield()
        }
        throw TestSupportFailure.scripted("public projection after prior callback")
    }

    /// Observes one selected finite raw or ordered queue occupancy after an explicit frame.
    /// - Parameters:
    ///   - adapter: Exact client and shard sampled through the trusted adapter.
    ///   - mode: Queue that must own the retained events before the overflow.
    ///   - predicate: Fixed cap-specific queue condition for this one test mode.
    /// - Throws: A fixture failure if the intended queue does not fill first.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private static func waitForQueue(
        _ adapter: GatewayInteractionAdapter<ManualClock>,
        mode: InfrastructureQueue, until predicate: @Sendable (ClientSnapshot) -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while ContinuousClock.now < deadline {
            if let client = await adapter.progressSnapshot().client {
                if mode == .raw, client.orderedBufferedEvents > 0 {
                    throw TestSupportFailure.scripted("ordered retention appeared in serial raw control")
                }
                if mode == .ordered, client.rawBufferedEvents >= 2 {
                    throw TestSupportFailure.scripted("raw queue filled before ordered transfer")
                }
                if predicate(client) { return }
            }
            try Task.checkCancellation()
            await Task.yield()
        }
        throw TestSupportFailure.scripted("selected ingestion queue did not fill")
    }

    /// A noninteraction frame consumes raw or ordered queue capacity without creating an effect.
    /// - Parameter sequence: Increasing socket-local Gateway sequence.
    /// - Returns: One bounded future dispatch preserved as an opaque public event.
    private static func futureFrame(sequence: Int) -> String {
        #"{"op":0,"s":\#(sequence),"t":"FUTURE","d":null}"#
    }

    /// Waits until the real shard has installed heartbeat and lease sleepers.
    /// The READY and first-confirmation barriers establish the first use. Call again
    /// after the pending-ACK sample to prove the *next* heartbeat sleep is installed
    /// before advancing virtual time. Bounded yields observe without a wall sleep.
    /// - Parameter clock: The only explicitly advanced clock in this fixture.
    /// - Throws: A fixture failure when the selected owners never install both timers.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private static func waitForReadyTimers(_ clock: ManualClock) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while clock.pendingSleepCount < 2 {
            guard ContinuousClock.now < deadline else {
                throw TestSupportFailure.scripted("ready heartbeat and lease timers")
            }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// Waits for the shard's post-send actor turn after the socket reports its write.
    /// The socket barrier selects the exact heartbeat; this bounded yield only observes
    /// the subsequent actor snapshot and never sleeps or advances virtual time.
    /// - Parameter adapter: Run's already prepared trusted interaction observer.
    /// - Returns: The first sample with a confirmed scheduled write awaiting ACK.
    /// - Throws: A fixture failure if the selected post-send transition never appears.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private static func pendingACKSnapshot(
        _ adapter: GatewayInteractionAdapter<ManualClock>) async throws -> BotProgressSnapshot {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while ContinuousClock.now < deadline {
            let sample = await adapter.progressSnapshot()
            if sample.client?.shards.first?.pendingHeartbeatACKAge != nil { return sample }
            try Task.checkCancellation()
            await Task.yield()
        }
        throw TestSupportFailure.scripted("scheduled heartbeat confirmation")
    }

    /// The one READY frame, sent only after Identify was observed.
    private static let readyFrame =
        #"{"op":0,"s":1,"t":"READY","d":{"session_id":"infrastructure","resume_gateway_url":"wss://resume.discord.gg"}}"#

    /// Encodes one finite command without storing a per-command history.
    /// - Parameters:
    ///   - sequence: Increasing socket-local Gateway sequence.
    ///   - interaction: Distinct synthetic interaction and token identity.
    /// - Returns: One complete typed slash-interaction frame.
    private static func commandFrame(sequence: Int, interaction: Int) -> String {
        #"{"op":0,"s":\#(sequence),"t":"INTERACTION_CREATE","d":{"id":"\#(interaction)","application_id":"9","type":2,"token":"local2-\#(interaction)","version":1,"guild_id":"100","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":1},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#
    }
}
