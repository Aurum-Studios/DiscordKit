// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/ReliabilityFaultFixturesTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

@testable import DiscordKitLoadTests
import Testing

/// Real offline fault and recovery receipts, kept separate from sustained arm evidence.
@Suite("Reliability fault fixtures", .timeLimit(.minutes(2)))
struct ReliabilityFaultFixturesTests {
    /// A held handler makes no early send; a fresh eligible command confirms and all owners join.
    /// - Throws: Missing real Gateway/route/HTTP boundary or retained owner.
    @Test func handlerHoldReconcilesRecovery() async throws {
        let row = try await ReliabilityFaultFixtures().run(.handlerHold, seed: 29)
        #expect(row.id == .handlerHold)
        #expect(row.expected == 1 && row.observed == 1)
        #expect(row.deliberatelyBlocked == 1)
        #expect(row.logicalReceipts == 2 && row.eligibleReceipts == 1)
        #expect(row.terminalConfirmed == 1 && row.terminalRejected == 0)
        #expect(row.terminalUnsent == 0 && row.terminalExpired == 0)
        #expect(row.terminalUncertain == 0)
        #expect(row.peerSends == ReliabilityFaultID.handlerHold.expected.peerSends)
        #expect(row.timeToRecoveryMilliseconds.map { $0.isFinite && $0 >= 0 } == true)
        #expect(row.outcomeReason == nil)
        #expect(row.firstEligibleProbeSucceeded)
        #expect(row.duplicateEffects == 0 && row.earlySends == 0 && row.expiredSends == 0)
    }

    /// Distinct storage, HTTP rejection, ambiguous write and quiet-period routes
    /// each conserve their own eligible receipt partition and confirm a fresh probe.
    /// - Parameter id: One real selected fault and recovery schedule.
    /// - Throws: A missing boundary, incorrect physical send or retained owner.
    @Test(arguments: [ReliabilityFaultID.storageHold, .rate429, .ambiguousWrite,
        .quiescence, .renewedProbe])
    func routeFaultsReconcileIndependently(id: ReliabilityFaultID) async throws {
        let row = try await ReliabilityFaultFixtures().run(id, seed: 29)
        let expected = id.expected
        #expect(row.id == id && row.expected == 1 && row.observed == 1)
        #expect(row.deliberatelyBlocked == expected.blocked)
        #expect(row.logicalReceipts == expected.blocked + expected.eligible)
        #expect(row.eligibleReceipts == expected.eligible)
        #expect(row.terminalConfirmed == expected.confirmed)
        #expect(row.terminalRejected == expected.rejected)
        #expect(row.terminalUncertain == expected.uncertain)
        #expect(row.terminalUnsent == 0 && row.terminalExpired == 0)
        #expect(row.peerSends == expected.peerSends)
        #expect(row.timeToRecoveryMilliseconds.map { $0.isFinite && $0 >= 0 } == true)
        let reason: ReliabilityFaultOutcomeReason? = id == .rate429
            ? .completeHTTP429 : id == .ambiguousWrite ? .unknownMutationOutcome : nil
        #expect(row.outcomeReason == reason)
        #expect(row.firstEligibleProbeSucceeded)
        #expect(row.duplicateEffects == 0 && row.earlySends == 0 && row.expiredSends == 0)
    }

    /// A failed heartbeat ACK and a separate socket retirement each require a
    /// real second dial/Resume before the first eligible recovery callback.
    /// - Parameter id: One independently scripted socket fault.
    /// - Throws: A missing transition, replayed socket or retained owner.
    @Test(arguments: [ReliabilityFaultID.missedACK, .reconnect])
    func socketFaultsReconcileAfterResume(id: ReliabilityFaultID) async throws {
        let row = try await ReliabilityFaultFixtures().run(id, seed: 29)
        #expect(row.id == id && row.expected == 1 && row.observed == 1)
        #expect(row.deliberatelyBlocked == 1 && row.logicalReceipts == 2)
        #expect(row.eligibleReceipts == 1 && row.terminalConfirmed == 1)
        #expect(row.terminalRejected == 0 && row.terminalUncertain == 0)
        #expect(row.terminalUnsent == 0 && row.terminalExpired == 0)
        #expect(row.peerSends == id.expected.peerSends)
        #expect(row.timeToRecoveryMilliseconds.map { $0.isFinite && $0 >= 0 } == true)
        #expect(row.outcomeReason == nil)
        #expect(row.firstEligibleProbeSucceeded)
        #expect(row.duplicateEffects == 0 && row.earlySends == 0 && row.expiredSends == 0)
    }
}
