// File: Tests/DiscordGatewayTests/EventHandlerOverloadTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordTestSupport
import Testing
@testable import DiscordGateway

/// Trusted overload admission keeps its refusal owner separate from ordinary aggregate scheduling.
@Suite("Gateway handler overload", .timeLimit(.minutes(1)))
struct EventHandlerOverloadTests {
    /// Deadline intake consumes a fifth full-retention input as counted unserved without parking the read loop.
    /// - Throws: Fixture admission or joined dispatcher failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineFullRetentionReportsWithoutNormalWaiter() async throws {
        let hub = GatewayEventHub(configuration: try .init())
        let subscription = try await hub.subscribe()
        let entered = TestBarrier(), release = TestBarrier(), unserved = TestBarrier()
        let dispatcher = GatewayEventHandlerDispatcher(configuration: try .init(
            maximumConcurrentHandlers: 1, maximumRetainedEvents: 1))
        let deadline = GatewayEventHandlerDeadline(preflight: { _ in .normal }, handle: { event in
            #expect(event.sequence == 1)
            entered.open()
            try await release.wait()
            return nil
        }, refuse: { _, _ in Issue.record("Full retained input must not start a refusal child") },
            unserved: { reason in
                #expect(reason == .retainedCapacity)
                unserved.open()
            })
        let running = Task { try await dispatcher.run(subscription: subscription, deadline: deadline) }
        _ = await hub.publish(try makeDeliveryEvent(1))
        try await entered.wait()
        _ = await hub.publish(try makeDeliveryEvent(2))
        try await unserved.wait()
        release.open()
        await hub.finish()
        try await running.value
        #expect(await hub.snapshot().bufferedBytes == 0)
        #expect(release.waitingCount == 0)
    }

    /// Holds a shared permit and its oldest waiter in other runs while one retained refusal progresses.
    /// - Throws: Fixture admission or synchronization failure after all dispatchers are cancelled and joined.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func refusalPreservesSharedFIFOAndRetentionBackpressure() async throws {
        let authority = try GatewayHandlerAuthority(maximumActiveHandlers: 1, maximumWaitingHandlers: 1)
        let holderHub = GatewayEventHub(configuration: try .init())
        let waiterHub = GatewayEventHub(configuration: try .init())
        let overloadHub = GatewayEventHub(configuration: try .init())
        let holderSubscription = try await holderHub.subscribe()
        let waiterSubscription = try await waiterHub.subscribe()
        let overloadSubscription = try await overloadHub.subscribe()
        let ordinary = GatewayEventHandlerDispatcher(configuration: try .init(), authority: authority)
        let overloaded = GatewayEventHandlerDispatcher(configuration: try .init(maximumRetainedEvents: 1),
            authority: authority)
        let holderEntered = TestBarrier()
        let waiterEntered = TestBarrier()
        let refusalEntered = TestBarrier()
        let normalEntered = TestBarrier()
        let holderRelease = TestBarrier(maximumWaiters: 1) { holderEntered.open() }
        let waiterRelease = TestBarrier(maximumWaiters: 1) { waiterEntered.open() }
        let refusalRelease = TestBarrier(maximumWaiters: 1) { refusalEntered.open() }
        let overload = GatewayEventHandlerOverload(
            isEligible: { $0.sequence == 1 },
            refuse: { event in
                #expect(event.sequence == 1)
                try await refusalRelease.wait()
            },
            drop: { _ in Issue.record("A retention-blocked event must remain in the bounded hub") })

        try await withThrowingTaskGroup(of: Void.self) { group in
            defer { group.cancelAll() }
            group.addTask {
                try await ordinary.run(subscription: holderSubscription) { _ in
                    try await holderRelease.wait()
                }
            }
            await holderHub.publish(try makeDeliveryEvent(1))
            try await holderEntered.wait()
            group.addTask {
                try await ordinary.run(subscription: waiterSubscription) { _ in
                    try await waiterRelease.wait()
                }
            }
            await waiterHub.publish(try makeDeliveryEvent(1))
            while await authority.snapshot().waitingHandlers != 1 {
                try Task.checkCancellation()
                await Task.yield()
            }

            group.addTask {
                try await overloaded.run(subscription: overloadSubscription, overload: overload) { event in
                    #expect(event.sequence == 2)
                    #expect(waiterRelease.waitingCount == 0)
                    normalEntered.open()
                }
            }
            await overloadHub.publish(try makeDeliveryEvent(1))
            try await refusalEntered.wait()
            let occupied = await authority.snapshot()
            #expect(occupied.activeHandlers == 1 && occupied.waitingHandlers == 1)
            await overloadHub.publish(try makeDeliveryEvent(2))

            holderRelease.open()
            try await waiterEntered.wait()
            let transferred = await authority.snapshot()
            #expect(transferred.activeHandlers == 1 && transferred.waitingHandlers == 0)
            #expect(await overloadHub.snapshot().bufferedEvents == 1)
            #expect(await overloadHub.snapshot().waitingConsumers == 0)

            refusalRelease.open()
            while await authority.snapshot().waitingHandlers != 1 {
                try Task.checkCancellation()
                await Task.yield()
            }
            #expect(await overloadHub.snapshot().bufferedEvents == 0)
            waiterRelease.open()
            try await normalEntered.wait()
            await holderHub.finish()
            await waiterHub.finish()
            await overloadHub.finish()
            try await group.waitForAll()
        }

        let joined = await authority.snapshot()
        #expect(joined.activeHandlers == 0 && joined.waitingHandlers == 0)
        #expect(await holderHub.snapshot().subscriptions == 0)
        #expect(await waiterHub.snapshot().subscriptions == 0)
        #expect(await overloadHub.snapshot().subscriptions == 0)
    }
}
