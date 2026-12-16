// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/ReliabilityHarnessTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

@testable import DiscordKitLoadTests
import Foundation
import Testing

/// Synchronous test gate that cannot strand an unjoined AsyncStream waiter.
private final class ReliabilityDurationBridgeSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var marked = false

    /// Records the actual duration storage-hold registration once.
    func mark() { lock.withLock { marked = true } }
    /// Reads only whether that registered boundary was observed.
    var isMarked: Bool { lock.withLock { marked } }
}

/// Injects one exact source-identity drift after a complete duration session joins.
private final class ReliabilityDurationIdentitySequence: @unchecked Sendable {
    private let lock = NSLock()
    private var captures = 0

    /// Returns valid but different source commits on consecutive captures.
    func capture() -> ReliabilityIdentity {
        let index = lock.withLock { () -> Int in
            captures += 1
            return captures
        }
        return ReliabilityHarnessTests.fixtureIdentity(commit: index == 1 ? "a" : "e")
    }
}

/// Real offline owner controls for the finite reliability runner, separate from report fixtures.
@Suite("Reliability harness", .timeLimit(.minutes(3)))
struct ReliabilityHarnessTests {
    /// Supplies one structurally valid identity without reading the dirty test checkout.
    /// - Parameter commit: Lowercase hexadecimal source-commit character.
    /// - Returns: Synthetic fixed-shape identity for isolated fixture validation.
    fileprivate static func fixtureIdentity(commit: String = "a") -> ReliabilityIdentity {
        ReliabilityIdentity(sourceCommit: String(repeating: commit, count: 40),
            sourceTree: String(repeating: "b", count: 40),
            lockSHA256: String(repeating: "c", count: 64),
            executableSHA256: String(repeating: "d", count: 64),
            compiler: "/usr/bin/swift\nSwift fixture", operatingSystem: "offline fixture")
    }

    /// Keeps one real ContinuousClock BotRuntime alive for two seconds and validates its report.
    /// - Throws: Missing continuity, source identity, owner cleanup or duration validator evidence.
    @Test func tinyDurationBridgeValidates() async throws {
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 400,
            finalRenewalMilliseconds: 400)
        let identity = Self.fixtureIdentity()
        let report = try await ReliabilityRunner(identityProvider: { _ in identity },
            durationSchedule: schedule).run(rounds: nil, durationSeconds: 2)
        #expect(report.status == .complete)
        #expect(report.processExitCode == 0)
        #expect(report.durationSession?.scope == .diagnostic)
        #expect(report.durationSession?.confirmedCommands == 8)
        #expect(report.finalOwners == 0)
        #expect(report.identity == identity)
        try report.validate()
    }

    /// A changed post-run source identity cannot promote an otherwise joined duration session.
    /// - Throws: Loss of its partial session, continuity or measured owner receipt.
    @Test func durationIdentityDriftKeepsPartialEvidence() async throws {
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 400,
            finalRenewalMilliseconds: 400)
        let identities = ReliabilityDurationIdentitySequence()
        let report = try await ReliabilityRunner(identityProvider: { _ in identities.capture() },
            durationSchedule: schedule).run(rounds: nil, durationSeconds: 2)
        #expect(report.status == .failed && report.processExitCode != 0)
        #expect(report.durationSession?.confirmedCommands == 8)
        #expect(report.finalOwners == 0)
        #expect(report.continuity != nil)
        try report.validateStructure()
        #expect(throws: ReliabilityValidationFailure.self) { try report.validate() }
    }

    /// Cancelling at the registered real storage hold preserves a joined duration partial.
    /// - Throws: Missing held boundary, incorrect cancellation or discarded owner evidence.
    @Test func cancelledDurationBridgeRetainsJoinedPartial() async throws {
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 400,
            finalRenewalMilliseconds: 400)
        let signal = ReliabilityDurationBridgeSignal()
        let duration = ReliabilityDurationRunner(onStorageParked: { signal.mark() },
            waitForCancellation: true)
        let identity = Self.fixtureIdentity()
        let runner = ReliabilityRunner(identityProvider: { _ in identity },
            durationSchedule: schedule, durationRunner: duration)
        let task = Task { try await runner.run(rounds: nil, durationSeconds: 2) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !signal.isMarked {
            guard ContinuousClock.now < deadline else {
                task.cancel()
                _ = try? await task.value
                throw LoadFailure.unexpectedResponse
            }
            try await Task.sleep(for: .milliseconds(2))
        }
        task.cancel()
        let report = try await task.value
        #expect(report.status == .cancelled && report.processExitCode != 0)
        #expect(report.durationSession == nil)
        #expect(report.finalOwners == 0)
        #expect(report.continuity != nil)
        #expect(report.checkpoints.first?.phase == .start)
        try report.validateStructure()
    }

    /// A virtual heartbeat timer wakes only after explicit advancement and cancellation joins its record.
    /// - Throws: Unexpected timer admission, virtual advancement or cancellation failure.
    @Test func virtualClockJoinsTimerOwners() async throws {
        let clock = ReliabilityClock()
        let first = Task { try await clock.sleep(for: .seconds(30)) }
        try await Self.waitForTimer(clock)
        #expect(clock.now.offset == .zero)
        try clock.advance(by: .seconds(30))
        try await first.value
        #expect(clock.pendingSleepCount == 0)
        let second = Task { try await clock.sleep(for: .seconds(30)) }
        try await Self.waitForTimer(clock)
        second.cancel()
        await #expect(throws: CancellationError.self) { try await second.value }
        #expect(clock.pendingSleepCount == 0)
    }

    /// Waits for the exact clock registration with a finite external test deadline.
    /// - Parameter clock: Selected fixture clock, never advanced by this wait.
    /// - Throws: Missing registration after ten seconds of host time.
    private static func waitForTimer(_ clock: ReliabilityClock) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while clock.pendingSleepCount == 0 {
            guard ContinuousClock.now < deadline else { throw LoadFailure.unexpectedResponse }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// Hello, Identify, READY and a typed callback pass through the real client and bot composition.
    /// - Throws: An unexpected fixture, routing, callback or joined-cleanup failure.
    @Test func oneTrustedCallbackJoinsEveryOwner() async throws {
        let result = try await ReliabilityRunner().probeOnce()
        #expect(result.confirmed == 1)
        #expect(result.callbackSends == 1)
        #expect(result.retainedOwners == 0)
    }

    /// A deliberately retained real budget reservation makes the joined-owner census nonzero.
    /// The control releases its reservation after sampling so the fixture itself still joins.
    /// - Throws: Missing budget admission or a false clean census.
    @Test func heldClientBudgetCannotLookClean() async throws {
        let result = try await ReliabilityRunner().probeOnce(retainBudgetDuringCensus: true)
        #expect(result.confirmed == 1)
        #expect(result.callbackSends == 1)
        #expect(result.retainedOwners == 1)
    }

    /// A one-round run preserves joined rows and refuses to invent a mixed-shard census.
    /// - Throws: A false complete status, zero substituted for unknown owners, or invalid partial evidence.
    @Test func insufficientMixedRoundsRetainPartialEvidence() async throws {
        let identity = ReliabilityIdentity(sourceCommit: String(repeating: "a", count: 40),
            sourceTree: String(repeating: "b", count: 40),
            lockSHA256: String(repeating: "c", count: 64),
            executableSHA256: String(repeating: "d", count: 64),
            compiler: "/usr/bin/swift\nSwift fixture", operatingSystem: "offline fixture")
        let report = try await ReliabilityRunner(identityProvider: { _ in identity })
            .run(rounds: 1, durationSeconds: nil)
        #expect(report.status == .failed)
        #expect(report.processExitCode != 0)
        #expect(report.finalOwners == nil)
        #expect(report.arms.count == 9)
        #expect(report.weeks.count == 2)
        #expect(report.faults.count == 8)
        #expect(report.checkpoints.count == 12)
        try report.validateStructure()
        #expect(throws: ReliabilityValidationFailure.self) { try report.validate() }
    }

    /// A small complete profile drives all ten arms, both weeks and eight real faults.
    /// - Throws: Missing global checkpoints, physical effects, plateau or joined ownership.
    @Test func tinyCompleteProfileReconciles() async throws {
        let identity = ReliabilityIdentity(sourceCommit: String(repeating: "a", count: 40),
            sourceTree: String(repeating: "b", count: 40),
            lockSHA256: String(repeating: "c", count: 64),
            executableSHA256: String(repeating: "d", count: 64),
            compiler: "/usr/bin/swift\nSwift fixture", operatingSystem: "offline fixture")
        let report = try await ReliabilityRunner(identityProvider: { _ in identity })
            .run(rounds: 21, durationSeconds: nil)
        #expect(report.status == .complete,
            "arms=\(report.arms.count) weeks=\(report.weeks.count) faults=\(report.faults.count) checkpoints=\(report.checkpoints.count) plateau=\(report.resourcePlateau.rss)")
        #expect(report.arms.count == 10)
        #expect(report.weeks.count == 2)
        #expect(report.faults.count == 8)
        #expect(report.checkpoints.last?.completedEligibleOperations == 210)
        #expect(report.finalOwners == 0)
        let quiet = report.checkpoints.filter { $0.phase == .quiescence }
        #expect(quiet.count == 2)
        #expect(quiet.allSatisfy { $0.completedEligibleOperations == 147 &&
            $0.activeOwners == 0 && $0.queued == 0 && $0.metadataRows == nil })
        if quiet.count == 2 {
            #expect(quiet[1].wallSeconds - quiet[0].wallSeconds >= 2)
        }
        #expect(report.checkpoints.first(where: { $0.phase == .recovery })?
            .completedEligibleOperations == 168)
        try report.validate()
    }

    /// A deliberately short real process pause keeps all joined rows but cannot certify plateau.
    /// - Throws: Missing before/after quiet samples or a false complete report.
    @Test func shortNoWorkIntervalFailsClosed() async throws {
        let identity = Self.fixtureIdentity()
        let report = try await ReliabilityRunner(identityProvider: { _ in identity },
            roundsQuiescence: .milliseconds(10)).run(rounds: 21, durationSeconds: nil)
        let quiet = report.checkpoints.filter { $0.phase == .quiescence }
        #expect(report.status == .failed && report.processExitCode != 0)
        #expect(report.arms.count == 10 && report.weeks.count == 2 && report.faults.count == 8)
        #expect(report.finalOwners == 0)
        #expect(quiet.count == 2)
        if quiet.count == 2 {
            #expect(quiet[0].completedEligibleOperations == quiet[1].completedEligibleOperations)
            #expect(quiet[1].wallSeconds - quiet[0].wallSeconds < 2)
        }
        try report.validateStructure()
        #expect(throws: ReliabilityValidationFailure.self) { try report.validate() }
    }

    /// Cancellation before or after one waiter registers leaves no retained completion owner.
    /// - Throws: A missing cancellation or a duplicate/parked waiter after completion.
    @Test func ordinalWaiterCancellationJoins() async throws {
        let before = ReliabilityOrdinalCompletion()
        let alreadyCancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await before.wait(until: 1)
        }
        await #expect(throws: CancellationError.self) { try await alreadyCancelled.value }
        #expect(!before.hasWaiter)

        let after = ReliabilityOrdinalCompletion()
        let parked = Task { try await after.wait(until: 1) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !after.hasWaiter {
            guard ContinuousClock.now < deadline else { throw LoadFailure.unexpectedResponse }
            await Task.yield()
        }
        parked.cancel()
        await #expect(throws: CancellationError.self) { try await parked.value }
        #expect(!after.hasWaiter)
        after.complete(1)
        try await after.wait(until: 1)
    }

    /// Eight real callback receipts cross virtual heartbeat boundaries and leave no owners.
    /// - Throws: A missing ACK/timer rearm, route confirmation or physical cleanup.
    @Test func eightHeaderFreeRoundsReconcile() async throws {
        let result = try await ReliabilityRunner().runArm(.noHeaders, rounds: 8)
        #expect(result.eligible == 8)
        #expect(result.confirmed == 8)
        #expect(result.peerSends == 8)
        #expect(result.firstSuccessOrdinal == 1)
        #expect(result.lastSuccessOrdinal == 8)
        #expect(result.firstMissOrdinal == nil)
        #expect(result.dailyConfirmed.reduce(0, +) == 8)
        #expect(result.latencyByClass.count == 1)
        #expect(result.latencyByClass.first?.distribution.observedCount == 8)
        #expect(result.generationStart == result.generationEnd)
        #expect(result.postUnblockProbeSucceeded)
        #expect(result.timeToRecoveryMilliseconds != nil)
        #expect(result.finalShardSucceeded)
        #expect(result.ownersAfterStop == 0)
    }

    /// Each learned header shape passes through its own actual callback completion authority.
    /// - Parameter arm: Bucket and remaining, bucket only, or remaining only.
    /// - Throws: A missing content-free header observation, receipt or joined owner.
    @Test(arguments: [ReliabilityArmID.bucketAndRemaining, .bucketOnly, .remainingOnly])
    func eightLearnedHeaderRoundsReconcile(arm: ReliabilityArmID) async throws {
        let result = try await ReliabilityRunner().runArm(arm, rounds: 8)
        #expect(result.confirmed == 8)
        #expect(result.peerSends == 8)
        #expect(result.latencyByClass.first?.distribution.observedCount == 8)
        #expect(result.firstMissOrdinal == nil)
        #expect(result.postUnblockProbeSucceeded)
        #expect(result.ownersAfterStop == 0)
    }

    /// Typed bot-major reads and responder continuations retain every physical effect class.
    /// - Parameter arm: Repeated major, distinct majors or three-phase continuation.
    /// - Throws: Missing typed send, class measurement or joined owner.
    @Test(arguments: [ReliabilityArmID.stableBotRepeated, .stableBotDistinct, .continuation])
    func typedEffectRoundsReconcile(arm: ReliabilityArmID) async throws {
        let result = try await ReliabilityRunner().runArm(arm, rounds: 8)
        let sends = arm == .continuation ? 3 : 2
        #expect(result.confirmed == 8)
        #expect(result.peerSends == 8 * sends)
        #expect(result.sendsPerEligible == sends)
        #expect(result.latencyByClass.count == sends)
        #expect(result.latencyByClass.allSatisfy { $0.distribution.observedCount == 8 })
        #expect(result.firstMissOrdinal == nil)
        #expect(result.postUnblockProbeSucceeded)
        #expect(result.ownersAfterStop == 0)
    }

    /// Seven three-major bot cohorts exercise the selected cap-eight store without refusal.
    /// - Throws: Missing one-partition occupancy, typed peer send or joined cleanup.
    @Test func hotMajorCohortsReconcile() async throws {
        let result = try await ReliabilityRunner().runArm(.hotPartition, rounds: 21)
        #expect(result.confirmed == 21)
        #expect(result.peerSends == 42)
        #expect(result.peakMetadata == 7)
        #expect(result.maximumMetadata == 8)
        #expect(result.dailyConfirmed == Array(repeating: 3, count: 7))
        #expect(result.latencyByClass.count == 2)
        #expect(result.latencyByClass.allSatisfy { $0.distribution.observedCount == 21 })
        #expect(result.ownersAfterStop == 0)
    }

    /// A changed bucket on the same typed major actually defers a third send until J resets.
    /// - Throws: Early physical handoff, missing parked owner or failed recovery.
    @Test func aliasMigrationRetainsNewRestriction() async throws {
        let result = try await ReliabilityRunner().probeAliasMigration()
        #expect(result.sendsBeforeReset == 2)
        #expect(result.earlyProbeParked)
        #expect(result.sendsAfterReset == 3)
        #expect(result.rateResidueAfterClose == 0)
    }

    /// Wrong bot major and stale continuation token cannot inflate exact peer totals.
    /// - Throws: An accepted stale route or falsely counted physical handoff.
    @Test func strictPeerRejectsWrongMajorAndToken() async throws {
        let result = try await ReliabilityRunner().probeStrictPeerRoutes()
        #expect(result.wrongMajorRefused)
        #expect(result.staleTokenRefused)
        #expect(result.countedSends == 0)
    }

    /// One unconsumed real frame occupies the peer ring and is freed by close.
    /// - Throws: Missing bounded frame retention or a post-close byte residue.
    @Test func queuedSocketFrameIsReleasedOnClose() async throws {
        let result = try await ReliabilityRunner().probeSocketBufferRelease()
        #expect(result.framesBeforeClose == 1)
        #expect(result.bytesBeforeClose > 0)
        #expect(result.framesAfterClose == 0)
        #expect(result.bytesAfterClose == 0)
    }

    /// An idle but open rate authority is still an owner until its close joins.
    @Test func openRateCoordinatorCannotLookClean() async {
        let result = await ReliabilityRunner().probeRateCloseCensus()
        #expect(result.beforeClose == 1)
        #expect(result.afterClose == 0)
    }

    /// A held initial slot queues the same-token typed edit until that owner releases it.
    /// - Throws: A premature physical continuation send or missing post-release handoff.
    @Test func sharedInitialReservationParksContinuation() async throws {
        let result = try await ReliabilityRunner().probeSharedInteractionReservation()
        #expect(result.queuedWhileHeld)
        #expect(result.physicalEditsBeforeRelease == 0)
        #expect(result.physicalEditsAfterRelease == 1)
        #expect(result.ownersAfterClose == 0)
    }

    /// Four real commands each follow four scheduled thirty-second heartbeat/ACK cycles.
    /// - Throws: Missing timer rearm, callback or joined owner in the small week path.
    @Test func fourCommandVirtualWeekControl() async throws {
        let result = try await ReliabilityRunner().runWeek(learnedHeaders: false,
            days: 1, commandsPerDay: 4)
        #expect(result.eligibleCommands == 4)
        #expect(result.confirmedCommands == 4)
        #expect(result.scheduledHeartbeats == 16)
        #expect(result.heartbeatACKs == 16)
        #expect(result.dailyConfirmed == [4, 0, 0, 0, 0, 0, 0])
        #expect(result.finalGeneration == 1)
        #expect(result.ownersAfterStop == 0)
    }

    /// One complete 720-command virtual day confirms 2,880 scheduled ACKs without owner growth.
    /// - Throws: Missing daily progress, heartbeat handoff or joined cleanup.
    @Test func oneDayVirtualWeekControl() async throws {
        let result = try await ReliabilityRunner().runWeek(learnedHeaders: false,
            days: 1, commandsPerDay: 720)
        #expect(result.eligibleCommands == 720)
        #expect(result.confirmedCommands == 720)
        #expect(result.scheduledHeartbeats == 2_880)
        #expect(result.heartbeatACKs == 2_880)
        #expect(result.dailyConfirmed == [720, 0, 0, 0, 0, 0, 0])
        #expect(result.finalGeneration == 1)
        #expect(result.ownersAfterStop == 0)
    }

    /// Both complete virtual weeks reconcile 5,040 callbacks and 20,160 real ACKs each.
    /// - Parameter learned: Header-free or learned bucket/remaining response policy.
    /// - Throws: Missing daily progress, heartbeat handoff, generation or joined cleanup.
    @Test(arguments: [false, true])
    func completeVirtualWeekPair(learned: Bool) async throws {
        let result = try await ReliabilityRunner().runWeek(learnedHeaders: learned)
        #expect(result.learnedHeaders == learned)
        #expect(result.eligibleCommands == 5_040)
        #expect(result.confirmedCommands == 5_040)
        #expect(result.scheduledHeartbeats == 20_160)
        #expect(result.heartbeatACKs == 20_160)
        #expect(result.dailyConfirmed == Array(repeating: 720, count: 7))
        #expect(result.finalGeneration == 1)
        #expect(result.ownersAfterStop == 0)
    }

    /// Two real shard sockets each receive a final confirmed command after quiescence.
    /// - Throws: Missing READY, per-socket command, heartbeat join or owner cleanup.
    @Test func mixedShardFinalProbesReconcile() async throws {
        let result = try await ReliabilityRunner().runArm(.mixedShards, rounds: 8)
        #expect(result.confirmed == 8)
        #expect(result.peerSends == 8)
        #expect(result.firstSuccessOrdinal == 1)
        #expect(result.lastSuccessOrdinal == 8)
        #expect(result.firstMissOrdinal == nil)
        #expect(result.generationStart == 1 && result.generationEnd == 1)
        #expect(result.postUnblockProbeSucceeded)
        #expect(result.timeToRecoveryMilliseconds != nil)
        #expect(result.finalShardSucceeded)
        #expect(result.latencyByClass.first?.distribution.observedCount == 8)
        #expect(result.ownersAfterStop == 0)
    }

    /// A held route without a release fails before a final-probe success can be inferred.
    /// - Throws: An unexpected terminal category or unjoined cancellation.
    @Test func missingRecoveryReleaseFailsClosed() async throws {
        await #expect(throws: ReliabilityRecoveryControlFailure.heldWithoutRelease) {
            try await ReliabilityRunner().runArm(.noHeaders, rounds: 3,
                recoveryControl: .withholdRelease)
        }
    }

    /// A route that never registers its release wait reaches a finite missing-park terminal.
    /// - Throws: An unbounded driver wait or an unrelated terminal category.
    @Test func missingRecoveryParkFailsClosed() async throws {
        await #expect(throws: ReliabilityRecoveryControlFailure.missingPark) {
            try await ReliabilityRunner().runArm(.noHeaders, rounds: 3,
                recoveryControl: .neverPark)
        }
    }

    /// A real extra peer GET while the route is held violates the exact pre-release send count.
    /// - Throws: An unexpected terminal category or unjoined cleanup.
    @Test func earlyRecoveryPeerSendFailsClosed() async throws {
        await #expect(throws: ReliabilityRecoveryControlFailure.earlyPeerSend) {
            try await ReliabilityRunner().runArm(.noHeaders, rounds: 3,
                recoveryControl: .sendEarly)
        }
    }

    /// Nine distinct typed bot majors pressure a one-partition cap, then a tenth recovers.
    /// - Throws: Missing learned metadata refusal, unjoined reservation or recovery failure.
    @Test func typedHotMajorPressureAndRecovery() async throws {
        let result = try await ReliabilityRunner().probeHotPartition()
        #expect(result.admittedBeforeReset == 3)
        #expect(result.refusedBeforeReset == 6)
        #expect(result.peakPartitionOccupancy == 7)
        #expect(result.occupancyAfterRecovery == 6)
        #expect(result.recovered)
        #expect(result.peerSends == 4)
        #expect(result.rateResidueAfterClose == 0)
    }
}
