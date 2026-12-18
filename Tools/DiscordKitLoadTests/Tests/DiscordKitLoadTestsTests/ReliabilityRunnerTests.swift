// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/ReliabilityRunnerTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

@testable import DiscordKitLoadTests
import DiscordBenchmarkSupport
import Foundation
import Testing

/// Report acceptance rejects incomplete evidence even when the process exited zero.
@Suite("Reliability runner", .timeLimit(.minutes(1)))
struct ReliabilityRunnerTests {
    /// Mutates one otherwise complete finite report at a time so missing work,
    /// duplicate effects, a low-but-stalled queue, owner residue and stale
    /// generation cannot be certified by a successful process exit.
    /// - Throws: A rejected report unexpectedly accepted by the validator.
    @Test func turnoverProfileRejectsHollowSuccess() throws {
        let valid = Self.fixture()
        try valid.validate()
        var invalid = valid
        invalid = Self.fixture(arms: Array(valid.arms.dropLast()))
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        invalid = Self.fixture(arms: valid.arms + [valid.arms[0]])
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var missingCompletion = valid.arms
        missingCompletion[0] = Self.arm(.bucketAndRemaining, confirmed: 3)
        invalid = Self.fixture(arms: missingCompletion)
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var duplicate = valid.arms
        duplicate[0] = Self.arm(.bucketAndRemaining, duplicateEffects: 1)
        invalid = Self.fixture(arms: duplicate)
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var stalled = valid.arms
        stalled[0] = Self.arm(.bucketAndRemaining, progressSequenceEnd: 10)
        invalid = Self.fixture(arms: stalled)
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var residue = valid.arms
        residue[0] = Self.arm(.bucketAndRemaining, ownersAfterStop: 1)
        invalid = Self.fixture(arms: residue)
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var stale = valid.arms
        stale[0] = Self.arm(.bucketAndRemaining, generationEnd: 0)
        invalid = Self.fixture(arms: stale)
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        invalid = Self.fixture(finalOwners: 1)
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var missingRecovery = valid.arms
        missingRecovery[0].timeToRecoveryMilliseconds = nil
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(arms: missingRecovery).validate()
        }
        missingRecovery[0].timeToRecoveryMilliseconds = -1
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(arms: missingRecovery).validate()
        }
        invalid = Self.fixture(weeks: Array(valid.weeks.dropLast()))
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var faultMismatch = valid.faults
        faultMismatch[0] = ReliabilityFaultReport(id: .storageHold,
            expected: 1, observed: 0, deliberatelyBlocked: 1,
            logicalReceipts: 2, eligibleReceipts: 1,
            terminalConfirmed: 1, terminalRejected: 0, terminalUnsent: 0,
            terminalExpired: 0, terminalUncertain: 0, peerSends: 1,
            firstEligibleProbeSucceeded: false, duplicateEffects: 0,
            earlySends: 0, expiredSends: 0,
            timeToRecoveryMilliseconds: 0.1, outcomeReason: nil)
        invalid = Self.fixture(faults: faultMismatch)
        #expect(throws: ReliabilityValidationFailure.self) { try invalid.validate() }
        var uncertainRelabeled = valid.faults
        let ambiguous = try #require(uncertainRelabeled.firstIndex { $0.id == .ambiguousWrite })
        uncertainRelabeled[ambiguous] = ReliabilityFaultReport(id: .ambiguousWrite,
            expected: 1, observed: 1, deliberatelyBlocked: 0,
            logicalReceipts: 2, eligibleReceipts: 2,
            terminalConfirmed: 2, terminalRejected: 0, terminalUnsent: 0,
            terminalExpired: 0, terminalUncertain: 0, peerSends: 2,
            firstEligibleProbeSucceeded: true, duplicateEffects: 0,
            earlySends: 0, expiredSends: 0,
            timeToRecoveryMilliseconds: 0.1, outcomeReason: .unknownMutationOutcome)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(faults: uncertainRelabeled).validate()
        }
        var rejectionRelabeled = valid.faults
        let rate = try #require(rejectionRelabeled.firstIndex { $0.id == .rate429 })
        rejectionRelabeled[rate] = ReliabilityFaultReport(id: .rate429,
            expected: 1, observed: 1, deliberatelyBlocked: 0,
            logicalReceipts: 2, eligibleReceipts: 2,
            terminalConfirmed: 2, terminalRejected: 0, terminalUnsent: 0,
            terminalExpired: 0, terminalUncertain: 0, peerSends: 3,
            firstEligibleProbeSucceeded: true, duplicateEffects: 0,
            earlySends: 0, expiredSends: 0,
            timeToRecoveryMilliseconds: 0.1, outcomeReason: .completeHTTP429)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(faults: rejectionRelabeled).validate()
        }
        var missingPeerSend = valid.faults
        missingPeerSend[rate] = Self.fault(.rate429, peerSends: 2)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(faults: missingPeerSend).validate()
        }
        var wrongCause = valid.faults
        wrongCause[rate] = Self.fault(.rate429, outcomeReason: .unknownMutationOutcome)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(faults: wrongCause).validate()
        }
        var missingFaultTiming = valid.faults
        missingFaultTiming[rate] = Self.fault(.rate429, timeToRecoveryMilliseconds: nil)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(faults: missingFaultTiming).validate()
        }
        #expect(valid.processExitCode == 0)
    }

    /// Invalid bounds, duration work, status and source identity fail individually.
    /// The same valid snapshot can be checked repeatedly without changing counters.
    /// - Throws: An unexpected acceptance or failed positive control.
    @Test func validationBoundariesAndRepeatedCalls() throws {
        let valid = Self.fixture()
        try valid.validate()
        try valid.validate()
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(status: .cancelled).validate()
        }
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(processExitCode: 0, finalOwners: 1).write(to: nil)
        }
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(durationSeconds: 604_800, checkpointSeconds: 604_800).validate()
        }
        var overCap = valid.arms
        overCap[0] = Self.arm(.bucketAndRemaining, maximumQueue: 1_000)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(arms: overCap).validate()
        }
        var negativeQueueAge = valid.arms
        negativeQueueAge[0].maximumObservedQueueAgeMilliseconds = -1
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(arms: negativeQueueAge).validate()
        }
        var dailyOverflow = valid.arms
        dailyOverflow[0] = Self.arm(.bucketAndRemaining,
            dailyConfirmed: [Int.max, 1, 0, 0, 0, 0, 0])
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(arms: dailyOverflow).validate()
        }
        var badLatency = valid.arms
        badLatency[0] = Self.arm(.bucketAndRemaining, histogramCount: 3)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(arms: badLatency).validate()
        }
        var missingFault = valid.faults
        missingFault.removeLast()
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(faults: missingFault).validate()
        }
        var badCheckpoint = valid.checkpoints
        badCheckpoint[1] = ReliabilityCheckpoint(phase: .final,
            completedEligibleOperations: 40,
            wallSeconds: 1, peakRSSBytes: 1, liveRSSBytes: 2,
            descriptors: nil, threads: nil, activeOwners: 0,
            queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(checkpoints: badCheckpoint).validate()
        }
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(identity: ReliabilityIdentity(sourceCommit: "short",
                sourceTree: String(repeating: "b", count: 40),
                lockSHA256: String(repeating: "c", count: 64),
                executableSHA256: String(repeating: "d", count: 64),
                compiler: "/usr/bin/swift\nSwift test fixture", operatingSystem: "offline fixture")).validate()
        }
    }

    /// A complete ten-arm checkpoint uses the global eligible denominator and
    /// cannot certify a missing or growing post-quiescence resource sample.
    /// - Throws: A rejected checkpoint or plateau unexpectedly accepted.
    @Test func globalCheckpointsAndPlateauFailClosed() throws {
        let measured = ReliabilityPlateauEvidence(rss: .withinPolicy,
            descriptors: .withinPolicy, threads: .withinPolicy)
        let valid = Self.fixture(rounds: 8, plateau: measured)
        try valid.validate()
        var short = valid.checkpoints
        short[9] = ReliabilityCheckpoint(phase: .final, completedEligibleOperations: 8,
            wallSeconds: 10, peakRSSBytes: 100, liveRSSBytes: 100,
            descriptors: 10, threads: 10, activeOwners: 0, queued: 0,
            oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: short, plateau: measured).validate()
        }
        var gap = valid.checkpoints
        gap[1] = ReliabilityCheckpoint(phase: .steady, completedEligibleOperations: 20,
            wallSeconds: 1, peakRSSBytes: 100, liveRSSBytes: 100,
            descriptors: 10, threads: 10, activeOwners: 0, queued: 0,
            oldestQueueAgeMilliseconds: nil, metadataRows: 4)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: gap, plateau: measured).validate()
        }
        var missingSecondQuiet = valid.checkpoints
        missingSecondQuiet.remove(at: 7)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: missingSecondQuiet,
                plateau: measured).validate()
        }
        var advancedDuringQuiet = valid.checkpoints
        advancedDuringQuiet[7] = ReliabilityCheckpoint(phase: .quiescence,
            completedEligibleOperations: 61, wallSeconds: 8.5,
            peakRSSBytes: 100, liveRSSBytes: 100, descriptors: 10,
            threads: 10, activeOwners: 0, queued: 0,
            oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: advancedDuringQuiet,
                plateau: measured).validate()
        }
        var tooShort = valid.checkpoints
        tooShort[7] = ReliabilityCheckpoint(phase: .quiescence,
            completedEligibleOperations: 60, wallSeconds: 7,
            peakRSSBytes: 100, liveRSSBytes: 100, descriptors: 10,
            threads: 10, activeOwners: 0, queued: 0,
            oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: tooShort,
                plateau: measured).validate()
        }
        let residues: [(Int, Int, Int?)] = [(1, 0, nil), (0, 1, nil), (0, 0, 5)]
        for (owners, queued, metadata) in residues {
            var retained = valid.checkpoints
            retained[7] = ReliabilityCheckpoint(phase: .quiescence,
                completedEligibleOperations: 60, wallSeconds: 8.5,
                peakRSSBytes: 100, liveRSSBytes: 100, descriptors: 10,
                threads: 10, activeOwners: owners, queued: queued,
                oldestQueueAgeMilliseconds: nil, metadataRows: metadata)
            #expect(throws: ReliabilityValidationFailure.self) {
                try Self.fixture(rounds: 8, checkpoints: retained,
                    plateau: measured).validate()
            }
        }
        let wrongScopes: [(Int, Int?)] = [(0, 0), (5, nil), (9, 0)]
        for (index, metadata) in wrongScopes {
            var samples = valid.checkpoints
            let prior = samples[index]
            samples[index] = ReliabilityCheckpoint(phase: prior.phase,
                completedEligibleOperations: prior.completedEligibleOperations,
                wallSeconds: prior.wallSeconds, peakRSSBytes: prior.peakRSSBytes,
                liveRSSBytes: prior.liveRSSBytes, descriptors: prior.descriptors,
                threads: prior.threads, activeOwners: prior.activeOwners,
                queued: prior.queued, oldestQueueAgeMilliseconds: prior.oldestQueueAgeMilliseconds,
                metadataRows: metadata)
            #expect(throws: ReliabilityValidationFailure.self) {
                try Self.fixture(rounds: 8, checkpoints: samples,
                    plateau: measured).validate()
            }
        }
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8).validate()
        }
        var growing = valid.checkpoints
        growing[6] = ReliabilityCheckpoint(phase: .quiescence,
            completedEligibleOperations: 60, wallSeconds: 6, peakRSSBytes: 110,
            liveRSSBytes: 110, descriptors: 10, threads: 10, activeOwners: 0,
            queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        growing[7] = ReliabilityCheckpoint(phase: .quiescence,
            completedEligibleOperations: 60, wallSeconds: 8.5, peakRSSBytes: 110,
            liveRSSBytes: 100, descriptors: 10, threads: 10, activeOwners: 0,
            queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        growing[8] = ReliabilityCheckpoint(phase: .recovery,
            completedEligibleOperations: 70, wallSeconds: 9, peakRSSBytes: 111,
            liveRSSBytes: 111, descriptors: 10, threads: 10, activeOwners: 0,
            queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: 4)
        growing[9] = ReliabilityCheckpoint(phase: .final,
            completedEligibleOperations: 80, wallSeconds: 10, peakRSSBytes: 111,
            liveRSSBytes: 111, descriptors: 10, threads: 10, activeOwners: 0,
            queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: growing, plateau: measured).validate()
        }
        let observedGrowth = ReliabilityPlateauEvidence(rss: .growthOverTenPercent,
            descriptors: .withinPolicy, threads: .withinPolicy)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: growing, plateau: observedGrowth).validate()
        }
        var withoutRSS = valid.checkpoints
        withoutRSS[7] = ReliabilityCheckpoint(phase: .quiescence,
            completedEligibleOperations: 60, wallSeconds: 8.5, peakRSSBytes: 100,
            liveRSSBytes: nil, descriptors: 10, threads: 10, activeOwners: 0,
            queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: nil)
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(rounds: 8, checkpoints: withoutRSS, plateau: measured).validate()
        }

        let full = Self.fullRoundsFixture()
        try full.validate()
        for (index, field, value) in [(0, "activeOwners", 1),
                                      (1, "activeOwners", 1),
                                      (10, "queued", 9),
                                      (13, "queued", 1),
                                      (1, "completedEligibleOperations", 40_960)] {
            let hollow = try Self.finiteMutation(full, section: "checkpoints",
                index: index, field: field, value: value)
            #expect(throws: ReliabilityValidationFailure.self) { try hollow.validate() }
        }
        let blockedArm = try Self.finiteMutation(full, section: "arms", index: 0,
            field: "deliberatelyBlocked", value: 1)
        #expect(throws: ReliabilityValidationFailure.self) { try blockedArm.validate() }
    }

    /// One seconds-scale schedule validates a persistent-session report without
    /// borrowing ten accelerated arms, virtual weeks or independent fault rows.
    /// Mutating one observed field at a time must reject hollow complete evidence.
    /// - Throws: Fixture encoding/decoding or an unexpected validator result.
    @Test func durationSessionRejectsHollowContinuity() throws {
        let valid = Self.durationFixture()
        try valid.validate()
        try valid.validate()
        let mutations: [(String, Any)] = [
            ("eligibleCommands", 7), ("heartbeatACKs", 37),
            ("scope", "wallClockCandidate"),
            ("maximumHeartbeatGapMilliseconds", 1_001),
            ("missedHeartbeatSlots", 1), ("missedCommandSlots", 1),
            ("maximumCommandLatenessMilliseconds", 1_001),
            ("firstPostQuietMilliseconds", 1_599),
            ("lastConfirmedMilliseconds", 1_799),
            ("dailyConfirmed", [6, 2, 0, 0, 0, 0, 0]),
            ("shapeCounts", [0, 2, 1, 1, 1, 1, 1, 1, 0, 0]),
            ("peerSends", 12), ("storageHolds", 0), ("handlerHolds", 0),
            ("observedReconnects", 0), ("actualQuietMilliseconds", 399),
            ("postQuietConfirmed", 1), ("ownersAfterStop", 1),
            ("runtimeStarts", 2), ("runtimeJoinedStops", 0),
            ("authoritySetCreations", 2), ("authorityStoreCount", 2),
            ("runtimeIncarnationEnd", "00000000-0000-4000-8000-000000000009"),
            ("authoritySetIncarnationEnd", "00000000-0000-4000-8000-000000000009"),
            ("authorityStoreIncarnationsEnd", ["00000000-0000-4000-8000-000000000003",
                "00000000-0000-4000-8000-000000000004",
                "00000000-0000-4000-8000-000000000009"])
        ]
        for (field, value) in mutations {
            let hollow = try Self.durationMutation(valid, section: "durationSession",
                field: field, value: value)
            #expect(throws: ReliabilityValidationFailure.self) { try hollow.validate() }
        }
        let stalled = try Self.durationMutation(valid, section: "continuity",
            field: "monotonicSeconds", value: 1.0)
        #expect(throws: ReliabilityValidationFailure.self) { try stalled.validate() }
        let replaced = try Self.durationMutation(valid, section: "continuity",
            field: "endProcessID", value: 2)
        #expect(throws: ReliabilityValidationFailure.self) { try replaced.validate() }
        var missing = valid
        missing.durationSession = nil
        #expect(throws: ReliabilityValidationFailure.self) { try missing.validate() }
        let classified = try Self.durationMutation(valid, section: "durationSession",
            field: "latencyByClass", value: [])
        #expect(throws: ReliabilityValidationFailure.self) { try classified.validate() }
        let runaway = try Self.durationMutation(valid, section: "durationSession",
            field: "scheduledHeartbeats", value: 43)
        let matchedRunaway = try Self.durationMutation(runaway, section: "durationSession",
            field: "heartbeatACKs", value: 43)
        #expect(throws: ReliabilityValidationFailure.self) { try matchedRunaway.validate() }
        let encoded = try JSONEncoder().encode(valid)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var durationCheckpoints = try #require(object["checkpoints"] as? [[String: Any]])
        durationCheckpoints[1].removeValue(forKey: "metadataRows")
        object["checkpoints"] = durationCheckpoints
        let missingDurationMetadata = try JSONDecoder().decode(ReliabilityReport.self,
            from: JSONSerialization.data(withJSONObject: object))
        #expect(throws: ReliabilityValidationFailure.self) {
            try missingDurationMetadata.validate()
        }
    }

    /// The literal seven-day schedule derives 5,025 eligible command slots after
    /// 15 aligned quiet slots, distinct from the separate 5,040-command virtual
    /// week pair.
    /// - Throws: Invalid fixed schedule arithmetic.
    @Test func fullDurationScheduleKeepsItsOwnDenominator() throws {
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 120_000,
            heartbeatCadenceMilliseconds: 30_000, quietMilliseconds: 1_800_000,
            finalRenewalMilliseconds: 3_600_000)
        let expected = try schedule.expectedProgress(durationSeconds: 604_800)
        #expect(expected.daily == [720, 720, 720, 720, 720, 720, 705])
        #expect(expected.daily.reduce(0, +) == 5_025)
        #expect(expected.postQuiet == 30)
        let heartbeats = try schedule.heartbeatBounds(durationSeconds: 604_800)
        #expect(heartbeats.lowerBound == 20_158 && heartbeats.upperBound == 20_162)
        #expect(!heartbeats.contains(20_163))
    }

    /// Cancelled and failed owned runs can retain structurally bounded terminal
    /// accounting; neither is a qualifying report, including with a nil path.
    /// - Throws: Unexpected temporary-file, decoding or validation failure.
    @Test func terminalReportsWriteWithoutClaimingSuccess() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        for status: ReliabilityStatus in [.failed, .cancelled] {
            let path = directory.appendingPathComponent(status.rawValue + ".json")
            let report = Self.fixture(status: status, finalOwners: nil)
            try report.write(to: path.path)
            let restored = try JSONDecoder().decode(ReliabilityReport.self, from: Data(contentsOf: path))
            #expect(restored.status == status)
            #expect(restored.processExitCode == 1)
            #expect(restored.finalOwners == nil)
            #expect(throws: ReliabilityValidationFailure.self) { try restored.validate() }
        }
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(status: .failed, finalOwners: -1).write(to: nil)
        }
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(finalOwners: nil).write(to: nil)
        }
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.fixture(finalOwners: 1).write(to: nil)
        }
    }

    /// Exact Git/tree, pin and executable bytes are read back independently;
    /// changing the binary changes its digest and dirty source refuses capture.
    /// - Throws: Temporary Git fixture, hashing or unexpected identity failure.
    @Test func identityCaptureRejectsDirtyAndMovedInputs() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let source = directory.appendingPathComponent("DiscordKit", isDirectory: true)
        let executable = directory.appendingPathComponent("runner.bin")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let lock = source.appendingPathComponent("Package.resolved")
        try Data("pinned input\n".utf8).write(to: lock)
        try Data("first binary\n".utf8).write(to: executable)
        try Self.git(["init", "-q"], root: source)
        try Self.git(["add", "Package.resolved"], root: source)
        try Self.git(["-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
            "commit", "-qm", "pin input"], root: source)
        let first = try ReliabilityIdentity.capture(repository: source,
            executable: executable, lockfile: lock)
        #expect(first.sourceCommit.utf8.count == 40 && first.sourceTree.utf8.count == 40)
        #expect(first.lockSHA256.utf8.count == 64 && first.executableSHA256.utf8.count == 64)
        #expect(try ReliabilityIdentity.capture(repository: source,
            executable: executable, lockfile: lock) == first)
        let selectedCompiler = directory.appendingPathComponent("swift-6.4.1-fixture")
        try Data("#!/bin/sh\nprintf 'Swift fixture 6.4.1\\n'\n".utf8).write(to: selectedCompiler)
        try FileManager.default.setAttributes([.posixPermissions: 0o755],
            ofItemAtPath: selectedCompiler.path)
        let injected = try ReliabilityIdentity.capture(repository: source,
            executable: executable, lockfile: lock, compilerExecutable: selectedCompiler)
        #expect(injected.compiler.contains(selectedCompiler.path))
        #expect(injected.compiler.contains("Swift fixture 6.4.1"))
        #expect(throws: ReliabilityValidationFailure.self) {
            try ReliabilityIdentity.capture(repository: source,
                executable: executable, lockfile: lock,
                compilerExecutable: directory.appendingPathComponent("missing-swift"))
        }
        let driver = directory.appendingPathComponent("swift-driver-fixture")
        let driverLink = directory.appendingPathComponent("swift-driver-entry-fixture")
        try Data("""
        #!/bin/sh
        case "$0" in
          */swift-driver-entry-fixture) printf 'Swift symlink entry fixture\n' ;;
          *) exit 1 ;;
        esac
        """.utf8).write(to: driver)
        try FileManager.default.setAttributes([.posixPermissions: 0o755],
            ofItemAtPath: driver.path)
        try FileManager.default.createSymbolicLink(at: driverLink, withDestinationURL: driver)
        let linkedCompiler = try ReliabilityIdentity.capture(repository: source,
            executable: executable, lockfile: lock, compilerExecutable: driverLink)
        #expect(linkedCompiler.compiler == driver.resolvingSymlinksInPath().path
            + "\nSwift symlink entry fixture")
        let verboseCompiler = directory.appendingPathComponent("verbose-swift")
        try Data(("#!/bin/sh\nprintf '" + String(repeating: "x", count: 5_000) + "'\n").utf8)
            .write(to: verboseCompiler)
        try FileManager.default.setAttributes([.posixPermissions: 0o755],
            ofItemAtPath: verboseCompiler.path)
        #expect(throws: ReliabilityValidationFailure.self) {
            try ReliabilityIdentity.capture(repository: source,
                executable: executable, lockfile: lock, compilerExecutable: verboseCompiler)
        }
        try Data("different binary\n".utf8).write(to: executable)
        let moved = try ReliabilityIdentity.capture(repository: source,
            executable: executable, lockfile: lock)
        #expect(moved.sourceCommit == first.sourceCommit && moved.sourceTree == first.sourceTree)
        #expect(moved.executableSHA256 != first.executableSHA256)
        try Data("changed pin\n".utf8).write(to: lock)
        #expect(throws: ReliabilityValidationFailure.self) {
            try ReliabilityIdentity.capture(repository: source,
                executable: executable, lockfile: lock)
        }
    }

    /// Runs one fixed local Git command against only the disposable fixture.
    /// - Parameters:
    ///   - arguments: Literal local Git operation for fixture setup.
    ///   - root: Owned temporary repository, never the user's checkout.
    /// - Throws: Launch or nonzero Git exit.
    private static func git(_ arguments: [String], root: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", root.path] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw ReliabilityValidationFailure.invalidReport("fixtureGit")
        }
    }

    /// Supplies one complete finite fixture with all fixed arm identities.
    /// - Parameters:
    ///   - rounds: Eligible operations per arm, four for ordinary negative controls.
    ///   - arms: Optional mutated arm set, default all required distinct arms.
    ///   - weeks: Optional altered virtual week pair.
    ///   - faults: Optional altered expected-fault row.
    ///   - finalOwners: Measured final owner count; nil only for an unmeasured partial run.
    ///   - plateau: Measured resource classification, unavailable for the tiny fixture.
    /// - Returns: Compact internally consistent synthetic report.
    private static func fixture(rounds: Int = 4, arms: [ReliabilityArmReport]? = nil,
        weeks: [ReliabilityWeekReport]? = nil, faults: [ReliabilityFaultReport]? = nil,
        checkpoints: [ReliabilityCheckpoint]? = nil,
        status: ReliabilityStatus = .complete, processExitCode: Int? = nil,
        durationSeconds: Int? = nil, checkpointSeconds: Double = 1,
        identity: ReliabilityIdentity? = nil, finalOwners: Int? = 0,
        plateau: ReliabilityPlateauEvidence = .unavailable) -> ReliabilityReport {
        let total = rounds * ReliabilityArmID.allCases.count
        let defaultCheckpoints: [ReliabilityCheckpoint] = rounds >= 8
            ? (0...9).map { index in
                let phase: ReliabilityCheckpointPhase = switch index {
                case 0: .start
                case 1...5: .steady
                case 6, 7: .quiescence
                case 8: .recovery
                default: .final
                }
                let completed: Int = switch index {
                case 7: 6 * total / 8
                case 8: 7 * total / 8
                case 9: total
                default: index * total / 8
                }
                let wall = index == 7 ? 8.5 : index == 8 ? 9 : index == 9 ? 10 : Double(index)
                return ReliabilityCheckpoint(phase: phase,
                    completedEligibleOperations: completed,
                    wallSeconds: wall, peakRSSBytes: 100,
                    liveRSSBytes: 100, descriptors: 10, threads: 10, activeOwners: 0,
                    queued: 0, oldestQueueAgeMilliseconds: nil,
                    metadataRows: (1...5).contains(index) || index == 8 ? 4 : nil)
            } : [
                ReliabilityCheckpoint(phase: .start, completedEligibleOperations: 0,
                    wallSeconds: 0, peakRSSBytes: 1, liveRSSBytes: nil,
                    descriptors: nil, threads: nil, activeOwners: 0,
                    queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: nil),
                ReliabilityCheckpoint(phase: .final, completedEligibleOperations: total,
                    wallSeconds: checkpointSeconds, peakRSSBytes: 1, liveRSSBytes: nil,
                    descriptors: nil, threads: nil, activeOwners: 0,
                    queued: 0, oldestQueueAgeMilliseconds: nil, metadataRows: nil)]
        var report = ReliabilityReport(schemaVersion: 1, requestedRounds: durationSeconds == nil ? rounds : nil,
            requestedDurationSeconds: durationSeconds,
            seed: 29, status: status,
            processExitCode: processExitCode ?? (status == .complete ? 0 : 1),
            arms: arms ?? ReliabilityArmID.allCases.map { arm($0, rounds: rounds) },
            weeks: weeks ?? [week(false), week(true)],
            faults: faults ?? ReliabilityFaultID.allCases.map { fault($0) },
            checkpoints: checkpoints ?? defaultCheckpoints,
            finalOwners: finalOwners,
            identity: identity ?? ReliabilityIdentity(sourceCommit: String(repeating: "a", count: 40),
                sourceTree: String(repeating: "b", count: 40),
                lockSHA256: String(repeating: "c", count: 64),
                executableSHA256: String(repeating: "d", count: 64),
                compiler: "/usr/bin/swift\nSwift test fixture", operatingSystem: "offline fixture"))
        report.resourcePlateau = plateau
        return report
    }

    /// Supplies the exact fourteen boundary positions produced by ten 40,961-round arms.
    /// - Returns: A complete synthetic full-profile report with ownerless joined boundaries.
    private static func fullRoundsFixture() -> ReliabilityReport {
        let rounds = 40_961
        let samples = (0...13).map { index -> ReliabilityCheckpoint in
            let phase: ReliabilityCheckpointPhase = switch index {
            case 0: .start
            case 1...7: .steady
            case 8...9: .quiescence
            case 10...12: .recovery
            default: .final
            }
            let completed = switch index {
            case 0: 0
            case 1...7: index * rounds
            case 8...9: 7 * rounds
            case 10...12: (index - 2) * rounds
            default: 10 * rounds
            }
            let wall = index < 9 ? Double(index) : Double(index + 1)
            return ReliabilityCheckpoint(phase: phase,
                completedEligibleOperations: completed, wallSeconds: wall,
                peakRSSBytes: 100, liveRSSBytes: 100, descriptors: 10,
                threads: 10, activeOwners: 0, queued: 0,
                oldestQueueAgeMilliseconds: nil,
                metadataRows: phase == .steady || phase == .recovery ? 4 : nil)
        }
        return fixture(rounds: rounds, checkpoints: samples,
            plateau: ReliabilityPlateauEvidence(rss: .withinPolicy,
                descriptors: .withinPolicy, threads: .withinPolicy))
    }

    /// Changes one encoded full-profile field while retaining every other qualifying input.
    /// - Parameters:
    ///   - report: Complete source report.
    ///   - section: Fixed report array containing the selected arm or checkpoint.
    ///   - index: One member of the selected array.
    ///   - field: Scalar field to contradict without changing identity or population.
    ///   - value: Deliberately invalid integer replacement.
    /// - Returns: Decoded report with only the requested field altered.
    /// - Throws: Unexpected fixture serialization or missing selected array.
    private static func finiteMutation(_ report: ReliabilityReport, section: String,
        index: Int, field: String, value: Int) throws -> ReliabilityReport {
        let encoded = try JSONEncoder().encode(report)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        var rows = try #require(object[section] as? [[String: Any]])
        rows[index][field] = value
        object[section] = rows
        return try JSONDecoder().decode(ReliabilityReport.self,
            from: JSONSerialization.data(withJSONObject: object))
    }

    /// A 400 ms interval between millisecond samples must not be shortened
    /// by floating-point subtraction. An actual 399 ms sample still fails.
    /// - Throws: Rejection of exactly the required quiet period.
    @Test func durationQuietIntervalAcceptsExactMilliseconds() throws {
        try Self.durationFixture(quietStart: 1.201, quietEnd: 1.601).validate()
        #expect(throws: ReliabilityValidationFailure.self) {
            try Self.durationFixture(quietStart: 1.201, quietEnd: 1.600).validate()
        }
    }

    /// Constructs a two-second real-clock report shape without claiming that a
    /// seven-day process or external host monitoring actually ran in this fixture.
    /// - Parameters:
    ///   - quietStart: Quiet checkpoint time after the command clock starts.
    ///   - quietEnd: Recovery checkpoint time after the command clock starts.
    /// - Returns: One eight-command duration report with the selected boundaries.
    private static func durationFixture(quietStart: Double = 1.2,
        quietEnd: Double = 1.7) -> ReliabilityReport {
        let schedule = ReliabilityDurationSchedule(commandCadenceMilliseconds: 200,
            heartbeatCadenceMilliseconds: 50, quietMilliseconds: 400,
            finalRenewalMilliseconds: 400)
        let runtimeID = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
        let authorityID = UUID(uuidString: "00000000-0000-4000-8000-000000000002")!
        let storeIDs = [3, 4, 5].map {
            UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", $0))!
        }
        let session = ReliabilityDurationSession(scope: .diagnostic, schedule: schedule,
            eligibleCommands: 8,
            confirmedCommands: 8, terminalRejected: 0, terminalUnsent: 0,
            terminalExpired: 0, terminalUncertain: 0, peerSends: 13,
            scheduledHeartbeats: 38, heartbeatACKs: 38,
            maximumHeartbeatGapMilliseconds: 50, missedHeartbeatSlots: 0,
            missedCommandSlots: 0, maximumCommandLatenessMilliseconds: 0,
            dailyConfirmed: [8, 0, 0, 0, 0, 0, 0],
            shapeCounts: [1, 1, 1, 1, 1, 1, 1, 1, 0, 0],
            firstSuccessOrdinal: 1, lastSuccessOrdinal: 8, firstMissOrdinal: nil,
            generationStart: 1, generationEnd: 2, observedReconnects: 1,
            storageHolds: 1, handlerHolds: 1, actualQuietMilliseconds: 500,
            postQuietConfirmed: 2, firstPostQuietMilliseconds: 1_600,
            lastConfirmedMilliseconds: 1_800, firstPostQuietSucceeded: true,
            finalCommandSucceeded: true, duplicateEffects: 0, earlySends: 0,
            expiredSends: 0, ownersAfterStop: 0,
            runtimeIncarnationStart: runtimeID, runtimeIncarnationEnd: runtimeID,
            authoritySetIncarnationStart: authorityID, authoritySetIncarnationEnd: authorityID,
            authorityStoreIncarnationsStart: storeIDs,
            authorityStoreIncarnationsEnd: storeIDs, authorityStoreCount: storeIDs.count,
            runtimeStarts: 1, runtimeJoinedStops: 1, authoritySetCreations: 1,
            latencyByClass: [
                ReliabilityLatencyReport(kind: .initial, distribution: histogram(count: 8)),
                ReliabilityLatencyReport(kind: .botRest, distribution: histogram(count: 3)),
                ReliabilityLatencyReport(kind: .originalEdit, distribution: histogram(count: 1)),
                ReliabilityLatencyReport(kind: .followup, distribution: histogram(count: 1))])
        let checkpoints = [
            durationCheckpoint(.start, completed: 0, wall: 0),
            durationCheckpoint(.steady, completed: 6, wall: 1.0),
            durationCheckpoint(.quiescence, completed: 6, wall: quietStart),
            durationCheckpoint(.recovery, completed: 6, wall: quietEnd),
            durationCheckpoint(.final, completed: 8, wall: 2.2)]
        var report = ReliabilityReport(schemaVersion: 1, requestedRounds: nil,
            requestedDurationSeconds: 2, seed: 29, status: .complete,
            processExitCode: 0, arms: [], weeks: [], faults: [],
            checkpoints: checkpoints, finalOwners: 0, identity: fixture().identity)
        report.continuity = ReliabilityContinuity(startProcessID: 1, endProcessID: 1,
            startedAtUTC: "2026-12-16T00:00:00Z", endedAtUTC: "2026-12-16T00:00:03Z",
            monotonicSeconds: 2.3, restartCount: 0)
        report.durationSession = session
        return report
    }

    /// Supplies a bounded scalar process sample at one real-clock phase boundary.
    /// - Parameters:
    ///   - phase: Ordered duration stage.
    ///   - completed: Eligible operations completed by this point in the one session.
    ///   - wall: Actual seconds since the process-local start.
    /// - Returns: One fixed RSS sample without unsupported OS metric claims.
    private static func durationCheckpoint(_ phase: ReliabilityCheckpointPhase,
        completed: Int, wall: Double) -> ReliabilityCheckpoint {
        ReliabilityCheckpoint(phase: phase, completedEligibleOperations: completed,
            wallSeconds: wall, peakRSSBytes: 100, liveRSSBytes: 100,
            descriptors: nil, threads: nil, activeOwners: 0, queued: 0,
            oldestQueueAgeMilliseconds: nil, metadataRows: 0)
    }

    /// Alters one encoded field without rebuilding the rest of the qualifying population.
    /// - Parameters:
    ///   - report: Complete tiny duration fixture.
    ///   - section: Closed nested report object to mutate.
    ///   - field: One selected field inside that object.
    ///   - value: Deliberately wrong JSON scalar or bounded array.
    /// - Returns: Decoded report with exactly one altered field.
    /// - Throws: Unexpected fixture serialization or missing nested object.
    private static func durationMutation(_ report: ReliabilityReport, section: String,
        field: String, value: Any) throws -> ReliabilityReport {
        let original = try JSONEncoder().encode(report)
        guard var root = try JSONSerialization.jsonObject(with: original) as? [String: Any],
              var nested = root[section] as? [String: Any] else {
            throw ReliabilityValidationFailure.invalidReport("durationFixtureJSON")
        }
        nested[field] = value
        root[section] = nested
        let changed = try JSONSerialization.data(withJSONObject: root)
        return try JSONDecoder().decode(ReliabilityReport.self, from: changed)
    }

    /// Builds one exact finite arm without retaining event history.
    /// - Parameters:
    ///   - id: One required workload identity.
    ///   - rounds: Configured eligible population for this arm.
    ///   - confirmed: Completed eligible work.
    ///   - duplicateEffects: Extra physical duplicate effects.
    ///   - progressSequenceEnd: Final run-local sequence, 14 normally.
    ///   - ownersAfterStop: Retained local work after Stop.
    ///   - generationEnd: Final observed shard generation.
    /// - Returns: One fixed finite arm report.
    private static func arm(_ id: ReliabilityArmID, rounds: Int = 4, confirmed: Int? = nil,
        duplicateEffects: Int = 0, progressSequenceEnd: UInt64? = nil,
        ownersAfterStop: Int = 0, generationEnd: UInt64 = 1,
        maximumQueue: Int = ReliabilityPolicy.maximumQueue,
        dailyConfirmed: [Int]? = nil,
        histogramCount: Int? = nil) -> ReliabilityArmReport {
        var report = ReliabilityArmReport(id: id, configuredRounds: rounds, eligible: rounds,
            deliberatelyBlocked: 0,
            confirmed: confirmed ?? rounds, definiteRejection: 0, definitelyUnsent: 0, expired: 0,
            uncertain: 0, peerSends: id == .continuation ? rounds * 3 :
                (id == .stableBotRepeated || id == .stableBotDistinct ||
                    id == .aliasMigration || id == .hotPartition ? rounds * 2 : rounds),
            sendsPerEligible: id == .continuation ? 3 :
                (id == .stableBotRepeated || id == .stableBotDistinct ||
                    id == .aliasMigration || id == .hotPartition ? 2 : 1),
            duplicateEffects: duplicateEffects,
            earlySends: 0, expiredSends: 0, firstSuccessOrdinal: 1,
            lastSuccessOrdinal: rounds, firstMissOrdinal: nil, progressSequenceStart: 10,
            progressSequenceEnd: progressSequenceEnd ?? UInt64(10 + rounds), generationStart: 1,
            generationEnd: generationEnd, peakQueue: 1, maximumQueue: maximumQueue,
            peakMetadata: 8, maximumMetadata: id == .hotPartition
                ? ReliabilityPolicy.hotPartitionMetadata : ReliabilityPolicy.maximumMetadata,
            dailyConfirmed: dailyConfirmed ?? (rounds >= 7
                ? [rounds - 6, 1, 1, 1, 1, 1, 1] : [1, 1, 1, 1, 0, 0, 0]),
            latencyByClass: (id == .continuation ? [.initial, .originalEdit, .followup] :
                (id == .stableBotRepeated || id == .stableBotDistinct ||
                    id == .aliasMigration || id == .hotPartition
                    ? [.initial, .botRest] : [.initial]))
                .map { ReliabilityLatencyReport(kind: $0,
                    distribution: histogram(count: histogramCount ?? rounds)) },
            postUnblockProbeSucceeded: true, finalShardSucceeded: true, ownersAfterStop: ownersAfterStop)
        report.timeToRecoveryMilliseconds = 0.1
        return report
    }

    /// Produces one exact fixed-policy bounded population for synthetic reports.
    /// - Parameter count: Whole-population duration observations.
    /// - Returns: Immutable full-population histogram with no raw sample retention.
    private static func histogram(count: Int) -> HistogramSnapshot {
        let configuration = try! HistogramConfiguration(lowerBoundNanoseconds: 0,
            upperBoundNanoseconds: ReliabilityPolicy.maximumLatencyNanoseconds,
            bucketWidthNanoseconds: ReliabilityPolicy.latencyBucketNanoseconds)
        var value = BoundedHistogram(configuration: configuration)
        value.record(1_000_000, count: UInt64(count))
        return value.snapshot()
    }

    /// Supplies the independently expected blocked and terminal counts for each
    /// fixed fault instead of treating rejection or uncertainty as success.
    /// - Parameters:
    ///   - id: One named fault schedule entry.
    ///   - peerSends: Optional deliberately altered physical handoff count.
    ///   - timeToRecoveryMilliseconds: Deliberately missing or altered recovery receipt.
    ///   - outcomeReason: Optional deliberately altered typed terminal cause.
    /// - Returns: Fully reconciled one-injection offline control.
    private static func fault(_ id: ReliabilityFaultID, peerSends: Int? = nil,
        timeToRecoveryMilliseconds: Double? = 0.1,
        outcomeReason: ReliabilityFaultOutcomeReason? = nil) -> ReliabilityFaultReport {
        let blocked: Int, eligible: Int, confirmed: Int, rejected: Int, uncertain: Int
        switch id {
        case .storageHold, .handlerHold, .missedACK, .reconnect:
            (blocked, eligible, confirmed, rejected, uncertain) = (1, 1, 1, 0, 0)
        case .rate429:
            (blocked, eligible, confirmed, rejected, uncertain) = (0, 2, 1, 1, 0)
        case .ambiguousWrite:
            (blocked, eligible, confirmed, rejected, uncertain) = (0, 2, 1, 0, 1)
        case .quiescence, .renewedProbe:
            (blocked, eligible, confirmed, rejected, uncertain) = (0, 1, 1, 0, 0)
        }
        return ReliabilityFaultReport(id: id, expected: 1, observed: 1,
            deliberatelyBlocked: blocked, logicalReceipts: blocked + eligible,
            eligibleReceipts: eligible, terminalConfirmed: confirmed,
            terminalRejected: rejected, terminalUnsent: 0, terminalExpired: 0,
            terminalUncertain: uncertain, peerSends: peerSends ?? id.expected.peerSends,
            firstEligibleProbeSucceeded: true,
            duplicateEffects: 0, earlySends: 0, expiredSends: 0,
            timeToRecoveryMilliseconds: timeToRecoveryMilliseconds,
            outcomeReason: outcomeReason ?? (id == .rate429 ? .completeHTTP429 :
                id == .ambiguousWrite ? .unknownMutationOutcome : nil))
    }
    /// Binds one distinct virtual week with daily progress and complete ACKs.
    /// - Parameter learned: Whether the server supplied learned rate headers.
    /// - Returns: Exact independent weekly control.
    private static func week(_ learned: Bool) -> ReliabilityWeekReport {
        ReliabilityWeekReport(learnedHeaders: learned, eligibleCommands: 5_040,
            confirmedCommands: 5_040, scheduledHeartbeats: 20_160,
            heartbeatACKs: 20_160, dailyConfirmed: Array(repeating: 720, count: 7),
            finalGeneration: 1, ownersAfterStop: 0)
    }
}
