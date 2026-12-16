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
import Testing
@testable import DiscordBotDSL

/// Exercises public, bounded progress evidence with finite offline authorities.
@Suite("Bot progress", .timeLimit(.minutes(1)))
struct BotProgressTests {
    /// The first missing private-queue transition remains visible after an earlier accepted receipt.
    /// - Throws: Unexpected fixture construction, trusted admission, or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func firstMissingTransitionIsVisible() async throws {
        let clock = ManualClock()
        let transport = try ScriptedHTTPTransport(steps: [])
        let rest = RESTClient(credential: .bot(try BotToken("progress-sentinel")), identity: .init(),
            transport: transport, coordinator: RateLimitCoordinator(clock: clock), clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { _ in rest }, continuationServices: { _ in ServiceContext(rest: rest) })
        let commands = try CommandCompilation.compile(ExistingCommandFamily(id: "t28-progress"))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: commands,
            services: services, clock: clock, admission: InteractionAcknowledgementAdmission(),
            maximumPendingInteractions: 1)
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
        #expect(missed.interactionReceipts == 2)
        #expect(missed.privateOffers == 1)
        #expect(missed.lastSuccessfulTransition == .privateOffer)
        #expect(missed.lastFailureStage == .privateOffer)
        #expect(missed.lastFailure == .privateQueueOverflow)
        #expect(missed.stageSuccesses[.interactionReceipt] == 2)
        #expect(missed.stageSuccesses[.privateOffer] == 1)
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
        #expect(active.oldestActiveAge == .seconds(5))
        #expect(active.internalObservationLoss == 1)
        ledger.recordRetries(.initial, additional: UInt64.max)
        ledger.recordRetries(.initial, additional: 1)
        ledger.endEffect(.initial, id: first, outcome: .confirmed, at: .seconds(6))
        ledger.endEffect(.followup, id: second, outcome: .uncertain, at: .seconds(6))
        let terminal = ledger.snapshot(at: .seconds(8))
        #expect(terminal.oldestActiveAge == nil)
        #expect(terminal.effects[.initial]?.attempted == 1)
        #expect(terminal.effects[.initial]?.confirmed == 1)
        #expect(terminal.effects[.initial]?.retries == UInt64.max)
        #expect(terminal.effects[.followup]?.attempted == 1)
        #expect(terminal.effects[.followup]?.uncertain == 1)
        #expect(terminal.stageSuccesses[.initialResponse] == 1)
    }
}
