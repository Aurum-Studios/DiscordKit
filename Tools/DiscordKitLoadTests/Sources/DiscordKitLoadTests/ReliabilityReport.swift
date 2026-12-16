// File: Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/ReliabilityReport.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordBenchmarkSupport
import Crypto
import Foundation

/// Immutable local qualification bounds shared by the producer and validator.
enum ReliabilityPolicy {
    static let maximumQueue = 8
    static let maximumMetadata = 4_096
    /// Eight metadata rows select exactly one in-process rate partition.
    static let hotPartitionMetadata = 8
    static let maximumLatencyNanoseconds: UInt64 = 60_000_000_000
    static let latencyBucketNanoseconds: UInt64 = 10_000_000
}

/// Fixed, separately reconciled sustained-progress workloads; the name of one
/// arm cannot hide a missing header shape, bot major, continuation or shard.
enum ReliabilityArmID: String, Codable, CaseIterable, Hashable, Sendable {
    case bucketAndRemaining
    case bucketOnly
    case remainingOnly
    case noHeaders
    case stableBotRepeated
    case stableBotDistinct
    case continuation
    case aliasMigration
    case hotPartition
    case mixedShards
}

/// Fixed fault schedule rows that cannot be replaced by an aggregate success label.
enum ReliabilityFaultID: String, Codable, CaseIterable, Hashable, Sendable {
    case storageHold
    case handlerHold
    case rate429
    case ambiguousWrite
    case missedACK
    case reconnect
    case quiescence
    case renewedProbe

    /// Fixed scripted receipt/terminal partition for one injection and recovery.
    /// Rejection and uncertainty are never relabeled as successful fault effects.
    var expected: (blocked: Int, eligible: Int, confirmed: Int,
        rejected: Int, uncertain: Int, peerSends: Int) {
        switch self {
        case .storageHold, .handlerHold, .missedACK, .reconnect:
            (1, 1, 1, 0, 0, 1)
        case .rate429:
            (0, 2, 1, 1, 0, 3)
        case .ambiguousWrite:
            (0, 2, 1, 0, 1, 2)
        case .quiescence, .renewedProbe:
            (0, 1, 1, 0, 0, 1)
        }
    }
}

/// Fixed receipt-to-confirmation populations retained independently by effect family.
enum ReliabilityLatencyClass: String, Codable, CaseIterable, Hashable, Sendable {
    case initial
    case botRest
    case originalEdit
    case followup
}

/// Full-population bounded duration evidence for one logical effect family.
struct ReliabilityLatencyReport: Codable, Sendable {
    let kind: ReliabilityLatencyClass
    let distribution: HistogramSnapshot
}

/// Only a fully joined and reconciled run may qualify a local candidate.
enum ReliabilityStatus: String, Codable, Equatable, Sendable {
    case complete, cancelled, failed
}

/// A complete process exit cannot turn missing or contradictory evidence into success.
enum ReliabilityValidationFailure: Error, Equatable, Sendable, CustomStringConvertible {
    case invalidReport(String)

    /// Names only the fixed violated invariant, never a response or interaction.
    var description: String {
        switch self {
        case .invalidReport(let reason): "reliability.\(reason)"
        }
    }
}

/// Complete terminal accounting for one fixed arm, independent of fault work.
struct ReliabilityArmReport: Codable, Sendable {
    let id: ReliabilityArmID
    let configuredRounds: Int
    let eligible: Int
    let deliberatelyBlocked: Int
    let confirmed: Int
    let definiteRejection: Int
    let definitelyUnsent: Int
    let expired: Int
    let uncertain: Int
    let peerSends: Int
    let sendsPerEligible: Int
    let duplicateEffects: Int
    let earlySends: Int
    let expiredSends: Int
    let firstSuccessOrdinal: Int?
    let lastSuccessOrdinal: Int?
    let firstMissOrdinal: Int?
    let progressSequenceStart: UInt64
    let progressSequenceEnd: UInt64
    let generationStart: UInt64
    let generationEnd: UInt64
    let peakQueue: Int
    let maximumQueue: Int
    let peakMetadata: Int
    let maximumMetadata: Int
    let dailyConfirmed: [Int]
    let latencyByClass: [ReliabilityLatencyReport]
    let postUnblockProbeSucceeded: Bool
    let finalShardSucceeded: Bool
    let ownersAfterStop: Int
}

/// Virtual week remains separate from the accelerated per-arm churn counts.
struct ReliabilityWeekReport: Codable, Sendable {
    let learnedHeaders: Bool
    let eligibleCommands: Int
    let confirmedCommands: Int
    let scheduledHeartbeats: Int
    let heartbeatACKs: Int
    let dailyConfirmed: [Int]
    let finalGeneration: UInt64
    let ownersAfterStop: Int
}

/// Scripted negative work has an independent denominator and recovery probe.
struct ReliabilityFaultReport: Codable, Sendable {
    let id: ReliabilityFaultID
    let expected: Int
    let observed: Int
    let deliberatelyBlocked: Int
    let logicalReceipts: Int
    let eligibleReceipts: Int
    let terminalConfirmed: Int
    let terminalRejected: Int
    let terminalUnsent: Int
    let terminalExpired: Int
    let terminalUncertain: Int
    /// Physical bot or callback HTTP handoffs, excluding Gateway discovery and blocked work.
    let peerSends: Int
    let firstEligibleProbeSucceeded: Bool
    let duplicateEffects: Int
    let earlySends: Int
    let expiredSends: Int
}

/// Fixed checkpoint phase; a final-only report cannot prove periodic progress.
enum ReliabilityCheckpointPhase: String, Codable, Equatable, Sendable {
    case start, steady, quiescence, recovery, final

    /// Fixed order for one uninterrupted run's bounded resource samples.
    var rank: Int {
        switch self {
        case .start: 0
        case .steady: 1
        case .quiescence: 2
        case .recovery: 3
        case .final: 4
        }
    }
}

/// One fixed-cardinality resource sample, not a per-command event record.
struct ReliabilityCheckpoint: Codable, Sendable {
    let phase: ReliabilityCheckpointPhase
    /// Total eligible operations completed across the ten churn arms; week and fault work is separate.
    let completedEligibleOperations: Int
    let wallSeconds: Double
    let peakRSSBytes: UInt64
    let liveRSSBytes: UInt64?
    let descriptors: Int?
    let threads: Int?
    let activeOwners: Int
    let queued: Int
    let oldestQueueAgeMilliseconds: Double?
    let metadataRows: Int
}

/// Closed classification of one measured resource trend after the steady checkpoint.
enum ReliabilityPlateauStatus: String, Codable, Equatable, Sendable {
    case withinPolicy, growthOverTenPercent, unavailable
}

/// Per-metric post-quiescence evidence; unsupported OS gauges remain visibly unavailable.
struct ReliabilityPlateauEvidence: Codable, Sendable {
    let rss: ReliabilityPlateauStatus
    let descriptors: ReliabilityPlateauStatus
    let threads: ReliabilityPlateauStatus

    /// No platform measurement has been supplied by an incomplete or tiny fixture.
    static let unavailable = Self(rss: .unavailable, descriptors: .unavailable,
        threads: .unavailable)
}

/// Exact local run identity, captured from the executable and committed tree.
struct ReliabilityIdentity: Codable, Equatable, Sendable {
    let sourceCommit: String
    let sourceTree: String
    let lockSHA256: String
    let executableSHA256: String
    let compiler: String
    let operatingSystem: String

    /// Captures the actual clean source tree, pinned executable dependency graph
    /// and running binary before or after the joined workload. Callers compare
    /// both captures; a moved binary, dirty source or changed pin fails closed.
    /// - Parameter requireExplicitCompiler: True for an uninterrupted duration
    ///   run; refuses PATH fallback unless DK_RELIABILITY_SWIFT is pinned.
    /// - Returns: Exact local commit/tree, SHA-256 digests and host toolchain.
    /// - Throws: Missing Git, dirty source, unreadable executable or lockfile.
    static func capture(requireExplicitCompiler: Bool = false) throws -> Self {
        let root = LoadPaths.packageDirectory.deletingLastPathComponent().deletingLastPathComponent()
        #if os(Linux)
        let image = URL(fileURLWithPath: "/proc/self/exe")
        #else
        guard let executable = CommandLine.arguments.first, !executable.isEmpty else {
            throw ReliabilityValidationFailure.invalidReport("executablePath")
        }
        let image = URL(fileURLWithPath: executable)
        #endif
        return try capture(repository: root, executable: image,
            lockfile: LoadPaths.packageDirectory.appendingPathComponent("Package.resolved"),
            compilerExecutable: selectedCompiler(requireExplicit: requireExplicitCompiler))
    }

    /// Captures one explicit local fixture or process identity with the same fail-closed
    /// path used by the public zero-argument runtime entry.
    /// - Parameters:
    ///   - repository: Clean Git checkout whose HEAD and tree own source input.
    ///   - executable: Actual launched process image or an isolated test file.
    ///   - lockfile: Exact resolved dependency input for that executable.
    ///   - compilerExecutable: Explicit selected Swift binary, or the first verified
    ///     PATH entry when nil. Hosted runs should pin DK_RELIABILITY_SWIFT.
    /// - Returns: Independently read Git, pin and executable identities.
    /// - Throws: Dirty source, missing file, command failure or hashing error.
    static func capture(repository: URL, executable: URL, lockfile: URL,
        compilerExecutable: URL? = nil) throws -> Self {
        guard try git(["status", "--porcelain", "--untracked-files=all"], root: repository).isEmpty else {
            throw ReliabilityValidationFailure.invalidReport("dirtySource")
        }
        let compiler = try compilerExecutable ?? selectedCompiler()
        let selected = compiler.resolvingSymlinksInPath()
        guard FileManager.default.isExecutableFile(atPath: selected.path) else {
            throw ReliabilityValidationFailure.invalidReport("compilerExecutable")
        }
        return Self(sourceCommit: try git(["rev-parse", "HEAD"], root: repository),
            sourceTree: try git(["rev-parse", "HEAD^{tree}"], root: repository),
            lockSHA256: try sha256(lockfile),
            executableSHA256: try sha256(executable.resolvingSymlinksInPath()),
            compiler: selected.path + "\n" + (try command(selected.path, ["--version"])),
            operatingSystem: ProcessInfo.processInfo.operatingSystemVersionString)
    }

    /// Resolves the selected compiler from a pinned absolute override or PATH,
    /// recording its resolved binary rather than assuming a macOS system path.
    /// - Parameter requireExplicit: Refuse an implicit PATH choice for duration qualification.
    /// - Returns: Executable Swift tool path for this exact run environment.
    /// - Throws: Missing, relative or nonexecutable compiler selection.
    private static func selectedCompiler(requireExplicit: Bool = false) throws -> URL {
        let environment = ProcessInfo.processInfo.environment
        if let explicit = environment["DK_RELIABILITY_SWIFT"] {
            let path = URL(fileURLWithPath: explicit)
            guard explicit.hasPrefix("/"), FileManager.default.isExecutableFile(atPath: path.path) else {
                throw ReliabilityValidationFailure.invalidReport("compilerExecutable")
            }
            return path
        }
        if requireExplicit {
            throw ReliabilityValidationFailure.invalidReport("compilerExecutable")
        }
        for directory in (environment["PATH"] ?? "").split(separator: ":") {
            guard directory.hasPrefix("/") else { continue }
            let path = URL(fileURLWithPath: String(directory)).appendingPathComponent("swift")
            if FileManager.default.isExecutableFile(atPath: path.path) { return path }
        }
        throw ReliabilityValidationFailure.invalidReport("compilerExecutable")
    }

    /// Runs a fixed read-only Git query inside the selected repository.
    /// - Parameters:
    ///   - arguments: Literal Git arguments supplied by this source, never user input.
    ///   - root: Exact local source checkout.
    /// - Returns: Bounded trimmed output, including empty clean status.
    /// - Throws: Process failure or oversized output.
    private static func git(_ arguments: [String], root: URL) throws -> String {
        try command("/usr/bin/git", ["-C", root.path] + arguments)
    }

    /// Reads one local identity command without invoking a shell or network.
    /// - Parameters:
    ///   - executable: Exact installed Git or Swift binary.
    ///   - arguments: Fixed read-only arguments.
    /// - Returns: Trimmed UTF-8 output, at most 4 KiB.
    /// - Throws: Launch, exit, encoding or output-bound failure.
    private static func command(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        try process.run()
        var data = Data()
        do {
            while let chunk = try output.fileHandleForReading.read(upToCount: min(1_024, 4_097 - data.count)),
                  !chunk.isEmpty {
                data.append(chunk)
                if data.count > 4_096 {
                    if process.isRunning { process.terminate() }
                    process.waitUntilExit()
                    throw ReliabilityValidationFailure.invalidReport("localIdentityCommand")
                }
            }
            process.waitUntilExit()
        } catch {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            throw error
        }
        guard process.terminationStatus == 0, data.count <= 4_096,
              let value = String(data: data, encoding: .utf8) else {
            throw ReliabilityValidationFailure.invalidReport("localIdentityCommand")
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Hashes a local source pin or executable in fixed-size chunks.
    /// - Parameter url: Existing local file selected before the run.
    /// - Returns: Lowercase SHA-256 without retaining the complete binary.
    /// - Throws: Missing file or read failure.
    private static func sha256(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var hasher = SHA256()
        while let chunk = try file.read(upToCount: 1_048_576), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Process-local continuity facts for a duration run; external host monitoring
/// must still establish that one process and its stores stayed uninterrupted.
struct ReliabilityContinuity: Codable, Sendable {
    let startProcessID: Int32
    let endProcessID: Int32
    let startedAtUTC: String
    let endedAtUTC: String
    let monotonicSeconds: Double
    let restartCount: Int
}

/// Bounded opt-in report whose validator must reject a hollow exit-zero run.
struct ReliabilityReport: Codable, Sendable {
    let schemaVersion: Int
    let requestedRounds: Int?
    let requestedDurationSeconds: Int?
    let seed: UInt64
    let status: ReliabilityStatus
    let processExitCode: Int
    let arms: [ReliabilityArmReport]
    let weeks: [ReliabilityWeekReport]
    let faults: [ReliabilityFaultReport]
    let checkpoints: [ReliabilityCheckpoint]
    /// Joined owner census, or nil only when a failed/cancelled run could not measure it.
    let finalOwners: Int?
    let identity: ReliabilityIdentity
    var continuity: ReliabilityContinuity? = nil
    var resourcePlateau: ReliabilityPlateauEvidence = .unavailable

    /// Bounds partial output even when cancellation or failure prevents qualification.
    /// A failed run may omit arms, but it cannot contain unlimited rows or arbitrary text.
    /// - Throws: A fixed schema or size violation without claiming workload success.
    func validateStructure() throws {
        guard schemaVersion == 1, (requestedRounds == nil) != (requestedDurationSeconds == nil),
              requestedRounds.map({ (1...1_000_000).contains($0) }) ?? true,
              requestedDurationSeconds.map({ (1...604_800).contains($0) }) ?? true,
              (status == .complete) == (processExitCode == 0),
              (finalOwners.map { $0 >= 0 } ?? (status != .complete)),
              arms.count <= ReliabilityArmID.allCases.count, weeks.count <= 2,
              faults.count <= ReliabilityFaultID.allCases.count, checkpoints.count <= 121,
              identity.compiler.utf8.count <= 4_096, identity.operatingSystem.utf8.count <= 1_024,
              (continuity?.startedAtUTC.utf8.count ?? 0) <= 64,
              (continuity?.endedAtUTC.utf8.count ?? 0) <= 64
        else { throw ReliabilityValidationFailure.invalidReport("structure") }
        let encoded = try JSONEncoder().encode(self)
        guard encoded.count <= 1_048_576 else {
            throw ReliabilityValidationFailure.invalidReport("reportBytes")
        }
    }

    /// Rejects incomplete, inconsistent, stale or resource-retaining local evidence.
    /// Counters describe one fixed population per arm; intentionally blocked fault
    /// work is counted separately and never dilutes an eligible denominator.
    /// - Throws: A fixed field name for the first violated invariant.
    func validate() throws {
        try validateStructure()
        func require(_ condition: @autoclosure () -> Bool, _ reason: String) throws {
            guard condition() else { throw ReliabilityValidationFailure.invalidReport(reason) }
        }
        try require(schemaVersion == 1, "schema")
        try require(status == .complete && processExitCode == 0, "status")
        try require((requestedRounds == nil) != (requestedDurationSeconds == nil), "mode")
        if let requestedRounds { try require((1...1_000_000).contains(requestedRounds), "rounds") }
        if let requestedDurationSeconds {
            try require((1...604_800).contains(requestedDurationSeconds), "duration")
        }
        let expectedRounds = requestedRounds ?? arms.first?.configuredRounds ?? 0
        try require(expectedRounds > 0 && expectedRounds <= 1_000_000, "armRounds")
        if let requestedDurationSeconds {
            try require(expectedRounds >= max(1, requestedDurationSeconds / 120),
                "durationEligible")
            guard let continuity else {
                throw ReliabilityValidationFailure.invalidReport("durationContinuity")
            }
            let dates = ISO8601DateFormatter()
            guard let start = dates.date(from: continuity.startedAtUTC),
                  let end = dates.date(from: continuity.endedAtUTC) else {
                throw ReliabilityValidationFailure.invalidReport("durationContinuity")
            }
            try require(continuity.startProcessID > 0 &&
                continuity.endProcessID == continuity.startProcessID &&
                continuity.restartCount == 0 &&
                continuity.monotonicSeconds.isFinite &&
                continuity.monotonicSeconds >= Double(requestedDurationSeconds) &&
                end >= start,
                "durationContinuity")
        } else {
            try require(continuity == nil, "roundsContinuity")
        }
        try require(arms.count == ReliabilityArmID.allCases.count, "armCount")
        try require(Set(arms.map(\.id)).count == arms.count &&
            Set(arms.map(\.id)) == Set(ReliabilityArmID.allCases), "armIdentity")
        let (eligibleTotal, totalOverflow) = expectedRounds.multipliedReportingOverflow(by: arms.count)
        try require(!totalOverflow, "eligibleTotalOverflow")
        for arm in arms {
            let prefix = "arm.\(arm.id.rawValue)."
            try require(arm.configuredRounds == expectedRounds && arm.eligible == expectedRounds,
                prefix + "eligible")
            try require(arm.deliberatelyBlocked >= 0 && arm.confirmed == arm.eligible &&
                arm.definiteRejection == 0 && arm.definitelyUnsent == 0 &&
                arm.expired == 0 && arm.uncertain == 0, prefix + "terminal")
            let expectedSends = switch arm.id {
            case .stableBotRepeated, .stableBotDistinct, .aliasMigration, .hotPartition: 2
            case .continuation: 3
            default: 1
            }
            try require(arm.sendsPerEligible == expectedSends,
                prefix + "sendPolicy")
            let (totalSends, overflow) = arm.confirmed.multipliedReportingOverflow(by: arm.sendsPerEligible)
            try require(!overflow && arm.peerSends == totalSends, prefix + "peerSends")
            try require(arm.duplicateEffects == 0 && arm.earlySends == 0 &&
                arm.expiredSends == 0, prefix + "wireSafety")
            try require(arm.firstSuccessOrdinal == 1 &&
                arm.lastSuccessOrdinal == arm.eligible && arm.firstMissOrdinal == nil,
                prefix + "progressOrdinals")
            try require(arm.progressSequenceEnd > arm.progressSequenceStart &&
                arm.progressSequenceEnd - arm.progressSequenceStart >= UInt64(arm.eligible),
                prefix + "progressSequence")
            try require(arm.generationStart > 0 && arm.generationEnd == arm.generationStart,
                prefix + "generation")
            let metadataCap = arm.id == .hotPartition
                ? ReliabilityPolicy.hotPartitionMetadata : ReliabilityPolicy.maximumMetadata
            try require(arm.maximumQueue == ReliabilityPolicy.maximumQueue &&
                arm.peakQueue >= 0 && arm.peakQueue <= arm.maximumQueue &&
                arm.maximumMetadata == metadataCap &&
                arm.peakMetadata >= 0 && arm.peakMetadata <= arm.maximumMetadata,
                prefix + "caps")
            var dayTotal = 0
            for count in arm.dailyConfirmed {
                try require(count >= 0, prefix + "dailyProgress")
                let (next, overflow) = dayTotal.addingReportingOverflow(count)
                try require(!overflow, prefix + "dailyOverflow")
                dayTotal = next
            }
            try require(arm.dailyConfirmed.count == 7 && dayTotal == arm.confirmed &&
                (arm.eligible < 7 || arm.dailyConfirmed.allSatisfy { $0 > 0 }) &&
                (requestedDurationSeconds ?? 0 < 604_800 ||
                    arm.dailyConfirmed.allSatisfy { $0 > 0 }),
                prefix + "dailyProgress")
            let expectedClasses: Set<ReliabilityLatencyClass> = switch arm.id {
            case .stableBotRepeated, .stableBotDistinct, .aliasMigration, .hotPartition:
                [.initial, .botRest]
            case .continuation: [.initial, .originalEdit, .followup]
            default: [.initial]
            }
            try require(arm.latencyByClass.count == expectedClasses.count &&
                Set(arm.latencyByClass.map(\.kind)) == expectedClasses,
                prefix + "latencyClasses")
            for latency in arm.latencyByClass {
                do { try latency.distribution.validate() }
                catch { throw ReliabilityValidationFailure.invalidReport(prefix + "histogram") }
                let histogram = latency.distribution
                try require(histogram.configuration.lowerBoundNanoseconds == 0 &&
                    histogram.configuration.upperBoundNanoseconds == ReliabilityPolicy.maximumLatencyNanoseconds &&
                    histogram.configuration.bucketWidthNanoseconds == ReliabilityPolicy.latencyBucketNanoseconds &&
                    histogram.observedCount == UInt64(arm.confirmed) &&
                    histogram.droppedCount == 0 && !histogram.counterOverflow &&
                    histogram.underflowCount == 0 && histogram.overflowCount == 0,
                    prefix + "latencyPopulation")
                for percentile: UInt32 in [50, 95] {
                    guard case .interval = histogram.quantile(percentile) else {
                        throw ReliabilityValidationFailure.invalidReport(prefix + "latencyQuantile")
                    }
                }
                if arm.confirmed >= 10_000 {
                    guard case .interval = histogram.quantile(99) else {
                        throw ReliabilityValidationFailure.invalidReport(prefix + "latencyP99")
                    }
                } else {
                    // A seven-day two-minute cadence has only 5,040 observations per class.
                    // Its p99 remains unavailable; later adoption needs a separate matched population.
                    try require(histogram.quantile(99) == .unavailable(.insufficientTailData),
                        prefix + "latencyP99Scope")
                }
            }
            try require(arm.postUnblockProbeSucceeded && arm.finalShardSucceeded,
                prefix + "recovery")
            try require(arm.ownersAfterStop == 0, prefix + "ownerResidue")
        }
        try require(weeks.count == 2 && Set(weeks.map(\.learnedHeaders)).count == 2, "weekPair")
        for week in weeks {
            try require(week.eligibleCommands == 5_040 && week.confirmedCommands == 5_040 &&
                week.scheduledHeartbeats == 20_160 && week.heartbeatACKs == 20_160 &&
                week.dailyConfirmed == Array(repeating: 720, count: 7) &&
                week.finalGeneration == 1 && week.ownersAfterStop == 0,
                week.learnedHeaders ? "week.learned" : "week.headerFree")
        }
        try require(faults.count == ReliabilityFaultID.allCases.count &&
            Set(faults.map(\.id)).count == faults.count &&
            Set(faults.map(\.id)) == Set(ReliabilityFaultID.allCases), "faultIdentity")
        for fault in faults {
            let policy = fault.id.expected
            var terminalTotal = 0
            for count in [fault.terminalConfirmed, fault.terminalRejected,
                fault.terminalUnsent, fault.terminalExpired, fault.terminalUncertain] {
                try require(count >= 0, "faultTerminal")
                let (next, overflow) = terminalTotal.addingReportingOverflow(count)
                try require(!overflow, "faultTerminalOverflow")
                terminalTotal = next
            }
            try require(fault.expected == 1 && fault.observed == fault.expected &&
                fault.deliberatelyBlocked == policy.blocked &&
                fault.logicalReceipts == policy.blocked + policy.eligible &&
                fault.eligibleReceipts == policy.eligible &&
                terminalTotal == fault.eligibleReceipts &&
                fault.terminalConfirmed == policy.confirmed &&
                fault.terminalRejected == policy.rejected &&
                fault.terminalUnsent == 0 && fault.terminalExpired == 0 &&
                fault.terminalUncertain == policy.uncertain &&
                fault.peerSends == policy.peerSends && fault.firstEligibleProbeSucceeded &&
                fault.duplicateEffects == 0 && fault.earlySends == 0 &&
                fault.expiredSends == 0, "fault.\(fault.id)")
        }
        try require((2...121).contains(checkpoints.count), "checkpointCount")
        try require(checkpoints.first?.phase == .start && checkpoints.last?.phase == .final &&
            checkpoints.first?.completedEligibleOperations == 0 &&
            checkpoints.first?.wallSeconds == 0, "checkpointStart")
        try require(checkpoints.last?.completedEligibleOperations == eligibleTotal &&
            (checkpoints.last?.wallSeconds ?? 0) > 0 &&
            checkpoints.last?.activeOwners == 0, "checkpointEnd")
        if let requestedDurationSeconds {
            try require((checkpoints.last?.wallSeconds ?? 0) >= Double(requestedDurationSeconds),
                "wallDuration")
        }
        if expectedRounds >= 8 {
            try require(checkpoints.count >= 9 && checkpoints.contains { $0.phase == .steady } &&
                checkpoints.contains { $0.phase == .quiescence } &&
                checkpoints.contains { $0.phase == .recovery }, "periodicCheckpoints")
            guard let quiet = checkpoints.first(where: { $0.phase == .quiescence }),
                  let recovery = checkpoints.first(where: { $0.phase == .recovery }) else {
                throw ReliabilityValidationFailure.invalidReport("checkpointPhases")
            }
            try require(recovery.wallSeconds > quiet.wallSeconds, "quiescenceDuration")
        }
        for (index, checkpoint) in checkpoints.enumerated() {
            try require(checkpoint.completedEligibleOperations >= 0 &&
                checkpoint.completedEligibleOperations <= eligibleTotal &&
                checkpoint.wallSeconds.isFinite && checkpoint.wallSeconds >= 0 &&
                checkpoint.peakRSSBytes > 0 && checkpoint.activeOwners >= 0 &&
                checkpoint.queued >= 0 && checkpoint.metadataRows >= 0 &&
                (checkpoint.liveRSSBytes.map { $0 > 0 && $0 <= checkpoint.peakRSSBytes } ?? true) &&
                (checkpoint.descriptors.map { $0 >= 0 } ?? true) &&
                (checkpoint.threads.map { $0 >= 0 } ?? true) &&
                (checkpoint.oldestQueueAgeMilliseconds.map { $0.isFinite && $0 >= 0 } ?? true),
                "checkpoint.\(index)")
            if index > 0 {
                let prior = checkpoints[index - 1]
                try require(checkpoint.completedEligibleOperations >= prior.completedEligibleOperations &&
                    checkpoint.wallSeconds >= prior.wallSeconds &&
                    checkpoint.peakRSSBytes >= prior.peakRSSBytes &&
                    checkpoint.phase.rank >= prior.phase.rank,
                    "checkpointOrder")
                if expectedRounds >= 8 {
                    let maximumGap = eligibleTotal / 8 + (eligibleTotal % 8 == 0 ? 0 : 1)
                    try require(checkpoint.completedEligibleOperations -
                        prior.completedEligibleOperations <= maximumGap,
                        "checkpointInterval")
                }
            }
        }
        if expectedRounds >= 8 {
            guard let warm = checkpoints.last(where: { $0.phase == .steady }),
                  let quietIndex = checkpoints.firstIndex(where: { $0.phase == .quiescence }) else {
                throw ReliabilityValidationFailure.invalidReport("plateauPhases")
            }
            let quiet = checkpoints[quietIndex]
            let later = Array(checkpoints[quietIndex...])
            /// Classifies an actually sampled metric against the last steady and first quiet samples.
            /// Missing data stays unavailable; observed growth over 10% requires investigation.
            func classify(_ steady: UInt64?, _ quiescence: UInt64?,
                          _ postQuiescence: [UInt64?]) -> ReliabilityPlateauStatus {
                guard let steady, let quiescence,
                      postQuiescence.allSatisfy({ $0 != nil }) else { return .unavailable }
                let (warmLimit, warmOverflow) = steady.addingReportingOverflow(steady / 10)
                let (quietLimit, quietOverflow) = quiescence.addingReportingOverflow(quiescence / 10)
                guard !warmOverflow, !quietOverflow,
                      quiescence <= warmLimit,
                      postQuiescence.allSatisfy({ $0.map { $0 <= quietLimit } ?? false }) else {
                    return .growthOverTenPercent
                }
                return .withinPolicy
            }
            let measured = ReliabilityPlateauEvidence(
                rss: classify(warm.liveRSSBytes, quiet.liveRSSBytes,
                    later.map(\.liveRSSBytes)),
                descriptors: classify(warm.descriptors.map(UInt64.init),
                    quiet.descriptors.map(UInt64.init), later.map { $0.descriptors.map(UInt64.init) }),
                threads: classify(warm.threads.map(UInt64.init),
                    quiet.threads.map(UInt64.init), later.map { $0.threads.map(UInt64.init) }))
            try require(resourcePlateau.rss == measured.rss &&
                resourcePlateau.descriptors == measured.descriptors &&
                resourcePlateau.threads == measured.threads, "plateauClassification")
            try require(resourcePlateau.rss == .withinPolicy &&
                resourcePlateau.descriptors != .growthOverTenPercent &&
                resourcePlateau.threads != .growthOverTenPercent, "resourcePlateau")
        }
        try require(finalOwners == 0, "finalOwners")
        func isHex(_ value: String, count: Int) -> Bool {
            value.utf8.count == count && value.utf8.allSatisfy {
                (48...57).contains($0) || (97...102).contains($0)
            }
        }
        let compilerParts = identity.compiler.split(separator: "\n", maxSplits: 1)
        try require(isHex(identity.sourceCommit, count: 40) &&
            isHex(identity.sourceTree, count: 40) &&
            isHex(identity.lockSHA256, count: 64) &&
            isHex(identity.executableSHA256, count: 64) &&
            compilerParts.count == 2 && compilerParts[0].hasPrefix("/") &&
            !compilerParts[1].isEmpty && !identity.operatingSystem.isEmpty, "identity")
    }

    /// Atomically writes one structurally valid bounded report, or no file when nil.
    /// Complete success must qualify even with no path; failed/cancelled terminal
    /// reports remain retainable without claiming a passing workload.
    /// - Parameter path: Optional caller-owned destination; a blank or very long path fails closed.
    /// - Throws: Validation, path, serialization or atomic filesystem errors.
    func write(to path: String?) throws {
        try validateStructure()
        if status == .complete { try validate() }
        guard let path else { return }
        guard !path.isEmpty, path.utf8.count <= 1_024 else {
            throw ReliabilityValidationFailure.invalidReport("reportPath")
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var bytes = try encoder.encode(self)
        bytes.append(10)
        guard bytes.count <= 1_048_576 else {
            throw ReliabilityValidationFailure.invalidReport("reportBytes")
        }
        try bytes.write(to: URL(fileURLWithPath: path), options: .atomic)
    }
}
