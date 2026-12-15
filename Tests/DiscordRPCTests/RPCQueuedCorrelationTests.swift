// File: Tests/DiscordRPCTests/RPCQueuedCorrelationTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordLogging
import DiscordTransport
import DiscordTestSupport
import Foundation
import Synchronization
import Testing
@testable import DiscordRPC

/// Counts admissions across copied log handlers so a repeated pending count still has a distinct barrier.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class RPCAdmissionSequence: Sendable {
    private let count = Mutex(0)
    /// Second actual admission gate independent of the current pending count.
    let second = TestBarrier(maximumWaiters: 1)

    /// Opens after the second actual admission, including when the first caller has already timed out.
    func signal() {
        let reached = count.withLock { value in value += 1; return value >= 2 }
        if reached { second.open() }
    }
}

/// Signals exact queue admission synchronously from existing diagnostic events, without timing sleeps.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct RPCAdmissionHandler: LogHandler {
    let admissions: [TestBarrier]
    let sequence: RPCAdmissionSequence?
    var logLevel: Logger.Level = .trace
    var metadata: Logger.Metadata = [:]
    var metadataProvider: Logger.MetadataProvider?

    /// Shares bounded count and sequence barriers with every logger created by this fixture.
    /// - Parameters:
    ///   - admissions: Gates selected by the observed pending count.
    ///   - sequence: Optional repeated-admission gate for a cancelled first caller.
    init(admissions: [TestBarrier], sequence: RPCAdmissionSequence? = nil) {
        self.admissions = admissions
        self.sequence = sequence
    }

    /// Preserves native value-semantic metadata storage for the injected logger.
    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        /// Reads the finite metadata entry without altering admission gates.
        get { metadata[key] }
        /// Stores the logger's metadata entry using ordinary value semantics.
        set { metadata[key] = newValue }
    }

    /// Opens the matching finite gate only after pending correlation and queued ownership are installed.
    /// - Parameter event: Existing structured admission event; no peer data or nonce is retained.
    func log(event: LogEvent) {
        guard event.metadata?["dk.event"] == "rpc.request.admitted" else { return }
        sequence?.signal()
        guard
              let value = event.metadata?["dk.pending"]?.description, let count = Int(value),
              admissions.indices.contains(count - 1) else { return }
        admissions[count - 1].open()
    }
}

/// Held sends expose the distinction between pending correlation and still-queued frames.
@Suite("RPC queued correlation ownership", .timeLimit(.minutes(1)))
struct RPCQueuedCorrelationTests {
    /// One session timer closes a physically held request independently of its caller deadline.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func writerDeadlineClosesHeldPhysicalWrite() async throws {
        let armed = TestBarrier(maximumWaiters: 1)
        let clock = ManualClock(onSleepScheduled: { armed.open() })
        let peer = RPCPeer()
        let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
            connector: RPCPeerConnector([peer]), maximumWriteDuration: .seconds(3))
        try await rpc.connect(context: .init(clock: clock))
        await peer.holdWrites()
        let request = Task { try await rpc.request(.getGuilds(), context: .init(clock: clock)) }
        _ = await peer.nextSent()
        try await armed.wait()
        #expect(await peer.heldWriteBytes > 0 && clock.pendingSleepCount == 1)
        try clock.advance(by: .seconds(3))
        await #expect(throws: RPCFailure.connectionLost) { try await request.value }
        await rpc.close()
        let held = await peer.heldWriteBytes
        let completed = await peer.completedWrites
        let entered = await peer.enteredWrites
        let closes = await peer.closeCount
        #expect(held == 0 && completed == 0 && entered == 1 && closes == 1)
        let counts = await rpc.resourceCounts()
        #expect(counts.pending == 0 && counts.pendingBytes == 0 && clock.pendingSleepCount == 0)
    }

    /// Pong uses the same watchdog even without any request waiter to time the control write.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func blockedControlWriteClosesSession() async throws {
        let armed = TestBarrier(maximumWaiters: 1)
        let clock = ManualClock(onSleepScheduled: { armed.open() })
        let peer = RPCPeer()
        let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
            connector: RPCPeerConnector([peer]), maximumWriteDuration: .seconds(3))
        try await rpc.connect(context: .init(clock: clock))
        await peer.holdWrites()
        let event = Task { try await rpc.nextEvent(context: .init(clock: clock)) }
        await peer.push(.init(opcode: .ping, payload: Data([0, 255])))
        let frame = await peer.nextSent()
        #expect(frame.opcode == .pong && frame.payload == Data([0, 255]))
        try await armed.wait()
        try clock.advance(by: .seconds(3))
        await #expect(throws: RPCFailure.connectionLost) { try await event.value }
        await rpc.close()
        #expect(await peer.heldWriteBytes == 0 && clock.pendingSleepCount == 0)
    }

    /// An expired old writer is joined before explicit reconnect admits a fresh generation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func expiredWriterCannotCloseReconnectedGeneration() async throws {
        let armed = TestBarrier(maximumWaiters: 1)
        let clock = ManualClock(onSleepScheduled: { armed.open() })
        let firstPeer = RPCPeer(), secondPeer = RPCPeer()
        let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
            connector: RPCPeerConnector([firstPeer, secondPeer]), maximumWriteDuration: .seconds(3))
        try await rpc.connect(context: .init(clock: clock))
        await firstPeer.holdWrites()
        let first = Task { try await rpc.request(.getGuilds(), context: .init(clock: clock)) }
        _ = await firstPeer.nextSent()
        try await armed.wait()
        try clock.advance(by: .seconds(3))
        await #expect(throws: RPCFailure.connectionLost) { try await first.value }
        _ = try await rpc.reconnect(context: .init(clock: clock))
        let second = Task { try await rpc.request(.getVoiceSettings(), context: .init(clock: clock)) }
        let frame = await secondPeer.nextSent()
        try await secondPeer.reply(to: frame, data: .string("fresh"))
        #expect(try await second.value == .string("fresh"))
        try clock.advance(by: .seconds(4))
        let third = Task { try await rpc.request(.getGuilds(), context: .init(clock: clock)) }
        let next = await secondPeer.nextSent()
        try await secondPeer.reply(to: next, data: .string("still-open"))
        #expect(try await third.value == .string("still-open"))
        await rpc.close()
        #expect(await firstPeer.closeCount == 1)
        #expect(await secondPeer.closeCount == 1)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Caller expiry releases correlation but leaves a physical send held until explicit close.
    /// The second caller enters the queue without replaying the first mutation; close joins both.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func callerTimeoutDoesNotReplayOwnedWrite() async throws {
        let sequence = RPCAdmissionSequence()
        try await DiscordLog.$loggerFactory.withValue({ label in
            Logger(label: label, factory: { _ in RPCAdmissionHandler(admissions: [], sequence: sequence) })
        }) {
            let clock = ManualClock()
            let peer = RPCPeer()
            let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
                                    connector: RPCPeerConnector([peer]), maximumPendingRequests: 2)
            try await rpc.connect(context: .init(clock: clock))
            await peer.holdWrites()
            let first = Task {
                try await rpc.request(.getGuilds(), context: .init(clock: clock,
                    deadline: clock.now.advanced(by: .seconds(2))))
            }
            _ = await peer.nextSent()
            #expect(await peer.heldWriteBytes > 0)
            try clock.advance(by: .seconds(3))
            await #expect(throws: TransportFailure.deadlineExceeded) { try await first.value }
            let second = Task { try await rpc.request(.getVoiceSettings(), context: .init(clock: clock)) }
            try await sequence.second.wait()
            let pending = await rpc.resourceCounts()
            #expect(pending.pending == 1 && pending.pendingBytes > 0)
            let heldBytes = await peer.heldWriteBytes
            let entered = await peer.enteredWrites
            #expect(heldBytes > 0 && entered == 1)
            #expect(clock.now.offset >= .seconds(3))
            await rpc.close()
            await #expect(throws: RPCFailure.closed) { try await second.value }
            let remainingBytes = await peer.heldWriteBytes
            let completed = await peer.completedWrites
            let closes = await peer.closeCount
            #expect(remainingBytes == 0 && completed == 0 && closes == 1)
            let after = await rpc.resourceCounts()
            #expect(after.pending == 0 && after.pendingBytes == 0 && clock.pendingSleepCount == 0)
        }
    }

    /// A reply during a blocked send releases only that sent caller; queued cancellation preserves order.
    /// An old reply cannot resolve the remaining request after the writer resumes, and no cancelled bytes send.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func sentReplyAndQueuedCancellationRemainIndependent() async throws {
        let admissions = (0..<3).map { _ in TestBarrier(maximumWaiters: 1) }
        try await DiscordLog.$loggerFactory.withValue({ label in
            Logger(label: label, factory: { _ in RPCAdmissionHandler(admissions: admissions) })
        }) {
            let peer = RPCPeer()
            let context = TransportContext(clock: ContinuousClock())
            let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: ContinuousClock(),
                                    connector: RPCPeerConnector([peer]), maximumPendingRequests: 3)
            try await rpc.connect(context: context)
            await peer.holdWrites()
            let first = Task { try await rpc.request(.getGuilds(), context: context) }
            let firstFrame = await peer.nextSent()
            let cancelled = Task { try await rpc.request(.getGuilds(), context: context) }
            try await admissions[1].wait()
            let remaining = Task { try await rpc.request(.getVoiceSettings(), context: context) }
            try await admissions[2].wait()
            #expect(await rpc.resourceCounts().pending == 3)
            try await peer.reply(to: firstFrame, data: .string("first"))
            #expect(try await first.value == .string("first"))
            #expect(await rpc.resourceCounts().pending == 2)
            cancelled.cancel()
            await #expect(throws: CancellationError.self) { try await cancelled.value }
            #expect(await rpc.resourceCounts().pending == 1)
            await peer.releaseWrites()
            let remainingFrame = await peer.nextSent()
            guard case .object(let fields) = try JSONValue.parse(remainingFrame.payload) else {
                Issue.record("Missing final request envelope"); await rpc.close(); return
            }
            #expect(fields["cmd"] == .string("GET_VOICE_SETTINGS"))
            try await peer.reply(to: firstFrame, data: .string("late"))
            try await peer.reply(to: remainingFrame, data: .string("remaining"))
            #expect(try await remaining.value == .string("remaining"))
            let counts = await rpc.resourceCounts()
            #expect(counts.pending == 0 && counts.pendingBytes == 0)
            await rpc.close()
            #expect(await peer.closeCount == 1)
        }
    }
}
