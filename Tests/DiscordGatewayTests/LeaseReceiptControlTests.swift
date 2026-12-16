// File: Tests/DiscordGatewayTests/LeaseReceiptControlTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordLogging
import DiscordTestSupport
import DiscordTransport
import Foundation
import Synchronization
import Testing
@testable import DiscordGateway

/// A single externally held validation distinguishes receipt/authority time from decoding.
@Suite("Gateway receipt lease controls", .timeLimit(.minutes(1)))
struct LeaseReceiptControlTests {
    /// A committed replacement held before delivery cannot be mistaken for lost authority.
    /// The frame, scheduled heartbeat and application write all wait for its real ticket.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func renewalCommittedBeforeTicketDelivered() async throws {
        let clock = ManualClock()
        let backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let leases = HeldRenewalLeases(backing: backing)
        let identified = TestBarrier(), releaseFrame = TestBarrier(), frameReturned = TestBarrier()
        let idle = TestBarrier()
        let socket = GatewayTestSocket(steps: [
            { .text(#"{"op":10,"d":{"heartbeat_interval":35000}}"#) },
            { try await identified.wait(); return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"session","resume_gateway_url":"wss://resume.discord.gg/"}}"#) },
            { try await releaseFrame.wait(); frameReturned.open(); return .text(#"{"op":99,"d":null}"#) },
            { try await idle.wait(); return nil }
        ], onSend: { if $0.opcode == 2 { identified.open() } })
        let discovery = try makeDiscovery()
        let startup = InProcessGatewayStartupCoordinator(botID: .init(rawValue: 1),
            limit: discovery.sessionStartLimit, clock: clock)
        let shard = GatewayShard(identity: try .init(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 2),
            token: try BotToken("synthetic-renewal-control"), intents: 1, discovery: discovery,
            transport: GatewayTestTransport(sockets: [socket]), clock: clock, leases: leases, startup: startup,
            configuration: try .init(maximumReconnectAttempts: 0, leaseLifetime: .seconds(60)), random: { 1 })
        let owner = Task { try await shard.run() }
        var application: Task<Void, any Error>?
        var scenarioFailure: (any Error)?
        do {
            let initial = try await shard.nextEvents()
            #expect(initial?.map(\.name) == ["READY"])
            while clock.pendingSleepCount < 2 { await Task.yield() }
            try clock.advance(by: .seconds(30))
            try await leases.committed.wait()
            releaseFrame.open()
            try await frameReturned.wait()
            let presence = try GatewayPresence(status: .online)
            application = Task { try await shard.send(try GatewayCommand.updatePresence(presence)) }
            try clock.advance(by: .seconds(5))
            #expect(await socket.sent.filter { $0.opcode == 1 || $0.opcode == 3 }.isEmpty)
            #expect(await shard.snapshot().bufferedEvents == 0)
            #expect(await shard.snapshot().phase == .ready)
            await leases.allowReturn.open()
            try await application?.value
            #expect(try await shard.nextEvents()?.map(\.opcode) == [99])
            #expect(await socket.sent.filter { $0.opcode == 3 }.count == 1)
            #expect(await socket.sent.filter { $0.opcode == 1 }.count == 1)
        } catch { scenarioFailure = error }
        await leases.allowReturn.open()
        releaseFrame.open(); idle.open()
        application?.cancel()
        _ = try? await application?.value
        await shard.stop()
        do { try await owner.value } catch { if scenarioFailure == nil { scenarioFailure = error } }
        #expect(await backing.retainedLeaseCount() == 0)
        #expect(clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// Inclusive old-ticket expiry withdraws readiness and wakes local callers before a held N+1 returns.
    /// - Throws: Unexpected fixture, virtual-clock, waiter or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func oldTicketExpiryWakesBeforeRenewalReturn() async throws {
        let clock = ManualClock()
        let backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let leases = HeldRenewalLeases(backing: backing)
        let identified = TestBarrier(), idle = TestBarrier()
        let socket = GatewayTestSocket(steps: [
            { .text(#"{"op":10,"d":{"heartbeat_interval":35000}}"#) },
            { try await identified.wait(); return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"session","resume_gateway_url":"wss://resume.discord.gg/"}}"#) },
            { try await idle.wait(); return nil }
        ], onSend: { if $0.opcode == 2 { identified.open() } })
        let discovery = try makeDiscovery()
        let startup = InProcessGatewayStartupCoordinator(botID: .init(rawValue: 1),
            limit: discovery.sessionStartLimit, clock: clock)
        let shard = GatewayShard(identity: try .init(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 2),
            token: try BotToken("synthetic-expiry-control"), intents: 1, discovery: discovery,
            transport: GatewayTestTransport(sockets: [socket]), clock: clock, leases: leases, startup: startup,
            configuration: try .init(maximumReconnectAttempts: 0, leaseLifetime: .seconds(60)), random: { 1 })
        let owner = Task { try await shard.run() }
        var application: Task<Void, any Error>?
        var events: Task<[GatewayEvent]?, any Error>?
        var scenarioFailure: (any Error)?
        do {
            #expect(try await shard.nextEvents()?.map(\.name) == ["READY"])
            while clock.pendingSleepCount < 2 { await Task.yield() }
            try clock.advance(by: .seconds(30))
            try await leases.committed.wait()
            let presence = try GatewayPresence(status: .online)
            application = Task { try await shard.send(try GatewayCommand.updatePresence(presence)) }
            while await shard.snapshot().applicationWrites == 0 { await Task.yield() }
            events = Task { try await shard.nextEvents() }
            try clock.advance(by: .seconds(30))
            for _ in 0..<10_000 {
                if await shard.snapshot().phase != .ready { break }
                await Task.yield()
            }
            #expect(await shard.snapshot().phase != .ready)
            if let application {
                await #expect(throws: GatewayFailure.staleGeneration) { try await application.value }
            }
            #expect(try await events?.value == nil)
            #expect(await backing.retainedLeaseCount() == 1)
        } catch { scenarioFailure = error }
        await leases.allowReturn.open(); idle.open()
        application?.cancel(); events?.cancel()
        _ = try? await application?.value
        _ = try? await events?.value
        await shard.stop()
        if scenarioFailure == nil {
            await #expect(throws: ShardOwnershipFailure.staleLease) { try await owner.value }
        } else { _ = try? await owner.value }
        #expect(await backing.retainedLeaseCount() == 0)
        #expect(clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// Stop before and after a real renewal commit joins the held store and releases exactly one ticket.
    /// - Parameter afterCommit: False holds before mutation; true holds N+1 before return.
    /// - Throws: Unexpected fixture, virtual-clock, stop or release failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func stopAcrossRenewalCommit(afterCommit: Bool) async throws {
        let clock = ManualClock()
        let backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let leases = HeldRenewalLeases(backing: backing)
        if !afterCommit { await leases.holdBeforeCommit() }
        let identified = TestBarrier(), idle = TestBarrier()
        let socket = GatewayTestSocket(steps: [
            { .text(#"{"op":10,"d":{"heartbeat_interval":35000}}"#) },
            { try await identified.wait(); return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"session","resume_gateway_url":"wss://resume.discord.gg/"}}"#) },
            { try await idle.wait(); return nil }
        ], onSend: { if $0.opcode == 2 { identified.open() } })
        let discovery = try makeDiscovery()
        let startup = InProcessGatewayStartupCoordinator(botID: .init(rawValue: 1),
            limit: discovery.sessionStartLimit, clock: clock)
        let shard = GatewayShard(identity: try .init(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 2),
            token: try BotToken("synthetic-stop-renewal-control"), intents: 1, discovery: discovery,
            transport: GatewayTestTransport(sockets: [socket]), clock: clock, leases: leases, startup: startup,
            configuration: try .init(maximumReconnectAttempts: 0, leaseLifetime: .seconds(60)), random: { 1 })
        let owner = Task { try await shard.run() }
        var scenarioFailure: (any Error)?
        do {
            #expect(try await shard.nextEvents()?.map(\.name) == ["READY"])
            while clock.pendingSleepCount < 2 { await Task.yield() }
            try clock.advance(by: .seconds(30))
            if afterCommit { try await leases.committed.wait() }
            else { try await leases.renewEntered.wait() }
            let joinDeadline = ContinuousClock.now.advanced(by: .seconds(10))
            var stage = await shard.snapshot().renewalStage
            while stage != .joining && ContinuousClock.now < joinDeadline {
                await Task.yield()
                stage = await shard.snapshot().renewalStage
            }
            #expect(stage == .joining)
            await shard.stop()
            #expect(await shard.snapshot().phase != .ready)
            #expect(await backing.retainedLeaseCount() == 1)
        } catch { scenarioFailure = error }
        await leases.beforeCommit.open(); await leases.allowReturn.open(); idle.open()
        await shard.stop()
        do { try await owner.value } catch { if scenarioFailure == nil { scenarioFailure = error } }
        #expect(await backing.retainedLeaseCount() == 0)
        #expect(clock.pendingSleepCount == 0)
        #expect(await socket.closed)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// An old validation returning stale after N+1 publication retries only its proven replacement.
    /// - Throws: Unexpected held validation, renewal, write or joined-cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func oldValidationReturnsAfterRenewalPublication() async throws {
        let newRenewalSleep = TestBarrier(), scheduled = Mutex(0)
        let clock = ManualClock(onSleepScheduled: {
            if scheduled.withLock({ value in value += 1; return value }) >= 4 { newRenewalSleep.open() }
        })
        let backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let leases = HeldRenewalLeases(backing: backing)
        let identified = TestBarrier(), idle = TestBarrier()
        let socket = GatewayTestSocket(steps: [
            { .text(#"{"op":10,"d":{"heartbeat_interval":35000}}"#) },
            { try await identified.wait(); return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"session","resume_gateway_url":"wss://resume.discord.gg/"}}"#) },
            { try await idle.wait(); return nil }
        ], onSend: { if $0.opcode == 2 { identified.open() } })
        let discovery = try makeDiscovery()
        let startup = InProcessGatewayStartupCoordinator(botID: .init(rawValue: 1),
            limit: discovery.sessionStartLimit, clock: clock)
        let shard = GatewayShard(identity: try .init(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 2),
            token: try BotToken("synthetic-old-validation-control"), intents: 1, discovery: discovery,
            transport: GatewayTestTransport(sockets: [socket]), clock: clock, leases: leases, startup: startup,
            configuration: try .init(maximumReconnectAttempts: 0, leaseLifetime: .seconds(60)), random: { 1 })
        let owner = Task { try await shard.run() }
        var application: Task<Void, any Error>?
        var scenarioFailure: (any Error)?
        do {
            #expect(try await shard.nextEvents()?.map(\.name) == ["READY"])
            await leases.holdOldValidation()
            let presence = try GatewayPresence(status: .online)
            application = Task { try await shard.send(try GatewayCommand.updatePresence(presence)) }
            try await leases.oldValidationEntered.wait()
            try clock.advance(by: .seconds(30))
            try await leases.committed.wait()
            await leases.allowReturn.open()
            try await newRenewalSleep.wait()
            leases.allowOldValidation.open()
            try await application?.value
            #expect(await socket.sent.filter { $0.opcode == 3 }.count == 1)
            #expect(await shard.snapshot().phase == .ready)
        } catch { scenarioFailure = error }
        await leases.allowReturn.open(); leases.allowOldValidation.open(); idle.open()
        application?.cancel(); _ = try? await application?.value
        await shard.stop()
        do { try await owner.value } catch { if scenarioFailure == nil { scenarioFailure = error } }
        #expect(await backing.retainedLeaseCount() == 0)
        #expect(clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// A shorter externally issued lease renews at its actual half-life, not the configured 30 seconds.
    /// - Throws: Unexpected virtual-time, renewal or joined-cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cappedLeaseRenewsBeforeActualExpiry() async throws {
        let fixture = try HeldRenewalRuntime(cap: .seconds(8))
        let owner = Task { try await fixture.shard.run() }
        var scenarioFailure: (any Error)?
        do {
            #expect(try await fixture.shard.nextEvents()?.map(\.name) == ["READY"])
            while fixture.clock.pendingSleepCount < 2 { await Task.yield() }
            try fixture.clock.advance(by: .seconds(4) - .nanoseconds(1))
            #expect(await fixture.leases.committedTicket?.generation == nil)
            try fixture.clock.advance(by: .nanoseconds(1))
            try await fixture.leases.committed.wait()
            #expect(await fixture.leases.committedTicket?.generation == 2)
            #expect(await fixture.shard.snapshot().phase == .ready)
        } catch { scenarioFailure = error }
        await fixture.leases.allowReturn.open(); fixture.idle.open()
        await fixture.shard.stop()
        do { try await owner.value } catch { if scenarioFailure == nil { scenarioFailure = error } }
        #expect(await fixture.backing.retainedLeaseCount() == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// A failed remote release stays visible and retains authority until explicit reconciliation.
    /// - Throws: Unexpected fixture, renewal or reconciliation failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func renewedTicketReleaseFailureIsVisible() async throws {
        let fixture = try HeldRenewalRuntime()
        let owner = Task { try await fixture.shard.run() }
        var scenarioFailure: (any Error)?
        do {
            #expect(try await fixture.shard.nextEvents()?.map(\.name) == ["READY"])
            while fixture.clock.pendingSleepCount < 2 { await Task.yield() }
            try fixture.clock.advance(by: .seconds(30))
            try await fixture.leases.committed.wait()
            await fixture.leases.failRelease()
        } catch { scenarioFailure = error }
        await fixture.leases.allowReturn.open(); fixture.idle.open()
        await fixture.shard.stop()
        await #expect(throws: ShardOwnershipFailure.coordinatorUnavailable) { try await owner.value }
        #expect(await fixture.backing.retainedLeaseCount() == 1)
        if let ticket = await fixture.leases.committedTicket { await fixture.backing.release(ticket) }
        #expect(await fixture.backing.retainedLeaseCount() == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// A store-origin cancellation on an uncancelled caller is lost authority, not caller choice.
    /// - Throws: Unexpected fixture, callback or joined-cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func storeCancellationRetiresLiveShard() async throws {
        let fixture = try HeldRenewalRuntime()
        let owner = Task { try await fixture.shard.run() }
        var application: Task<Void, any Error>?
        var scenarioFailure: (any Error)?
        do {
            #expect(try await fixture.shard.nextEvents()?.map(\.name) == ["READY"])
            await fixture.leases.cancelNextValidation()
            let presence = try GatewayPresence(status: .online)
            application = Task { try await fixture.shard.send(try GatewayCommand.updatePresence(presence)) }
            if let application { await #expect(throws: CancellationError.self) { try await application.value } }
            #expect(await fixture.shard.snapshot().phase != .ready)
            #expect(await fixture.socket.sent.filter { $0.opcode == 3 }.isEmpty)
        } catch { scenarioFailure = error }
        fixture.idle.open()
        application?.cancel(); _ = try? await application?.value
        await fixture.shard.stop()
        await #expect(throws: CancellationError.self) { try await owner.value }
        #expect(await fixture.backing.retainedLeaseCount() == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// Canceling one application fence leaves the shared renewal and another caller usable.
    /// - Throws: Unexpected caller cancellation, replacement write or joined-cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cancelledFenceWaiterDoesNotCancelRenewal() async throws {
        let fixture = try HeldRenewalRuntime()
        let owner = Task { try await fixture.shard.run() }
        var first: Task<Void, any Error>?
        var scenarioFailure: (any Error)?
        do {
            #expect(try await fixture.shard.nextEvents()?.map(\.name) == ["READY"])
            while fixture.clock.pendingSleepCount < 2 { await Task.yield() }
            try fixture.clock.advance(by: .seconds(30))
            try await fixture.leases.committed.wait()
            let presence = try GatewayPresence(status: .online)
            let command = try GatewayCommand.updatePresence(presence)
            first = Task { try await fixture.shard.send(command) }
            // The same actor increments this count immediately before its first
            // fence; with renewal already visible, that fence registers its
            // waiter before a snapshot can observe the suspended write.
            while await fixture.shard.snapshot().applicationWrites == 0 { await Task.yield() }
            first?.cancel()
            if let first { await #expect(throws: CancellationError.self) { try await first.value } }
            #expect(await fixture.shard.snapshot().phase == .ready)
            #expect(await fixture.backing.retainedLeaseCount() == 1)
            #expect(await fixture.socket.sent.filter { $0.opcode == 3 }.isEmpty)
            await fixture.leases.allowReturn.open()
            try await fixture.shard.send(command)
            #expect(await fixture.socket.sent.filter { $0.opcode == 3 }.count == 1)
        } catch { scenarioFailure = error }
        await fixture.leases.allowReturn.open(); fixture.idle.open()
        first?.cancel(); _ = try? await first?.value
        await fixture.shard.stop()
        do { try await owner.value } catch { if scenarioFailure == nil { scenarioFailure = error } }
        #expect(await fixture.backing.retainedLeaseCount() == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// Revocation, coordinator outage and unknown remote commit all fail closed without a replacement send.
    /// - Parameter mode: Actual backing revocation, validation outage or lost post-commit return.
    /// - Throws: Unexpected fixture, renewal, validation or cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["revoked", "unavailable", "unknown", "malformed"])
    func renewalAuthorityLoss(mode: String) async throws {
        let fixture = try HeldRenewalRuntime()
        if mode == "unknown" { await fixture.leases.loseRenewalReturn() }
        if mode == "malformed" { await fixture.leases.returnMalformedTicket() }
        let finished = Mutex(false)
        let owner = Task {
            defer { finished.withLock { $0 = true } }
            try await fixture.shard.run()
        }
        var application: Task<Void, any Error>?
        var scenarioFailure: (any Error)?
        do {
            #expect(try await fixture.shard.nextEvents()?.map(\.name) == ["READY"])
            while fixture.clock.pendingSleepCount < 2 { await Task.yield() }
            try fixture.clock.advance(by: .seconds(30))
            try await fixture.leases.committed.wait()
            if mode == "unavailable" { await fixture.leases.makeUnavailable() }
            await fixture.leases.allowReturn.open()
            if mode == "unavailable" { try await fixture.leases.replacementAttempted.wait() }
            if mode == "revoked" {
                try await fixture.leases.replacementValidated.wait()
                if let ticket = await fixture.leases.committedTicket { await fixture.backing.release(ticket) }
                let presence = try GatewayPresence(status: .online)
                application = Task { try await fixture.shard.send(try GatewayCommand.updatePresence(presence)) }
                if let application {
                    do { try await application.value; Issue.record("Revoked ticket admitted a write") }
                    catch { /* Local authority rejection is expected. */ }
                }
                #expect(await fixture.socket.sent.filter { $0.opcode == 3 }.isEmpty)
            }
        } catch { scenarioFailure = error }
        await fixture.leases.allowReturn.open(); fixture.idle.open()
        application?.cancel(); _ = try? await application?.value
        if scenarioFailure == nil {
            for _ in 0..<10_000 {
                if finished.withLock({ $0 }) { break }
                await Task.yield()
            }
            if !finished.withLock({ $0 }) {
                Issue.record("Ownership failure did not finish the run")
                await fixture.shard.stop()
            }
        } else { await fixture.shard.stop() }
        if scenarioFailure == nil {
            if mode == "revoked" || mode == "malformed" {
                await #expect(throws: ShardOwnershipFailure.staleLease) { try await owner.value }
            } else {
                await #expect(throws: ShardOwnershipFailure.coordinatorUnavailable) { try await owner.value }
            }
        } else { _ = try? await owner.value }
        await fixture.shard.stop()
        #expect(await fixture.backing.retainedLeaseCount() == (mode == "unknown" || mode == "malformed" ? 1 : 0))
        if mode == "unknown" || mode == "malformed", let ticket = await fixture.leases.committedTicket {
            await fixture.backing.release(ticket)
        }
        #expect(await fixture.backing.retainedLeaseCount() == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
        if let scenarioFailure { throw scenarioFailure }
    }

    /// A received frame cannot decode or advance sequence until its real authority fence completes.
    /// - Parameters:
    ///   - delay: Deterministic authority residence, including a zero-delay control.
    ///   - fails: True returns a coordinator outage after the same held callback.
    /// - Throws: Unexpected fixture, barrier, interval or shutdown failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [Duration.zero, .milliseconds(17)], [false, true])
    func frameFenceSeparatesAuthorityFromDecode(delay: Duration, fails: Bool) async throws {
        let clock = ManualClock(), origin = clock.now
        let endpoints = Mutex<[DiscordIntervalEvent]>([])
        let observer = DiscordIntervalTiming(clockDomain: 6_303,
            sink: { event in endpoints.withLock { $0.append(event) } },
            now: { origin.duration(to: clock.now) })
        let backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let leases = ReceiptControlLeases(backing: backing)
        let identified = TestBarrier(), allowFrame = TestBarrier(), idle = TestBarrier()
        let socket = GatewayTestSocket(steps: [
            { .text(#"{"op":10,"d":{"heartbeat_interval":10000}}"#) },
            { try await identified.wait(); return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"session","resume_gateway_url":"wss://resume.discord.gg/"}}"#) },
            { try await allowFrame.wait(); return .text(#"{"op":0,"s":2,"t":"FUTURE_CONTROL","d":null}"#) },
            { try await idle.wait(); return nil }
        ], onSend: { if $0.opcode == 2 { identified.open() } })
        let transport = GatewayTestTransport(sockets: [socket])
        let discovery = try makeDiscovery()
        let startup = InProcessGatewayStartupCoordinator(botID: .init(rawValue: 1),
            limit: discovery.sessionStartLimit, clock: clock)
        let shard = GatewayShard(identity: try .init(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 2),
            token: try BotToken("synthetic-receipt-control"), intents: 1, discovery: discovery,
            transport: transport, clock: clock, leases: leases, startup: startup,
            configuration: try .init(maximumReconnectAttempts: 0), intervals: observer, random: { 1 })
        let owner = Task { try await shard.run() }
        #expect(try await shard.nextEvents()?.map(\.sequence) == [1])
        let before = endpoints.withLock { $0 }
        let decodesBefore = before.filter { $0.stage == .decode && $0.kind == .began }.count
        await leases.arm(fails: fails)
        allowFrame.open()
        try await leases.entered.wait()
        #expect(await shard.snapshot().sequence == 1)
        #expect(await shard.snapshot().bufferedEvents == 0)
        #expect(endpoints.withLock { $0.filter { $0.stage == .decode && $0.kind == .began }.count } == decodesBefore)
        try clock.advance(by: delay)
        leases.allowValidation.open()
        if fails {
            await #expect(throws: ShardOwnershipFailure.coordinatorUnavailable) { try await owner.value }
        } else {
            #expect(try await shard.nextEvents()?.map(\.sequence) == [2])
            await shard.stop()
            try await owner.value
        }
        let events = endpoints.withLock { $0 }
        let receipt = try #require(events.last { $0.stage == .socketReceipt && $0.kind == .ended })
        #expect(receipt.elapsedNanoseconds == (delay == .zero ? 0 : 17_000_000))
        #expect(receipt.outcome == (fails ? .failed : .succeeded))
        let validation = try #require(events.last { $0.stage == .leaseValidation && $0.kind == .ended })
        #expect(validation.elapsedNanoseconds == receipt.elapsedNanoseconds)
        #expect(validation.outcome == receipt.outcome)
        let decodes = events.filter { $0.stage == .decode && $0.kind == .ended }
        #expect(decodes.count == decodesBefore + (fails ? 0 : 1))
        #expect(decodes.allSatisfy { $0.elapsedNanoseconds == 0 })
        #expect(events.filter { $0.stage == .leaseValidation && $0.kind == .ended }.count == (await leases.validationCount))
        #expect(events.filter { $0.kind == .began }.count == events.filter { $0.kind == .ended }.count)
        #expect(await backing.retainedLeaseCount() == 0)
        #expect(await socket.closed)
        #expect(await shard.snapshot().bufferedEvents == 0)
        #expect(clock.pendingSleepCount == 0)
    }
}

/// Wraps one real atomic store and holds the committed replacement before return.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor HeldRenewalLeases: ShardLeaseStore {
    typealias LeaseClock = ManualClock
    let backing: InProcessShardLeaseStore<ManualClock>
    nonisolated let committed = TestBarrier()
    nonisolated let renewEntered = TestBarrier()
    nonisolated let oldValidationEntered = TestBarrier()
    nonisolated let allowOldValidation = TestBarrier()
    nonisolated let replacementValidated = TestBarrier()
    nonisolated let replacementAttempted = TestBarrier()
    let allowReturn = LeaseReturnGate()
    let beforeCommit = LeaseReturnGate()
    private let cap: Duration?
    private var holdsBeforeCommit = false
    private var holdsOldValidation = false
    private var cancelsValidation = false
    private var releaseFails = false
    private var unknownRenewalCommit = false
    private var malformedReturn = false
    private var validationUnavailable = false
    private var initialGeneration: UInt64?
    private(set) var committedTicket: ShardLease<ManualClock>?

    /// Keeps the real store available for independent authority and cleanup assertions.
    /// - Parameters:
    ///   - backing: The single-slot atomic store using the shard's injected clock.
    ///   - cap: Optional shorter external lifetime, applied to every issued ticket.
    init(backing: InProcessShardLeaseStore<ManualClock>, cap: Duration? = nil) {
        self.backing = backing; self.cap = cap
    }

    /// Holds the next renewal before the real store commits, for Stop-first cleanup.
    func holdBeforeCommit() { holdsBeforeCommit = true }

    /// Holds one old-ticket validation until a newer real ticket has committed.
    func holdOldValidation() { holdsOldValidation = true }

    /// Makes one uncancelled caller's next validation report a store-origin cancellation.
    func cancelNextValidation() { cancelsValidation = true }

    /// Fails release without deleting the backing record, modeling remote uncertainty.
    func failRelease() { releaseFails = true }

    /// Loses the store's return after a real N+1 commit, leaving remote outcome unknown to the shard.
    func loseRenewalReturn() { unknownRenewalCommit = true }

    /// Returns a forged other-owner ticket after the backing store commits the real N+1.
    func returnMalformedTicket() { malformedReturn = true }

    /// Makes the next and later validations fail closed while release remains usable.
    func makeUnavailable() { validationUnavailable = true }

    /// Acquires exactly one real ticket without test-side synthesis.
    /// - Parameters:
    ///   - shard: Validated shard identity.
    ///   - owner: Run-local worker identity.
    ///   - lifetime: Requested ticket lifetime.
    /// - Returns: The real store's issued ticket.
    /// - Throws: Real acquisition errors.
    func acquire(_ shard: ShardIdentity, owner: UUID, lifetime: Duration) async throws -> ShardLease<ManualClock> {
        let ticket = try await backing.acquire(shard, owner: owner, lifetime: min(lifetime, cap ?? lifetime))
        initialGeneration = ticket.generation
        return ticket
    }

    /// Validates the offered ticket against the committed generation.
    /// - Parameter lease: The exact shard ticket to check.
    /// - Throws: Real stale, expired or cancelled authority.
    func validate(_ lease: ShardLease<ManualClock>) async throws {
        if lease.generation != initialGeneration { replacementAttempted.open() }
        if validationUnavailable { throw ShardOwnershipFailure.coordinatorUnavailable }
        if cancelsValidation {
            cancelsValidation = false
            throw CancellationError()
        }
        if holdsOldValidation, lease.generation == initialGeneration {
            holdsOldValidation = false
            oldValidationEntered.open()
            try await allowOldValidation.wait()
        }
        try await backing.validate(lease)
        if lease.generation != initialGeneration { replacementValidated.open() }
    }

    /// Commits N+1 through the real store, then holds delivery through cancellation.
    /// - Parameters:
    ///   - lease: Old ticket being replaced.
    ///   - lifetime: Requested replacement lifetime.
    /// - Returns: The real committed replacement once the test opens the return gate.
    /// - Throws: Real pre-commit failures or an injected unknown post-commit return.
    func renew(_ lease: ShardLease<ManualClock>, lifetime: Duration) async throws -> ShardLease<ManualClock> {
        renewEntered.open()
        if holdsBeforeCommit {
            holdsBeforeCommit = false
            await beforeCommit.wait()
        }
        let replacement = try await backing.renew(lease, lifetime: min(lifetime, cap ?? lifetime))
        committedTicket = replacement
        committed.open()
        if unknownRenewalCommit { throw ShardOwnershipFailure.coordinatorUnavailable }
        await allowReturn.wait()
        if malformedReturn {
            return ShardLease(shard: replacement.shard, owner: UUID(), generation: replacement.generation,
                              expiresAt: replacement.expiresAt)
        }
        return replacement
    }

    /// Releases the exact ticket without affecting a newer generation.
    /// - Parameter lease: Ticket retained by the shard at joined cleanup.
    func release(_ lease: ShardLease<ManualClock>) async throws {
        if releaseFails { throw ShardOwnershipFailure.coordinatorUnavailable }
        await backing.release(lease)
    }
}

/// Deliberately noncancellable post-commit hold; the fixture always opens it before join.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor LeaseReturnGate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    /// Waits for test-controlled delivery after the store has already committed.
    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation in waiters.append(continuation) }
    }

    /// Allows every committed ticket to return, including after Stop cancelled its owner.
    func open() {
        guard !isOpen else { return }
        isOpen = true
        for waiter in waiters { waiter.resume() }
        waiters.removeAll()
    }
}

/// Small offline shard with a real lease store and one held renewal boundary.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct HeldRenewalRuntime {
    /// Injected monotonic time shared by store, shard and tests.
    let clock: ManualClock
    /// Authority whose actual ticket count is checked after joined cleanup.
    let backing: InProcessShardLeaseStore<ManualClock>
    /// Test-only decorator around the real authority.
    let leases: HeldRenewalLeases
    /// Scripted peer exposing actual outbound adapter writes.
    let socket: GatewayTestSocket
    /// Real shard actor under test.
    let shard: GatewayShard<ManualClock, HeldRenewalLeases>
    /// Fixture-owned last receive hold, opened before teardown.
    let idle: TestBarrier

    /// Creates one ready-capable peer without opening a network connection.
    /// - Parameters:
    ///   - cap: Optional external expiry cap, shorter than configured shard lifetime.
    ///   - heartbeatMilliseconds: Positive server interval for the scripted Hello.
    /// - Throws: Invalid test assignment, discovery, token or shard configuration.
    init(cap: Duration? = nil, heartbeatMilliseconds: Int = 35_000) throws {
        let clock = ManualClock()
        let backing = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let leases = HeldRenewalLeases(backing: backing, cap: cap)
        let identified = TestBarrier(), idle = TestBarrier()
        let socket = GatewayTestSocket(steps: [
            { .text("{\"op\":10,\"d\":{\"heartbeat_interval\":\(heartbeatMilliseconds)}}") },
            { try await identified.wait(); return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"session","resume_gateway_url":"wss://resume.discord.gg/"}}"#) },
            { try await idle.wait(); return nil }
        ], onSend: { if $0.opcode == 2 { identified.open() } })
        let discovery = try makeDiscovery()
        let startup = InProcessGatewayStartupCoordinator(botID: .init(rawValue: 1),
            limit: discovery.sessionStartLimit, clock: clock)
        let shard = GatewayShard(identity: try .init(botID: .init(rawValue: 1), topologyGeneration: 0, index: 0, count: 2),
            token: try BotToken("synthetic-renewal-runtime"), intents: 1, discovery: discovery,
            transport: GatewayTestTransport(sockets: [socket]), clock: clock, leases: leases, startup: startup,
            configuration: try .init(maximumReconnectAttempts: 0, leaseLifetime: .seconds(60)), random: { 1 })
        self.clock = clock; self.backing = backing; self.leases = leases
        self.socket = socket; self.shard = shard; self.idle = idle
    }
}

/// Decorates the actual in-process authority with one armed, cancellation-aware callback.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor ReceiptControlLeases: ShardLeaseStore {
    typealias LeaseClock = ManualClock
    let backing: InProcessShardLeaseStore<ManualClock>
    nonisolated let entered = TestBarrier()
    nonisolated let allowValidation = TestBarrier()
    private var nextFailure: Bool?
    private(set) var validationCount = 0

    /// Retains the test-owned authority without acquiring any ticket or starting tasks.
    /// - Parameter backing: Real bounded generation/expiry ledger shared with test cleanup assertions.
    init(backing: InProcessShardLeaseStore<ManualClock>) { self.backing = backing }

    /// Holds exactly the next validation, after authenticated READY has already drained.
    /// - Parameter fails: Whether the callback fails closed after release instead of validating.
    func arm(fails: Bool) { nextFailure = fails }

    /// Delegates acquisition unchanged to the actual bounded authority.
    /// - Parameters:
    ///   - shard: Complete shard identity to reserve.
    ///   - owner: Opaque runtime owner identifier.
    ///   - lifetime: Positive monotonic lifetime checked by the real ledger.
    /// - Returns: The real fencing ticket.
    /// - Throws: The real authority's cancellation, capacity or ownership failure.
    func acquire(_ shard: ShardIdentity, owner: UUID, lifetime: Duration) async throws -> ShardLease<ManualClock> {
        try await backing.acquire(shard, owner: owner, lifetime: lifetime)
    }

    /// Counts every actual fence and optionally holds one callback before validation.
    /// - Parameter lease: Current runtime ticket; no successful callback bypasses its ledger check.
    /// - Throws: Cancellation, the selected coordinator outage, or the ledger's stale/expired error.
    func validate(_ lease: ShardLease<ManualClock>) async throws {
        validationCount += 1
        if let fails = nextFailure {
            nextFailure = nil
            entered.open()
            try await allowValidation.wait()
            if fails { throw ShardOwnershipFailure.coordinatorUnavailable }
        }
        try await backing.validate(lease)
    }

    /// Preserves real renewal and generation replacement without injecting extra delay.
    /// - Parameters:
    ///   - lease: Ticket being replaced.
    ///   - lifetime: Requested positive renewal lifetime.
    /// - Returns: Real replacement ticket.
    /// - Throws: The ledger's cancellation or ownership failure.
    func renew(_ lease: ShardLease<ManualClock>, lifetime: Duration) async throws -> ShardLease<ManualClock> {
        try await backing.renew(lease, lifetime: lifetime)
    }

    /// Releases only the real owned ticket, including cancellation and failed-validation cleanup.
    /// - Parameter lease: Last ticket retained by the runtime.
    func release(_ lease: ShardLease<ManualClock>) async throws { await backing.release(lease) }
}
