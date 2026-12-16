// File: Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/LocalPeerShutdownTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Foundation
import Testing
@testable import DiscordKitLoadTests

/// Confirms task-owned Python peer cleanup without an unbounded Foundation process wait.
@Suite("Local peer shutdown", .timeLimit(.minutes(1)))
struct LocalPeerShutdownTests {
    /// A cooperative loopback peer publishes physical counters and repeated stop consumes no second receipt.
    @Test func cooperativePeerReportsJoinedCleanup() throws {
        let peer = try LocalPeer.start(payloadBytes: 16)
        let receipt = try #require(peer.stop())
        #expect(receipt.activeConnections == 0)
        #expect(peer.stop() == nil)
    }

    /// An already-exited child is observed without a new signal and missing metrics cannot qualify.
    @Test func alreadyExitedChildWithoutMetricsIsRejected() throws {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-c", "print('ready', flush=True)"]
        process.standardOutput = pipe
        try process.run()
        #expect(pipe.fileHandleForReading.availableData == Data("ready\n".utf8))
        let clock = ContinuousClock(), deadline = clock.now.advanced(by: .seconds(2))
        while process.isRunning && clock.now < deadline {
            _ = RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 0.005))
        }
        #expect(!process.isRunning)
        let peer = LocalPeer(process: process, output: pipe.fileHandleForReading,
                             url: try #require(URL(string: "http://127.0.0.1:1/payload")))
        #expect(peer.stop() == nil)
        #expect(LocalPeer.terminateAndJoin(process))
    }

    /// A TERM-resistant direct child is force-stopped within the finite bound and cannot qualify cleanup.
    @Test func termResistantChildIsStoppedButRejected() throws {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", "-c", """
            import signal
            import time
            signal.signal(signal.SIGTERM, signal.SIG_IGN)
            print('ready', flush=True)
            while True:
                time.sleep(0.1)
            """]
        process.standardOutput = pipe
        try process.run()
        defer { if process.isRunning { _ = LocalPeer.terminateAndJoin(process) } }
        #expect(pipe.fileHandleForReading.availableData == Data("ready\n".utf8))
        #expect(!LocalPeer.terminateAndJoin(process))
        #expect(!process.isRunning)
    }
}
