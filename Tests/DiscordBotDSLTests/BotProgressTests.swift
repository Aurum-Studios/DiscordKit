// File: Tests/DiscordBotDSLTests/BotProgressTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordDSL
@testable import DiscordGateway
import DiscordHTTP
import DiscordInteractions
import DiscordLogging
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordBotDSL

/// One-entry synchronous sink that counts rather than retaining overflowing endpoints.
private final class BoundedProgressSink: @unchecked Sendable {
    private let lock = NSLock()
    private var entries = 0
    private var losses: UInt64 = 0

    /// Retains the first safe endpoint and saturates a loss count for subsequent endpoints.
    /// - Parameter event: Content-free interval endpoint; no payload is inspected.
    func record(_ event: DiscordIntervalEvent) {
        lock.withLock {
            if entries == 0 { entries = 1 }
            else if losses < UInt64.max { losses += 1 }
        }
    }

    /// Reads the caller-owned sink loss without the observed actor or a worker task.
    var dropped: UInt64 { lock.withLock { losses } }
}

/// Counts whether diagnostic sampling accidentally constructs a token-scoped client.
private final class ProgressFactoryCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    /// Counts one forbidden diagnostic-time factory invocation.
    func record() { lock.withLock { value += 1 } }

    /// Reads total factory use without exposing token or request values.
    var count: Int { lock.withLock { value } }
}

/// Exercises public, bounded progress evidence with finite offline authorities.
@Suite("Bot progress", .timeLimit(.minutes(1)))
struct BotProgressTests {
    /// The first missing private-queue transition remains visible after an earlier accepted receipt.
    /// - Throws: Unexpected fixture construction, trusted admission, or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func firstMissingTransitionIsVisible(withObservation: Bool) async throws {
        let clock = ManualClock()
        let sink = BoundedProgressSink()
        let timing = DiscordIntervalTiming(clockDomain: 28, sink: sink.record, now: { .zero },
            droppedObservations: { sink.dropped })
        let transport = try ScriptedHTTPTransport(steps: [])
        let rest = RESTClient(credential: .bot(try BotToken("progress-sentinel")), identity: .init(),
            transport: transport, coordinator: RateLimitCoordinator(clock: clock), clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { _ in rest }, continuationServices: { _ in ServiceContext(rest: rest) })
        let commands = try CommandCompilation.compile(ExistingCommandFamily(id: "t28-progress"))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: commands,
            services: services, clock: clock, admission: InteractionAcknowledgementAdmission(),
            maximumPendingInteractions: 1, intervals: withObservation ? timing : nil)
        if withObservation {
            let interval = timing.begin(.interactionResponse, stage: .operation)
            interval.end()
            #expect(sink.dropped == 1)
        }
        let client = DiscordClient(token: try BotToken("progress-sentinel"),
            configuration: try .init(intents: []), services: ServiceContext(rest: rest),
            transport: ScriptedWebSocketTransport(connection: try ScriptedWebSocketConnection(incoming: [])),
            clock: clock, leases: try InProcessShardLeaseStore(clock: clock, maximumLeases: 1),
            authority: try ClientAuthority(botID: .init(rawValue: 42), clock: clock,
                budget: try ClientResourceBudget()), events: GatewayEventHub(configuration: try .init()))
        try await adapter.prepare(client: client)
        let envelope = try GatewayEnvelope(.text(#"{"op":0,"s":1,"t":"INTERACTION_CREATE","d":null}"#),
            maximumBytes: 1_048_576)
        let trusted = GatewayEvent(shard: try .init(botID: .init(rawValue: 42), topologyGeneration: 0,
            index: 0, count: 1), envelope: envelope, receiptAge: { .zero })
        let logs = LogRecorder(maximumEntries: 16)
        try await DiscordLog.$loggerFactory.withValue({ logs.makeLogger($0) }) {
            try await adapter.receive(trusted)
            await #expect(throws: GatewayEventDeliveryFailure.resynchronizationRequired) {
                try await adapter.receive(trusted)
            }
        }
        let missed = await adapter.progressSnapshot()
        #expect(missed.privateBufferedEvents == 0)
        #expect(missed.privateSubscriptions == 1)
        #expect(missed.interactionReceipts == 2)
        #expect(missed.privateOffers == 1)
        #expect(missed.lastSuccessfulTransition == .privateOffer)
        #expect(missed.lastFailureStage == .privateOffer)
        #expect(missed.lastFailure == .privateQueueOverflow)
        #expect(missed.stageSuccesses[.interactionReceipt] == 2)
        #expect(missed.stageSuccesses[.privateOffer] == 1)
        #expect(missed.diagnosticLoss == (withObservation ? 1 : nil))
        #expect(missed.admission?.attempted == 2 && missed.admission?.queued == 0)
        #expect(missed.admission?.dropped == 1 && missed.admission?.refused == 0)
        #expect(logs.entries.contains { $0.metadata["dk.event"] == "bot_dsl.interactions.delivery_failed"
            && $0.metadata["dk.last_successful_stage"] == "private_offer" })
        let next = await adapter.progressSnapshot()
        #expect(next.sampleSequence == missed.sampleSequence + 1)
        #expect(next.eventSequence == missed.eventSequence)
        #expect(next.firstMissingStage == .privateOffer && next.firstMissingReason == .privateQueueOverflow)
        async let concurrentA = adapter.progressSnapshot()
        async let concurrentB = adapter.progressSnapshot()
        let samples = await [concurrentA, concurrentB]
        #expect(samples[0].sampleSequence != samples[1].sampleSequence)
        await adapter.cancel()
        let stopped = await adapter.progressSnapshot()
        #expect(stopped.privateSubscriptions == 0)
        await client.shutdown()
    }

    /// Active effect ages use one monotonic origin, while a full fixed ledger loses only age detail.
    /// Terminal certainty remains one logical outcome per attempt and retry counts saturate.
    @Test func boundedEffectLedgerAndClockAdvance() {
        let ledger = BotProgressLedger(maximumActive: 1)
        let first = ledger.beginEffect(.initial, at: .zero)
        let second = ledger.beginEffect(.followup, at: .seconds(1))
        #expect(first != nil && second == nil)
        let active = ledger.snapshot(at: .seconds(5))
        #expect(active.oldestActiveAge == nil)
        #expect(active.internalObservationLoss == 1)
        #expect(active.activeEffects == 2)
        ledger.recordRetries(.initial, additional: UInt64.max)
        ledger.recordRetries(.initial, additional: 1)
        ledger.beginRefusal()
        #expect(ledger.snapshot(at: .seconds(5)).refusalActive == 1)
        ledger.endRefusal()
        ledger.drop(expired: true)
        ledger.endEffect(.initial, id: first, outcome: .confirmed, at: .seconds(6))
        let untrackedOnly = ledger.snapshot(at: .seconds(7))
        #expect(untrackedOnly.activeEffects == 1 && untrackedOnly.oldestActiveAge == nil)
        ledger.endEffect(.followup, id: second, outcome: .uncertain, at: .seconds(6))
        let terminal = ledger.snapshot(at: .seconds(8))
        #expect(terminal.activeEffects == 0 && terminal.oldestActiveAge == nil)
        #expect(terminal.effects[.initial]?.attempted == 1)
        #expect(terminal.effects[.initial]?.confirmed == 1)
        #expect(terminal.effects[.initial]?.retries == UInt64.max)
        #expect(terminal.effects[.followup]?.attempted == 1)
        #expect(terminal.effects[.followup]?.uncertain == 1)
        #expect(terminal.stageSuccesses[.initialResponse] == 1)
        #expect(terminal.refused == 1 && terminal.refusalActive == 0)
        #expect(terminal.dropped == 1 && terminal.expiredBeforeEntry == 1)
    }

    /// A confirmed handler releases initial capacity while retaining exactly one post-response owner.
    /// Competing reservation and repeated confirmation/release never double-count the same ticket.
    @Test func confirmedHandlerPhasesAreExact() async throws {
        let tickets = GatewayInitialHandlerTickets(maximum: 1)
        let first = try #require(await tickets.reserve())
        let admitted = await tickets.snapshot()
        #expect(admitted.pre == 1 && admitted.post == 0)
        await tickets.confirm(first)
        await tickets.confirm(first)
        let confirmed = await tickets.snapshot()
        #expect(confirmed.pre == 0 && confirmed.post == 1)
        let second = try #require(await tickets.reserve())
        let competing = await tickets.snapshot()
        #expect(competing.pre == 1 && competing.post == 1)
        #expect(await tickets.reserve() == nil)
        await tickets.release(first)
        let afterFirst = await tickets.snapshot()
        #expect(afterFirst.pre == 1 && afterFirst.post == 0)
        await tickets.release(second)
        await tickets.release(second)
        let joined = await tickets.snapshot()
        #expect(joined.pre == 0 && joined.post == 0)
    }

    /// Ordinary, initial and continuation rate authorities are sampled independently without token factories.
    /// - Throws: Unexpected finite authority, catalog or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func separateHTTPAuthoritiesRemainSeparate() async throws {
        let clock = ManualClock(), calls = ProgressFactoryCalls()
        let ordinary = RateLimitCoordinator(clock: clock)
        let initial = RateLimitCoordinator(clock: clock)
        let continuation = RateLimitCoordinator(clock: clock)
        let transport = try ScriptedHTTPTransport(steps: [])
        let rest = RESTClient(credential: .bot(try BotToken("progress-authority-sentinel")),
            identity: .init(), transport: transport, coordinator: ordinary, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { _ in calls.record(); return rest },
            continuationServices: { _ in calls.record(); return ServiceContext(rest: rest) },
            initialScheduling: { await initial.snapshot() },
            continuationScheduling: { await continuation.snapshot() },
            ordinaryPool: { BotHTTPPoolSnapshot(activeConnections: 0, idleConnections: 1) },
            initialPool: { BotHTTPPoolSnapshot(activeConnections: 2, idleConnections: 0) },
            continuationPool: { BotHTTPPoolSnapshot(activeConnections: 3, idleConnections: 4) })
        let commands = try CommandCompilation.compile(ExistingCommandFamily(id: "t28-authorities"))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: commands,
            services: services, clock: clock, admission: InteractionAcknowledgementAdmission())
        let initialGrant = try await initial.acquire(RateLimitRequest(identity: .init(),
            route: "GET /initial", usesGlobalLimit: false))
        let firstContinuation = try await continuation.acquire(RateLimitRequest(identity: .init(),
            route: "GET /continuation-one", usesGlobalLimit: false))
        let secondContinuation = try await continuation.acquire(RateLimitRequest(identity: .init(),
            route: "GET /continuation-two", usesGlobalLimit: false))
        let sample = await adapter.progressSnapshot()
        #expect(sample.scheduling?.activeCount == 0)
        #expect(sample.initialScheduling?.activeCount == 1)
        #expect(sample.continuationScheduling?.activeCount == 2)
        #expect(sample.initialScheduling?.maximumPartitionOccupancy != nil)
        #expect(sample.continuationScheduling?.maximumPartitionOccupancy != nil)
        #expect(sample.ordinaryPool == BotHTTPPoolSnapshot(activeConnections: 0, idleConnections: 1))
        #expect(sample.initialPool == BotHTTPPoolSnapshot(activeConnections: 2, idleConnections: 0))
        #expect(sample.continuationPool == BotHTTPPoolSnapshot(activeConnections: 3, idleConnections: 4))
        #expect(BotHTTPPoolSnapshot(activeConnections: -1, idleConnections: 0) == nil)
        let sends = await transport.executionCount
        #expect(calls.count == 0 && sends == 0)
        try await initial.release(initialGrant, outcome: .notSent)
        try await continuation.release(firstContinuation, outcome: .notSent)
        try await continuation.release(secondContinuation, outcome: .notSent)
        await initial.close(); await continuation.close(); await ordinary.close()
    }
}
