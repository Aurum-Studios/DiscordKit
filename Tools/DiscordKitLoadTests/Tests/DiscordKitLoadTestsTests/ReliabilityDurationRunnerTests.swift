// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/ReliabilityDurationRunnerTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

@testable import DiscordKitLoadTests
import DiscordCore
import DiscordHTTP
import DiscordModels
import DiscordTransport
import Foundation
import Testing

/// One counted typed webhook peer for the shared interaction-token authority control.
private actor DurationContinuationPeer: HTTPTransport {
    private var patches = 0

    /// Executes only the selected PATCH after shared rate admission releases it.
    /// - Parameters:
    ///   - request: Production typed original-response edit.
    ///   - context: Original transport deadline and cancellation authority.
    /// - Returns: Complete synthetic Message response.
    /// - Throws: Wrong route/body or canceled operation.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> HTTPResponse where C.Duration == Duration {
        try context.check()
        guard request.method == "PATCH",
              request.url.path.hasSuffix("/messages/@original") else {
            throw LoadFailure.unexpectedResponse
        }
        _ = try JSONValue.parse(try await ResponseBody.collect(request.body,
            maximumBytes: 65_536))
        patches += 1
        return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(Self.message.utf8),
            contentType: "application/json").makeStream())
    }

    /// Reads physical PATCH admissions, excluding retained rate waiters.
    func patchCount() -> Int { patches }

    /// Complete typed Message returned only after one actual peer handoff.
    private static let message =
        #"{"id":"7","channel_id":"4","author":{"id":"5","username":"local","discriminator":"0","avatar":null},"content":"local","timestamp":"2026-10-18T12:00:00Z","edited_timestamp":null,"tts":false,"mention_everyone":false,"mentions":[],"mention_roles":[],"attachments":[],"embeds":[],"pinned":false,"type":20}"#
}

/// One lock-protected synchronous test signal with no parked AsyncStream task.
private final class DurationTestSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var opened = false

    /// Records the registered storage hold from the runner's synchronous hook.
    func open() { lock.withLock { opened = true } }
    /// Reads whether the actual hold hook fired without keeping a waiter owner.
    var isOpen: Bool { lock.withLock { opened } }
}

/// Real-clock diagnostic controls for one uninterrupted bot composition.
@Suite("Reliability duration runtime", .timeLimit(.minutes(1)))
struct ReliabilityDurationRunnerTests {
    /// Two seconds contain eight actual eligible slots, one real reconnect,
    /// two joined holds, a quiet interval and full typed effect populations.
    /// - Throws: Missing real owner, unexpected peer count or report rejection.
    @Test func tinyRealClockSessionReconciles() async throws {
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 400,
            finalRenewalMilliseconds: 400)
        let evidence = await ReliabilityDurationRunner().run(schedule: schedule,
            durationSeconds: 2, seed: 29)
        let session = try #require(evidence.session)
        #expect(evidence.status == .complete)
        #expect(evidence.finalOwners == 0)
        #expect(session.scope == .diagnostic)
        #expect(session.eligibleCommands == 8 && session.confirmedCommands == 8)
        #expect(session.peerSends == 13)
        #expect(session.dailyConfirmed == [8, 0, 0, 0, 0, 0, 0])
        #expect(session.shapeCounts == [1, 1, 1, 1, 1, 1, 1, 1, 0, 0])
        #expect(session.postQuietConfirmed == 2)
        #expect(session.storageHolds == 1 && session.handlerHolds == 1)
        #expect(session.observedReconnects == 1)
        #expect(session.generationStart == 1 && session.generationEnd == 2)
        #expect(session.runtimeStarts == 1 && session.runtimeJoinedStops == 1)
        #expect(session.authoritySetCreations == 1 && session.authorityStoreCount == 8)
        #expect(session.missedCommandSlots == 0 && session.missedHeartbeatSlots == 0)
        #expect(session.ownersAfterStop == 0 && session.duplicateEffects == 0)
        #expect(evidence.checkpoints.map(\.phase) ==
            [.start, .steady, .quiescence, .recovery, .final])
        #expect(evidence.checkpoints.last?.completedEligibleOperations == 8)
        let identity = ReliabilityIdentity(sourceCommit: String(repeating: "a", count: 40),
            sourceTree: String(repeating: "b", count: 40),
            lockSHA256: String(repeating: "c", count: 64),
            executableSHA256: String(repeating: "d", count: 64),
            compiler: "/usr/bin/swift\nSwift fixture", operatingSystem: "offline fixture")
        var report = ReliabilityReport(schemaVersion: 1, requestedRounds: nil,
            requestedDurationSeconds: 2, seed: 29, status: .complete,
            processExitCode: 0, arms: [], weeks: [], faults: [],
            checkpoints: evidence.checkpoints, finalOwners: evidence.finalOwners,
            identity: identity)
        report.continuity = evidence.continuity
        report.durationSession = session
        report.resourcePlateau = evidence.resourcePlateau
        try report.validate()
    }

    /// Three seconds reaches all ten traffic positions while retaining one
    /// physical shard. Hot-cap, alias restriction and two-shard claims remain
    /// owned by the separate accelerated arms, not this diagnostic shape mix.
    /// - Throws: Missing typed bot/continuation effect or report rejection.
    @Test func allTrafficShapesRemainOneShard() async throws {
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 400,
            finalRenewalMilliseconds: 400)
        let evidence = await ReliabilityDurationRunner().run(schedule: schedule,
            durationSeconds: 3, seed: 29)
        let session = try #require(evidence.session)
        #expect(evidence.status == .complete && evidence.finalOwners == 0)
        #expect(session.scope == .diagnostic)
        #expect(session.eligibleCommands == 13 && session.confirmedCommands == 13)
        #expect(session.peerSends == 19)
        #expect(session.shapeCounts == [2, 2, 2, 1, 1, 1, 1, 1, 1, 1])
        #expect(session.generationStart == 1 && session.generationEnd == 2)
        #expect(session.observedReconnects == 1 && session.runtimeStarts == 1)
        #expect(session.postQuietConfirmed == 2 && session.ownersAfterStop == 0)
        let identity = ReliabilityIdentity(sourceCommit: String(repeating: "a", count: 40),
            sourceTree: String(repeating: "b", count: 40),
            lockSHA256: String(repeating: "c", count: 64),
            executableSHA256: String(repeating: "d", count: 64),
            compiler: "/usr/bin/swift\nSwift fixture", operatingSystem: "offline fixture")
        var report = ReliabilityReport(schemaVersion: 1, requestedRounds: nil,
            requestedDurationSeconds: 3, seed: 29, status: .complete,
            processExitCode: 0, arms: [], weeks: [], faults: [],
            checkpoints: evidence.checkpoints, finalOwners: evidence.finalOwners,
            identity: identity)
        report.continuity = evidence.continuity
        report.durationSession = session
        report.resourcePlateau = evidence.resourcePlateau
        try report.validate()
    }

    /// Caller cancellation while the real route is parked releases the hold,
    /// cancels the runtime and joins every client, shard, socket and rate owner.
    /// - Throws: Missing actual storage wait or unjoined partial cleanup.
    @Test func cancellingParkedStorageJoinsRuntime() async throws {
        let entered = DurationTestSignal()
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 400,
            finalRenewalMilliseconds: 400)
        let runner = ReliabilityDurationRunner(onStorageParked: {
            entered.open()
        }, waitForCancellation: true)
        let task = Task { await runner.run(schedule: schedule,
            durationSeconds: 2, seed: 29) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !entered.isOpen {
            guard ContinuousClock.now < deadline else {
                task.cancel()
                _ = await task.result
                throw LoadFailure.unexpectedResponse
            }
            try await Task.sleep(for: .milliseconds(2))
        }
        task.cancel()
        let evidence = await task.value
        #expect(evidence.status == .cancelled)
        #expect(evidence.session == nil)
        #expect(evidence.finalOwners == 0)
        #expect(evidence.checkpoints.first?.phase == .start)
    }

    /// Invalid real-clock dimensions fail before acquiring any runtime owner.
    @Test func invalidScheduleFailsClosed() async {
        let impossible = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 1_000,
            finalRenewalMilliseconds: 1_000)
        let evidence = await ReliabilityDurationRunner().run(schedule: impossible,
            durationSeconds: 2, seed: 29)
        #expect(evidence.status == .failed && evidence.session == nil)
        #expect(evidence.checkpoints.isEmpty && evidence.finalOwners == nil)
    }

    /// Separate initial and continuation queues retain one per-token shared
    /// concurrency cap. A typed PATCH cannot enter its peer until the actual
    /// held initial claim releases, then exactly one continuation confirms.
    /// - Throws: Missing shared hold, early peer send or retained rate owner.
    @Test func sameTokenContinuationWaitsForSharedInitialClaim() async throws {
        let clock = ReliabilityClock()
        let policy = SchedulingPolicy(maximumConcurrentRequests: 2,
            maximumConcurrentRequestsPerIdentity: 1)
        let store = InProcessRateLimitStore<ReliabilityClock.Instant>(policy: policy)
        let initial = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let continuation = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let identity = RateLimitIdentity(), token = try InteractionToken("duration-shared")
        let hold = try await initial.acquire(RateLimitRequest(identity: identity,
            route: "POST /interactions/{interaction.id}/{interaction.token}/callback",
            usesGlobalLimit: false, schedulingClass: .control))
        let peer = DurationContinuationPeer()
        let client = RESTClient(credential: .interaction(token), identity: identity,
            transport: peer, coordinator: continuation, clock: clock,
            retryPolicy: .init(maximumAttempts: 1))
        let endpoint = try InteractionEndpoints.editOriginalResponse(
            applicationID: .init(rawValue: 9), token: token,
            request: InteractionMessageEdit(content: .value("edited")))
        let operation = Task {
            try await client.execute(endpoint, deadline: nil, interactionExpiresAt:
                clock.now.advanced(by: .seconds(900)))
        }
        do {
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while await continuation.snapshot().queuedCount == 0 {
                guard ContinuousClock.now < deadline else { throw LoadFailure.unexpectedResponse }
                await Task.yield()
            }
            while clock.pendingSleepCount == 0 {
                guard ContinuousClock.now < deadline else { throw LoadFailure.unexpectedResponse }
                await Task.yield()
            }
            #expect(await peer.patchCount() == 0)
            try await initial.release(hold, outcome: .notSent)
            try clock.advance(by: .seconds(1))
            _ = try await operation.value
            #expect(await peer.patchCount() == 1)
        } catch {
            try? await initial.release(hold, outcome: .notSent)
            operation.cancel()
            _ = await operation.result
            await initial.close()
            await continuation.close()
            throw error
        }
        await initial.close()
        await continuation.close()
        #expect(await store.snapshot().activeCount == 0)
        let initialClosed = await initial.snapshot().closed
        let continuationClosed = await continuation.snapshot().closed
        #expect(initialClosed && continuationClosed)
    }
}
