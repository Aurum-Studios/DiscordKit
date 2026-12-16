// copyright:begin
// File: Tests/DiscordBotDSLTests/BotFirstMissLeaseTests.swift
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

/// A deliberately noncancellable dependency wait, released only by its test owner.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor LeaseBoundaryGate {
    private var open = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    /// Fires only after the noncancellable continuation is actually retained.
    nonisolated let parked = TestBarrier()

    /// Waits for external release even when the calling task is cancelled.
    func wait() async {
        if open { return }
        await withCheckedContinuation { continuation in
            precondition(waiters.count < 4, "fixture hold exceeded its finite owner set")
            waiters.append(continuation)
            parked.open()
        }
    }

    /// Releases every bounded waiter exactly once, including a cancelled owner.
    func release() {
        guard !open else { return }
        open = true
        for waiter in waiters { waiter.resume() }
        waiters.removeAll()
    }
}

/// The real single-slot ledger is authoritative; only the next validation and
/// final release are test-gated, so a competing replacement cannot be invented.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor LeaseBoundaryStore: ShardLeaseStore {
    typealias LeaseClock = ManualClock
    let backing: InProcessShardLeaseStore<ManualClock>
    nonisolated let validationEntered = TestBarrier()
    nonisolated let releaseEntered = TestBarrier()
    let validationGate = LeaseBoundaryGate()
    let releaseGate = LeaseBoundaryGate()
    private var failNextValidation = false

    /// Retains one production in-process lease store for exact owner/read-back checks.
    /// - Parameter backing: The sole generation-fenced authority for this run.
    init(backing: InProcessShardLeaseStore<ManualClock>) { self.backing = backing }

    /// Arms one future validation, leaving existing READY and callback work unaffected.
    func armValidationFailure() { failNextValidation = true }

    /// Acquires an actual fenced ticket without replacing another owner.
    /// - Parameters:
    ///   - shard: Exact selected shard identity.
    ///   - owner: Run-local nonsecret worker identity.
    ///   - lifetime: Positive requested lease duration.
    /// - Returns: The production ledger's ticket.
    /// - Throws: Original production admission or capacity error.
    func acquire(_ shard: ShardIdentity, owner: UUID, lifetime: Duration) async throws
        -> ShardLease<ManualClock> {
        try await backing.acquire(shard, owner: owner, lifetime: lifetime)
    }

    /// Holds exactly one post-confirmation validation before reporting a closed outage.
    /// - Parameter lease: Original fenced ticket that remains remotely owned while held.
    /// - Throws: Original validation error, or the one injected coordinator outage.
    func validate(_ lease: ShardLease<ManualClock>) async throws {
        if failNextValidation {
            failNextValidation = false
            validationEntered.open()
            await validationGate.wait()
            throw ShardOwnershipFailure.coordinatorUnavailable
        }
        try await backing.validate(lease)
    }

    /// Preserves the real renewal contract; this fixture never advances to its half-life.
    /// - Parameters:
    ///   - lease: Current production ticket.
    ///   - lifetime: Positive requested replacement lifetime.
    /// - Returns: A genuine production replacement if renewal is unexpectedly reached.
    /// - Throws: Original production renewal error.
    func renew(_ lease: ShardLease<ManualClock>, lifetime: Duration) async throws
        -> ShardLease<ManualClock> {
        try await backing.renew(lease, lifetime: lifetime)
    }

    /// Holds mandatory remote cleanup until the test releases it, then removes only
    /// the exact ticket so final zero ownership is independently observable.
    /// - Parameter lease: Ticket selected by the shard's joined cleanup.
    /// - Throws: No error from this scripted backing; the signature preserves the store contract.
    func release(_ lease: ShardLease<ManualClock>) async throws {
        releaseEntered.open()
        await releaseGate.wait()
        await backing.release(lease)
    }

    /// Reads the independent authoritative record count.
    /// - Returns: One while cleanup is held, zero after successful release.
    func retainedCount() async -> Int { await backing.retainedLeaseCount() }
}

/// One scripted Gateway socket with no network I/O or per-event history.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor LeaseBoundarySocket: WebSocketSessionConnection {
    private let input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(8))
    private var firstReceive = true
    private var closed = false
    let identified = TestBarrier()

    /// Offers one complete finite server frame.
    /// - Parameter json: Bounded Gateway JSON envelope.
    /// - Throws: Fixture overflow or closed input.
    func emit(_ json: String) throws {
        guard case .enqueued = input.continuation.yield(.text(json)) else {
            throw TestSupportFailure.scripted("lease boundary socket input")
        }
    }

    /// Signals only the selected Identify write after validating its framed opcode.
    /// - Parameters:
    ///   - message: One bounded outbound Gateway frame.
    ///   - context: Shared send deadline and cancellation authority.
    /// - Throws: Invalid frame or context failure.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let json) = message,
              case .object(let fields) = try JSONValue.parse(json),
              case .number(let opcode) = fields["op"], let number = Int(opcode.rawValue) else {
            throw TestSupportFailure.scripted("lease boundary outbound opcode")
        }
        if number == 2 { identified.open() }
    }

    /// Supplies Hello once, then cooperatively awaits explicit frames or joined close.
    /// - Parameter context: Shared receive deadline and cancellation authority.
    /// - Returns: One scripted frame, or nil after close.
    /// - Throws: Context cancellation or expiry.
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

    /// Retires the selected socket and unblocks receive.
    func closeForReconnect() async { close() }

    /// Finishes input once; repeated close cannot create another stream.
    func close() {
        closed = true
        input.continuation.finish()
    }

    /// No synthetic peer close code alters the original ownership error.
    /// - Returns: Nil.
    func peerCloseCode() -> Int? { nil }

    /// Reports physical close independently of logical shard retirement.
    /// - Returns: Whether the input stream has finished.
    func isClosed() -> Bool { closed }
}

/// Observes a real READY public copy before a command can be sent.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct LeaseBoundaryReady: GatewayEventHandler {
    let handlerID = "local2.lease.ready"
    let selector = GatewayEventSelector<GatewayEvent>.raw
    let requiredIntents: GatewayIntents = []
    let ready: TestBarrier

    /// Opens the gate only for a published READY frame.
    /// - Parameters:
    ///   - event: Original bounded public Gateway event.
    ///   - context: Handler context, not retained by this fixture.
    func handle(_ event: GatewayEvent, context: GatewayEventContext) async throws {
        if event.name == "READY" { ready.open() }
    }
}

/// Confirms the first initial response; the next eligible route holds one
/// callback owner until the lease failure cancels and joins it.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor LeaseBoundaryRoute {
    private var priorConfirmed = false
    let firstConfirmed = TestBarrier()
    let secondEntered = TestBarrier()
    let secondRelease = TestBarrier()

    /// Executes the real initial responder once and holds the next admitted route.
    /// - Parameter context: Trusted command and its sole response owner.
    /// - Throws: Response failure or cancellation of the held second command.
    func handle(_ context: InteractionContext) async throws {
        if priorConfirmed {
            secondEntered.open()
            try await secondRelease.wait()
            try Task.checkCancellation()
            return
        }
        try await context.responder.deferResponse(ephemeral: true)
        priorConfirmed = true
        firstConfirmed.open()
    }
}

/// One real READY interaction success followed by externally held lease failure.
@Suite("First missing lease boundary", .timeLimit(.minutes(2)))
struct BotFirstMissLeaseTests {
    /// A second route is live on the first READY generation when the next lease
    /// validation is held. No other owner may replace its ticket until the test
    /// releases that validation and the mandatory cleanup release; both failures
    /// and physical cleanup remain visible through public snapshots.
    /// - Throws: Scripted fixture, typed lease or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func priorConfirmedThenHeldValidationFailsClosed() async throws {
        let clock = ManualClock(), ready = TestBarrier()
        let socket = LeaseBoundarySocket(), route = LeaseBoundaryRoute()
        let backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let leases = LeaseBoundaryStore(backing: backing)
        let discovery = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#
        let botHTTP = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 200, body: try RequestBody(bytes: Data(discovery.utf8),
                contentType: "application/json").makeStream())
        }])
        let initialHTTP = try ScriptedHTTPTransport(steps: [{ request in
            guard request.method == "POST" else { throw TestSupportFailure.scripted("lease callback method") }
            return HTTPResponse(status: 204)
        }])
        let budget = try ClientResourceBudget()
        let hub = GatewayEventHub(configuration: try .init())
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: 2, maximumWaitingHandlers: 2)
        let admission = try InteractionAcknowledgementAdmission()
        let ordinary = RateLimitCoordinator(clock: clock), initial = RateLimitCoordinator(clock: clock)
        let token = try BotToken("local2-lease-sentinel")
        let bot = RESTClient(credential: .bot(token), identity: .init(),
            transport: botHTTP, coordinator: ordinary, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: bot), clock: clock,
            initialClient: { interaction in RESTClient(credential: .interaction(interaction.token),
                identity: .init(), transport: initialHTTP, coordinator: initial, clock: clock) },
            continuationServices: { interaction in ServiceContext(rest: RESTClient(
                credential: .interaction(interaction.token), identity: .init(),
                transport: initialHTTP, coordinator: ordinary, clock: clock)) })
        let client = try DiscordClient(token: token,
            configuration: .init(intents: [], shard: .init(maximumReconnectAttempts: 0,
                leaseLifetime: .seconds(600))),
            services: ServiceContext(rest: bot), transport: ScriptedWebSocketTransport(connection: socket),
            clock: clock, leases: leases,
            authority: .init(botID: .init(rawValue: 42), clock: clock, budget: budget), events: hub)
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "local2-lease", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                try await route.handle(context)
            })]))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
            commands: commands, services: services, clock: clock, admission: admission,
            authority: authority, serializesPerShard: false)
        let events = try EventCompilation.compile(Module(id: "local2-lease") {
            LeaseBoundaryReady(ready: ready)
        }, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), handlerAuthority: authority, interactions: adapter,
            progressNow: { clock.now.offset })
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
            let prior = await adapter.progressSnapshot()
            #expect(prior.client?.ready == true)
            #expect(prior.client?.shards.first?.socketGeneration == generation)
            #expect(prior.effects[.initial]?.confirmed == 1)
            #expect(prior.firstMissingStage == nil)

            try await socket.emit(Self.commandFrame(sequence: 3, interaction: 101))
            try await route.secondEntered.wait()
            let held = await adapter.progressSnapshot()
            #expect(held.client?.ready == true)
            #expect(held.client?.shards.first?.socketGeneration == generation)
            #expect(held.stageSuccesses[.routeStarted] == 2 && held.activeHandlers > 0)
            #expect(held.effects[.initial]?.confirmed == 1 && held.effects[.initial]?.attempted == 1)

            await leases.armValidationFailure()
            try await socket.emit(#"{"op":1,"d":null}"#)
            try await leases.validationEntered.wait()
            try await leases.validationGate.parked.wait()
            let validationHeld = await adapter.progressSnapshot()
            #expect(validationHeld.client?.ready == true)
            #expect(validationHeld.client?.shards.first?.socketGeneration == generation)
            #expect(await leases.retainedCount() == 1)
            let shard = try ShardIdentity(botID: .init(rawValue: 42),
                topologyGeneration: 0, index: 0, count: 1)
            await #expect(throws: ShardOwnershipFailure.alreadyOwned) {
                try await backing.acquire(shard, owner: UUID(), lifetime: .seconds(30))
            }

            await leases.validationGate.release()
            try await leases.releaseEntered.wait()
            try await leases.releaseGate.parked.wait()
            #expect(await leases.retainedCount() == 1)
            #expect(await runtime.progressSnapshot().retainedOwners == 1)
            #expect(await socket.isClosed())
            await #expect(throws: ShardOwnershipFailure.alreadyOwned) {
                try await backing.acquire(shard, owner: UUID(), lifetime: .seconds(30))
            }
            await leases.releaseGate.release()
            do {
                try await owner.value
                Issue.record("Expected validation outage after joined lease cleanup")
            } catch { /* Safe original category is asserted below. */ }
            let terminal = await runtime.progressSnapshot()
            let missed = await adapter.progressSnapshot()
            #expect(terminal.phase == .failed && terminal.failingStage == .client)
            #expect(terminal.originalCategory == .shardOwnershipCoordinatorUnavailable)
            #expect(terminal.retainedOwners == 0 && terminal.cleanupOwner == nil)
            #expect(terminal.lastJoinDuration != nil && terminal.releasedResources >= 2)
            #expect(missed.firstMissingStage == .invocationCompleted)
            #expect(missed.firstMissingReason == .cancellation)
            #expect(missed.effects[.initial]?.confirmed == 1)
            #expect(missed.client?.shards.first?.retirementReason == .failure)
            #expect(missed.client?.shards.first?.closeGeneration == generation)
            #expect(await initialHTTP.executionCount == 1)
        } catch {
            route.secondRelease.open()
            await leases.validationGate.release()
            await leases.releaseGate.release()
            owner.cancel()
            _ = await owner.result
            await initial.close()
            await ordinary.close()
            throw error
        }
        route.secondRelease.open()
        await initial.close()
        await ordinary.close()
        let owners = await authority.snapshot(), active = await admission.snapshot()
        let publicQueue = await hub.snapshot(), privateQueue = await adapter.snapshot()
        let resources = await budget.snapshot()
        let firstRate = await initial.snapshot(), ordinaryRate = await ordinary.snapshot()
        #expect(await socket.isClosed())
        #expect(await leases.retainedCount() == 0)
        #expect(clock.pendingSleepCount == 0 && route.secondRelease.waitingCount == 0)
        #expect(owners.activeHandlers == 0 && owners.waitingHandlers == 0 && active.activeCount == 0)
        #expect(publicQueue.subscriptions == 0 && publicQueue.bufferedEvents == 0
            && publicQueue.bufferedBytes == 0 && publicQueue.waitingConsumers == 0)
        #expect(privateQueue.subscriptions == 0 && privateQueue.activeHandlers == 0
            && privateQueue.initialHandlers == 0 && privateQueue.bufferedEvents == 0
            && privateQueue.bufferedBytes == 0)
        #expect(resources.clients == 0 && resources.shards == 0
            && resources.rawEvents == 0 && resources.rawBytes == 0)
        #expect(firstRate.activeCount == 0 && firstRate.queuedCount == 0
            && ordinaryRate.activeCount == 0 && ordinaryRate.queuedCount == 0)
        let shard = try ShardIdentity(botID: .init(rawValue: 42),
            topologyGeneration: 0, index: 0, count: 1)
        let replacement = try await backing.acquire(shard, owner: UUID(), lifetime: .seconds(30))
        await backing.release(replacement)
        #expect(await leases.retainedCount() == 0)
    }

    /// Fixed READY payload following the exact Identify gate.
    private static let readyFrame =
        #"{"op":0,"s":1,"t":"READY","d":{"session_id":"lease","resume_gateway_url":"wss://resume.discord.gg"}}"#

    /// Encodes one distinct finite slash command without retaining a payload history.
    /// - Parameters:
    ///   - sequence: Increasing Gateway sequence on this socket.
    ///   - interaction: Distinct synthetic interaction and token ID.
    /// - Returns: Complete bounded interaction-create frame.
    private static func commandFrame(sequence: Int, interaction: Int) -> String {
        #"{"op":0,"s":\#(sequence),"t":"INTERACTION_CREATE","d":{"id":"\#(interaction)","application_id":"9","type":2,"token":"local2-\#(interaction)","version":1,"guild_id":"100","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":1},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#
    }
}
