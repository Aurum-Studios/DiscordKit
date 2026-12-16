// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/LoadRunnerTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

@testable import DiscordKitLoadTests
import DiscordBenchmarkSupport
import DiscordNIOTransport
import DiscordTransport
import Foundation
import Testing

/// Pure statistics, versioned profile limits and bounded scripted-workload ownership.
@Suite("Transport load harness")
struct LoadRunnerTests {
    /// All logical populations use bounded cohorts and explicitly identify served users.
    @Test func versionedProfiles() throws {
        for population in [100, 10_000, 1_000_000] {
            let value = try WorkloadProfile.load(name: "accounts-\(population)",
                                                 directory: LoadPaths.packageDirectory.appendingPathComponent("Profiles"))
            #expect(value.logicalAccounts == population)
            #expect(value.accountMeaning == "servedEndUsers")
            #expect(value.activeLogicalAccounts == (population == 100 ? 100 : 1_000))
            #expect(value.activeCohort <= 32)
            #expect(value.maximumConnections == value.activeCohort)
            #expect(value.requests <= 100_000)
            #expect(value.maximumQueuedBytes == 0)
            #expect(value.assignment(for: population + 1).account == 1)
            #expect(value.assignment(for: -1).worker == 0)
            #expect(value.assignment(for: 5).worker == 5 % value.simulatedWorkers)
        }
        for name in ["../accounts-100", "", "accounts/100", "ACCOUNTS-100"] {
            #expect(throws: LoadFailure.invalidArguments) {
                try WorkloadProfile.load(name: name, directory: LoadPaths.packageDirectory)
            }
        }
    }

    /// Rejects invalid numeric and semantic profile dimensions before runtime work.
    @Test func profileValidationFailures() throws {
        for (key, value) in [
            ("version", 2 as Any), ("logicalAccounts", 0), ("activeCohort", 257),
            ("maximumConnections", 0), ("maximumConnections", 9), ("payloadBytes", -1),
            ("requests", 0), ("activeFraction", 0), ("accountMeaning", "botCredentials"),
            ("maximumQueuedCount", 1), ("maximumLatencySamples", 100_001),
            ("requestMix", "POST:100%"), ("burstMultiplier", 11),
            ("maximumPeakRSSBytes", 0), ("maximumEndHeapBytes", 0), ("targetP99Milliseconds", -1), ("subscriberPolicy", "abandonBody"),
        ] {
            let value = try fixture(overrides: [key: value])
            #expect(throws: LoadFailure.invalidProfile) { try value.validate() }
        }
    }

    /// CLI flags are unambiguous and future scenarios are rejected explicitly.
    @Test func options() throws {
        #expect(try LoadOptions(arguments: []).profileName == "accounts-100")
        let options = try LoadOptions(arguments: ["--profile", "accounts-10000", "--scenario", "transport", "--burst"])
        #expect(options.profileName == "accounts-10000")
        #expect(options.burst)
        let diagnostic = try LoadOptions(arguments: ["--portable", "--without-deadline", "--settle-seconds", "12"])
        #expect(diagnostic.portable)
        #expect(diagnostic.withoutDeadline)
        #expect(diagnostic.settleSeconds == 12)
        for arguments in [["--settle-seconds"], ["--settle-seconds", "31"], ["--settle-seconds", "-1"], ["--profile"], ["--unknown"], ["--burst", "--burst"], ["--profile", ""]] {
            #expect(throws: LoadFailure.invalidArguments) { try LoadOptions(arguments: arguments) }
        }
        #expect(try LoadOptions(arguments: ["--scenario", "http"]).scenario == "http")
        #expect(try LoadOptions(arguments: ["--scenario", "gateway"]).scenario == "gateway")
        for scenario in ["cache", "soak"] {
            #expect(try LoadOptions(arguments: ["--scenario", scenario]).scenario == scenario)
        }
        #expect(throws: LoadFailure.unsupportedScenario) { try LoadOptions(arguments: ["--scenario", "unknown"]) }
    }

    /// Reliability admits one finite work mode and a bounded optional report path without changing soak limits.
    /// - Throws: Unexpected valid option rejection or an unhandled parser failure.
    @Test func reliabilityOptionsAreExclusiveAndBounded() throws {
        for rounds in [1, 40_961, 1_000_000] {
            let value = try LoadOptions(arguments: ["--scenario", "reliability", "--rounds", String(rounds)])
            #expect(value.scenario == "reliability" && value.rounds == rounds)
            #expect(value.durationSeconds == nil && value.reportPath == nil)
        }
        for seconds in [1, 604_800] {
            let value = try LoadOptions(arguments: ["--scenario", "reliability",
                "--duration-seconds", String(seconds)])
            #expect(value.durationSeconds == seconds && value.rounds == nil)
        }
        let report = try LoadOptions(arguments: ["--scenario", "reliability", "--rounds", "40961",
            "--report-path", "reports/reliability.json"])
        #expect(report.reportPath == "reports/reliability.json")
        let maximumUTF8 = String(repeating: "é", count: 512)
        #expect(try LoadOptions(arguments: ["--scenario", "reliability", "--rounds", "1",
            "--report-path", maximumUTF8]).reportPath == maximumUTF8)

        let rejected: [[String]] = [
            ["--scenario", "reliability"],
            ["--scenario", "reliability", "--rounds", "0"],
            ["--scenario", "reliability", "--rounds", "1000001"],
            ["--scenario", "reliability", "--rounds", "not-a-count"],
            ["--scenario", "reliability", "--duration-seconds", "0"],
            ["--scenario", "reliability", "--duration-seconds", "604801"],
            ["--scenario", "reliability", "--rounds", "1", "--duration-seconds", "1"],
            ["--scenario", "reliability", "--rounds", "1", "--profile", "accounts-100"],
            ["--scenario", "reliability", "--rounds", "1", "--burst"],
            ["--scenario", "reliability", "--rounds", "1", "--portable"],
            ["--scenario", "reliability", "--rounds", "1", "--without-deadline"],
            ["--scenario", "reliability", "--rounds", "1", "--settle-seconds", "0"],
            ["--scenario", "reliability", "--rounds", "1", "--report-path"],
            ["--scenario", "reliability", "--rounds", "1", "--report-path", ""],
            ["--scenario", "reliability", "--rounds", "1", "--report-path", " \t "],
            ["--scenario", "reliability", "--rounds", "1", "--report-path", "reports/\ninvalid"],
            ["--scenario", "reliability", "--rounds", "1", "--report-path", String(repeating: "é", count: 513)],
            ["--scenario", "reliability", "--rounds", "1", "--report-path", "one",
                "--report-path", "two"],
            ["--scenario", "soak", "--duration-seconds", "3601"],
            ["--scenario", "cache", "--duration-seconds", "1"],
            ["--scenario", "transport", "--report-path", "report.json"],
        ]
        for arguments in rejected {
            #expect(throws: LoadFailure.invalidArguments) { try LoadOptions(arguments: arguments) }
        }
        #expect(try LoadOptions(arguments: ["--scenario", "soak", "--duration-seconds", "3600"]).durationSeconds == 3600)
        #expect(try LoadOptions(arguments: ["--scenario", "cache", "--rounds", "1000000"]).rounds == 1_000_000)
    }

    /// A complete report uses the same bounded sorted stdout record only after owner validation and write.
    /// - Throws: Unexpected synthetic encoding or terminal-output failure.
    @Test func completeReliabilityOutputWaitsForValidation() throws {
        let report = TerminalOutputFixture(status: .complete, marker: "complete")
        var order: [String] = []
        var emitted: Data?
        try ReliabilityOutput.emit(report, status: report.status, path: nil,
            validateStructure: { order.append("structure") },
            persist: { selected in
                #expect(selected == nil)
                order.append("qualified-and-written")
            }, output: { data in
                order.append("stdout")
                emitted = data
            })
        #expect(order == ["structure", "qualified-and-written", "stdout"])
        let data = try #require(emitted)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.hasSuffix("\n") && data.count <= 1_048_576)
        #expect(!text.dropLast().contains("\n"))
        let marker = try #require(text.range(of: "\"marker\"")?.lowerBound)
        let status = try #require(text.range(of: "\"status\"")?.lowerBound)
        #expect(marker < status)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: String])
        #expect(object["status"] == "complete" && object["marker"] == "complete")
    }

    /// Failed and cancelled terminal reports retain bounded JSON before their typed nonzero exit.
    /// - Parameter status: Real terminal category other than complete.
    /// - Throws: Unexpected synthetic encoding or missing terminal failure.
    @Test(arguments: [ReliabilityStatus.failed, .cancelled])
    func partialReliabilityOutputPrecedesNonzero(status: ReliabilityStatus) throws {
        let report = TerminalOutputFixture(status: status, marker: "partial")
        let expected: ReliabilityOutputFailure = switch status {
        case .failed: .failedReport
        case .cancelled: .cancelledReport
        case .complete: .oversizedReport
        }
        let destinations: [String?] = [nil, "reports/partial.json"]
        for destination in destinations {
            var order: [String] = []
            var emitted: Data?
            #expect(throws: expected) {
                try ReliabilityOutput.emit(report, status: report.status, path: destination,
                    validateStructure: { order.append("structure") },
                    persist: { selected in
                        #expect(selected == destination)
                        order.append("retained")
                    }, output: { data in
                        order.append("stdout")
                        emitted = data
                    })
            }
            #expect(order == ["structure", "retained", "stdout"])
            let data = try #require(emitted)
            let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: String])
            #expect(object["status"] == status.rawValue && object["marker"] == "partial")
        }
    }

    /// Invalid structure, failed complete qualification and oversized JSON produce no stdout or file write.
    /// - Throws: Unexpected synthetic encoding or missing fail-closed rejection.
    @Test func reliabilityOutputRejectsBeforeAnyUnqualifiedOutput() throws {
        let report = TerminalOutputFixture(status: .complete, marker: "control")
        var order: [String] = []
        #expect(throws: OutputFixtureFailure.invalid) {
            try ReliabilityOutput.emit(report, status: report.status, path: nil,
                validateStructure: { order.append("structure"); throw OutputFixtureFailure.invalid },
                persist: { _ in order.append("persist") }, output: { _ in order.append("stdout") })
        }
        #expect(order == ["structure"])
        order.removeAll()
        #expect(throws: OutputFixtureFailure.invalid) {
            try ReliabilityOutput.emit(report, status: report.status, path: nil,
                validateStructure: { order.append("structure") },
                persist: { selected in
                    #expect(selected == nil)
                    order.append("complete-qualification")
                    throw OutputFixtureFailure.invalid
                }, output: { _ in order.append("stdout") })
        }
        #expect(order == ["structure", "complete-qualification"])
        order.removeAll()
        let oversized = TerminalOutputFixture(status: .complete, marker: String(repeating: "x", count: 1_048_576))
        #expect(throws: ReliabilityOutputFailure.oversizedReport) {
            try ReliabilityOutput.emit(oversized, status: oversized.status, path: "reports/too-large.json",
                validateStructure: { order.append("structure") },
                persist: { _ in order.append("persist") }, output: { _ in order.append("stdout") })
        }
        #expect(order == ["structure"])
    }

    /// Quantiles use nearest rank and filter nonfinite/negative values without inventing samples.
    @Test func latencyStatistics() {
        #expect(LatencySummary.summarize([]).p99Milliseconds == nil)
        let one = LatencySummary.summarize([3, -.infinity, .nan, -1])
        #expect(one.sampleCount == 1)
        #expect(one.p50Milliseconds == 3)
        let many = LatencySummary.summarize(Array((1...100).reversed()).map(Double.init))
        #expect(many.p50Milliseconds == 50)
        #expect(many.p95Milliseconds == 95)
        #expect(many.p99Milliseconds == 99)
        let durations = LatencySummary.summarizeDurations([.seconds(-1), .zero, .microseconds(500), .milliseconds(1), .seconds(2)])
        #expect(durations.sampleCount == 4)
        #expect(durations.p50Milliseconds == 0.5)
        #expect(durations.p95Milliseconds == 2_000)
        #expect(durations.p99Milliseconds == 2_000)
        #expect(LatencySummary.summarizeDurations([]).p99Milliseconds == nil)
    }

    /// A million-account dimension retains only two tasks and three successful latency samples.
    @Test func boundedCohortAndBodyCleanup() async throws {
        let profile = try fixture(overrides: ["logicalAccounts": 1_000_000, "requests": 20,
                                             "maximumLatencySamples": 3])
        let transport = ScriptedLoadTransport(mode: .success, payloadBytes: profile.payloadBytes)
        let statistics = try RunStatistics(workloads: [.transport])
        let value = try await LoadRunner().run(profile: profile, transport: transport,
                                               url: URL(string: "http://127.0.0.1:8080/payload")!, offeredConcurrency: 2, statistics: statistics)
        #expect(value.logicalAccounts == 1_000_000)
        #expect(value.offeredRequests == 20)
        #expect(value.admittedSuccesses == 20)
        #expect(value.capacityRefusals == 0)
        #expect(value.failedRequests == 0)
        #expect(value.receivedBytes == 20 * profile.payloadBytes)
        #expect(value.maximumHarnessTasks == 2)
        #expect(value.latency.sampleCount == 3)
        #expect(statistics.metrics().count == 1)
        #expect(statistics.metrics().first?.distribution.observedCount == 20)
        #expect(await transport.liveBodyCount() == 0)
        #expect(await transport.maximumLiveBodies() <= 2)
    }

    /// Capacity, peer faults, malformed/oversized bodies and cancellation remain distinct.
    @Test func failuresAndCleanup() async throws {
        let profile = try fixture(overrides: ["requests": 4])
        for mode in ScriptedLoadTransport.Mode.allCases where mode != .success {
            let transport = ScriptedLoadTransport(mode: mode, payloadBytes: profile.payloadBytes)
            let statistics = try RunStatistics(workloads: [.transport])
            let value = try await LoadRunner().run(profile: profile, transport: transport,
                                                   url: URL(string: "http://127.0.0.1:8080/")!, offeredConcurrency: 2, statistics: statistics)
            #expect(value.offeredRequests == 4)
            #expect(value.admittedSuccesses == 0)
            #expect(statistics.metrics().first?.distribution.observedCount == 4)
            #expect(statistics.metrics().first?.outcome != .success)
            if mode == .capacity { #expect(value.capacityRefusals == 4) }
            else if mode == .cancelled { #expect(value.cancelledRequests == 4) }
            else { #expect(value.failedRequests == 4) }
            #expect(await transport.liveBodyCount() == 0)
        }
    }

    /// Remote/credential-bearing destinations and excessive cohorts fail before any exchange.
    @Test func validationAndPreCancellation() async throws {
        let profile = try fixture(overrides: ["requests": 20])
        let transport = ScriptedLoadTransport(mode: .success, payloadBytes: profile.payloadBytes)
        for text in ["https://127.0.0.1:8080/", "http://example.com/", "http://secret@127.0.0.1/"] {
            await #expect(throws: LoadFailure.invalidArguments) {
                try await LoadRunner().run(profile: profile, transport: transport,
                                           url: URL(string: text)!, offeredConcurrency: 1)
            }
        }
        for concurrency in [0, 81] {
            await #expect(throws: LoadFailure.invalidArguments) {
                try await LoadRunner().run(profile: profile, transport: transport,
                                           url: URL(string: "http://127.0.0.1/")!, offeredConcurrency: concurrency)
            }
        }
        for deadline in [Duration.zero, .seconds(-1), .seconds(61)] {
            await #expect(throws: LoadFailure.invalidArguments) {
                try await LoadRunner().run(profile: profile, transport: transport,
                    url: URL(string: "http://127.0.0.1/")!, offeredConcurrency: 1, requestDeadline: deadline)
            }
        }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await LoadRunner().run(profile: profile, transport: transport,
                                               url: URL(string: "http://127.0.0.1/")!, offeredConcurrency: 1)
        }
        let value = try await task.value
        #expect(value.offeredRequests == 0)
        #expect(value.maximumHarnessTasks == 0)
        #expect(await transport.callCount() == 0)
    }

    /// Portable diagnostics exercise the same bounded bodies with and without clock races.
    @Test func portableDeadlineDiagnostics() async throws {
        let profile = try fixture(overrides: ["requests": 8])
        for deadline in [Duration.seconds(10), nil] {
            let value = try await LoadRunner().run(profile: profile,
                transport: PortableLoadTransport(payloadBytes: profile.payloadBytes),
                url: URL(string: "http://127.0.0.1/")!, offeredConcurrency: 2, requestDeadline: deadline)
            #expect(value.admittedSuccesses == 8)
            #expect(value.receivedBytes == 8 * profile.payloadBytes)
            #expect(value.failedRequests == 0)
        }
    }

    /// Cancellation during suspended work cancels and awaits the entire bounded cohort.
    @Test func cancellationDuringWork() async throws {
        let profile = try fixture(overrides: ["requests": 20])
        let signal = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let transport = SuspendedLoadTransport(entered: signal.continuation)
        let task = Task {
            try await LoadRunner().run(profile: profile, transport: transport,
                                       url: URL(string: "http://127.0.0.1/")!, offeredConcurrency: 2)
        }
        var iterator = signal.stream.makeAsyncIterator()
        _ = await iterator.next()
        task.cancel()
        let value = try await task.value
        signal.continuation.finish()
        #expect(value.offeredRequests == 2)
        #expect(value.cancelledRequests == 2)
        #expect(value.admittedSuccesses == 0)
        #expect(await transport.suspendedCount() == 0)
    }

    /// Samples process CPU/memory with nonnegative gauges and no fabricated cross-host data.
    @Test func processMeasurements() {
        let sample = ProcessSample.capture()
        #expect(sample.cpuSeconds >= 0)
        #expect(sample.peakRSSBytes > 0)
        #if canImport(Darwin)
        #expect(sample.residentBytes != nil)
        #expect(sample.liveAllocationBlocks != nil)
        #expect(sample.liveAllocationBytes != nil)
        #endif
    }

    /// Loads the small checked-in JSON and changes selected values for negative cases.
    /// - Parameter overrides: JSON-compatible fields to replace, empty by default.
    /// - Returns: Decoded profile without validation, allowing invalid-value assertions.
    /// - Throws: File, JSON serialization or decoding errors.
    private func fixture(overrides: [String: Any] = [:]) throws -> WorkloadProfile {
        let data = try Data(contentsOf: LoadPaths.packageDirectory.appendingPathComponent("Profiles/accounts-100.json"))
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for (key, value) in overrides { object[key] = value }
        return try JSONDecoder().decode(WorkloadProfile.self, from: JSONSerialization.data(withJSONObject: object))
    }
}

/// Small encoded terminal fixture for the CLI output boundary without a live reliability run.
private struct TerminalOutputFixture: Encodable {
    /// Report terminal category encoded into sorted JSON.
    let status: ReliabilityStatus
    /// Finite marker or deliberate oversize body for output-limit controls.
    let marker: String
}

/// Test-only failure proving that no-path validation can stop all output.
private enum OutputFixtureFailure: Error, Equatable {
    /// Structural or complete-qualification source rejected the fixture.
    case invalid
}

/// A scripted adapter records response-body ownership without any real socket or sleep.
private actor ScriptedLoadTransport: HTTPTransport {
    enum Mode: CaseIterable, Sendable { case success, capacity, failure, malformed, oversized, badStatus, nilBody, cancelled }
    private let mode: Mode
    private let payloadBytes: Int
    private var calls = 0
    private var live = 0
    private var maximumLive = 0

    /// Stores one categorical response mode without starting work.
    /// - Parameters:
    ///   - mode: Response/failure injected for every exchange.
    ///   - payloadBytes: Expected normal response size in bytes.
    init(mode: Mode, payloadBytes: Int) { self.mode = mode; self.payloadBytes = payloadBytes }

    /// Produces one owned bounded body or the requested safe adapter failure.
    /// - Parameters:
    ///   - request: Ignored caller request metadata; no secrets are recorded.
    ///   - context: Cancellation/deadline checked before any ownership mutation.
    /// - Returns: Scripted response including intentionally malformed cases.
    /// - Throws: Injected capacity/cancellation/peer errors or body construction failures.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws -> HTTPResponse
    where C.Duration == Duration {
        try context.check()
        calls += 1
        switch mode {
        case .capacity: throw NIOAdapterFailure.capacityExceeded
        case .failure: throw LoadFailure.unexpectedResponse
        case .cancelled: throw CancellationError()
        case .nilBody: return HTTPResponse(status: 200)
        default: break
        }
        live += 1
        maximumLive = max(maximumLive, live)
        let source = TestLoadBody(bytes: payloadBytes + (mode == .oversized ? 1 : 0), malformed: mode == .malformed)
        let body = try BodyStream(maximumChunkBytes: payloadBytes + 1,
                                  next: { await source.next() }, close: { await self.releaseBody() })
        return HTTPResponse(status: mode == .badStatus ? 500 : 200, body: body)
    }

    /// Returns the number of response bodies still owned by workload operations.
    /// - Returns: Nonnegative body count, expected zero after every run.
    func liveBodyCount() -> Int { live }

    /// Reports peak retained response bodies to verify the structured cohort bound.
    /// - Returns: Maximum simultaneous body ownership observed by this script.
    func maximumLiveBodies() -> Int { maximumLive }

    /// Reports executed requests so validation failures can prove absence of I/O.
    /// - Returns: Number of `execute` calls passing initial context checks.
    func callCount() -> Int { calls }

    /// Releases exactly one response-body source through `BodyStream` cleanup.
    private func releaseBody() { live -= 1 }
}

/// A one-chunk body source; malformed data verifies content validation, not just length.
private actor TestLoadBody {
    private var pending: Data?

    /// Creates one exact body chunk without any upstream tasks or network resources.
    /// - Parameters:
    ///   - bytes: Nonnegative response chunk size.
    ///   - malformed: Emit a nonmatching byte when true; default payload is ASCII x.
    init(bytes: Int, malformed: Bool) { pending = Data(repeating: malformed ? 121 : 120, count: bytes) }

    /// Pulls the body once, then returns terminal EOF on every later call.
    /// - Returns: Stored chunk or nil after its first consumption.
    func next() -> Data? { defer { pending = nil }; return pending }
}

/// An adapter that suspends in a cancellation-aware stream until the workload is cancelled.
private actor SuspendedLoadTransport: HTTPTransport {
    private let entered: AsyncStream<Void>.Continuation
    private var suspended = 0

    /// Stores the test's entry notification without starting any child task.
    /// - Parameter entered: Bounded signal opened when an exchange is suspended.
    init(entered: AsyncStream<Void>.Continuation) { self.entered = entered }

    /// Suspends one request without timers and releases its waiter on cancellation.
    /// - Parameters:
    ///   - request: Ignored request metadata; no payload or credentials are retained.
    ///   - context: Cancellation checked before entering the suspended operation.
    /// - Returns: Never succeeds; only the cancellation path is exercised.
    /// - Throws: Cancellation after stream termination, or a safe fallback error.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws -> HTTPResponse
    where C.Duration == Duration {
        try context.check()
        let channel = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        suspended += 1
        defer { suspended -= 1; channel.continuation.finish() }
        entered.yield(())
        var iterator = channel.stream.makeAsyncIterator()
        _ = await iterator.next()
        try Task.checkCancellation()
        throw LoadFailure.unexpectedResponse
    }

    /// Reports suspended owned operations after structured cancellation completes.
    /// - Returns: Zero after the load runner has awaited its task group.
    func suspendedCount() -> Int { suspended }
}
