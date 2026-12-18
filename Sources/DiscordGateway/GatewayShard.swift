// File: Sources/DiscordGateway/GatewayShard.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordTransport
import Foundation

/// Explicit per-shard resource/time bounds. No constructor launches hidden tasks.
public struct GatewayShardConfiguration: Sendable {
    public let maximumFrameBytes: Int
    public let maximumBufferedEvents: Int
    public let maximumBufferedBytes: Int
    public let maximumReconnectAttempts: Int
    /// Replenishment policy; total-run preserves existing lifetime retry accounting.
    public let reconnectBudgetPolicy: GatewayReconnectBudgetPolicy
    public let helloTimeout: Duration
    public let writeTimeout: Duration
    public let leaseLifetime: Duration
    public let retryBase: Duration
    public let retryMaximum: Duration
    public let maximumPendingRequests: Int
    public let maximumResponseEvents: Int
    public let maximumResponseBytes: Int
    public let maximumRequestKeys: Int

    /// Validates finite frame/queue/retry/lease bounds before opening any socket.
    /// - Parameters:
    ///   - maximumFrameBytes: Positive inbound JSON UTF-8 limit, default 1 MiB.
    ///   - maximumBufferedEvents: Positive raw event count limit, default 128.
    ///   - maximumBufferedBytes: Positive total retained wire byte limit, default 4 MiB.
    ///   - maximumReconnectAttempts: Replacement allowance in 0...30, default five; total-run
    ///     by default, or per healthy-separated episode when explicitly configured. Zero permits
    ///     only the original connection attempt under every policy.
    ///   - helloTimeout: Positive timeout for connection/Hello, default 15 seconds.
    ///   - writeTimeout: Positive bound on one control write, default ten seconds.
    ///   - leaseLifetime: Requested lease duration of at least two milliseconds, default 60 seconds.
    ///     Renewal starts by the earlier of its configured half-life or half the actual issued
    ///     remaining duration when an external store caps the ticket.
    ///   - retryBase: Positive exponential reconnect base, default one second.
    ///   - retryMaximum: Maximum retry delay at least the base, default 30 seconds.
    ///   - maximumPendingRequests: Concurrent request/write admission cap, default 16.
    ///   - maximumResponseEvents: Maximum unique chunks per response, default 4,096.
    ///   - maximumResponseBytes: Aggregate retained pending-response wire bytes, default 8 MiB.
    ///   - maximumRequestKeys: Generation-local active/retired correlation key cap, default 4,096.
    ///   - reconnectBudgetPolicy: Default total-run, or explicit healthy-session replenishment.
    ///     Both health thresholds must be strictly positive; no policy changes Identify authority.
    /// - Throws: `invalidConfiguration` for zero/negative bounds, more than 30 retries or invalid health thresholds.
    public init(maximumFrameBytes: Int = 1_048_576, maximumBufferedEvents: Int = 128,
                maximumBufferedBytes: Int = 4_194_304, maximumReconnectAttempts: Int = 5,
                helloTimeout: Duration = .seconds(15), writeTimeout: Duration = .seconds(10),
                leaseLifetime: Duration = .seconds(60), retryBase: Duration = .seconds(1),
                retryMaximum: Duration = .seconds(30), maximumPendingRequests: Int = 16,
                maximumResponseEvents: Int = 4_096, maximumResponseBytes: Int = 8_388_608,
                maximumRequestKeys: Int = 4_096,
                reconnectBudgetPolicy: GatewayReconnectBudgetPolicy = .totalRun) throws {
        guard maximumFrameBytes > 0, maximumBufferedEvents > 0, maximumBufferedBytes > 0,
              (0...30).contains(maximumReconnectAttempts), helloTimeout > .zero,
              writeTimeout > .zero, leaseLifetime >= .milliseconds(2),
              retryBase > .zero, retryMaximum >= retryBase, maximumPendingRequests > 0,
              maximumResponseEvents > 0, maximumResponseBytes > 0, maximumRequestKeys > 0 else { throw GatewayFailure.invalidConfiguration }
        if case .afterHealthySession(let duration, let acknowledgements) = reconnectBudgetPolicy {
            guard duration > .zero, acknowledgements > 0 else { throw GatewayFailure.invalidConfiguration }
        }
        self.reconnectBudgetPolicy = reconnectBudgetPolicy
        self.maximumFrameBytes = maximumFrameBytes; self.maximumBufferedEvents = maximumBufferedEvents
        self.maximumBufferedBytes = maximumBufferedBytes; self.maximumReconnectAttempts = maximumReconnectAttempts
        self.helloTimeout = helloTimeout; self.writeTimeout = writeTimeout; self.leaseLifetime = leaseLifetime
        self.retryBase = retryBase; self.retryMaximum = retryMaximum
        self.maximumPendingRequests = maximumPendingRequests; self.maximumResponseEvents = maximumResponseEvents
        self.maximumResponseBytes = maximumResponseBytes; self.maximumRequestKeys = maximumRequestKeys
    }
}

/// Nonsecret operational state; it deliberately excludes token, session ID, URL and payloads.
/// A sampled waiting age is distinct from READY and carries no automatic retry policy.
public struct GatewayShardSnapshot: Sendable {
    /// Clock-local offset when this actor sampled its own state, nil before run or on regression.
    public let observedAt: Duration?
    public let phase: GatewayPhase
    public let socketGeneration: UInt64
    public let sequence: Int64?
    public let hasResumableSession: Bool
    /// Time since the current generation's successful Identify or Resume adapter write,
    /// while awaiting READY or RESUMED. Nil before write, after readiness or retirement.
    public let awaitingReadyFor: Duration?
    public let bufferedEvents: Int
    public let bufferedBytes: Int
    /// Age of the oldest raw event still awaiting ingestion; nil for an empty queue.
    public let oldestBufferedEventAge: Duration?
    /// Total registered request operations, including pre-write reservations.
    public let pendingRequests: Int
    /// Keys held for operations that have not entered the socket adapter.
    public let reservedRequestKeys: Int
    /// Keys with an unresolved response after an adapter call began.
    public let submittedRequestKeys: Int
    /// Transmitted member nonces unavailable until socket replacement.
    public let retiredRequestKeys: Int
    /// Transmitted ambiguous guild/family scopes unavailable until replacement.
    public let poisonedRequestScopes: Int
    public let applicationWrites: Int
    /// Age since the last confirmed scheduled heartbeat write, nil before the first write.
    public let lastScheduledHeartbeatAge: Duration?
    /// Age of the confirmed scheduled heartbeat still awaiting ACK, nil when none is pending.
    public let pendingHeartbeatACKAge: Duration?
    /// Age since the most recently received heartbeat ACK in this socket generation.
    public let lastHeartbeatACKAge: Duration?
    /// Bounded local renewal state; it does not assert a remote lease-store commit.
    public let renewalStage: GatewayRenewalStage
    /// First retirement origin of this socket generation, nil while it remains live.
    public let retirementReason: GatewayRetirementReason?
    /// Current local replacement allowance while the run is live; shared Identify quota is separate.
    public let reconnectCreditsRemaining: Int
    /// Clock-local offsets of the latest owner close initiation and observed joined completion.
    /// `closeGeneration` may precede `socketGeneration` after a successful replacement.
    public let closeGeneration: UInt64?
    public let closeStartedAt: Duration?
    public let closeJoinedAt: Duration?
    /// Time spent awaiting the latest close from its start through observed join.
    public let lastCloseJoinDuration: Duration?

    /// Applies a caller-selected positive readiness alert threshold to this snapshot.
    /// - Parameter threshold: Strictly positive age to flag; nonpositive values return false.
    /// - Returns: True at equality or above while Identify or Resume awaits readiness.
    public func isReadinessDelayed(after threshold: Duration) -> Bool {
        guard threshold > .zero, let awaitingReadyFor else { return false }
        return awaitingReadyFor >= threshold
    }
}

/// Content-free local renewal states; an uncertain remote commit never becomes an idle success.
public enum GatewayRenewalStage: String, Sendable, Equatable {
    case idle, renewing, joining, uncertain
}

/// The first reason this socket generation retired, independent of later Stop requests.
public enum GatewayRetirementReason: String, Sendable, Equatable {
    case stop, cancellation, failure
}

/// First terminal origin fixes whether a later Stop may replace a peer or owner failure.
private enum GatewayRetirementOrigin {
    /// Explicit caller Stop happened before a socket failure.
    case stop
    /// Run or control-child cancellation happened first and must still escape the run.
    case cancellation
    /// Peer, protocol or authority failure happened first and keeps its classification.
    case failure
}

/// First completed candidate dial or Stop observation; the losing child is always joined.
private enum GatewayDialRaceResult: Sendable {
    /// Connector-selected live socket, still locally owned until final shard adoption.
    case connected(any WebSocketConnection)
    /// The adapter returned its original failure before Stop won.
    case failed(any Error)
    /// Stop won; a late connector result is closed during joined loser cleanup.
    case stopped
}

/// Joins one dial/Stop race while the chosen socket remains locally owned.
/// The shard supplies its live-generation decision after both children join;
/// no returned socket belongs to the shard before that final handoff.
struct GatewayDialSelection {
    /// Chooses the first dial or Stop outcome and joins the losing child.
    /// - Parameters:
    ///   - dial: Adapter-owned connect attempt; a late socket is closed here.
    ///   - stopping: Run-local Stop observation, independently cancellable.
    ///   - mayAdopt: Current shard ownership check after the losing child joins.
    /// - Returns: Selected live socket, or nil when Stop won or the shard retired.
    /// - Throws: Original dial failure or cancellation after joined child cleanup.
    static func connect(
        dial: @escaping @Sendable () async throws -> any WebSocketConnection,
        stopping: @escaping @Sendable () async -> Void,
        mayAdopt: @escaping @Sendable () async -> Bool
    ) async throws -> (any WebSocketConnection)? {
        let selected = await withTaskGroup(of: GatewayDialRaceResult.self) { group in
            group.addTask {
                do {
                    let socket = try await dial()
                    if Task.isCancelled { await socket.close(); return .failed(CancellationError()) }
                    return .connected(socket)
                } catch { return .failed(error) }
            }
            group.addTask { await stopping(); return .stopped }
            let first = await group.next()!
            group.cancelAll()
            while let later = await group.next() {
                if case .connected(let socket) = later { await socket.close() }
            }
            return first
        }
        switch selected {
        case .connected(let socket):
            // The winner is still local until the shard adopts it. Cancellation
            // during the losing Stop waiter's join must close and join this socket.
            do {
                try Task.checkCancellation()
                let live = await mayAdopt()
                try Task.checkCancellation()
                guard live else { await socket.close(); return nil }
                return socket
            } catch {
                await socket.close()
                throw error
            }
        case .failed(let error): throw error
        case .stopped:
            try Task.checkCancellation()
            return nil
        }
    }
}

/// First completed finite retry sleep or Stop observation.
private enum GatewayRetryRaceResult: Sendable {
    /// The fixed retry delay elapsed while the run was live.
    case elapsed
    /// The clock supplied its original failure before Stop won.
    case failed(any Error)
    /// Stop won and the losing timer was cancelled and joined.
    case stopped
}

/// Owns one fenced shard's socket/session and bounded raw ingestion queue.
///
/// `run` supervises receive, heartbeat, authentication and lease renewal as structured
/// children. Control handling never calls user code. Consumers synchronously poll batches;
/// overflow terminates the run and requires resynchronization rather than silently dropping.
/// Gateway v10 JSON/uncompressed commands and bounded request correlation are supported.
/// Typed dispatch decoding is opt-in after ingestion. `GatewayEventHub` separately provides
/// bounded broadcast subscriptions; compression remains separate work. No request is
/// automatically replayed across socket replacement.
public actor GatewayShard<C: Clock, Leases: ShardLeaseStore> where C.Duration == Duration, Leases.LeaseClock == C {
    public nonisolated let identity: ShardIdentity
    private let token: BotToken
    private let intents: UInt64
    private let initialURL: URL
    private let transport: any WebSocketTransport
    private let clock: C
    private let leases: Leases
    private let startup: any GatewayStartupCoordinator
    private let configuration: GatewayShardConfiguration
    private let random: @Sendable () -> Double
    private let owner: UUID
    private var state = GatewaySessionState()
    private var running = false
    private var generation: UInt64 = 0
    /// First terminal signal for the current socket; old callbacks cannot restore readiness.
    private var retiredGeneration: UInt64?
    /// Distinguishes a Stop-first or cancellation-first close from a later Stop after failure.
    private var retirementOrigin: GatewayRetirementOrigin?
    /// Keeps the first control failure from being replaced by a sibling woken by socket close.
    private var firstControlFailure: GatewayFailure?
    private var connection: (any WebSocketConnection)?
    /// Physical close begins at retirement and is joined before a replacement can start.
    private var closingConnection: Task<Void, Never>?
    /// An original renewal failure takes precedence over a derivative closed-socket sibling.
    private var terminalOwnershipFailure: (any Error)?
    private var lease: ShardLease<C>?
    /// One actor-owned renewal per issued ticket; its task is joined before release.
    private var renewal: LeaseRenewal?
    /// A coordinator failure during renew may hide a remote commit; old release cannot clear it.
    private var uncertainRenewalFailure: (any Error)?
    /// Exact predecessor proof remains only while a validation of that ticket is suspended.
    private var settledRenewals: [UInt64: SettledRenewal] = [:]
    private var validatingLeases: [UInt64: Int] = [:]
    /// Fences wait on actor-local signals, never on the store's potentially held return.
    private var renewalWaiters: [UUID: AsyncStream<Void>.Continuation] = [:]
    /// A single shard actor runs once, so this private identity also fences late renewal callbacks.
    private let leaseRun = UUID()
    /// A replacement is retained even when validation, expiry or Stop prevents publication.
    private struct LeaseRenewalResult: Sendable {
        let ticket: ShardLease<C>?
        let failure: (any Error)?
        let uncertainCommit: Bool
    }
    /// Independent store and old-expiry outcomes; both children join before the result is observed.
    private enum LeaseRenewalEvent: Sendable {
        case completed(LeaseRenewalResult)
        case expired
        case timerCancelled
    }
    /// Shared result keyed by this run and the exact ticket being replaced.
    private struct LeaseRenewal: Sendable {
        let run: UUID
        let old: ShardLease<C>
        let task: Task<LeaseRenewalResult, Never>
    }
    /// Allows an old validation to retry only after its own proven replacement.
    private struct SettledRenewal: Sendable {
        let run: UUID
        let old: ShardLease<C>
        let replacementGeneration: UInt64
    }
    private var sessionID: String?
    private var resumeURL: URL?
    private var sequence: Int64?
    /// Successful authentication write time in the injected clock domain; never a retry timer.
    private var awaitingReadySince: C.Instant?
    private var heartbeatPending = false
    /// Captured only after the explicit run starts; inert construction does not read the clock.
    private var observationOrigin: C.Instant?
    private var lastScheduledHeartbeatAt: C.Instant?
    private var pendingHeartbeatSince: C.Instant?
    private var lastHeartbeatACKAt: C.Instant?
    private var closeStartedAt: C.Instant?
    private var closeJoinedAt: C.Instant?
    private var closeGeneration: UInt64?
    private var retriesUsed = 0
    private var renewalJoiners = 0
    /// Optional bounded same-generation certificate; absent under the compatible total-run default.
    private var recoveryHealth: GatewayRecoveryHealth<C.Instant>?
    private struct QueuedEvent: Sendable {
        let event: GatewayEvent
        let interval: DiscordInterval?
    }
    private var events: [QueuedEvent] = []
    private let intervals: DiscordIntervalTiming?
    private var sessionContext: DiscordIntervalContext?
    private var heartbeatInterval: DiscordInterval?
    private var reconnectInterval: DiscordInterval?
    private var bufferedBytes = 0
    private let eventSignal = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    /// Each connect/retry race owns one independent Stop stream; normal loser cancellation
    /// cannot terminate a later race's stream.
    private var stopWaiters: [UUID: AsyncStream<Void>.Continuation] = [:]
    private var stopLatched = false
    private var waitingForEvents = false
    private let identifyConfiguration: GatewayIdentifyConfiguration
    private var commandCoordinator: (any GatewayCommandCoordinator)?
    private var requests: GatewayRequestRegistry
    private var applicationWrites = 0
    private var sentAt: [C.Instant] = []
    private var presenceSentAt: [C.Instant] = []

    /// Stores a complete injected shard runtime without performing I/O.
    /// - Parameters:
    ///   - identity: Validated fixed-topology shard; changing topology requires drain and a new instance.
    ///   - token: Redacted bot credential; exposed only while encoding Identify/Resume for trusted origins.
    ///   - intents: Explicit Discord intents; privileged intents require portal configuration/review.
    ///   - discovery: Current authenticated discovery snapshot; its URL is origin validated.
    ///   - transport: Qualified injected WebSocket adapter; session capability enables resumable aborts/codes.
    ///   - clock: Monotonic clock shared with the lease store.
    ///   - leases: Shared injectable ownership store, failing closed on outages or expired fences.
    ///   - startup: Shared per-credential atomic Identify budget, also shared across topology generations.
    ///   - configuration: Finite bounds/timeouts validated before construction.
    ///   - identifyConfiguration: Validated optional Identify fields; default portable properties.
    ///   - commandCoordinator: Shared per-bot opcode/resource admission, preserved across replacements.
    ///     Nil creates a bounded local authority on first command; share an injected authority
    ///     across workers/handoffs to preserve cooldowns beyond one actor lifetime.
    ///   - intervals: Optional detailed runtime hooks; nil performs no instrumentation clock reads.
    ///   - owner: Fresh nonsecret worker ID; defaults to a random UUID.
    ///   - random: Independent jitter sample; values are clamped to 0...1 and nonfinite samples become 0.5.
    public init(identity: ShardIdentity, token: BotToken, intents: UInt64, discovery: GatewayDiscovery,
                transport: any WebSocketTransport, clock: C, leases: Leases,
                startup: any GatewayStartupCoordinator, configuration: GatewayShardConfiguration,
                identifyConfiguration: GatewayIdentifyConfiguration = .default,
                commandCoordinator: (any GatewayCommandCoordinator)? = nil,
                intervals: DiscordIntervalTiming? = nil,
                owner: UUID = UUID(), random: @escaping @Sendable () -> Double = { Double.random(in: 0...1) }) {
        self.identity = identity; self.token = token; self.intents = intents; initialURL = discovery.url
        self.transport = transport; self.clock = clock; self.leases = leases; self.startup = startup
        self.configuration = configuration; self.owner = owner; self.random = random
        self.identifyConfiguration = identifyConfiguration; self.commandCoordinator = commandCoordinator
        self.intervals = intervals
        requests = GatewayRequestRegistry(maximumRequests: configuration.maximumPendingRequests,
            maximumEvents: configuration.maximumResponseEvents, maximumBytes: configuration.maximumResponseBytes,
            maximumRetiredKeys: configuration.maximumRequestKeys)
    }

    /// Runs until explicit stop, cancellation, exhausted retries or a terminal failure.
    ///
    /// A single run is allowed per instance. First terminal signals withdraw readiness
    /// and disconnect request waiters before cleanup closes the active socket and awaits
    /// all children, discards queued events/session state and releases the latest lease.
    /// Trace diagnostics correlate ownership, protocol, authentication, heartbeat and cleanup
    /// under one ephemeral operation scope; payloads and persistent identities are excluded.
    /// Session-aware adapters preserve resumable sessions across reconnect; ordinary
    /// adapters use conservative fresh Identify after their graceful close.
    /// - Throws: Cancellation, ownership/coordinator failures, fatal close, malformed control,
    ///   overflow or bounded retry exhaustion. Unknown injected errors become the fixed
    ///   `coordinatorUnavailable` category so dependency text cannot expose credentials.
    ///   Remote release failure or an unreconciled renewal commit takes precedence over a
    ///   prior run error so uncertain handoff remains visible.
    public func run() async throws {
        guard !running, state.phase == .disconnected else { throw GatewayFailure.alreadyRunning }
        try Task.checkCancellation()
        running = true
        observationOrigin = clock.now
        let interval = intervals?.begin(.gatewaySession, stage: .operation)
        sessionContext = interval?.context
        defer { sessionContext = nil }
        do {
            try await runObserved()
            interval?.end()
        } catch {
            interval?.end(Self.intervalOutcome(error))
            throw error
        }
    }

    /// Supervises the original runtime; the public owner terminates its interval after cleanup returns.
    private func runObserved() async throws {
        try await DiscordLog.withOperation("gateway.session", event: "gateway.operation") {
            DiscordLog.makeLogger("gateway.session").info("Gateway shard started", metadata: ["dk.event": "gateway.shard.started"])
            var runFailure: (any Error)?
            do {
                DiscordLog.makeLogger("gateway.ownership").trace("Gateway ownership acquisition started", metadata: ["dk.event": "gateway.lease.acquire"])
                let acquired = try await leases.acquire(identity, owner: owner, lifetime: configuration.leaseLifetime)
                lease = acquired
                DiscordLog.makeLogger("gateway.ownership").trace("Gateway ownership acquired", metadata: ["dk.event": "gateway.lease.acquired"])
                guard running else { throw CancellationError() }
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask { try await self.connectionLoop() }
                    group.addTask { try await self.ownershipLoop() }
                    defer { group.cancelAll() }
                    var firstFailure: (any Error)?
                    do { _ = try await group.next() }
                    catch { firstFailure = error }
                    group.cancelAll()
                    // A terminal lease failure may retire the socket just as the connection
                    // child returns. Drain both results before choosing the original cause.
                    while !group.isEmpty {
                        do { _ = try await group.next() }
                        catch { if firstFailure == nil || firstFailure is CancellationError { firstFailure = error } }
                    }
                    if let terminalOwnershipFailure { throw terminalOwnershipFailure }
                    if let firstFailure {
                        if firstFailure is CancellationError, state.phase == .draining, !Task.isCancelled { return }
                        throw firstFailure
                    }
                }
            } catch {
                if generation > 0 {
                    let cancelling = retiredGeneration != generation && (Task.isCancelled || error is CancellationError)
                    retire(generation: generation, at: clock.now,
                           terminal: cancelling, cancelled: cancelling)
                }
                runFailure = safeGatewayFailure(error)
            }
            // A failed remote release is observable even when the original run also failed.
            // Until expiry, an external coordinator may still retain the ownership record.
            let shutdown = intervals?.begin(.gatewaySession, stage: .shutdown, parent: sessionContext)
            do { try await finish(interruptedOutcome: runFailure.map { Self.intervalOutcome($0) } ?? .cancelled); shutdown?.end() }
            catch { shutdown?.end(Self.intervalOutcome(error)); throw error }
            if let runFailure {
                if runFailure is CancellationError {
                    DiscordLog.makeLogger("gateway.session").debug("Gateway shard cancelled", metadata: ["dk.event": "gateway.shard.cancelled"])
                } else {
                    DiscordLog.makeLogger("gateway.session").error("Gateway shard failed", metadata: ["dk.event": "gateway.shard.failed"])
                }
                throw runFailure
            }
            DiscordLog.makeLogger("gateway.session").info("Gateway shard stopped", metadata: ["dk.event": "gateway.shard.stopped"])
        }
    }

    /// Requests controlled drain/handoff; closing unblocks receive, connect and
    /// retry waits before `run` finishes joined cleanup.
    /// Repeated stops are harmless. The caller should await its run task before handing off topology.
    /// Stopping a never-started instance permanently transitions it to stopped without acquiring a lease.
    public func stop() async {
        DiscordLog.makeLogger("gateway.session").debug("Gateway shard stop requested", metadata: ["dk.event": "gateway.shard.stop_requested"])
        let neverStarted = !running && state.phase == .disconnected
        retire(generation: generation, at: clock.now, draining: true)
        if let closingConnection {
            await closingConnection.value
            recordCloseJoin()
        }
        if neverStarted { _ = try? state.apply(.closed) }
    }

    /// Returns a nonsecret snapshot without suspending or running handlers.
    /// Readiness age is sampled from the injected clock only after a confirmed auth write.
    /// - Returns: Current lifecycle/generation/sequence, readiness age and bounded event accounting.
    public func snapshot() -> GatewayShardSnapshot {
        let now = clock.now
        let awaitingReadyFor: Duration?
        if (state.phase == .identifying || state.phase == .resuming),
           retiredGeneration != generation, let awaitingReadySince {
            awaitingReadyFor = max(.zero, awaitingReadySince.duration(to: now))
        } else { awaitingReadyFor = nil }
        let renewalStage: GatewayRenewalStage = uncertainRenewalFailure != nil ? .uncertain
            : renewalJoiners > 0 ? .joining : renewal != nil ? .renewing : .idle
        let retirementReason: GatewayRetirementReason? = switch retirementOrigin {
        case .some(.stop): .stop
        case .some(.cancellation): .cancellation
        case .some(.failure): .failure
        case nil: nil
        }
        return GatewayShardSnapshot(observedAt: observationOrigin.flatMap { validElapsed(from: $0, to: now) },
            phase: state.phase, socketGeneration: generation, sequence: sequence,
            hasResumableSession: sessionID != nil && sequence != nil && resumeURL != nil,
            awaitingReadyFor: awaitingReadyFor, bufferedEvents: events.count, bufferedBytes: bufferedBytes,
            oldestBufferedEventAge: events.first?.event.elapsedSinceIngestion.flatMap { $0 >= .zero ? $0 : nil },
            pendingRequests: requests.pending.count, reservedRequestKeys: requests.reservedRequestKeys,
            submittedRequestKeys: requests.submittedRequestKeys, retiredRequestKeys: requests.retiredRequestKeys,
            poisonedRequestScopes: requests.poisonedRequestScopes, applicationWrites: applicationWrites,
            lastScheduledHeartbeatAge: lastScheduledHeartbeatAt.flatMap { validElapsed(from: $0, to: now) },
            pendingHeartbeatACKAge: pendingHeartbeatSince.flatMap { validElapsed(from: $0, to: now) },
            lastHeartbeatACKAge: lastHeartbeatACKAt.flatMap { validElapsed(from: $0, to: now) },
            renewalStage: renewalStage, retirementReason: retirementReason,
            reconnectCreditsRemaining: running ? max(0, configuration.maximumReconnectAttempts - retriesUsed) : 0,
            closeGeneration: closeGeneration,
            closeStartedAt: closeStartedAt.flatMap { start in
                observationOrigin.flatMap { validElapsed(from: $0, to: start) }
            },
            closeJoinedAt: closeJoinedAt.flatMap { joined in
                observationOrigin.flatMap { validElapsed(from: $0, to: joined) }
            },
            lastCloseJoinDuration: closeStartedAt.flatMap { start in
                closeJoinedAt.flatMap { validElapsed(from: start, to: $0) }
            })
    }

    /// Rejects clock regression rather than inventing a zero-duration age or close.
    /// - Parameters:
    ///   - start: Earlier owner event in the injected clock domain.
    ///   - end: Current sample or observed join in the same domain.
    /// - Returns: Nonnegative elapsed time, or nil when the clock moved backward.
    private func validElapsed(from start: C.Instant, to end: C.Instant) -> Duration? {
        let elapsed = start.duration(to: end)
        return elapsed >= .zero ? elapsed : nil
    }

    /// Records only the first observed completion of the current close owner.
    /// Repeated Stop callers may join the same task without extending its reported duration.
    private func recordCloseJoin() {
        guard closeStartedAt != nil, closeJoinedAt == nil else { return }
        closeJoinedAt = clock.now
    }

    /// Checks that an offered interaction still belongs to a live ready socket generation.
    /// - Parameter expected: Socket generation carried by the original raw event.
    /// - Returns: False after Stop, reconnect or any readiness loss.
    package func isReadyGeneration(_ expected: UInt64) -> Bool {
        running && generation == expected && retiredGeneration != expected && state.phase == .ready
    }

    /// Removes the oldest bounded batch in shard ingestion order without waiting for new events.
    /// - Parameter maximum: Positive maximum event count; default 64. Nonpositive values return empty.
    /// - Returns: Up to `maximum` queued events, possibly empty; no global or exactly-once ordering is promised.
    public func drainEvents(maximum: Int = 64) -> [GatewayEvent] {
        guard maximum > 0 else { return [] }
        let count = min(maximum, events.count)
        let queued = Array(events.prefix(count))
        events.removeFirst(count)
        let result = queued.map(\.event)
        bufferedBytes -= result.reduce(0) { $0 + $1.byteCount }
        for entry in queued { entry.interval?.end() }
        DiscordLog.makeLogger("gateway.events").trace("Gateway ingestion batch drained", metadata: ["dk.event": "gateway.events.drained", "dk.events": .stringConvertible(count), "dk.queued": .stringConvertible(events.count), "dk.bytes": .stringConvertible(bufferedBytes)])
        return result
    }

    /// Waits for and removes one bounded batch without polling or running consumer code.
    /// Exactly one ingestion consumer may call this method, and it must not also use
    /// `drainEvents`. The wake-up stream retains at most one signal; payloads remain in
    /// the existing count/byte bounded queue. Cancellation terminates this single-consumer
    /// wake-up stream; create a new shard for a later run. Control work never awaits it.
    /// - Parameter maximum: Positive batch limit, default 64.
    /// - Returns: Ordered events, or nil after stop/cleanup with no queued events.
    /// - Throws: Cancellation, `alreadyRunning` for an overlapping consumer, or
    ///   `invalidConfiguration` for a nonpositive batch limit.
    public func nextEvents(maximum: Int = 64) async throws -> [GatewayEvent]? {
        guard maximum > 0 else { throw GatewayFailure.invalidConfiguration }
        guard !waitingForEvents else { throw GatewayFailure.alreadyRunning }
        waitingForEvents = true
        defer { waitingForEvents = false }
        var iterator = eventSignal.stream.makeAsyncIterator()
        while events.isEmpty {
            DiscordLog.makeLogger("gateway.events").trace("Gateway ingestion consumer waiting for events", metadata: ["dk.event": "gateway.events.wait"])
            try Task.checkCancellation()
            guard await iterator.next() != nil else {
                try Task.checkCancellation()
                return events.isEmpty ? nil : drainEvents(maximum: maximum)
            }
        }
        try Task.checkCancellation()
        return drainEvents(maximum: maximum)
    }

    /// Sends one typed command through the current fenced ready session, without REST scheduling.
    /// Application writes use immediate bounded admission: at most 110 total events per rolling
    /// minute leaves ten of Discord's 120 slots for control traffic. Presence additionally allows
    /// five writes per 20 seconds. Reservations are never refunded after an ambiguous write.
    /// Raw request keys are reserved during preflight, then retired at socket entry.
    /// A proven pre-write refusal releases them for another operation in this generation;
    /// a submitted raw response cannot complete a later correlated request.
    /// - Parameter command: Validated 4,096-byte command with explicit required intents and guild scope.
    /// - Throws: Cancellation, `notReady`, `missingIntent`, capacity, scope, rate, authority or
    ///   sanitized adapter errors. Caller decides whether a failed mutation can safely be repeated.
    public func send(_ command: GatewayCommand) async throws {
        do {
            try Task.checkCancellation()
            guard state.phase == .ready else { throw GatewayFailure.notReady }
            let requestID = try requests.fenceUncorrelated(command)
            defer { if let requestID { requests.remove(requestID) } }
            try await sendCommand(command, generation: generation,
                                  requestID: requestID, uncorrelated: true)
        }
        catch { throw safeGatewayFailure(error) }
    }

    /// Sends and collects one bounded member, soundboard or channel-info request.
    ///
    /// Member requests require a unique nonempty nonce per socket generation. Soundboard and
    /// channel-info protocols contain no nonce: only one request per guild/family can be active,
    /// and cancellation/timeout/write uncertainty fences that scope until socket replacement.
    /// Successful nonce-less replies identify guild/family only; unsolicited/duplicate replies
    /// are inherently indistinguishable. Consumers requiring stronger freshness must reconnect.
    /// Raw responses remain independently available in `drainEvents`; callers must drain that
    /// ingestion queue to avoid its documented overflow. A proven pre-write refusal releases
    /// its reserved key; after adapter entry the nonce or ambiguous scope stays fenced.
    /// No automatic retry or request replay runs.
    /// - Parameters:
    ///   - command: Typed request with correct shard routing; presence/voice updates are rejected.
    ///   - timeout: Positive total send-and-response deadline through one day, default 30 seconds.
    /// - Returns: All unique member chunks in chunk-index order, or every requested guild response.
    /// - Throws: Cancellation; closed admission/transport failures; or `GatewayRequestFailure`
    ///   with bounded partial observations for timeout, disconnect, malformed chunks, overflow
    ///   and server rate limits. Cancellation disposes registration before returning.
    public func request(_ command: GatewayCommand, timeout: Duration = .seconds(30)) async throws -> GatewayRequestResult {
        try Task.checkCancellation()
        guard timeout > .zero, timeout <= .seconds(86_400) else { throw GatewayFailure.invalidConfiguration }
        guard state.phase == .ready else { throw GatewayFailure.notReady }
        let active = generation, id = UUID(), deadline = clock.now.advanced(by: timeout)
        let stream = try requests.register(id: id, command: command)
        defer { requests.remove(id) }
        do {
            return try await withThrowingTaskGroup(of: GatewayRequestResult.self) { group in
                group.addTask {
                    do { try await self.sendCommand(command, generation: active, requestID: id) }
                    catch {
                        // A reply or disconnect may finish registration while the write's
                        // post-send fence is suspended. Prefer that buffered terminal evidence.
                        if await self.requestIsPending(id) { throw error }
                    }
                    var iterator = stream.makeAsyncIterator()
                    guard let result = try await iterator.next() else { throw CancellationError() }
                    return result
                }
                group.addTask { [clock] in
                    DiscordLog.makeLogger("gateway.requests").trace("Gateway correlated request waiting for deadline", metadata: ["dk.event": "gateway.request.deadline.wait"])
                    try await clock.sleep(until: deadline, tolerance: nil)
                    throw GatewayRequestFailure(reason: .timedOut, partialEvents: [], retryAfter: nil)
                }
                defer { group.cancelAll() }
                return try await group.next()!
            }
        } catch let failure as GatewayRequestFailure {
            if failure.reason == .timedOut {
                throw GatewayRequestFailure(reason: .timedOut, partialEvents: requests.partial(id), retryAfter: nil)
            }
            throw failure
        } catch { throw safeGatewayFailure(error) }
    }

    /// Checks whether a send error still owns an unresolved request registration.
    /// - Parameter id: Operation identity, never exposed on the wire.
    /// - Returns: False when a received result or disconnection already completed the stream;
    ///   the caller must then consume that terminal evidence instead of losing partial progress.
    private func requestIsPending(_ id: UUID) -> Bool { requests.pending[id] != nil }

    /// Admits one caller-owned application write without an unbounded actor/adapter queue.
    /// - Parameters:
    ///   - command: Validated typed command; its encoded data never enters errors.
    ///   - generation: Captured generation, checked around coordinator and transport suspensions.
    ///   - requestID: Optional reserved correlation operation, submitted only at adapter entry.
    ///   - uncorrelated: Whether a raw send must retire its submitted key before adapter suspension.
    /// - Throws: Cancellation, missing intent, nonready/stale session, finite capacity,
    ///   wrong shard, caller-visible rate delay, authority loss or adapter write failure.
    private func sendCommand(_ command: GatewayCommand, generation active: UInt64,
                             requestID: UUID? = nil, uncorrelated: Bool = false) async throws {
        try Task.checkCancellation()
        guard state.phase == .ready else { throw GatewayFailure.notReady }
        guard command.requiredIntents.rawValue & intents == command.requiredIntents.rawValue else { throw GatewayFailure.missingIntent }
        guard applicationWrites < configuration.maximumPendingRequests else { throw GatewayFailure.commandCapacityExceeded }
        applicationWrites += 1
        defer { applicationWrites -= 1 }
        try await fence(active)
        if commandCoordinator == nil {
            commandCoordinator = try InProcessGatewayCommandCoordinator(botID: identity.botID, clock: clock)
        }
        let coordinator = commandCoordinator!
        let admission = try await coordinator.reserve(command, for: identity)
        try await fence(active)
        guard state.phase == .ready else { throw GatewayFailure.notReady }
        if case .limited(let retryAfter) = admission { throw GatewayFailure.commandRateLimited(retryAfter: retryAfter) }
        if command.kind == .presence {
            let now = clock.now
            presenceSentAt.removeAll { $0.duration(to: now) >= .seconds(20) }
            guard presenceSentAt.count < 5 else {
                throw GatewayFailure.commandRateLimited(retryAfter: now.duration(to: presenceSentAt[0].advanced(by: .seconds(20))))
            }
            presenceSentAt.append(now)
        }
        try await send(opcode: command.opcode.rawValue, data: command.data, generation: active,
                       requestID: requestID, uncorrelated: uncorrelated)
    }

    /// Records RATE_LIMITED independently of REST and completes matching request waiters.
    /// - Parameters:
    ///   - value: Raw server payload; only numeric opcode/delay and optional guild/nonce are interpreted.
    ///   - generation: Receive generation, revalidated around shared coordinator mutation.
    /// - Throws: Malformed rate metadata, invalid bounded delay or coordinator/authority failure.
    private func recordRateLimit(_ value: JSONValue, generation active: UInt64) async throws {
        guard case .object(let data) = value,
              case .number(let op) = data["opcode"], let opcode = Int(op.rawValue), opcode >= 0,
              case .number(let delay) = data["retry_after"], let seconds = Double(delay.rawValue),
              seconds.isFinite, seconds > 0, seconds <= 86_400 else { throw GatewayFailure.invalidPayload }
        let retryAfter = Duration.nanoseconds(Int64((seconds * 1_000_000_000).rounded(.up)))
        var guild: GuildID?, nonce: String?
        if case .object(let metadata) = data["meta"] {
            if let value = metadata["guild_id"] {
                guard case .string(let raw) = value, let parsed = GuildID(raw) else { throw GatewayFailure.invalidPayload }
                guild = parsed
            }
            if let value = metadata["nonce"] {
                guard case .string(let parsed) = value else { throw GatewayFailure.invalidPayload }
                nonce = parsed
            }
        }
        if commandCoordinator == nil {
            commandCoordinator = try InProcessGatewayCommandCoordinator(botID: identity.botID, clock: clock)
        }
        do {
            try await commandCoordinator!.recordLimit(opcode: GatewayOpcode(rawValue: opcode), guildID: guild, retryAfter: retryAfter)
        } catch { throw safeGatewayFailure(error) }
        try await fence(active)
        requests.rateLimited(opcode: opcode, guild: guild, nonce: nonce, retryAfter: retryAfter)
    }

    /// Owns sequential socket generations and a finite retry allowance under the explicitly selected policy.
    /// Healthy-session credit never bypasses fatal/ownership/continuity classification or shared startup admission.
    /// Pre-socket dial failures retain validated Resume state; established generic sockets do not.
    /// - Throws: Cancellation or terminal protocol/ownership failures; transient errors consume retries.
    private func connectionLoop() async throws {
        var retries = 0
        while running {
            try Task.checkCancellation()
            guard generation < UInt64.max else { throw GatewayFailure.staleGeneration }
            generation += 1
            retiredGeneration = nil
            awaitingReadySince = nil
            lastScheduledHeartbeatAt = nil
            pendingHeartbeatSince = nil
            lastHeartbeatACKAt = nil
            retirementOrigin = nil
            firstControlFailure = nil
            DiscordLog.makeLogger("gateway.session").debug("Gateway connection attempt started", metadata: ["dk.event": "gateway.connection.started"])
            requests.reset(); sentAt.removeAll(); presenceSentAt.removeAll()
            let active = generation
            recoveryHealth = GatewayRecoveryHealth(policy: configuration.reconnectBudgetPolicy)
            _ = try state.apply(.start)
            do {
                try await fence(active)
                let request = HTTPRequest(method: "GET", url: resumeURL ?? initialURL)
                guard let socket = try await connectUntilStopped(request, generation: active) else { return }
                guard running, generation == active else { await socket.close(); return }
                connection = socket
                DiscordLog.makeLogger("gateway.session").trace("Gateway socket connected", metadata: ["dk.event": "gateway.connection.connected"])
                try await fence(active)
                _ = try state.apply(.connected)
                try await supervise(socket, generation: active)
                throw GatewayFailure.disconnected
            } catch {
                // Freeze the first failure before peer inspection or joined socket cleanup can advance time.
                let cancelling = retiredGeneration != active && (Task.isCancelled || error is CancellationError)
                retire(generation: active, at: clock.now, terminal: cancelling, cancelled: cancelling)
                let firstOrigin = retirementOrigin
                let healthySession = recoveryHealth?.permitsReset(at: clock.now) ?? false
                let socket = connection
                let code = await (socket as? any WebSocketSessionConnection)?.peerCloseCode()
                if let closingConnection {
                    await closingConnection.value
                    recordCloseJoin()
                }
                closingConnection = nil
                // A failed dial has no socket to invalidate a previously validated Resume session.
                // An established generic socket still requires a fresh Identify after ordinary close.
                if let socket, !(socket is any WebSocketSessionConnection) { clearSession() }
                connection = nil
                DiscordLog.makeLogger("gateway.session").trace("Gateway connection generation cleaned up", metadata: ["dk.event": "gateway.connection.cleaned", "dk.resumable": .stringConvertible(sessionID != nil && sequence != nil && resumeURL != nil)])
                if firstOrigin == .failure {
                    if GatewayCloseDisposition.classify(code) == .fatal { throw GatewayFailure.fatalClose(code!) }
                    if GatewayCloseDisposition.classify(code) == .identify { clearSession() }
                    if error is ShardOwnershipFailure || error is JSONValueError { throw error }
                    if let failure = firstControlFailure ?? (error as? GatewayFailure) {
                        switch failure {
                        case .invalidConfiguration, .invalidPayload, .unsupportedEncoding, .eventCapacityExceeded,
                             .startupRefreshRequired, .coordinatorUnavailable, .fatalClose, .staleGeneration: throw failure
                        default: break
                        }
                    }
                }
                if !running {
                    if firstOrigin == .stop && !Task.isCancelled { return }
                    if Task.isCancelled || firstOrigin == .cancellation || error is CancellationError {
                        throw CancellationError()
                    }
                    return
                }
                try Task.checkCancellation()
                if healthySession { retries = 0; retriesUsed = 0 }
                guard retries < configuration.maximumReconnectAttempts else { throw GatewayFailure.retryLimitExceeded }
                if reconnectInterval == nil {
                    reconnectInterval = intervals?.begin(.gatewaySession, stage: .reconnect, parent: sessionContext)
                }
                var cap = configuration.retryBase
                for _ in 0..<retries {
                    if cap >= configuration.retryMaximum / 2 { cap = configuration.retryMaximum; break }
                    cap *= 2
                }
                retries += 1
                retriesUsed = retries
                DiscordLog.makeLogger("gateway.session").warning("Gateway connection retry scheduled", metadata: ["dk.event": "gateway.connection.retry", "dk.attempt": .stringConvertible(retries)])
                try await waitForRetryOrStop(cap * jitter())
            }
        }
    }

    /// Races a candidate dial with run termination and transfers only a still-live winner.
    /// - Parameters:
    ///   - request: Trusted initial or validated Resume upgrade request.
    ///   - active: Generation that may adopt the returned socket after joined cleanup.
    /// - Returns: Transferred live connection, or nil after Stop or terminal ownership loss.
    /// - Throws: Original dial, deadline or cancellation failure after child cleanup.
    private func connectUntilStopped(_ request: HTTPRequest, generation active: UInt64) async throws
        -> (any WebSocketConnection)? {
        let transport = self.transport
        let context = TransportContext(clock: clock, deadline: clock.now.advanced(by: configuration.helloTimeout))
        let (waiterID, stopping) = registerStopWaiter()
        defer { releaseStopWaiter(waiterID) }
        return try await GatewayDialSelection.connect(
            dial: { try await transport.connectWebSocket(request, context: context) },
            stopping: {
                var iterator = stopping.makeAsyncIterator()
                _ = await iterator.next()
            },
            mayAdopt: { await self.isDialGenerationLive(active) }
        )
    }

    /// Checks the selected dial's current ownership after the losing Stop waiter joins.
    /// - Parameter active: Generation captured before connector entry.
    /// - Returns: Whether this shard can still receive the selected socket.
    private func isDialGenerationLive(_ active: UInt64) -> Bool {
        running && generation == active && retiredGeneration != active
    }

    /// Waits for one finite retry deadline or the run's terminal stop signal, joining both racers.
    /// - Parameter delay: Existing capped jittered retry delay.
    /// - Throws: Cancellation or injected-clock failure; Stop itself returns normally.
    private func waitForRetryOrStop(_ delay: Duration) async throws {
        let clock = self.clock
        let (waiterID, stopping) = registerStopWaiter()
        defer { releaseStopWaiter(waiterID) }
        let selected = await withTaskGroup(of: GatewayRetryRaceResult.self) { group in
            group.addTask {
                do { try await clock.sleep(for: delay); return .elapsed }
                catch { return .failed(error) }
            }
            group.addTask {
                var iterator = stopping.makeAsyncIterator()
                _ = await iterator.next()
                return .stopped
            }
            let first = await group.next()!
            group.cancelAll()
            while await group.next() != nil { /* join the losing timer or waiter */ }
            return first
        }
        switch selected {
        case .elapsed, .stopped: try Task.checkCancellation()
        case .failed(let error): throw error
        }
    }

    /// Registers one independent, already-finished stream if run termination won earlier.
    /// - Returns: Local registration ID and a single-iterator stop stream.
    private func registerStopWaiter() -> (UUID, AsyncStream<Void>) {
        let id = UUID()
        let pair = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        if stopLatched { pair.continuation.finish() }
        else { stopWaiters[id] = pair.continuation }
        return (id, pair.stream)
    }

    /// Releases a joined race's own continuation without affecting later registrations.
    /// - Parameter id: Local stop-wait registration to forget after task-group exit.
    private func releaseStopWaiter(_ id: UUID) {
        stopWaiters.removeValue(forKey: id)?.finish()
    }

    /// Ends every live connect/retry waiter and latches future registrations as stopped.
    private func signalRunStop() {
        stopLatched = true
        let waiters = Array(stopWaiters.values)
        stopWaiters.removeAll()
        for waiter in waiters { waiter.finish() }
    }

    /// Reads Hello before supervising independent receive, heartbeat and authentication children.
    /// - Parameters:
    ///   - socket: Current generation's established connection.
    ///   - generation: Fence captured before any suspension.
    /// - Throws: Child/transport failures after cancelling and awaiting all siblings.
    private func supervise(_ socket: any WebSocketConnection, generation active: UInt64) async throws {
        guard let message = try await socket.receive(context: TransportContext(clock: clock,
            deadline: clock.now.advanced(by: configuration.helloTimeout))) else { throw GatewayFailure.disconnected }
        try await fence(active)
        DiscordLog.makeLogger("gateway.protocol").trace("Gateway Hello received for decoding", metadata: ["dk.event": "gateway.hello.received"])
        let hello = try decodeFrame(message, parent: sessionContext)
        guard hello.opcode == 10, case .object(let data) = hello.data,
              case .number(let value) = data["heartbeat_interval"], let milliseconds = Int64(value.rawValue),
              milliseconds > 0, milliseconds <= 3_600_000 else { throw GatewayFailure.invalidPayload }
        let interval = Duration.milliseconds(milliseconds)
        let resume = sessionID != nil && resumeURL != nil && sequence != nil
        _ = try state.apply(.hello(resumable: resume))
        DiscordLog.makeLogger("gateway.session").debug("Gateway Hello accepted", metadata: ["dk.event": "gateway.hello.accepted", "dk.resumable": .stringConvertible(resume), "dk.heartbeat_interval_ms": .stringConvertible(milliseconds)])
        try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask { try await self.receiveLoop(socket, generation: active); return true }
            group.addTask { try await self.heartbeatLoop(interval: interval, generation: active); return true }
            group.addTask {
                do { try await self.authenticate(resuming: resume, generation: active); return false }
                catch { await self.retireFailedChild(generation: active, error: error); throw error }
            }
            defer { group.cancelAll() }
            // Authentication is finite; a stopped control loop cancels its sleeping sibling immediately.
            for try await stopped in group { if stopped { break } }
        }
    }

    /// Receives controls independently of event consumers, projections and user handlers. Captures
    /// monotonic receipt immediately after each transport read, before generation fencing or parsing;
    /// queued interaction dispatches retain an elapsed-time reader so response budgets include raw
    /// queue delay. Public replay constructors cannot manufacture this package-owned observation.
    /// - Parameters:
    ///   - socket: Current generation's sole read owner.
    ///   - generation: Captured fence; every completion is validated before state mutation.
    /// - Throws: Cancellation, protocol/frame/queue capacity, generation/lease ownership, disconnect
    ///   or adapter errors. Known control opcodes execute on this owner without entering handler queues;
    ///   duplicate sequences are discarded, while admitted events retain complete-shard ordering.
    private func receiveLoop(_ socket: any WebSocketConnection, generation active: UInt64) async throws {
        do {
            while running {
                guard let message = try await socket.receive(context: TransportContext(clock: clock)) else {
                    throw GatewayFailure.disconnected
                }
                let receivedAt = clock.now
                let readyAtReceipt = isReadyGeneration(active)
                let receipt = intervals?.begin(.gatewayFrame, stage: .socketReceipt, parent: sessionContext)
                do {
                    try await processFrame(message, receivedAt: receivedAt, readyAtReceipt: readyAtReceipt,
                                           generation: active, parent: receipt?.context)
                    receipt?.end()
                } catch {
                    receipt?.end(Self.intervalOutcome(error))
                    throw error
                }
            }
        } catch {
            retireFailedChild(generation: active, error: error)
            throw error
        }
    }

    /// Processes one received frame; duplicate sequences still complete their parse/receipt observations.
    private func processFrame(_ message: WebSocketMessage, receivedAt: C.Instant, readyAtReceipt: Bool,
                              generation active: UInt64,
                              parent: DiscordIntervalContext?) async throws {
        try await fence(active)
        DiscordLog.makeLogger("gateway.protocol").trace("Gateway frame received for decoding", metadata: ["dk.event": "gateway.frame.received"])
        let envelope = try decodeFrame(message, parent: parent)
        DiscordLog.makeLogger("gateway.protocol").trace("Gateway frame decoded", metadata: ["dk.event": "gateway.frame.decoded", "dk.opcode": .stringConvertible(envelope.opcode), "dk.bytes": .stringConvertible(envelope.byteCount)])
        switch envelope.opcode {
        case 0:
            guard let next = envelope.sequence, let name = envelope.name else { throw GatewayFailure.invalidPayload }
            if let sequence, next <= sequence {
                DiscordLog.makeLogger("gateway.protocol").trace("Gateway duplicate or stale dispatch discarded", metadata: ["dk.event": "gateway.dispatch.duplicate"])
                return
            }
            if name == "READY" {
                guard case .object(let data) = envelope.data,
                      case .string(let session) = data["session_id"], !session.isEmpty,
                      case .string(let url) = data["resume_gateway_url"] else { throw GatewayFailure.invalidPayload }
                let validated = try gatewayURL(url)
                _ = try state.apply(.ready)
                DiscordLog.makeLogger("gateway.session").notice("Gateway session ready", metadata: ["dk.event": "gateway.session.ready"])
                sessionID = session; resumeURL = validated
            } else if name == "RESUMED" {
                _ = try state.apply(.ready)
                DiscordLog.makeLogger("gateway.session").notice("Gateway session resumed", metadata: ["dk.event": "gateway.session.resumed"])
            }
            if name == "READY" || name == "RESUMED" {
                awaitingReadySince = nil
                recoveryHealth?.ready(at: clock.now)
                reconnectInterval?.end(); reconnectInterval = nil
            }
            sequence = next
            try append(envelope, receivedAt: receivedAt, readyAtReceipt: readyAtReceipt, parent: parent)
            requests.ingest(GatewayEvent(shard: identity, envelope: envelope, socketGeneration: active))
            if name == "RATE_LIMITED" { try await recordRateLimit(envelope.data, generation: active) }
        case 1: try await sendHeartbeat(generation: active, scheduled: false)
        case 7:
            DiscordLog.makeLogger("gateway.session").notice("Gateway server requested reconnect", metadata: ["dk.event": "gateway.reconnect.requested"])
            throw GatewayFailure.reconnectRequested
        case 9:
            guard case .bool(let resumable) = envelope.data else { throw GatewayFailure.invalidPayload }
            DiscordLog.makeLogger("gateway.session").notice("Gateway session invalidated by server", metadata: ["dk.event": "gateway.session.invalidated", "dk.resumable": .stringConvertible(resumable)])
            if !resumable { clearSession() }
            throw GatewayFailure.reconnectRequested
        case 11:
            recoveryHealth?.acknowledgeHeartbeat()
            heartbeatPending = false
            pendingHeartbeatSince = nil
            lastHeartbeatACKAt = clock.now
            heartbeatInterval?.end(); heartbeatInterval = nil
            DiscordLog.makeLogger("gateway.heartbeat").trace("Gateway heartbeat acknowledged", metadata: ["dk.event": "gateway.heartbeat.acknowledged"])
        case 10: throw GatewayFailure.invalidPayload
        default: try append(envelope, receivedAt: receivedAt, readyAtReceipt: readyAtReceipt, parent: parent)
        }
    }

    /// Parses one supported JSON frame at its actual synchronous owner boundary.
    private func decodeFrame(_ message: WebSocketMessage, parent: DiscordIntervalContext?) throws -> GatewayEnvelope {
        let interval = intervals?.begin(.gatewayFrame, stage: .decode, parent: parent)
        do {
            let envelope = try GatewayEnvelope(message, maximumBytes: configuration.maximumFrameBytes)
            interval?.end()
            return envelope
        } catch { interval?.end(.failed); throw error }
    }

    /// Schedules jittered first and fixed subsequent heartbeats independently of ingestion/handlers.
    /// - Parameters:
    ///   - interval: Validated server interval, strictly positive and at most one hour.
    ///   - generation: Socket fence protecting all timer completions.
    /// - Throws: Missing ACK before the next scheduled beat, cancellation or send/ownership failures.
    private func heartbeatLoop(interval: Duration, generation active: UInt64) async throws {
        do {
            var deadline = clock.now.advanced(by: interval * jitter())
            while running {
                DiscordLog.makeLogger("gateway.heartbeat").trace("Gateway heartbeat waiting for schedule", metadata: ["dk.event": "gateway.heartbeat.wait"])
                try await clock.sleep(until: deadline, tolerance: nil)
                try await sendHeartbeat(generation: active, scheduled: true)
                deadline = clock.now.advanced(by: interval)
            }
        } catch {
            retireFailedChild(generation: active, error: error)
            throw error
        }
    }

    /// Sends a heartbeat immediately; requested beats do not reset the periodic schedule.
    /// - Parameters:
    ///   - generation: Socket generation to validate before and after sends.
    ///   - scheduled: Whether to monitor the prior scheduled beat; requested beats do not
    ///     create a premature ACK deadline when they arrive just before a periodic timer.
    /// - Throws: `missedHeartbeatACK`, cancellation, authority loss or adapter write errors.
    private func sendHeartbeat(generation active: UInt64, scheduled: Bool) async throws {
        try await fence(active)
        if scheduled {
            if heartbeatPending {
                DiscordLog.makeLogger("gateway.heartbeat").warning("Gateway heartbeat acknowledgement missing; connection recovery required", metadata: ["dk.event": "gateway.heartbeat.missed"])
                heartbeatInterval?.end(.failed); heartbeatInterval = nil
                throw GatewayFailure.missedHeartbeatACK
            }
            heartbeatPending = true
        }
        DiscordLog.makeLogger("gateway.heartbeat").trace("Gateway heartbeat sending", metadata: ["dk.event": "gateway.heartbeat.send", "dk.scheduled": .stringConvertible(scheduled)])
        recoveryHealth?.beginHeartbeat(scheduled: scheduled)
        try await send(opcode: 1, data: sequence.map(gatewayNumber) ?? .null, generation: active, observeHeartbeat: scheduled)
        recoveryHealth?.completeHeartbeat(scheduled: scheduled)
    }

    /// Withdraws one current generation before any peer query, physical close or child join.
    /// Its first terminal instant freezes recovery credit and disconnects registrations with
    /// their bounded partial evidence. A later Stop can drain the same generation without
    /// starting another close. The stored close task is joined by the owning run or Stop.
    /// - Parameters:
    ///   - active: Socket generation receiving the terminal signal.
    ///   - instant: Injected monotonic instant of that signal, excluding cleanup time.
    ///   - draining: True for explicit Stop or run cancellation; false for recovery.
    ///   - terminal: True when lost ownership or cancellation prevents replacement.
    ///   - cancelled: True only for a first cancellation signal, distinct from explicit Stop.
    private func retire(generation active: UInt64, at instant: C.Instant,
                        draining: Bool = false, terminal: Bool = false, cancelled: Bool = false) {
        guard generation == active else { return }
        if retiredGeneration != active {
            retiredGeneration = active
            retirementOrigin = draining ? .stop : cancelled ? .cancellation : .failure
            awaitingReadySince = nil
            recoveryHealth?.end(at: instant)
            requests.reset()
            wakeRenewalWaiters()
            heartbeatPending = false
            pendingHeartbeatSince = nil
            heartbeatInterval?.end(draining ? .cancelled : .failed)
            heartbeatInterval = nil
            if let socket = connection {
                closeGeneration = active
                closeStartedAt = instant
                closeJoinedAt = nil
                closingConnection = Task {
                    if draining { await socket.close() }
                    else if let session = socket as? any WebSocketSessionConnection {
                        await session.closeForReconnect()
                    } else { await socket.close() }
                }
            }
            if !draining, state.phase != .draining, state.phase != .stopped {
                _ = try? state.apply(.reconnect)
            }
        }
        if draining || terminal {
            running = false
            renewal?.task.cancel()
            wakeRenewalWaiters()
            eventSignal.continuation.finish()
            signalRunStop()
            if draining, state.phase != .stopped, state.phase != .draining { _ = try? state.apply(.drain) }
        }
    }

    /// Preserves the first typed control failure before closing the socket can wake its siblings.
    /// An independent cancellation stops the run only if it emitted the first signal.
    /// - Parameters:
    ///   - active: Generation owned by the failing control child.
    ///   - error: Original failure. Arbitrary dependency errors are not retained.
    private func retireFailedChild(generation active: UInt64, error: any Error) {
        let first = generation == active && retiredGeneration != active
        let cancelling = first && (Task.isCancelled || error is CancellationError)
        if first && !cancelling { firstControlFailure = error as? GatewayFailure }
        retire(generation: active, at: clock.now, terminal: cancelling, cancelled: cancelling)
    }

    /// Obtains shared Identify allowance, or resumes without consuming startup quota.
    /// - Parameters:
    ///   - resuming: Whether Hello found a complete retained session.
    ///   - generation: Captured socket fence; waiting does not block receive/heartbeat.
    /// - Throws: Coordinator, cancellation, lost authority, payload size or adapter write errors.
    private func authenticate(resuming: Bool, generation active: UInt64) async throws {
        DiscordLog.makeLogger("gateway.authentication").trace("Gateway authentication selected", metadata: ["dk.event": "gateway.authentication.selected", "dk.resuming": .stringConvertible(resuming)])
        if resuming, let sessionID, let sequence {
            let payload = token.withUnsafeValue { token in JSONValue.object([
                "token": .string(token), "session_id": .string(sessionID), "seq": gatewayNumber(sequence)]) }
            try await send(opcode: 6, data: payload, generation: active)
            DiscordLog.makeLogger("gateway.authentication").debug("Gateway Resume submitted", metadata: ["dk.event": "gateway.resume.submitted"])
            return
        }
        while true {
            try await fence(active)
            let admission: GatewayStartAdmission
            DiscordLog.makeLogger("gateway.authentication").trace("Gateway Identify requesting startup admission", metadata: ["dk.event": "gateway.identify.admission"])
            do { admission = try await startup.reserveIdentify(for: identity) }
            catch { throw safeGatewayFailure(error) }
            try await fence(active)
            switch admission {
            case .admitted:
                let payload = try identifyConfiguration.payload(token: token, intents: intents, shard: identity)
                try await send(opcode: 2, data: payload, generation: active)
                DiscordLog.makeLogger("gateway.authentication").debug("Gateway Identify submitted", metadata: ["dk.event": "gateway.identify.submitted"])
                return
            case .wait(let duration):
                DiscordLog.makeLogger("gateway.authentication").trace("Gateway Identify waiting for startup allowance", metadata: ["dk.event": "gateway.identify.wait"])
                guard duration > .zero else { throw GatewayFailure.invalidConfiguration }
                try await clock.sleep(for: duration)
            }
        }
    }

    /// Sends one bounded control payload through the adapter's serialized write lane.
    /// - Parameters:
    ///   - opcode: Implemented lifecycle or typed application opcode.
    ///   - data: Exact JSON payload, possibly containing the token; never logged.
    ///   - generation: Socket fence rechecked around every suspension.
    ///   - observeHeartbeat: Starts a scheduled heartbeat ACK interval only after confirmed adapter write.
    ///   - requestID: Optional reserved correlation operation to commit after the final
    ///     readiness, cancellation and rolling-cap checks without another suspension.
    ///   - uncorrelated: Whether to retire a raw request's keys before the adapter can suspend.
    /// - Throws: Authority, cancellation, 4096-byte outbound limit or adapter/deadline failures.
    private func send(opcode: Int, data: JSONValue, generation active: UInt64,
                      observeHeartbeat: Bool = false, requestID: UUID? = nil,
                      uncorrelated: Bool = false) async throws {
        try await fence(active)
        guard let socket = connection else { throw GatewayFailure.disconnected }
        let bytes = try JSONValue.object(["op": gatewayNumber(opcode), "d": data])
            .serialized(limits: JSONLimits(maximumBytes: 4_096))
        DiscordLog.makeLogger("gateway.protocol").trace("Gateway outbound frame encoded", metadata: ["dk.event": "gateway.frame.encoded", "dk.opcode": .stringConvertible(opcode), "dk.bytes": .stringConvertible(bytes.count)])
        let now = clock.now
        sentAt.removeAll { $0.duration(to: now) >= .seconds(60) }
        let control = opcode == 1 || opcode == 2 || opcode == 6
        let limit = control ? 120 : 110
        guard sentAt.count < limit else {
            let retry = sentAt.first.map { now.duration(to: $0.advanced(by: .seconds(60))) } ?? .seconds(60)
            throw GatewayFailure.commandRateLimited(retryAfter: retry)
        }
        if !control { guard isReadyGeneration(active) else { throw GatewayFailure.notReady } }
        try Task.checkCancellation()
        if let requestID { try requests.markSubmitted(requestID, uncorrelated: uncorrelated) }
        sentAt.append(now)
        try await socket.send(.text(String(decoding: bytes, as: UTF8.self)), context:
            TransportContext(clock: clock, deadline: clock.now.advanced(by: configuration.writeTimeout)))
        // The adapter-confirmed authentication write starts observation only if its
        // generation still waits. READY/RESUMED may have arrived during the await.
        if (opcode == 2 && state.phase == .identifying) || (opcode == 6 && state.phase == .resuming) {
            if running, generation == active, retiredGeneration != active, awaitingReadySince == nil {
                awaitingReadySince = clock.now
            }
        }
        // Start only at adapter-confirmed write completion. An ACK already received before
        // confirmation has no honest measurable confirmation-to-ACK interval.
        if observeHeartbeat, running, generation == active, retiredGeneration != active {
            let confirmedAt = clock.now
            lastScheduledHeartbeatAt = confirmedAt
            if heartbeatPending {
                pendingHeartbeatSince = confirmedAt
                heartbeatInterval = intervals?.begin(.gatewaySession, stage: .heartbeatACK, parent: sessionContext)
            }
        }
        try await fence(active)
        DiscordLog.makeLogger("gateway.protocol").trace("Gateway outbound frame submitted", metadata: ["dk.event": "gateway.frame.sent", "dk.opcode": .stringConvertible(opcode), "dk.bytes": .stringConvertible(bytes.count)])
    }

    /// Fails closed before sends and before accepting any asynchronous completion.
    /// A matching in-progress renewal is shared by all waiters; no old ticket is
    /// accepted after its replacement has committed but not yet returned.
    /// - Parameter generation: Captured socket generation; replacement work is always rejected.
    /// - Throws: Cancellation, stale generation, expired/replaced lease or coordinator failure.
    private func fence(_ active: UInt64) async throws {
        while true {
            try Task.checkCancellation()
            guard running, generation == active, retiredGeneration != active,
                  let ticket = lease else { throw GatewayFailure.staleGeneration }
            if let renewal, matches(renewal, ticket: ticket) {
                try await waitForRenewal(renewal)
                continue
            }
            validatingLeases[ticket.generation, default: 0] += 1
            defer { finishValidation(of: ticket) }
            let validation = intervals?.begin(.gatewaySession, stage: .leaseValidation, parent: sessionContext)
            do {
                try await leases.validate(ticket)
                validation?.end()
            }
            catch {
                validation?.end(error is CancellationError ? .cancelled : .failed)
                guard running, generation == active, retiredGeneration != active else {
                    throw GatewayFailure.staleGeneration
                }
                if error as? ShardOwnershipFailure == .staleLease {
                    if let renewal, matches(renewal, ticket: ticket) {
                        try await waitForRenewal(renewal)
                        continue
                    }
                    if wasReplaced(ticket) { continue }
                }
                let failure = safeGatewayFailure(error)
                if !(failure is CancellationError && Task.isCancelled) {
                    terminalOwnershipFailure = failure
                    retire(generation: active, at: clock.now, terminal: true)
                }
                throw failure
            }
            guard running, generation == active, retiredGeneration != active else { throw GatewayFailure.staleGeneration }
            if let renewal, matches(renewal, ticket: ticket) {
                try await waitForRenewal(renewal)
                continue
            }
            if lease?.generation == ticket.generation {
                guard clock.now < ticket.expiresAt else {
                    terminalOwnershipFailure = ShardOwnershipFailure.staleLease
                    retire(generation: active, at: clock.now, terminal: true)
                    throw ShardOwnershipFailure.staleLease
                }
                return
            }
            guard wasReplaced(ticket) else {
                terminalOwnershipFailure = ShardOwnershipFailure.staleLease
                retire(generation: active, at: clock.now, terminal: true)
                throw ShardOwnershipFailure.staleLease
            }
        }
    }

    /// Suspends one fence until the owner publishes N+1 or retirement withdraws authority.
    /// Caller cancellation removes only this waiter and never cancels the run's renewal.
    /// - Parameter pending: Matching in-progress renewal observed by the caller.
    /// - Throws: Cancellation of this caller; a normal wake rechecks the current owner.
    private func waitForRenewal(_ pending: LeaseRenewal) async throws {
        let id = UUID()
        let pair = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        renewalWaiters[id] = pair.continuation
        defer { renewalWaiters.removeValue(forKey: id)?.finish() }
        if !running || renewal.map({ !matches($0, ticket: pending.old) }) ?? true {
            pair.continuation.finish()
        }
        var iterator = pair.stream.makeAsyncIterator()
        _ = await iterator.next()
        try Task.checkCancellation()
    }

    /// Wakes every local fence after publication or terminal retirement.
    private func wakeRenewalWaiters() {
        let waiters = Array(renewalWaiters.values)
        renewalWaiters.removeAll()
        for waiter in waiters { waiter.finish() }
    }

    /// Removes a settled predecessor receipt after its final old validation returns.
    /// - Parameter ticket: Exact old ticket whose external validation has completed.
    private func finishValidation(of ticket: ShardLease<C>) {
        let count = validatingLeases[ticket.generation, default: 0]
        if count <= 1 {
            validatingLeases.removeValue(forKey: ticket.generation)
            settledRenewals.removeValue(forKey: ticket.generation)
        } else { validatingLeases[ticket.generation] = count - 1 }
    }

    /// Requires this run's exact old ticket and a known newer local replacement.
    /// - Parameter ticket: Suspended validation's original ticket.
    /// - Returns: Whether its own completed renewal authorizes rechecking the current ticket.
    private func wasReplaced(_ ticket: ShardLease<C>) -> Bool {
        guard let receipt = settledRenewals[ticket.generation], receipt.run == leaseRun,
              sameOwner(receipt.old, as: ticket), receipt.old.generation == ticket.generation,
              receipt.old.expiresAt == ticket.expiresAt,
              let current = lease, sameOwner(current, as: ticket),
              current.generation >= receipt.replacementGeneration else { return false }
        return true
    }

    /// Checks whether a shared renewal belongs to this run and the observed old ticket.
    /// - Parameters:
    ///   - renewal: In-progress result visible to all local authority fences.
    ///   - ticket: Ticket captured before an external validation suspended.
    /// - Returns: True only for this run's exact old owner, shard, generation and expiry.
    private func matches(_ renewal: LeaseRenewal, ticket: ShardLease<C>) -> Bool {
        renewal.run == leaseRun && sameOwner(renewal.old, as: ticket)
            && renewal.old.generation == ticket.generation && renewal.old.expiresAt == ticket.expiresAt
    }

    /// Compares the nonsecret ownership key without assuming any generation remains valid.
    /// - Parameters:
    ///   - lhs: Current or replacement ticket.
    ///   - rhs: Ticket originally issued to this run.
    /// - Returns: Whether both tickets belong to this shard and worker.
    private func sameOwner(_ lhs: ShardLease<C>, as rhs: ShardLease<C>) -> Bool {
        lhs.shard == rhs.shard && lhs.owner == rhs.owner && lhs.owner == owner
    }

    /// Joins one renewal and installs a committed ticket even when work can no longer be admitted.
    /// The first settler owns publication; later waiters observe its result or retired state.
    /// - Parameter pending: Run-owned result indexed by its old ticket.
    /// - Returns: Original bounded authority failure, or nil for a validated live replacement.
    private func settle(_ pending: LeaseRenewal) async -> (any Error)? {
        renewalJoiners += 1
        let result = await pending.task.value
        renewalJoiners -= 1
        guard let current = renewal, matches(current, ticket: pending.old) else {
            return terminalOwnershipFailure
        }
        if let ticket = result.ticket { lease = ticket }
        if result.uncertainCommit {
            uncertainRenewalFailure = safeGatewayFailure(result.failure ?? ShardOwnershipFailure.coordinatorUnavailable)
        }
        renewal = nil
        wakeRenewalWaiters()
        let expiryFailure: (any Error)? = clock.now >= pending.old.expiresAt
            || (result.ticket?.expiresAt ?? pending.old.expiresAt) <= clock.now
            ? ShardOwnershipFailure.staleLease : nil
        if let error = result.failure ?? expiryFailure {
            let failure = safeGatewayFailure(error)
            if !(failure is CancellationError && !running) {
                terminalOwnershipFailure = failure
                retire(generation: generation, at: clock.now, terminal: true,
                       cancelled: failure is CancellationError)
            }
            return failure
        }
        if let ticket = result.ticket, validatingLeases[pending.old.generation, default: 0] > 0 {
            settledRenewals[pending.old.generation] = SettledRenewal(
                run: pending.run, old: pending.old, replacementGeneration: ticket.generation)
        }
        DiscordLog.makeLogger("gateway.ownership").trace("Gateway ownership renewed", metadata: ["dk.event": "gateway.lease.renewed"])
        return nil
    }

    /// Withdraws readiness at inclusive old-ticket expiry before a held store return joins.
    /// A stale timer from a settled renewal or an already stopped run cannot retire a successor.
    /// - Parameters:
    ///   - run: Identity of the one run that started this renewal.
    ///   - old: Exact authority ticket whose expiry was reached.
    private func renewalExpired(run: UUID, old: ShardLease<C>) {
        guard running, retiredGeneration != generation, let current = renewal,
              current.run == run, matches(current, ticket: old),
              clock.now >= old.expiresAt else { return }
        terminalOwnershipFailure = ShardOwnershipFailure.staleLease
        retire(generation: generation, at: clock.now, terminal: true)
    }

    /// Starts one run-owned renewal before suspension, racing old expiry without
    /// discarding a ticket returned after timeout or cancellation.
    /// - Parameter ticket: Current live ticket that will become stale on replacement.
    /// - Returns: Shared operation keyed to this run and the exact old ticket.
    private func startRenewal(_ ticket: ShardLease<C>) -> LeaseRenewal {
        let leases = self.leases, clock = self.clock, lifetime = configuration.leaseLifetime
        let run = leaseRun
        let task = Task<LeaseRenewalResult, Never> { [weak self] in
            await withTaskGroup(of: LeaseRenewalEvent.self) { group in
                group.addTask {
                    do {
                        let next = try await leases.renew(ticket, lifetime: lifetime)
                        // A malformed replacement is never released on somebody else's behalf.
                        guard next.shard == ticket.shard, next.owner == ticket.owner,
                              next.generation > ticket.generation else {
                            return .completed(.init(ticket: nil, failure: ShardOwnershipFailure.staleLease,
                                                    uncertainCommit: true))
                        }
                        guard next.expiresAt > clock.now else {
                            return .completed(.init(ticket: next, failure: ShardOwnershipFailure.staleLease,
                                                    uncertainCommit: false))
                        }
                        do {
                            try await leases.validate(next)
                            return .completed(.init(ticket: next, failure: nil, uncertainCommit: false))
                        } catch { return .completed(.init(ticket: next, failure: error, uncertainCommit: false)) }
                    } catch {
                        // No ticket was returned; only a closed local refusal proves the store
                        // did not commit. An outage or unknown error may conceal remote authority.
                        let knownUncommitted = error is CancellationError
                            || (error as? ShardOwnershipFailure).map {
                                $0 == .staleLease || $0 == .invalidLimit || $0 == .generationExhausted
                            } == true
                        return .completed(.init(ticket: nil, failure: error,
                                                uncertainCommit: !knownUncommitted))
                    }
                }
                group.addTask { [weak self] in
                    do {
                        try await clock.sleep(until: ticket.expiresAt, tolerance: nil)
                        await self?.renewalExpired(run: run, old: ticket)
                        return .expired
                    } catch { return .timerCancelled }
                }
                var completed: LeaseRenewalResult?
                var expired = false
                for await event in group {
                    switch event {
                    case .completed(let result): completed = result
                    case .expired: expired = true
                    case .timerCancelled: break
                    }
                    if completed != nil || expired { group.cancelAll() }
                }
                if expired {
                    return .init(ticket: completed?.ticket, failure: ShardOwnershipFailure.staleLease,
                                 uncertainCommit: completed?.uncertainCommit ?? false)
                }
                if Task.isCancelled {
                    return .init(ticket: completed?.ticket, failure: CancellationError(),
                                 uncertainCommit: completed?.uncertainCommit ?? false)
                }
                return completed ?? .init(ticket: nil, failure: CancellationError(), uncertainCommit: false)
            }
        }
        let pending = LeaseRenewal(run: leaseRun, old: ticket, task: task)
        renewal = pending
        return pending
    }

    /// Renews at the earlier configured or actual issued half-life; failures retire
    /// the session before the old ticket's expiry can admit more work.
    /// - Throws: Cancellation or lease-store errors; the public run boundary preserves known
    ///   closed errors and sanitizes arbitrary dependency failures to coordinator unavailability.
    private func ownershipLoop() async throws {
        do {
            while running {
                guard let ticket = lease else { return }
                let remaining = clock.now.duration(to: ticket.expiresAt)
                guard remaining > .zero else { throw ShardOwnershipFailure.staleLease }
                let delay = min(configuration.leaseLifetime / 2, remaining / 2)
                guard delay > .zero else { throw ShardOwnershipFailure.staleLease }
                try await clock.sleep(for: delay)
                try Task.checkCancellation()
                guard running else { return }
                guard let current = lease, current.generation == ticket.generation,
                      sameOwner(current, as: ticket), current.expiresAt == ticket.expiresAt else { continue }
                guard clock.now < ticket.expiresAt else { throw ShardOwnershipFailure.staleLease }
                let pending = startRenewal(ticket)
                let failure = await withTaskCancellationHandler {
                    await settle(pending)
                } onCancel: { pending.task.cancel() }
                if let failure { throw failure }
            }
        } catch {
            if error is CancellationError, !running, retirementOrigin == .stop { return }
            if !(error is CancellationError && Task.isCancelled) {
                terminalOwnershipFailure = safeGatewayFailure(error)
            }
            retire(generation: generation, at: clock.now, terminal: true,
                   cancelled: retiredGeneration != generation && (Task.isCancelled || error is CancellationError))
            throw error
        }
    }

    /// Appends one frame only after both queue bounds pass, preserving per-shard order.
    /// - Parameters:
    ///   - envelope: Validated event or unknown opcode; controls are not queued.
    ///   - receivedAt: Exact monotonic socket receipt instant, before fencing and envelope parsing.
    ///   - readyAtReceipt: Socket readiness captured before the lease check can suspend.
    ///   - parent: Optional frame-processing context for this independently retained raw queue entry.
    /// - Throws: `eventCapacityExceeded` atomically before exceeding either bound.
    private func append(_ envelope: GatewayEnvelope, receivedAt: C.Instant,
                        readyAtReceipt: Bool, parent: DiscordIntervalContext?) throws {
        guard events.count < configuration.maximumBufferedEvents,
              envelope.byteCount <= configuration.maximumBufferedBytes - bufferedBytes else {
            DiscordLog.makeLogger("gateway.events").error("Gateway raw event queue exhausted", metadata: [
                "dk.event": "gateway.events.overflow", "dk.stage": "raw_queue",
                "dk.queued": .stringConvertible(events.count), "dk.bytes": .stringConvertible(bufferedBytes)])
            throw GatewayFailure.eventCapacityExceeded
        }
        let clock = self.clock
        let ingestionAge: @Sendable () -> Duration = { receivedAt.duration(to: clock.now) }
        let receiptAge: (@Sendable () -> Duration)?
        if envelope.opcode == 0, envelope.name == "INTERACTION_CREATE" {
            receiptAge = ingestionAge
        } else { receiptAge = nil }
        let readiness: Bool? = envelope.opcode == 0 && envelope.name == "INTERACTION_CREATE" ? readyAtReceipt : nil
        let event = GatewayEvent(shard: identity, envelope: envelope, socketGeneration: generation,
                                 receiptAge: receiptAge, ingestionAge: ingestionAge, readyAtReceipt: readiness)
        events.append(QueuedEvent(event: event,
            interval: intervals?.begin(.gatewayFrame, stage: .ingestionQueue, parent: parent)))
        bufferedBytes += envelope.byteCount
        eventSignal.continuation.yield(())
        DiscordLog.makeLogger("gateway.events").trace("Gateway dispatch queued", metadata: ["dk.event": "gateway.events.queued", "dk.queued": .stringConvertible(events.count), "dk.bytes": .stringConvertible(bufferedBytes)])
    }

    /// Discards invalid or unsupported resumable state without changing queued event history.
    private func clearSession() {
        sessionID = nil; resumeURL = nil; sequence = nil
        DiscordLog.makeLogger("gateway.session").trace("Gateway resumable session state cleared", metadata: ["dk.event": "gateway.session.cleared"])
    }

    /// Produces a bounded jitter fraction, tolerating faulty injected random sources.
    /// - Returns: Finite value in 0...1, with 0.5 substituted for NaN/infinity.
    private func jitter() -> Double {
        let value = random()
        return value.isFinite ? min(1, max(0, value)) : 0.5
    }

    /// Completes stop/error cleanup after all structured children have exited.
    /// Socket ownership is cleared before suspension; a pending renewal joins before
    /// the latest committed same-owner ticket is released once.
    /// - Parameter interruptedOutcome: Actual terminal run failure for unfinished reconnect work;
    ///   controlled stop without a run failure supplies cancellation for that interrupted interval.
    /// - Throws: Known closed release failure, or fixed coordinator unavailability for unknown
    ///   errors, after local cleanup; callers must wait for lease
    ///   expiry or repair coordination before assuming handoff authority became available.
    ///   A failed renewal with unknown remote commit remains a failed release even when
    ///   the old ticket's release returned normally.
    private func finish(interruptedOutcome: DiscordIntervalOutcome) async throws {
        DiscordLog.makeLogger("gateway.session").trace("Gateway shard cleanup started", metadata: ["dk.event": "gateway.cleanup.started", "dk.queued": .stringConvertible(events.count), "dk.pending_requests": .stringConvertible(requests.pending.count)])
        running = false
        eventSignal.continuation.finish()
        requests.reset()
        let socket = connection; connection = nil
        if let closingConnection {
            await closingConnection.value
            recordCloseJoin()
        }
        else if let socket {
            closeGeneration = generation
            closeStartedAt = clock.now
            closeJoinedAt = nil
            await socket.close()
            recordCloseJoin()
        }
        closingConnection = nil
        // An externally committed replacement can return after Stop or expiry.
        // Join the run-owned operation before choosing the one ticket to release.
        if let renewal {
            renewal.task.cancel()
            _ = await settle(renewal)
        }
        var releaseFailure: (any Error)?
        if let ticket = lease {
            lease = nil
            do { try await leases.release(ticket) } catch { releaseFailure = safeGatewayFailure(error) }
        }
        if let uncertainRenewalFailure, releaseFailure == nil {
            // A successful old-ticket release does not prove a hidden N+1 commit was removed.
            releaseFailure = uncertainRenewalFailure
        }
        wakeRenewalWaiters()
        settledRenewals.removeAll()
        validatingLeases.removeAll()
        for entry in events { entry.interval?.end(.cancelled) }
        heartbeatInterval?.end(.cancelled); heartbeatInterval = nil
        reconnectInterval?.end(interruptedOutcome); reconnectInterval = nil
        events.removeAll(); bufferedBytes = 0; heartbeatPending = false; recoveryHealth = nil
        pendingHeartbeatSince = nil
        awaitingReadySince = nil; clearSession()
        terminalOwnershipFailure = nil
        if state.phase == .draining { _ = try? state.apply(.closed) }
        else if state.phase != .stopped { _ = try? state.apply(.fatal) }
        DiscordLog.makeLogger("gateway.session").trace("Gateway local shard cleanup completed", metadata: ["dk.event": "gateway.cleanup.completed", "dk.queued": .stringConvertible(events.count), "dk.bytes": .stringConvertible(bufferedBytes), "dk.release_failed": .stringConvertible(releaseFailure != nil)])
        if let releaseFailure {
            DiscordLog.makeLogger("gateway.session").error("Gateway ownership release failed", metadata: ["dk.event": "gateway.lease.release_failed"])
            if RuntimeCleanupFailureScope.capturesFailures, !(releaseFailure is CancellationError) {
                throw RuntimeCleanupFailure(original: releaseFailure)
            }
            throw releaseFailure
        }
    }
    /// Classifies actual lifecycle failures without exposing dependency error text.
    private static func intervalOutcome(_ error: any Error) -> DiscordIntervalOutcome {
        error is CancellationError ? .cancelled : .failed
    }
}

/// Runs a finite fixed-topology shard subset as structured sibling tasks.
public struct GatewayBot<C: Clock, Leases: ShardLeaseStore>: Sendable where C.Duration == Duration, Leases.LeaseClock == C {
    public let shards: [GatewayShard<C, Leases>]

    /// Validates aggregate session bounds and one consistent topology before launch.
    /// - Parameters:
    ///   - shards: Unique actors sharing bot/count/generation; an empty subset is permitted.
    ///   - maximumShards: Positive local active-session limit, default 256.
    /// - Throws: `invalidConfiguration` for duplicates, mixed topology or exceeded capacity.
    public init(shards: [GatewayShard<C, Leases>], maximumShards: Int = 256) throws {
        guard maximumShards > 0, shards.count <= maximumShards else { throw GatewayFailure.invalidConfiguration }
        let identities = shards.map(\.identity)
        guard Set(identities).count == identities.count else { throw GatewayFailure.invalidConfiguration }
        if let first = identities.first {
            guard identities.allSatisfy({ $0.botID == first.botID && $0.count == first.count
                && $0.topologyGeneration == first.topologyGeneration }) else { throw GatewayFailure.invalidConfiguration }
        }
        self.shards = shards
    }

    /// Supervises all selected shards; one failure cancels and awaits every sibling's cleanup.
    /// - Throws: First observed noncancellation shard failure, or cancellation after owned resources
    ///   are released. All child results are drained so a cancellation cannot hide a later lease-release
    ///   failure and incorrectly certify a completed handoff.
    public func run() async throws {
        try Task.checkCancellation()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for shard in shards { group.addTask { try await shard.run() } }
            defer { group.cancelAll() }
            do { for try await _ in group {} }
            catch {
                var terminal = error
                group.cancelAll()
                while !group.isEmpty {
                    do { _ = try await group.next() }
                    catch { if terminal is CancellationError { terminal = error } }
                }
                throw terminal
            }
        }
    }

    /// Requests concurrent drain for the finite subset; await `run` for completed ownership release.
    public func stop() async {
        await withTaskGroup(of: Void.self) { group in
            for shard in shards { group.addTask { await shard.stop() } }
        }
    }
}
