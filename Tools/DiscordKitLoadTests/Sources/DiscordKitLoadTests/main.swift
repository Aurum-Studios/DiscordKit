// File: Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/main.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordBenchmarkSupport
import DiscordLogging
import DiscordNIOTransport
import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Repository-relative package location; source checkout is required for local peers/profiles.
enum LoadPaths {
    static let packageDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
}

/// Validated finite CLI surface; unknown runtime scenarios fail explicitly.
struct LoadOptions: Equatable, Sendable {
    let profileName: String
    let scenario: String
    let burst: Bool
    let portable: Bool
    let withoutDeadline: Bool
    let settleSeconds: Int
    let rounds: Int?
    let durationSeconds: Int?
    /// Optional bounded atomic reliability report destination; other scenarios reject it.
    let reportPath: String?

    /// Parses workload and allocation diagnostics without starting runtime work.
    /// Profile defaults to accounts-100 and scenario to transport; HTTP and Gateway
    /// select separate offline policy scripts. `--burst` offers
    /// tenfold concurrency; `--portable` removes sockets; `--without-deadline`
    /// explicitly disables ten-second deadlines. `--settle-seconds` defaults to zero
    /// and accepts zero through thirty seconds solely for post-cleanup measurements.
    /// - Parameter arguments: Arguments after the executable name.
    /// - Throws: `invalidArguments` for unknown/missing/duplicate flags, or
    ///   `unsupportedScenario` for unknown scenarios. Cache/soak accepts exact
    ///   `--rounds` in 1...1,000,000; other scenarios reject that option. Soak alone
    ///   accepts `--duration-seconds` in 1...3,600; rounds then set minimum work.
    ///   Reliability requires exactly one `--rounds` in 1...1,000,000 or
    ///   `--duration-seconds` in 1...604,800, rejects profile/diagnostic overrides,
    ///   and alone accepts a nonempty `--report-path` of at most 1,024 UTF-8 bytes.
    init(arguments: [String]) throws {
        var profile = "accounts-100"
        var scenario = "transport"
        var isBurst = false
        var isPortable = false
        var disablesDeadline = false
        var settling = 0
        var rounds: Int?
        var duration: Int?
        var reportPath: String?
        var seen: Set<String> = []
        var index = 0
        while index < arguments.count {
            let flag = arguments[index]
            guard seen.insert(flag).inserted else { throw LoadFailure.invalidArguments }
            switch flag {
            case "--profile", "--scenario", "--settle-seconds", "--rounds", "--duration-seconds", "--report-path":
                guard index + 1 < arguments.count else { throw LoadFailure.invalidArguments }
                index += 1
                if flag == "--profile" { profile = arguments[index] }
                else if flag == "--scenario" { scenario = arguments[index] }
                else if flag == "--rounds" {
                    guard let count = Int(arguments[index]), (1...1_000_000).contains(count) else { throw LoadFailure.invalidArguments }
                    rounds = count
                }
                else if flag == "--duration-seconds" {
                    guard let seconds = Int(arguments[index]), (1...604_800).contains(seconds) else { throw LoadFailure.invalidArguments }
                    duration = seconds
                }
                else if flag == "--report-path" { reportPath = arguments[index] }
                else {
                    guard let value = Int(arguments[index]), (0...30).contains(value) else { throw LoadFailure.invalidArguments }
                    settling = value
                }
            case "--burst": isBurst = true
            case "--portable": isPortable = true
            case "--without-deadline": disablesDeadline = true
            default: throw LoadFailure.invalidArguments
            }
            index += 1
        }
        guard ["transport", "http", "gateway", "cache", "soak", "reliability"].contains(scenario) else {
            throw LoadFailure.unsupportedScenario
        }
        guard !profile.isEmpty else { throw LoadFailure.invalidArguments }
        guard rounds == nil || ["cache", "soak", "reliability"].contains(scenario) else {
            throw LoadFailure.invalidArguments
        }
        guard duration == nil || ["soak", "reliability"].contains(scenario) else {
            throw LoadFailure.invalidArguments
        }
        if scenario == "soak", let duration, duration > 3_600 { throw LoadFailure.invalidArguments }
        if let reportPath {
            guard scenario == "reliability", !reportPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  reportPath.utf8.count <= 1_024,
                  reportPath.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) else {
                throw LoadFailure.invalidArguments
            }
        }
        if scenario == "reliability" {
            guard (rounds != nil) != (duration != nil), !seen.contains("--profile"),
                  !seen.contains("--settle-seconds"), !isBurst, !isPortable, !disablesDeadline else {
                throw LoadFailure.invalidArguments
            }
        }
        profileName = profile
        self.scenario = scenario
        burst = isBurst
        portable = isPortable
        withoutDeadline = disablesDeadline
        settleSeconds = settling
        self.rounds = rounds
        durationSeconds = duration
        self.reportPath = reportPath
    }
}

/// An owned local Python peer; process metrics deliberately exclude peer overhead.
struct LocalPeer {
    let process: Process
    let output: FileHandle
    let url: URL

    /// Starts a loopback-only HTTP/1.1 peer and consumes its one-line bound-port handshake.
    ///
    /// Startup briefly blocks on the development subprocess pipe. It is outside the
    /// measured workload and never appears in library/runtime products. The source
    /// checkout and `python3` on PATH are required.
    /// - Parameter payloadBytes: Validated exact response bytes, zero through 1 MiB.
    /// - Returns: Running peer whose owner must call `stop` on every exit path.
    /// - Throws: Process launch errors or `peerStartup` for an invalid/absent handshake.
    static func start(payloadBytes: Int) throws -> Self {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", LoadPaths.packageDirectory.appendingPathComponent("scripts/local_peer.py").path,
                             "--payload-bytes", String(payloadBytes)]
        process.standardOutput = pipe
        try process.run()
        do {
            let data = pipe.fileHandleForReading.availableData
            guard let text = String(data: data, encoding: .utf8),
                  let port = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
                  (1...65_535).contains(port), let url = URL(string: "http://127.0.0.1:\(port)/payload")
            else { throw LoadFailure.peerStartup }
            return Self(process: process, output: pipe.fileHandleForReading, url: url)
        } catch {
            _ = terminateAndJoin(process)
            throw error
        }
    }

    /// Sends one peer shutdown signal and observes termination within a finite deadline.
    /// - Parameter process: Exact task-owned Python process already launched by this harness.
    /// - Returns: True only after Foundation observes a normal zero-status exit.
    /// A two-second monotonic bound exceeds the peer's one-second SIGTERM cleanup bound.
    /// A verified still-live direct child is force-stopped within one further second,
    /// returning false so forced cleanup never becomes a qualifying peer receipt.
    static func terminateAndJoin(_ process: Process) -> Bool {
        if process.isRunning { process.terminate() }
        let clock = ContinuousClock(), deadline = clock.now.advanced(by: .seconds(2))
        while process.isRunning && clock.now < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.005))
        }
        if process.isRunning {
            // Foundation owns reaping on both platforms. Never race its
            // manager with a second waitpid for this still-running Process.
            let identifier = process.processIdentifier
            let signalled = kill(identifier, SIGKILL) == 0
            let forcedDeadline = clock.now.advanced(by: .seconds(1))
            while signalled && process.isRunning && clock.now < forcedDeadline {
                _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.005))
            }
            if !signalled || process.isRunning {
                DiscordLog.makeLogger("load.peer").error("Owned peer cleanup not confirmed", metadata: [
                    "dk.event": "load.peer.cleanup_unconfirmed", "dk.pid": .stringConvertible(identifier)])
            }
            return false
        }
        return process.terminationReason == .exit && process.terminationStatus == 0
    }

    /// Terminates/reaps the peer and reads its final physical-socket counter snapshot.
    /// Call after client cleanup; a repeated stop performs no additional cleanup.
    /// - Returns: Peer aggregate counts, or nil after a missing, nonzero, timed-out or consumed receipt.
    func stop() -> PeerConnectionMetrics? {
        guard Self.terminateAndJoin(process) else { return nil }
        return try? JSONDecoder().decode(PeerConnectionMetrics.self, from: output.availableData)
    }
}

/// Actual peer-side TCP counts, independent of the client's sampled pool slots.
struct PeerConnectionMetrics: Codable, Sendable {
    let acceptedConnections: Int
    let activeConnections: Int
    let peakConnections: Int
}

/// Reviewable output includes post-shutdown ownership and explicit measurement limits.
struct LoadReport: Codable {
    let measurement: LoadMeasurement
    let afterShutdown: ProcessSample
    let settledAfterShutdown: ProcessSample?
    let settleSeconds: Int
    let peerConnections: PeerConnectionMetrics?
    let poolActiveAfterShutdown: Int
    let poolIdleAfterShutdown: Int
    let operatingSystem: String
    let processorCount: Int
    let notes: [String]
}

/// Closed CLI terminal categories without peer text or arbitrary report contents.
enum ReliabilityOutputFailure: Error, Equatable, Sendable, CustomStringConvertible {
    /// Compact, sorted JSON plus its final newline would exceed one MiB.
    case oversizedReport
    /// A bounded failed report was emitted before the process exits nonzero.
    case failedReport
    /// A bounded cancelled report was emitted before the process exits nonzero.
    case cancelledReport

    /// Safe fixed diagnostic for the process entrypoint after report emission.
    var description: String {
        switch self {
        case .oversizedReport: "reliability.reportTooLarge"
        case .failedReport: "reliability.failed"
        case .cancelledReport: "reliability.cancelled"
        }
    }
}

/// Serializes one terminal report before deciding its process exit status.
/// Validation and atomic persistence are supplied by the actual report owner;
/// this boundary adds the stdout size cap and never treats partial status as success.
enum ReliabilityOutput {
    /// Validates structure, bounds sorted JSON, persists, emits stdout, then classifies status.
    /// - Parameters:
    ///   - report: Bounded terminal report value from one admitted run.
    ///   - status: That report's exact terminal status.
    ///   - path: Optional caller-selected atomic report destination.
    ///   - validateStructure: Owner's fail-closed structural validation, including no-path runs.
    ///   - persist: Owner's atomic writer; complete reports must also qualify when path is nil.
    ///   - output: Synchronous stdout writer, invoked only after validation and persistence.
    /// - Throws: Original validation/encoding/I/O error or typed failed/cancelled terminal status.
    static func emit<Report: Encodable>(_ report: Report, status: ReliabilityStatus, path: String?,
        validateStructure: () throws -> Void, persist: (String?) throws -> Void,
        output: (Data) throws -> Void) throws {
        try validateStructure()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var data = try encoder.encode(report)
        guard data.count < 1_048_576 else { throw ReliabilityOutputFailure.oversizedReport }
        data.append(10)
        try persist(path)
        try output(data)
        switch status {
        case .complete: return
        case .failed: throw ReliabilityOutputFailure.failedReport
        case .cancelled: throw ReliabilityOutputFailure.cancelledReport
        }
    }
}

/// Owns the peer and adapter through successful, failed, and cancelled load execution.
enum LoadCommand {
    /// Runs one supported local scenario and writes a credential-free JSON report.
    /// - Parameter arguments: Command-line flags, defaulting to `CommandLine.arguments` tail.
    /// - Throws: Argument/profile/startup, transport setup, encoding, or stdout errors.
    ///   Runtime per-request failures are counted. Transport measurements never retry;
    ///   the HTTP scenario exercises its explicit finite rejected-request retry contract.
    static func run(arguments: [String]) async throws {
        if arguments.first == "cache-scaling-timing" {
            try await CacheScalingTimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        if arguments.first == "gateway-hub-timing" {
            try await EventHubTimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        if arguments.first == "integration-timing" {
            try await Phase10TimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        if arguments.first == "voice-timing" {
            try await Phase9TimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        if arguments.first == "service-timing" {
            try await Phase8TimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        if arguments.first == "cache-client-timing" {
            try await Phase7TimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        if arguments.first == "command-timing" {
            try await Phase6TimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        if arguments.first == "timing" {
            try await Phase5TimingCommand.run(arguments: Array(arguments.dropFirst()))
            return
        }
        let options = try LoadOptions(arguments: arguments)
        if options.scenario == "reliability" {
            let report = try await ReliabilityRunner().run(rounds: options.rounds,
                durationSeconds: options.durationSeconds)
            try ReliabilityOutput.emit(report, status: report.status, path: options.reportPath,
                validateStructure: { try report.validateStructure() },
                persist: { try report.write(to: $0) },
                output: { try FileHandle.standardOutput.write(contentsOf: $0) })
            return
        }
        let statistics = try RunStatistics.requested(workloads: [.transport, .httpPolicy])
        if options.scenario == "cache" || options.scenario == "soak" {
            guard !options.portable, !options.withoutDeadline, options.settleSeconds == 0 else { throw LoadFailure.invalidArguments }
            guard #available(macOS 15, *) else { throw LoadFailure.unsupportedHost }
            let report = try await CacheLoadRunner().run(profileName: options.profileName, burst: options.burst,
                rounds: options.rounds ?? (options.scenario == "soak" ? 512 : 8), scenario: options.scenario,
                durationSeconds: options.durationSeconds)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            var data = try encoder.encode(report); data.append(10)
            try statistics?.writeLegacySidecar(data, format: .loadUnversioned,
                identity: ReportIdentity(scenario: options.scenario, profile: options.profileName,
                    instrumentation: "aggregate", scheduler: "legacy-bounded-cohort"))
            try FileHandle.standardOutput.write(contentsOf: data)
            return
        }
        if options.scenario == "gateway" {
            guard !options.portable, !options.withoutDeadline, options.settleSeconds == 0 else { throw LoadFailure.invalidArguments }
            let report = try await GatewayLoadRunner().run(profileName: options.profileName, burst: options.burst)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            var data = try encoder.encode(report); data.append(10)
            try statistics?.writeLegacySidecar(data, format: .loadUnversioned,
                identity: ReportIdentity(scenario: options.scenario, profile: options.profileName,
                    instrumentation: "aggregate", scheduler: "legacy-bounded-cohort"))
            try FileHandle.standardOutput.write(contentsOf: data)
            return
        }
        if options.scenario == "http" {
            guard !options.portable, !options.withoutDeadline, options.settleSeconds == 0 else { throw LoadFailure.invalidArguments }
            let profile = try HTTPWorkloadProfile.load(name: options.profileName,
                directory: LoadPaths.packageDirectory.appendingPathComponent("HTTPProfiles"))
            let report = try await HTTPPolicyRunner().run(profile: profile, burst: options.burst, statistics: statistics)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            var data = try encoder.encode(report); data.append(10)
            try statistics?.writeLegacySidecar(data, format: .loadUnversioned,
                identity: ReportIdentity(scenario: options.scenario, profile: options.profileName,
                    instrumentation: "aggregate", scheduler: "legacy-bounded-cohort"))
            try FileHandle.standardOutput.write(contentsOf: data)
            return
        }
        let profile = try WorkloadProfile.load(name: options.profileName,
                                               directory: LoadPaths.packageDirectory.appendingPathComponent("Profiles"))
        if options.portable {
            let measurement = try await LoadRunner().run(
                profile: profile, transport: PortableLoadTransport(payloadBytes: profile.payloadBytes),
                url: URL(string: "http://127.0.0.1/")!,
                offeredConcurrency: profile.activeCohort * (options.burst ? profile.burstMultiplier : 1),
                requestDeadline: options.withoutDeadline ? nil : .seconds(10), statistics: statistics)
            try await emit(measurement: measurement, active: 0, idle: 0, peerConnections: nil,
                           settleSeconds: options.settleSeconds, statistics: statistics,
                     extraNotes: ["Portable allocation diagnostic: zero sockets; no capacity qualification."])
            return
        }
        let peer = try LocalPeer.start(payloadBytes: profile.payloadBytes)
        defer { _ = peer.stop() }
        let transport = try NIOHTTPTransport(configuration: NIOHTTPConfiguration(
            maximumConnections: profile.maximumConnections,
            maximumConnectionsPerOrigin: profile.maximumConnections,
            maximumRequestBytes: 0, maximumResponseBytes: profile.payloadBytes,
            maximumHeaderBytes: 4_096, chunkBytes: 1_024))
        do {
            let measurement = try await LoadRunner().run(
                profile: profile, transport: transport, url: peer.url,
                offeredConcurrency: profile.activeCohort * (options.burst ? profile.burstMultiplier : 1),
                requestDeadline: options.withoutDeadline ? nil : .seconds(10),
                poolSlots: {
                    let counts = await transport.connectionCounts()
                    return counts.active + counts.idle
                }, statistics: statistics)
            await transport.close()
            let counts = await transport.connectionCounts()
            guard let peerConnections = peer.stop() else { throw LoadFailure.peerCleanup }
            try await emit(measurement: measurement, active: counts.active, idle: counts.idle,
                           peerConnections: peerConnections, settleSeconds: options.settleSeconds, statistics: statistics,
                     extraNotes: options.withoutDeadline ? ["Explicit diagnostic: per-request deadlines disabled."] : [])
        } catch {
            await transport.close()
            throw error
        }
    }
    /// Encodes a completed measurement with post-cleanup gauges and safe scope notes.
    /// - Parameters:
    ///   - measurement: Completed bounded workload result.
    ///   - active: Adapter-owned active slots after shutdown, expected zero.
    ///   - idle: Adapter-owned idle slots after shutdown, expected zero.
    ///   - peerConnections: Actual local-peer TCP counts, nil for portable diagnostics.
    ///   - settleSeconds: Optional wall-time diagnostic wait, zero through thirty seconds.
    ///     Only performance probes wait; deterministic unit tests never rely on this delay.
    ///   - statistics: Optional whole-run histogram sidecar, written after adapter and peer shutdown.
    ///   - extraNotes: Explicit diagnostic qualifiers, empty for ordinary transport runs.
    /// - Throws: Cancellation during optional settling, JSON encoding or stdout write errors.
    private static func emit(measurement: LoadMeasurement, active: Int, idle: Int,
                             peerConnections: PeerConnectionMetrics?, settleSeconds: Int, statistics: RunStatistics?,
                             extraNotes: [String]) async throws {
        let immediate = ProcessSample.capture()
        var settled: ProcessSample?
        if settleSeconds > 0 {
            try await Task.sleep(for: .seconds(settleSeconds))
            settled = ProcessSample.capture()
        }
        let report = LoadReport(
            measurement: measurement, afterShutdown: immediate, settledAfterShutdown: settled, settleSeconds: settleSeconds,
            peerConnections: peerConnections, poolActiveAfterShutdown: active, poolIdleAfterShutdown: idle,
            operatingSystem: ProcessInfo.processInfo.operatingSystemVersionString,
            processorCount: ProcessInfo.processInfo.processorCount,
            notes: extraNotes + [
                "Logical accounts are served end users; one client process and a separate Python loopback peer for socket runs.",
                "Pool-slot peaks are sampled; configured cap and real successful socket exchanges are distinct.",
                "Live malloc block/byte gauges are not a cumulative allocation trace; CPU/RSS exclude the peer.",
                "This transport measurement excludes HTTP/Gateway policy scenarios and 30-minute soak qualification.",
            ])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var data = try encoder.encode(report)
        data.append(10)
        try statistics?.writeLegacySidecar(data, format: .loadUnversioned,
            identity: ReportIdentity(scenario: "transport", profile: measurement.profile,
                profileVersion: UInt32(measurement.profileVersion),
                inputSizes: ["requests": UInt64(measurement.offeredRequests),
                    "concurrency": UInt64(measurement.offeredConcurrency)],
                instrumentation: "aggregate", scheduler: "legacy-bounded-cohort"))
        try FileHandle.standardOutput.write(contentsOf: data)
    }
}

// Process entry owns diagnostic routing; reusable runners never bootstrap SwiftLog.
LoggingSystem.bootstrap { label in
    var handler = StreamLogHandler.standardError(label: label)
    // Long integration runs retain failure evidence in their report without unbounded info logs.
    if CommandLine.arguments.dropFirst().first == "integration-timing" { handler.logLevel = .critical }
    return handler
}

do {
    try await LoadCommand.run(arguments: Array(CommandLine.arguments.dropFirst()))
} catch {
    let reason = (error as? LoadFailure).map { String(describing: $0) }
        ?? (error as? ReliabilityOutputFailure)?.description ?? "localScenarioFailed"
    FileHandle.standardError.write(Data("Local load harness failed: \(reason)\n".utf8))
    exit(1)
}
