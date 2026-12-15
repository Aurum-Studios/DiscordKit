// File: Tests/DiscordBotDSLTests/GatewayDeadlineTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordGateway
@testable import DiscordHTTP
import DiscordInteractions
import DiscordModels
import DiscordTestSupport
import Foundation
import Testing
@testable import DiscordBotDSL

/// Finite deadline-policy and initial-credit boundaries without network or live credentials.
@Suite("Gateway deadline admission", .timeLimit(.minutes(1)))
struct GatewayDeadlineTests {
    /// One shared rate store reserves a physical control grant while its ordinary lane is full.
    /// - Throws: Invalid protected policy, unexpected store admission or release failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func sharedStoreProtectsInitialLane() async throws {
        let clock = ManualClock()
        let policy = try SchedulingPolicy(maximumConcurrentRequests: 2, reservedInitialRequests: 1)
        let store = InProcessRateLimitStore<ManualClock.Instant>(policy: policy)
        let ordinaryOwner = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let callbackOwner = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let ordinaryRequest = RateLimitRequest(identity: RateLimitIdentity(), route: "GET /ordinary-held",
            usesGlobalLimit: false)
        let ordinary = try await ordinaryOwner.acquire(ordinaryRequest)
        #expect(await store.snapshot().activeCount == 1)
        let blockedOrdinary = RateLimitRequest(identity: RateLimitIdentity(), route: "GET /ordinary-second",
            usesGlobalLimit: false)
        let second = try await store.reserve(blockedOrdinary, now: clock.now)
        if case .retry = second { } else { Issue.record("Reserved control lane admitted a second ordinary grant") }
        var control = RateLimitRequest(identity: RateLimitIdentity(), route: "POST /initial-callback",
            usesGlobalLimit: false, schedulingClass: .control)
        control.isInitialCallback = true
        let callback = try await callbackOwner.acquire(control)
        #expect(await store.snapshot().activeCount == 2)
        try await callbackOwner.release(callback, outcome: .notSent)
        try await ordinaryOwner.release(ordinary, outcome: .notSent)
        #expect(await store.snapshot().activeCount == 0)
        await callbackOwner.close()
        await ordinaryOwner.close()
    }

    /// The production effect fence rejects equality at both original protocol horizons.
    /// - Parameter confirmed: True tests a confirmed defer and token cutoff; false tests a pending initial callback.
    /// - Throws: Fixture input, callback, clock or unexpected admission failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func executionFenceUsesOriginalHorizon(confirmed: Bool) async throws {
        let clock = ManualClock()
        let interaction = try Self.interaction()
        let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway,
            clock: InteractionClock(clock), sink: InteractionResponseSink(initial: { _, _ in }),
            admission: try InteractionAcknowledgementAdmission(), receivedAt: .zero)
        if confirmed { try await responder.deferResponse() }
        let lifetime = GatewayInvocationLifetime()
        let progress = GatewayProjectionAdmission(requiredPredecessor: 0, observe: { (0, true) })
        let check = GatewayInteractionAdapter<ManualClock>.executionAdmission(clock: InteractionClock(clock),
            receivedAt: .zero, progress: progress, responder: responder, lifetime: lifetime)
        let context = try InteractionContext(interaction: interaction, deliveryMode: .gateway,
            responder: responder, executionAdmission: check)
        let horizon: Duration = confirmed ? .seconds(900) : .seconds(3)
        try clock.advance(by: horizon - .nanoseconds(1))
        try await context.checkExecutionAdmission()
        try clock.advance(by: .nanoseconds(1))
        if confirmed {
            await #expect(throws: InteractionLifecycleError.tokenExpired) {
                try await context.checkExecutionAdmission()
            }
        } else {
            await #expect(throws: GatewayInteractionFailure.expiredBeforeExecution) {
                try await context.checkExecutionAdmission()
            }
        }
        lifetime.finish()
        #expect(clock.pendingSleepCount == 0)
    }

    /// Original predecessor and generation validity are re-read after suspension and escaped contexts close.
    /// - Throws: Fixture input or unexpected admission failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func executionFenceRequiresLivePrivateProgress() async throws {
        let clock = ManualClock(), validity = DeadlineProgress()
        let interaction = try Self.interaction()
        let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway,
            clock: InteractionClock(clock), sink: InteractionResponseSink(initial: { _, _ in }),
            admission: try InteractionAcknowledgementAdmission(), receivedAt: .zero)
        let lifetime = GatewayInvocationLifetime()
        let progress = GatewayProjectionAdmission(requiredPredecessor: 1,
            observe: { await validity.snapshot() })
        let check = GatewayInteractionAdapter<ManualClock>.executionAdmission(clock: InteractionClock(clock),
            receivedAt: .zero, progress: progress, responder: responder, lifetime: lifetime)
        let context = try InteractionContext(interaction: interaction, deliveryMode: .gateway,
            responder: responder, executionAdmission: check)
        await #expect(throws: GatewayInteractionFailure.invalidGeneration) {
            try await context.checkExecutionAdmission()
        }
        await validity.complete()
        try await context.checkExecutionAdmission()
        await validity.invalidate()
        await #expect(throws: GatewayInteractionFailure.invalidGeneration) {
            try await context.checkExecutionAdmission()
        }
        lifetime.finish()
        await #expect(throws: CancellationError.self) {
            try await context.checkExecutionAdmission()
        }
    }

    /// Invalid limits fail before construction and a confirmed/released ticket is returned once.
    /// - Throws: Unexpected policy construction or bounded claim failure.
    @Test func initialLimitAndRepeatedRelease() async throws {
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try GatewayInteractionDeadlinePolicy(maximumInitialHandlers: 0)
        }
        let policy = try GatewayInteractionDeadlinePolicy(maximumInitialHandlers: 1)
        #expect(policy.maximumInitialHandlers == 1)
        let tickets = GatewayInitialHandlerTickets(maximum: policy.maximumInitialHandlers)
        let first = try #require(await tickets.reserve())
        #expect(await tickets.reserve() == nil)
        #expect(await tickets.count() == 1)
        await tickets.release(first)
        await tickets.release(first)
        #expect(await tickets.count() == 0)
        let second = try #require(await tickets.reserve())
        #expect(second != first)
        await tickets.release(second)
        #expect(await tickets.count() == 0)
    }

    /// An escaped invocation cannot regain effect admission after its owner finishes.
    @Test func completedInvocationCannotReopen() {
        let lifetime = GatewayInvocationLifetime()
        #expect(lifetime.isLive())
        lifetime.finish()
        lifetime.finish()
        #expect(!lifetime.isLive())
    }

    /// Parses a complete synthetic command without a live credential or network dependency.
    /// - Returns: Immutable model for a package-owned responder fixture.
    /// - Throws: Unexpected model validation failure.
    private static func interaction() throws -> Interaction {
        let json = #"{"id":"1","application_id":"9","type":2,"token":"offline-deadline","version":1,"data":{"id":"3","name":"probe","type":1},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1048576}"#
        return try Interaction(data: Data(json.utf8))
    }
}

/// Isolated generation and ordered-projection progress for the production admission checker.
private actor DeadlineProgress {
    private var completed: UInt64 = 0
    private var valid = true

    /// Marks the required predecessor complete without changing the generation.
    func complete() { completed = 1 }

    /// Invalidates the old generation after a simulated reconnect.
    func invalidate() { valid = false }

    /// Reads both bounded proof fields atomically from this fixture owner.
    /// - Returns: Current completed ordinal and generation validity.
    func snapshot() -> (completed: UInt64, valid: Bool) { (completed, valid) }
}
