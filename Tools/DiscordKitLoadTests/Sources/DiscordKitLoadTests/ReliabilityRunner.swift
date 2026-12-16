// File: Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/ReliabilityRunner.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordBenchmarkSupport
import DiscordBotDSL
import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordDSL
import DiscordGateway
import DiscordHTTP
import DiscordInteractions
import DiscordModels
import DiscordTransport
import Foundation

/// One bounded real-owner observation used by the initial offline harness control.
struct ReliabilityProbeResult: Sendable, Equatable {
    let confirmed: Int
    let callbackSends: Int
    let retainedOwners: Int
}

/// A finite offline runner; incomplete work returns a failed report after joined cleanup.
struct ReliabilityRunner: Sendable {
    private let identityProvider: @Sendable (Bool) throws -> ReliabilityIdentity

    /// Binds the exact executable/source identity reader; tests may inject a synthetic identity.
    /// - Parameter identityProvider: Read-only identity capture invoked before and after joined work;
    ///   true requires an explicitly selected compiler for a real-duration run.
    init(identityProvider: @escaping @Sendable (Bool) throws -> ReliabilityIdentity = {
        try ReliabilityIdentity.capture(requireExplicitCompiler: $0)
    }) {
        self.identityProvider = identityProvider
    }

    /// Admits a finite round or real-duration profile and retains honest partial accounting.
    /// - Parameters:
    ///   - rounds: Positive accelerated work count, exclusive of duration.
    ///   - durationSeconds: Positive one-process runtime ceiling, exclusive of rounds.
    ///   - seed: Deterministic local fixture schedule seed.
    /// - Returns: Joined terminal evidence; only a complete validated report may qualify.
    /// - Throws: Invalid dimensions or unavailable clean source/executable identity before work.
    func run(rounds: Int?, durationSeconds: Int?, seed: UInt64 = 29) async throws -> ReliabilityReport {
        guard (rounds == nil) != (durationSeconds == nil),
              rounds.map({ (1...1_000_000).contains($0) }) ?? true,
              durationSeconds.map({ (1...604_800).contains($0) }) ?? true else {
            throw LoadFailure.invalidArguments
        }
        let identity = try identityProvider(durationSeconds != nil)
        var terminal: ReliabilityStatus = .failed
        do {
            _ = try await probeOnce()
            if try identityProvider(durationSeconds != nil) == identity { terminal = .failed }
        } catch is CancellationError { terminal = .cancelled }
        catch { terminal = .failed }
        return ReliabilityReport(schemaVersion: 1, requestedRounds: rounds,
            requestedDurationSeconds: durationSeconds, seed: seed, status: terminal,
            processExitCode: 1, arms: [], weeks: [], faults: [], checkpoints: [],
            finalOwners: 0, identity: identity)
    }

    /// Drives an actual one-command client, shard, lease, private BotDSL route and typed REST callback.
    /// The finite peer and every owner join before the observable result returns.
    /// - Returns: Confirmed callback, physical callback send and post-shutdown owner counts.
    /// - Throws: Fixture setup, missing progress, response failure or joined cleanup failure.
    func probeOnce() async throws -> ReliabilityProbeResult {
        let clock = ContinuousClock(), peer = ReliabilityHTTPPeer(), socket = ReliabilitySocket()
        let rate = RateLimitCoordinator(clock: clock), initialRate = RateLimitCoordinator(clock: clock)
        let token = try BotToken("reliability-local-only")
        let rest = RESTClient(credential: .bot(token), identity: .init(), transport: peer,
            coordinator: rate, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { interaction in
                RESTClient(credential: .interaction(interaction.token), identity: .init(),
                    transport: peer, coordinator: initialRate, clock: clock)
            }, continuationServices: { interaction in
                ServiceContext(rest: RESTClient(credential: .interaction(interaction.token),
                    identity: .init(), transport: peer, coordinator: rate, clock: clock))
            })
        let budget = try ClientResourceBudget()
        let leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let hub = GatewayEventHub(configuration: try .init())
        let client = DiscordClient(token: token,
            configuration: try .init(intents: [], shard: .init(maximumReconnectAttempts: 0,
                leaseLifetime: .seconds(600))), services: ServiceContext(rest: rest),
            transport: ReliabilitySocketTransport(socket: socket), clock: clock, leases: leases,
            authority: try ClientAuthority(botID: .init(rawValue: 42), clock: clock, budget: budget),
            events: hub)
        let progress = ReliabilityProbeProgress()
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "reliability-probe", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                try await context.responder.deferResponse(ephemeral: true)
                await progress.confirm()
            })]))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
            commands: commands, services: services, clock: clock,
            admission: try InteractionAcknowledgementAdmission())
        let events = try EventCompilation.compile(Module(id: "reliability-events") {}, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), interactions: adapter)
        let owner = Task { try await runtime.run() }
        do {
            try await Self.waitFor("Identify") { await socket.didIdentify() }
            try await socket.emit(Self.readyFrame)
            try await Self.waitFor("READY") { await client.snapshot().ready }
            try await socket.emit(Self.commandFrame)
            try await Self.waitFor("callback") { await progress.confirmed() == 1 }
            try await runtime.shutdown()
            try await owner.value
        } catch {
            owner.cancel()
            await socket.close()
            _ = await owner.result
            await initialRate.close()
            await rate.close()
            throw error
        }
        await initialRate.close()
        await rate.close()
        let callbacks = await peer.callbackCount()
        let budgetState = await budget.snapshot()
        let leasesLeft = await leases.retainedLeaseCount()
        let privateQueue = await adapter.progressSnapshot()
        let publicQueue = await hub.snapshot()
        return ReliabilityProbeResult(confirmed: await progress.confirmed(),
            callbackSends: callbacks,
            retainedOwners: budgetState.clients + budgetState.shards + leasesLeft
                + privateQueue.activeHandlers + privateQueue.initialHandlers
                + privateQueue.privateBufferedEvents + (privateQueue.privateBufferedBytes > 0 ? 1 : 0)
                + publicQueue.bufferedEvents + publicQueue.subscriptions
                + publicQueue.waitingConsumers + ((await socket.isClosed()) ? 0 : 1))
    }

    /// Waits for one actual scripted boundary with a finite wall-clock diagnostic cutoff.
    /// - Parameters:
    ///   - label: Fixed nonsecret boundary name for a local failure.
    ///   - predicate: Actor-owned fact sampled without advancing the runtime clock.
    /// - Throws: Cancellation or a finite missing-boundary fixture error.
    private static func waitFor(_ label: String, _ predicate: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !(await predicate()) {
            guard ContinuousClock.now < deadline else { throw LoadFailure.unexpectedResponse }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// One authentic READY event after the socket observed Identify.
    private static let readyFrame =
        #"{"op":0,"s":1,"t":"READY","d":{"session_id":"local","resume_gateway_url":"wss://resume.discord.gg"}}"#
    /// One complete synthetic typed interaction with a path-only token.
    private static let commandFrame =
        #"{"op":0,"s":2,"t":"INTERACTION_CREATE","d":{"id":"1","application_id":"9","type":2,"token":"reliability-1","version":1,"guild_id":"100","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":1},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#
}

/// One exact successful route observation, with no retained interaction.
private actor ReliabilityProbeProgress {
    private var count = 0
    /// Records a confirmed callback after the production responder returned.
    func confirm() { count += 1 }
    /// Returns the actual finite confirmation count.
    func confirmed() -> Int { count }
}

/// A single in-memory HTTP peer that distinguishes discovery from a real callback handoff.
private actor ReliabilityHTTPPeer: HTTPTransport {
    private var callbacks = 0

    /// Executes one bounded discovery or callback exchange without a network socket.
    /// - Parameters:
    ///   - request: Production REST request with the path-only synthetic token.
    ///   - context: Original deadline and cancellation authority.
    /// - Returns: A complete discovery JSON or confirmed empty callback response.
    /// - Throws: Unexpected route/body, cancellation or deadline failure.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> HTTPResponse where C.Duration == Duration {
        try context.check()
        if request.method == "GET", request.url.path == "/api/v10/gateway/bot" {
            let payload = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#
            return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(payload.utf8),
                contentType: "application/json").makeStream())
        }
        guard request.method == "POST", request.url.path.contains("/interactions/"),
              request.url.path.hasSuffix("/callback") else { throw TransportFailure.scriptExhausted }
        _ = try JSONValue.parse(try await ResponseBody.collect(request.body, maximumBytes: 65_536))
        callbacks += 1
        return HTTPResponse(status: 204)
    }

    /// Reads physical callback peer admissions, excluding Gateway discovery.
    func callbackCount() -> Int { callbacks }
}

/// Routes the sole selected socket to the real Gateway shard without opening a network connection.
private struct ReliabilitySocketTransport: WebSocketTransport {
    let socket: ReliabilitySocket
    /// Transfers the in-memory socket after checking the production upgrade deadline.
    /// - Parameters:
    ///   - request: Validated Gateway upgrade URL, not retained by the fixture.
    ///   - context: Connection deadline and cancellation context.
    /// - Returns: The selected single-owner socket.
    /// - Throws: A canceled or expired connection context.
    func connectWebSocket<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> any WebSocketConnection where C.Duration == Duration {
        try context.check()
        return socket
    }
}

/// Bounded synthetic WebSocket frames, preserving Hello/Identify/READY trust order.
private actor ReliabilitySocket: WebSocketSessionConnection {
    private let input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(8))
    private var first = true
    private var identified = false
    private var closed = false

    /// Offers one complete bounded frame or refuses fixture overflow.
    /// - Parameter json: Synthetic Gateway JSON within the fixed input window.
    /// - Throws: A finite peer error after close or queue exhaustion.
    func emit(_ json: String) throws {
        guard case .enqueued = input.continuation.yield(.text(json)) else {
            throw LoadFailure.unexpectedResponse
        }
    }

    /// Counts only the Identify opcode and never retains the encoded credential.
    /// - Parameters:
    ///   - message: Complete production control write.
    ///   - context: Original write deadline and cancellation authority.
    /// - Throws: Invalid control framing or context failure.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let json) = message, case .object(let fields) = try JSONValue.parse(json),
              case .number(let opcode) = fields["op"], let value = Int(opcode.rawValue) else {
            throw LoadFailure.unexpectedResponse
        }
        if value == 2 { identified = true }
    }

    /// Supplies Hello, then one cooperatively closed single-reader frame stream.
    /// - Parameter context: Socket receive deadline and cancellation authority.
    /// - Returns: Next scripted frame or nil after explicit close.
    /// - Throws: Invalid context, cancellation or deadline failure.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        if first {
            first = false
            return .text(#"{"op":10,"d":{"heartbeat_interval":3600000}}"#)
        }
        var iterator = input.stream.makeAsyncIterator()
        return await iterator.next()
    }

    /// Physically finishes the only input stream before the caller joins receive.
    func close() { closed = true; input.continuation.finish() }
    /// Preserves a resumable session only until the test-selected reconnect close.
    func closeForReconnect() async { close() }
    /// Reports no peer close code from the finite in-memory peer.
    func peerCloseCode() -> Int? { nil }
    /// Reads the actual Identify write bit without retaining its message.
    func didIdentify() -> Bool { identified }
    /// Reads physical socket closure after the runtime has joined.
    func isClosed() -> Bool { closed }
}

/// Exactly one cancellation-safe result for a virtual timer, independent of executor order.
private final class ReliabilitySuspension: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Void, any Error>?
    private var continuation: CheckedContinuation<Void, any Error>?

    /// Waits until either virtual advancement or caller cancellation resolves this timer.
    /// - Throws: Cancellation when it wins the single completion race.
    func wait() async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let earlier = lock.withLock { () -> Result<Void, any Error>? in
                    if let result { return result }
                    self.continuation = continuation
                    return nil
                }
                if let earlier { continuation.resume(with: earlier) }
                if Task.isCancelled { resolve(.failure(CancellationError())) }
            }
        } onCancel: { self.resolve(.failure(CancellationError())) }
    }

    /// Publishes only the first timer result, resuming outside the storage lock.
    /// - Parameter value: Successful virtual wake or task cancellation.
    func resolve(_ value: Result<Void, any Error>) {
        let waiter = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            guard result == nil else { return nil }
            result = value
            let waiter = continuation
            continuation = nil
            return waiter
        }
        waiter?.resume(with: value)
    }
}

/// One explicitly advanced runtime clock with at most 64 simultaneous owner timers.
/// Measurements use ContinuousClock instead; virtual time only drives expiry and heartbeat policy.
final class ReliabilityClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        let offset: Duration
        /// Adds one signed clock-local offset without mutating the source instant.
        func advanced(by duration: Duration) -> Self { .init(offset: offset + duration) }
        /// Returns signed elapsed time in this same virtual domain.
        func duration(to other: Self) -> Duration { other.offset - offset }
        /// Orders two instants from this clock domain.
        static func < (lhs: Self, rhs: Self) -> Bool { lhs.offset < rhs.offset }
    }
    private struct Timer {
        let deadline: Instant
        let suspension: ReliabilitySuspension
    }
    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [UUID: Timer] = [:]

    /// Reads current virtual time without advancing it.
    var now: Instant { lock.withLock { current } }
    /// Reports one-nanosecond arithmetic resolution.
    var minimumResolution: Duration { .nanoseconds(1) }
    /// Counts exact currently retained timer registrations after cancellation cleanup.
    var pendingSleepCount: Int { lock.withLock { sleepers.count } }

    /// Suspends until an external advance or cancellation, with bounded registration.
    /// - Parameters:
    ///   - deadline: Inclusive virtual wake instant.
    ///   - tolerance: Unused; the runner never wakes early.
    /// - Throws: Cancellation or a finite timer-capacity failure.
    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        try Task.checkCancellation()
        let id = UUID(), suspension = ReliabilitySuspension()
        let pending = try lock.withLock { () throws -> Bool in
            guard deadline > current else { return false }
            guard sleepers.count < 64 else { throw LoadFailure.invalidArguments }
            sleepers[id] = Timer(deadline: deadline, suspension: suspension)
            return true
        }
        guard pending else { return }
        defer { _ = lock.withLock { sleepers.removeValue(forKey: id) } }
        try await suspension.wait()
    }

    /// Moves virtual time forward and resolves due timers outside the clock lock.
    /// - Parameter duration: Nonnegative finite elapsed interval.
    /// - Throws: Invalid arguments for negative movement.
    func advance(by duration: Duration) throws {
        guard duration >= .zero else { throw LoadFailure.invalidArguments }
        let due = lock.withLock { () -> [ReliabilitySuspension] in
            current = current.advanced(by: duration)
            let ready = sleepers.filter { $0.value.deadline <= current }
            for id in ready.keys { sleepers.removeValue(forKey: id) }
            return ready.values.map(\.suspension)
        }
        for timer in due { timer.resolve(.success(())) }
    }
}
