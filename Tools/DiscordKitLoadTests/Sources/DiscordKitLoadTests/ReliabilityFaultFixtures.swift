// File: Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/ReliabilityFaultFixtures.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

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

/// Drives one fixed, offline fault and a separate eligible recovery command.
/// Every returned count comes from the real route, REST peer, and joined owners.
struct ReliabilityFaultFixtures: Sendable {
    /// Runs exactly one fixed row; any missed boundary fails instead of fabricating a pass.
    /// - Parameters:
    ///   - id: Fixed fault to inject into a real one-shard bot composition.
    ///   - seed: Reproducible schedule identity; this two-command slice has no random choices.
    /// - Returns: Reconciled receipt and terminal counts after every owner joins.
    /// - Throws: Failed boundary, missing recovery, or retained owner.
    func run(_ id: ReliabilityFaultID, seed: UInt64) async throws -> ReliabilityFaultReport {
        _ = seed
        return try await runRouteFault(id)
    }

    /// Composes a real client, shard, lease, trusted router, responder and typed REST peer.
    /// - Parameter id: One route or HTTP fault followed by a distinct recovery command.
    /// - Returns: Actual route receipts and terminal outcomes after joined shutdown.
    /// - Throws: A missing scripted boundary, duplicate peer send, or retained owner.
    private func runRouteFault(_ id: ReliabilityFaultID) async throws -> ReliabilityFaultReport {
        let clock = ReliabilityClock()
        let peer = FaultHTTPPeer(id: id)
        let socket = FaultSocket(autoACK: id != .missedACK)
        let replacement: FaultSocket? = id == .missedACK || id == .reconnect
            ? FaultSocket() : nil
        let transport = FaultSocketTransport(first: socket, second: replacement)
        let hold = FaultHold()
        let progress = FaultProgress()
        let ordinary = RateLimitCoordinator(clock: clock)
        let initial = RateLimitCoordinator(clock: clock)
        let token = try BotToken("reliability-fault-local")
        let rest = RESTClient(credential: .bot(token), identity: .init(), transport: peer,
            coordinator: ordinary, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { interaction in
                RESTClient(credential: .interaction(interaction.token), identity: .init(),
                    transport: peer, coordinator: initial, clock: clock,
                    retryPolicy: .init(maximumAttempts: 1))
            }, continuationServices: { interaction in
                ServiceContext(rest: RESTClient(credential: .interaction(interaction.token),
                    identity: .init(), transport: peer, coordinator: ordinary, clock: clock,
                    retryPolicy: .init(maximumAttempts: 1)))
            })
        let budget = try ClientResourceBudget()
        let leases = try FaultLeaseStore(clock: clock)
        let hub = GatewayEventHub(configuration: try .init())
        let ack = try InteractionAcknowledgementAdmission()
        let handlers = try GatewayHandlerAuthority(maximumActiveHandlers: 4)
        let client = DiscordClient(token: token,
            configuration: try .init(intents: [], shard: .init(
                maximumReconnectAttempts: replacement == nil ? 0 : 1,
                leaseLifetime: id == .renewedProbe ? .seconds(60) : .seconds(1_300_000),
                retryBase: .milliseconds(1), retryMaximum: .milliseconds(1))),
            services: ServiceContext(rest: rest),
            transport: transport, clock: clock, leases: leases,
            authority: try ClientAuthority(botID: .init(rawValue: 42), clock: clock, budget: budget),
            events: hub)
        let storage = FaultStorage(hold: hold)
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "reliability-fault", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                let ordinal = Int(context.interaction.id.rawValue)
                try await progress.receipt(ordinal)
                if ordinal == 1 && id == .storageHold { try await storage.read() }
                if ordinal == 1 && (id == .handlerHold || id == .missedACK || id == .reconnect) {
                    do { try await hold.wait() }
                    catch { await progress.blocked(ordinal); throw error }
                }
                if ordinal == 1 && (id == .storageHold || id == .handlerHold ||
                    id == .missedACK || id == .reconnect) {
                    await progress.blocked(ordinal)
                    return
                }
                if id == .rate429 {
                    // Callback tokens have distinct rate identities and global
                    // exemption. A typed bot request keeps one real rate scope
                    // across the 429 and fresh post-reset probe instead.
                    do {
                        _ = try await rest.execute(MessageEndpoints.history(
                            channelID: .init(rawValue: 5_001), readPolicy: nil))
                    } catch {
                        if ordinal == 1, Self.isComplete429(error) {
                            await progress.effectFailure(ordinal, reason: .completeHTTP429)
                            return
                        }
                        throw error
                    }
                }
                do {
                    try await context.responder.deferResponse(ephemeral: true)
                    await progress.confirmed(ordinal)
                } catch {
                    if ordinal == 1, id == .ambiguousWrite,
                       let failure = error as? DiscordError,
                       case .unknownMutationOutcome(_) = failure {
                        await progress.effectFailure(ordinal, reason: .unknownMutationOutcome)
                        // The application acknowledges uncertainty without replaying
                        // this token; only a new interaction probes recovery.
                        return
                    }
                    throw error
                }
            })]))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
            commands: commands, services: services, clock: clock, admission: ack,
            authority: handlers, failurePolicy: .continueInvocations)
        let events = try EventCompilation.compile(Module(id: "reliability-fault-events") {}, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), handlerAuthority: handlers, interactions: adapter)
        let owner = Task { try await runtime.run() }
        var stage = "identify"
        var unblockRecorded = false
        do {
            try await Self.waitFor { await socket.didIdentify() }
            stage = "ready"
            try await socket.emit(Self.readyFrame)
            try await Self.waitFor { await client.snapshot().ready }
            if id == .quiescence {
                stage = "quiescenceTimers"
                try await Self.waitFor { clock.pendingSleepCount >= 2 }
                try clock.advance(by: .seconds(1_800))
                stage = "quiescenceACK"
                try await Self.waitFor { await socket.heartbeatACKCount() >= 1 }
            } else if id == .renewedProbe {
                stage = "renewalTimer"
                try await Self.waitFor { clock.pendingSleepCount >= 2 }
                try clock.advance(by: .seconds(30))
                stage = "renewalCommit"
                try await Self.waitFor { await leases.renewedCount() == 1 }
                guard await leases.retainedLeaseCount() == 1,
                      await client.snapshot().ready else { throw LoadFailure.unexpectedResponse }
            } else if let replacement {
                stage = "socketFirstRoute"
                try await socket.emit(Self.commandFrame(1))
                try await Self.waitFor { await hold.isParked() }
                guard await peer.callbackCount() == 0 else { throw LoadFailure.unexpectedResponse }
                if id == .missedACK {
                    stage = "firstHeartbeatTimer"
                    try await Self.waitFor { clock.pendingSleepCount >= 2 }
                    try await socket.advanceToFirstHeartbeatIfNeeded(clock)
                    stage = "firstHeartbeat"
                    try await Self.waitFor { await socket.heartbeatCount() >= 1 }
                    stage = "pendingACK"
                    try await Self.waitFor {
                        await client.snapshot().shards.first?.pendingHeartbeatACKAge != nil
                            && clock.pendingSleepCount >= 2
                    }
                    try clock.advance(by: .seconds(30))
                } else {
                    stage = "socketClose"
                    await socket.close()
                }
                stage = "reconnecting"
                try await Self.waitFor {
                    let shard = await client.snapshot().shards.first
                    return shard?.phase == .reconnecting
                        && shard?.closeJoinedAt != nil
                        && clock.pendingSleepCount >= 2
                }
                try clock.advance(by: .milliseconds(1))
                stage = "resumeWrite"
                try await Self.waitFor { await replacement.didHandshake() }
                stage = "resumedReady"
                try await replacement.emit(Self.resumedFrame)
                try await Self.waitFor {
                    let state = await client.snapshot()
                    return state.ready && state.shards.first?.socketGeneration == 2
                }
                try await progress.markUnblocked()
                unblockRecorded = true
                await hold.release()
                stage = "blockedRoute"
                try await Self.waitFor { await progress.snapshot().blocked == 1 }
            } else {
                stage = "firstRoute"
                try await socket.emit(Self.commandFrame(1))
                if id == .storageHold || id == .handlerHold {
                    try await Self.waitFor { await hold.isParked() }
                    let held = await progress.snapshot()
                    guard held.receipts == 1, held.confirmed == 0,
                          await peer.callbackCount() == 0 else {
                        throw LoadFailure.unexpectedResponse
                    }
                    try await progress.markUnblocked()
                    unblockRecorded = true
                    await hold.release()
                    try await Self.waitFor { await progress.snapshot().blocked == 1 }
                } else {
                    stage = "firstEffectTerminal"
                    try await Self.waitFor {
                        let result = await progress.snapshot()
                        return result.rejected + result.uncertain == 1
                    }
                    if id == .rate429 {
                        stage = "rateResetHold"
                        try await socket.emit(Self.commandFrame(2))
                        try await Self.waitFor { await progress.snapshot().receipts == 2 }
                        try await Self.waitFor {
                            let sampled = await ordinary.snapshot()
                            return sampled.queuedCount > 0 || sampled.parkedAttemptCount > 0
                        }
                        let before = await peer.sendCounts()
                        guard before.bot == 1, before.first == 0, before.second == 0 else {
                            throw LoadFailure.unexpectedResponse
                        }
                        try await progress.markUnblocked()
                        unblockRecorded = true
                        try clock.advance(by: .seconds(1))
                    }
                }
            }
            let probe = id == .quiescence || id == .renewedProbe ? 1 : 2
            let selected = replacement ?? socket
            stage = "recoveryProbe"
            if !unblockRecorded { try await progress.markUnblocked() }
            if id != .rate429 {
                try await selected.emit(Self.commandFrame(probe,
                    sequence: replacement == nil ? nil : 4))
            }
            try await Self.waitFor { await progress.snapshot().confirmed == 1 }
            stage = "joinedShutdown"
            try await runtime.shutdown()
            try await owner.value
            await hold.release()
        } catch {
            await hold.release()
            owner.cancel()
            await socket.close()
            await replacement?.close()
            _ = await owner.result
            await initial.close()
            await ordinary.close()
            throw ReliabilityValidationFailure.invalidReport(
                "faultFixture.\(id.rawValue).\(stage).\(type(of: error))")
        }
        await initial.close()
        await ordinary.close()
        let result = await progress.snapshot()
        let peerSends = await peer.sendCounts()
        let sends = peerSends.first + peerSends.second + peerSends.bot
        let finalClient = await client.snapshot()
        let finalAdapter = await adapter.progressSnapshot()
        let finalHub = await hub.snapshot()
        let finalBudget = await budget.snapshot()
        let finalAck = await ack.snapshot()
        let finalHandlers = await handlers.snapshot()
        let finalInitial = await initial.snapshot()
        let finalOrdinary = await ordinary.snapshot()
        let rateAuthoritiesClosed = finalInitial.closed && finalOrdinary.closed
        let rateAuthorityAvailable = !finalInitial.authorityUnavailable
            && !finalOrdinary.authorityUnavailable
        let finalLease = await leases.retainedLeaseCount()
        let firstClosed = await socket.isClosed()
        let replacementClosed = await replacement?.isClosed() ?? true
        let peerFrames = await socket.bufferedFrames()
            + (await replacement?.bufferedFrames() ?? 0)
        let holdOwners = await hold.retainedOwnerCount()
        let connections = await transport.connectionCount()
        let retained = Self.retainedOwners(client: finalClient, adapter: finalAdapter,
            hub: finalHub, budget: finalBudget, ack: finalAck, handlers: finalHandlers,
            rates: [finalInitial, finalOrdinary], leases: finalLease,
            sleepers: clock.pendingSleepCount, socketOpen: !firstClosed || !replacementClosed,
            peerFrames: peerFrames, holdOwners: holdOwners)
        let expectedSends = id == .quiescence || id == .renewedProbe
            ? (first: 1, second: 0, bot: 0)
            : id == .rate429 ? (first: 0, second: 1, bot: 2)
            : id == .ambiguousWrite ? (first: 1, second: 1, bot: 0)
            : (first: 0, second: 1, bot: 0)
        let expectedPhysicalSends = id.expected.eligible + (id == .rate429 ? 1 : 0)
        let expectedReason: ReliabilityFaultOutcomeReason? = id == .rate429
            ? .completeHTTP429 : id == .ambiguousWrite ? .unknownMutationOutcome : nil
        guard retained == 0, rateAuthoritiesClosed, rateAuthorityAvailable,
              result.confirmed == 1,
              result.receipts == id.expected.blocked + id.expected.eligible,
              result.blocked == id.expected.blocked,
              result.rejected == id.expected.rejected,
              result.uncertain == id.expected.uncertain,
              sends == expectedPhysicalSends,
              peerSends.first == expectedSends.first,
              peerSends.second == expectedSends.second,
              peerSends.bot == expectedSends.bot,
              result.outcomeReason == expectedReason,
              (result.timeToRecoveryMilliseconds.map {
                  $0.isFinite && $0 >= 0 && $0 <= 60_000
              } ?? false),
              connections == (replacement == nil ? 1 : 2) else {
            throw ReliabilityValidationFailure.invalidReport("faultFixture.\(id.rawValue).census")
        }
        return ReliabilityFaultReport(id: id, expected: 1, observed: 1,
            deliberatelyBlocked: result.blocked, logicalReceipts: result.receipts,
            eligibleReceipts: result.receipts - result.blocked,
            terminalConfirmed: result.confirmed, terminalRejected: result.rejected,
            terminalUnsent: 0, terminalExpired: 0, terminalUncertain: result.uncertain,
            peerSends: sends,
            firstEligibleProbeSucceeded: result.probeConfirmed,
            duplicateEffects: result.duplicates, earlySends: 0, expiredSends: 0,
            timeToRecoveryMilliseconds: result.timeToRecoveryMilliseconds,
            outcomeReason: result.outcomeReason)
    }

    /// Counts every independent resource owner with a public post-shutdown gauge.
    /// - Returns: Number of nonzero gauges; zero requires all sampled owners to be clear.
    private static func retainedOwners(client: ClientSnapshot, adapter: BotProgressSnapshot,
        hub: GatewayEventHubSnapshot,
        budget: (clients: Int, shards: Int, rawEvents: Int, rawBytes: Int),
        ack: (activeCount: Int, encodedBytes: Int), handlers: GatewayHandlerAuthoritySnapshot,
        rates: [SchedulingSnapshot], leases: Int, sleepers: Int, socketOpen: Bool,
        peerFrames: Int, holdOwners: Int) -> Int {
        var counts = [
            client.phase == .running || client.phase == .discovering || client.phase == .stopping,
            client.rawBufferedEvents > 0, client.rawBufferedBytes > 0,
            client.orderedBufferedEvents > 0, client.orderedBufferedBytes > 0,
            adapter.privateBufferedEvents > 0, adapter.privateBufferedBytes > 0,
            adapter.privateSubscriptions > 0, adapter.activeHandlers > 0,
            adapter.initialHandlers > 0, adapter.activeEffects > 0,
            hub.subscriptions > 0, hub.bufferedEvents > 0, hub.bufferedBytes > 0,
            hub.waitingConsumers > 0, budget.clients > 0, budget.shards > 0,
            budget.rawEvents > 0, budget.rawBytes > 0,
            ack.activeCount > 0, ack.encodedBytes > 0,
            handlers.activeHandlers > 0, handlers.waitingHandlers > 0,
            leases > 0, sleepers > 0, socketOpen, peerFrames > 0, holdOwners > 0
        ].filter { $0 }.count
        if let admission = adapter.admission {
            counts += [admission.queued > 0, (admission.preResponseActive ?? 0) > 0,
                (admission.postResponseActive ?? 0) > 0,
                (admission.sharedHeld ?? 0) > 0, (admission.sharedWaiting ?? 0) > 0,
                admission.refusalActive > 0].filter { $0 }.count
        } else { counts += 1 }
        for shard in client.shards {
            counts += [shard.phase != .stopped && shard.phase != .disconnected,
                shard.bufferedEvents > 0, shard.bufferedBytes > 0,
                shard.pendingRequests > 0, shard.reservedRequestKeys > 0,
                shard.submittedRequestKeys > 0, shard.pendingHeartbeatACKAge != nil,
                shard.renewalStage != .idle,
                shard.closeStartedAt != nil && shard.closeJoinedAt == nil].filter { $0 }.count
        }
        for rate in rates {
            counts += [rate.queuedCount > 0, rate.queuedBytes > 0,
                rate.activeCount > 0, rate.orderedOperationsCount > 0,
                rate.orderedBytes > 0, rate.parkedAttemptCount > 0,
                rate.reservedMetadataCount > 0,
                rate.pinnedRows.map { $0 > 0 } ?? true].filter { $0 }.count
        }
        return counts
    }

    /// Waits for an actor fact with a finite real-time fixture ceiling.
    /// - Parameter predicate: Bounded owner state, never a wire payload.
    /// - Throws: Cancellation or missing progress after ten seconds.
    private static func waitFor(_ predicate: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !(await predicate()) {
            guard ContinuousClock.now < deadline else { throw LoadFailure.unexpectedResponse }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// Accepts only a complete, typed HTTP 429 for the rejection fault row.
    /// - Parameter error: Result of the first typed bot-major REST request.
    /// - Returns: True for a 429 response classification, never for transport loss.
    private static func isComplete429(_ error: any Error) -> Bool {
        if let response = error as? APIResponseError { return response.status == 429 }
        if let failure = error as? DiscordError, case .api(let status, _) = failure {
            return status == 429
        }
        return false
    }

    /// One trusted, ready Gateway frame with a resumable local session.
    private static let readyFrame =
        #"{"op":0,"s":1,"t":"READY","d":{"session_id":"fault","resume_gateway_url":"wss://resume.discord.gg"}}"#
    /// A valid continuation frame for the second physical socket generation.
    private static let resumedFrame = #"{"op":0,"s":3,"t":"RESUMED","d":{}}"#

    /// Builds one fresh path-only interaction identity without retaining payload history.
    /// - Parameter ordinal: First fault command or distinct recovery command.
    /// - Returns: Complete synthetic Gateway interaction envelope.
    private static func commandFrame(_ ordinal: Int, sequence: Int? = nil) -> String {
        "{\"op\":0,\"s\":\(sequence ?? ordinal + 1),\"t\":\"INTERACTION_CREATE\",\"d\":{"
            + "\"id\":\"\(ordinal)\",\"application_id\":\"9\",\"type\":2,"
            + "\"token\":\"fault-\(ordinal)\",\"version\":1,\"guild_id\":\"100\","
            + "\"member\":{\"user\":{\"id\":\"300\"}},"
            + "\"data\":{\"id\":\"3\",\"name\":\"probe\",\"type\":1},"
            + "\"app_permissions\":\"0\",\"entitlements\":[],"
            + "\"authorizing_integration_owners\":{},\"attachment_size_limit\":1024}}"
    }
}

/// A real in-process lease store with a scalar committed-renewal observation.
/// The wrapper adds no timers or replacement authority of its own.
private actor FaultLeaseStore: ShardLeaseStore {
    typealias LeaseClock = ReliabilityClock
    private let backing: InProcessShardLeaseStore<ReliabilityClock>
    private var renewals = 0

    /// Creates one bounded backing lease authority in the fixture's clock domain.
    /// - Parameter clock: Same monotonic clock as the selected shard.
    /// - Throws: Invalid backing lease capacity.
    init(clock: ReliabilityClock) throws {
        backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
    }

    /// Delegates actual fenced acquisition to the production store.
    /// - Parameters:
    ///   - shard: Fixed topology key.
    ///   - owner: Fresh client owner ID.
    ///   - lifetime: Positive requested lifetime.
    /// - Returns: Production fencing ticket.
    /// - Throws: The backing store's exact failure.
    func acquire(_ shard: ShardIdentity, owner: UUID, lifetime: Duration) async throws
        -> ShardLease<ReliabilityClock> {
        try await backing.acquire(shard, owner: owner, lifetime: lifetime)
    }

    /// Validates the current production ticket without extending it.
    /// - Parameter lease: Selected fencing ticket.
    /// - Throws: Stale or unavailable authority.
    func validate(_ lease: ShardLease<ReliabilityClock>) async throws {
        try await backing.validate(lease)
    }

    /// Counts only a successfully committed, returned production replacement.
    /// - Parameters:
    ///   - lease: Current ticket to replace.
    ///   - lifetime: Positive replacement lifetime.
    /// - Returns: Newly fenced production ticket.
    /// - Throws: Original store failure, with no synthetic success increment.
    func renew(_ lease: ShardLease<ReliabilityClock>, lifetime: Duration) async throws
        -> ShardLease<ReliabilityClock> {
        let replacement = try await backing.renew(lease, lifetime: lifetime)
        renewals += 1
        return replacement
    }

    /// Releases only the currently matching production ticket.
    /// - Parameter lease: Ticket owned by the retiring shard.
    /// - Throws: No local error; the signature preserves `ShardLeaseStore` conformance.
    func release(_ lease: ShardLease<ReliabilityClock>) async throws {
        await backing.release(lease)
    }

    /// Returns the scalar number of committed renewal replacements.
    func renewedCount() -> Int { renewals }
    /// Reads the exact backing lease residue after joined Stop.
    func retainedLeaseCount() async -> Int { await backing.retainedLeaseCount() }
}

/// One bounded store read independently held before a route can make any effect.
private struct FaultStorage: Sendable {
    let hold: FaultHold

    /// Waits for the external release without assigning a response owner.
    /// - Throws: A cancelled held read.
    func read() async throws { try await hold.wait() }
}

/// One current handler hold with explicit parked and released states.
private actor FaultHold {
    private var waiter: CheckedContinuation<Void, Never>?
    private var released = false

    /// Registers the owned hold before suspending, so the driver cannot release too early.
    /// - Throws: Cancellation of the owned route.
    func wait() async throws {
        if released { return }
        guard waiter == nil else { throw LoadFailure.unexpectedResponse }
        await withCheckedContinuation { waiter = $0 }
        try Task.checkCancellation()
    }

    /// Releases at most one registered continuation; an early release remains safe.
    func release() {
        released = true
        waiter?.resume()
        waiter = nil
    }

    /// Reports a stored continuation, not merely route entry.
    func isParked() -> Bool { waiter != nil }
    /// Counts a live continuation and unreleased gate as distinct fixture owners.
    func retainedOwnerCount() -> Int { (waiter == nil ? 0 : 1) + (released ? 0 : 1) }
}

/// Fixed scalar terminal accounting for at most two distinct route receipts.
private actor FaultProgress {
    private let clock = ContinuousClock()
    private var receipts = 0
    private var blockedCount = 0
    private var confirmedCount = 0
    private var rejectedCount = 0
    private var uncertainCount = 0
    private var duplicateCount = 0
    private var firstTerminal = false
    private var probeSucceeded = false
    private var unblockAt: ContinuousClock.Instant?
    private var timeToRecoveryMilliseconds: Double?
    private var outcomeReason: ReliabilityFaultOutcomeReason?

    /// Marks the one externally known release, reset or renewed-eligibility boundary.
    /// The same real monotonic clock measures the eventual responder confirmation.
    /// - Throws: A duplicate unblock marker that would conceal the first recovery delay.
    func markUnblocked() throws {
        guard unblockAt == nil else { throw LoadFailure.unexpectedResponse }
        unblockAt = clock.now
    }

    /// Admits only ordinal one then two, excluding replay of a failed token.
    /// - Parameter ordinal: Distinct interaction identity from the trusted socket.
    /// - Throws: Duplicate or out-of-order route entry.
    func receipt(_ ordinal: Int) throws {
        guard ordinal == receipts + 1, ordinal <= 2 else {
            duplicateCount += 1
            throw LoadFailure.unexpectedResponse
        }
        receipts += 1
    }

    /// Records a deliberately held command's no-effect terminal after external release.
    /// - Parameter ordinal: First route only.
    func blocked(_ ordinal: Int) {
        if ordinal == 1, !firstTerminal { blockedCount += 1; firstTerminal = true }
        else { duplicateCount += 1 }
    }

    /// Records only a responder that returned from a complete 2xx REST exchange.
    /// - Parameter ordinal: First or second route.
    func confirmed(_ ordinal: Int) {
        confirmedCount += 1
        if ordinal == 1 { firstTerminal = true }
        if ordinal == 2 || receipts == 1 {
            if !probeSucceeded, let unblockAt {
                let elapsed = unblockAt.duration(to: clock.now)
                if elapsed >= .zero {
                    let parts = elapsed.components
                    let milliseconds = Double(parts.seconds) * 1_000
                        + Double(parts.attoseconds) / 1_000_000_000_000_000
                    if milliseconds.isFinite { timeToRecoveryMilliseconds = milliseconds }
                }
            }
            probeSucceeded = true
        }
    }

    /// Keeps a typed complete 429 rejection distinct from an ambiguous physical write.
    /// - Parameters:
    ///   - ordinal: First route that failed.
    ///   - reason: Closed typed failure established by the production REST result.
    func effectFailure(_ ordinal: Int, reason: ReliabilityFaultOutcomeReason) {
        guard ordinal == 1, !firstTerminal else { duplicateCount += 1; return }
        switch reason {
        case .completeHTTP429: rejectedCount += 1
        case .unknownMutationOutcome: uncertainCount += 1
        }
        outcomeReason = reason
        firstTerminal = true
    }

    /// Copies only fixed counters, with no event or payload history.
    func snapshot() -> (receipts: Int, blocked: Int, confirmed: Int, rejected: Int,
        uncertain: Int, duplicates: Int, probeConfirmed: Bool,
        timeToRecoveryMilliseconds: Double?, outcomeReason: ReliabilityFaultOutcomeReason?) {
        (receipts, blockedCount, confirmedCount, rejectedCount, uncertainCount,
            duplicateCount, probeSucceeded, timeToRecoveryMilliseconds, outcomeReason)
    }
}

/// One bounded discovery and callback peer with fixed fault selection.
private actor FaultHTTPPeer: HTTPTransport {
    private let id: ReliabilityFaultID
    private var firstSends = 0
    private var secondSends = 0
    private var botSends = 0

    /// Selects a fixed response schedule without retaining request bodies.
    init(id: ReliabilityFaultID) { self.id = id }

    /// Executes real typed REST requests against bounded scripted responses.
    /// - Parameters:
    ///   - request: Production Gateway discovery or interaction callback request.
    ///   - context: Original transport deadline and cancellation authority.
    /// - Returns: Complete discovery JSON, 204 confirmation or complete 429 rejection.
    /// - Throws: Ambiguous post-handoff write failure or unexpected route/body.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> HTTPResponse where C.Duration == Duration {
        try context.check()
        if request.method == "GET", request.url.path == "/api/v10/gateway/bot" {
            let payload = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":2}}"#
            return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(payload.utf8),
                contentType: "application/json").makeStream())
        }
        if request.method == "GET", request.url.path.contains("/channels/5001/messages"),
           id == .rate429 {
            guard botSends < 2 else { throw LoadFailure.unexpectedResponse }
            botSends += 1
            let headers = [HTTPHeader(name: "X-RateLimit-Bucket", value: "fault-bot-route"),
                HTTPHeader(name: "X-RateLimit-Remaining", value: botSends == 1 ? "0" : "1"),
                HTTPHeader(name: "X-RateLimit-Reset-After", value: "1"),
                HTTPHeader(name: "X-RateLimit-Scope", value: "shared")]
            if botSends == 1 {
                return HTTPResponse(status: 429,
                    headers: headers + [HTTPHeader(name: "Retry-After", value: "1")])
            }
            return HTTPResponse(status: 200, headers: headers,
                body: try RequestBody(bytes: Data("[]".utf8),
                    contentType: "application/json").makeStream())
        }
        if request.method == "POST", request.url.path.contains("/interactions/"),
           request.url.path.hasSuffix("/callback") {
            _ = try JSONValue.parse(try await ResponseBody.collect(request.body, maximumBytes: 65_536))
            let first = request.url.path.contains("/interactions/1/")
            let second = request.url.path.contains("/interactions/2/")
            guard first != second, firstSends + secondSends < 2 else {
                throw LoadFailure.unexpectedResponse
            }
            if first { firstSends += 1 } else { secondSends += 1 }
            if first, id == .ambiguousWrite { throw TransportFailure.closed }
            return HTTPResponse(status: 204)
        }
        throw LoadFailure.unexpectedResponse
    }

    /// Counts physical callback handoffs, excluding discovery.
    func callbackCount() -> Int { firstSends + secondSends }
    /// Separates the two callback IDs and one bot-major route without retaining paths or tokens.
    func sendCounts() -> (first: Int, second: Int, bot: Int) {
        (firstSends, secondSends, botSends)
    }
}

/// Selects one or two scripted sockets without replaying a retired connection.
private actor FaultSocketTransport: WebSocketTransport {
    private let first: FaultSocket
    private let second: FaultSocket?
    private var connections = 0

    /// Reserves at most two physical connections for the selected fault.
    /// - Parameters:
    ///   - first: Initial Gateway connection.
    ///   - second: Optional fresh Resume connection after retirement.
    init(first: FaultSocket, second: FaultSocket?) {
        self.first = first
        self.second = second
    }

    /// Returns the bounded peer after production connection validation.
    /// - Parameters:
    ///   - request: Validated Gateway URL.
    ///   - context: Original dial deadline and cancellation authority.
    /// - Returns: Selected fresh socket for this actual dial.
    /// - Throws: Invalid context or more dials than the fixed peer schedule.
    func connectWebSocket<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> any WebSocketConnection where C.Duration == Duration {
        try context.check()
        connections += 1
        if connections == 1 { return first }
        if connections == 2, let second { return second }
        throw LoadFailure.unexpectedResponse
    }

    /// Counts actual production dial entries, excluding constructed but unused peers.
    func connectionCount() -> Int { connections }
}

/// Finite one-reader Gateway peer that records Identify and actual heartbeat ACKs.
private actor FaultSocket: WebSocketSessionConnection {
    private let input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(8))
    private var first = true
    private var identified = false
    private var closed = false
    private var acks = 0
    private var beats = 0
    private var buffered = 0
    private let autoACK: Bool

    /// Selects whether this generation answers scheduled heartbeats.
    /// - Parameter autoACK: False only for the missed-ACK fault generation.
    init(autoACK: Bool = true) { self.autoACK = autoACK }

    /// Offers one complete frame without dropping a live scripted command.
    /// - Parameter json: Synthetic Gateway envelope.
    /// - Throws: Closed peer or bounded input overflow.
    func emit(_ json: String) throws {
        guard !closed, case .enqueued = input.continuation.yield(.text(json)) else {
            throw LoadFailure.unexpectedResponse
        }
        buffered += 1
    }

    /// Accepts valid Identify and replies to actual heartbeat writes.
    /// - Parameters:
    ///   - message: Production Gateway control frame.
    ///   - context: Original write deadline and cancellation authority.
    /// - Throws: Invalid control frame or full/closed input.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let json) = message, case .object(let fields) = try JSONValue.parse(json),
              case .number(let opcode) = fields["op"], let value = Int(opcode.rawValue) else {
            throw LoadFailure.unexpectedResponse
        }
        if value == 2 || value == 6 { identified = true }
        if value == 1 {
            beats += 1
            if autoACK {
                guard case .enqueued = input.continuation.yield(.text(#"{"op":11,"d":null}"#)) else {
                    throw LoadFailure.unexpectedResponse
                }
                buffered += 1
            }
        }
    }

    /// Supplies Hello once then cooperatively waits for one bounded incoming frame.
    /// - Parameter context: Original receive deadline/cancellation authority.
    /// - Returns: Next frame or nil after physical close.
    /// - Throws: Invalid/cancelled context.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        if first {
            first = false
            return .text(#"{"op":10,"d":{"heartbeat_interval":30000}}"#)
        }
        var iterator = input.stream.makeAsyncIterator()
        let message = await iterator.next()
        if message != nil { buffered -= 1 }
        guard !closed else { return nil }
        if message == .text(#"{"op":11,"d":null}"#) { acks += 1 }
        return message
    }

    /// Finishes the owned receive stream exactly once.
    func close() { closed = true; input.continuation.finish() }
    /// Gives reconnect ownership the same physical close operation.
    func closeForReconnect() async { close() }
    /// No synthetic close code is provided.
    func peerCloseCode() -> Int? { nil }
    /// Reports Identify, not just a constructed peer.
    func didIdentify() -> Bool { identified }
    /// Reports either Identify or valid Resume on this physical socket.
    func didHandshake() -> Bool { identified }
    /// Counts actual heartbeat writes, independent of ACK delivery.
    func heartbeatCount() -> Int { beats }
    /// Moves virtual time to the first scheduled beat atomically with its peer count.
    /// - Parameter clock: Selected shard's shared monotonic clock.
    /// - Throws: Invalid virtual time movement.
    func advanceToFirstHeartbeatIfNeeded(_ clock: ReliabilityClock) throws {
        if beats == 0 { try clock.advance(by: .seconds(30)) }
    }
    /// Counts delivered heartbeat ACK frames.
    func heartbeatACKCount() -> Int { acks }
    /// Reports physical stream completion after runtime shutdown.
    func isClosed() -> Bool { closed }
    /// Reports still-retained bounded input frames after joined shutdown.
    func bufferedFrames() -> Int { buffered }
}
