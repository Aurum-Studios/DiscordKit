// File: Tests/DiscordActivitiesTests/ActivityClientExtraTests.swift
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
@testable import DiscordActivities

/// Observes virtual-clock deadline admission with explicit continuation barriers rather than elapsed sleeps.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class ActivitySleepBarrier: Sendable {
    private struct State {
        var count = 0
        var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    }
    private let state = Mutex(State())

    /// Returns the synchronized number of deadlines ever registered, including cancelled historical deadlines.
    var count: Int { state.withLock { $0.count } }

    /// Records registration and resumes every reached count threshold outside the lock.
    func signal() {
        let ready = state.withLock { state in
            state.count += 1
            let count = state.count
            let ready = state.waiters.filter { $0.0 <= count }
            state.waiters.removeAll { $0.0 <= count }
            return ready
        }
        for waiter in ready { waiter.1.resume() }
    }

    /// Waits for a threshold, handling both registration-before-wait and wait-before-registration races.
    /// - Parameter threshold: Absolute positive registration count expected from explicit operation admission.
    func wait(until threshold: Int) async {
        await withCheckedContinuation { continuation in
            let immediate = state.withLock { state in
                if state.count >= threshold { return true }
                state.waiters.append((threshold, continuation))
                return false
            }
            if immediate { continuation.resume() }
        }
    }
}

/// Counts command admissions even when cancellation returns the pending count to one.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class ActivityAdmissionSequence: Sendable {
    private let count = Mutex(0)
    /// Opens after the second command reserves both pending and queue state.
    let second = TestBarrier(maximumWaiters: 1)

    /// Opens only after the second command has reserved pending and queued ownership.
    func signal() {
        let reached = count.withLock { value in value += 1; return value >= 2 }
        if reached { second.open() }
    }
}

/// Observes existing command-admission diagnostics without exposing host payloads or identities.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct ActivityAdmissionHandler: LogHandler {
    let sequence: ActivityAdmissionSequence?
    let sharedSubscription: TestBarrier?
    var logLevel: Logger.Level = .trace
    var metadata: Logger.Metadata = [:]
    var metadataProvider: Logger.MetadataProvider?

    /// Shares admission and duplicate-subscription gates with this synthetic logger.
    /// - Parameters:
    ///   - sequence: Optional second command-admission signal.
    ///   - sharedSubscription: Optional duplicate token-admission signal.
    init(sequence: ActivityAdmissionSequence? = nil, sharedSubscription: TestBarrier? = nil) {
        self.sequence = sequence
        self.sharedSubscription = sharedSubscription
    }

    /// Reads and stores value-semantic metadata for this synthetic logger.
    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        /// Reads a metadata value without creating a missing key.
        get { metadata[key] }
        /// Replaces or removes only the requested metadata key.
        set { metadata[key] = newValue }
    }

    /// Signals only after the runtime records actual bounded command admission.
    /// - Parameter event: Redacted structured diagnostic entry.
    func log(event: LogEvent) {
        if event.metadata?["dk.event"] == "activities.command.admitted" { sequence?.signal() }
        if event.metadata?["dk.event"] == "activities.subscription.shared" { sharedSubscription?.open() }
    }
}

/// Additional deterministic coverage for cancellation sharing, migration fallback and bounded API admission.
@Suite("Activity additional lifecycle coverage")
struct ActivityClientExtraTests {
    /// The session watchdog closes a held command before its longer caller deadline expires.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func writerDeadlineClosesHeldPhysicalWrite() async throws {
        let sleeps = ActivitySleepBarrier()
        let clock = ManualClock(onSleepScheduled: { sleeps.signal() })
        let peer = ActivityPeer()
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(),
            transport: peer, clock: clock, maximumWriteDuration: .seconds(3))
        try await client.start(timeout: .seconds(20))
        _ = await peer.nextSent()
        let baseline = sleeps.count
        await peer.holdWrites()
        let request = Task { try await client.execute(ActivityClientTests.request(), timeout: .seconds(20)) }
        _ = await peer.nextSent()
        await sleeps.wait(until: baseline + 2)
        #expect(await peer.heldWriteBytes > 0)
        try clock.advance(by: .seconds(3))
        await #expect(throws: ActivityFailure.closed) { try await request.value }
        await client.close()
        let held = await peer.heldWriteBytes
        let completed = await peer.completedWrites
        let entered = await peer.enteredWrites
        let closes = await peer.closes
        #expect(held == 0 && completed == 1 && entered == 2 && closes == 1)
        let after = await client.snapshot()
        #expect(after.pending == 0 && after.pendingBytes == 0 && clock.pendingSleepCount == 0)
    }

    /// The initial handshake is a control write and shares the finite writer budget.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func blockedHandshakeWriteClosesStartup() async throws {
        let sleeps = ActivitySleepBarrier()
        let clock = ManualClock(onSleepScheduled: { sleeps.signal() })
        let peer = ActivityPeer()
        await peer.holdWrites()
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(),
            transport: peer, clock: clock, maximumWriteDuration: .seconds(3))
        let startup = Task { try await client.start(timeout: .seconds(20)) }
        _ = await peer.nextSent()
        await sleeps.wait(until: 2)
        try clock.advance(by: .seconds(3))
        await #expect(throws: ActivityFailure.closed) { try await startup.value }
        await client.close()
        #expect(await peer.closes == 1)
        #expect(await peer.heldWriteBytes == 0 && clock.pendingSleepCount == 0)
    }

    /// A timed-out command may finish physically before its session deadline and permit the next command.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func physicalProgressAfterCallerTimeoutPermitsNextCommand() async throws {
        let sleeps = ActivitySleepBarrier()
        let clock = ManualClock(onSleepScheduled: { sleeps.signal() })
        let peer = ActivityPeer()
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(),
            transport: peer, clock: clock, maximumWriteDuration: .seconds(10))
        try await client.start()
        _ = await peer.nextSent()
        let baseline = sleeps.count
        await peer.holdWrites()
        let first = Task { try await client.execute(ActivityClientTests.request(), timeout: .seconds(2)) }
        let firstFrame = await peer.nextSent()
        await sleeps.wait(until: baseline + 2)
        try clock.advance(by: .seconds(3))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await first.value }
        await peer.releaseWrites()
        try await peer.reply(firstFrame, value: .string("late"))
        let second = Task { try await client.execute(ActivityClientTests.request(), timeout: .seconds(10)) }
        let secondFrame = await peer.nextSent()
        try await peer.reply(secondFrame, value: .string("current"))
        #expect(try await second.value == .string("current"))
        await client.close()
        let entered = await peer.enteredWrites
        // The fourth send is the bounded normal CLOSE notice, after the handshake and two commands.
        #expect(entered == 4 && clock.pendingSleepCount == 0)
    }

    /// A timed-out caller releases its waiter while one physical write stays held until close.
    /// A second admitted command stays queued, and neither write is replayed during cleanup.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func callerTimeoutDoesNotReplayOwnedWrite() async throws {
        let sequence = ActivityAdmissionSequence()
        try await DiscordLog.$loggerFactory.withValue({ label in
            Logger(label: label, factory: { _ in ActivityAdmissionHandler(sequence: sequence) })
        }) {
            let clock = ManualClock()
            let peer = ActivityPeer()
            let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(),
                                            transport: peer, clock: clock)
            try await client.start()
            _ = await peer.nextSent()
            await peer.holdWrites()
            let first = Task { try await client.execute(ActivityClientTests.request(), timeout: .seconds(2)) }
            _ = await peer.nextSent()
            #expect(await peer.heldWriteBytes > 0)
            try clock.advance(by: .seconds(3))
            await #expect(throws: TransportFailure.deadlineExceeded) { try await first.value }
            let second = Task { try await client.execute(ActivityClientTests.request(), timeout: .seconds(20)) }
            try await sequence.second.wait()
            let pending = await client.snapshot()
            #expect(pending.pending == 1 && pending.pendingBytes > 0)
            let heldBytes = await peer.heldWriteBytes
            let entered = await peer.enteredWrites
            #expect(heldBytes > 0 && entered == 2)
            #expect(clock.now.offset >= .seconds(3))
            await client.close()
            await #expect(throws: ActivityFailure.closed) { try await second.value }
            let remainingBytes = await peer.heldWriteBytes
            let completed = await peer.completedWrites
            let closes = await peer.closes
            #expect(remainingBytes == 0 && completed == 1 && closes == 1)
            let after = await client.snapshot()
            #expect(after.pending == 0 && after.pendingBytes == 0 && clock.pendingSleepCount == 0)
        }
    }

    /// Validates shared in-flight admission before cancelling one duplicate, proving the other retains ownership.
    /// Clock-registration barriers prove both local deadline owners and the upstream command are admitted.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func duplicatePendingSubscriptionCancellationIsIndependent() async throws {
        let shared = TestBarrier(maximumWaiters: 1)
        try await DiscordLog.$loggerFactory.withValue({ label in
            Logger(label: label, factory: { _ in ActivityAdmissionHandler(sharedSubscription: shared) })
        }) {
            let barrier = ActivitySleepBarrier()
            let clock = ManualClock(onSleepScheduled: { barrier.signal() })
            let peer = ActivityPeer()
            let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(), transport: peer, clock: clock)
            try await client.start()
            _ = await peer.nextSent()
            let baseline = barrier.count
            let first = Task { try await client.subscribe(.init(rawValue: "SPEAKING_START"), arguments: ["channel_id": .string("1")]) }
            let subscriptionFrame = await peer.nextSent()
            await barrier.wait(until: baseline + 2)
            let second = Task { try await client.subscribe(.init(rawValue: "SPEAKING_START"), arguments: ["channel_id": .string("1")]) }
            try await shared.wait()
            #expect(await client.snapshot().subscriptions == 2)
            first.cancel()
            await #expect(throws: CancellationError.self) { try await first.value }
            #expect(await client.snapshot().subscriptions == 1)
            try await peer.reply(subscriptionFrame)
            let remaining = try await second.value
            #expect(await client.snapshot().subscriptions == 1)
            let release = Task { try await client.unsubscribe(remaining) }
            let removal = await peer.nextSent()
            #expect(try Self.fields(removal)["cmd"] == .string("UNSUBSCRIBE"))
            try await peer.reply(removal)
            try await release.value
            #expect(await client.snapshot().subscriptions == 0)
            await client.close()
            #expect(clock.pendingSleepCount == 0)
        }
    }

    /// A subscription acknowledgement for another event fails closed and rejects the original waiter.
    @Test func mismatchedSubscriptionAcknowledgementCloses() async throws {
        let peer = ActivityPeer()
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(), transport: peer, clock: ContinuousClock())
        try await client.start()
        _ = await peer.nextSent()
        let subscription = Task { try await client.subscribe(.init(rawValue: "SPEAKING_START"), arguments: ["channel_id": .string("1")]) }
        let frame = await peer.nextSent()
        try await peer.reply(frame, value: .object(["evt": .string("SPEAKING_STOP")]))
        await #expect(throws: ActivityFailure.commandMismatch) { try await subscription.value }
        await client.close()
        #expect(await peer.closes == 1)
        #expect(await client.snapshot().subscriptions == 0)
    }

    /// INVALID_PAYLOAD on orientation grid locking retries once without only the migration field and a fresh nonce.
    /// A second INVALID_PAYLOAD terminates that command; it never loops or retries unrelated failures.
    @Test func orientationInvalidPayloadFallbackHappensOnce() async throws {
        let peer = ActivityPeer()
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(), transport: peer, clock: ContinuousClock())
        try await client.start()
        _ = await peer.nextSent()
        let operation = Task { try await client.execute(Self.orientationRequest()) }
        let initial = await peer.nextSent()
        let initialFields = try Self.fields(initial)
        try await peer.reply(initial, value: Self.error(4000), event: "ERROR")
        let fallback = await peer.nextSent()
        let fallbackFields = try Self.fields(fallback)
        #expect(initialFields["nonce"] != fallbackFields["nonce"])
        #expect(initialFields["cmd"] == fallbackFields["cmd"])
        guard case .object(var expected) = initialFields["args"] else { Issue.record("Missing orientation args"); await client.close(); return }
        expected.removeValue(forKey: "grid_lock_state")
        #expect(fallbackFields["args"] == .object(expected))
        try await peer.reply(fallback, value: Self.error(4000), event: "ERROR")
        await #expect(throws: ActivityCommandFailure(code: 4000)) { try await operation.value }
        let marker = Task { try await client.execute(ActivityClientTests.request()) }
        let markerFrame = await peer.nextSent()
        #expect(try Self.fields(markerFrame)["cmd"] == .string("GET_CHANNEL"))
        try await peer.reply(markerFrame, value: .string("marker"))
        #expect(try await marker.value == .string("marker"))
        await client.close()
    }

    /// Orientation failures other than INVALID_PAYLOAD are surfaced once, preserving mutation retry boundaries.
    @Test func orientationOtherErrorDoesNotRetry() async throws {
        let peer = ActivityPeer()
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(), transport: peer, clock: ContinuousClock())
        try await client.start()
        _ = await peer.nextSent()
        let operation = Task { try await client.execute(Self.orientationRequest()) }
        let initial = await peer.nextSent()
        try await peer.reply(initial, value: Self.error(4006), event: "ERROR")
        await #expect(throws: ActivityCommandFailure(code: 4006)) { try await operation.value }
        let marker = Task { try await client.execute(ActivityClientTests.request()) }
        let markerFrame = await peer.nextSent()
        #expect(try Self.fields(markerFrame)["cmd"] == .string("GET_CHANNEL"))
        try await peer.reply(markerFrame, value: .null)
        #expect(try await marker.value == .null)
        await client.close()
    }

    /// Uncorrelated host ERROR becomes an ordered event and cannot consume an ordinary command's nonce.
    @Test func generalHostErrorIsQueued() async throws {
        let peer = ActivityPeer()
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(), transport: peer, clock: ContinuousClock())
        try await client.start()
        _ = await peer.nextSent()
        _ = await client.drainEvents()
        let marker = Task { try await client.execute(ActivityClientTests.request()) }
        let frame = await peer.nextSent()
        await peer.push(#"[1,{"cmd":"GET_CHANNEL","evt":"ERROR","nonce":null,"data":{"code":4006,"message":"private host detail"}}]"#)
        try await peer.reply(frame, value: .string("after-error"))
        #expect(try await marker.value == .string("after-error"))
        let events = await client.drainEvents()
        #expect(events.count == 1)
        #expect(events.first?.name.rawValue == "ERROR")
        #expect(events.first?.data == Self.error(4006, message: "private host detail"))
        #expect(String(reflecting: try #require(events.first)) == "ActivityClientEvent(redacted)")
        await client.close()
    }

    /// Invalid operation budgets/names fail before sending, and the token cap includes duplicate owners.
    @Test func operationValidationAndSubscriptionTokenLimit() async throws {
        let peer = ActivityPeer()
        let limits = try ActivityClientLimits(maximumSubscriptions: 1)
        for duration in [Duration.zero, .seconds(-1), .seconds(86_401)] {
            #expect(throws: ActivityFailure.invalidConfiguration) {
                try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(),
                    transport: peer, clock: ContinuousClock(), maximumWriteDuration: duration)
            }
        }
        _ = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(),
            transport: peer, clock: ContinuousClock(), maximumWriteDuration: .seconds(86_400))
        let client = try ActivityClient(applicationID: .init(rawValue: 1), host: ActivityClientTests.host(), transport: peer, clock: ContinuousClock(), limits: limits)
        await #expect(throws: ActivityFailure.invalidConfiguration) { try await client.start(timeout: .zero) }
        try await client.start()
        _ = await peer.nextSent()
        await #expect(throws: ActivityFailure.notReady) { try await client.start() }
        await #expect(throws: ActivityFailure.invalidConfiguration) { try await client.execute(ActivityClientTests.request(), timeout: .zero) }
        await #expect(throws: ActivityFailure.invalidConfiguration) { try await client.subscribe(.ready, timeout: .zero) }
        for event in ["", "bad\nname", String(repeating: "a", count: 257)] {
            await #expect(throws: ActivityFailure.invalidConfiguration) { try await client.subscribe(.init(rawValue: event)) }
        }
        let ready = try await client.subscribe(.ready)
        await #expect(throws: ActivityFailure.overloaded) { try await client.subscribe(.ready) }
        await #expect(throws: ActivityFailure.invalidConfiguration) { try await client.unsubscribe(ready, timeout: .zero) }
        #expect(await client.snapshot().subscriptions == 1)
        try await client.unsubscribe(ready)
        #expect(await client.snapshot().subscriptions == 0)
        await client.close()
    }

    /// Creates raw orientation arguments to isolate lifecycle compatibility behavior from catalog projections.
    /// - Returns: A SET_ORIENTATION_LOCK_STATE descriptor with the documented migration-only grid field.
    /// - Throws: Descriptor validation failure for the static protocol fixture.
    private static func orientationRequest() throws -> ActivityRequest<JSONValue> {
        try ActivityRequest(command: .setOrientationLockState, arguments: [
            "lock_state": .number(JSONNumber(rawValue: "1")),
            "picture_in_picture_lock_state": .number(JSONNumber(rawValue: "2")),
            "grid_lock_state": .number(JSONNumber(rawValue: "1")),
        ], decode: { $0 })
    }

    /// Constructs a schema-valid remote ERROR payload without exposing its text through public errors.
    /// - Parameters:
    ///   - code: Protocol error code, including INVALID_PAYLOAD 4000.
    ///   - message: Synthetic private host reason; defaults to a fixed string.
    /// - Returns: Complete code/message data for the peer's correlated or general ERROR frame.
    private static func error(_ code: Int, message: String = "Synthetic host error") -> JSONValue {
        .object(["code": .number(try! JSONNumber(rawValue: String(code))), "message": .string(message)])
    }

    /// Parses one observed outgoing tuple for command/nonce/argument assertions without mutating it.
    /// - Parameter data: Complete bytes already captured by the authenticated test peer.
    /// - Returns: The tuple's object payload.
    /// - Throws: Malformed fixture or a Swift Testing requirement failure.
    private static func fields(_ data: Data) throws -> [String: JSONValue] {
        guard case .array(let tuple) = try JSONValue.parse(data), tuple.count == 2,
              case .object(let fields) = tuple[1] else { throw ActivityFailure.invalidFrame }
        return fields
    }
}
