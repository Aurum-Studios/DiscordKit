// copyright:begin
// File: Tests/DiscordBotDSLTests/BotFirstMissBoundaryTests.swift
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
import DiscordLogging
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing

/// The second real command stops at one selected boundary after a first confirmed response.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
enum FirstMissHold: CaseIterable, Equatable, Sendable {
    /// Stop the selected route before it can claim an initial response.
    case handler
    /// Stop the initial HTTP response after the typed REST request reaches the peer.
    case http
    /// Stop an original-response edit after its separate continuation REST handoff.
    case originalEdit
    /// Stop a follow-up after its separate continuation REST handoff.
    case followup

    /// Whether this arm uses a confirmed second initial callback before its failed effect.
    var isContinuation: Bool { self == .originalEdit || self == .followup }
}

/// One bounded socket with real Hello, Identify, READY and trusted interaction frames.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor FirstMissSocket: WebSocketSessionConnection {
    private let input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(8))
    private var firstReceive = true
    private var closed = false
    private var identifiedOnce = false
    let identified = TestBarrier()

    /// Enqueues one finite server frame without retaining a command history.
    /// - Parameter json: Complete scripted Gateway JSON envelope.
    /// - Throws: A fixture error if the bounded socket can no longer accept the frame.
    func emit(_ json: String) throws {
        guard case .enqueued = input.continuation.yield(.text(json)) else {
            throw TestSupportFailure.scripted("first-miss socket input")
        }
    }

    /// Records only the Identify synchronization point, validating outbound framing.
    /// - Parameters:
    ///   - message: One bounded outbound Gateway frame.
    ///   - context: Original transport cancellation and deadline authority.
    /// - Throws: Invalid framing or a context failure; no network I/O occurs.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let json) = message,
              case .object(let fields) = try JSONValue.parse(json),
              case .number(let opcode) = fields["op"], let number = Int(opcode.rawValue) else {
            throw TestSupportFailure.scripted("first-miss outbound opcode")
        }
        if number == 2 { identifiedOnce = true; identified.open() }
    }

    /// Reports whether the real client reached the Identify adapter write.
    /// - Returns: True after at least one valid Identify on this selected socket.
    func didIdentify() -> Bool { identifiedOnce }

    /// Supplies Hello once, then waits cooperatively for a bounded input or close.
    /// - Parameter context: Original transport cancellation and deadline authority.
    /// - Returns: Next scripted frame, or nil after physical close.
    /// - Throws: Cancellation or deadline errors from the caller's context.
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

    /// Retires the current connection and unblocks the owned receive.
    func closeForReconnect() async { close() }

    /// Finishes the one stream without leaving a receive waiter behind.
    func close() {
        closed = true
        input.continuation.finish()
    }

    /// This peer has no protocol close code to classify.
    /// - Returns: Nil, independently of local close.
    func peerCloseCode() -> Int? { nil }

    /// Reports physical close without exposing any received input.
    /// - Returns: True after the stream has been finished.
    func isClosed() -> Bool { closed }
}

/// A raw READY observer signals only after the public event path has admitted the frame.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct FirstMissReadyObserver: GatewayEventHandler {
    let handlerID = "local2.first-miss.ready"
    let selector = GatewayEventSelector<GatewayEvent>.raw
    let requiredIntents: GatewayIntents = []
    let ready: TestBarrier

    /// Releases the test's readiness gate after the real shard publishes READY.
    /// - Parameters:
    ///   - event: Original public Gateway event, read only for its fixed name.
    ///   - context: Original handler context; no authority is retained by this observer.
    func handle(_ event: GatewayEvent, context: GatewayEventContext) async throws {
        if event.name == "READY" { ready.open() }
    }
}

/// Serializes the two route entries without using a wire ID as a test counter.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor FirstMissRoute {
    private var priorCompleted = false
    let firstConfirmed = TestBarrier()
    let handlerHeld = TestBarrier()
    let release = TestBarrier()
    let mode: FirstMissHold

    /// Selects a handler hold only after the first callback has confirmed.
    /// - Parameter mode: The single failure boundary for this fixture.
    init(mode: FirstMissHold) { self.mode = mode }

    /// Executes the real responder once, then holds and fails the next route when selected.
    /// - Parameter context: Trusted command context and its single response owner.
    /// - Throws: The typed second handler failure or the responder's original HTTP result.
    func handle(_ context: InteractionContext) async throws {
        if priorCompleted, mode == .handler {
            handlerHeld.open()
            try await release.wait()
            throw DiscordError.validation(.invalidValue)
        }
        if priorCompleted, mode.isContinuation {
            try await context.responder.deferResponse(ephemeral: true)
            if mode == .originalEdit {
                _ = try await context.responder.editOriginal(InteractionMessageEdit(content: .value("edited")))
            } else {
                _ = try await context.responder.editOriginal(InteractionMessageEdit(content: .value("completed")))
                _ = try await context.responder.followup(InteractionMessageCreate(content: .value("follow-up")))
            }
            return
        }
        try await context.responder.deferResponse(ephemeral: true)
        if !priorCompleted {
            priorCompleted = true
            firstConfirmed.open()
        }
    }
}

/// One complete error body whose close and retained bytes are checked after the owner joins.
private actor FirstMissErrorBody {
    private var data: Data?
    private var closes = 0

    /// Stores one bounded, synthetic API error response until EOF or explicit close.
    /// - Parameter data: Complete body bytes, with no credentials or customer content.
    init(_ data: Data) { self.data = data }

    /// Transfers the body once; the next read reports natural EOF.
    /// - Returns: The original bytes once, then nil.
    func take() -> Data? { defer { data = nil }; return data }

    /// Counts each stream-close callback and discards any unread bytes.
    func close() {
        closes += 1
        data = nil
    }

    /// Reports exact body-close calls and bytes still held by this test peer.
    /// - Returns: Close count and retained byte count after the owner has joined.
    func snapshot() -> (closes: Int, retainedBytes: Int) { (closes, data?.count ?? 0) }
}

/// Final peer and independently sampled local-resource counts for one telemetry setting.
private struct FirstMissResult: Equatable, Sendable {
    let initialPosts: Int
    let continuationPosts: Int
    let confirmed: UInt64
    let rejected: UInt64
    let originalEditRejections: UInt64
    let originalEditConfirmations: UInt64
    let followupRejections: UInt64
    let duplicateEffects: Int
    let missingPeerSends: Int
    let trackedOwnerResidue: Int
    let retainedQueueEntries: Int
    let retainedQueueBytes: Int
    let reservedEventCapacity: Int
    let reservedByteCapacity: Int
    let errorBodyCloseCalls: Int
    let errorBodyBytes: Int
    let socketLeaseAndTimerResidue: Int
}

/// Exercises the first missing command after an actual ready, confirmed callback.
@Suite("First missing bot boundary", .timeLimit(.minutes(2)))
struct BotFirstMissBoundaryTests {
    /// Waits for actual Identify or a finite wall-clock fixture deadline without polling the socket actor.
    /// - Parameter identified: Selected socket's cancellation-aware outbound Identify barrier.
    /// - Throws: Fixture deadline or a canceled barrier wait; both children join before return.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func awaitIdentify(_ identified: TestBarrier) async throws {
        try await withThrowingTaskGroup(of: Void.self) { children in
            children.addTask { try await identified.wait() }
            children.addTask {
                try await Task.sleep(for: .seconds(10))
                throw TestSupportFailure.scripted("Identify did not start")
            }
            _ = try await children.next()
            children.cancelAll()
        }
    }

    /// A held handler and held HTTP response keep a ready generation while exposing
    /// the earlier confirmed callback; releasing either gate joins every owner.
    /// - Parameter mode: Handler admission or initial HTTP response boundary.
    /// - Throws: Unexpected scripted transport, response, routing or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [FirstMissHold.handler, .http, .originalEdit])
    func readyPriorSuccessThenFirstMiss(mode: FirstMissHold) async throws {
        let without = try await run(mode: mode, observed: false)
        let with = try await run(mode: mode, observed: true)
        #expect(without == with)
        #expect(without.confirmed == (mode.isContinuation ? 2 : 1))
        #expect(without.duplicateEffects == 0 && without.missingPeerSends == 0)
        #expect(without.trackedOwnerResidue == 0 && without.socketLeaseAndTimerResidue == 0)
        #expect(without.retainedQueueEntries == 0 && without.retainedQueueBytes == 0)
        #expect(without.reservedEventCapacity == 0 && without.reservedByteCapacity == 0)
        #expect(without.errorBodyBytes == 0)
        #expect(without.initialPosts == (mode == .handler ? 1 : 2))
        #expect(without.continuationPosts == (mode == .followup ? 2 : (mode.isContinuation ? 1 : 0)))
        #expect(without.rejected == (mode == .http ? 1 : 0))
        #expect(without.originalEditRejections == (mode == .originalEdit ? 1 : 0))
        #expect(without.originalEditConfirmations == (mode == .followup ? 1 : 0))
        #expect(without.followupRejections == (mode == .followup ? 1 : 0))
        #expect(without.errorBodyCloseCalls == (mode == .handler ? 0 : 1))
    }

    /// A follow-up after a confirmed second deferral fails independently from original edits.
    /// - Throws: Missing real READY, confirmed callback, continuation result or joined cleanup.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func readyPriorSuccessThenFollowupMiss() async throws {
        let without = try await run(mode: .followup, observed: false)
        let with = try await run(mode: .followup, observed: true)
        #expect(without == with)
        #expect(without.confirmed == 2 && without.followupRejections == 1)
        #expect(without.initialPosts == 2 && without.continuationPosts == 2)
        #expect(without.originalEditConfirmations == 1)
        #expect(without.originalEditRejections == 0 && without.rejected == 0)
        #expect(without.duplicateEffects == 0 && without.missingPeerSends == 0)
        #expect(without.trackedOwnerResidue == 0 && without.socketLeaseAndTimerResidue == 0)
        #expect(without.retainedQueueEntries == 0 && without.retainedQueueBytes == 0)
        #expect(without.errorBodyCloseCalls == 1 && without.errorBodyBytes == 0)
    }

    /// Composes the real client, shard, lease, BotRuntime, command router and typed REST.
    /// The two fresh runs differ only by optional interval observation.
    /// - Parameters:
    ///   - mode: Boundary to suspend after the prior confirmed callback.
    ///   - observed: Whether detailed interval events are emitted to a bounded no-retention sink.
    /// - Returns: Exact peer/effect/cleanup totals independent of telemetry.
    /// - Throws: A missing barrier, unexpected command outcome or joined owner failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func run(mode: FirstMissHold, observed: Bool) async throws -> FirstMissResult {
        let clock = ManualClock()
        let ready = TestBarrier(), httpHeld = TestBarrier(), secondFailure = TestBarrier()
        let socket = FirstMissSocket(), route = FirstMissRoute(mode: mode)
        let rejectionBody = FirstMissErrorBody(mode == .handler
            ? Data() : Data(#"{"code":50035,"message":"invalid synthetic response"}"#.utf8))
        let discovery = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#
        let botHTTP = try ScriptedHTTPTransport(steps: [{ _ in
            HTTPResponse(status: 200, body: try RequestBody(bytes: Data(discovery.utf8),
                contentType: "application/json").makeStream())
        }])
        let initialHTTP = try ScriptedHTTPTransport(steps: [
            { request in
                guard request.method == "POST" else { throw TestSupportFailure.scripted("first response method") }
                return HTTPResponse(status: 204)
            },
            { request in
                guard request.method == "POST" else { throw TestSupportFailure.scripted("second response method") }
                if mode != .http { return HTTPResponse(status: 204) }
                httpHeld.open()
                try await route.release.wait()
                return HTTPResponse(status: 400, body: try BodyStream(maximumChunkBytes: 4_096,
                    next: { await rejectionBody.take() }, close: { await rejectionBody.close() }))
            }
        ])
        var continuationSteps: [ScriptedHTTPTransport.Step] = []
        if mode == .followup {
            continuationSteps.append { request in
                guard request.method == "PATCH" else { throw TestSupportFailure.scripted("finish original method") }
                return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(Self.messageJSON.utf8),
                    contentType: "application/json").makeStream())
            }
        }
        if mode.isContinuation {
            continuationSteps.append { request in
                guard request.method == (mode == .originalEdit ? "PATCH" : "POST") else {
                    throw TestSupportFailure.scripted("continuation method")
                }
                httpHeld.open()
                try await route.release.wait()
                return HTTPResponse(status: 400, body: try BodyStream(maximumChunkBytes: 4_096,
                    next: { await rejectionBody.take() }, close: { await rejectionBody.close() }))
            }
        }
        let continuationHTTP = try ScriptedHTTPTransport(steps: continuationSteps)
        let token = try BotToken("local2-first-miss-sentinel")
        let leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: 2, maximumWaitingHandlers: 2)
        let admission = try InteractionAcknowledgementAdmission()
        let budget = try ClientResourceBudget()
        let publicHub = GatewayEventHub(configuration: try .init())
        let ordinary = RateLimitCoordinator(clock: clock)
        let initial = RateLimitCoordinator(clock: clock)
        let continuation = RateLimitCoordinator(clock: clock)
        let bot = RESTClient(credential: .bot(token), identity: .init(), transport: botHTTP,
            coordinator: ordinary, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: bot), clock: clock,
            initialClient: { interaction in
                RESTClient(credential: .interaction(interaction.token), identity: .init(),
                    transport: initialHTTP, coordinator: initial, clock: clock,
                    retryPolicy: .init(maximumAttempts: 1))
            },
            continuationServices: { interaction in
                ServiceContext(rest: RESTClient(credential: .interaction(interaction.token), identity: .init(),
                    transport: continuationHTTP, coordinator: continuation, clock: clock,
                    retryPolicy: .init(maximumAttempts: 1)))
            },
            initialScheduling: { await initial.snapshot() },
            continuationScheduling: { await continuation.snapshot() })
        let client = try DiscordClient(token: token,
            configuration: .init(intents: [], shard: .init(maximumReconnectAttempts: 0,
                leaseLifetime: .seconds(60))),
            services: ServiceContext(rest: bot), transport: ScriptedWebSocketTransport(connection: socket),
            clock: clock, leases: leases,
            authority: .init(botID: .init(rawValue: 42), clock: clock, budget: budget),
            events: publicHub)
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "local2-first-miss", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                try await route.handle(context)
            })]))
        let intervals: DiscordIntervalTiming? = observed ? DiscordIntervalTiming(
            clockDomain: 28, sink: { _ in }, now: { clock.now.offset }) : nil
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
            commands: commands, services: services, clock: clock, admission: admission,
            authority: authority, serializesPerShard: false,
            failurePolicy: .continueInvocations, failureObserver: { _ in secondFailure.open() },
            intervals: intervals)
        let events = try EventCompilation.compile(Module(id: "local2-first-miss") {
            FirstMissReadyObserver(ready: ready)
        }, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), handlerAuthority: authority, interactions: adapter)
        let owner = Task { try await runtime.run() }
        do {
            try await awaitIdentify(socket.identified)
            try await socket.emit(Self.readyFrame)
            try await ready.wait()
            let quiet = await adapter.progressSnapshot()
            let generation = try #require(quiet.client?.shards.first?.socketGeneration)
            #expect(quiet.client?.ready == true && quiet.interactionReceipts == 0)
            #expect(quiet.firstMissingStage == nil && quiet.effects.isEmpty)

            try await socket.emit(Self.commandFrame(sequence: 2, interaction: 100))
            try await route.firstConfirmed.wait()
            let prior = await adapter.progressSnapshot()
            #expect(prior.client?.ready == true)
            #expect(prior.client?.shards.first?.socketGeneration == generation)
            #expect(prior.effects[.initial]?.confirmed == 1)
            #expect(prior.stageSuccesses[.initialResponse] == 1)
            #expect(prior.firstMissingStage == nil)

            try await socket.emit(Self.commandFrame(sequence: 3, interaction: 101))
            if mode == .handler { try await route.handlerHeld.wait() }
            else { try await httpHeld.wait() }
            try clock.advance(by: .seconds(1))
            let held = await adapter.progressSnapshot()
            #expect(held.client?.ready == true)
            #expect(held.client?.shards.first?.socketGeneration == generation)
            #expect(held.effects[.initial]?.confirmed == (mode.isContinuation ? 2 : 1))
            if mode == .handler {
                #expect(held.activeHandlers > 0)
                #expect(held.effects[.initial]?.attempted == 1)
            } else if mode == .http {
                #expect(held.effects[.initial]?.attempted == 2)
                #expect(held.oldestActiveAge == .seconds(1))
                #expect(held.initialScheduling?.activeCount == 1)
            } else {
                let kind: BotEffectKind = mode == .originalEdit ? .originalEdit : .followup
                #expect(held.effects[.initial]?.attempted == 2)
                #expect(held.effects[kind]?.attempted == 1)
                if mode == .followup { #expect(held.effects[.originalEdit]?.confirmed == 1) }
                #expect(held.oldestActiveAge == .seconds(1))
                #expect(held.continuationScheduling?.activeCount == 1)
            }

            route.release.open()
            try await secondFailure.wait()
            let missed = await adapter.progressSnapshot()
            #expect(missed.client?.ready == true)
            #expect(missed.client?.shards.first?.socketGeneration == generation)
            #expect(missed.stageSuccesses[.initialResponse] == (mode.isContinuation ? 2 : 1))
            if mode == .handler {
                #expect(missed.firstMissingStage == .invocationCompleted)
                #expect(missed.firstMissingReason == .ownerFailure)
            } else if mode == .http {
                #expect(missed.firstMissingStage == .initialResponse)
                #expect(missed.firstMissingReason == .definiteRejection)
            } else {
                #expect(missed.firstMissingStage == .continuation)
                #expect(missed.firstMissingReason == .definiteRejection)
            }
            try await runtime.shutdown()
            try await owner.value
        } catch {
            if mode == .followup {
                let runtimeState = await runtime.progressSnapshot()
                let clientState = await client.snapshot()
                let discoveries = await botHTTP.executionCount
                let identified = await socket.didIdentify()
                print("T28 follow-up fixture failure: runtime=\(runtimeState.phase.rawValue) "
                    + "client=\(clientState.phase.rawValue) discoveries=\(discoveries) identified=\(identified)")
            }
            route.release.open()
            await socket.close()
            owner.cancel()
            _ = await owner.result
            await initial.close()
            await continuation.close()
            await ordinary.close()
            throw error
        }
        await initial.close()
        await continuation.close()
        await ordinary.close()
        let handlers = await authority.snapshot(), ack = await admission.snapshot()
        let schedule = await initial.snapshot(), continuationSchedule = await continuation.snapshot()
        let ordinarySchedule = await ordinary.snapshot()
        let final = await adapter.progressSnapshot(), privateHub = await adapter.snapshot()
        let publicQueue = await publicHub.snapshot(), allocated = await budget.snapshot()
        let body = await rejectionBody.snapshot()
        let posts = await initialHTTP.executionCount
        let continuationPosts = await continuationHTTP.executionCount
        let confirmed = final.effects[.initial]?.confirmed ?? 0
        let rejected = final.effects[.initial]?.definiteRejections ?? 0
        let editRejected = final.effects[.originalEdit]?.definiteRejections ?? 0
        let editConfirmed = final.effects[.originalEdit]?.confirmed ?? 0
        let followupRejected = final.effects[.followup]?.definiteRejections ?? 0
        let expectedPosts = Int(confirmed + rejected)
        let expectedContinuationPosts = Int(editConfirmed + editRejected + followupRejected)
        let retainedLeases = await leases.retainedLeaseCount()
        let socketClosed = await socket.isClosed()
        #expect(handlers.activeHandlers == 0 && handlers.waitingHandlers == 0)
        #expect(ack.activeCount == 0 && schedule.activeCount == 0 && ordinarySchedule.activeCount == 0)
        #expect(continuationSchedule.activeCount == 0 && continuationSchedule.queuedCount == 0)
        #expect(schedule.queuedCount == 0 && schedule.reservedMetadataCount == 0)
        #expect(ordinarySchedule.queuedCount == 0 && ordinarySchedule.reservedMetadataCount == 0)
        #expect(final.activeHandlers == 0 && final.initialHandlers == 0)
        #expect(final.oldestActiveAge == nil)
        #expect(retainedLeases == 0)
        #expect(clock.pendingSleepCount == 0)
        return FirstMissResult(initialPosts: posts, continuationPosts: continuationPosts,
            confirmed: confirmed, rejected: rejected, originalEditRejections: editRejected,
            originalEditConfirmations: editConfirmed,
            followupRejections: followupRejected,
            duplicateEffects: max(0, posts - expectedPosts)
                + max(0, continuationPosts - expectedContinuationPosts),
            missingPeerSends: max(0, expectedPosts - posts)
                + max(0, expectedContinuationPosts - continuationPosts),
            trackedOwnerResidue: handlers.activeHandlers + handlers.waitingHandlers + ack.activeCount
                + schedule.activeCount + ordinarySchedule.activeCount + continuationSchedule.activeCount
                + final.activeHandlers + final.initialHandlers + privateHub.subscriptions
                + publicQueue.subscriptions + publicQueue.waitingConsumers
                + allocated.clients + allocated.shards,
            retainedQueueEntries: schedule.queuedCount + ordinarySchedule.queuedCount
                + continuationSchedule.queuedCount
                + privateHub.bufferedEvents + publicQueue.bufferedEvents,
            retainedQueueBytes: schedule.queuedBytes + ordinarySchedule.queuedBytes
                + continuationSchedule.queuedBytes
                + privateHub.bufferedBytes + publicQueue.bufferedBytes,
            reservedEventCapacity: allocated.rawEvents, reservedByteCapacity: allocated.rawBytes,
            errorBodyCloseCalls: body.closes, errorBodyBytes: body.retainedBytes,
            socketLeaseAndTimerResidue: retainedLeases + clock.pendingSleepCount + (socketClosed ? 0 : 1))
    }

    /// A valid READY from the only scripted Gateway generation.
    private static let readyFrame =
        #"{"op":0,"s":1,"t":"READY","d":{"session_id":"local2","resume_gateway_url":"wss://resume.discord.gg"}}"#

    /// Complete synthetic message returned when a deferred original response is finished.
    private static let messageJSON =
        #"{"id":"7","channel_id":"4","author":{"id":"5","username":"fixture","discriminator":"0","avatar":null},"content":"complete","timestamp":"2026-10-18T12:00:00Z","edited_timestamp":null,"tts":false,"mention_everyone":false,"mentions":[],"mention_roles":[],"attachments":[],"embeds":[],"pinned":false,"type":20}"#

    /// Encodes a finite command frame; ordinal values are wire sequence, not outcome counters.
    /// - Parameters:
    ///   - sequence: Increasing Gateway sequence for this one socket.
    ///   - interaction: Distinct synthetic interaction/token identity.
    /// - Returns: One trusted interaction-create JSON frame without external I/O.
    private static func commandFrame(sequence: Int, interaction: Int) -> String {
        #"{"op":0,"s":\#(sequence),"t":"INTERACTION_CREATE","d":{"id":"\#(interaction)","application_id":"9","type":2,"token":"local2-\#(interaction)","version":1,"guild_id":"100","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":1},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#
    }
}
