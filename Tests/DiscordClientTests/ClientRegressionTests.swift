// File: Tests/DiscordClientTests/ClientRegressionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordClient
import DiscordCore
import DiscordGateway
import DiscordHTTP
import DiscordInteractions
import DiscordModels
import DiscordTransport
import DiscordTestSupport
import Foundation
import Synchronization
import Testing

/// Correlated facade delivery, cancellation-safe shutdown and observable terminal ownership failures.
@Suite("Client shutdown regressions", .timeLimit(.minutes(1)))
struct ClientRegressionTests {
    /// Private continuity keeps its typed error in both intake modes; arbitrary receivers fail closed.
    /// - Parameters:
    ///   - split: True selects the independently ordered transfer path.
    ///   - typed: True throws the known private hub continuity category, false an injected arbitrary error.
    /// - Throws: Unexpected scripted socket, client cleanup or retained-publication failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true], [false, true])
    func continuityFailureKeepsItsStage(split: Bool, typed: Bool) async throws {
        let offers = Mutex(0), replayedEffects = Mutex(0)
        let socket = SplitClientSocket(controlProcessed: TestBarrier())
        let fixture = try RegressionClientFixture(transportOverride: SplitClientTransport(sockets: [socket]),
            project: { event in
                if event.name == "INTERACTION_CREATE" { replayedEffects.withLock { $0 += 1 } }
            })
        try await fixture.client.setInteractionHandler({ _ in
            offers.withLock { $0 += 1 }
            if typed { throw GatewayEventDeliveryFailure.resynchronizationRequired }
            throw TestSupportFailure.scripted("private receiver detail")
        }, mode: split ? .split : .serial)
        let run = Task { try await fixture.client.run() }
        if typed {
            await #expect(throws: GatewayEventDeliveryFailure.resynchronizationRequired) { try await run.value }
        } else {
            await #expect(throws: ClientFailure.privateReceiverFailed) { try await run.value }
        }
        #expect(offers.withLock { $0 } == 1)
        #expect(replayedEffects.withLock { $0 } == 0)
        #expect(await fixture.hub.snapshot().bufferedBytes == 0)
        #expect(await fixture.budget.snapshot().rawBytes == 0)
        #expect(await socket.closed)
        #expect(fixture.clock.pendingSleepCount == 0)
    }

    /// A held active projection counts toward the additional transfer's exact 128-event and four-MiB bounds.
    /// - Parameter bytes: True fills the byte ceiling with four legal frames; false fills the count ceiling.
    /// - Throws: Unexpected bounded event construction or ordered-queue cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func orderedTransferLimitKeepsItsStage(bytes: Bool) async throws {
        let shard = try ShardIdentity(botID: UserID(rawValue: 42), topologyGeneration: 0, index: 0, count: 1)
        let queue = OrderedProjectionQueue(maximumEvents: 128, maximumBytes: 4_194_304)
        let admitted = bytes ? 4 : 128
        var accountedBytes = 0
        for sequence in 1...admitted {
            let event = try Self.transferEvent(shard: shard, sequence: sequence,
                targetBytes: bytes ? 1_048_576 : nil)
            accountedBytes += event.retainedByteCount
            let ordinal = try await queue.reserve(event)
            try await queue.commit(ordinal)
            if sequence == 1 {
                let active = try #require(try await queue.nextCommitted())
                #expect(active.ordinal == ordinal)
            }
        }
        let held = await queue.snapshot()
        #expect(held.events == admitted)
        #expect(held.bytes == accountedBytes)
        if bytes { #expect(held.bytes == 4_194_304) }
        let next = try Self.transferEvent(shard: shard, sequence: admitted + 1, targetBytes: nil)
        await #expect(throws: OrderedProjectionFailure.capacityExceeded) { _ = try await queue.reserve(next) }
        await queue.close()
        let cleared = await queue.snapshot()
        #expect(cleared.events == 0 && cleared.bytes == 0)
        let progress = await queue.progress()
        #expect(!progress.valid)
        await #expect(throws: OrderedProjectionFailure.closed) { _ = try await queue.reserve(next) }
    }

    /// The actual split client propagates transfer overflow while an earlier reducer holds its active entry.
    /// Pacing each socket frame after the private offer isolates the ordered queue from raw overflow.
    /// - Throws: Unexpected scripted socket, private offer, queue or joined cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func heldReducerSplitTransferOverflowKeepsItsStage() async throws {
        let priorEntered = TestBarrier(), priorRelease = TestBarrier(), firstOffer = TestBarrier()
        let offers = Mutex(0), replayedEffects = Mutex(0)
        let socket = SplitClientSocket(controlProcessed: priorEntered, transferBurst: firstOffer)
        let fixture = try RegressionClientFixture(transportOverride: SplitClientTransport(sockets: [socket]),
            project: { event in
                if event.name == "READY" {
                    priorEntered.open()
                    try await priorRelease.wait()
                }
                if event.name == "INTERACTION_CREATE" { replayedEffects.withLock { $0 += 1 } }
            }, shardConfiguration: try .init(maximumBufferedEvents: 2, maximumReconnectAttempts: 0))
        defer { priorRelease.open() }
        try await fixture.client.setInteractionHandler({ _ in
            offers.withLock { $0 += 1 }
            firstOffer.open()
        }, mode: .split)
        let run = Task { try await fixture.client.run() }
        try await priorEntered.wait()
        try await firstOffer.wait()
        await #expect(throws: OrderedProjectionFailure.capacityExceeded) { try await run.value }
        #expect(offers.withLock { $0 } == 1 && replayedEffects.withLock { $0 } == 0)
        #expect(await fixture.hub.snapshot().bufferedBytes == 0)
        #expect(await fixture.budget.snapshot().rawBytes == 0)
        #expect(await socket.closed)
        #expect(priorRelease.waitingCount == 0 && fixture.clock.pendingSleepCount == 0)
    }

    /// A public copy claimed before intake failure joins before its error is reported; no later claim can start.
    /// - Throws: Unexpected ordered-queue, hub or deterministic publication-gate failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func publicationClaimJoinsRacingContinuityBreak() async throws {
        let shard = try ShardIdentity(botID: UserID(rawValue: 42), topologyGeneration: 0, index: 0, count: 1)
        let first = try Self.transferEvent(shard: shard, sequence: 1, targetBytes: nil)
        let second = try Self.transferEvent(shard: shard, sequence: 2, targetBytes: nil)
        let queue = OrderedProjectionQueue(maximumEvents: 2, maximumBytes: 4_194_304)
        let hub = GatewayEventHub(configuration: try .init())
        let subscriber = try await hub.subscribe()
        let ordinal = try await queue.reserve(first)
        try await queue.commit(ordinal)
        _ = try #require(try await queue.nextCommitted())
        try await queue.beginPublication(ordinal)
        let entered = TestBarrier(), release = TestBarrier()
        let publication = Task {
            entered.open()
            try await release.wait()
            _ = await hub.publish(first)
            try await queue.complete(ordinal)
        }
        try await entered.wait()
        await queue.close()
        #expect(await queue.snapshot().bytes == first.retainedByteCount)
        await #expect(throws: OrderedProjectionFailure.closed) { _ = try await queue.reserve(second) }
        await #expect(throws: OrderedProjectionFailure.closed) { try await queue.beginPublication(ordinal) }
        release.open()
        await #expect(throws: OrderedProjectionFailure.closed) { try await publication.value }
        let cleared = await queue.snapshot()
        #expect(cleared.events == 0 && cleared.bytes == 0)
        var iterator = subscriber.makeAsyncIterator()
        #expect(try await iterator.next()?.sequence == 1)
        await subscriber.cancel()
        await hub.finish()
        #expect(await hub.snapshot().bufferedBytes == 0)
        let stoppedBeforeClaim = OrderedProjectionQueue(maximumEvents: 1, maximumBytes: 1_024)
        let later = try await stoppedBeforeClaim.reserve(second)
        try await stoppedBeforeClaim.commit(later)
        _ = try #require(try await stoppedBeforeClaim.nextCommitted())
        await stoppedBeforeClaim.close()
        await #expect(throws: OrderedProjectionFailure.closed) {
            try await stoppedBeforeClaim.beginPublication(later)
        }
        #expect(await stoppedBeforeClaim.snapshot().bytes == 0)
        let cancelledBeforeClaim = OrderedProjectionQueue(maximumEvents: 1, maximumBytes: 1_024)
        let cancelledOrdinal = try await cancelledBeforeClaim.reserve(second)
        try await cancelledBeforeClaim.commit(cancelledOrdinal)
        _ = try #require(try await cancelledBeforeClaim.nextCommitted())
        let attempt = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await cancelledBeforeClaim.beginPublication(cancelledOrdinal)
        }
        await #expect(throws: CancellationError.self) { try await attempt.value }
        #expect(await cancelledBeforeClaim.progress().valid)
        await cancelledBeforeClaim.close()
        #expect(await cancelledBeforeClaim.snapshot().bytes == 0)
        #expect(release.waitingCount == 0)
    }

    /// Creates an accurately charged event for a transfer count or exact wire-byte boundary.
    /// - Parameters:
    ///   - shard: Fixed synthetic owner for the run-local queue.
    ///   - sequence: Monotonic synthetic arrival ordinal encoded as a Gateway sequence.
    ///   - targetBytes: Complete envelope target, nil for a small null payload.
    /// - Returns: A valid event within the default one-MiB frame limit.
    /// - Throws: Invalid fixture envelope or a target smaller than its fixed JSON fields.
    private static func transferEvent(shard: ShardIdentity, sequence: Int, targetBytes: Int?) throws -> GatewayEvent {
        guard let targetBytes else {
            return try GatewayEvent(shard: shard, name: "FUTURE", sequence: Int64(sequence), data: .null)
        }
        let empty = try GatewayEvent(shard: shard, name: "FUTURE", sequence: Int64(sequence), data: .string(""))
        guard targetBytes >= empty.retainedByteCount else { throw TestSupportFailure.capacityExceeded }
        let event = try GatewayEvent(shard: shard, name: "FUTURE", sequence: Int64(sequence),
            data: .string(String(repeating: "x", count: targetBytes - empty.retainedByteCount)))
        #expect(event.retainedByteCount == targetBytes)
        return event
    }

    /// A reducer failure keeps the projection stage in both serial and split clients after joined cleanup.
    /// - Parameter split: Whether the package-only ordered intake is selected for this run.
    /// - Throws: Unexpected discovery, socket, projection or owned cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func projectionFailureKeepsItsStage(split: Bool) async throws {
        let projected = Mutex(0)
        let fixture = try RegressionClientFixture(project: { event in
            if event.name == "READY" {
                projected.withLock { $0 += 1 }
                throw TestSupportFailure.scripted("private reducer detail")
            }
        })
        if split { try await fixture.client.setInteractionHandler({ _ in }, mode: .split) }
        await #expect(throws: OrderedProjectionFailure.projectionFailed) { try await fixture.client.run() }
        #expect(projected.withLock { $0 } == 1)
        #expect(await fixture.hub.snapshot().bufferedBytes == 0)
        #expect(await fixture.budget.snapshot().rawBytes == 0)
        #expect(await fixture.socket.closed)
        #expect(fixture.clock.pendingSleepCount == 0)
    }

    /// Stop during a reducer wait cannot publish its event after cancellation, even if the reducer returns.
    /// - Parameter split: True selects ordered transfer; false exercises the compatible serial catch.
    /// - Throws: Unexpected scripted socket, cancellation, public delivery or joined cleanup failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func stopDuringHeldProjectionPublishesNoLateCopy(split: Bool) async throws {
        let entered = TestBarrier(), release = TestBarrier(), cancelled = TestBarrier()
        let fixture = try RegressionClientFixture(project: { event in
            if event.name == "READY" {
                entered.open()
                do { try await release.wait() }
                catch is CancellationError { cancelled.open() }
            }
        })
        let subscription = try await fixture.hub.subscribe()
        if split { try await fixture.client.setInteractionHandler({ _ in }, mode: .split) }
        let run = Task { try await fixture.client.run() }
        try await entered.wait()
        let stop = Task { await fixture.client.shutdown() }
        try await cancelled.wait()
        release.open()
        await stop.value
        try await run.value
        var iterator = subscription.makeAsyncIterator()
        #expect(try await iterator.next() == nil)
        #expect(await fixture.hub.snapshot().bufferedBytes == 0)
        #expect(await fixture.budget.snapshot().rawBytes == 0)
        #expect(await fixture.socket.closed)
        #expect(fixture.clock.pendingSleepCount == 0)
    }

    /// A dispatch received before RESUMED is public projection only; the next ready dispatch is privately offered.
    /// - Throws: Unexpected reconnect, socket, projection or joined client failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func preResumeInteractionIsProjectionOnly() async throws {
        let firstClosed = Mutex(false), retryScheduled = TestBarrier()
        let clock = ManualClock(onSleepScheduled: {
            if firstClosed.withLock({ $0 }) { retryScheduled.open() }
        })
        let first = ResumeClientSocket(mode: .first, onClose: { firstClosed.withLock { $0 = true } })
        let second = ResumeClientSocket(mode: .resumed)
        let transport = SplitClientTransport(sockets: [first, second])
        let projectionEntered = TestBarrier(), projectionRelease = TestBarrier(), liveOffered = TestBarrier()
        let offers = RegressionOfferRecord()
        let fixture = try RegressionClientFixture(transportOverride: transport, project: { event in
            if event.socketGeneration == 2, event.sequence == 2 {
                projectionEntered.open()
                try await projectionRelease.wait()
            }
        }, clock: clock)
        let subscription = try await fixture.hub.subscribe()
        try await fixture.client.setInteractionHandler({ event in
            await offers.record(event)
            if event.socketGeneration == 2, event.sequence == 4 { liveOffered.open() }
        }, mode: .split)
        let owner = Task { try await fixture.client.run() }
        try await first.closedSignal.wait()
        try await retryScheduled.wait()
        try fixture.clock.advance(by: .seconds(1))
        try await transport.secondConnected.wait()
        #expect(await transport.connectionCount == 2)
        try await projectionEntered.wait()
        try await liveOffered.wait()
        #expect(await offers.sequences == [4])
        let callback = try ScriptedHTTPTransport(steps: [{ request in
            #expect(request.method == "POST")
            #expect(request.url.path == "/api/v10/interactions/2/resume-token-2/callback")
            #expect(!request.headers.contains { $0.name.lowercased() == "authorization" })
            return HTTPResponse(status: 204)
        }])
        let callbackRates = RateLimitCoordinator(clock: fixture.clock)
        let callbackClient = RESTClient(credential: .interaction(try InteractionToken("resume-token-2")),
            identity: RateLimitIdentity(), transport: callback, coordinator: callbackRates,
            clock: fixture.clock, retryPolicy: .init(maximumAttempts: 1))
        #expect(await callback.executionCount == 0)
        let liveEvent = try #require(await offers.liveEvent())
        let age = try #require(liveEvent.elapsedSinceReceipt)
        let interaction = try Interaction(data: try liveEvent.data.serialized())
        let responseClock = InteractionClock(fixture.clock)
        let responder = InteractionResponder(interaction: interaction, deliveryMode: .gateway,
            clock: responseClock, sink: .rest(interaction: interaction, initialClient: callbackClient,
                continuationClient: callbackClient, clock: fixture.clock),
            admission: try InteractionAcknowledgementAdmission(), receivedAt: responseClock.now - age)
        try await responder.deferResponse()
        #expect(await responder.snapshot() == .acknowledged(.deferredChannelMessageWithSource))
        await #expect(throws: InteractionLifecycleError.alreadyAcknowledged) { try await responder.deferResponse() }
        #expect(await callback.executionCount == 1)
        var iterator = subscription.makeAsyncIterator()
        #expect(try await iterator.next()?.sequence == 1)
        #expect(await fixture.hub.snapshot().bufferedEvents == 0)
        projectionRelease.open()
        var publicSequences: [Int64] = []
        for _ in 0..<3 { publicSequences.append(try #require(try await iterator.next()?.sequence)) }
        #expect(publicSequences == [2, 3, 4])
        await fixture.client.shutdown()
        try await owner.value
        #expect(await fixture.budget.snapshot().rawBytes == 0)
        #expect(await fixture.hub.snapshot().bufferedBytes == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
        await callbackRates.close()
    }

    /// A held projection on shard zero cannot block its trusted next offer, control read or another shard.
    /// - Throws: Unexpected socket, bounded publication or joined client failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func splitIntakePreservesControlAndOtherShardProgress() async throws {
        let priorEntered = TestBarrier(), priorRelease = TestBarrier()
        let otherProjected = TestBarrier(), privateOffered = TestBarrier(), controlProcessed = TestBarrier()
        let transport = SplitClientTransport(sockets: [
            SplitClientSocket(controlProcessed: controlProcessed),
            SplitClientSocket(controlProcessed: controlProcessed)
        ])
        let fixture = try RegressionClientFixture(discoveryShards: 2, transportOverride: transport, project: { event in
            if event.shard.index == 0 && event.name == "FUTURE" {
                priorEntered.open()
                try await priorRelease.wait()
            }
            if event.shard.index == 1 && event.name == "FUTURE" { otherProjected.open() }
        })
        let subscription = try await fixture.hub.subscribe()
        try await fixture.client.setInteractionHandler({ event in
            if event.shard.index == 0, event.name == "INTERACTION_CREATE" { privateOffered.open() }
        }, mode: .split)
        let owner = Task { try await fixture.client.run() }
        try await priorEntered.wait()
        try await privateOffered.wait()
        try await controlProcessed.wait()
        try await otherProjected.wait()
        var iterator = subscription.makeAsyncIterator()
        var beforeRelease: [GatewayEvent] = []
        while !beforeRelease.contains(where: { $0.shard.index == 1 && $0.sequence == 2 }) {
            beforeRelease.append(try #require(try await iterator.next()))
        }
        #expect(!beforeRelease.contains(where: { $0.shard.index == 0 && $0.sequence == 2 }))
        priorRelease.open()
        var heldShard: [Int64] = []
        while heldShard.count < 2 {
            let event = try #require(try await iterator.next())
            if event.shard.index == 0, let sequence = event.sequence, sequence > 1 { heldShard.append(sequence) }
        }
        #expect(heldShard == [2, 3])
        await fixture.client.shutdown()
        try await owner.value
        #expect(await fixture.budget.snapshot().rawBytes == 0)
        #expect(await fixture.hub.snapshot().bufferedBytes == 0)
        #expect(controlProcessed.waitingCount == 0 && priorRelease.waitingCount == 0)
    }

    /// A live typed request receives its correlated chunk while the same event remains independently broadcast.
    /// Invalid shard selection is rejected while running without transmitting or consuming correlation state;
    /// the subsequent valid request succeeds, and ordinary shutdown releases every runtime resource.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func correlatedFacadeRequestAndRunningShardSelection() async throws {
        let fixture = try RegressionClientFixture(respondToMemberRequests: true)
        let subscription = try await fixture.hub.subscribe()
        let run = Task { try await fixture.client.run() }
        var iterator = subscription.makeAsyncIterator()
        #expect(try await iterator.next()?.name == "READY")
        #expect(await fixture.client.snapshot().ready)
        let command = try GatewayCommand.requestGuildMembers(guildID: GuildID(rawValue: 1),
            userIDs: [UserID(rawValue: 42)], nonce: "facade-request")
        await #expect(throws: ClientFailure.notReady) {
            try await fixture.client.send(.updatePresence(try GatewayPresence()), shardIndex: 99)
        }
        await #expect(throws: ClientFailure.notReady) {
            try await fixture.client.request(command, shardIndex: 99)
        }
        #expect(await fixture.socket.memberRequestCount == 0)
        let result = try await fixture.client.request(command, shardIndex: 0)
        #expect(result.events.count == 1)
        let correlated = try #require(result.events.first)
        #expect(correlated.name == "GUILD_MEMBERS_CHUNK")
        #expect(correlated.sequence == 2)
        #expect(correlated.shard.index == 0)
        #expect(correlated.socketGeneration == 1)
        let broadcast = try #require(try await iterator.next())
        #expect(broadcast.name == correlated.name)
        #expect(broadcast.sequence == correlated.sequence)
        #expect(broadcast.data == correlated.data)
        #expect(broadcast.socketGeneration == correlated.socketGeneration)
        #expect(await fixture.socket.memberRequestCount == 1)
        await fixture.client.shutdown()
        try await run.value
        #expect(try await iterator.next() == nil)
        #expect(await fixture.client.snapshot().phase == .stopped)
        #expect(await fixture.budget.snapshot().clients == 0)
        #expect(await fixture.leases.retainedCount() == 0)
        #expect(await fixture.socket.closed)
        #expect(await fixture.hub.snapshot().subscriptions == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
    }

    /// Client readiness follows the live shard owner before a held peer-code query completes.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func clientReadinessWithdrawnBeforePeerInspection() async throws {
        let reconnect = TestBarrier(), peerCode = TestBarrier()
        let socket = RegressionClientSocket(reconnectAfterReady: reconnect, peerCodeGate: peerCode)
        let fixture = try RegressionClientFixture(
            transportOverride: ScriptedWebSocketTransport(connection: socket),
            shardConfiguration: try GatewayShardConfiguration(maximumReconnectAttempts: 0))
        let subscription = try await fixture.hub.subscribe()
        let run = Task { try await fixture.client.run() }
        var events = subscription.makeAsyncIterator()
        #expect(try await events.next()?.name == "READY")
        #expect(await fixture.client.snapshot().ready)
        reconnect.open()
        while peerCode.waitingCount != 1 { await Task.yield() }
        let snapshot = await fixture.client.snapshot()
        #expect(snapshot.phase == .running)
        #expect(snapshot.shards.count == 1)
        #expect(snapshot.shards.first?.phase == .reconnecting)
        #expect(!snapshot.ready)
        peerCode.open()
        await #expect(throws: GatewayFailure.fatalClose(4004)) { try await run.value }
        #expect(await fixture.client.snapshot().phase == .failed)
        #expect(await socket.closed)
        #expect(await fixture.leases.retainedCount() == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
    }

    /// A queued private interaction cannot enter business work after its socket retires.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func retiringSocketInvalidatesHeldTrustedAdmission() async throws {
        let start = TestBarrier(), projectionEntered = TestBarrier(), projectionRelease = TestBarrier()
        let handlerEntered = TestBarrier(), handlerRelease = TestBarrier(), handlerDone = TestBarrier()
        let peerCode = TestBarrier(), businessEntries = Mutex(0)
        let socket = RegressionClientSocket(peerCodeGate: peerCode, retiringInteraction: start)
        let fixture = try RegressionClientFixture(
            transportOverride: ScriptedWebSocketTransport(connection: socket),
            project: { event in
                if event.name == "FUTURE" {
                    projectionEntered.open()
                    try await projectionRelease.wait()
                }
            }, shardConfiguration: try GatewayShardConfiguration(maximumReconnectAttempts: 0))
        try await fixture.client.setInteractionHandler({ event in
            guard event.name == "INTERACTION_CREATE", let admission = event.projectionAdmission else { return }
            handlerEntered.open()
            try await handlerRelease.wait()
            let observation = await admission.observe()
            if observation.valid { businessEntries.withLock { $0 += 1 } }
            handlerDone.open()
        }, mode: .split)
        let subscription = try await fixture.hub.subscribe()
        let run = Task { try await fixture.client.run() }
        var events = subscription.makeAsyncIterator()
        #expect(try await events.next()?.name == "READY")
        start.open()
        try await projectionEntered.wait()
        try await handlerEntered.wait()
        while peerCode.waitingCount != 1 { await Task.yield() }
        #expect(!(await fixture.client.snapshot().ready))
        handlerRelease.open()
        try await handlerDone.wait()
        #expect(businessEntries.withLock { $0 } == 0)
        projectionRelease.open(); peerCode.open()
        await #expect(throws: GatewayFailure.fatalClose(4004)) { try await run.value }
        #expect(await fixture.hub.snapshot().bufferedBytes == 0)
        #expect(await fixture.budget.snapshot().rawBytes == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
    }

    /// A cancelled shutdown caller and an independent waiter both remain joined until owner cleanup finishes.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cancelledShutdownWaiterCannotReleaseOtherWaiters() async throws {
        let fixture = try RegressionClientFixture(holdCleanup: true)
        let subscription = try await fixture.hub.subscribe()
        let run = Task { try await fixture.client.run() }
        var iterator = subscription.makeAsyncIterator()
        #expect(try await iterator.next()?.name == "READY")
        let observations = ShutdownObservations()
        let shutdown = Task {
            await fixture.client.shutdown()
            await observations.record(cleanupFinished: await fixture.cleanup.completed)
        }
        try await fixture.cleanup.entered.wait()
        let otherStarted = TestBarrier()
        let other = Task {
            otherStarted.open()
            await fixture.client.shutdown()
            await observations.record(cleanupFinished: await fixture.cleanup.completed)
        }
        try await otherStarted.wait()
        shutdown.cancel()
        // Give the cancelled waiter runnable turns while cleanup remains explicitly blocked.
        // This uses cooperative scheduling only, without a wall-clock timing dependency.
        for _ in 0..<128 { await Task.yield() }
        #expect(await observations.returned == 0)
        #expect(await fixture.cleanup.completed == false)
        await fixture.cleanup.unblock()
        await shutdown.value
        await other.value
        try await run.value
        #expect(await observations.returned == 2)
        #expect(await observations.returnedBeforeCleanup == false)
        #expect(await fixture.cleanup.count == 1)
        #expect(await fixture.budget.snapshot().clients == 0)
        #expect(await fixture.leases.retainedCount() == 0)
        #expect(await fixture.socket.closed)
        #expect(await fixture.hub.snapshot().subscriptions == 0)
    }

    /// Lease-release failure remains observable after ingestion EOF or an earlier explicit shutdown signal.
    /// - Parameter explicitShutdown: Stops the client instead of requesting a fatal peer close.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func terminalLeaseReleaseFailureIsNotMasked(_ explicitShutdown: Bool) async throws {
        let fixture = try RegressionClientFixture(failRelease: true, holdRelease: true)
        let subscription = try await fixture.hub.subscribe()
        let run = Task { try await fixture.client.run() }
        var iterator = subscription.makeAsyncIterator()
        #expect(try await iterator.next()?.name == "READY")
        let shutdown: Task<Void, Never>?
        if explicitShutdown { shutdown = Task { await fixture.client.shutdown() } }
        else { shutdown = nil; fixture.socket.peerClose.open() }
        // Shard.finish closes ingestion before this deliberately held remote release.
        // Joining only the earlier ingestion/shutdown completion would hide its later error.
        try await fixture.leases.releaseEntered.wait()
        #expect(await fixture.budget.snapshot().clients == 1)
        await fixture.leases.allowRelease()
        await #expect(throws: ShardOwnershipFailure.coordinatorUnavailable) { try await run.value }
        await shutdown?.value
        #expect(await fixture.client.snapshot().phase == .failed)
        #expect(await fixture.cleanup.count == 1)
        #expect(await fixture.budget.snapshot().clients == 0)
        #expect(await fixture.leases.releaseCalls == 1)
        // A failed external release cannot claim handoff: authority is retained until expiry.
        #expect(await fixture.leases.retainedCount() == 1)
        #expect(await fixture.socket.closed)
        #expect(await fixture.hub.snapshot().subscriptions == 0)
        #expect(fixture.clock.pendingSleepCount == 0)
    }
}

/// Owns a single deterministic credential-free bot session and explicit cleanup/failure gates.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct RegressionClientFixture {
    let clock: ManualClock
    let hub: GatewayEventHub
    let budget: ClientResourceBudget
    let leases: RegressionLeases
    let socket: RegressionClientSocket
    let cleanup: RegressionCleanup
    let client: DiscordClient<ManualClock, RegressionLeases>

    /// Creates bounded dependencies without running HTTP, Gateway, or user callbacks.
    /// - Parameters:
    ///   - holdCleanup: Keeps owner cleanup parked until `cleanup.unblock`, default false.
    ///   - failRelease: Throws a closed coordinator outage during remote release, default false.
    ///   - holdRelease: Parks release until `leases.allowRelease`, ignoring caller cancellation as cleanup must.
    ///   - respondToMemberRequests: Emits one complete correlated member chunk after an opcode-8 request,
    ///     default false; the targeted-user form requires no privileged member intent.
    ///   - discoveryShards: One or two scripted topology members; max concurrency matches the selection.
    ///   - transportOverride: Optional fixture-owned socket factory for multi-shard or reconnect controls.
    ///   - project: Optional cooperative projection seam, default empty.
    ///   - clock: Shared deterministic clock, default a fresh private instance.
    ///   - shardConfiguration: Optional raw and ordered bounds for an isolated overflow control.
    /// - Throws: Invalid fixture transport, credential sentinel, or runtime-bound construction errors.
    init(holdCleanup: Bool = false, failRelease: Bool = false, holdRelease: Bool = false,
         respondToMemberRequests: Bool = false, discoveryShards: Int = 1,
         transportOverride: (any WebSocketTransport)? = nil,
         project: @escaping @Sendable (GatewayEvent) async throws -> Void = { _ in },
         clock: ManualClock = ManualClock(), shardConfiguration: GatewayShardConfiguration? = nil) throws {
        self.clock = clock
        hub = GatewayEventHub(configuration: try .init())
        budget = try ClientResourceBudget()
        leases = try RegressionLeases(clock: clock, failRelease: failRelease, holdRelease: holdRelease)
        socket = RegressionClientSocket(respondToMemberRequests: respondToMemberRequests)
        cleanup = RegressionCleanup(hold: holdCleanup)
        let transport = try ScriptedHTTPTransport(steps: [{ _ in
            let json = "{\"url\":\"wss://gateway.discord.gg\",\"shards\":\(discoveryShards),\"session_start_limit\":{\"total\":100,\"remaining\":100,\"reset_after\":3600000,\"max_concurrency\":\(discoveryShards)}}"
            let body = RegressionResponseBody(Data(json.utf8))
            return HTTPResponse(status: 200, body: try BodyStream(maximumChunkBytes: 4_096,
                next: { await body.take() }, close: { await body.clear() }))
        }])
        let rest = RESTClient(credential: .bot(try BotToken("regression-test-sentinel")), identity: RateLimitIdentity(),
            transport: transport, coordinator: RateLimitCoordinator(clock: clock), clock: clock)
        let authority = try ClientAuthority(botID: UserID(rawValue: 42), clock: clock, budget: budget)
        let cleanup = cleanup
        client = DiscordClient(token: try BotToken("regression-test-sentinel"),
            configuration: try ClientConfiguration(intents: [.guilds], shard: shardConfiguration ?? .init()), services: ServiceContext(rest: rest),
            transport: transportOverride ?? ScriptedWebSocketTransport(connection: socket), clock: clock, leases: leases,
            authority: authority, events: hub, project: project, cleanup: { await cleanup.perform() })
    }
}

/// Single remote-release gate is intentionally uncancellable to model mandatory cleanup after owner cancellation.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor RegressionLeases: ShardLeaseStore {
    typealias LeaseClock = ManualClock
    nonisolated let releaseEntered = TestBarrier()
    private let base: InProcessShardLeaseStore<ManualClock>
    private let failRelease: Bool
    private var releaseAllowed: Bool
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    private(set) var releaseCalls = 0

    /// Retains finite ownership state with an optional release outage and explicit noncancellable hold.
    /// - Parameters:
    ///   - clock: Injected monotonic clock shared with client and startup.
    ///   - failRelease: Whether release throws while retaining the original authority.
    ///   - holdRelease: Whether release awaits an explicit test signal.
    /// - Throws: Invalid base ownership capacity, fixed at two for this fixture.
    init(clock: ManualClock, failRelease: Bool, holdRelease: Bool) throws {
        base = try InProcessShardLeaseStore(clock: clock, maximumLeases: 2)
        self.failRelease = failRelease
        releaseAllowed = !holdRelease
    }

    /// Delegates atomic acquisition to the real in-process lease ledger.
    /// - Parameters:
    ///   - shard: Requested fixed-topology session.
    ///   - owner: Nonsecret worker identity.
    ///   - lifetime: Positive requested lease duration.
    /// - Returns: The real validated ownership ticket.
    /// - Throws: Base cancellation, capacity, topology, or existing-owner failures.
    func acquire(_ shard: ShardIdentity, owner: UUID, lifetime: Duration) async throws -> ShardLease<ManualClock> {
        try await base.acquire(shard, owner: owner, lifetime: lifetime)
    }

    /// Delegates fenced authority validation without changing stored ownership.
    /// - Parameter lease: Current ticket to verify.
    /// - Throws: Cancellation or stale/expired ownership.
    func validate(_ lease: ShardLease<ManualClock>) async throws { try await base.validate(lease) }

    /// Delegates replacement fencing and monotonic expiry to the real ledger.
    /// - Parameters:
    ///   - lease: Current ticket to renew.
    ///   - lifetime: Positive replacement duration from the injected instant.
    /// - Returns: A fresh ticket superseding the prior expiry/generation.
    /// - Throws: Base cancellation, invalid lifetime, or stale ownership.
    func renew(_ lease: ShardLease<ManualClock>, lifetime: Duration) async throws -> ShardLease<ManualClock> {
        try await base.renew(lease, lifetime: lifetime)
    }

    /// Records release before its explicit hold, then preserves or relinquishes authority as configured.
    /// - Parameter lease: Current ticket; cleanup remains callable from cancelled client children.
    /// - Throws: `coordinatorUnavailable` after the hold for configured outage; no arbitrary payload text escapes.
    func release(_ lease: ShardLease<ManualClock>) async throws {
        releaseCalls += 1
        releaseEntered.open()
        if !releaseAllowed { await withCheckedContinuation { releaseWaiter = $0 } }
        if failRelease { throw ShardOwnershipFailure.coordinatorUnavailable }
        await base.release(lease)
    }

    /// Allows the single held cleanup call to continue; repeated signals are harmless.
    func allowRelease() {
        releaseAllowed = true
        releaseWaiter?.resume()
        releaseWaiter = nil
    }

    /// Reads the actual retained ownership count after successful or failed release.
    /// - Returns: Zero after successful cleanup, one while an injected outage retains its ticket.
    func retainedCount() async -> Int { await base.retainedLeaseCount() }
}

/// Single callback cleanup gate makes premature shutdown completion observable without wall-clock delays.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor RegressionCleanup {
    nonisolated let entered = TestBarrier()
    private var hold: Bool
    private var waiter: CheckedContinuation<Void, Never>?
    private(set) var count = 0
    private(set) var completed = false

    /// Configures an optional owner-cleanup hold without starting any task.
    /// - Parameter hold: Whether the cleanup operation waits for the test's unblock signal.
    init(hold: Bool) { self.hold = hold }

    /// Records invocation and completes only after the explicit cleanup hold is released.
    /// The continuation deliberately ignores cancellation, modelling required owner cleanup.
    func perform() async {
        count += 1
        entered.open()
        if hold { await withCheckedContinuation { waiter = $0 } }
        completed = true
    }

    /// Releases held cleanup exactly once; early or repeated calls are harmless.
    func unblock() {
        hold = false
        waiter?.resume()
        waiter = nil
    }
}

/// Records whether any shutdown caller returned before the owner finished cleanup.
private actor ShutdownObservations {
    private(set) var returned = 0
    private(set) var returnedBeforeCleanup = false

    /// Adds one completed caller and retains any observed premature-return evidence.
    /// - Parameter cleanupFinished: Cleanup completion observed immediately after shutdown returns.
    func record(cleanupFinished: Bool) {
        returned += 1
        returnedBeforeCleanup = returnedBeforeCleanup || !cleanupFinished
    }
}

/// Single-response body ownership for authenticated discovery fixtures.
private actor RegressionResponseBody {
    private var data: Data?
    /// Stores the bounded discovery JSON until its first pull.
    /// - Parameter data: Small credential-free complete response, less than 4,096 bytes.
    init(_ data: Data) { self.data = data }
    /// Transfers the response once and returns EOF on every later pull.
    /// - Returns: Original bytes, or nil after transfer/close.
    func take() -> Data? { defer { data = nil }; return data }
    /// Discards unread bytes; repeated close is harmless.
    func clear() { data = nil }
}

/// One optional correlated reply and controlled EOF exercise live requests and owner-stop cleanup.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor RegressionClientSocket: WebSocketSessionConnection {
    nonisolated let peerClose = TestBarrier()
    private let identified = TestBarrier()
    private let requestAvailable = TestBarrier()
    /// Optional controlled server Reconnect after READY, independent of response injection.
    private let reconnectAfterReady: TestBarrier?
    /// Optional peer-code inspection gate for first-signal readiness tests.
    private let peerCodeGate: TestBarrier?
    /// Optional dispatch/reconnect script after READY for held private admission.
    private let retiringInteraction: TestBarrier?
    private let respondToMemberRequests: Bool
    private var response: WebSocketMessage?
    private var index = 0
    private(set) var memberRequestCount = 0
    private(set) var closed = false

    /// Configures a task-free scripted peer with at most one bounded correlated response.
    /// - Parameters:
    ///   - respondToMemberRequests: Whether the first opcode-8 command unlocks a complete chunk.
    ///   - reconnectAfterReady: Optional gate causing opcode 7 after an observed READY.
    ///   - peerCodeGate: Optional gate holding numeric close-code inspection after retirement.
    ///   - retiringInteraction: Optional gate before a queued FUTURE, interaction and reconnect.
    init(respondToMemberRequests: Bool = false, reconnectAfterReady: TestBarrier? = nil,
         peerCodeGate: TestBarrier? = nil, retiringInteraction: TestBarrier? = nil) {
        self.respondToMemberRequests = respondToMemberRequests
        self.reconnectAfterReady = reconnectAfterReady; self.peerCodeGate = peerCodeGate
        self.retiringInteraction = retiringInteraction
    }

    /// Observes Identify without retaining credentials and optionally constructs one correlated member chunk.
    /// - Parameters:
    ///   - message: Complete bounded JSON Gateway command.
    ///   - context: Caller cancellation/deadline context.
    /// - Throws: Context, malformed JSON, invalid test request fields, or serialization errors.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws where C.Duration == Duration {
        try context.check()
        guard case .text(let text) = message, case .object(let value) = try JSONValue.parse(text),
              case .number(let opcode) = value["op"] else { throw GatewayFailure.invalidPayload }
        if opcode.rawValue == "2" { identified.open() }
        if opcode.rawValue == "8" {
            memberRequestCount += 1
            guard respondToMemberRequests, memberRequestCount == 1,
                  case .object(let data) = value["d"], case .string(let guild) = data["guild_id"],
                  case .string(let nonce) = data["nonce"] else { throw GatewayFailure.invalidPayload }
            let envelope: JSONValue = .object([
                "op": .number(try JSONNumber(rawValue: "0")), "t": .string("GUILD_MEMBERS_CHUNK"),
                "s": .number(try JSONNumber(rawValue: "2")), "d": .object([
                    "guild_id": .string(guild), "nonce": .string(nonce), "members": .array([]),
                    "chunk_index": .number(try JSONNumber(rawValue: "0")),
                    "chunk_count": .number(try JSONNumber(rawValue: "1"))])])
            response = .text(String(decoding: try envelope.serialized(), as: UTF8.self))
            requestAvailable.open()
        }
    }

    /// Emits Hello, authenticated READY and an optional request-gated chunk before controlled peer EOF.
    /// - Parameter context: Caller cancellation/deadline context.
    /// - Returns: Next complete protocol frame or nil after the peer/owner closes.
    /// - Throws: Cancellation or context failures; every suspension cooperates with sibling cleanup.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage? where C.Duration == Duration {
        try context.check()
        guard !closed else { return nil }
        let slot = index
        index += 1
        switch slot {
        case 0: return .text(#"{"op":10,"d":{"heartbeat_interval":10000}}"#)
        case 1:
            try await identified.wait()
            return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"regression","resume_gateway_url":"wss://gateway.discord.gg"}}"#)
        case 2 where respondToMemberRequests:
            try await requestAvailable.wait()
            guard !closed else { return nil }
            defer { response = nil }
            return response
        case 2 where reconnectAfterReady != nil:
            try await reconnectAfterReady?.wait()
            return .text(#"{"op":7,"d":null}"#)
        case 2 where retiringInteraction != nil:
            try await retiringInteraction?.wait()
            return .text(#"{"op":0,"s":2,"t":"FUTURE","d":null}"#)
        case 3 where retiringInteraction != nil:
            return .text(#"{"op":0,"s":3,"t":"INTERACTION_CREATE","d":null}"#)
        case 4 where retiringInteraction != nil:
            return .text(#"{"op":7,"d":null}"#)
        default: try await peerClose.wait(); return nil
        }
    }

    /// Closes cooperatively and unblocks pending receive work without any retained socket resources.
    func close() {
        closed = true; response = nil
        peerClose.open(); identified.open(); requestAvailable.open(); retiringInteraction?.open()
    }
    /// Implements the session adapter's resumable close through the same idempotent test disposal.
    func closeForReconnect() { close() }
    /// Supplies fatal authentication close code 4004 so natural EOF cannot reconnect.
    /// - Returns: The public numeric test close status, without untrusted reason text.
    func peerCloseCode() async -> Int? {
        try? await peerCodeGate?.wait()
        return 4004
    }
}

/// Supplies two independent socket owners; each learns its actual shard from Identify, not connect order.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SplitClientTransport: WebSocketTransport {
    nonisolated let secondConnected = TestBarrier()
    private let sockets: [any WebSocketConnection]
    private var next = 0

    /// Reports accepted socket generations for deterministic reconnect waits.
    var connectionCount: Int { next }

    /// Retains finite sockets without opening network resources.
    /// - Parameter sockets: Exactly the scripted connections available to the selected topology.
    init(sockets: [any WebSocketConnection]) { self.sockets = sockets }

    /// Transfers the next connection to its shard; the socket discovers its shard from Identify.
    /// - Parameters:
    ///   - request: Bounded Gateway upgrade with no body.
    ///   - context: Caller cancellation and deadline authority.
    /// - Returns: One independently owned scripted connection.
    /// - Throws: Context failure or finite script exhaustion.
    func connectWebSocket<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> any WebSocketConnection where C.Duration == Duration {
        try context.check()
        guard next < sockets.count else { throw TransportFailure.scriptExhausted }
        if next == 1 { secondConnected.open() }
        defer { next += 1 }
        return sockets[next]
    }
}

/// One shard's Hello, READY, data, optional interaction and heartbeat ACK with a joined idle read.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SplitClientSocket: WebSocketConnection {
    private let identified = TestBarrier(), idle = TestBarrier()
    private let controlProcessed: TestBarrier
    /// Optional paced second dispatch; nil retains the existing two-shard script.
    private let transferBurst: TestBarrier?
    private var shardIndex: Int?
    private var next = 0
    private(set) var closed = false

    /// Installs one content-free control progress signal shared by the two sockets.
    /// - Parameters:
    ///   - controlProcessed: Existing control marker, or the held prior projection's release signal.
    ///   - transferBurst: Optional gate opened after the first private offer before the next frame.
    init(controlProcessed: TestBarrier, transferBurst: TestBarrier? = nil) {
        self.controlProcessed = controlProcessed; self.transferBurst = transferBurst
    }

    /// Reads Identify's assigned shard and permits its scripted READY; other sends are inert.
    /// - Parameters:
    ///   - message: Bounded Gateway command.
    ///   - context: Shared monotonic transport authority.
    /// - Throws: Invalid JSON, missing shard shape or context failure.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let text) = message,
              case .object(let root) = try JSONValue.parse(text),
              case .number(let opcode) = root["op"] else { throw GatewayFailure.invalidPayload }
        if opcode.rawValue == "2" {
            guard case .object(let data) = root["d"],
                  case .array(let parts) = data["shard"], parts.count == 2,
                  case .number(let index) = parts[0], let value = Int(index.rawValue) else {
                throw GatewayFailure.invalidPayload
            }
            shardIndex = value
            identified.open()
        }
    }

    /// Emits independently ordered frames and then waits until owner close unblocks the read.
    /// - Parameter context: Shared cancellation and deadline authority.
    /// - Returns: Next frame, or nil after controlled closure.
    /// - Throws: Context or canceled fixture wait.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        guard !closed else { return nil }
        let slot = next
        next += 1
        switch slot {
        case 0: return .text(#"{"op":10,"d":{"heartbeat_interval":10000}}"#)
        case 1:
            try await identified.wait()
            return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"split","resume_gateway_url":"wss://gateway.discord.gg"}}"#)
        case 2:
            if transferBurst != nil {
                try await controlProcessed.wait()
                return .text(#"{"op":0,"s":2,"t":"INTERACTION_CREATE","d":null}"#)
            }
            return .text(#"{"op":0,"s":2,"t":"FUTURE","d":null}"#)
        case 3 where shardIndex == 0:
            try await transferBurst?.wait()
            return .text(#"{"op":0,"s":3,"t":"INTERACTION_CREATE","d":null}"#)
        case 4 where shardIndex == 0: return .text(#"{"op":11,"d":null}"#)
        default:
            if shardIndex == 0 { controlProcessed.open() }
            try await idle.wait()
            return nil
        }
    }

    /// Closes this socket and unblocks the sole read, including during Identify.
    func close() { closed = true; identified.open(); idle.open(); transferBurst?.open() }
}

/// Counts only package-private interaction offers from the reconnect control.
private actor RegressionOfferRecord {
    private(set) var sequences: [Int64] = []
    private var live: GatewayEvent?

    /// Appends the offered sequence and keeps the one live value for an outside-intake callback.
    /// - Parameter event: Trusted private observation with original receipt age.
    func record(_ event: GatewayEvent) {
        if let sequence = event.sequence { sequences.append(sequence) }
        if event.sequence == 4 { live = event }
    }

    /// Transfers the one live interaction to the test task after private intake returns.
    /// - Returns: The original trusted event or nil before the live offer.
    func liveEvent() -> GatewayEvent? { live }
}

/// Two-generation peer script with a higher-sequence dispatch before RESUMED.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor ResumeClientSocket: WebSocketSessionConnection {
    /// First connection identifies; replacement resumes the retained session.
    enum Mode: Sendable { case first, resumed }

    nonisolated let closedSignal = TestBarrier()
    private let identified = TestBarrier(), idle = TestBarrier()
    private let mode: Mode
    private let onClose: @Sendable () -> Void
    private var next = 0
    private var closed = false

    /// Stores the expected authentication mode without acquiring a socket.
    /// - Parameters:
    ///   - mode: First Identify or second Resume generation.
    ///   - onClose: Content-free synchronous observation of physical close, default empty.
    init(mode: Mode, onClose: @escaping @Sendable () -> Void = {}) {
        self.mode = mode
        self.onClose = onClose
    }

    /// Opens the scripted receive sequence only for the expected Identify or Resume write.
    /// - Parameters:
    ///   - message: Bounded Gateway command.
    ///   - context: Shared transport clock and cancellation authority.
    /// - Throws: Context or malformed command failure.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let text) = message, case .object(let root) = try JSONValue.parse(text),
              case .number(let opcode) = root["op"] else { throw GatewayFailure.invalidPayload }
        let expected = mode == .first ? "2" : "6"
        if opcode.rawValue == expected { identified.open() }
    }

    /// Emits READY then reconnect, or pre-RESUMED, RESUMED and a subsequent live interaction.
    /// - Parameter context: Shared transport clock and cancellation authority.
    /// - Returns: Next complete frame or nil after owner close.
    /// - Throws: Context or fixture wait cancellation.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        guard !closed else { return nil }
        let slot = next
        next += 1
        switch slot {
        case 0: return .text(#"{"op":10,"d":{"heartbeat_interval":10000}}"#)
        case 1:
            try await identified.wait()
            if mode == .first {
                return .text(#"{"op":0,"s":1,"t":"READY","d":{"session_id":"resume","resume_gateway_url":"wss://gateway.discord.gg"}}"#)
            }
            return Self.interaction(id: 1, sequence: 2)
        case 2 where mode == .first: return .text(#"{"op":7,"d":null}"#)
        case 2: return .text(#"{"op":0,"s":3,"t":"RESUMED","d":null}"#)
        case 3 where mode == .resumed: return Self.interaction(id: 2, sequence: 4)
        default: try await idle.wait(); return nil
        }
    }

    /// Closes a selected socket, releasing the scripted read and first-close observation.
    func close() { closed = true; onClose(); identified.open(); idle.open(); closedSignal.open() }

    /// Preserves server-side resumability while physically unblocking the old read.
    func closeForReconnect() { close() }

    /// Leaves close classification resumable without an invented peer code.
    /// - Returns: Nil because this scripted peer has no close frame.
    func peerCloseCode() -> Int? { nil }

    /// Builds a complete valid slash command with a distinct token for each generation fixture.
    /// - Parameters:
    ///   - id: Synthetic interaction ID and token suffix.
    ///   - sequence: Strictly increasing Discord dispatch sequence.
    /// - Returns: Bounded exact v10 JSON frame, with no live credential.
    private static func interaction(id: Int, sequence: Int) -> WebSocketMessage {
        .text("{\"op\":0,\"s\":\(sequence),\"t\":\"INTERACTION_CREATE\",\"d\":{\"id\":\"\(id)\",\"application_id\":\"9\",\"type\":2,\"token\":\"resume-token-\(id)\",\"version\":1,\"data\":{\"id\":\"3\",\"name\":\"resume\",\"type\":1},\"app_permissions\":\"0\",\"entitlements\":[],\"authorizing_integration_owners\":{},\"attachment_size_limit\":1048576}}")
    }
}
