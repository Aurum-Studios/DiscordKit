// File: Tests/DiscordBotDSLTests/GatewayBusyResponseTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordDSL
import DiscordHTTP
import DiscordInteractions
import DiscordLogging
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordBotDSL
@testable import DiscordGateway

/// Exercises opt-in busy replies through the real offline Gateway socket and HTTP owners.
@Suite("Gateway busy response", .timeLimit(.minutes(1)))
struct GatewayBusyResponseTests {
    /// Selects the normal gate that is saturated by the four held commands.
    enum Pressure: CaseIterable, Sendable {
        /// Four occupied local slots with one aggregate permit still available.
        case local
        /// Four occupied aggregate permits with one local dispatcher slot still available.
        case shared

        /// Bounds normal handler tasks without including the single refusal task.
        var localLimit: Int { self == .local ? 4 : 5 }
        /// Bounds shared normal work without including the single refusal task.
        var sharedLimit: Int { self == .shared ? 4 : 5 }
    }

    /// Selects one alternate input for the saturated fifth arrival.
    enum FifthInput: Equatable, Sendable {
        /// An ordinary slash command eligible for a busy reply.
        case command
        /// A valid focused autocomplete interaction that keeps its normal route.
        case autocomplete
        /// A well-formed future interaction kind with no current command response family.
        case unknown
        /// A complete interaction owned by a different application.
        case wrongApplication
        /// A trusted dispatch whose interaction body has no mandatory fields.
        case malformed
        /// One user or message menu invocation with the specified target and options shape.
        case contextMenu(ApplicationCommandType, MenuPayload)
    }

    /// Context-menu shape variants that otherwise have a valid route key and application identity.
    enum MenuPayload: Equatable, Sendable {
        /// A decimal target identifier and no command options.
        case valid
        /// No target identifier field.
        case missingTarget
        /// An explicitly null target identifier.
        case nullTarget
        /// A valid target identifier with an unexpected slash-style option.
        case unexpectedOptions
    }

    /// How a callback is interrupted while waiting for REST ordering.
    enum BeforeSubmission: CaseIterable, Sendable {
        /// Stop joins the parked callback without transmitting it.
        case stop
        /// The original receipt deadline expires with the mutation partition still held.
        case expiry
    }

    /// The fifth cross-guild command gets one private response while the first four remain held.
    /// A sixth arrival cannot queue behind it, and a later seventh command can execute normally.
    /// - Parameter pressure: The independently saturated normal admission gate.
    /// - Throws: Fixture failures or unexpected transport or runtime failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: Pressure.allCases)
    func privateReplyUsesOneIndependentSlot(_ pressure: Pressure) async throws {
        let fixture = try BusyFixture(pressure: pressure)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            #expect(await fixture.authority.snapshot().activeHandlers == 4)
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()

            fixture.socket.allowSixth.open()
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.capacityExceeded])
            #expect(await fixture.initialHTTP.executionCount == 1)
            #expect(await fixture.authority.snapshot().activeHandlers == 4)
            #expect(await fixture.authority.snapshot().waitingHandlers == 0)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])

            fixture.releaseHTTP.open()
            try await fixture.evidence.twoDispositions.wait()
            #expect(fixture.evidence.outcomes == [.capacityExceeded, .responded])
            #expect(await fixture.authority.snapshot().activeHandlers == 4)

            fixture.releaseNormal.open()
            while await fixture.authority.snapshot().activeHandlers != 0 {
                try Task.checkCancellation()
                await Task.yield()
            }
            fixture.socket.allowSeventh.open()
            try await fixture.evidence.seventhRouted.wait()
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 7])
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// Four confirmed deferrals keep their application tasks, while a fifth command needs one prompt refusal.
    /// - Throws: Scripted callback or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func fifthCommandWithFourDeferredOwners() async throws {
        let fixture = try BusyFixture(pressure: .local, enableBusy: false, deferFirstFour: true,
            deadlineMode: true)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            #expect(await fixture.initialHTTP.executionCount == 4)
            #expect(await fixture.admission.snapshot().activeCount == 0)
            let prior = await fixture.adapter.progressSnapshot()
            let generation = try #require(prior.client?.shards.first?.socketGeneration)
            #expect(prior.client?.ready == true && prior.effects[.initial]?.confirmed == 4)
            #expect(prior.firstMissingStage == nil)
            fixture.releaseHTTP.open()
            fixture.socket.allowFifth.open()
            try await fixture.socket.fifthRead.wait()
            try await fixture.evidence.oneDeadline.wait()
            #expect(await fixture.initialHTTP.executionCount == 5)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .localHandlersFull, delivery: .responded)])
            let missed = await fixture.adapter.progressSnapshot()
            #expect(missed.client?.ready == true)
            #expect(missed.client?.shards.first?.socketGeneration == generation)
            #expect(missed.firstMissingStage == .admission && missed.firstMissingReason == .localHandlersFull)
            #expect(missed.admission?.routeStarts == 4 && missed.admission?.refused == 1)
        }
        await fixture.expectJoined()
    }

    /// A previous held projection cannot postpone the fifth command's one private refusal.
    /// - Throws: Scripted peer, projection or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func heldProjectionRefusesBeforeRoute() async throws {
        let priorEntered = TestBarrier(), priorRelease = TestBarrier()
        let fixture = try BusyFixture(pressure: .local, deferFirstFour: true, deadlineMode: true, project: { event in
            if event.name == "INTERACTION_CREATE", event.sequence == 5 {
                priorEntered.open()
                try await priorRelease.wait()
            }
        })
        defer { priorRelease.open() }
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            try await priorEntered.wait()
            #expect(await fixture.initialHTTP.executionCount == 4)
            #expect(await fixture.admission.snapshot().activeCount == 0)
            fixture.releaseHTTP.open()
            fixture.socket.allowFifth.open()
            try await fixture.socket.fifthRead.wait()
            try await fixture.evidence.oneDeadline.wait()
            #expect(await fixture.initialHTTP.executionCount == 5)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .predecessorIncomplete, delivery: .responded)])
        }
        await fixture.expectJoined()
    }

    /// The sixth command is counted unserved while the only refusal is held; a seventh routes after release.
    /// - Throws: Scripted callback or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineRefusalSlotIsSingleAndRecovers() async throws {
        let fixture = try BusyFixture(pressure: .local, deferFirstFour: true, deadlineMode: true)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.socket.allowSixth.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .localHandlersFull, delivery: nil)])
            #expect(await fixture.initialHTTP.executionCount == 5)
            fixture.releaseHTTP.open()
            try await fixture.evidence.twoDeadlines.wait()
            #expect(fixture.evidence.deadlineOutcomes.count == 2)
            #expect(fixture.evidence.deadlineOutcomes.contains { $0.delivery == nil })
            #expect(fixture.evidence.deadlineOutcomes.contains { $0.delivery == .responded })
            fixture.releaseNormal.open()
            fixture.socket.allowSeventh.open()
            try await fixture.evidence.seventhRouted.wait()
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 7])
        await fixture.expectJoined()
    }

    /// Shared FIFO admission refuses a fifth command with a spare local task slot.
    /// - Throws: Scripted callback or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineSharedCapacityUsesPrivateSlot() async throws {
        let fixture = try BusyFixture(pressure: .shared, deferFirstFour: true, deadlineMode: true,
            sharedLimit: 4)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            #expect(await fixture.initialHTTP.executionCount == 4)
            let prior = await fixture.adapter.progressSnapshot()
            let generation = try #require(prior.client?.shards.first?.socketGeneration)
            #expect(prior.client?.ready == true && prior.effects[.initial]?.confirmed == 4)
            #expect(prior.firstMissingStage == nil)
            fixture.releaseHTTP.open()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .sharedHandlersFull, delivery: .responded)])
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
            let missed = await fixture.adapter.progressSnapshot()
            #expect(missed.client?.ready == true)
            #expect(missed.client?.shards.first?.socketGeneration == generation)
            #expect(missed.firstMissingStage == .admission && missed.firstMissingReason == .sharedHandlersFull)
            #expect(missed.admission?.routeStarts == 4 && missed.admission?.refused == 1)
        }
        await fixture.expectJoined()
    }

    /// Router and initial-ticket exhaustion are separate immediate reasons after local/shared admission.
    /// - Parameter router: True fills the router with confirmed deferrals; false fills initial-only credits.
    /// - Throws: Scripted callback or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func deadlineInnerCapacityIsAtomic(router: Bool) async throws {
        let fixture = try BusyFixture(pressure: .shared, deferFirstFour: router, deadlineMode: true,
            routerLimit: router ? 4 : 64, sharedLimit: 8)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.releaseHTTP.open()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [GatewayInteractionDeadlineOutcome(
                reason: router ? .routerFull : .initialHandlersFull, delivery: .responded)])
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        }
        await fixture.expectJoined()
    }

    /// Full dispatcher metadata consumes one bounded input and reports no duplicate callback.
    /// - Throws: Scripted input or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineFullRetentionIsUnserved() async throws {
        let fixture = try BusyFixture(pressure: .local, deadlineMode: true, retainedEvents: 4)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .retainedCapacity, delivery: nil)])
            #expect(await fixture.initialHTTP.executionCount == 0)
        }
        await fixture.expectJoined()
    }

    /// Saturated autocomplete never acquires the command's generic busy message.
    /// - Throws: Scripted input or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineUnsupportedRefusalIsCounted() async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: .autocomplete, deadlineMode: true)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .localHandlersFull, delivery: nil)])
            #expect(await fixture.initialHTTP.executionCount == 0)
        }
        await fixture.expectJoined()
    }

    /// A well-formed future interaction is counted without command reply or business route entry.
    /// - Throws: Scripted input or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineUnknownKindIsUnserved() async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: .unknown, deadlineMode: true)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .unsupportedRefusal, delivery: nil)])
            #expect(await fixture.initialHTTP.executionCount == 0)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        }
        await fixture.expectJoined()
    }

    /// A started autocomplete owns its own response and Stop joins a blocked callback without a busy substitute.
    /// - Throws: Scripted callback or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineBlockedAutocompleteJoinsOnStop() async throws {
        let fixture = try BusyFixture(pressure: .local, deadlineMode: true,
            serializesPerShard: false, sendOnlyTwo: true, secondInput: .autocomplete)
        try await fixture.withRuntime {
            try await fixture.evidence.firstRouted.wait()
            try await fixture.evidence.httpEntered.wait()
            #expect(fixture.evidence.routes.sorted() == [1, 2])
            #expect(fixture.evidence.deadlineOutcomes.isEmpty)
            #expect(await fixture.initialHTTP.executionCount == 1)
            let held = await fixture.adapter.progressSnapshot()
            #expect(held.admission?.preResponseActive == 2)
            #expect(held.admission?.postResponseActive == 0)
        }
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// A receipt already at the exclusive three-second boundary cannot route or attempt a callback.
    /// - Throws: Scripted input or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineExpiredReceiptIsUnserved() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .expireBeforeDispatch, deadlineMode: true)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .expiredBeforeExecution, delivery: nil)])
            #expect(await fixture.initialHTTP.executionCount == 0)
            let expired = await fixture.adapter.progressSnapshot()
            #expect(expired.admission?.expiredBeforeEntry == 1 && expired.admission?.dropped == 1)
        }
        await fixture.expectJoined()
    }

    /// Authorization and middleware returning at or after the original cutoff start no business handler.
    /// - Parameters:
    ///   - middleware: True holds the terminal middleware path; false holds current authorization.
    ///   - offset: Nanoseconds relative to the exclusive three-second deadline.
    /// - Throws: Scripted policy, virtual clock or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true], [-1, 0, 1])
    func deadlinePolicyWaitRespectsCutoff(middleware: Bool, offset: Int) async throws {
        let entered = TestBarrier(), release = TestBarrier()
        let hold = BusyPolicyHold(stage: middleware ? .middleware : .authorization,
            entered: entered, release: release)
        let fixture = try BusyFixture(pressure: .shared, deadlineMode: true, sharedLimit: 8,
            policyHold: hold)
        fixture.releaseNormal.open()
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourCompleted.wait()
            for _ in 0..<10_000 {
                if await fixture.adapter.snapshot().activeHandlers == 0 { break }
                await Task.yield()
            }
            #expect(await fixture.adapter.snapshot().activeHandlers == 0)
            fixture.socket.allowFifth.open()
            try await entered.wait()
            try fixture.clock.advance(by: .seconds(3) + .nanoseconds(Int64(offset)))
            release.open()
            if offset < 0 {
                try await fixture.evidence.fifthRouted.wait()
                #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 5])
                #expect(fixture.evidence.deadlineOutcomes.isEmpty)
            } else {
                try await fixture.evidence.oneDeadline.wait()
                #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
                #expect(fixture.evidence.deadlineOutcomes == [
                    GatewayInteractionDeadlineOutcome(reason: .expiredBeforeExecution, delivery: nil)])
            }
            #expect(await fixture.initialHTTP.executionCount == 0)
        }
        await fixture.expectJoined()
    }

    /// Complete-shard serialization refuses a second command; explicit concurrency admits it normally.
    /// - Parameter serial: Whether normal callbacks keep same-shard execution order.
    /// - Throws: Scripted input or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func deadlineSameShardChoice(serial: Bool) async throws {
        let fixture = try BusyFixture(pressure: .local, deadlineMode: true,
            serializesPerShard: serial, sendOnlyTwo: true)
        try await fixture.withRuntime {
            try await fixture.evidence.firstRouted.wait()
            if serial {
                fixture.releaseHTTP.open()
                try await fixture.evidence.oneDeadline.wait()
                #expect(fixture.evidence.deadlineOutcomes == [
                    GatewayInteractionDeadlineOutcome(reason: .serialShardOccupied, delivery: .responded)])
                #expect(fixture.evidence.routes == [1])
            } else {
                try await fixture.evidence.secondRouted.wait()
                #expect(fixture.evidence.routes.sorted() == [1, 2])
                #expect(fixture.evidence.deadlineOutcomes.isEmpty)
                #expect(await fixture.initialHTTP.executionCount == 0)
            }
        }
        await fixture.expectJoined()
    }

    /// A refusal expiring behind REST ordering retains its first local-capacity reason and sends no bytes.
    /// - Throws: Ordering, virtual-clock or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineRefusalExpiryKeepsFirstReason() async throws {
        let fixture = try BusyFixture(pressure: .local, deadlineMode: true)
        try await fixture.withInitialOrderingHeld {
            try await fixture.withRuntime {
                try await fixture.evidence.firstFourRouted.wait()
                fixture.socket.allowFifth.open()
                try await fixture.expectCallbackWaitingForOrdering()
                try fixture.clock.advance(by: .seconds(3))
                try await fixture.evidence.oneDeadline.wait()
                #expect(fixture.evidence.deadlineOutcomes == [
                    GatewayInteractionDeadlineOutcome(reason: .localHandlersFull, delivery: .expired)])
                #expect(await fixture.initialHTTP.executionCount == 0)
                #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
            }
        }
        await fixture.expectJoined()
    }

    /// Once a busy callback reaches transport, ambiguity never starts a second response or normal route.
    /// - Throws: Scripted transport or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineUncertainRefusalHasNoFallback() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .connectionLost, deadlineMode: true)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.releaseHTTP.open()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [
                GatewayInteractionDeadlineOutcome(reason: .localHandlersFull, delivery: .uncertain)])
            #expect(await fixture.initialHTTP.executionCount == 1)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        }
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
        #expect(await fixture.initialHTTP.executionCount == 1)
    }

    /// Real ordinary, metadata, callback and projection pressure retain one first reason and wire fact.
    /// - Parameter mask: O=1 ordinary REST, M=2 metadata, A=4 callback slot, P=8 held projection;
    ///   bit 16 adds post-handoff loss to the O+P arm.
    /// - Throws: Scripted owner, pressure setup or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [1, 2, 4, 8, 3, 5, 9, 6, 10, 12, 15, 25])
    func deadlineCombinedPressureKeepsFirstReason(mask: Int) async throws {
        let ordinary = mask & 1 != 0, metadata = mask & 2 != 0
        let callback = mask & 4 != 0, projection = mask & 8 != 0
        let ambiguous = mask & 16 != 0
        let ordinaryEntered = TestBarrier(), ordinaryRelease = TestBarrier()
        let callbackRelease = TestBarrier(), callbackProgress = BusyCallbackPressure()
        let priorEntered = TestBarrier(), priorRelease = TestBarrier()
        let hold = ordinary ? BusyOrdinaryHold(entered: ordinaryEntered, release: ordinaryRelease) : nil
        let fixture = try BusyFixture(pressure: .local, reply: ambiguous ? .connectionLost : .acknowledge,
            deferFirstFour: true, deadlineMode: true,
            protectedRate: true, metadataLimit: 128, callbackConcurrent: callback ? 4 : 256,
            ordinaryHold: hold, project: { event in
                if projection, event.name == "INTERACTION_CREATE", event.sequence == 5 {
                    priorEntered.open()
                    try await priorRelease.wait()
                }
            })
        defer {
            ordinaryRelease.open(); callbackRelease.open(); priorRelease.open()
            fixture.releaseHTTP.open(); fixture.releaseNormal.open()
        }
        var ordinaryTask: Task<Void, any Error>?
        var callbackTasks: [Task<Void, any Error>] = []
        do {
            try await fixture.withRuntime {
                try await fixture.evidence.firstFourRouted.wait()
                #expect(await fixture.initialHTTP.executionCount == 4)
                #expect(await fixture.admission.snapshot().activeCount == 0)
                if projection { try await priorEntered.wait() }
                if ordinary {
                    ordinaryTask = Task { try await fixture.ordinaryOperation() }
                    try await ordinaryEntered.wait()
                    #expect(fixture.ordinaryPolicy.maximumConcurrentRequests == 1)
                    #expect(await fixture.ordinaryRates.snapshot().activeCount == 1)
                }
                if metadata { try await fixture.saturateMetadata(target: 128) }
                if callback {
                    for id in 99...102 {
                        let json = "{\"id\":\"\(id)\",\"application_id\":\"9\",\"type\":2," +
                            "\"token\":\"offline-held-\(id)\",\"version\":1," +
                            "\"data\":{\"id\":\"3\",\"name\":\"probe\",\"type\":1}," +
                            "\"app_permissions\":\"0\",\"entitlements\":[]," +
                            "\"authorizing_integration_owners\":{},\"attachment_size_limit\":1048576}"
                        let input = try Interaction(data: Data(json.utf8))
                        let holder = InteractionResponder(interaction: input, deliveryMode: .gateway,
                            clock: InteractionClock(fixture.clock), sink: InteractionResponseSink(initial: { _, _ in
                                await callbackProgress.record()
                                try await callbackRelease.wait()
                            }), admission: fixture.admission)
                        callbackTasks.append(Task {
                            try await holder.reply(InteractionMessageCreate(content: .value("held")))
                        })
                    }
                    try await callbackProgress.allEntered.wait()
                }
                if !callback && !metadata { fixture.releaseHTTP.open() }
                fixture.socket.allowFifth.open()
                try await fixture.evidence.oneDeadline.wait()
                let reason: GatewayInteractionDeadlineReason = projection ? .predecessorIncomplete : .localHandlersFull
                let delivery: GatewayInteractionOverloadOutcome = callback ? .capacityExceeded :
                    (metadata ? .rateLimited : (ambiguous ? .uncertain : .responded))
                #expect(fixture.evidence.deadlineOutcomes == [
                    GatewayInteractionDeadlineOutcome(reason: reason, delivery: delivery)])
                #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
                #expect(await fixture.initialHTTP.executionCount ==
                    (delivery == .responded || delivery == .uncertain ? 5 : 4))
                if ambiguous { #expect(await fixture.continuationHTTP.executionCount == 0) }
                ordinaryRelease.open(); callbackRelease.open(); priorRelease.open()
                fixture.releaseNormal.open()
                for task in callbackTasks { try await task.value }
                if let ordinaryTask { try await ordinaryTask.value }
            }
        } catch {
            ordinaryTask?.cancel(); callbackTasks.forEach { $0.cancel() }
            ordinaryRelease.open(); callbackRelease.open(); priorRelease.open()
            _ = await ordinaryTask?.result
            for task in callbackTasks { _ = await task.result }
            throw error
        }
        await fixture.expectJoined()
        if ambiguous {
            #expect(await fixture.initialHTTP.executionCount == 5)
            #expect(await fixture.continuationHTTP.executionCount == 0)
        }
    }

    /// Exact encoded busy bytes can exceed callback capacity without a wire attempt or leaked credit.
    /// - Throws: Scripted input or joined runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineCallbackByteLimitRefuses() async throws {
        let fixture = try BusyFixture(pressure: .local, deadlineMode: true,
            serializesPerShard: true, sendOnlyTwo: true, callbackBytes: 64)
        try await fixture.withRuntime {
            try await fixture.evidence.firstRouted.wait()
            try await fixture.evidence.oneDeadline.wait()
            #expect(fixture.evidence.deadlineOutcomes == [GatewayInteractionDeadlineOutcome(
                reason: .serialShardOccupied, delivery: .capacityExceeded)])
            #expect(await fixture.initialHTTP.executionCount == 0)
            #expect(fixture.evidence.routes == [1])
        }
        await fixture.expectJoined()
    }

    /// The old initializer queues a fifth command and skips the busy callback.
    /// - Throws: Fixture failures or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func legacyInitializationKeepsTheQueue() async throws {
        let fixture = try BusyFixture(pressure: .local, enableBusy: false)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.socket.fifthRead.wait()
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
            #expect(await fixture.initialHTTP.executionCount == 0)
            fixture.releaseNormal.open()
            try await fixture.evidence.fifthRouted.wait()
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 5])
        #expect(fixture.evidence.outcomes.isEmpty)
        #expect(await fixture.initialHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// The real receive loop stamps the fifth event before a virtual three-second delay.
    /// Expiry then consumes no callback attempt even with all four normal tasks held.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func expiredReceiptConsumesNoHTTPAttempt() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .expireBeforeDispatch)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.expired])
            #expect(await fixture.initialHTTP.executionCount == 0)
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// A refusal that entered REST ordering has positive no-submit evidence on Stop and expiry.
    /// - Parameter termination: Interrupts the queued callback while its exact partition is still held.
    /// - Throws: Fixture failures or an unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: BeforeSubmission.allCases)
    func interruptionBeforeSubmissionReportsNoDelivery(_ termination: BeforeSubmission) async throws {
        let fixture = try BusyFixture(pressure: .local)
        try await fixture.withInitialOrderingHeld {
            try await fixture.withRuntime {
                try await fixture.evidence.firstFourRouted.wait()
                fixture.socket.allowFifth.open()
                try await fixture.expectCallbackWaitingForOrdering()
                if termination == .expiry {
                    try fixture.clock.advance(by: .seconds(3))
                    try await fixture.evidence.oneDisposition.wait()
                    #expect(fixture.evidence.outcomes == [.expired])
                }
            }
            let expected: GatewayInteractionOverloadOutcome = termination == .stop ? .cancelled : .expired
            #expect(fixture.evidence.outcomes == [expected])
            #expect(await fixture.initialHTTP.executionCount == 0)
        }
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// The same receipt deadline expires while one callback is already submitted.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineAfterSubmissionKeepsDeliveryUncertain() async throws {
        let fixture = try BusyFixture(pressure: .local)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            try fixture.clock.advance(by: .seconds(3))
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.uncertain])
        }
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// A saturated autocomplete event waits for normal admission and sends its own type-8 response.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func autocompleteKeepsItsNormalResponseUnderSaturation() async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: .autocomplete)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.fifthQueued.wait()
            #expect(await fixture.initialHTTP.executionCount == 0)
            #expect(fixture.evidence.outcomes.isEmpty)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])

            fixture.releaseHTTP.open()
            fixture.releaseNormal.open()
            try await fixture.evidence.autocompleteDelivered.wait()
        }
        #expect(fixture.evidence.outcomes.isEmpty)
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4, 5])
        await fixture.expectJoined()
    }

    /// Trusted but invalid saturated input remains terminal before any callback is attempted.
    /// - Parameters:
    ///   - input: A wrong application or a malformed body.
    ///   - deadline: Runs the explicit private-capability policy as well as the legacy busy path.
    /// - Throws: Fixture construction or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [FifthInput.wrongApplication, .malformed], [false, true])
    func invalidSaturatedInputDoesNotGetABusyReply(_ input: FifthInput, deadline: Bool) async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: input, deadlineMode: deadline)
        do {
            try await fixture.withRuntime {
                try await fixture.evidence.firstFourRouted.wait()
                fixture.socket.allowFifth.open()
                try await fixture.socket.didClose.wait()
            }
            Issue.record("Invalid saturated input must terminate the owned runtime.")
        } catch {
            if input == .wrongApplication {
                #expect((error as? GatewayInteractionFailure) == .wrongApplication)
            } else {
                #expect((error as? DiscordError) == .transport(.invalidResponse))
            }
        }
        #expect(fixture.evidence.outcomes.isEmpty)
        #expect(fixture.evidence.deadlineOutcomes.isEmpty)
        #expect(await fixture.initialHTTP.executionCount == 0)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// A malformed context-menu request fails closed before it can create a busy callback.
    /// - Parameters:
    ///   - type: User or message context-menu family.
    ///   - payload: Missing/null target or an unsupported slash-style option.
    ///   Both legacy and trusted deadline modes run for each malformed input.
    /// - Throws: Fixture construction or cleanup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [ApplicationCommandType.user, .message],
          [MenuPayload.missingTarget, .nullTarget, .unexpectedOptions])
    func malformedContextMenuDoesNotGetABusyReply(_ type: ApplicationCommandType,
                                                   _ payload: MenuPayload) async throws {
        for deadline in [false, true] {
            let fixture = try BusyFixture(pressure: .local, fifthInput: .contextMenu(type, payload),
                deadlineMode: deadline)
            do {
                try await fixture.withRuntime {
                    try await fixture.evidence.firstFourRouted.wait()
                    fixture.socket.allowFifth.open()
                    // A rejected envelope closes the socket. HTTP admission would also release this wait.
                    try await withThrowingTaskGroup(of: Void.self) { group in
                        group.addTask { try await fixture.socket.didClose.wait() }
                        group.addTask { try await fixture.evidence.httpEntered.wait() }
                        defer { group.cancelAll() }
                        _ = try await group.next()
                    }
                    #expect(await fixture.initialHTTP.executionCount == 0)
                }
                Issue.record("Malformed context-menu input must terminate the owned runtime.")
            } catch {
                // A null snowflake fails frame decoding before command-shape validation.
                let expected: DiscordError = payload == .nullTarget ? .transport(.invalidResponse) : .validation(.invalidValue)
                #expect((error as? DiscordError) == expected)
            }
            #expect(fixture.evidence.outcomes.isEmpty)
            #expect(fixture.evidence.deadlineOutcomes.isEmpty)
            #expect(await fixture.initialHTTP.executionCount == 0)
            #expect(await fixture.continuationHTTP.executionCount == 0)
            #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
            await fixture.expectJoined()
        }
    }

    /// Both context-menu families remain eligible when they supply a valid target and no options.
    /// - Parameters:
    ///   - type: User or message context-menu family.
    ///   - deadline: Explicit deadline policy when true, legacy busy behavior otherwise.
    /// - Throws: Fixture failures or an unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [ApplicationCommandType.user, .message], [false, true])
    func validContextMenuGetsABusyReply(_ type: ApplicationCommandType, deadline: Bool) async throws {
        let fixture = try BusyFixture(pressure: .local, fifthInput: .contextMenu(type, .valid),
            deadlineMode: deadline)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.releaseHTTP.open()
            if deadline {
                try await fixture.evidence.oneDeadline.wait()
                #expect(fixture.evidence.deadlineOutcomes == [GatewayInteractionDeadlineOutcome(
                    reason: .localHandlersFull, delivery: .responded)])
            } else {
                try await fixture.evidence.oneDisposition.wait()
                #expect(fixture.evidence.outcomes == [.responded])
            }
        }
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// A connection loss after callback admission is reported once with no fallback or replay.
    /// - Throws: Fixture errors or unexpected runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func unknownDeliveryNeverRetriesOrRoutes() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .connectionLost)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.releaseHTTP.open()
            try await fixture.evidence.oneDisposition.wait()
            #expect(fixture.evidence.outcomes == [.uncertain])
        }
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }

    /// Definitive rate limiting preserves the provider delay without replaying the busy callback.
    /// - Throws: Fixture errors or unexpected joined-runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func rateLimitedBusyReplyDoesNotUseTheDefaultRetryPolicy() async throws {
        let fixture = try BusyFixture(pressure: .local, reply: .rateLimited)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            fixture.releaseHTTP.open()
            while fixture.evidence.outcomes.isEmpty {
                try Task.checkCancellation()
                // If a regression enqueues a retry with the default REST policy, it must
                // remain parked under this manual clock and fail promptly, not hang the test.
                try await #require(fixture.initialRates.snapshot().queuedCount == 0)
                await Task.yield()
            }
            #expect(fixture.evidence.outcomes == [.rateLimited])
        }
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(fixture.evidence.routes.sorted() == [1, 2, 3, 4])
        await fixture.expectJoined()
    }

    /// Stop joins the submitted callback and preserves possible delivery as uncertain.
    /// - Throws: Fixture errors or unexpected joined-runtime failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func shutdownJoinsInFlightBusyReply() async throws {
        let fixture = try BusyFixture(pressure: .local)
        try await fixture.withRuntime {
            try await fixture.evidence.firstFourRouted.wait()
            fixture.socket.allowFifth.open()
            try await fixture.evidence.httpEntered.wait()
            #expect(await fixture.admission.snapshot().activeCount == 1)
        }
        #expect(fixture.evidence.outcomes == [.uncertain])
        #expect(await fixture.initialHTTP.executionCount == 1)
        #expect(await fixture.continuationHTTP.executionCount == 0)
        await fixture.expectJoined()
    }
}

/// Finite, task-free composition that preserves socket provenance and uses real callback serialization.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct BusyPolicyHold: Sendable {
    /// Which asynchronous policy boundary is held after complete input preparation.
    enum Stage: Sendable { case authorization, middleware }
    /// Selected boundary before the prepared command adapter.
    let stage: Stage
    /// Opens when that boundary starts its asynchronous wait.
    let entered: TestBarrier
    /// Releases exactly the held boundary in the test's original task.
    let release: TestBarrier
}

/// One ordinary bot REST exchange held independently of the protected initial callback lane.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct BusyOrdinaryHold: Sendable {
    /// Signals the ordinary REST request's actual scripted transport entry.
    let entered: TestBarrier
    /// Completes the held ordinary response after the private callback decision.
    let release: TestBarrier
}

/// Counts four independent callback owners after the normal defers have confirmed.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor BusyCallbackPressure {
    /// Opens after four distinct initial-response owners hold admission credits.
    nonisolated let allEntered = TestBarrier()
    /// Bounded number of admitted scripted callback owners.
    private var entered = 0

    /// Signals when every held response owns one actual acknowledgement credit.
    func record() {
        entered += 1
        if entered == 4 { allEntered.open() }
    }
}

/// Finite, task-free composition that preserves socket provenance and uses real callback serialization.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct BusyFixture: Sendable {
    /// Selects when to introduce an isolated failure in the trusted response path.
    enum Reply: Sendable {
        /// Acknowledge after the explicit HTTP release gate opens.
        case acknowledge
        /// Lose the connection after entering the only HTTP attempt.
        case connectionLost
        /// Return a complete provider 429 with a retry delay.
        case rateLimited
        /// Advance the shared clock after capturing the fifth original receipt.
        case expireBeforeDispatch
    }

    /// Shared virtual time for Gateway receipt and callback transport deadlines.
    let clock = ManualClock()
    /// Synchronized fixed-size assertions for this isolated runtime.
    let evidence = BusyEvidence()
    /// One test-owned Gateway socket fed by finite external gates.
    let socket: BusySocket
    /// Suspends all four normal handlers until release or joined cancellation.
    let releaseNormal = TestBarrier()
    /// Suspends the sole callback once the real POST passes shape validation.
    let releaseHTTP = TestBarrier()
    /// The finite callback transport for the busy response.
    let initialHTTP: ScriptedHTTPTransport
    /// The empty ordinary continuation transport catches accidental follow-ups.
    let continuationHTTP: ScriptedHTTPTransport
    /// Tracks actual shared normal dispatcher permits.
    let authority: GatewayHandlerAuthority
    /// Tracks exact initial-response reservations.
    let admission: InteractionAcknowledgementAdmission
    /// Real supervised client, trust bridge and joined teardown.
    let runtime: BotRuntime
    /// Runtime-owned adapter whose finite queue and subscription must be empty after Stop.
    let adapter: GatewayInteractionAdapter<ManualClock>
    /// Shared callback REST admission that would retain a wrongly scheduled retry.
    let initialRates: RateLimitCoordinator<ManualClock>
    /// Separate bot coordinator whose one ordinary lane can be held independently of callbacks.
    let ordinaryRates: RateLimitCoordinator<ManualClock>
    /// Actual finite local scheduling split used for the pressure fixture.
    let protectedPolicy: SchedulingPolicy
    /// Ordinary bot coordinator has one local slot in the combined-pressure fixture.
    let ordinaryPolicy: SchedulingPolicy
    /// Optional exact shared store used for combined HTTP metadata pressure.
    let rateStore: InProcessRateLimitStore<ManualClock.Instant>?
    /// Ordinary bot client for a held protected-pool control.
    let ordinaryBot: RESTClient<ManualClock>
    /// Same opaque partition identity as the fifth synthetic callback in this fixture.
    let fifthIdentity: RateLimitIdentity
    /// Exact initial callback ordering partition for the fixture's credential.
    private let initialOrderingRequest: RateLimitRequest
    /// Rate owners live outside the runtime and are joined by this test.
    private let rates: [RateLimitCoordinator<ManualClock>]
    /// Whether exact initial/post-response ticket phases are configured.
    private let usesDeadlinePolicy: Bool

    /// Composes an inert runtime with two independently selectable normal admission limits.
    /// - Parameters:
    ///   - pressure: Whether local or aggregate capacity fills first.
    ///   - enableBusy: Whether to opt in using the additive adapter initializer.
    ///   - reply: Explicit response fault or cutoff selected by this test.
    ///   - fifthInput: Alternate fifth interaction, defaulting to an ordinary application command.
    /// - Throws: Invalid finite peer or runtime configuration.
    init(pressure: GatewayBusyResponseTests.Pressure, enableBusy: Bool = true,
         reply: Reply = .acknowledge, fifthInput: GatewayBusyResponseTests.FifthInput = .command,
         deferFirstFour: Bool = false, deadlineMode: Bool = false,
         routerLimit: Int = 64, initialLimit: Int = 4, retainedEvents: Int = 128,
         sharedLimit: Int? = nil,
         serializesPerShard: Bool = false, sendOnlyTwo: Bool = false,
         secondInput: GatewayBusyResponseTests.FifthInput = .command,
         policyHold: BusyPolicyHold? = nil,
         protectedRate: Bool = false, metadataLimit: Int = 4_096,
         callbackConcurrent: Int = 256, callbackBytes: Int = 8 * 1_024 * 1_024,
         ordinaryHold: BusyOrdinaryHold? = nil,
         project: @escaping @Sendable (GatewayEvent) async throws -> Void = { _ in }) throws {
        usesDeadlinePolicy = deadlineMode
        socket = BusySocket(fifthInput: fifthInput, distinctTokens: deferFirstFour,
            sendOnlyTwo: sendOnlyTwo, secondInput: secondInput)
        let clock = self.clock, evidence = self.evidence
        let releaseHTTP = self.releaseHTTP, releaseNormal = self.releaseNormal
        let discovery: ScriptedHTTPTransport.Step = { _ in
            let json = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":1}}"#
            return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(json.utf8),
                contentType: "application/json").makeStream())
        }
        var botSteps: [ScriptedHTTPTransport.Step] = [discovery]
        if let ordinaryHold {
            botSteps.append({ _ in
                ordinaryHold.entered.open()
                try await ordinaryHold.release.wait()
                return HTTPResponse(status: 204)
            })
        }
        let botHTTP = try ScriptedHTTPTransport(steps: botSteps)
        let callback: ScriptedHTTPTransport.Step = { request in
            let bytes = try await ResponseBody.collect(request.body, maximumBytes: 4096)
            let value = try JSONValue.parse(bytes)
            guard case .object(let response) = value,
                  case .object(let message) = response["data"] else {
                throw TestSupportFailure.scripted("Missing finite callback payload")
            }
            #expect(request.method == "POST")
            let isNormalDefer = deferFirstFour && (1...4).contains(
                Int(request.url.path.split(separator: "/").dropLast(2).last ?? "") ?? 0)
            if !isNormalDefer {
                let token = deferFirstFour ? "busy-test-5" : "busy-test-test-only"
                let interactionID = sendOnlyTwo ? 2 : 5
                #expect(request.url.path == "/api/v10/interactions/\(interactionID)/\(token)/callback")
            }
            #expect(request.headers.allSatisfy { $0.name.lowercased() != "authorization" })
            if isNormalDefer {
                #expect(response["type"] == .number(try JSONNumber(rawValue: "5")))
            } else if fifthInput == .autocomplete || (sendOnlyTwo && secondInput == .autocomplete) {
                #expect(response["type"] == .number(try JSONNumber(rawValue: "8")))
                #expect(message["choices"] == .array([]))
            } else {
                guard case .object(let mentions) = message["allowed_mentions"] else {
                    throw TestSupportFailure.scripted("Missing explicit busy callback mentions policy")
                }
                #expect(response["type"] == .number(try JSONNumber(rawValue: "4")))
                #expect(message["flags"] == .number(try JSONNumber(rawValue: "64")))
                #expect(mentions["parse"] == .array([]))
                #expect(message["content"] == .string("The bot is busy. Try again shortly."))
            }
            if isNormalDefer { return HTTPResponse(status: 204) }
            evidence.httpEntered.open()
            try await releaseHTTP.wait()
            switch reply {
            case .connectionLost:
                throw DiscordError.transport(.disconnected)
            case .rateLimited:
                let json = #"{"code":0,"message":"rate limited","retry_after":0.25,"global":false}"#
                return HTTPResponse(status: 429, body: try RequestBody(bytes: Data(json.utf8),
                    contentType: "application/json").makeStream())
            case .acknowledge, .expireBeforeDispatch:
                return HTTPResponse(status: 204)
            }
        }
        initialHTTP = try ScriptedHTTPTransport(steps: Array(repeating: callback, count: deferFirstFour ? 5 : 1))
        continuationHTTP = try ScriptedHTTPTransport(steps: [])
        let ratePolicy: SchedulingPolicy
        if protectedRate {
            ratePolicy = try SchedulingPolicy(maximumConcurrentRequests: 2,
                maximumMetadata: metadataLimit, reservedInitialRequests: 1)
        } else { ratePolicy = SchedulingPolicy() }
        protectedPolicy = ratePolicy
        let botPolicy = protectedRate ? SchedulingPolicy(maximumConcurrentRequests: 1,
            maximumMetadata: metadataLimit) : ratePolicy
        ordinaryPolicy = botPolicy
        let store: InProcessRateLimitStore<ManualClock.Instant>?
        if protectedRate {
            store = InProcessRateLimitStore(policy: SchedulingPolicy(
                maximumConcurrentRequests: 64, maximumMetadata: metadataLimit))
        } else { store = nil }
        rateStore = store
        let botRates = RateLimitCoordinator(clock: clock, store: store, policy: botPolicy)
        ordinaryRates = botRates
        let initialRates = RateLimitCoordinator(clock: clock, store: store, policy: ratePolicy)
        let continuationRates = RateLimitCoordinator(clock: clock, store: store, policy: ratePolicy)
        self.initialRates = initialRates
        rates = [botRates, initialRates, continuationRates]
        let botToken = try BotToken("offline-busy-gateway")
        let bot = RESTClient(credential: .bot(botToken), identity: RateLimitIdentity(),
            transport: botHTTP, coordinator: botRates, clock: clock)
        ordinaryBot = bot
        let token = try InteractionToken("busy-test-test-only"), identity = RateLimitIdentity()
        let endpoint = try InteractionEndpoints.createResponse(interactionID: .init(rawValue: 5),
            token: token, response: .deferredMessage(ephemeral: true), interactionType: .applicationCommand)
        initialOrderingRequest = RateLimitRequest(identity: identity, route: endpoint.method + " " + endpoint.route,
            majorResource: endpoint.majorParameter ?? "", usesGlobalLimit: endpoint.usesGlobalLimit)
        let initial = RESTClient(credential: .interaction(token), identity: identity,
            transport: initialHTTP, coordinator: initialRates, clock: clock)
        var initialByID: [UInt64: RESTClient<ManualClock>] = [:]
        var continuationByID: [UInt64: RESTClient<ManualClock>] = [:]
        var fifthIdentity = identity
        if deferFirstFour {
            for id in 1...7 {
                let distinct = try InteractionToken("busy-test-\(id)")
                let distinctIdentity = RateLimitIdentity()
                if id == 5 { fifthIdentity = distinctIdentity }
                initialByID[UInt64(id)] = RESTClient(credential: .interaction(distinct),
                    identity: distinctIdentity, transport: initialHTTP, coordinator: initialRates, clock: clock)
                continuationByID[UInt64(id)] = RESTClient(credential: .interaction(distinct),
                    identity: distinctIdentity, transport: continuationHTTP, coordinator: initialRates, clock: clock)
            }
        }
        self.fifthIdentity = fifthIdentity
        let continuation = RESTClient(credential: .interaction(token), identity: identity,
            transport: continuationHTTP, coordinator: continuationRates, clock: clock)
        let initialClients = initialByID, continuationClients = continuationByID
        let services = BotServiceAdapter(services: ServiceContext(rest: bot), clock: clock,
            initialClient: { interaction in initialClients[interaction.id.rawValue] ?? initial },
            continuationServices: { interaction in
                ServiceContext(rest: continuationClients[interaction.id.rawValue] ?? continuation)
            })

        let observationStart = clock.now
        let timing = DiscordIntervalTiming(clockDomain: 17, sink: { interval in
            guard interval.kind == .began else { return }
            if interval.operation == .gatewayFrame && interval.stage == .socketReceipt {
                // Hello precedes receive-loop instrumentation. READY and the first four dispatches
                // contribute the first five intervals. The fifth command's receipt is already stamped.
                if evidence.countReceipt() == 6 && reply == .expireBeforeDispatch {
                    do { try clock.advance(by: .seconds(3)) }
                    catch { Issue.record("A fixed positive ManualClock advance failed: \(error)") }
                }
            }
            if fifthInput == .autocomplete && interval.operation == .gatewayDispatch &&
                interval.stage == .localQueue && evidence.fifthWasReceived {
                evidence.fifthQueued.open()
            }
        }, now: { observationStart.duration(to: clock.now) })
        let client = DiscordClient(token: botToken,
            configuration: try ClientConfiguration(intents: [], maximumShards: 1,
                shard: .init(maximumReconnectAttempts: 0)),
            services: ServiceContext(rest: bot), transport: ScriptedWebSocketTransport(connection: socket),
            clock: clock, leases: try InProcessShardLeaseStore(clock: clock, maximumLeases: 1),
            authority: try ClientAuthority(botID: .init(rawValue: 42), clock: clock,
                budget: ClientResourceBudget()), events: GatewayEventHub(configuration: try .init()),
            project: project, intervals: timing)
        let declarations = try CommandCompilation.compile(ExistingCommandFamily(id: "busy-fixture", definitions: [
            .slash(name: "probe", description: "Offline busy-response test") {
                try ApplicationCommandOptionCreate(type: .string, name: "query",
                    description: "Offline autocomplete query", autocomplete: true)
            },
            .contextMenu(name: "probe", type: .user),
            .contextMenu(name: "probe", type: .message)
        ], routes: [
            CommandRoute(key: .command(name: "probe"), handler: { context in
                let id = context.interaction.id.rawValue
                if deferFirstFour && id <= 4 { try await context.responder.deferResponse(ephemeral: true) }
                evidence.observeRoute(id)
                if id <= 4 {
                    try await releaseNormal.wait()
                    evidence.observeNormalCompletion()
                }
            }),
            CommandRoute(key: try .autocomplete(name: "probe", focusedOption: "query"), handler: { context in
                evidence.observeRoute(context.interaction.id.rawValue)
                try await context.responder.respond(.autocomplete([]))
                evidence.autocompleteDelivered.open()
            }),
            CommandRoute(key: .command(name: "probe", type: .user), handler: { context in
                evidence.observeRoute(context.interaction.id.rawValue)
            }),
            CommandRoute(key: .command(name: "probe", type: .message), handler: { context in
                evidence.observeRoute(context.interaction.id.rawValue)
            })
        ]))
        let catalog: CompiledCommands
        if let policyHold {
            let predicate = CommandPolicy.authorized { context in
                if context.interaction.id.rawValue == 5, policyHold.stage == .authorization {
                    policyHold.entered.open()
                    try await policyHold.release.wait()
                }
                return true
            }
            let middleware = InvocationMiddleware<CommandContext, Void> { context, next in
                if context.interaction.id.rawValue == 5, policyHold.stage == .middleware {
                    policyHold.entered.open()
                    try await policyHold.release.wait()
                }
                try await next(context)
            }
            catalog = try declarations.applying(CommandPolicies(limits: PolicyLimits(),
                requiring: predicate, middleware: middleware))
        } else { catalog = declarations }
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: sharedLimit ?? (deferFirstFour ? 8 : pressure.sharedLimit),
            maximumWaitingHandlers: deferFirstFour ? 16 : 2)
        let admission = try InteractionAcknowledgementAdmission(maximumConcurrent: callbackConcurrent,
            maximumBytes: callbackBytes)
        let configuration = try GatewayEventHandlerConfiguration(maximumConcurrentHandlers: pressure.localLimit,
            maximumRetainedEvents: retainedEvents)
        self.authority = authority
        self.admission = admission
        if deadlineMode {
            adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: catalog,
                services: services, clock: clock, admission: admission,
                configuration: configuration, authority: authority, maximumConcurrentHandlers: routerLimit,
                serializesPerShard: serializesPerShard,
                deadlinePolicy: .init(maximumInitialHandlers: initialLimit, observer: evidence.observeDeadline),
                failurePolicy: .continueInvocations, intervals: timing)
        } else if enableBusy {
            adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: catalog,
                services: services, clock: clock, admission: admission,
                configuration: configuration, authority: authority, serializesPerShard: false,
                overloadPolicy: .busy(observer: evidence.observeOutcome), failurePolicy: .continueInvocations,
                intervals: timing)
        } else {
            adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9), commands: catalog,
                services: services, clock: clock, admission: admission,
                configuration: configuration, authority: authority, serializesPerShard: false)
        }
        let events = try EventCompilation.compile(Module(id: "offline-busy-events") {}, intents: [])
        runtime = try BotRuntime(client: client, events: events, handlerConfiguration: .init(),
            handlerAuthority: authority, interactions: adapter)
    }

    /// Runs the fixture and joins the runtime and all test-owned rate coordinators on every path.
    /// - Parameter check: Assertions while the runtime owns the scripted socket.
    /// - Throws: The original fixture assertion or recorded runtime error.
    func withRuntime(_ check: () async throws -> Void) async throws {
        let running = Task { try await runtime.run() }
        do {
            try await check()
            try await runtime.shutdown()
            try await running.value
        } catch {
            running.cancel()
            try? await runtime.shutdown()
            _ = await running.result
            for owner in rates { await owner.close() }
            throw error
        }
        for owner in rates { await owner.close() }
    }

    /// Holds the real REST callback partition without claiming a request or touching the transport.
    /// - Parameter check: Test work that observes a parked callback, including joined runtime shutdown.
    /// - Throws: Ordering admission, fixture assertion or runtime failure after releasing the held partition.
    func withInitialOrderingHeld(_ check: () async throws -> Void) async throws {
        let entered = TestBarrier()
        let release = TestBarrier()
        async let ordered: Void = initialRates.withOrdering(request: initialOrderingRequest) {
            entered.open()
            try await release.wait()
        }
        defer { release.open() }
        try await entered.wait()
        try await check()
        release.open()
        try await ordered
    }

    /// Waits for actual REST queue ownership before allowing Stop or virtual expiry.
    /// - Throws: Cancellation or an unexpected wire attempt instead of the queued callback.
    func expectCallbackWaitingForOrdering() async throws {
        while true {
            let scheduling = await initialRates.snapshot()
            try await #require(initialHTTP.executionCount == 0)
            if scheduling.queuedCount == 1 && scheduling.orderedOperationsCount == 1 {
                #expect(scheduling.activeCount == 0)
                #expect(await admission.snapshot().activeCount == 1)
                return
            }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// Populates the fifth callback's exact identity partition with live restrictive rows.
    /// - Parameter target: Configured aggregate ceiling used to bound the number of fixture attempts.
    /// - Throws: Unexpected authority failure, retry or absent shared store.
    func saturateMetadata(target: Int) async throws {
        guard let rateStore else { throw TestSupportFailure.scripted("Missing shared matrix rate store") }
        var full = false
        for index in 0..<(target * 4) {
            let request = RateLimitRequest(identity: fifthIdentity, route: "POST /matrix/\(index)",
                usesGlobalLimit: false)
            do {
                let admission = try await rateStore.reserve(request, now: clock.now)
                guard case .admitted(let reservation) = admission else {
                    throw TestSupportFailure.scripted("Unique metadata filler unexpectedly waited")
                }
                try await rateStore.complete(reservation, status: 429, headers: [
                    .init(name: "X-RateLimit-Bucket", value: "matrix-\(index)"),
                    .init(name: "X-RateLimit-Remaining", value: "0"),
                    .init(name: "X-RateLimit-Reset-After", value: "30")], now: clock.now)
            } catch RateLimitFailure.metadataFull {
                full = true
                break
            }
        }
        try #require(full)
    }

    /// Runs one ordinary authenticated request held inside the shared-store protected composition.
    /// - Throws: Unexpected typed endpoint or REST execution failure.
    func ordinaryOperation() async throws {
        let endpoint = try Endpoint(method: "GET", path: ["matrix-ordinary"], authentication: .bot,
            successStatuses: [204], decode: { try EmptyResponse(data: $0) })
        _ = try await ordinaryBot.execute(endpoint)
    }

    /// Proves shutdown returned all normal, callback, socket and virtual timer ownership.
    func expectJoined() async {
        let permits = await authority.snapshot()
        let snapshot = await adapter.snapshot()
        #expect(permits.activeHandlers == 0)
        #expect(permits.waitingHandlers == 0)
        #expect(snapshot.bufferedEvents == 0)
        #expect(snapshot.bufferedBytes == 0)
        #expect(snapshot.subscriptions == 0)
        #expect(snapshot.initialHandlers == 0)
        let progress = await adapter.progressSnapshot()
        if usesDeadlinePolicy {
            #expect(progress.admission?.preResponseActive == 0 && progress.admission?.postResponseActive == 0)
        } else {
            #expect(progress.admission?.preResponseActive == nil && progress.admission?.postResponseActive == nil)
        }
        #expect(progress.admission?.refusalActive == 0 && progress.activeEffects == 0)
        #expect(await admission.snapshot().activeCount == 0)
        let scheduling = await initialRates.snapshot()
        #expect(scheduling.queuedCount == 0)
        #expect(scheduling.activeCount == 0)
        #expect(scheduling.orderedOperationsCount == 0)
        let ordinaryScheduling = await ordinaryRates.snapshot()
        #expect(ordinaryScheduling.queuedCount == 0)
        #expect(ordinaryScheduling.activeCount == 0)
        #expect(ordinaryScheduling.orderedOperationsCount == 0)
        #expect(await socket.closed)
        #expect(releaseNormal.waitingCount == 0)
        #expect(releaseHTTP.waitingCount == 0)
        #expect(clock.pendingSleepCount == 0)
    }
}

/// Stores only one finite fixture's synthetic route IDs and closed adapter outcomes.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class BusyEvidence: @unchecked Sendable {
    /// Serializes synchronous observer writes with assertions across test owners.
    private let lock = NSLock()
    /// The ordered synthetic IDs that reached the normal route callback.
    private var routed: [UInt64] = []
    /// Closed refusal outcomes from the adapter's synchronous observer.
    private var observed: [GatewayInteractionOverloadOutcome] = []
    /// Closed deadline-policy decisions, including the original reason and joined wire result.
    private var deadlines: [GatewayInteractionDeadlineOutcome] = []
    /// Receive-loop progress, excluding the unauthenticated Hello.
    private var receipts = 0
    /// Number of the first four application tasks that exited after their explicit release.
    private var normalCompleted = 0
    /// Opens when all four normal handlers have entered.
    let firstFourRouted = TestBarrier()
    /// Opens on the first and second normal route respectively.
    let firstRouted = TestBarrier(), secondRouted = TestBarrier()
    /// Opens after all original normal callbacks have fully returned to the dispatcher.
    let firstFourCompleted = TestBarrier()
    /// Opens when the legacy queue eventually routes the fifth command.
    let fifthRouted = TestBarrier()
    /// Opens when the sole ineligible autocomplete interaction enters the normal pending queue.
    let fifthQueued = TestBarrier()
    /// Opens on completion of the original autocomplete response after normal admission.
    let autocompleteDelivered = TestBarrier()
    /// Opens after the seventh command sees newly available normal capacity.
    let seventhRouted = TestBarrier()
    /// Opens on the first admitted HTTP callback request.
    let httpEntered = TestBarrier()
    /// Opens at the first terminal overload outcome.
    let oneDisposition = TestBarrier()
    /// Opens after one deadline policy result, including a confirmed refusal.
    let oneDeadline = TestBarrier()
    /// Opens after both a held refusal and a concurrent unserved input finish.
    let twoDeadlines = TestBarrier()
    /// Opens when the held refusal and its concurrent excess have both resolved.
    let twoDispositions = TestBarrier()

    /// Reports synthetic IDs that entered normal routing.
    var routes: [UInt64] { lock.withLock { routed } }

    /// Reports terminal overload outcomes in actual observation order.
    var outcomes: [GatewayInteractionOverloadOutcome] { lock.withLock { observed } }

    /// Returns exact finite deadline-policy decisions for this scenario.
    var deadlineOutcomes: [GatewayInteractionDeadlineOutcome] { lock.withLock { deadlines } }

    /// Reports whether the receive loop has stamped the fifth interaction after READY.
    var fifthWasReceived: Bool { lock.withLock { receipts >= 6 } }

    /// Counts one post-handshake original socket receipt.
    /// - Returns: The new finite receive-loop frame ordinal.
    func countReceipt() -> Int { lock.withLock { receipts += 1; return receipts } }

    /// Records one real route invocation and signals the applicable assertion barrier.
    /// - Parameter id: The scenario's synthetic interaction identifier.
    func observeRoute(_ id: UInt64) {
        let heldCount = lock.withLock {
            routed.append(id)
            return routed.count { $0 <= 4 }
        }
        if heldCount == 4 { firstFourRouted.open() }
        if id == 1 { firstRouted.open() }
        if id == 2 { secondRouted.open() }
        if id == 5 { fifthRouted.open() }
        if id == 7 { seventhRouted.open() }
    }

    /// Records an original normal callback's exit after its injected cleanup gate.
    func observeNormalCompletion() {
        let count = lock.withLock { normalCompleted += 1; return normalCompleted }
        if count == 4 { firstFourCompleted.open() }
    }

    /// Records one closed refusal disposition without retaining the underlying event.
    /// - Parameter outcome: Content-free completion returned by the opted-in adapter.
    func observeOutcome(_ outcome: GatewayInteractionOverloadOutcome) {
        let count = lock.withLock { observed.append(outcome); return observed.count }
        if count == 1 { oneDisposition.open() }
        if count == 2 { twoDispositions.open() }
    }

    /// Records one safe deadline decision and signals its joined completion.
    /// - Parameter outcome: Original admission reason and optional callback result.
    func observeDeadline(_ outcome: GatewayInteractionDeadlineOutcome) {
        let count = lock.withLock { deadlines.append(outcome); return deadlines.count }
        oneDeadline.open()
        if count == 2 { twoDeadlines.open() }
    }
}

/// A finite test peer that feeds actual Gateway dispatches through the trusted socket.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor BusySocket: WebSocketConnection {
    /// Advances READY only after observing Identify output from the real client.
    private let identified = TestBarrier()
    /// Cooperative idle suspension after the final frame.
    private let idle = TestBarrier()
    /// Releases the first overloaded command after four other handlers enter.
    nonisolated let allowFifth = TestBarrier()
    /// Releases the excess arrival while the fifth callback is still held.
    nonisolated let allowSixth = TestBarrier()
    /// Releases the normal recovery probe after the existing handlers complete.
    nonisolated let allowSeventh = TestBarrier()
    /// Signals the return to reading after the fifth raw frame was consumed.
    nonisolated let fifthRead = TestBarrier()
    /// Signals actual owned socket closure after a terminal invalid-input failure.
    nonisolated let didClose = TestBarrier()
    /// Exact variant supplied in the controlled saturated fifth receive.
    private let fifthInput: GatewayBusyResponseTests.FifthInput
    /// Uses one stable synthetic callback token per interaction only for the deferred-owner pressure fixture.
    private let distinctTokens: Bool
    /// Restricts the normal script to two commands for same-shard scheduling controls.
    private let sendOnlyTwo: Bool
    /// Optional second-frame interaction shape used by joined autocomplete cleanup.
    private let secondInput: GatewayBusyResponseTests.FifthInput
    /// Current ordinal of the sole receive loop.
    private var next = 0
    /// Records actual owned peer closure.
    private(set) var closed = false

    /// Stores one inert alternate fifth-frame variant.
    /// - Parameter fifthInput: The synthetic interaction variant supplied after the fifth gate opens.
    init(fifthInput: GatewayBusyResponseTests.FifthInput, distinctTokens: Bool = false,
         sendOnlyTwo: Bool = false, secondInput: GatewayBusyResponseTests.FifthInput = .command) {
        self.fifthInput = fifthInput
        self.distinctTokens = distinctTokens
        self.sendOnlyTwo = sendOnlyTwo
        self.secondInput = secondInput
    }

    /// Accepts the SDK's control writes and advances the offline handshake.
    /// - Parameters:
    ///   - message: Complete finite outbound control message.
    ///   - context: Transport deadline and cancellation authority.
    /// - Throws: Cancellation, deadline expiration, or malformed synthetic control data.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        if case .text(let text) = message, case .object(let envelope) = try JSONValue.parse(text),
           envelope["op"] == .number(try JSONNumber(rawValue: "2")) { identified.open() }
    }

    /// Delivers Hello, READY and one controlled test interaction per relevant slot.
    /// - Parameter context: Transport deadline and cancellation authority.
    /// - Returns: The next complete scripted frame, or EOF after explicit closure.
    /// - Throws: Cancellation, deadline expiration or a bounded scripted gate failure.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        guard !closed else { return nil }
        let index = next
        next += 1
        switch index {
        case 0: return .text(#"{"op":10,"d":{"heartbeat_interval":10000}}"#)
        case 1:
            try await identified.wait()
            return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"offline-busy","resume_gateway_url":"wss://gateway.discord.gg"}}"#)
        case 2...5 where !sendOnlyTwo || index <= 3:
            return Self.command(id: index - 1, input: index == 3 ? secondInput : .command,
                distinctTokens: distinctTokens)
        case 6:
            try await allowFifth.wait()
            return Self.command(id: 5, input: fifthInput, distinctTokens: distinctTokens)
        case 7:
            fifthRead.open()
            try await allowSixth.wait()
            return Self.command(id: 6, distinctTokens: distinctTokens)
        case 8:
            try await allowSeventh.wait()
            return Self.command(id: 7, distinctTokens: distinctTokens)
        default:
            try await idle.wait()
            return nil
        }
    }

    /// Builds a bounded command variation with synthetic identifiers and token.
    /// - Parameters:
    ///   - id: Monotonic finite fixture identifier.
    ///   - input: Variant to encode, defaulting to an eligible slash command.
    /// - Returns: A real Gateway frame carrying the synthetic cross-guild command.
    private static func command(id: Int, input: GatewayBusyResponseTests.FifthInput = .command,
                                distinctTokens: Bool = false) -> WebSocketMessage {
        if input == .malformed {
            return .text(#"{"op":0,"s":\#(id + 1),"t":"INTERACTION_CREATE","d":{}}"#)
        }
        let guild = id > 4 ? 101 : 100
        let application = input == .wrongApplication ? 99 : 9
        let type = input == .autocomplete ? 4 : (input == .unknown ? 99 : 2)
        let commandType: Int
        let fields: String
        switch input {
        case .contextMenu(let menuType, let payload):
            commandType = menuType.rawValue
            fields = switch payload {
            case .valid: #","target_id":"200""#
            case .missingTarget: ""
            case .nullTarget: #","target_id":null"#
            case .unexpectedOptions: #","target_id":"200","options":[{"name":"query","type":3,"value":"a"}]"#
            }
        case .autocomplete:
            commandType = 1
            fields = #","options":[{"name":"query","type":3,"value":"a","focused":true}]"#
        default:
            commandType = 1
            fields = ""
        }
        let token = distinctTokens ? "busy-test-\(id)" : "busy-test-test-only"
        return .text(#"{"op":0,"s":\#(id + 1),"t":"INTERACTION_CREATE","d":{"id":"\#(id)","application_id":"\#(application)","type":\#(type),"token":"\#(token)","version":1,"guild_id":"\#(guild)","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":\#(commandType)\#(fields)},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#)
    }

    /// Releases all fixture gates after the runtime closes its only connection.
    func close() {
        closed = true
        didClose.open()
        identified.open()
        allowFifth.open()
        allowSixth.open()
        allowSeventh.open()
        idle.open()
    }
}
