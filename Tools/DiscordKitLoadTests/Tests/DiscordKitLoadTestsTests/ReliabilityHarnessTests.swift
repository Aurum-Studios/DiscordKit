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
}
