// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/ReliabilityHarnessTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

@testable import DiscordKitLoadTests
import Testing

/// Real offline owner controls for the finite reliability runner, separate from report fixtures.
@Suite("Reliability harness", .timeLimit(.minutes(1)))
struct ReliabilityHarnessTests {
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

    /// An admitted but unfinished schedule reports a measured zero only after the probe joins.
    /// - Throws: A false complete status or structurally invalid partial evidence.
    @Test func partialRunRetainsMeasuredOwnerEvidence() async throws {
        let identity = ReliabilityIdentity(sourceCommit: String(repeating: "a", count: 40),
            sourceTree: String(repeating: "b", count: 40),
            lockSHA256: String(repeating: "c", count: 64),
            executableSHA256: String(repeating: "d", count: 64),
            compiler: "/usr/bin/swift\nSwift fixture", operatingSystem: "offline fixture")
        let report = try await ReliabilityRunner(identityProvider: { _ in identity })
            .run(rounds: 1, durationSeconds: nil)
        #expect(report.status == .failed)
        #expect(report.processExitCode != 0)
        #expect(report.finalOwners == 0)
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
        #expect(result.ownersAfterStop == 0)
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
