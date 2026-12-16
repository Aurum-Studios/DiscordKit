// File: Sources/DiscordClient/DiscordClient.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordGateway
import DiscordHTTP
import DiscordTransport
import Foundation

/// Consumer lifecycle independent of individual shard reconnect phases.
public enum ClientPhase: String, Sendable { case idle, discovering, running, stopping, stopped, failed }

/// Bounded diagnostics excluding tokens, sessions, resource payloads and server text.
public struct ClientSnapshot: Sendable {
    /// Monotonic offset since this client first sampled its actor-owned state.
    public let observedAt: Duration?
    /// Saturating actor-local sample sequence; sequential shard reads follow this endpoint.
    public let sampleSequence: UInt64
    /// Single-use client run generation: zero before run, one after run admission.
    public let runGeneration: UInt64
    public let phase: ClientPhase
    public let shards: [GatewayShardSnapshot]
    /// Aggregate raw shard queue count and bytes from sequential shard reads.
    public let rawBufferedEvents: Int
    public let rawBufferedBytes: Int
    /// Additional split-intake ordered projection retention, independent of raw queues.
    public let orderedBufferedEvents: Int
    public let orderedBufferedBytes: Int
    /// Oldest sampled raw or ordered event awaiting public projection, nil when unavailable.
    public let oldestUnprojectedAge: Duration?
    /// Saturating accepted private offers and completed public publication calls.
    public let privateOffers: UInt64
    public let publicPublications: UInt64
    /// Distinct finite loss causes; cancellation is reported by the owning run.
    public let privateDeliveryFailures: UInt64
    public let orderedTransferFailures: UInt64
    public let projectionFailures: UInt64
    public let publicSubscriberOverflows: UInt64
    /// Last successful reducer duration in the injected client clock domain.
    public let lastReducerDuration: Duration?
    /// True only when each collected shard generation was still live at its
    /// individual recheck. Shard observations are sequential, so this is a
    /// sampled readiness value rather than an atomic multi-shard instant.
    public let ready: Bool
}

/// Package-only choice between compatible serial ingestion and separately ordered projection.
package enum InteractionIntakeMode: Sendable {
    case serial
    case split
}

/// Supervised single-use bot composition with explicit service and event access.
///
/// Construction performs no I/O and launches no tasks. `run` owns discovery, shard
/// lifetimes and ingestion as structured children; handlers are independently adopted
/// through the event hub. Per-shard order is preserved, with no global order,
/// completeness or exactly-once guarantee. Share credential-scoped authorities and
/// aggregate cache/subscriber/handler budgets across clients as documented. Package-owned
/// split interaction intake additionally reserves one ordered projection queue per shard.
public actor DiscordClient<C: Clock, Leases: ShardLeaseStore>: CustomStringConvertible,
    CustomReflectable where C.Duration == Duration, Leases.LeaseClock == C {
    public nonisolated let events: GatewayEventHub
    public nonisolated let services: ServiceContext<C>
    public nonisolated let configuration: ClientConfiguration
    private let token: BotToken
    private let clock: C
    private let transport: any WebSocketTransport
    private let leases: Leases
    private let authority: ClientAuthority<C>
    private let project: @Sendable (GatewayEvent) async throws -> Void
    private let cleanup: @Sendable () async -> Void
    private let intervals: DiscordIntervalTiming?
    private var lifecycleContext: DiscordIntervalContext?
    private var localReadyInterval: DiscordInterval?
    private var readyShards: Set<Int> = []
    private var interactionHandler: (@Sendable (GatewayEvent) async throws -> Void)?
    private var interactionIntakeMode: InteractionIntakeMode = .serial
    private var phase: ClientPhase = .idle
    private var shards: [GatewayShard<C, Leases>] = []
    private var firstSampleAt: C.Instant?
    private var clientSamples: UInt64 = 0
    /// Only live split-intake transfer queues remain here; their children close before removal.
    private var orderedQueues: [Int: OrderedProjectionQueue] = [:]
    private var privateOffers: UInt64 = 0
    private var publicPublications: UInt64 = 0
    private var privateDeliveryFailures: UInt64 = 0
    private var orderedTransferFailures: UInt64 = 0
    private var projectionFailures: UInt64 = 0
    private var publicSubscriberOverflows: UInt64 = 0
    private var lastReducerDuration: Duration?
    private var reservation: UInt64?
    private var cleaned = false
    private let stopSignal = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private let completion = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    private var completionWait: Task<Void, Never>?

    /// Stores explicit runtime and ownership boundaries without any hidden work.
    /// - Parameters:
    ///   - token: Bot credential matching services and authority; never appears in diagnostics.
    ///   - configuration: Explicit intents and finite topology/ingestion limits.
    ///   - services: Authenticated typed REST access, usable before Gateway is ready.
    ///   - transport: Injected WebSocket connector; active connections become shard-owned.
    ///   - clock: Monotonic clock shared with leases, startup and REST coordination.
    ///   - leases: Shared fail-closed shard ownership; external stores support worker handoff.
    ///   - authority: Shared bot identity/startup/opcode and aggregate session accounting.
    ///   - events: Independent bounded broadcast hub, created by the caller without tasks.
    ///   - project: Optional bounded state reducer called before publication, default no cache.
    ///     It must not call arbitrary user handlers. A slow reducer can exhaust the raw queue
    ///     and explicitly terminate the session; it cannot suspend heartbeat/control work.
    ///   - cleanup: Optional idempotent owner cleanup, default empty for shared dependencies.
    ///     Runs once after all children exit, including pre-run shutdown. Supply closure-owned
    ///     adapter/coordinator cleanup only when this client owns their complete lifetime.
    ///   - intervals: Optional content-free construction, discovery, ingestion, local-ready and joined
    ///     lifecycle/shutdown hooks. Nil reads no instrumentation clock. The construction hook measures
    ///     the initializer body; actor allocation and default stored-property initialization precede it.
    ///     Local readiness observes this session and cannot establish external runtime qualification.
    public init(token: BotToken, configuration: ClientConfiguration, services: ServiceContext<C>,
                transport: any WebSocketTransport, clock: C, leases: Leases,
                authority: ClientAuthority<C>, events: GatewayEventHub,
                project: @escaping @Sendable (GatewayEvent) async throws -> Void = { _ in },
                cleanup: @escaping @Sendable () async -> Void = {},
                intervals: DiscordIntervalTiming? = nil) {
        let construction = intervals?.begin(.clientLifecycle, stage: .construction)
        self.token = token; self.configuration = configuration; self.services = services
        self.transport = transport; self.clock = clock; self.leases = leases
        self.authority = authority; self.events = events; self.project = project; self.cleanup = cleanup
        self.intervals = intervals
        construction?.end()
    }

    /// Installs the package-owned interaction queue before this single-use client starts.
    /// Public broadcast publication and replay events never invoke this callback. The callback must
    /// only enqueue bounded input: decoding, HTTP operations and user handlers belong to its separate
    /// supervised dispatcher. Installation neither subscribes nor starts the client.
    /// - Parameters:
    ///   - handler: Sole trusted ingestion receiver, called before optional cache projection.
    ///   - mode: Compatible serial path or package-owned bounded split intake; only the deadline policy selects split.
    /// - Throws: `alreadyRunning` if installation was already performed or the client left idle state.
    package func setInteractionHandler(_ handler: @escaping @Sendable (GatewayEvent) async throws -> Void,
                                       mode: InteractionIntakeMode = .serial) throws {
        guard phase == .idle, interactionHandler == nil else { throw ClientFailure.alreadyRunning }
        interactionHandler = handler
        interactionIntakeMode = mode
    }

    /// Discovers v10 topology and supervises all selected sessions until shutdown or failure.
    /// Only one invocation is accepted, including after a completed or failed run.
    /// Cancellation awaits socket/lease/task/queue cleanup and terminates subscriptions.
    /// Diagnostics inherit one ephemeral operation trace through discovery, ingestion and cleanup.
    /// - Throws: Cancellation; sanitized HTTP/Gateway/ownership errors; invalid topology or
    ///   aggregate resource exhaustion. Serial projection failures become `invalidPayload`;
    ///   split projection and transfer failures retain closed package categories without exposing
    ///   dependency text. No automatic client restart resets shared budgets.
    public func run() async throws {
        guard phase == .idle else {
            if phase == .stopped || phase == .failed { throw ClientFailure.stopped }
            throw ClientFailure.alreadyRunning
        }
        let lifecycle = intervals?.begin(.clientLifecycle, stage: .operation)
        lifecycleContext = lifecycle?.context
        localReadyInterval = intervals?.begin(.clientLifecycle, stage: .localReady, parent: lifecycleContext)
        defer { lifecycleContext = nil }
        guard lifecycle != nil else { try await runObserved(lifecycle: nil); return }
        try await DiscordIntervalScope.$context.withValue(lifecycleContext ?? DiscordIntervalScope.context) {
            try await runObserved(lifecycle: lifecycle)
        }
    }

    /// Supervises the unchanged runtime under an optional task-scoped lifecycle parent.
    /// - Parameter lifecycle: Optional real run interval, ending after existing children/cleanup join.
    /// - Throws: The original sanitized owner failure or cancellation, after existing mandatory cleanup.
    private func runObserved(lifecycle: DiscordInterval?) async throws {
        try await DiscordLog.withOperation("client.lifecycle", event: "client.run.operation") {
            phase = .discovering
            DiscordLog.makeLogger("client.lifecycle").info("Client run started", metadata: ["dk.event": "client.run.started"])
            startCompletionWait()
            var failure: (any Error)?
            do {
                try Task.checkCancellation()
                try await withThrowingTaskGroup(of: Bool.self) { group in
                    group.addTask { try await self.runWork(); return true }
                    group.addTask {
                        for await _ in self.stopSignal.stream { return false }
                        return false
                    }
                    do {
                        while let workFinished = try await group.next() {
                            if workFinished { break }
                            DiscordLog.makeLogger("client.lifecycle").trace("Client stop signal observed", metadata: ["dk.event": "client.run.stop_observed"])
                            group.cancelAll()
                            await self.stopShards()
                            // Join work explicitly so a lease-release failure cannot disappear
                            // behind the earlier shutdown signal.
                        }
                    } catch {
                        var terminal = error
                        group.cancelAll(); await self.stopShards()
                        while !group.isEmpty {
                            do { _ = try await group.next() }
                            catch { if terminal is CancellationError { terminal = error } }
                        }
                        if !(terminal is CancellationError && phase == .stopping && !Task.isCancelled) { throw terminal }
                    }
                    group.cancelAll()
                    await self.stopShards()
                }
                try Task.checkCancellation()
            } catch { failure = error }
            phase = failure == nil || failure is CancellationError ? .stopped : .failed
            DiscordLog.makeLogger("client.lifecycle").trace("Finishing client event publication", metadata: ["dk.event": "client.cleanup.events_finishing"])
            await events.finish()
            DiscordLog.makeLogger("client.lifecycle").trace("Client event publication finished", metadata: ["dk.event": "client.cleanup.events_finished"])
            if let reservation {
                self.reservation = nil; await authority.budget.release(reservation)
                DiscordLog.makeLogger("client.lifecycle").trace("Client aggregate reservation released", metadata: ["dk.event": "client.cleanup.reservation_released"])
            }
            await cleanupOnce()
            stopSignal.continuation.finish()
            completion.continuation.finish()
            await completionWait?.value
            localReadyInterval?.end(failure.map { Self.intervalOutcome($0) } ?? .cancelled)
            localReadyInterval = nil
            lifecycle?.end(failure.map { Self.intervalOutcome($0) } ?? .succeeded)
            if let failure {
                if failure is CancellationError {
                    DiscordLog.makeLogger("client.lifecycle").debug("Client run cancelled", metadata: ["dk.event": "client.run.cancelled"])
                } else {
                    DiscordLog.makeLogger("client.lifecycle").error("Client run failed", metadata: ["dk.event": "client.run.failed"])
                }
                throw failure
            }
            DiscordLog.makeLogger("client.lifecycle").info("Client run stopped", metadata: ["dk.event": "client.run.stopped"])
        }
    }

    /// Requests stop and awaits the owning run's complete structured cleanup.
    /// Repeated/concurrent calls are harmless, including from an event handler or MainActor.
    /// Callers must not invoke this from the state reducer or owner cleanup callback:
    /// both belong to the same run and would await their own completion.
    /// Before `run`, shutdown permanently closes this client without discovering or leasing.
    public func shutdown() async {
        let interval = intervals?.begin(.clientLifecycle, stage: .shutdown, parent: lifecycleContext)
        defer { interval?.end() }
        DiscordLog.makeLogger("client.lifecycle").debug("Client shutdown requested", metadata: ["dk.event": "client.shutdown.requested", "dk.phase": .string(phase.rawValue)])
        if phase == .idle {
            startCompletionWait()
            phase = .stopped
            await events.finish(); await cleanupOnce()
            stopSignal.continuation.finish(); completion.continuation.finish()
            await completionWait?.value
            DiscordLog.makeLogger("client.lifecycle").info("Client stopped before startup", metadata: ["dk.event": "client.shutdown.stopped_before_run"])
            return
        }
        if phase != .stopped && phase != .failed {
            phase = .stopping
            stopSignal.continuation.yield(())
        }
        // Awaiting the shared owned task cannot cancel its stream when this caller is cancelled.
        await completionWait?.value
        DiscordLog.makeLogger("client.lifecycle").trace("Client shutdown joined owner completion", metadata: ["dk.event": "client.shutdown.joined"])
    }

    /// Reads bounded nonsecret shard/session diagnostics and rechecks each collected
    /// generation before reporting aggregate readiness. Checks are sequential;
    /// readiness can change during collection, recheck or after return.
    /// - Returns: Current client phase, selected shard snapshots and sampled all-shards-ready flag.
    public func snapshot() async -> ClientSnapshot {
        let sampleAt = clock.now
        if firstSampleAt == nil { firstSampleAt = sampleAt }
        if clientSamples < UInt64.max { clientSamples += 1 }
        let sampleSequence = clientSamples
        let observedAt = firstSampleAt.flatMap { origin -> Duration? in
            let age = origin.duration(to: sampleAt)
            return age >= .zero ? age : nil
        }
        let runGeneration: UInt64 = phase == .idle ? 0 : 1
        var values: [GatewayShardSnapshot] = []
        for shard in shards { values.append(await shard.snapshot()) }
        var orderedEvents = 0, orderedBytes = 0
        var oldest = values.compactMap(\.oldestBufferedEventAge).max()
        let queues = Array(orderedQueues.values)
        for queue in queues {
            let value = await queue.snapshot()
            let (eventSum, eventOverflow) = orderedEvents.addingReportingOverflow(value.events)
            let (byteSum, byteOverflow) = orderedBytes.addingReportingOverflow(value.bytes)
            orderedEvents = eventOverflow ? Int.max : eventSum
            orderedBytes = byteOverflow ? Int.max : byteSum
            if let age = value.oldestAge { oldest = max(oldest ?? .zero, age) }
        }
        let rawEvents = values.reduce(0) { current, shard in
            let (sum, overflow) = current.addingReportingOverflow(shard.bufferedEvents)
            return overflow ? Int.max : sum
        }
        let rawBytes = values.reduce(0) { current, shard in
            let (sum, overflow) = current.addingReportingOverflow(shard.bufferedBytes)
            return overflow ? Int.max : sum
        }
        var ready = phase == .running && !values.isEmpty && values.allSatisfy { $0.phase == .ready }
        if ready {
            for (shard, value) in zip(shards, values) {
                if !(await shard.isReadyGeneration(value.socketGeneration)) { ready = false; break }
            }
        }
        return ClientSnapshot(observedAt: observedAt, sampleSequence: sampleSequence,
            runGeneration: runGeneration, phase: phase, shards: values,
            rawBufferedEvents: rawEvents, rawBufferedBytes: rawBytes,
            orderedBufferedEvents: orderedEvents, orderedBufferedBytes: orderedBytes,
            oldestUnprojectedAge: oldest, privateOffers: privateOffers,
            publicPublications: publicPublications,
            privateDeliveryFailures: privateDeliveryFailures,
            orderedTransferFailures: orderedTransferFailures,
            projectionFailures: projectionFailures,
            publicSubscriberOverflows: publicSubscriberOverflows,
            lastReducerDuration: lastReducerDuration, ready: ready && phase == .running)
    }

    /// Saturates a run-local diagnostic count without changing admission or publication.
    /// - Parameter count: Actor-owned counter to increment.
    private func increment(_ count: inout UInt64) {
        if count < UInt64.max { count += 1 }
    }

    /// Sends a validated typed command through an explicitly selected local shard.
    /// - Parameters:
    ///   - command: Existing v10 command contract, including intents/rate/resource requirements.
    ///   - shardIndex: Fixed topology index assigned to this client.
    /// - Throws: `notReady` for absent/inactive shards, or Gateway admission/write failures.
    public func send(_ command: GatewayCommand, shardIndex: Int) async throws {
        guard phase == .running, let shard = shards.first(where: { $0.identity.index == shardIndex }) else {
            throw ClientFailure.notReady
        }
        try await shard.send(command)
    }

    /// Issues one bounded correlated request without consuming broadcast events.
    /// - Parameters:
    ///   - command: Validated member, soundboard or channel-info request; never automatically replayed.
    ///   - shardIndex: Explicit assigned topology index.
    ///   - timeout: Finite positive request deadline, default 30 seconds, at most one day.
    /// - Returns: Correlated responses in the command's documented deterministic result order.
    /// - Throws: `notReady`, cancellation or Gateway request failures carrying bounded partials.
    public func request(_ command: GatewayCommand, shardIndex: Int,
                        timeout: Duration = .seconds(30)) async throws -> GatewayRequestResult {
        guard phase == .running, let shard = shards.first(where: { $0.identity.index == shardIndex }) else {
            throw ClientFailure.notReady
        }
        return try await shard.request(command, timeout: timeout)
    }

    /// Conceals credential and dependency payloads from ordinary diagnostics.
    public nonisolated var description: String { "DiscordClient(redacted)" }
    /// Prevents reflection from walking credential-bearing dependencies.
    public nonisolated var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }

    /// Performs cancellable discovery and owns bounded shard ingestion siblings.
    /// - Throws: Existing v10 discovery/topology/admission/shard failures or cancellation.
    private func runWork() async throws {
        let discovery = intervals?.begin(.clientLifecycle, stage: .discovery, parent: lifecycleContext)
        let bot: GatewayBot<C, Leases>
        do { bot = try await prepareShards(); discovery?.end() }
        catch { discovery?.end(Self.intervalOutcome(error)); throw error }
        try await withThrowingTaskGroup(of: Bool.self) { group in
            DiscordLog.makeLogger("client.lifecycle").trace("Starting supervised Gateway and ingestion children", metadata: ["dk.event": "client.children.starting", "dk.shards": .stringConvertible(shards.count)])
            group.addTask { try await bot.run(); return true }
            for shard in shards { group.addTask { try await self.ingest(shard); return false } }
            do {
                // Ingestion EOF precedes lease release; only bot completion certifies cleanup.
                while let botFinished = try await group.next() { if botFinished { break } }
            }
            catch {
                var terminal = error
                group.cancelAll(); await bot.stop()
                while !group.isEmpty {
                    do { _ = try await group.next() }
                    catch { if terminal is CancellationError { terminal = error } }
                }
                throw terminal
            }
            group.cancelAll(); await bot.stop()
        }
        DiscordLog.makeLogger("client.lifecycle").trace("Supervised Gateway and ingestion children joined", metadata: ["dk.event": "client.children.joined"])
    }

    /// Reserves shared budgets, executes v10 Gateway discovery and builds task-free shard owners.
    /// The caller separately times this finite preparation before starting supervised sessions.
    /// - Returns: Validated selected shard composition; this method performs HTTP I/O but no socket I/O.
    /// - Throws: Discovery, topology, shared-budget and startup-authority failures or cancellation.
    ///   The outer run retains responsibility for reservation release and dependency cleanup.
    private func prepareShards() async throws -> GatewayBot<C, Leases> {
        DiscordLog.makeLogger("client.discovery").trace("Reserving initial client resource budget", metadata: ["dk.event": "client.discovery.reserving"])
        reservation = try await authority.budget.reserve(shards: 0, configuration: configuration.shard,
            splitProjection: interactionIntakeMode == .split)
        DiscordLog.makeLogger("client.discovery").trace("Initial client resource budget reserved", metadata: ["dk.event": "client.discovery.reserved"])
        try Task.checkCancellation()
        DiscordLog.makeLogger("client.discovery").debug("Gateway topology discovery started", metadata: ["dk.event": "client.discovery.started"])
        let discovery = try await services.execute(GatewayEndpoints.bot())
        DiscordLog.makeLogger("client.discovery").trace("Gateway discovery response received", metadata: ["dk.event": "client.discovery.received"])
        try Task.checkCancellation()
        let identities = try discovery.shards(botID: authority.botID,
            topologyGeneration: configuration.topologyGeneration, indices: configuration.shardIndices,
            maximumShards: configuration.maximumShards)
        DiscordLog.makeLogger("client.discovery").trace("Gateway topology validated", metadata: ["dk.event": "client.discovery.validated", "dk.shards": .stringConvertible(identities.count)])
        guard let reservation else { throw ClientFailure.capacityExceeded }
        try await authority.budget.resize(reservation, shards: identities.count, configuration: configuration.shard)
        DiscordLog.makeLogger("client.discovery").trace("Aggregate shard resource budget resized", metadata: ["dk.event": "client.discovery.budget_resized", "dk.shards": .stringConvertible(identities.count)])
        try Task.checkCancellation()
        let startup = try await authority.startupCoordinator(discovery: discovery)
        DiscordLog.makeLogger("client.discovery").trace("Shared Gateway startup authority acquired", metadata: ["dk.event": "client.discovery.startup_acquired"])
        try Task.checkCancellation()
        shards = identities.map { identity in
            GatewayShard(identity: identity, token: token, intents: configuration.intents.rawValue,
                discovery: discovery, transport: transport, clock: clock, leases: leases,
                startup: startup, configuration: configuration.shard, commandCoordinator: authority.commands, intervals: intervals)
        }
        phase = .running
        DiscordLog.makeLogger("client.lifecycle").info("Client shards prepared", metadata: ["dk.event": "client.shards.prepared", "dk.shards": .stringConvertible(shards.count)])
        return try GatewayBot(shards: shards, maximumShards: configuration.maximumShards)
    }

    /// Drains each bounded raw batch in shard order, queues trusted interaction dispatches before
    /// optional state projection, then publishes independent public broadcast copies. The package-only
    /// interaction receiver can enqueue bounded input only; arbitrary handlers and HTTP response work
    /// belong to a separately supervised dispatcher. Public hub publication never calls this receiver.
    /// - Parameter shard: This run's exclusive raw queue consumer; raw ownership is never transferred.
    /// - Throws: Cancellation, raw ingestion/queue failures, the exact private delivery failure, or a
    ///   closed private-receiver/projection failure in serial mode. A failed event is not published or replayed. Actor suspension
    ///   permits other shards to progress; heartbeat/control receive remains owned by the shard.
    private func ingest(_ shard: GatewayShard<C, Leases>) async throws {
        if interactionIntakeMode == .split { try await ingestSplit(shard); return }
        DiscordLog.makeLogger("client.ingestion").trace("Shard ingestion started", metadata: ["dk.event": "client.ingestion.started"])
        defer { DiscordLog.makeLogger("client.ingestion").trace("Shard ingestion stopped", metadata: ["dk.event": "client.ingestion.stopped"]) }
        while let batch = try await shard.nextEvents(maximum: configuration.ingestionBatchSize) {
            DiscordLog.makeLogger("client.ingestion").trace("Raw Gateway event batch received", metadata: ["dk.event": "client.ingestion.batch_received", "dk.events": .stringConvertible(batch.count)])
            for event in batch {
                let interval = intervals?.begin(.clientLifecycle, stage: .ingestion, parent: lifecycleContext)
                do { try Task.checkCancellation() }
                catch { interval?.end(.cancelled); throw CancellationError() }
                if event.opcode == 0, event.name == "INTERACTION_CREATE" {
                    DiscordLog.makeLogger("client.ingestion").trace("Offering trusted interaction to private receiver", metadata: ["dk.event": "client.ingestion.interaction_offered", "dk.receiver_present": .stringConvertible(interactionHandler != nil)])
                    do {
                        if let interactionHandler {
                            try await interactionHandler(event)
                            increment(&privateOffers)
                        }
                    }
                    catch is CancellationError { interval?.end(.cancelled); throw CancellationError() }
                    catch let failure as GatewayEventDeliveryFailure {
                        increment(&privateDeliveryFailures)
                        DiscordLog.makeLogger("client.ingestion").error("Private Gateway delivery lost continuity", metadata: ["dk.event": "client.private_delivery.failed", "dk.stage": "private_delivery"])
                        interval?.end(.failed)
                        throw failure
                    } catch {
                        increment(&privateDeliveryFailures)
                        DiscordLog.makeLogger("client.ingestion").error("Private Gateway receiver failed", metadata: ["dk.event": "client.private_receiver.failed", "dk.stage": "private_delivery"])
                        interval?.end(.failed)
                        throw ClientFailure.privateReceiverFailed
                    }
                }
                DiscordLog.makeLogger("client.ingestion").trace("Projecting Gateway event before publication", metadata: ["dk.event": "client.ingestion.projecting"])
                let reducerStarted = clock.now
                do { try await project(event) }
                catch is CancellationError { interval?.end(.cancelled); throw CancellationError() }
                catch {
                    increment(&projectionFailures)
                    DiscordLog.makeLogger("client.ingestion").error("Client event projection failed", metadata: ["dk.event": "client.projection.failed", "dk.stage": "projection"])
                    interval?.end(.failed)
                    throw OrderedProjectionFailure.projectionFailed
                }
                let reducerDuration = reducerStarted.duration(to: clock.now)
                lastReducerDuration = reducerDuration >= .zero ? reducerDuration : nil
                DiscordLog.makeLogger("client.ingestion").trace("Gateway event projection completed", metadata: ["dk.event": "client.ingestion.projected"])
                do { try Task.checkCancellation() }
                catch { interval?.end(.cancelled); throw CancellationError() }
                let publication = await events.publish(event)
                increment(&publicPublications)
                if publication.terminated > 0 { increment(&publicSubscriberOverflows) }
                interval?.end()
                if localReadyInterval != nil, event.opcode == 0 {
                    if event.name == "READY" { readyShards.insert(event.shard.index) }
                    if readyShards.count == shards.count, await snapshot().ready {
                        localReadyInterval?.end(); localReadyInterval = nil
                    }
                }
                DiscordLog.makeLogger("client.ingestion").trace("Gateway event broadcast publication completed", metadata: ["dk.event": "client.ingestion.published"])
            }
        }
    }

    /// Supervises exactly one raw intake child and one ordered public projection child for this shard.
    /// - Parameter shard: Sole socket-owned raw queue source for this opted-in client run.
    /// - Throws: Original private transfer/queue failure, sanitized projection failure or cancellation
    ///   after both children and the queue's bounded retention have closed.
    private func ingestSplit(_ shard: GatewayShard<C, Leases>) async throws {
        let queue = OrderedProjectionQueue(maximumEvents: configuration.shard.maximumBufferedEvents,
                                           maximumBytes: configuration.shard.maximumBufferedBytes)
        orderedQueues[shard.identity.index] = queue
        defer { orderedQueues.removeValue(forKey: shard.identity.index) }
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await self.offerSplitEvents(from: shard, into: queue) }
            group.addTask { try await self.publishSplitEvents(from: queue) }
            do {
                while let _ = try await group.next() { }
                await queue.close()
            } catch {
                var failure: any Error = error
                await queue.close()
                group.cancelAll()
                while !group.isEmpty {
                    do { _ = try await group.next() }
                    catch { if failure is CancellationError { failure = error } }
                }
                throw failure
            }
        }
    }

    /// Transfers one raw event at a time, reserving ordered retention before any private offer.
    /// - Parameters:
    ///   - shard: This child owns its only `nextEvents` consumer.
    ///   - queue: Additional same-sized ordered projection allocation.
    /// - Throws: Raw, ordered-transfer, trusted private receiver or cancellation failure.
    private func offerSplitEvents(from shard: GatewayShard<C, Leases>, into queue: OrderedProjectionQueue) async throws {
        do {
            while let batch = try await shard.nextEvents(maximum: 1) {
                guard let event = batch.first else { continue }
                try Task.checkCancellation()
                let ordinal = try await queue.reserve(event)
                try Task.checkCancellation()
                if event.opcode == 0, event.name == "INTERACTION_CREATE" {
                    if event.readyAtReceipt == true, let interactionHandler {
                        let generation = event.socketGeneration
                        let admission = GatewayProjectionAdmission(requiredPredecessor: ordinal - 1) {
                            let progress = await queue.progress()
                            let ready = await shard.isReadyGeneration(generation)
                            let stillLive = await queue.progress()
                            return (stillLive.completed, progress.valid && stillLive.valid && ready)
                        }
                        do {
                            try await interactionHandler(event.forPrivateAdmission(admission))
                            increment(&privateOffers)
                        }
                        catch is CancellationError { throw CancellationError() }
                        catch let failure as GatewayEventDeliveryFailure {
                            increment(&privateDeliveryFailures)
                            DiscordLog.makeLogger("client.ingestion").error("Private Gateway delivery lost continuity", metadata: ["dk.event": "client.private_delivery.failed", "dk.stage": "private_delivery"])
                            throw failure
                        } catch {
                            increment(&privateDeliveryFailures)
                            DiscordLog.makeLogger("client.ingestion").error("Private Gateway receiver failed", metadata: ["dk.event": "client.private_receiver.failed", "dk.stage": "private_delivery"])
                            throw ClientFailure.privateReceiverFailed
                        }
                    } else if event.readyAtReceipt == false {
                        DiscordLog.makeLogger("client.ingestion").notice("Recovery interaction is projection-only", metadata: [
                            "dk.event": "client.ingestion.recovery_projection_only",
                            "dk.reason": "recoveryAgeUnknown"])
                    }
                }
                try Task.checkCancellation()
                try await queue.commit(ordinal)
            }
            await queue.finishInput()
        } catch OrderedProjectionFailure.closed where Task.isCancelled {
            throw CancellationError()
        } catch let failure as OrderedProjectionFailure {
            increment(&orderedTransferFailures)
            DiscordLog.makeLogger("client.ingestion").error("Ordered Gateway transfer failed", metadata: [
                "dk.event": "client.transfer.failed", "dk.stage": "transfer"])
            throw failure
        }
    }

    /// Drains committed events in arrival order and publishes copies with no private authority.
    /// - Parameter queue: Per-shard ordered transfer owned by the split supervisor.
    /// - Throws: Sanitized projection, queue ownership or cancellation failure.
    private func publishSplitEvents(from queue: OrderedProjectionQueue) async throws {
        while let item = try await queue.nextCommitted() {
            let interval = intervals?.begin(.clientLifecycle, stage: .ingestion, parent: lifecycleContext)
            do {
                try Task.checkCancellation()
                let reducerStarted = clock.now
                do { try await project(item.event) }
                catch is CancellationError { throw CancellationError() }
                catch {
                    increment(&projectionFailures)
                    DiscordLog.makeLogger("client.ingestion").error("Client event projection failed", metadata: [
                        "dk.event": "client.projection.failed", "dk.stage": "projection"])
                    throw OrderedProjectionFailure.projectionFailed
                }
                let reducerDuration = reducerStarted.duration(to: clock.now)
                lastReducerDuration = reducerDuration >= .zero ? reducerDuration : nil
                try Task.checkCancellation()
                try await queue.beginPublication(item.ordinal)
                let publication = await events.publish(item.event.forPublicPublication())
                increment(&publicPublications)
                if publication.terminated > 0 { increment(&publicSubscriberOverflows) }
                try await queue.complete(item.ordinal)
                interval?.end()
                if localReadyInterval != nil, item.event.opcode == 0 {
                    if item.event.name == "READY" { readyShards.insert(item.event.shard.index) }
                    if readyShards.count == shards.count, await snapshot().ready {
                        localReadyInterval?.end(); localReadyInterval = nil
                    }
                }
            } catch OrderedProjectionFailure.closed where Task.isCancelled {
                interval?.end(.cancelled)
                throw CancellationError()
            } catch is CancellationError {
                interval?.end(.cancelled)
                throw CancellationError()
            } catch {
                interval?.end(.failed)
                throw error
            }
        }
    }

    /// Requests simultaneous bounded shard drains; group scope awaits connection cleanup.
    private func stopShards() async {
        DiscordLog.makeLogger("client.lifecycle").trace("Stopping owned shards", metadata: ["dk.event": "client.shards.stopping", "dk.shards": .stringConvertible(shards.count)])
        await withTaskGroup(of: Void.self) { group in
            for shard in shards { group.addTask { await shard.stop() } }
        }
        DiscordLog.makeLogger("client.lifecycle").trace("Owned shard stop requests joined", metadata: ["dk.event": "client.shards.stopped"])
    }

    /// Releases the private interaction receiver and transfers optional dependency cleanup exactly
    /// once before its suspension point. Running clients call this only after ingestion children join;
    /// pre-run shutdown drops the idle receiver without discovering, leasing or retaining its catalog.
    private func cleanupOnce() async {
        guard !cleaned else { return }
        cleaned = true
        DiscordLog.makeLogger("client.lifecycle").trace("Releasing trusted receiver and owned dependencies", metadata: ["dk.event": "client.cleanup.dependencies_releasing"])
        interactionHandler = nil
        await cleanup()
        DiscordLog.makeLogger("client.lifecycle").trace("Owned dependency cleanup completed", metadata: ["dk.event": "client.cleanup.dependencies_released"])
    }

    /// Classifies only the local owner's unchanged result, without examining dependency text.
    /// - Parameter error: Terminal failure after the measured boundary's existing cleanup.
    /// - Returns: Cancellation for known cancellation; definite failure for all other errors.
    private static func intervalOutcome(_ error: any Error) -> DiscordIntervalOutcome {
        error is CancellationError ? .cancelled : .failed
    }

    /// Starts one explicitly owned completion waiter when run/shutdown begins, never at construction.
    /// It owns no payload or user work and is awaited by run and every shutdown caller, including
    /// cancelled callers. This avoids allowing one cancelled AsyncStream iterator to release others.
    private func startCompletionWait() {
        guard completionWait == nil else { return }
        let stream = completion.stream
        completionWait = Task { for await _ in stream {} }
    }
}
