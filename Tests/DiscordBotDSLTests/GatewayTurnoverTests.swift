// copyright:begin
// File: Tests/DiscordBotDSLTests/GatewayTurnoverTests.swift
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
import Synchronization

import Testing

/// Fail closed on a missing precondition instead of silently treating a timeout as evidence.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private func observed(_ label: String, _ predicate: @Sendable () async -> Bool) async throws {
    let limit = ContinuousClock.now.advanced(by: .seconds(10))
    while !(await predicate()) {
        guard ContinuousClock.now < limit else { throw TestSupportFailure.scripted(label) }
        try Task.checkCancellation()
        await Task.yield()
    }
}

/// A single-reader Gateway peer. Counts writes without retaining commands.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor ReviewSocket: WebSocketSessionConnection {
    private let input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(20))
    private let heartbeatMs: Int
    private(set) var beats = 0
    private(set) var identified = false
    private(set) var reads = 0

    /// Chooses a fixed synthetic cadence for the only Gateway connection.
    init(heartbeatMs: Int) { self.heartbeatMs = heartbeatMs }

    /// Enqueues one synthetic JSON envelope or fails the review if the script overflows.
    func emit(_ text: String) {
        if case .enqueued = input.continuation.yield(.text(text)) { return }
        preconditionFailure("Unconsumed scripted frame")
    }

    /// Records opcodes only so no command body or synthetic credential enters the output.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws where C.Duration == Duration {
        try context.check()
        guard case .text(let raw) = message, case .object(let fields) = try JSONValue.parse(raw),
              case .number(let op) = fields["op"], let value = Int(op.rawValue) else {
            throw TestSupportFailure.scripted("outbound opcode")
        }
        if value == 1 { beats += 1 }
        if value == 2 { identified = true }
    }

    /// Immediately returns Hello, then suspends on a cancellable single-reader script.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage? where C.Duration == Duration {
        try context.check()
        reads += 1
        if reads == 1 { return .text(#"{"op":10,"d":{"heartbeat_interval":\#(heartbeatMs)}}"#) }
        var next = input.stream.makeAsyncIterator()
        return await next.next()
    }

    /// A reconnect retires this sole scripted connection.
    func closeForReconnect() async { close() }

    /// Finishes the script and wakes any outstanding read.
    func close() { input.continuation.finish() }

    /// Models a resumable interruption without a close code.
    func peerCloseCode() -> Int? { nil }
}

/// Known initial control responses for every scripted test.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private enum Frames {
    static let ready = #"{"op":0,"s":1,"t":"READY","d":{"session_id":"test","resume_gateway_url":"wss://resume.discord.gg"}}"#
    static let ack = #"{"op":11,"d":null}"#
    static let discovery = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#

    /// Generates a distinct slash invocation token, varying guild after four requests.
    static func command(_ n: Int) -> String {
        #"{"op":0,"s":\#(n+2),"t":"INTERACTION_CREATE","d":{"id":"\#(n)","application_id":"9","type":2,"token":"offline-\#(n)","version":1,"guild_id":"\#(n <= 4 ? 100 : 101)","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":1},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#
    }
}
/// Monotone counters for one runtime plus the duplicate and last-confirmed checks.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class WeekProgress: Sendable {
    struct Counts: Sendable {
        var ack = 0, refused = 0, unknown = 0, duplicates = 0, last = 0
    }
    private let counters = Mutex(Counts())
    /// Classifies the original delivery result before the handler releases its permit.
    func succeeded(_ index: Int) {
        counters.withLock {
            if index <= $0.last { $0.duplicates += 1 }
            $0.ack += 1
            $0.last = index
        }
    }
    /// Counts only the finite diagnostics from the interaction failure observer.
    func failed(_ diagnostic: BotFailureDiagnostic) {
        counters.withLock { value in
            if diagnostic.category == .rateLimitMetadataFull { value.refused += 1 }
            else { value.unknown += 1 }
        }
    }
    /// Snapshots only the aggregate state, without retaining the received interaction.
    var snapshot: Counts { counters.withLock { $0 } }
}

/// Coordinates one current WebSocket, an unmodified client and a real initial-response coordinator.
@Suite(.timeLimit(.minutes(5))) struct GatewayTurnoverTests {
    /// Uses distinct opaque identities by synthetic invocation number, with no retained lookup table.
    static func identity(_ interaction: Interaction) -> RateLimitIdentity {
        RateLimitIdentity(UUID(uuidString: String(format: "00000000-0000-4000-8000-%012llx", interaction.id.rawValue))!)
    }

    /// Service mutations bracket execution with invalidations even on a definite token-expiry rejection.
    /// - Throws: Unexpected descriptor, transport or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func receiptBoundServicesInvalidateTwice() async throws {
        let clock = ManualClock(), invalidations = Mutex(0), rates = RateLimitCoordinator(clock: clock)
        let token = try InteractionToken("service")
        let peer = try ScriptedHTTPTransport(steps: [{ _ in HTTPResponse(status: 204) }])
        let rest = RESTClient(credential: .interaction(token), identity: .init(), transport: peer,
                              coordinator: rates, clock: clock)
        let services = ServiceContext(rest: rest) { invalidations.withLock { $0 += 1 } }
        let endpoint = try InteractionEndpoints.deleteOriginalResponse(applicationID: .init(rawValue: 1), token: token)
        let expiry = clock.now.advanced(by: .seconds(2))
        _ = try await services.execute(endpoint, deadline: nil, interactionExpiresAt: expiry)
        #expect(invalidations.withLock { $0 } == 2)
        try clock.advance(by: .seconds(2))
        await #expect(throws: RateLimitFailure.deadlineExceeded) {
            try await services.execute(endpoint, deadline: nil, interactionExpiresAt: expiry)
        }
        #expect(invalidations.withLock { $0 } == 4)
        #expect(await peer.executionCount == 1)
        await rates.close()
    }

    /// Reconciles every scheduled ACK and callback, with daily health and joined-stop checks.
    /// - Parameter learn: Whether the scripted server returns a one-second learned bucket.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func weekWithAndWithoutHeaders(learn: Bool) async throws {
        try await DiscordLog.$loggerFactory.withValue({ name in
            var logger = Logger(label: name)
            logger.logLevel = .critical
            return logger
        }) {
            try await Self.simulate(learn: learn, cohorts: nil)
        }
    }

    /// Frozen traffic may exhaust live records. Aged cohorts and the final probe must all succeed.
    /// - Parameter aged: Advance beyond reset and token lifetime every 128 commands.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func rapidTurnover(aged: Bool) async throws {
        try await DiscordLog.$loggerFactory.withValue({ name in
            var logger = Logger(label: name)
            logger.logLevel = .critical
            return logger
        }) {
            try await Self.simulate(learn: true, cohorts: aged)
        }
    }

    /// Drives the authentic trusted pipeline with one store and isolated local admission queues.
    /// - Parameters:
    ///   - learn: Supply both headers when true, otherwise leave responses header-free.
    ///   - cohorts: Nil selects the seven-day schedule. Both rapid arms include a recovery probe.
    /// - Throws: Missing milestones, unexpected storage failures or unjoined transport work.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private static func simulate(learn: Bool, cohorts: Bool?) async throws {
        let clock = ManualClock(), socket = ReviewSocket(heartbeatMs: 30000)
        let token = try BotToken("offline"), leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: 16)
        let progress = WeekProgress()
        let store = InProcessRateLimitStore<ManualClock.Instant>()
        let ordinary = RateLimitCoordinator(clock: clock, store: store), initial = RateLimitCoordinator(clock: clock, store: store)
        let headers: [HTTPHeader] = learn ? [
            .init(name: "X-RateLimit-Bucket", value: "offline"), .init(name: "X-RateLimit-Limit", value: "2"),
            .init(name: "X-RateLimit-Remaining", value: "1"), .init(name: "X-RateLimit-Reset-After", value: "1")
        ] : []
        let reply: ScriptedHTTPTransport.Step = { request in
            try #require(request.method == "POST")
            return HTTPResponse(status: 204, headers: headers)
        }
        let discovery: ScriptedHTTPTransport.Step = { _ in
            HTTPResponse(status: 200, body: try RequestBody(bytes: Data(Frames.discovery.utf8), contentType: "application/json").makeStream())
        }
        let http = try ScriptedHTTPTransport(steps: [discovery] + Array(repeating: reply, count: 5040), maximumSteps: 5041)
        let rest = RESTClient(credential: .bot(token), identity: .init(), transport: http, coordinator: ordinary, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { RESTClient(credential: .interaction($0.token), identity: identity($0),
                                        transport: http, coordinator: initial, clock: clock) },
            continuationServices: { ServiceContext(rest: RESTClient(credential: .interaction($0.token),
                identity: identity($0), transport: http, coordinator: ordinary, clock: clock)) })
        let client = try DiscordClient(token: token, configuration: .init(intents: [], shard: .init(
            reconnectBudgetPolicy: .afterHealthySession(minimumDuration: .seconds(300), minimumScheduledHeartbeatACKs: 2))),
            services: .init(rest: rest), transport: ScriptedWebSocketTransport(connection: socket), clock: clock,
            leases: leases, authority: .init(botID: .init(rawValue: 42), clock: clock, budget: .init()),
            events: GatewayEventHub(configuration: .init()))
        let commands = try CommandCompilation.compile(ExistingCommandFamily(id: "offline", definitions: [
            .slash(name: "probe", description: "Offline control") {}
        ], routes: [CommandRoute(key: .command(name: "probe"), handler: { ctx in
            try await ctx.responder.deferResponse(ephemeral: true)
            progress.succeeded(Int(ctx.interaction.id.rawValue))
        })]))
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: 8, maximumWaitingHandlers: 16)
        let admission = try InteractionAcknowledgementAdmission()
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: commands, services: services,
            clock: clock, admission: admission, authority: authority, serializesPerShard: false,
            failurePolicy: .continueInvocations, failureObserver: progress.failed)
        let events = try EventCompilation.compile(Module(id: "review-events") {}, intents: [])
        let runtime = try BotRuntime(client: client, events: events, handlerConfiguration: .init(),
            handlerAuthority: authority, interactions: adapter)
        let task = Task { try await runtime.run() }
        do {
            try await observed("identify") { await socket.identified }
            await socket.emit(Frames.ready)
            try await observed("ready") { await client.snapshot().ready && clock.pendingSleepCount == 2 }
            let initialBeats = await socket.beats
            if initialBeats > 0 {
                await socket.emit(Frames.ack)
                try await observed("initial ACK") { await socket.reads >= 4 }
            }
            var beats = initialBeats, peak = 0
            let count = cohorts == nil ? 5_040 : 3_073
            for index in 1...count {
                let age = index == 3_073 || (cohorts == true && index > 1 && (index - 1).isMultiple(of: 128))
                let ticks = cohorts == nil ? 4 : (age ? 31 : 0)
                for _ in 0..<ticks {
                    let reads = await socket.reads, expected = beats + 1
                    try clock.advance(by: .seconds(30))
                    try await observed("heartbeat") { await socket.beats == expected && clock.pendingSleepCount == 2 }
                    await socket.emit(Frames.ack)
                    try await observed("reader resumed") { await socket.reads > reads }
                    beats += 1
                }
                await socket.emit(Frames.command(index))
                try await observed("command completed") {
                    let value = progress.snapshot
                    guard value.ack + value.refused + value.unknown == index && clock.pendingSleepCount == 2 else { return false }
                    return await authority.snapshot().activeHandlers == 0
                }
                if index.isMultiple(of: 128) || index.isMultiple(of: 720) || index == count {
                    let state = await client.snapshot(), stats = await initial.snapshot(), row = progress.snapshot
                    peak = max(peak, stats.metadataCount + stats.reservedMetadataCount)
                    try #require(state.ready && state.shards.first?.socketGeneration == 1)
                    try #require(stats.activeCount == 0 && stats.queuedCount == 0 && peak <= 4_096)
                    if cohorts == nil && index.isMultiple(of: 720) {
                        #expect(row.ack == index && row.last == index)
                    }
                    if index == 3_072 && cohorts != nil {
                        #expect(row.ack + row.refused == 3_072)
                        if cohorts == true { #expect(row.ack == 3_072) }
                        else { #expect(row.refused > 0) }
                    }
                }
            }
            let row = progress.snapshot, posts = await http.executionCount - 1
            print("learn=\(learn) aged=\(String(describing: cohorts)) ack=\(row.ack) full=\(row.refused) posts=\(posts) beats=\(beats - initialBeats) peak=\(peak)")
            #expect(row.duplicates == 0 && row.unknown == 0 && posts == row.ack && row.last == count)
            if cohorts == nil {
                #expect(beats - initialBeats == 20_160 && row.ack == 5_040 && row.refused == 0)
            }
            try await runtime.shutdown()
            try await task.value
        } catch {
            task.cancel()
            _ = await task.result
            await initial.close()
            await ordinary.close()
            throw error
        }
        await initial.close()
        await ordinary.close()
        let handlers = await authority.snapshot(), active = await admission.snapshot()
        #expect(handlers.activeHandlers == 0 && handlers.waitingHandlers == 0 && active.activeCount == 0)
        #expect(await leases.retainedLeaseCount() == 0)
        #expect(clock.pendingSleepCount == 0)
        for scheduler in [ordinary, initial] {
            let snapshot = await scheduler.snapshot()
            #expect(snapshot.activeCount == 0 && snapshot.orderedOperationsCount == 0 && snapshot.queuedCount == 0)
            #expect(snapshot.reservedMetadataCount == 0 && snapshot.queuedBytes == 0)
        }
    }
}
