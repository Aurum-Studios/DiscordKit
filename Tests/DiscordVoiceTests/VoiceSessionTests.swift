// File: Tests/DiscordVoiceTests/VoiceSessionTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordModels
import DiscordMedia
import DiscordTestSupport
import DiscordTransport
import DiscordVoiceCodecs
import DiscordVoiceCrypto
import Foundation
import Synchronization
import Testing
@testable import DiscordVoice

/// Creates a complete synthetic server JSON frame without using a real Discord session.
/// - Parameters:
///   - opcode: Documented server opcode.
///   - data: Exact bounded body.
///   - sequence: Optional fixed-width server sequence.
/// - Returns: A complete WebSocket message ready for the public parser.
/// - Throws: Bounded fixture serialization failures.
private func sessionServerFrame(_ opcode: UInt8, _ data: JSONValue, sequence: UInt16? = nil) throws -> WebSocketMessage {
    var object: [String: JSONValue] = ["op": voiceControlNumber(opcode), "d": data]
    if let sequence { object["seq"] = voiceControlNumber(sequence) }
    return .text(String(decoding: try JSONValue.object(object).serialized(), as: UTF8.self))
}

/// Bounded diagnostic gates for completed authorization and missed-ACK decisions.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class SessionControlEventProbe: Sendable {
    let decided = TestBarrier()
    private let authorizedCount = Mutex(0)
    private let authorizedGates = (0..<4).map { _ in TestBarrier() }
    private let ackCount = Mutex(0)
    private let ackGates = (0..<4).map { _ in TestBarrier() }
    private let historyReasons = Mutex([Bool]())

    /// Creates a SwiftLog value whose only effects are fixed control-decision gates.
    /// - Parameter label: Static subsystem label supplied by DiscordLog.
    /// - Returns: Trace-enabled logger with no retained payload or global bootstrap.
    func makeLogger(_ label: String) -> Logger {
        Logger(label: label, factory: { _ in SessionControlEventHandler(probe: self) })
    }

    /// Records one completed Voice authorization after its timer and Speaking join.
    func recordAuthorized() {
        let count = authorizedCount.withLock { value in value += 1; return value }
        if count <= authorizedGates.count { authorizedGates[count - 1].open() }
    }

    /// Waits for the specified completed authorization event on this one session.
    /// - Parameter count: One-based event count within the finite probe budget.
    /// - Throws: Invalid count or test cancellation before the event.
    func waitForAuthorized(_ count: Int) async throws {
        guard (1...authorizedGates.count).contains(count) else { throw VoiceControlFailure.invalidConfiguration }
        try await authorizedGates[count - 1].wait()
    }

    /// Records one nonce-validated ACK before the next virtual heartbeat deadline.
    func recordACK() {
        let count = ackCount.withLock { value in value += 1; return value }
        if count <= ackGates.count { ackGates[count - 1].open() }
    }

    /// Waits for a specific validated ACK rather than its socket read entry.
    /// - Parameter count: One-based ACK decision count in this attempt.
    /// - Throws: Invalid count or cancellation before validation.
    func waitForACK(_ count: Int) async throws {
        guard (1...ackGates.count).contains(count) else { throw VoiceControlFailure.invalidConfiguration }
        try await ackGates[count - 1].wait()
    }

    /// Reports the number of nonce-validated ACKs observed by the session reader.
    /// - Returns: Finite decision count for this one test session.
    func processedACKCount() -> Int { ackCount.withLock { $0 } }

    /// Records only whether a terminal receive-history diagnostic used the fixed safe reason.
    /// - Parameter correct: True when the event's reason matches the documented constant.
    func recordHistoryReason(correct: Bool) { historyReasons.withLock { $0.append(correct) } }

    /// Requires exactly one terminal receive-history event with its fixed safe reason.
    /// - Returns: False for a missing, repeated or wrong-reason diagnostic.
    func hasOneFixedHistoryReason() -> Bool { historyReasons.withLock { $0 == [true] } }
}

/// Test-local SwiftLog sink that opens only fixed session lifecycle gates.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct SessionControlEventHandler: LogHandler {
    let probe: SessionControlEventProbe
    var logLevel: Logger.Level = .trace
    var metadata: Logger.Metadata = [:]
    var metadataProvider: Logger.MetadataProvider?

    /// Preserves SwiftLog value semantics for any component metadata.
    /// - Parameter key: Static metadata name supplied by the logging client.
    /// - Returns: Current value, or nil when absent.
    subscript(metadataKey key: String) -> Logger.Metadata.Value? {
        /// Reads the metadata value currently held by this test handler.
        get { metadata[key] }
        /// Updates only this handler's value for the selected metadata key.
        set { metadata[key] = newValue }
    }

    /// Opens the precise decision gate without retaining a message or peer data.
    /// - Parameter event: SwiftLog event with fixed `dk.event` metadata.
    func log(event: LogEvent) {
        if event.metadata?["dk.event"] == .string("voice.heartbeat.missed") { probe.decided.open() }
        if event.metadata?["dk.event"] == .string("voice.media.authorized") { probe.recordAuthorized() }
        if event.metadata?["dk.event"] == .string("voice.heartbeat.ack") { probe.recordACK() }
        if event.metadata?["dk.event"] == .string("voice.media.receive.history_exhausted") {
            probe.recordHistoryReason(correct: event.metadata?["dk.reason"] == .string("receive_stream_history_exhausted"))
        }
    }
}

/// Records main-Gateway command effects for a real VoiceSession manager integration.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SessionManagerCommandProbe {
    private var commands: [VoiceManagerCommand] = []
    private var gates: [Int: TestBarrier] = [:]

    /// Records one injected command without invoking any provider.
    /// - Parameter command: Exact join or leave request emitted by the manager.
    func record(_ command: VoiceManagerCommand) {
        commands.append(command)
        gates.removeValue(forKey: commands.count)?.open()
    }

    /// Waits for the named command effect without polling scheduler turns.
    /// - Parameter count: One-based command count in this finite fixture.
    /// - Throws: Test cancellation before that command is emitted.
    func waitForCount(_ count: Int) async throws {
        if commands.count >= count { return }
        let gate = gates[count] ?? TestBarrier(); gates[count] = gate
        try await gate.wait()
    }

    /// Returns recorded commands without credentials or payloads.
    func recorded() -> [VoiceManagerCommand] { commands }
}

/// Lock-protected allocation evidence for a deferred, per-pipeline encoder factory.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class SessionEncoderFactoryState: Sendable {
    /// Number of independent codec owners requested after media configuration begins.
    let count = Mutex(0)
}

/// Cancellation-cooperative blocking peer with explicit read/send observation gates.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SessionTestSocket: WebSocketSessionConnection {
    private var incoming: [WebSocketMessage]
    private var outgoing: [VoiceGatewayFrame] = []
    private var waiter: CheckedContinuation<WebSocketMessage?, any Error>?
    private var reads = 0
    private var readGates: [Int: TestBarrier] = [:]
    private var sendGates: [UInt8: TestBarrier] = [:]
    private var heartbeatWrites = 0
    private var heartbeatWriteGates: [Int: TestBarrier] = [:]
    private var closed = false
    private var code: Int?
    private var closes = 0
    private var reconnectCloses = 0
    private var receiveFailure: TransportFailure?
    private var concurrentReads = 0
    /// Optional one-shot completion of the next admitted Media Sink Wants write.
    private var selectionWriteCompletion: (@Sendable () async throws -> Void)?
    /// Optional one-shot completion of the next Select Protocol write.
    private var protocolWriteCompletion: (@Sendable () async throws -> Void)?
    /// Optional one-shot completion of the next received heartbeat ACK.
    private var ackReadCompletion: (@Sendable () async -> Void)?
    /// Optional one-shot completion of the next admitted local Speaking write.
    private var speakingWriteCompletion: (@Sendable () async throws -> Void)?
    private var activeSpeakingWrites = 0
    private var maximumSpeakingWrites = 0
    private let acknowledge: Bool
    private let ackSequence: UInt16?
    private let cancellationCloseCode: Int?
    /// Optional barrier that holds reconnect teardown while sends can still reach this socket.
    private let reconnectCloseGate: TestBarrier?
    /// Optional cancellation-independent observation of peer-close classification.
    private let beforePeerCloseCode: (@Sendable () async -> Void)?

    /// Stores a finite server script without reading or creating background work.
    /// - Parameters:
    ///   - incoming: Initial complete messages in wire order.
    ///   - acknowledge: Whether to echo exact heartbeat nonces automatically.
    ///   - ackSequence: Optional fixed-width server sequence on synthetic heartbeat replies.
    ///   - cancellationCloseCode: Optional native-style local cleanup status exposed on read cancellation.
    ///   - reconnectCloseGate: Optional gate keeping the retired socket physically open during cleanup.
    ///   - beforePeerCloseCode: Optional gate before the numeric close status is returned.
    init(_ incoming: [WebSocketMessage], acknowledge: Bool = true, ackSequence: UInt16? = nil,
         cancellationCloseCode: Int? = nil, reconnectCloseGate: TestBarrier? = nil,
         beforePeerCloseCode: (@Sendable () async -> Void)? = nil) {
        self.incoming = incoming; self.acknowledge = acknowledge; self.ackSequence = ackSequence
        self.cancellationCloseCode = cancellationCloseCode
        self.reconnectCloseGate = reconnectCloseGate
        self.beforePeerCloseCode = beforePeerCloseCode
    }

    /// Records one bounded client frame and optionally queues a heartbeat ACK.
    /// - Parameters:
    ///   - message: Complete outgoing JSON/binary command.
    ///   - context: Caller clock/deadline checked before admission.
    /// - Throws: Cancellation, expiry, closure or invalid fixture frame errors.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws where C.Duration == Duration {
        try context.check()
        guard !closed else { throw TransportFailure.closed }
        let frame = try VoiceGatewayFrame(message, direction: .clientToServer)
        outgoing.append(frame); sendGates.removeValue(forKey: frame.opcode)?.open()
        if frame.opcode == 3 {
            heartbeatWrites += 1
            heartbeatWriteGates.removeValue(forKey: heartbeatWrites)?.open()
        }
        if frame.opcode == 5 {
            activeSpeakingWrites += 1
            maximumSpeakingWrites = max(maximumSpeakingWrites, activeSpeakingWrites)
            defer { activeSpeakingWrites -= 1 }
            if let speakingWriteCompletion {
                self.speakingWriteCompletion = nil
                try await speakingWriteCompletion()
            }
        }
        if frame.opcode == 15, let selectionWriteCompletion {
            self.selectionWriteCompletion = nil
            try await selectionWriteCompletion()
        }
        if frame.opcode == 1, let protocolWriteCompletion {
            self.protocolWriteCompletion = nil
            try await protocolWriteCompletion()
        }
        if acknowledge, frame.opcode == 3, case .json(.object(let body)) = frame.payload, let nonce = body["t"] {
            enqueue(try sessionServerFrame(6, .object(["t": nonce]), sequence: ackSequence))
        }
    }

    /// Runs one cancellation-cooperative pull under the exact injected deadline.
    /// - Parameter context: Caller clock/deadline for this read.
    /// - Returns: Scripted complete message, or nil after close.
    /// - Throws: Cancellation/deadline or concurrent-read errors.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage? where C.Duration == Duration {
        let message = try await context.run { try await self.read() }
        if let message, let frame = try? VoiceGatewayFrame(message), frame.opcode == 6,
           let ackReadCompletion {
            self.ackReadCompletion = nil
            await ackReadCompletion()
        }
        return message
    }

    /// Performs the single-consumer suspended portion of a test read.
    /// - Returns: Next complete message or nil after orderly close.
    /// - Throws: Cancellation or overlap; cancellation releases the retained continuation.
    private func read() async throws -> WebSocketMessage? {
        try Task.checkCancellation()
        reads += 1; readGates.removeValue(forKey: reads)?.open()
        if !incoming.isEmpty { return incoming.removeFirst() }
        if let receiveFailure { self.receiveFailure = nil; throw receiveFailure }
        if closed { return nil }
        guard waiter == nil else { concurrentReads += 1; throw TransportFailure.concurrentRead }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled { continuation.resume(throwing: CancellationError()); return }
                waiter = continuation
            }
        } onCancel: { Task { await self.cancelRead() } }
    }

    /// Cancels the pending read, optionally modeling an adapter that reports its local cleanup code.
    private func cancelRead() {
        if code == nil, let cancellationCloseCode { code = cancellationCloseCode }
        let waiter = waiter; self.waiter = nil; waiter?.resume(throwing: CancellationError())
    }

    /// Delivers one future complete server message without an unbounded producer task.
    /// - Parameter message: Synthetic message already bounded by the fixture.
    func enqueue(_ message: WebSocketMessage) {
        if let waiter { self.waiter = nil; waiter.resume(returning: message) }
        else { incoming.append(message) }
    }

    /// Simulates a peer close and wakes the currently pending read with EOF.
    /// - Parameter code: Numeric close evidence retained for the session's retry policy.
    func disconnect(code: Int) {
        self.code = code; closed = true
        let waiter = waiter; self.waiter = nil; waiter?.resume(returning: nil)
    }

    /// Fails the active or next read with explicit adapter validation/loss evidence.
    /// - Parameter error: Bounded sanitized transport error whose retry classification is tested.
    func failReceive(_ error: TransportFailure) {
        if let waiter { self.waiter = nil; waiter.resume(throwing: error) }
        else { receiveFailure = error }
    }

    /// Closes idempotently and wakes a pending read without a cancellation requirement.
    func close() async {
        if !closed { closes += 1 }; closed = true
        let waiter = waiter; self.waiter = nil; waiter?.resume(returning: nil)
    }

    /// Records resumable cleanup and optionally pauses before closing the write path.
    /// Cancelling a parked close still lets the physical cleanup finish.
    func closeForReconnect() async {
        reconnectCloses += 1
        if let reconnectCloseGate { try? await reconnectCloseGate.wait() }
        await close()
    }

    /// Reports only the numeric simulated peer close code.
    /// - Returns: Last configured close code, or nil for no peer close evidence.
    func peerCloseCode() async -> Int? {
        if let beforePeerCloseCode { await beforePeerCloseCode() }
        return code
    }

    /// Stalls or fails one selection write after its frame is recorded by the adapter.
    /// - Parameter completion: Fixture action to run exactly once after admission.
    func completeNextSelectionWrite(using completion: @escaping @Sendable () async throws -> Void) {
        selectionWriteCompletion = completion
    }

    /// Stalls or fails one Select Protocol write after exact socket admission.
    /// - Parameter completion: Fixture action invoked once for the next opcode-1 write.
    func completeNextProtocolWrite(using completion: @escaping @Sendable () async throws -> Void) {
        protocolWriteCompletion = completion
    }

    /// Holds one already-received ACK before the session's nonce check.
    /// - Parameter completion: Fixture action invoked once after the ACK leaves socket storage.
    func completeNextACKRead(using completion: @escaping @Sendable () async -> Void) {
        ackReadCompletion = completion
    }

    /// Stalls or fails one local Speaking write after the frame reaches the scripted socket.
    /// - Parameter completion: Fixture action invoked once for the next opcode-5 write.
    func completeNextSpeakingWrite(using completion: @escaping @Sendable () async throws -> Void) {
        speakingWriteCompletion = completion
    }

    /// Waits until a particular receive call begins, proving previous controls completed.
    /// - Parameter count: Positive exact read count in this finite script.
    /// - Throws: Test cancellation.
    func waitForRead(_ count: Int) async throws {
        if reads >= count { return }
        let gate = readGates[count] ?? TestBarrier(); readGates[count] = gate
        try await gate.wait()
    }

    /// Waits until a particular outgoing opcode is observed.
    /// - Parameter opcode: Client command expected by this test.
    /// - Throws: Test cancellation.
    func waitForSend(_ opcode: UInt8) async throws {
        if outgoing.contains(where: { $0.opcode == opcode }) { return }
        let gate = sendGates[opcode] ?? TestBarrier(); sendGates[opcode] = gate
        try await gate.wait()
    }

    /// Waits for an exact count of outbound heartbeats without polling scheduler turns.
    /// - Parameter count: One-based heartbeat write count on this scripted socket.
    /// - Throws: Cancellation of the test before the observed write.
    func waitForHeartbeatWrite(_ count: Int) async throws {
        if heartbeatWrites >= count { return }
        let gate = heartbeatWriteGates[count] ?? TestBarrier()
        heartbeatWriteGates[count] = gate
        try await gate.wait()
    }

    /// Reports any attempt to run a second socket read before the first returned.
    /// - Returns: Zero for a correctly supervised single-reader attempt.
    func concurrentReadCount() -> Int { concurrentReads }

    /// Returns immutable command/cleanup evidence without affecting transport state.
    /// - Returns: Sent frames, physical terminal closes, and resumable-close calls.
    func recorded() -> ([VoiceGatewayFrame], Int, Int) { (outgoing, closes, reconnectCloses) }

    /// Reports the peak number of concurrently admitted local Speaking writes.
    /// - Returns: Zero before signaling, one when the single-writer contract holds.
    func speakingWritePeak() -> Int { maximumSpeakingWrites }
}

/// Finite socket factory recording exact secure upgrade requests.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SessionTestConnector: WebSocketTransport {
    private var sockets: [SessionTestSocket]
    private var requests: [HTTPRequest] = []

    /// Retains a bounded sequence of already-inert fake connections.
    /// - Parameter sockets: One owner per allowed connection attempt.
    init(_ sockets: [SessionTestSocket]) { self.sockets = sockets }

    /// Transfers one fake connection while retaining its exact upgrade request.
    /// - Parameters:
    ///   - request: Session-generated secure v8 URL and headers.
    ///   - context: Clock and inclusive connect deadline.
    /// - Returns: Next fake socket.
    /// - Throws: Cancellation, deadline or exhausted-script errors.
    func connectWebSocket<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> any WebSocketConnection where C.Duration == Duration {
        try context.check()
        guard !sockets.isEmpty else { throw TransportFailure.scriptExhausted }
        requests.append(request)
        return sockets.removeFirst()
    }

    /// Reports connection requests in exact attempt order.
    /// - Returns: Immutable requests; all tokens remain in later redacted Identify frames.
    func recorded() -> [HTTPRequest] { requests }
}

/// Blocking discovery/media peer keeping the UDP receive child alive until explicit stop.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SessionTestDatagram: DatagramTransport {
    nonisolated let mediaReadStarted = TestBarrier()
    nonisolated let closeStarted = TestBarrier()
    private var initial: Datagram?
    private var queued: [Datagram] = []
    private var sent: [Datagram] = []
    private var reads = 0
    private var readGates: [Int: TestBarrier] = [:]
    /// Deterministic observation gates for complete sends, including discovery.
    private var sendCountGates: [Int: TestBarrier] = [:]
    private var waiter: CheckedContinuation<Datagram?, any Error>?
    private var closed = false
    private var cancelledReads = 0
    private let onAcceptedSend: (@Sendable (Datagram) -> Void)?
    private let beforeSend: (@Sendable (Datagram) async -> Void)?
    private let beforeReceiveCompletion: (@Sendable (Datagram?) async -> Void)?
    private let beforeClose: (@Sendable () async -> Void)?
    private var closeTask: Task<Void, Never>?

    /// Stores exactly one discovery response with no socket or background task.
    /// - Parameters:
    ///   - initial: Optional discovery response; nil holds discovery until cancellation or close.
    ///   - onAcceptedSend: Synchronous observation at the exact recorded send instant.
    ///   - beforeSend: Optional gate after one datagram is recorded but before send returns.
    ///   - beforeReceiveCompletion: Optional gate after UDP receive obtains its reply.
    ///   - beforeClose: Optional cancellation-independent physical cleanup gate.
    init(_ initial: Datagram?, onAcceptedSend: (@Sendable (Datagram) -> Void)? = nil,
         beforeSend: (@Sendable (Datagram) async -> Void)? = nil,
         beforeReceiveCompletion: (@Sendable (Datagram?) async -> Void)? = nil,
         beforeClose: (@Sendable () async -> Void)? = nil) {
        self.initial = initial
        self.onAcceptedSend = onAcceptedSend
        self.beforeSend = beforeSend; self.beforeReceiveCompletion = beforeReceiveCompletion
        self.beforeClose = beforeClose
    }

    /// Records complete sends while preserving their datagram boundaries.
    /// - Parameters:
    ///   - datagram: Once-only complete UDP output.
    ///   - context: Injected deadline/cancellation checked before admission.
    /// - Throws: Cancellation, deadline or explicit closure.
    func sendDatagram<C: Clock>(_ datagram: Datagram, context: TransportContext<C>) async throws where C.Duration == Duration {
        try context.check(); guard !closed else { throw TransportFailure.closed }; sent.append(datagram)
        onAcceptedSend?(datagram)
        sendCountGates.removeValue(forKey: sent.count)?.open()
        if let beforeSend { await beforeSend(datagram) }
    }

    /// Waits until an exact complete datagram count has been sent without timing-dependent polling.
    /// - Parameter count: Positive expected count, including the initial discovery packet.
    /// - Throws: Test cancellation before the expected send is observed.
    func waitForSendCount(_ count: Int) async throws {
        if sent.count >= count { return }
        let gate = sendCountGates[count] ?? TestBarrier(); sendCountGates[count] = gate
        try await gate.wait()
    }

    /// Delivers discovery once, then blocks cancellation-cooperatively for media/close.
    /// - Parameter context: Injected deadline/cancellation for one receive.
    /// - Returns: Discovery response, or nil after close.
    /// - Throws: Cancellation, expiry or concurrent-receive error.
    func receiveDatagram<C: Clock>(context: TransportContext<C>) async throws -> Datagram? where C.Duration == Duration {
        let result = try await context.run { try await self.read() }
        if let beforeReceiveCompletion { await beforeReceiveCompletion(result) }
        return result
    }

    /// Owns the single pending UDP continuation and releases it on cancellation.
    /// - Returns: Initial discovery response or nil after close.
    /// - Throws: Cancellation or overlapping read.
    private func read() async throws -> Datagram? {
        try Task.checkCancellation()
        reads += 1; readGates.removeValue(forKey: reads)?.open()
        if let initial { self.initial = nil; return initial }
        if !queued.isEmpty { return queued.removeFirst() }
        if closed { return nil }
        guard waiter == nil else { throw TransportFailure.concurrentRead }
        mediaReadStarted.open()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled { continuation.resume(throwing: CancellationError()); return }
                waiter = continuation
            }
        } onCancel: { Task { await self.cancelRead() } }
    }

    /// Delivers one scripted inbound packet to the lifetime UDP reader in wire order.
    /// - Parameter packet: Complete datagram from the negotiated peer.
    func enqueue(_ packet: Datagram) {
        guard !closed else { return }
        if let waiter { self.waiter = nil; waiter.resume(returning: packet) }
        else { queued.append(packet) }
    }

    /// Waits for the next receive admission after the preceding packet was processed.
    /// - Parameter count: One-based UDP read count, including discovery.
    /// - Throws: Cancellation before the scripted receive enters.
    func waitForReadCount(_ count: Int) async throws {
        if reads >= count { return }
        let gate = readGates[count] ?? TestBarrier(); readGates[count] = gate
        try await gate.wait()
    }

    /// Models owned native adapters by closing the UDP resource when its active read is cancelled.
    /// A WebSocket resume must therefore preserve this reader for the full session lifetime.
    private func cancelRead() {
        closed = true; cancelledReads += 1
        let waiter = waiter; self.waiter = nil; waiter?.resume(throwing: CancellationError())
    }

    /// Closes idempotently and wakes a pending media receive with EOF.
    func close() async {
        if let closeTask { await closeTask.value; return }
        closed = true; let waiter = waiter; self.waiter = nil; waiter?.resume(returning: nil)
        closeStarted.open()
        let gate = beforeClose
        let task = Task { if let gate { await gate() } }
        closeTask = task
        await task.value
    }

    /// Reports complete outgoing datagrams in admission order.
    /// - Returns: Discovery followed by any paced encoded media.
    func sentDatagrams() -> [Datagram] { sent }

    /// Returns native-style cancellation/closure evidence without changing receive ownership.
    /// - Returns: Resource closure flag and number of cancelled pending-read operations.
    func lifecycle() -> (closed: Bool, cancelledReads: Int) { (closed, cancelledReads) }
}

/// Hands each Voice attempt one scripted UDP owner without sharing a mutable socket.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SessionTestDatagramFactory {
    private var sockets: [SessionTestDatagram]
    private var creations = 0

    /// Stores a finite sequence of already-inert discovery peers.
    /// - Parameter sockets: Distinct owners in attempt order.
    init(_ sockets: [SessionTestDatagram]) { self.sockets = sockets }

    /// Transfers the next UDP owner after checking the caller's finite context.
    /// - Parameter context: Attempt-local transport deadline and cancellation.
    /// - Returns: Next unique scripted UDP socket.
    /// - Throws: Context or exhausted-script failure before ownership transfer.
    func make<C: Clock>(_ context: TransportContext<C>) throws -> any DatagramTransport where C.Duration == Duration {
        try context.check()
        guard !sockets.isEmpty else { throw TransportFailure.scriptExhausted }
        creations += 1
        return sockets.removeFirst()
    }

    /// Reports how many distinct sockets were transferred to attempts.
    /// - Returns: Bounded factory call count.
    func creationCount() -> Int { creations }
}

/// Synthetic exact-identity authorization for control tests; it provides no real DAVE crypto.
private struct SessionTestReadiness: VoiceE2EEReadiness {
    let identity: VoiceConnectionIdentity

    /// Verifies the reducer receives its exact fixture identity and nonzero version one.
    /// - Parameters:
    ///   - protocolVersion: Negotiated integer version.
    ///   - identity: Entire current session identity.
    /// - Throws: `e2eeUnavailable` on any mismatch.
    func validateSession(protocolVersion: UInt16, identity: VoiceConnectionIdentity) throws {
        guard protocolVersion == 1, identity == self.identity else { throw VoiceControlFailure.e2eeUnavailable }
    }
}

/// Fake authenticated backend used only to isolate network ownership/control behavior.
enum SessionAuthorizationOutcome: Sendable {
    case allow, pending, closed, unknown, cancelled
}

/// Deliberately distinct synthetic pending and unclassified authorization failures.
private enum SessionAuthorizationError: VoiceAuthorizationFailure, Equatable {
    case pending, unknown

    /// Only the fixture's temporary epoch absence is recoverable by later control.
    var isPending: Bool { self == .pending }
}

@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor SessionTestE2EE: VoiceSessionE2EE {
    nonisolated let closeStarted = TestBarrier()
    private let identity: VoiceConnectionIdentity
    private var authorizationOutcome: SessionAuthorizationOutcome
    private var closed = false
    private var controls: [UInt8] = []
    private var bindings: [UInt32: UserID] = [:]
    private let beforeBind: (@Sendable (UserID) async -> Void)?
    private var pendingBinding: Task<Void, Never>?
    private let beforeRemoval: (@Sendable (UserID) async -> Void)?
    private var pendingRemoval: Task<Void, Never>?
    private let beforeReceive: (@Sendable (VoiceGatewayFrame) async -> Void)?
    private var pendingReceive: Task<Void, Never>?
    private let beforeAuthorize: (@Sendable (Int) async -> Void)?
    private var pendingAuthorization: Task<Void, Never>?
    private var startedVersions: [UInt16] = []
    private var authorizations = 0
    private var authorizationAttempts = 0
    private var authorizationGates: [Int: TestBarrier] = [:]
    private var authorizationAttemptGates: [Int: TestBarrier] = [:]
    private var closes = 0

    /// Creates an inert exact-identity fixture without key material or network access.
    /// - Parameters:
    ///   - identity: Expected whole identity for authorization checks.
    ///   - authorizesMedia: False keeps the reducer awaiting E2EE for handshake deadline tests; default true.
    ///   - beforeBind: Optional admitted-binding suspension hook, default nil. Closure owns
    ///     no keys; cleanup waits for its cancellation-independent task before returning.
    ///   - beforeRemoval: Optional admitted-removal suspension hook with the same cleanup
    ///     ownership, default nil; used to test pre-negotiation stop ordering.
    ///   - beforeReceive: Optional authenticated-control suspension before authorization.
    ///     Cleanup joins this hook without retaining payloads or starting a real backend.
    ///   - beforeAuthorize: Optional cancellation-independent authorization completion gate.
    ///     The integer is the one-based check count; cleanup joins admitted work.
    init(_ identity: VoiceConnectionIdentity, authorizesMedia: Bool = true, beforeBind: (@Sendable (UserID) async -> Void)? = nil,
         beforeRemoval: (@Sendable (UserID) async -> Void)? = nil,
         beforeReceive: (@Sendable (VoiceGatewayFrame) async -> Void)? = nil,
         beforeAuthorize: (@Sendable (Int) async -> Void)? = nil) {
        self.identity = identity; authorizationOutcome = authorizesMedia ? .allow : .pending
        self.beforeBind = beforeBind; self.beforeRemoval = beforeRemoval; self.beforeReceive = beforeReceive
        self.beforeAuthorize = beforeAuthorize
    }

    /// Records negotiation of the nonzero fixture version without pretending to establish real MLS.
    /// - Parameter protocolVersion: Version from Session Description.
    /// - Returns: No outbound fixture messages.
    /// - Throws: Closed or unsupported-version errors.
    func start(protocolVersion: UInt16) async throws -> [VoiceGatewayFrame] {
        guard !closed, protocolVersion == 1 else { throw VoiceControlFailure.e2eeUnavailable }
        startedVersions.append(protocolVersion)
        return []
    }

    /// Records authenticated membership/control delivery without interpreting MLS.
    /// - Parameters:
    ///   - frame: Synthetic server control.
    ///   - now: Injected monotonic seconds, unused by this noncryptographic fake.
    /// - Returns: No outbound fixture messages.
    /// - Throws: Closure after explicit cleanup.
    func receive(_ frame: VoiceGatewayFrame, now: TimeInterval) async throws -> [VoiceGatewayFrame] {
        if let beforeReceive {
            let task = Task { await beforeReceive(frame) }
            pendingReceive = task
            await task.value
            pendingReceive = nil
        }
        guard !closed else { throw VoiceControlFailure.closed }; controls.append(frame.opcode); return []
    }

    /// Records successful authorization through the existing whole-identity test verifier.
    /// - Parameter state: Suspended fixture reducer.
    /// - Returns: Ready fixture reducer, preserving its other fields.
    /// - Throws: Closure, explicitly unavailable E2EE, or exact identity/version mismatch.
    func authorizeGateway(_ state: VoiceGatewaySessionState) async throws -> VoiceGatewaySessionState {
        guard !closed else { throw VoiceControlFailure.closed }
        authorizationAttempts += 1
        authorizationAttemptGates.removeValue(forKey: authorizationAttempts)?.open()
        if let beforeAuthorize {
            let task = Task { await beforeAuthorize(authorizationAttempts) }
            pendingAuthorization = task
            await task.value
            pendingAuthorization = nil
        }
        switch authorizationOutcome {
        case .allow: break
        case .pending: throw SessionAuthorizationError.pending
        case .closed: throw VoiceControlFailure.closed
        case .unknown: throw SessionAuthorizationError.unknown
        case .cancelled: throw CancellationError()
        }
        var result = state
        try result.authorizeMedia(using: SessionTestReadiness(identity: identity))
        authorizations += 1
        authorizationGates.removeValue(forKey: authorizations)?.open()
        return result
    }

    /// Changes whether the next authorization check succeeds, without replacing this backend.
    /// - Parameter available: False simulates a pending membership epoch after initial readiness.
    func setMediaAvailable(_ available: Bool) { authorizationOutcome = available ? .allow : .pending }

    /// Selects one deterministic authorization result after the initial ready epoch.
    /// - Parameter outcome: Synthetic pending, terminal, cancellation or success result.
    func setAuthorizationOutcome(_ outcome: SessionAuthorizationOutcome) { authorizationOutcome = outcome }

    /// Waits for a backend readiness attempt, including one that throws immediately.
    /// - Parameter count: One-based authorization attempt count.
    /// - Throws: Test cancellation before the selected attempt.
    func waitForAuthorizationAttempt(_ count: Int) async throws {
        if authorizationAttempts >= count { return }
        let gate = authorizationAttemptGates[count] ?? TestBarrier()
        authorizationAttemptGates[count] = gate
        try await gate.wait()
    }

    /// Waits for a precise backend authorization count without racing a subsequent socket read.
    /// - Parameter count: One-based successful authorization count for this fake owner.
    /// - Throws: Cancellation of the test before the authorization completes.
    func waitForAuthorization(_ count: Int) async throws {
        if authorizations >= count { return }
        let gate = authorizationGates[count] ?? TestBarrier()
        authorizationGates[count] = gate
        try await gate.wait()
    }

    /// Records trusted SSRC association from synthetic signaling after its optional gate.
    /// - Parameters:
    ///   - ssrc: Negotiated source.
    ///   - userID: Authenticated fixture account.
    /// - Throws: Closed fixture state at admission. Already admitted work may return success
    ///   after close begins, but it never restores the fixture's removed source metadata.
    func bindSSRC(_ ssrc: UInt32, userID: UserID) async throws {
        guard !closed else { throw VoiceControlFailure.closed }
        if let beforeBind {
            let task = Task { await beforeBind(userID) }
            pendingBinding = task
            await task.value
            pendingBinding = nil
        }
        if !closed { bindings[ssrc] = userID }
    }

    /// Removes departed bindings after an optional cancellation-independent admitted hook.
    /// - Parameter userID: Departing account.
    func removeParticipant(_ userID: UserID) async {
        if let beforeRemoval {
            let task = Task { await beforeRemoval(userID) }
            pendingRemoval = task
            await task.value
            pendingRemoval = nil
        }
        bindings = bindings.filter { $0.value != userID }
    }

    /// Returns a conspicuous fixture-only prefix for packet-transport tests.
    /// - Parameters:
    ///   - opus: Complete validated ordinary Opus packet.
    ///   - ssrc: Trusted source identifier.
    /// - Returns: Prefixed fixture payload; this is deliberately not cryptographic evidence.
    /// - Throws: Closed or missing-binding state.
    func seal(_ opus: Data, ssrc: UInt32) async throws -> Data {
        guard !closed, bindings[ssrc] != nil else { throw VoiceControlFailure.e2eeUnavailable }
        return Data([0xad]) + opus
    }

    /// Removes only the explicit fixture prefix after checking the trusted source.
    /// - Parameters:
    ///   - frame: Synthetic prefixed payload.
    ///   - ssrc: Trusted source identifier.
    /// - Returns: Original fixture Opus packet.
    /// - Throws: Closed, unknown-source, or malformed-fixture errors.
    func open(_ frame: Data, ssrc: UInt32) async throws -> Data {
        guard !closed, bindings[ssrc] != nil, frame.first == 0xad else { throw VoiceControlFailure.e2eeUnavailable }
        return Data(frame.dropFirst())
    }

    /// Records closure, clears metadata and joins admitted binding/removal/control/authorization hooks.
    func close() async {
        closeStarted.open()
        closes += 1
        closed = true; bindings.removeAll()
        await pendingBinding?.value; await pendingRemoval?.value; await pendingReceive?.value
        await pendingAuthorization?.value
    }

    /// Reports bounded cleanup and membership-delivery evidence.
    /// - Returns: Closed state and processed server opcode list.
    func recorded() -> (Bool, [UInt8]) { (closed, controls) }

    /// Reports negotiation, readiness and close calls for the exact session owner.
    /// - Returns: Successful start versions, readiness grants and closure invocations.
    func lifecycle() -> (startedVersions: [UInt16], authorizations: Int, closes: Int) {
        (startedVersions, authorizations, closes)
    }
}

/// Shared reference state for one scripted clock's registered-sleep observations.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class SessionClockObservations: Sendable {
    let firstHeartbeat = TestBarrier()
    let secondHeartbeat = TestBarrier()
    let retry = TestBarrier()
    let retrySleeps = Mutex(0)
    let retrySleepGates = (0..<4).map { _ in TestBarrier() }
    let shortHandshake = TestBarrier()
    let shortHandshakeCompleted = TestBarrier()
    let handshakeSleeps = Mutex(0)
    let handshakeSleepGates = (0..<8).map { _ in TestBarrier() }
    let longHandshakeSleeps = Mutex(0)
    let longHandshakeSleepGates = (0..<4).map { _ in TestBarrier() }
    let heartbeatSleeps = Mutex(0)
    let heartbeatSleepGates = (0..<5).map { _ in TestBarrier() }
    let mediaSleeps = Mutex(0)
    let mediaSleepGates = (0..<5).map { _ in TestBarrier() }
}

/// Manual-clock wrapper observing registered heartbeat/retry sleeps without polling.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class SessionTestClock: Clock, Sendable {
    typealias Instant = ManualClock.Instant
    @TaskLocal private static var registeringDuration: Duration? = nil
    let base: ManualClock
    private let observations: SessionClockObservations
    private let failNextShortSleep = Mutex(false)
    /// First actually registered one-second heartbeat sleeper.
    var firstHeartbeat: TestBarrier { observations.firstHeartbeat }
    /// Second actually registered one-second heartbeat sleeper.
    var secondHeartbeat: TestBarrier { observations.secondHeartbeat }
    /// Actually registered 50ms retry sleeper.
    var retry: TestBarrier { observations.retry }
    /// Actually registered 100ms handshake sleeper.
    var shortHandshake: TestBarrier { observations.shortHandshake }
    /// Completed 100ms handshake sleep after a manual-clock advance.
    var shortHandshakeCompleted: TestBarrier { observations.shortHandshakeCompleted }

    /// Opens observation gates only after the underlying manual sleep is registered.
    /// This prevents a test advance from moving the clock between a provisional
    /// duration check and the actual sleeper registration.
    init() {
        let observations = SessionClockObservations()
        self.observations = observations
        base = ManualClock(onSleepScheduled: {
            guard let duration = Self.registeringDuration else { return }
            if duration == .seconds(1) {
                let count = observations.heartbeatSleeps.withLock { count in count += 1; return count }
                if count == 1 { observations.firstHeartbeat.open() }
                if count == 2 { observations.secondHeartbeat.open() }
                if count <= observations.heartbeatSleepGates.count { observations.heartbeatSleepGates[count - 1].open() }
            }
            if duration == .milliseconds(50) {
                observations.retry.open()
                let count = observations.retrySleeps.withLock { count in count += 1; return count }
                if count <= observations.retrySleepGates.count { observations.retrySleepGates[count - 1].open() }
            }
            if duration == .milliseconds(100) { observations.shortHandshake.open() }
            if duration == .milliseconds(100) {
                let count = observations.handshakeSleeps.withLock { count in count += 1; return count }
                if count <= observations.handshakeSleepGates.count { observations.handshakeSleepGates[count - 1].open() }
            }
            if duration == .seconds(3) {
                let count = observations.longHandshakeSleeps.withLock { count in count += 1; return count }
                if count <= observations.longHandshakeSleepGates.count { observations.longHandshakeSleepGates[count - 1].open() }
            }
            if duration > .zero, duration <= .milliseconds(20) {
                let count = observations.mediaSleeps.withLock { count in count += 1; return count }
                if count <= observations.mediaSleepGates.count { observations.mediaSleepGates[count - 1].open() }
            }
        })
    }

    /// Returns the underlying explicitly advanced monotonic instant.
    var now: Instant { base.now }
    /// Reports the same nanosecond resolution as the underlying clock.
    var minimumResolution: Duration { base.minimumResolution }

    /// Observes known fixture durations before suspending on the cancellation-aware clock.
    /// - Parameters:
    ///   - deadline: Exact clock-local target instant.
    ///   - tolerance: Forwarded tolerance; the underlying clock ignores early wakeups.
    /// - Throws: Cooperative cancellation or underlying test capacity failures.
    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let duration = now.duration(to: deadline)
        if duration == .milliseconds(100), failNextShortSleep.withLock({ failing in
            let result = failing; failing = false; return result
        }) { throw VoiceControlFailure.invalidConfiguration }
        try await Self.$registeringDuration.withValue(duration) {
            try await base.sleep(until: deadline, tolerance: tolerance)
        }
        if duration == .milliseconds(100) { observations.shortHandshakeCompleted.open() }
    }

    /// Waits for one exact media pacing or readiness sleep to start before advancing virtual time.
    /// - Parameter count: One-based short media or readiness wait in `1...5`.
    /// - Throws: Invalid test configuration or cooperative cancellation.
    func waitForMediaSleep(_ count: Int) async throws {
        guard (1...observations.mediaSleepGates.count).contains(count) else { throw VoiceControlFailure.invalidConfiguration }
        try await observations.mediaSleepGates[count - 1].wait()
    }

    /// Reports registered 100ms sleepers after the prior epoch has been joined.
    /// - Returns: Count independent of provisional sleep requests.
    func handshakeSleepCount() -> Int { observations.handshakeSleeps.withLock { $0 } }

    /// Waits for one exact authorization sleeper to register with the manual clock.
    /// - Parameter count: One-based registration count within the finite fixture budget.
    /// - Throws: Invalid fixture count or caller cancellation.
    func waitForHandshakeSleep(_ count: Int) async throws {
        guard (1...observations.handshakeSleepGates.count).contains(count) else {
            throw VoiceControlFailure.invalidConfiguration
        }
        try await observations.handshakeSleepGates[count - 1].wait()
    }

    /// Reports registered three-second authorization sleepers after prior readiness joins.
    /// - Returns: Completed registration count in the fixture clock.
    func longHandshakeSleepCount() -> Int { observations.longHandshakeSleeps.withLock { $0 } }

    /// Waits for one exact three-second authorization sleeper to register.
    /// - Parameter count: One-based bounded registration count.
    /// - Throws: Invalid fixture count or caller cancellation.
    func waitForLongHandshakeSleep(_ count: Int) async throws {
        guard (1...observations.longHandshakeSleepGates.count).contains(count) else {
            throw VoiceControlFailure.invalidConfiguration
        }
        try await observations.longHandshakeSleepGates[count - 1].wait()
    }

    /// Waits for the selected one-second heartbeat sleeper to register.
    /// - Parameter count: One-based heartbeat registration in this scripted session.
    /// - Throws: Invalid fixture count or caller cancellation.
    func waitForHeartbeatSleep(_ count: Int) async throws {
        guard (1...observations.heartbeatSleepGates.count).contains(count) else {
            throw VoiceControlFailure.invalidConfiguration
        }
        try await observations.heartbeatSleepGates[count - 1].wait()
    }

    /// Waits for one exact retry sleeper after it enters the manual clock.
    /// - Parameter count: One-based bounded retry registration across attempts.
    /// - Throws: Invalid fixture count or caller cancellation.
    func waitForRetrySleep(_ count: Int) async throws {
        guard (1...observations.retrySleepGates.count).contains(count) else {
            throw VoiceControlFailure.invalidConfiguration
        }
        try await observations.retrySleepGates[count - 1].wait()
    }

    /// Reports how many retry sleepers actually entered the manual clock.
    /// - Returns: Zero when Stop won before the retry delay could be scheduled.
    func retrySleepCount() -> Int { observations.retrySleeps.withLock { $0 } }

    /// Makes the next 100ms clock sleep fail before registration to test fail-closed ownership.
    func failNextAuthorizationSleep() { failNextShortSleep.withLock { $0 = true } }
}

/// Sendable finite source simulating a device provider that reports an unplug failure.
private struct SessionFailingPCMSource: AsyncSequence, Sendable {
    typealias Element = PCMBuffer

    /// A value iterator with no retained device or non-Sendable platform state.
    struct AsyncIterator: AsyncIteratorProtocol, Sendable {
        /// Reports the synthetic source failure at its first requested frame.
        /// - Returns: Never returns a frame; no device data or resource is owned.
        /// - Throws: `disconnected`, representing the injected source-provider error.
        mutating func next() async throws -> PCMBuffer? { throw VoiceManagerFailure.disconnected }
    }

    /// Creates an inert iterator without starting a producer or device.
    /// - Returns: A new independent failure iterator.
    func makeAsyncIterator() -> AsyncIterator { AsyncIterator() }
}

/// Observes playback entering a cancellation-aware empty stream without timing-dependent polling.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct SessionWaitingPCMSource: AsyncSequence, Sendable {
    typealias Element = PCMBuffer
    let stream: PCMFrameStream
    let readStarted: TestBarrier

    /// Retains one bounded stream iterator and an explicit observation gate.
    struct AsyncIterator: AsyncIteratorProtocol, Sendable {
        var iterator: PCMFrameStream.AsyncIterator
        let readStarted: TestBarrier

        /// Marks source admission, then parks until stream input, finish, or task cancellation.
        /// - Returns: Next complete frame, or nil at ordinary stream completion.
        /// - Throws: Stream admission/cancellation failures; cancellation releases its reader.
        mutating func next() async throws -> PCMBuffer? {
            readStarted.open()
            return try await iterator.next()
        }
    }

    /// Creates a single-consumer iterator without starting work or reserving a reader.
    /// - Returns: Inert Sendable iterator sharing the bounded source and observation gate.
    func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(iterator: stream.makeAsyncIterator(), readStarted: readStarted)
    }
}

/// Exercises actual session supervision over deterministic complete-message/socket peers.
@Suite("Supervised Voice v8 session", .timeLimit(.minutes(1)))
struct VoiceSessionTests {
    /// Waits for an observable reducer phase instead of equating socket read entry with effect completion.
    /// - Parameters:
    ///   - owner: Exact supervised session under the test's finite suite deadline.
    ///   - phase: Protocol phase whose completed effect the assertion requires.
    /// - Throws: Cancellation or terminal closure before the requested phase arrives.
    /// Actor yields wait on state progress rather than a fixed scheduler-turn count.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func waitForPhase<C: Clock>(_ owner: VoiceSession<C>, _ phase: VoiceGatewayPhase) async throws
    where C.Duration == Duration {
        while true {
            try Task.checkCancellation()
            let current = await owner.snapshot().phase
            if current == phase { return }
            if current == .closed { throw VoiceControlFailure.closed }
            await Task.yield()
        }
    }

    /// Waits for a trusted member effect rather than only its socket read admission.
    /// - Parameters:
    ///   - owner: Exact supervised session under the test's finite suite deadline.
    ///   - count: Expected authenticated source mapping count.
    /// - Throws: Cancellation or terminal closure before the mapping is published.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func waitForMappedSources<C: Clock>(_ owner: VoiceSession<C>, count: Int) async throws
    where C.Duration == Duration {
        while true {
            try Task.checkCancellation()
            let snapshot = await owner.snapshot()
            if snapshot.mappedSources == count { return }
            if snapshot.phase == .closed { throw VoiceControlFailure.closed }
            await Task.yield()
        }
    }

    /// Resolves a finite scripted effect against terminal session completion without polling.
    /// - Parameters:
    ///   - effect: Observable peer or clock barrier expected from the live attempt.
    ///   - finished: Opens when the supervised run returns or throws.
    /// - Returns: True when the effect arrives first, false on terminal run completion.
    /// - Throws: Barrier cancellation or fixture failure; losing waiters are joined.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func effectBeforeTermination(_ effect: @escaping @Sendable () async throws -> Void,
                                         finished: TestBarrier) async throws -> Bool {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask { try await effect(); return true }
            group.addTask { try await finished.wait(); return false }
            defer { group.cancelAll() }
            return try await group.next() ?? false
        }
    }

    /// Distinguishes terminal failure from continued ACK processing after self-disconnect.
    private enum ReauthorizationProgress: Sendable {
        case terminated, acknowledgedAfterDisconnect
    }

    /// First observable outcome while an independently paced playback resumes.
    private enum PlaybackProgress: Sendable {
        case sent, registeredSleep, timedOut
    }

    /// A scripted playback never advanced to its required third physical send.
    private enum PlaybackProgressFailure: Error {
        /// Neither the next paced wait nor the send was observed within the finite real-time bound.
        case stalledBeforePacingOrSend
        /// All bounded virtual pacing gates were released without the third send.
        case missingThirdSend
    }

    /// Advances only after a playback sleeper is registered, or returns if UDP already sent.
    /// - Parameters:
    ///   - udp: Scripted peer whose third datagram is the second protected media packet.
    ///   - clock: Virtual clock whose short waits open after registration.
    ///   - startingSleepCount: First possible post-revocation readiness or pacing wait,
    ///     two for membership or three for socket Resume, within the five fixture gates.
    /// - Throws: A test barrier, virtual-clock or bounded missing-send failure;
    ///   every race child is canceled and joined.
    /// The caller observes the initial paced wait before entering this helper.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func advanceReauthorizedPlayback(_ udp: SessionTestDatagram, clock: SessionTestClock,
                                             startingSleepCount: Int) async throws {
        for sleepCount in startingSleepCount...5 {
            let progress = try await withThrowingTaskGroup(of: PlaybackProgress.self) { group in
                group.addTask { try await udp.waitForSendCount(3); return .sent }
                group.addTask { try await clock.waitForMediaSleep(sleepCount); return .registeredSleep }
                group.addTask { try await Task.sleep(for: .seconds(2)); return .timedOut }
                defer { group.cancelAll() }
                return try await group.next()!
            }
            switch progress {
            case .sent: return
            case .registeredSleep: try clock.base.advance(by: .milliseconds(20))
            case .timedOut: throw PlaybackProgressFailure.stalledBeforePacingOrSend
            }
        }
        let sent = try await withThrowingTaskGroup(of: Bool.self) { group in
            group.addTask { try await udp.waitForSendCount(3); return true }
            group.addTask { try await Task.sleep(for: .seconds(2)); return false }
            defer { group.cancelAll() }
            return try await group.next()!
        }
        guard sent else { throw PlaybackProgressFailure.missingThirdSend }
    }

    /// Custom factories defer allocation until authenticated media composition and create one codec per pipeline.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func customEncoderFactoryDefersAllocationAndKeepsSessionOwnership() async throws {
        let factoryState = SessionEncoderFactoryState()
        for expectedCount in 1...2 {
            let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
            let backend = SessionTestE2EE(tuple.identity), clock = SessionTestClock()
            let udp = SessionTestDatagram(discovery())
            let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
                makeDatagram: { _ in udp }, e2ee: backend, clock: clock, makeEncoder: {
                    factoryState.count.withLock { $0 += 1 }
                    return try OpusAudioEncoder(channelCount: 1)
                })
            #expect(factoryState.count.withLock { $0 } == expectedCount - 1)
            let run = Task { try await owner.run() }
            try await socket.waitForRead(4)
            try await waitForPhase(owner, .ready)
            let media = try #require(await owner.mediaPipeline())
            #expect(factoryState.count.withLock { $0 } == expectedCount)
            let mono = try PCMBuffer(format: PCMFormat(sampleRate: 48_000, channelCount: 1),
                samples: Array(repeating: 0.1, count: 960))
            #expect(try await media.send(mono, context: .init(clock: clock)))
            #expect(await media.snapshot().encodedFrameCount == 1)
            await owner.stop()
            try await run.value
            #expect(await media.snapshot().closed)
            #expect(await backend.recorded().0)
            #expect(clock.base.pendingSleepCount == 0)
        }
    }

    /// An unavailable native codec fails media configuration and releases every acquired owner without retry.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func customEncoderFactoryFailureJoinsSecureSessionCleanup() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let backend = SessionTestE2EE(tuple.identity), clock = SessionTestClock()
        let connector = SessionTestConnector([socket]), udp = SessionTestDatagram(discovery())
        let factoryState = SessionEncoderFactoryState()
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock, makeEncoder: {
                factoryState.count.withLock { $0 += 1 }
                throw TransportFailure.scriptExhausted
            })
        #expect(factoryState.count.withLock { $0 } == 0)
        await #expect(throws: TransportFailure.scriptExhausted) { try await owner.run() }
        #expect(factoryState.count.withLock { $0 } == 1)
        #expect(await connector.recorded().count == 1)
        #expect(await owner.snapshot().phase == .closed)
        #expect(await backend.recorded().0)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Constructs one bounded synthetic credential tuple, never a real account credential.
    /// - Parameter endpoint: Secure-upgrade authority to validate, default the Discord fixture host.
    /// - Returns: Complete guild/account/channel/session identity and ephemeral fake token.
    private func credentials(endpoint: String = "voice.discord.media:443") -> VoiceConnectionCredentials {
        VoiceConnectionCredentials(guildID: GuildID(rawValue: 1), userID: UserID(rawValue: 2),
            channelID: ChannelID(rawValue: 3), sessionID: "synthetic-session", token: "synthetic-token",
            endpoint: endpoint, generation: 7)
    }

    /// Supplies one typed main-Gateway self state for a manager-owned session.
    /// - Parameters:
    ///   - guild: Guild being joined by the shared account.
    ///   - channel: Requested voice channel.
    ///   - session: Distinct session credential for this join.
    /// - Returns: Complete immutable VOICE_STATE_UPDATE fixture.
    /// - Throws: JSON or model validation failure.
    private func managedState(guild: UInt64, channel: UInt64, session: String) throws -> VoiceState {
        try VoiceState(data: JSONValue.object(["guild_id": .string(String(guild)), "user_id": .string("2"),
            "channel_id": .string(String(channel)), "session_id": .string(session),
            "deaf": .bool(false), "mute": .bool(false), "self_deaf": .bool(false), "self_mute": .bool(false),
            "self_video": .bool(false), "suppress": .bool(false), "request_to_speak_timestamp": .null]).serialized())
    }

    /// Supplies one typed main-Gateway server update with a unique synthetic token.
    /// - Parameters:
    ///   - guild: Guild whose routing generation receives the update.
    ///   - token: Ephemeral fake credential used only within this test.
    /// - Returns: Complete immutable VOICE_SERVER_UPDATE fixture.
    /// - Throws: JSON or model validation failure.
    private func managedServer(guild: UInt64, token: String) throws -> GatewayVoiceServerUpdate {
        try GatewayVoiceServerUpdate(data: JSONValue.object(["guild_id": .string(String(guild)),
            "token": .string(token), "endpoint": .string("voice.discord.media")]).serialized())
    }

    /// Builds Hello with the authoritative one-second interval and an optional advertised version.
    /// - Parameter version: Exact numeric advertisement, or nil to omit the version field.
    /// - Returns: A complete initial or replacement Hello WebSocket message.
    /// - Throws: Fixture serialization failures.
    private func hello(version: Int? = nil) throws -> WebSocketMessage {
        var fields = ["heartbeat_interval": voiceControlNumber(1_000)]
        if let version { fields["v"] = voiceControlNumber(version) }
        return try sessionServerFrame(8, .object(fields))
    }

    /// Builds normal Hello/Ready/Description controls with an intentionally false Ready interval.
    /// - Parameters:
    ///   - helloVersion: Exact numeric advertisement, or nil to omit it.
    ///   - ssrc: Synthetic Ready source, default 42; replacement fixtures choose another.
    ///   - keyOffset: Added to each byte of the fixture key, allowing distinct fresh sessions.
    /// - Returns: Complete server script; only HELLO's one-second interval is authoritative.
    /// - Throws: Fixture serialization failures.
    private func initialFrames(helloVersion: Int? = nil, ssrc: UInt32 = 42,
                               keyOffset: Int = 0) throws -> [WebSocketMessage] {
        [try hello(version: helloVersion),
         try sessionServerFrame(2, .object(["ssrc": voiceControlNumber(ssrc), "ip": .string("127.0.0.1"),
            "port": voiceControlNumber(50_000), "heartbeat_interval": voiceControlNumber(1),
            "modes": .array([.string("aead_xchacha20_poly1305_rtpsize")])]), sequence: 65_535),
         try sessionServerFrame(4, .object(["mode": .string("aead_xchacha20_poly1305_rtpsize"),
            "secret_key": .array((0..<32).map { voiceControlNumber(($0 + keyOffset) % 256) }),
            "dave_protocol_version": voiceControlNumber(1)]), sequence: 0)]
    }

    /// Builds the exact fixed-width discovery response expected by Ready's SSRC and peer.
    /// - Parameters:
    ///   - wrongPeer: Whether to spoof the source address for peer-validation tests.
    ///   - ssrc: Synthetic source whose discovery response is expected, default 42.
    /// - Returns: Synthetic response advertising a nonzero external loopback port.
    private func discovery(wrongPeer: Bool = false, ssrc: UInt32 = 42) -> Datagram {
        var bytes = [UInt8](VoiceDiscovery.request(ssrc: ssrc)); bytes[1] = 2
        for (index, byte) in "127.0.0.1".utf8.enumerated() { bytes[8 + index] = byte }
        bytes[72] = 0xc3; bytes[73] = 0x50
        return Datagram(bytes: Data(bytes), peer: DatagramAddress(host: wrongPeer ? "127.0.0.2" : "127.0.0.1", port: 50_000))
    }

    /// Seals one valid synthetic E2EE Opus frame with the real negotiated transport AEAD.
    /// - Parameters:
    ///   - ssrc: Trusted member mapping published by the scripted control peer.
    ///   - sequence: RTP sequence for this member's first or later packet.
    ///   - sender: One shared transmit owner; its nonce counter is never reset.
    /// - Returns: A complete UDP packet from the negotiated peer.
    /// - Throws: RTP validation or transport encryption failure.
    private func authenticatedMediaPacket(ssrc: UInt32, sequence: UInt16,
                                          sender: VoiceTransportCipher) async throws -> Datagram {
        let packet = try RTPPacket(payloadType: 120, sequence: sequence, timestamp: UInt32(sequence) * 960,
                                   ssrc: ssrc, payload: Data([0xad, 0xf8, 0xff, 0xfe]))
        let bytes = packet.serialized(), header = Data(bytes.prefix(12))
        let sealed = try await sender.seal(payload: Data(bytes.dropFirst(12)), authenticatedHeader: header)
        return Datagram(bytes: header + sealed, peer: DatagramAddress(host: "127.0.0.1", port: 50_000))
    }

    /// Validates current close-code policy and endpoint/configuration rejection before I/O.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func endpointConfigurationAndClosePolicy() async throws {
        for code in [1006, 1011, 1012, 1013, 4000, 4015] { #expect(VoiceSession<ManualClock>.canResume(closeCode: code)) }
        for code in [1000, 4004, 4006, 4009, 4014, 4017, 4020, 4021, 4022] {
            #expect(!VoiceSession<ManualClock>.canResume(closeCode: code))
        }
        for count in [-1, 31] {
            #expect(throws: VoiceControlFailure.invalidConfiguration) { try VoiceSessionConfiguration(maximumReconnectAttempts: count) }
        }
        for bytes in [0, 67_108_865] {
            #expect(throws: VoiceControlFailure.invalidConfiguration) { try VoiceSessionConfiguration(maximumMediaBytes: bytes) }
        }
        #expect(try VoiceSessionConfiguration(maximumMediaBytes: 67_108_864).maximumMediaBytes == 67_108_864)
        for streams in [0, 1_025] {
            #expect(throws: VoiceControlFailure.invalidConfiguration) {
                try VoiceSessionConfiguration(maximumReceiveStreams: streams)
            }
        }
        for history in [-1, 0, 65_537] {
            #expect(throws: VoiceControlFailure.invalidConfiguration) {
                try VoiceSessionConfiguration(maximumReceiveStreams: 1, maximumReceiveHistoryStreams: history)
            }
        }
        #expect(throws: VoiceControlFailure.invalidConfiguration) {
            try VoiceSessionConfiguration(maximumReceiveStreams: 3, maximumReceiveHistoryStreams: 2)
        }
        #expect(try VoiceSessionConfiguration().maximumReceiveHistoryStreams == 256)
        #expect(try VoiceSessionConfiguration(maximumReceiveStreams: 1_024).maximumReceiveHistoryStreams == 1_024)
        #expect(try VoiceSessionConfiguration(maximumReceiveStreams: 1,
            maximumReceiveHistoryStreams: 1).maximumReceiveHistoryStreams == 1)
        #expect(try VoiceSessionConfiguration(maximumReceiveStreams: 1_024,
            maximumReceiveHistoryStreams: 65_536).maximumReceiveHistoryStreams == 65_536)
        for timeout in [Duration.zero, .seconds(-1), .seconds(86_401)] {
            #expect(throws: VoiceControlFailure.invalidConfiguration) { try VoiceSessionConfiguration(handshakeTimeout: timeout) }
            #expect(throws: VoiceControlFailure.invalidConfiguration) { try VoiceSessionConfiguration(operationTimeout: timeout) }
            #expect(throws: VoiceControlFailure.invalidConfiguration) { try VoiceSessionConfiguration(retryDelay: timeout) }
        }
        let longest = try VoiceSessionConfiguration(handshakeTimeout: .seconds(86_400),
            operationTimeout: .seconds(86_400), retryDelay: .seconds(86_400))
        #expect(longest.handshakeTimeout == .seconds(86_400) && longest.operationTimeout == .seconds(86_400)
            && longest.retryDelay == .seconds(86_400))
        for endpoint in ["", "wss://voice.discord.media", "voice.discord.media/path", "user@voice.discord.media",
                         "voice.discord.media?x=1", "voice.discord.media:0", "voice.discord.media:65536", "voice discord.media"] {
            let tuple = credentials(endpoint: endpoint), backend = SessionTestE2EE(tuple.identity)
            let connector = SessionTestConnector([])
            #expect(throws: VoiceSessionFailure.invalidEndpoint) {
                try VoiceSession(credentials: tuple, webSocket: connector,
                    makeDatagram: { _ in throw TransportFailure.scriptExhausted }, e2ee: backend, clock: ManualClock())
            }
            #expect(await connector.recorded().isEmpty)
        }
    }

    /// Handshake performs exact discovery, preserves explicit v8, authorizes media and stops promptly.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func handshakeSpeakingAndDirectStop() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames()), connector = SessionTestConnector([socket])
        let backend = SessionTestE2EE(tuple.identity), clock = SessionTestClock()
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: connector, makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        #expect(await owner.snapshot().phase == .awaitingHello)
        #expect(await connector.recorded().isEmpty)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().phase == .ready)
        #expect(await owner.mediaPipeline() != nil)
        #expect(await connector.recorded().first?.url.absoluteString == "wss://voice.discord.media:443/?v=8")
        try await owner.setSpeaking(true); try await owner.setSpeaking(false)
        let frames = await socket.recorded().0
        #expect(frames.map(\.opcode) == [0, 1, 5, 5, 5])
        #expect(await udp.sentDatagrams().first?.bytes == VoiceDiscovery.request(ssrc: 42))
        await owner.stop()
        try await run.value
        let snapshot = await owner.snapshot()
        #expect(snapshot.phase == .closed && snapshot.isRunning == false)
        #expect(await backend.recorded().0)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Departed decoders free live capacity while authenticated key history remains finite.
    /// A third authenticated SSRC under the same key must end the supervised session.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func speakerTurnoverRequiresFreshKeyAtHistoryLimit() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let backend = SessionTestE2EE(tuple.identity), udp = SessionTestDatagram(discovery())
        let clock = ManualClock(), finished = TestBarrier(), probe = SessionControlEventProbe()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(maximumReceiveStreams: 1, maximumReceiveHistoryStreams: 2))
        let sender = try VoiceTransportCipher(mode: .aeadXChaCha20Poly1305RTPSize,
            key: Data((0..<32).map { UInt8($0) }))
        let run = Task {
            defer { finished.open() }
            try await DiscordLog.$loggerFactory.withValue({ probe.makeLogger($0) }) { try await owner.run() }
        }
        defer { run.cancel() }
        do {
            try await socket.waitForRead(4)
            try await waitForPhase(owner, .ready)
            let media = try #require(await owner.mediaPipeline())
            try await udp.waitForReadCount(2)

            await socket.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("3"), "ssrc": voiceControlNumber(101), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(owner, count: 1)
            await udp.enqueue(try await authenticatedMediaPacket(ssrc: 101, sequence: 0, sender: sender))
            try await udp.waitForReadCount(3)
            #expect(await media.snapshot().receivedPackets == 1)

            await socket.enqueue(try sessionServerFrame(13, .object(["user_id": .string("3")])))
            try await waitForMappedSources(owner, count: 0)
            try await waitForPhase(owner, .ready)
            await socket.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("4"), "ssrc": voiceControlNumber(102), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(owner, count: 1)
            await udp.enqueue(try await authenticatedMediaPacket(ssrc: 102, sequence: 0, sender: sender))
            try await udp.waitForReadCount(4)
            let bPlayout = try await media.playout(ssrc: 102)
            let bPlayable = bPlayout?.encodedOpus == Data([0xf8, 0xff, 0xfe]) && bPlayout?.concealed == false

            await socket.enqueue(try sessionServerFrame(13, .object(["user_id": .string("4")])))
            try await waitForMappedSources(owner, count: 0)
            try await waitForPhase(owner, .ready)
            await socket.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("5"), "ssrc": voiceControlNumber(103), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(owner, count: 1)
            await udp.enqueue(try await authenticatedMediaPacket(ssrc: 103, sequence: 0, sender: sender))
            let cRequiresRejoin = try await !effectBeforeTermination({ try await udp.waitForReadCount(5) }, finished: finished)
            let phaseAfterExhaustion = await owner.snapshot().phase
            await owner.stop()
            let outcome = await run.result
            var failedWithRejoin = false
            if case .failure(let error) = outcome { failedWithRejoin = error as? VoiceSessionFailure == .rejoinRequired }
            #expect(bPlayable && cRequiresRejoin && failedWithRejoin && phaseAfterExhaustion != .ready)
            #expect(probe.hasOneFixedHistoryReason())
            #expect(await media.snapshot().closed)
            #expect(await udp.lifecycle().closed)
            #expect(clock.pendingSleepCount == 0)
            await sender.close()
        } catch {
            await owner.stop()
            _ = await run.result
            await sender.close()
            throw error
        }
    }

    /// A real Resume retains the same UDP reader, pipeline and authenticated SSRC history.
    /// The next distinct sender at the exact history cap still requires fresh key material.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func receiveHistoryExhaustionSurvivesResume() async throws {
        let tuple = credentials(), first = SessionTestSocket(try initialFrames())
        let second = SessionTestSocket([try hello(), try sessionServerFrame(9, .null)])
        let connector = SessionTestConnector([first, second]), udp = SessionTestDatagram(discovery())
        let backend = SessionTestE2EE(tuple.identity), clock = SessionTestClock()
        let probe = SessionControlEventProbe()
        let owner = try VoiceSession(credentials: tuple, webSocket: connector, makeDatagram: { _ in udp },
            e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50), maximumReceiveStreams: 1,
                maximumReceiveHistoryStreams: 1))
        let sender = try VoiceTransportCipher(mode: .aeadXChaCha20Poly1305RTPSize,
            key: Data((0..<32).map { UInt8($0) }))
        let run = Task {
            try await DiscordLog.$loggerFactory.withValue({ probe.makeLogger($0) }) { try await owner.run() }
        }
        defer { run.cancel() }
        do {
            try await probe.waitForAuthorized(1)
            let media = try #require(await owner.mediaPipeline())
            try await udp.waitForReadCount(2)
            await first.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("3"), "ssrc": voiceControlNumber(101), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(owner, count: 1)
            await udp.enqueue(try await authenticatedMediaPacket(ssrc: 101, sequence: 0, sender: sender))
            try await udp.waitForReadCount(3)
            await first.enqueue(try sessionServerFrame(13, .object(["user_id": .string("3")])))
            try await waitForMappedSources(owner, count: 0)
            try await probe.waitForAuthorized(2)

            await first.disconnect(code: 4015)
            try await clock.retry.wait()
            try clock.base.advance(by: .milliseconds(50))
            try await second.waitForRead(3)
            try await probe.waitForAuthorized(3)
            #expect(await owner.mediaPipeline() === media)
            #expect(await udp.lifecycle().closed == false)
            await second.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("4"), "ssrc": voiceControlNumber(102), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(owner, count: 1)
            await udp.enqueue(try await authenticatedMediaPacket(ssrc: 102, sequence: 0, sender: sender))
            await #expect(throws: VoiceSessionFailure.rejoinRequired) { try await run.value }
            #expect(await owner.snapshot().phase == .closed)
            #expect(await media.snapshot().closed)
            #expect(await connector.recorded().count == 2)
            #expect(await backend.lifecycle().authorizations == 3)
            #expect(await udp.lifecycle().closed)
            #expect(clock.base.pendingSleepCount == 0)
            await sender.close()
        } catch {
            await owner.stop()
            _ = await run.result
            await sender.close()
            throw error
        }
    }

    /// A terminal media-history failure retires the manager's only guild before Stop.
    /// The next guild authenticates under different transport key material and remains playable.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func mediaHistoryFailureFreesManagerSlotForFreshKey() async throws {
        let clock = ManualClock(), commands = SessionManagerCommandProbe()
        let first = SessionTestSocket(try initialFrames()), second = SessionTestSocket(try initialFrames(keyOffset: 64))
        let firstUDP = SessionTestDatagram(discovery()), secondUDP = SessionTestDatagram(discovery())
        let configuration = try VoiceSessionConfiguration(maximumReceiveStreams: 1,
            maximumReceiveHistoryStreams: 1)
        let manager = try VoiceManager(userID: UserID(rawValue: 2), clock: clock, maximumGuilds: 1,
            sendCommand: { await commands.record($0) }, makeSession: { credentials in
                if credentials.guildID == GuildID(rawValue: 1) {
                    return try VoiceSession(credentials: credentials, webSocket: SessionTestConnector([first]),
                        makeDatagram: { _ in firstUDP }, e2ee: SessionTestE2EE(credentials.identity),
                        clock: clock, configuration: configuration)
                }
                return try VoiceSession(credentials: credentials, webSocket: SessionTestConnector([second]),
                    makeDatagram: { _ in secondUDP }, e2ee: SessionTestE2EE(credentials.identity),
                    clock: clock, configuration: configuration)
            })
        let oldSender = try VoiceTransportCipher(mode: .aeadXChaCha20Poly1305RTPSize,
            key: Data((0..<32).map { UInt8($0) }))
        let freshSender = try VoiceTransportCipher(mode: .aeadXChaCha20Poly1305RTPSize,
            key: Data((64..<96).map { UInt8($0) }))
        do {
            let firstJoin = Task { try await manager.join(guildID: GuildID(rawValue: 1), channelID: ChannelID(rawValue: 3)) }
            try await commands.waitForCount(1)
            let firstGeneration = try #require(await manager.generation(guildID: GuildID(rawValue: 1)))
            try await manager.route(state: managedState(guild: 1, channel: 3, session: "first"),
                generation: firstGeneration)
            try await manager.route(server: managedServer(guild: 1, token: "first-token"),
                generation: firstGeneration)
            let firstOwner = try #require(try await firstJoin.value as? VoiceSession<ManualClock>)
            try await waitForPhase(firstOwner, .ready)
            try await firstUDP.waitForReadCount(2)
            await first.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("3"), "ssrc": voiceControlNumber(101), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(firstOwner, count: 1)
            await firstUDP.enqueue(try await authenticatedMediaPacket(ssrc: 101, sequence: 0, sender: oldSender))
            try await firstUDP.waitForReadCount(3)
            await first.enqueue(try sessionServerFrame(13, .object(["user_id": .string("3")])))
            try await waitForMappedSources(firstOwner, count: 0)
            try await waitForPhase(firstOwner, .ready)
            await first.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("4"), "ssrc": voiceControlNumber(102), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(firstOwner, count: 1)
            await firstUDP.enqueue(try await authenticatedMediaPacket(ssrc: 102, sequence: 0, sender: oldSender))
            try await commands.waitForCount(2)
            try await manager.leave(guildID: GuildID(rawValue: 1))
            let retired = await manager.snapshot()
            #expect(retired.retainedGuildCount == 0 && retired.retainedOperationCount == 0)
            #expect(retired.failedSessionCount == 1 && retired.completedSessionCount == 1)
            #expect(await firstOwner.snapshot().phase == .closed)
            #expect(await firstUDP.lifecycle().closed)

            let nextJoin = Task { try await manager.join(guildID: GuildID(rawValue: 2), channelID: ChannelID(rawValue: 5)) }
            try await commands.waitForCount(3)
            let nextGeneration = try #require(await manager.generation(guildID: GuildID(rawValue: 2)))
            try await manager.route(state: managedState(guild: 2, channel: 5, session: "second"),
                generation: nextGeneration)
            try await manager.route(server: managedServer(guild: 2, token: "second-token"),
                generation: nextGeneration)
            let nextOwner = try #require(try await nextJoin.value as? VoiceSession<ManualClock>)
            try await waitForPhase(nextOwner, .ready)
            let nextMedia = try #require(await nextOwner.mediaPipeline())
            try await secondUDP.waitForReadCount(2)
            await second.enqueue(try sessionServerFrame(5, .object([
                "user_id": .string("5"), "ssrc": voiceControlNumber(201), "speaking": voiceControlNumber(1)])))
            try await waitForMappedSources(nextOwner, count: 1)
            await secondUDP.enqueue(try await authenticatedMediaPacket(ssrc: 201, sequence: 0, sender: oldSender))
            try await secondUDP.waitForReadCount(3)
            #expect(await nextOwner.snapshot().rejectedDatagrams == 1)
            await secondUDP.enqueue(try await authenticatedMediaPacket(ssrc: 201, sequence: 0, sender: freshSender))
            try await secondUDP.waitForReadCount(4)
            #expect(try await nextMedia.playout(ssrc: 201)?.encodedOpus == Data([0xf8, 0xff, 0xfe]))
            #expect(await manager.snapshot().runningSessionCount == 1)
            let emitted = await commands.recorded()
            #expect(emitted.count == 3 && emitted[1].guildID == GuildID(rawValue: 1) && emitted[1].channelID == nil)
            await manager.stop()
            #expect(await secondUDP.lifecycle().closed)
            #expect(await manager.snapshot().retainedGuildCount == 0)
            #expect(clock.pendingSleepCount == 0)
            await oldSender.close(); await freshSender.close()
        } catch {
            await manager.stop()
            await oldSender.close(); await freshSender.close()
            throw error
        }
    }

    /// A held initial Speaking write cannot publish ready media or admit premature playback.
    /// The pending caller is released before shutdown so every injected owner is joined.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func readyAfterSpeakingAndAuthorization() async throws {
        let tuple = credentials(), writeEntered = TestBarrier()
        let releaseWrite = TestBarrier(onWaitScheduled: { writeEntered.open() })
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery())
        await socket.completeNextSpeakingWrite { try await releaseWrite.wait() }
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: SessionTestE2EE(tuple.identity), clock: ManualClock())
        let run = Task { try await owner.run() }
        defer { releaseWrite.open(); run.cancel() }
        try await writeEntered.wait()
        let ready = await owner.snapshot().phase == .ready
        let pipeline = await owner.mediaPipeline()
        let speakingWrites = await socket.recorded().0.filter { $0.opcode == 5 }.compactMap { frame -> JSONValue? in
            guard case .json(.object(let body)) = frame.payload else { return nil }
            return body["speaking"]
        }
        #expect(!ready && pipeline == nil && speakingWrites == [voiceControlNumber(1)])
        let premature = try PCMFrameStream()
        await #expect(throws: VoiceSessionFailure.unavailable) { try await owner.play(premature) }
        #expect(await owner.snapshot().isRunning)
        releaseWrite.open()
        let stillOpen = await owner.snapshot().phase != .closed
        if stillOpen {
            try await socket.waitForRead(4)
            try await waitForPhase(owner, .ready)
            #expect(await owner.snapshot().phase == .ready)
            #expect(await owner.mediaPipeline() != nil)
        }
        await owner.stop()
        if stillOpen { try await run.value } else { _ = await run.result }
    }

    /// An explicit Speaking off remains the user's intent through membership change and Resume.
    /// Receive may reauthorize, but neither transition silently starts a new outbound talkspurt.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func offSurvivesMembershipAndResume() async throws {
        let tuple = credentials(), first = SessionTestSocket(try initialFrames())
        let second = SessionTestSocket([try hello(), try sessionServerFrame(9, .null)])
        let clock = SessionTestClock(), udp = SessionTestDatagram(discovery())
        let backend = SessionTestE2EE(tuple.identity)
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([first, second]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50)))
        let run = Task { try await owner.run() }
        defer { run.cancel() }
        try await first.waitForRead(4)
        try await waitForPhase(owner, .ready)
        try await owner.setSpeaking(false)
        await first.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])])) )
        try await backend.waitForAuthorization(2)
        try await first.waitForRead(5)
        try await waitForPhase(owner, .ready)
        let media = try #require(await owner.mediaPipeline())
        let firstWrites = await first.recorded().0.filter { $0.opcode == 5 }.compactMap { frame -> JSONValue? in
            guard case .json(.object(let body)) = frame.payload else { return nil }
            return body["speaking"]
        }
        #expect(firstWrites == [voiceControlNumber(1), voiceControlNumber(0)])
        let afterMembership = await media.snapshot()
        #expect(afterMembership.authorized && !afterMembership.sendingAllowed)
        await first.disconnect(code: 4015)
        try await clock.retry.wait()
        #expect(await owner.mediaPipeline() == nil)
        await #expect(throws: VoiceSessionFailure.unavailable) { try await owner.setSpeaking(true) }
        try clock.base.advance(by: .milliseconds(50))
        try await backend.waitForAuthorization(3)
        try await second.waitForRead(3)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().phase == .ready)
        #expect(await owner.mediaPipeline() === media)
        let afterResume = await media.snapshot()
        #expect(afterResume.authorized && !afterResume.sendingAllowed)
        let resumedWrites = await second.recorded().0.filter { $0.opcode == 5 }.compactMap { frame -> JSONValue? in
            guard case .json(.object(let body)) = frame.payload else { return nil }
            return body["speaking"]
        }
        #expect(resumedWrites.allSatisfy { $0 != voiceControlNumber(1) })
        try await owner.setSpeaking(true)
        #expect(await media.snapshot().sendingAllowed)
        await owner.stop(); try await run.value
    }

    /// Characterizes a terminal reauthorization after healthy ACKs and a live media epoch.
    /// The scripted peer stays resumable, so only the backend's causal error may terminate it.
    /// - Parameter outcome: Closed, unknown and caller-cancelled backend controls.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [SessionAuthorizationOutcome.closed, .unknown, .cancelled])
    func terminalReauthorizationWithHealthyHeartbeats(outcome: SessionAuthorizationOutcome) async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .seconds(5), maximumReconnectAttempts: 0))
        let finished = TestBarrier()
        let run = Task { defer { finished.open() }; try await owner.run() }
        defer { run.cancel() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        try await clock.firstHeartbeat.wait()
        try clock.base.advance(by: .seconds(1))
        try await socket.waitForRead(5)
        try await clock.secondHeartbeat.wait()
        #expect(await socket.recorded().0.filter { $0.opcode == 3 }.count == 1)

        await backend.setAuthorizationOutcome(outcome)
        await socket.enqueue(try sessionServerFrame(13, .object(["user_id": .string("2")]), sequence: 4))
        try await backend.waitForAuthorizationAttempt(2)
        try clock.base.advance(by: .seconds(1))
        let progress = await withTaskGroup(of: ReauthorizationProgress.self) { group in
            group.addTask { try? await finished.wait(); return .terminated }
            group.addTask { try? await socket.waitForRead(7); return .acknowledgedAfterDisconnect }
            defer { group.cancelAll() }
            return await group.next()!
        }
        #expect(progress == .terminated)
        if progress != .terminated { await owner.stop() }
        let result = await run.result
        switch outcome {
        case .closed:
            if case .failure(let error) = result { #expect(error as? VoiceControlFailure == .closed) }
            else { Issue.record("Closed backend unexpectedly completed the voice session") }
        case .unknown:
            if case .failure(let error) = result { #expect(error as? SessionAuthorizationError == .unknown) }
            else { Issue.record("Unknown backend error unexpectedly completed the voice session") }
        case .cancelled:
            if case .failure(let error) = result { #expect(error is CancellationError) }
            else { Issue.record("Cancelled backend unexpectedly completed the voice session") }
        case .allow, .pending: Issue.record("Characterization requires a terminal backend outcome")
        }
        let media = await pipeline.snapshot()
        #expect(!media.authorized && !media.sendingAllowed && media.closed)
        #expect(await owner.snapshot().phase == .closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Temporary unavailable media remains suspended and can recover on a later authenticated control.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pendingReauthorizationCanRecover() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let backend = SessionTestE2EE(tuple.identity), udp = SessionTestDatagram(discovery())
        let clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        defer { run.cancel() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        await backend.setAuthorizationOutcome(.pending)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 4))
        try await socket.waitForRead(5)
        try await backend.waitForAuthorizationAttempt(2)
        try await waitForPhase(owner, .awaitingE2EE)
        let suspended = await pipeline.snapshot()
        #expect(!suspended.authorized && !suspended.sendingAllowed)
        await backend.setAuthorizationOutcome(.allow)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 5))
        try await socket.waitForRead(6)
        try await backend.waitForAuthorizationAttempt(3)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().phase == .ready)
        #expect(await pipeline.snapshot().authorized)
        await owner.stop(); try await run.value
        #expect(clock.pendingSleepCount == 0)
    }

    /// A later unavailable epoch expires without playback, even when controls repeat pending.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pendingReauthorizationWithoutPlaybackExpires() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .milliseconds(100)))
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        let priorSleeps = clock.handshakeSleepCount()
        await backend.setAuthorizationOutcome(.pending)
        for sequence in [UInt16(4), 5] {
            await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]),
                sequence: sequence))
        }
        try await socket.waitForRead(6)
        try await clock.waitForHandshakeSleep(priorSleeps + 1)
        #expect(clock.handshakeSleepCount() == priorSleeps + 1)
        let suspended = await pipeline.snapshot()
        #expect(!suspended.authorized && !suspended.sendingAllowed)
        try clock.base.advance(by: .milliseconds(100))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await run.value }
        #expect(await owner.snapshot().phase == .closed)
        #expect(await pipeline.snapshot().closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// A clock that cannot schedule the later deadline terminates instead of waiting forever.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func authorizationClockFailureIsTerminal() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .milliseconds(100)))
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let media = try #require(await owner.mediaPipeline())
        clock.failNextAuthorizationSleep()
        await backend.setAuthorizationOutcome(.pending)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 4))
        await #expect(throws: VoiceSessionFailure.unavailable) { try await run.value }
        #expect(await owner.snapshot().phase == .closed)
        let final = await media.snapshot()
        #expect(final.closed && !final.authorized && !final.sendingAllowed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Healthy heartbeat ACKs and repeated pending controls cannot restart the epoch budget.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func heartbeatACKDoesNotExtendPendingAuthorization() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .seconds(3)))
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let media = try #require(await owner.mediaPipeline())
        try await clock.waitForHeartbeatSleep(1)
        try clock.base.advance(by: .seconds(1))
        try await socket.waitForRead(5)
        let priorSleeps = clock.longHandshakeSleepCount()
        await backend.setAuthorizationOutcome(.pending)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 4))
        try await socket.waitForRead(6)
        try await clock.waitForLongHandshakeSleep(priorSleeps + 1)
        try await clock.waitForHeartbeatSleep(2)
        try clock.base.advance(by: .seconds(1))
        try await socket.waitForRead(7)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 5))
        try await socket.waitForRead(8)
        #expect(clock.longHandshakeSleepCount() == priorSleeps + 1)
        try await clock.waitForHeartbeatSleep(3)
        try clock.base.advance(by: .seconds(1))
        try await socket.waitForRead(9)
        #expect(await socket.recorded().0.filter { $0.opcode == 3 }.count == 3)
        #expect(!((await media.snapshot()).authorized))
        try await clock.waitForHeartbeatSleep(4)
        try clock.base.advance(by: .seconds(1))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await run.value }
        #expect(await owner.snapshot().phase == .closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Recovery joins the old sleeper; a new pending epoch keeps its own later deadline.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func staleAuthorizationExpiryCannotCloseNewEpoch() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames())
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let probe = SessionControlEventProbe()
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .milliseconds(100)))
        let run = Task {
            try await DiscordLog.$loggerFactory.withValue({ probe.makeLogger($0) }) { try await owner.run() }
        }
        try await socket.waitForRead(4)
        try await probe.waitForAuthorized(1)
        let priorSleeps = clock.handshakeSleepCount()
        await backend.setAuthorizationOutcome(.pending)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 4))
        try await socket.waitForRead(5)
        try await clock.waitForHandshakeSleep(priorSleeps + 1)
        try clock.base.advance(by: .milliseconds(50))
        await backend.setAuthorizationOutcome(.allow)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 5))
        try await socket.waitForRead(6)
        try await probe.waitForAuthorized(2)
        #expect(await owner.snapshot().phase == .ready)
        await backend.setAuthorizationOutcome(.pending)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 6))
        try await socket.waitForRead(7)
        try await clock.waitForHandshakeSleep(priorSleeps + 2)
        try clock.base.advance(by: .milliseconds(50))
        #expect(await owner.snapshot().phase == .awaitingE2EE)
        #expect(await owner.snapshot().isRunning)
        try clock.base.advance(by: .milliseconds(50))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await run.value }
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// A resumed socket owns a fresh expiry watcher and still bounds later pending membership.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pendingAuthorizationAfterResumeStillExpires() async throws {
        let tuple = credentials(), initial = SessionTestSocket(try initialFrames())
        let resumed = SessionTestSocket([try hello(), try sessionServerFrame(9, .null)])
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple,
            webSocket: SessionTestConnector([initial, resumed]), makeDatagram: { _ in udp },
            e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .milliseconds(100),
                retryDelay: .milliseconds(50)))
        let run = Task { try await owner.run() }
        try await initial.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        await initial.disconnect(code: 4015)
        try await clock.retry.wait()
        try clock.base.advance(by: .milliseconds(50))
        try await resumed.waitForRead(3)
        try await backend.waitForAuthorizationAttempt(2)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().phase == .ready)
        let priorSleeps = clock.handshakeSleepCount()
        await backend.setAuthorizationOutcome(.pending)
        await resumed.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 4))
        try await resumed.waitForRead(4)
        try await clock.waitForHandshakeSleep(priorSleeps + 1)
        try clock.base.advance(by: .milliseconds(100))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await run.value }
        #expect(await owner.snapshot().phase == .closed)
        #expect(await pipeline.snapshot().closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// A backend result released after its epoch expires cannot reopen retained media gates.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func lateAuthorizationSuccessAfterDeadlineStaysClosed() async throws {
        let tuple = credentials(), entered = TestBarrier(), release = TestBarrier()
        let backend = SessionTestE2EE(tuple.identity, beforeAuthorize: { count in
            if count == 2 { entered.open(); try? await release.wait() }
        })
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery())
        let clock = SessionTestClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .milliseconds(100)))
        let run = Task { try await owner.run() }
        defer { release.open(); run.cancel() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        let priorSleeps = clock.handshakeSleepCount()
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])]), sequence: 4))
        try await entered.wait()
        try await clock.waitForHandshakeSleep(priorSleeps + 1)
        try clock.base.advance(by: .milliseconds(100))
        release.open()
        await #expect(throws: TransportFailure.deadlineExceeded) { try await run.value }
        #expect(await owner.snapshot().phase == .closed)
        let closed = await pipeline.snapshot()
        #expect(closed.closed && !closed.authorized && !closed.sendingAllowed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// A rejected initial Speaking write leaves no published media or live owner after cleanup.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func speakingWriteFailureNeverPublishesMedia() async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity)
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery())
        await socket.completeNextSpeakingWrite { throw TransportFailure.scriptExhausted }
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: ManualClock())
        let run = Task { try await owner.run() }
        await #expect(throws: TransportFailure.scriptExhausted) { try await run.value }
        #expect(await owner.snapshot().phase == .closed)
        #expect(await owner.mediaPipeline() == nil)
        #expect(await socket.speakingWritePeak() == 1)
        #expect(await udp.lifecycle().closed)
        #expect(await backend.lifecycle().closes == 1)
    }

    /// An admitted play startup write failure closes the session before consuming source PCM.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func admittedPlaybackSpeakingWriteFailureClosesSession() async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity)
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: ManualClock())
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        await socket.completeNextSpeakingWrite { throw TransportFailure.scriptExhausted }
        let source = try PCMFrameStream()
        await #expect(throws: TransportFailure.scriptExhausted) { try await owner.play(source) }
        _ = await run.result
        #expect(await owner.snapshot().phase == .closed)
        #expect(await pipeline.snapshot().closed)
        #expect(await udp.sentDatagrams().count == 1)
        #expect(await udp.lifecycle().closed)
        #expect(await backend.lifecycle().closes == 1)
    }

    /// Stop invalidates a held first Speaking completion before it can publish gates or ready state.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func stopFencesHeldSpeakingCompletion() async throws {
        let tuple = credentials(), entered = TestBarrier()
        let release = TestBarrier(onWaitScheduled: { entered.open() })
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery())
        await socket.completeNextSpeakingWrite { await Task { try? await release.wait() }.value }
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: SessionTestE2EE(tuple.identity), clock: ManualClock())
        let run = Task { try await owner.run() }
        defer { release.open(); run.cancel() }
        try await entered.wait()
        await owner.stop()
        #expect(await owner.snapshot().phase == .closed)
        #expect(await owner.mediaPipeline() == nil)
        release.open()
        _ = await run.result
        #expect(await owner.snapshot().phase == .closed)
        #expect(await socket.speakingWritePeak() == 1)
        #expect(await udp.lifecycle().closed)
    }

    /// A held old on write cannot override off intent or race the renewed authorization writer.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func offDuringRenewalFencesObsoleteSpeakingCompletion() async throws {
        let tuple = credentials(), entered = TestBarrier()
        let release = TestBarrier(onWaitScheduled: { entered.open() })
        let socket = SessionTestSocket(try initialFrames()), backend = SessionTestE2EE(tuple.identity)
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: ManualClock())
        let run = Task { try await owner.run() }
        defer { release.open(); run.cancel() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        await socket.completeNextSpeakingWrite { await Task { try? await release.wait() }.value }
        let oldWrite = Task { try await owner.setSpeaking(true) }
        try await entered.wait()
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])])) )
        try await backend.waitForAuthorization(2)
        try await owner.setSpeaking(false)
        let suspended = await pipeline.snapshot()
        #expect(!suspended.authorized && !suspended.sendingAllowed)
        release.open()
        await #expect(throws: VoiceControlFailure.staleGeneration) { try await oldWrite.value }
        try await socket.waitForRead(5)
        try await waitForPhase(owner, .ready)
        let renewed = await pipeline.snapshot()
        #expect(renewed.authorized && !renewed.sendingAllowed)
        let writes = await socket.recorded().0.filter { $0.opcode == 5 }.compactMap { frame -> JSONValue? in
            guard case .json(.object(let body)) = frame.payload else { return nil }
            return body["speaking"]
        }
        #expect(writes == [voiceControlNumber(1), voiceControlNumber(1), voiceControlNumber(0)])
        #expect(await socket.speakingWritePeak() == 1)
        try await owner.setSpeaking(true)
        #expect(await pipeline.snapshot().sendingAllowed)
        await owner.stop(); try await run.value
    }

    /// Off intent during an in-flight ready-phase on write keeps the gate closed and serializes off.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func offDuringHeldSpeakingOnDoesNotReopenOutbound() async throws {
        let tuple = credentials(), entered = TestBarrier()
        let release = TestBarrier(onWaitScheduled: { entered.open() })
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery())
        let clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: SessionTestE2EE(tuple.identity), clock: clock)
        let run = Task { try await owner.run() }
        defer { release.open(); run.cancel() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        await socket.completeNextSpeakingWrite { await Task { try? await release.wait() }.value }
        let on = Task { try await owner.setSpeaking(true) }
        try await entered.wait()
        try await owner.setSpeaking(false)
        #expect(await pipeline.snapshot().sendingAllowed == false)
        release.open()
        try await on.value
        let writes = await socket.recorded().0.filter { $0.opcode == 5 }.compactMap { frame -> JSONValue? in
            guard case .json(.object(let body)) = frame.payload else { return nil }
            return body["speaking"]
        }
        #expect(writes == [voiceControlNumber(1), voiceControlNumber(1), voiceControlNumber(0)])
        #expect(await socket.speakingWritePeak() == 1)
        await #expect(throws: VoiceMediaPipelineError.unauthorized) {
            try await pipeline.sendOpus(Data([0xf8, 0xff, 0xfe]), context: .init(clock: clock))
        }
        await owner.stop(); try await run.value
    }

    /// A retained encoded pipeline is revoked before a membership backend can park on control work.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func retainedPipelineCannotSendDuringMembershipRenewal() async throws {
        let tuple = credentials(), entered = TestBarrier(), release = TestBarrier()
        let backend = SessionTestE2EE(tuple.identity, beforeReceive: { frame in
            if frame.opcode == 11 {
                entered.open()
                try? await release.wait()
            }
        })
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery())
        let clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        defer { release.open(); run.cancel() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])])) )
        try await entered.wait()
        // A retained session-managed reference cannot self-authorize through standalone gates.
        await pipeline.setAuthorized(true)
        await pipeline.setSendingAllowed(true)
        let suspended = await pipeline.snapshot()
        #expect(!suspended.authorized && !suspended.sendingAllowed)
        await #expect(throws: VoiceMediaPipelineError.unauthorized) {
            try await pipeline.sendOpus(Data([0xf8, 0xff, 0xfe]), context: .init(clock: clock))
        }
        #expect(await udp.sentDatagrams().count == 1)
        release.open()
        try await socket.waitForRead(5)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().phase == .ready)
        await owner.stop(); try await run.value
    }

    /// Sends entire replacement maps on one socket as soon as Gateway Ready is accepted.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func mediaSinkWantsReplacesWholeMapBeforeMediaAuthorization() async throws {
        let pair = credentials(), frames = try initialFrames()
        let socket = SessionTestSocket([frames[0]]), connector = SessionTestConnector([socket])
        let discoveryEntered = TestBarrier(), finishDiscovery = TestBarrier()
        let udp = SessionTestDatagram(discovery()), clock = SessionTestClock()
        let owner = try VoiceSession(credentials: pair, webSocket: connector, makeDatagram: { _ in
            discoveryEntered.open()
            try await finishDiscovery.wait()
            return udp
        }, e2ee: SessionTestE2EE(pair.identity), clock: clock,
            configuration: VoiceSessionConfiguration(maximumFrameBytes: 256))
        let run = Task { try await owner.run() }
        defer { finishDiscovery.open(); run.cancel() }

        let none = try VoiceMediaSinkWants(fallback: 0)
        try await socket.waitForRead(2)
        await #expect(throws: VoiceSessionFailure.unavailable) { try await owner.setMediaSinkWants(none) }
        #expect(await socket.recorded().0.map(\.opcode) == [0])

        await socket.enqueue(frames[1])
        try await discoveryEntered.wait()
        #expect(await owner.snapshot().phase == .awaitingProtocolSelection)
        #expect(await owner.mediaPipeline() == nil)
        let oversized = try VoiceMediaSinkWants(fallback: 100, overrides: Dictionary(
            uniqueKeysWithValues: (0..<100).map { (UInt32($0), 100) }))
        await #expect(throws: JSONValueError.maximumBytesExceeded) { try await owner.setMediaSinkWants(oversized) }
        #expect(await socket.recorded().0.map(\.opcode) == [0])

        let allowOnly = try VoiceMediaSinkWants(fallback: 0, overrides: [2: 100, 42: 100])
        let denyOne = try VoiceMediaSinkWants(fallback: 100, overrides: [7: 0])
        let all = try VoiceMediaSinkWants(fallback: 100)
        for selection in [allowOnly, denyOne, none, all, all] {
            try await owner.setMediaSinkWants(selection)
        }
        let selections = await socket.recorded().0.dropFirst()
        #expect(selections.map(\.opcode) == [15, 15, 15, 15, 15])
        #expect(selections.map(\.payload) == [
            .json(.object(["any": voiceControlNumber(0), "2": voiceControlNumber(100), "42": voiceControlNumber(100)])),
            .json(.object(["any": voiceControlNumber(100), "7": voiceControlNumber(0)])),
            .json(.object(["any": voiceControlNumber(0)])),
            .json(.object(["any": voiceControlNumber(100)])),
            .json(.object(["any": voiceControlNumber(100)])),
        ])
        #expect(await connector.recorded().count == 1)

        await socket.enqueue(frames[2])
        finishDiscovery.open()
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        #expect(await owner.mediaPipeline() != nil)
        await owner.stop()
        try await run.value
    }

    /// Rejects overlap and pre-cancellation, then releases admission after adapter cancellation or failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func mediaSinkWantsReleasesOneWriteReservation() async throws {
        let pair = credentials(), socket = SessionTestSocket(try initialFrames())
        let connector = SessionTestConnector([socket]), clock = SessionTestClock()
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: pair, webSocket: connector, makeDatagram: { _ in udp },
            e2ee: SessionTestE2EE(pair.identity), clock: clock)
        let run = Task { try await owner.run() }
        defer { run.cancel() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let selection = try VoiceMediaSinkWants(fallback: 0)

        let alreadyCancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await owner.setMediaSinkWants(selection)
        }
        await #expect(throws: CancellationError.self) { try await alreadyCancelled.value }
        let startupOpcodes = await socket.recorded().0.map(\.opcode)
        #expect(startupOpcodes == [0, 1, 5])

        let writeEntered = TestBarrier()
        let finishWrite = TestBarrier(onWaitScheduled: { writeEntered.open() })
        await socket.completeNextSelectionWrite { try await finishWrite.wait() }
        let writing = Task { try await owner.setMediaSinkWants(selection) }
        defer { writing.cancel(); finishWrite.open() }
        try await writeEntered.wait()
        await #expect(throws: VoiceSessionFailure.unavailable) { try await owner.setMediaSinkWants(selection) }
        #expect(await socket.recorded().0.filter { $0.opcode == 15 }.count == 1)
        writing.cancel()
        await #expect(throws: CancellationError.self) { try await writing.value }

        await socket.completeNextSelectionWrite { throw TransportFailure.deadlineExceeded }
        await #expect(throws: TransportFailure.deadlineExceeded) { try await owner.setMediaSinkWants(selection) }
        #expect(await socket.recorded().0.filter { $0.opcode == 15 }.count == 2)
        try await owner.setMediaSinkWants(selection)
        #expect(await socket.recorded().0.filter { $0.opcode == 15 }.count == 3)
        #expect(await connector.recorded().count == 1)

        let terminalEntered = TestBarrier()
        let terminalGate = TestBarrier(onWaitScheduled: { terminalEntered.open() })
        await socket.completeNextSelectionWrite { try await terminalGate.wait() }
        let closing = Task { try await owner.setMediaSinkWants(selection) }
        defer { closing.cancel(); terminalGate.open() }
        try await terminalEntered.wait()
        await owner.stop()
        terminalGate.open()
        await #expect(throws: VoiceControlFailure.closed) { try await closing.value }
        try await run.value
        await #expect(throws: VoiceControlFailure.closed) { try await owner.setMediaSinkWants(selection) }
        #expect(await socket.recorded().0.filter { $0.opcode == 15 }.count == 4)
    }

    /// Rejects fresh selection during reconnect while the previous socket still accepts writes.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func mediaSinkWantsRejectsRetiringSocketWithNoWriteInFlight() async throws {
        let closeEntered = TestBarrier()
        let finishClose = TestBarrier(onWaitScheduled: { closeEntered.open() })
        let pair = credentials(), frames = try initialFrames()
        let first = SessionTestSocket(frames, reconnectCloseGate: finishClose)
        let second = SessionTestSocket([frames[0], try sessionServerFrame(9, .null)])
        let connector = SessionTestConnector([first, second]), clock = SessionTestClock()
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: pair, webSocket: connector, makeDatagram: { _ in udp },
            e2ee: SessionTestE2EE(pair.identity), clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50)))
        let run = Task { try await owner.run() }
        defer { finishClose.open(); run.cancel() }
        try await first.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let selection = try VoiceMediaSinkWants(fallback: 0)
        try await owner.setMediaSinkWants(selection)

        // The read path observes loss while the old send path stays open until the supervisor closes it.
        await first.failReceive(.closed)
        try await closeEntered.wait()
        let (sentBefore, physicalCloses, reconnectCloses) = await first.recorded()
        #expect(await owner.snapshot().phase == .reconnecting)
        #expect(sentBefore.map(\.opcode) == [0, 1, 5, 15])
        #expect(physicalCloses == 0 && reconnectCloses == 1)
        await #expect(throws: VoiceSessionFailure.unavailable) { try await owner.setMediaSinkWants(selection) }
        #expect(await first.recorded().0 == sentBefore)
        #expect(await connector.recorded().count == 1)

        finishClose.open()
        try await clock.retry.wait()
        try clock.base.advance(by: .milliseconds(50))
        try await second.waitForRead(3)
        try await waitForPhase(owner, .ready)
        #expect(await second.recorded().0.map(\.opcode) == [7, 5])
        await owner.stop()
        try await run.value
    }

    /// Fences a late old-socket completion and permits only caller-driven reapplication after Resumed.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func mediaSinkWantsResumeUsesOnlyTheCurrentSocket() async throws {
        let pair = credentials(), frames = try initialFrames()
        let first = SessionTestSocket(frames)
        let second = SessionTestSocket([frames[0]])
        let connector = SessionTestConnector([first, second]), clock = SessionTestClock()
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: pair, webSocket: connector, makeDatagram: { _ in udp },
            e2ee: SessionTestE2EE(pair.identity), clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50)))
        let run = Task { try await owner.run() }
        defer { run.cancel() }
        try await first.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let pipeline = try #require(await owner.mediaPipeline())
        let selection = try VoiceMediaSinkWants(fallback: 0, overrides: [42: 100])
        try await owner.setMediaSinkWants(selection)
        await first.enqueue(try sessionServerFrame(15, .string("opaque fixture"), sequence: 37))
        try await first.waitForRead(5)

        let writeEntered = TestBarrier()
        let releaseWrite = TestBarrier(onWaitScheduled: { writeEntered.open() })
        await first.completeNextSelectionWrite {
            // The admitted adapter write can complete successfully after its socket is retired.
            try await releaseWrite.wait()
        }
        let oldWrite = Task { try await owner.setMediaSinkWants(selection) }
        defer { oldWrite.cancel(); releaseWrite.open() }
        try await writeEntered.wait()

        await first.disconnect(code: 4015)
        try await clock.retry.wait()
        try clock.base.advance(by: .milliseconds(50))
        try await second.waitForSend(7)
        releaseWrite.open()
        await #expect(throws: VoiceControlFailure.staleGeneration) { try await oldWrite.value }
        await #expect(throws: VoiceSessionFailure.unavailable) { try await owner.setMediaSinkWants(selection) }
        let resume = try #require(await second.recorded().0.first)
        guard case .json(.object(let fields)) = resume.payload else {
            Issue.record("Expected the normal JSON Resume payload"); return
        }
        #expect(fields["seq_ack"] == voiceControlNumber(37))
        #expect(await second.recorded().0.map(\.opcode) == [7])

        await second.enqueue(try sessionServerFrame(9, .null))
        try await second.waitForRead(3)
        try await waitForPhase(owner, .ready)
        #expect(await owner.mediaPipeline() === pipeline)
        #expect(await second.recorded().0.map(\.opcode) == [7, 5])
        try await owner.setMediaSinkWants(selection)
        #expect(await first.recorded().0.map(\.opcode) == [0, 1, 5, 15, 15])
        #expect(await second.recorded().0.map(\.opcode) == [7, 5, 15])
        #expect(await second.recorded().0.last?.payload == .json(.object([
            "any": voiceControlNumber(0), "42": voiceControlNumber(100),
        ])))
        #expect(await connector.recorded().count == 2)
        await owner.stop()
        try await run.value
    }

    /// Discards selection on a same-actor fresh Identify after ownership lost before Select Protocol.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func mediaSinkWantsFreshIdentifyStartsAtDefault() async throws {
        let pair = credentials(), frames = try initialFrames()
        let first = SessionTestSocket(Array(frames.prefix(2)), acknowledge: false)
        let second = SessionTestSocket([frames[0]])
        let connector = SessionTestConnector([first, second]), clock = SessionTestClock()
        let discoveryEntered = TestBarrier(), finishDiscovery = TestBarrier()
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: pair, webSocket: connector, makeDatagram: { _ in
            discoveryEntered.open()
            try await finishDiscovery.wait()
            return udp
        }, e2ee: SessionTestE2EE(pair.identity), clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50)))
        let run = Task { try await owner.run() }
        defer { run.cancel(); finishDiscovery.open() }
        try await discoveryEntered.wait()
        try await clock.firstHeartbeat.wait()
        let selection = try VoiceMediaSinkWants(fallback: 0)
        try await owner.setMediaSinkWants(selection)
        try clock.base.advance(by: .seconds(1))
        try await first.waitForSend(3)
        try await clock.secondHeartbeat.wait()
        try clock.base.advance(by: .seconds(1))
        try await clock.retry.wait()
        finishDiscovery.open()
        try clock.base.advance(by: .milliseconds(50))
        try await second.waitForRead(2)

        #expect(await first.recorded().0.map(\.opcode) == [0, 15, 3])
        #expect(await second.recorded().0.map(\.opcode) == [0])
        await #expect(throws: VoiceSessionFailure.unavailable) { try await owner.setMediaSinkWants(selection) }
        await second.enqueue(frames[1])
        await second.enqueue(frames[2])
        try await second.waitForRead(4)
        try await waitForPhase(owner, .ready)
        #expect(await second.recorded().0.map(\.opcode) == [0, 1, 5])
        await owner.stop()
        try await run.value
    }

    /// Routes one paired set of synthetic Gateway credentials to the manager's current routing fence.
    /// - Parameters:
    ///   - manager: Manager that emitted its join or move command for the fixture guild.
    ///   - channel: Requested channel and suffix for this pair's session and token.
    /// - Throws: Missing generation, invalid fixture data or failed manager routing.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func supplyManagedSelectionCredentials(_ manager: VoiceManager<SessionTestClock>,
                                                    channel: UInt64) async throws {
        let guild = GuildID(rawValue: 1)
        let generation = try #require(await manager.generation(guildID: guild))
        let state = try VoiceState(data: JSONValue.object([
            "guild_id": .string("1"), "user_id": .string("2"), "channel_id": .string(String(channel)),
            "session_id": .string("session-\(channel)"), "deaf": .bool(false), "mute": .bool(false),
            "self_deaf": .bool(false), "self_mute": .bool(false), "self_video": .bool(false),
            "suppress": .bool(false), "request_to_speak_timestamp": .null,
        ]).serialized())
        let server = try GatewayVoiceServerUpdate(data: JSONValue.object([
            "guild_id": .string("1"), "token": .string("token-\(channel)"), "endpoint": .string("voice.discord.media"),
        ]).serialized())
        try await manager.route(server: server, generation: generation)
        try await manager.route(state: state, generation: generation)
    }

    /// A real manager-owned concrete session exposes selection and releases it across a move.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func mediaSinkWantsUsesTheSupervisedJoinOwner() async throws {
        let frames = try initialFrames(), clock = SessionTestClock()
        let first = SessionTestSocket(frames), second = SessionTestSocket(frames)
        let firstUDP = SessionTestDatagram(discovery()), secondUDP = SessionTestDatagram(discovery())
        let initial = ChannelID(rawValue: 3), replacement = ChannelID(rawValue: 4)
        let joinCommand = TestBarrier(), moveCommand = TestBarrier()
        let manager = try VoiceManager(userID: UserID(rawValue: 2), clock: clock, maximumGuilds: 1,
            sendCommand: { command in
                if command.channelID == initial { joinCommand.open() }
                if command.channelID == replacement { moveCommand.open() }
            }, makeSession: { pair in
                let isInitial = pair.channelID == initial
                let socket = isInitial ? first : second, udp = isInitial ? firstUDP : secondUDP
                return try VoiceSession(credentials: pair, webSocket: SessionTestConnector([socket]),
                    makeDatagram: { _ in udp }, e2ee: SessionTestE2EE(pair.identity), clock: clock)
            })
        let guild = GuildID(rawValue: 1)
        let joining = Task { try await manager.join(guildID: guild, channelID: initial) }
        defer { joining.cancel() }
        try await joinCommand.wait()
        try await supplyManagedSelectionCredentials(manager, channel: 3)
        let old = try #require(try await joining.value as? VoiceSession<SessionTestClock>)
        try await first.waitForRead(4)
        try await waitForPhase(old, .ready)
        let selection = try VoiceMediaSinkWants(fallback: 0)
        try await old.setMediaSinkWants(selection)

        let moving = Task { try await manager.move(guildID: guild, channelID: replacement) }
        defer { moving.cancel() }
        try await moveCommand.wait()
        try await supplyManagedSelectionCredentials(manager, channel: 4)
        let new = try #require(try await moving.value as? VoiceSession<SessionTestClock>)
        try await second.waitForRead(4)
        try await waitForPhase(new, .ready)
        #expect(old.identity != new.identity)
        #expect(await old.snapshot().phase == .closed)
        await #expect(throws: VoiceControlFailure.closed) { try await old.setMediaSinkWants(selection) }
        #expect(await first.recorded().0.map(\.opcode) == [0, 1, 5, 15])
        #expect(await second.recorded().0.map(\.opcode) == [0, 1, 5])
        await manager.stop()
        #expect(await manager.snapshot().completedSessionCount == 2)
    }

    /// Missing ACK exhausts the explicit retry budget; READY's bogus interval never drives timers.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func missedHeartbeatACKTerminates() async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames(), acknowledge: false)
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(maximumReconnectAttempts: 0))
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4); try await clock.firstHeartbeat.wait()
        try clock.base.advance(by: .seconds(1))
        try await socket.waitForSend(3); try await clock.secondHeartbeat.wait()
        try clock.base.advance(by: .seconds(1))
        await #expect(throws: VoiceSessionFailure.retryExhausted) { try await run.value }
        #expect(await owner.snapshot().phase == .closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Both Hello forms preserve v8 Identify, Resume and heartbeat framing across socket generations.
    /// The native-style UDP reader, pipeline and RTP/AEAD counters survive, with DAVE reauthorization.
    /// - Parameters:
    ///   - initialAdvertisesVersion: Whether the initial peer confirms the requested v8.
    ///   - replacementAdvertisesVersion: Whether the replacement peer independently confirms v8.
    /// - Throws: Unexpected fixture, protocol or joined session failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1)), arguments: [false, true], [false, true])
    func bufferedResumeKeepsMatchedIdentity(initialAdvertisesVersion: Bool, replacementAdvertisesVersion: Bool) async throws {
        let tuple = credentials()
        let first = SessionTestSocket(try initialFrames(helloVersion: initialAdvertisesVersion ? 8 : nil))
        let second = SessionTestSocket([try hello(version: replacementAdvertisesVersion ? 8 : nil),
                                       try sessionServerFrame(9, .null)])
        let connector = SessionTestConnector([first, second]), clock = SessionTestClock()
        let backend = SessionTestE2EE(tuple.identity), udp = SessionTestDatagram(discovery())
        let probe = SessionControlEventProbe()
        let owner = try VoiceSession(credentials: tuple, webSocket: connector, makeDatagram: { _ in udp },
            e2ee: backend, clock: clock, configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50)))
        let run = Task {
            try await DiscordLog.$loggerFactory.withValue({ probe.makeLogger($0) }) { try await owner.run() }
        }
        defer { run.cancel() }
        try await first.waitForRead(4)
        try await probe.waitForAuthorized(1)
        try await clock.firstHeartbeat.wait()
        try await udp.mediaReadStarted.wait()
        let originalMedia = try #require(await owner.mediaPipeline())
        let firstFrames = await first.recorded().0
        #expect(firstFrames.map(\.opcode) == [0, 1, 5])
        let identify = try #require(firstFrames.first)
        #expect(identify.payload == .json(.object([
            "server_id": .string("1"), "user_id": .string("2"), "session_id": .string("synthetic-session"),
            "token": .string("synthetic-token"), "max_dave_protocol_version": voiceControlNumber(1)])))
        try await originalMedia.sendOpus(Data([0xf8, 0xff, 0xfe]), context: TransportContext(clock: clock))
        await first.disconnect(code: 4015)
        try await clock.retry.wait()
        #expect(await owner.mediaPipeline() == nil)
        #expect(await originalMedia.snapshot().authorized == false)
        try clock.base.advance(by: .milliseconds(50))
        try await second.waitForRead(3)
        try await probe.waitForAuthorized(2)
        let snapshot = await owner.snapshot()
        #expect(snapshot.phase == .ready && snapshot.reconnectAttempts == 1)
        let secondFrames = await second.recorded().0
        #expect(secondFrames.map(\.opcode) == [7, 5])
        let resume = try #require(secondFrames.first)
        #expect(resume.payload == .json(.object([
            "server_id": .string("1"), "session_id": .string("synthetic-session"), "token": .string("synthetic-token"),
            "seq_ack": voiceControlNumber(0)])))
        #expect(await connector.recorded().map(\.url.absoluteString) == Array(repeating: "wss://voice.discord.media:443/?v=8", count: 2))
        let e2ee = await backend.lifecycle()
        #expect(e2ee.startedVersions == [1] && e2ee.authorizations == 2)
        #expect(await first.recorded().2 == 1)
        let resumedMedia = try #require(await owner.mediaPipeline())
        #expect(resumedMedia === originalMedia)
        #expect(await udp.lifecycle().closed == false)
        #expect(await udp.lifecycle().cancelledReads == 0)
        try await resumedMedia.sendOpus(Data([0xf8, 0xff, 0xfe]), context: TransportContext(clock: clock))
        let sent = await udp.sentDatagrams()
        try #require(sent.count == 3)
        let beforeResume = try RTPPacket(bytes: sent[1].bytes), afterResume = try RTPPacket(bytes: sent[2].bytes)
        #expect(beforeResume.sequence == 0 && afterResume.sequence == 1)
        #expect(beforeResume.timestamp == 0)
        // The retained first anchor includes the scripted 50 ms reconnect delay.
        #expect(afterResume.timestamp == 2_400)
        #expect(sent[1].bytes.suffix(4) == Data([0, 0, 0, 0]))
        #expect(sent[2].bytes.suffix(4) == Data([0, 0, 0, 1]))
        try await clock.secondHeartbeat.wait()
        try clock.base.advance(by: .seconds(1))
        // The scripted peer echoes the nonce; the next read follows successful ACK reduction.
        try await second.waitForRead(4)
        let heartbeat = try #require(await second.recorded().0.last)
        #expect(heartbeat.opcode == 3)
        #expect(heartbeat.payload == .json(.object(["t": voiceControlNumber(1), "seq_ack": voiceControlNumber(0)])))
        await owner.stop(); try await run.value
        #expect(await udp.lifecycle().closed)
        #expect(await backend.lifecycle().closes == 1)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Losing the socket after Select Protocol requires a new join without reselecting or spending retries.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func interruptedProtocolSelectionRequiresFreshJoin() async throws {
        let tuple = credentials(), socket = SessionTestSocket(Array(try initialFrames().dropLast()))
        let connector = SessionTestConnector([socket]), clock = ManualClock()
        let backend = SessionTestE2EE(tuple.identity), udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(3)
        try await socket.waitForSend(1)
        #expect(await owner.snapshot().phase == .awaitingSessionDescription)
        #expect(await socket.recorded().0.map(\.opcode) == [0, 1])
        await socket.disconnect(code: 4015)
        await #expect(throws: VoiceSessionFailure.rejoinRequired) { try await run.value }
        #expect(await connector.recorded().count == 1)
        #expect(await owner.snapshot().reconnectAttempts == 0)
        #expect(await owner.snapshot().phase == .closed)
        #expect(await socket.recorded().0.map(\.opcode) == [0, 1])
        #expect(await udp.lifecycle().closed)
        #expect(await backend.recorded().0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Continuous PCM survives real socket EOF and authenticated key-transition revocation without replay.
    /// A second frame is deliberately parked in pacing while authorization changes; that consumed
    /// frame is dropped, and a third frame uses the retained pipeline with a fresh pacing origin.
    /// - Parameter socketLoss: True exercises Resume; false exercises a typed participant/key suspension.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func pcmPlaybackSurvivesMediaReauthorization(socketLoss: Bool) async throws {
        let tuple = credentials(), first = SessionTestSocket(try initialFrames())
        let second = SessionTestSocket([try sessionServerFrame(8, .object(["heartbeat_interval": voiceControlNumber(1_000)])),
                                       try sessionServerFrame(9, .null)])
        let connector = SessionTestConnector([first, second]), clock = SessionTestClock()
        let sendInstants = Mutex<[Duration]>([])
        let resumedAuthorizationEntered = TestBarrier()
        let releaseResumedAuthorization = TestBarrier(onWaitScheduled: { resumedAuthorizationEntered.open() })
        let backend = SessionTestE2EE(tuple.identity, beforeAuthorize: { count in
            if socketLoss && count == 2 {
                try? await releaseResumedAuthorization.wait()
            }
        })
        defer { releaseResumedAuthorization.open() }
        let udp = SessionTestDatagram(discovery(), onAcceptedSend: { _ in
            sendInstants.withLock { $0.append(clock.now.offset) }
        })
        let owner = try VoiceSession(credentials: tuple, webSocket: connector, makeDatagram: { _ in udp },
            e2ee: backend, clock: clock, configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50)))
        let run = Task { try await owner.run() }
        try await first.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let originalMedia = try #require(await owner.mediaPipeline())
        let stream = try PCMFrameStream()
        let buffer = try PCMBuffer(format: PCMFormat(sampleRate: 48_000, channelCount: 2),
                                   samples: Array(repeating: 0.1, count: 1_920))
        for _ in 0..<2 { try await stream.write(buffer) }
        let playback = Task { try await owner.play(stream) }
        do {
            // One frame was sent; the second owns the pending 20ms pacing wait.
            try await clock.waitForMediaSleep(1)
            #expect(await originalMedia.snapshot().sentPackets == 1)
            if socketLoss {
                await first.disconnect(code: 4015)
                try await clock.retry.wait()
                try clock.base.advance(by: .milliseconds(20))
                // The invalidated frame was dropped and playback now waits for real reauthorization.
                try await clock.waitForMediaSleep(2)
                try clock.base.advance(by: .milliseconds(30))
                try await second.waitForRead(3)
                try await resumedAuthorizationEntered.wait()
                #expect(await owner.snapshot().phase != .ready)
                #expect((await udp.sentDatagrams()).count < 3)
                #expect(!(await originalMedia.snapshot()).authorized)
                releaseResumedAuthorization.open()
                try await backend.waitForAuthorization(2)
                try await waitForPhase(owner, .ready)
                try await stream.write(buffer)
                try await advanceReauthorizedPlayback(udp, clock: clock, startingSleepCount: 3)
            } else {
                await first.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])])) )
                try await first.waitForRead(5)
                try await backend.waitForAuthorization(2)
                try await waitForPhase(owner, .ready)
                try await stream.write(buffer)
                try clock.base.advance(by: .milliseconds(20))
                try await advanceReauthorizedPlayback(udp, clock: clock, startingSleepCount: 2)
            }
            let currentMedia = try #require(await owner.mediaPipeline())
            #expect(currentMedia === originalMedia)
            #expect(await owner.snapshot().phase == .ready)
            #expect(await owner.snapshot().reconnectAttempts == (socketLoss ? 1 : 0))
            #expect(await originalMedia.snapshot().sentPackets == 2)
            let sent = await udp.sentDatagrams()
            try #require(sent.count == 3)
            let firstPacket = try RTPPacket(bytes: sent[1].bytes), nextPacket = try RTPPacket(bytes: sent[2].bytes)
            #expect(firstPacket.sequence == 0 && nextPacket.sequence == 1)
            #expect(firstPacket.timestamp == 0)
            let instants = sendInstants.withLock { $0 }
            try #require(instants.count == 3)
            let elapsed = instants[2] - instants[1]
            let components = elapsed.components
            let elapsedMilliseconds = components.seconds * 1_000 + components.attoseconds / 1_000_000_000_000_000
            #expect(elapsed == .milliseconds(elapsedMilliseconds))
            #expect((20...110).contains(elapsedMilliseconds))
            #expect(nextPacket.timestamp == UInt32((elapsedMilliseconds * 48 / 120) * 120))
            #expect(sent[1].bytes.suffix(4) == Data([0, 0, 0, 0]))
            #expect(sent[2].bytes.suffix(4) == Data([0, 0, 0, 1]))
            #expect(await udp.lifecycle().cancelledReads == 0)
            if socketLoss { #expect(await second.recorded().0.first?.opcode == 7) }
            await owner.stop()
            await #expect(throws: CancellationError.self) { try await playback.value }
            try await run.value
            #expect(await backend.recorded().0)
            #expect(await udp.lifecycle().closed)
            #expect(clock.base.pendingSleepCount == 0)
        } catch {
            releaseResumedAuthorization.open()
            playback.cancel()
            await owner.stop()
            _ = await playback.result
            _ = await run.result
            throw error
        }
    }

    /// A stalled active playback renewal honors its finite budget and caller cancellation.
    /// The original negotiation timer is joined by first readiness. A frame supplied only after the
    /// authenticated membership revoke cannot dispatch during the pending epoch.
    /// - Parameter deadlineExpires: True advances the full readiness budget; false cancels its caller.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func pcmReauthorizationWaitIsBounded(deadlineExpires: Bool) async throws {
        let tuple = credentials(), socket = SessionTestSocket(try initialFrames()), clock = SessionTestClock()
        let backend = SessionTestE2EE(tuple.identity), udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .milliseconds(100)))
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let media = try #require(await owner.mediaPipeline())
        let stream = try PCMFrameStream()
        let buffer = try PCMBuffer(format: PCMFormat(sampleRate: 48_000, channelCount: 2),
                                   samples: Array(repeating: 0.1, count: 1_920))
        let readStarted = TestBarrier()
        let playback = Task { try await owner.play(SessionWaitingPCMSource(stream: stream, readStarted: readStarted)) }
        try await readStarted.wait()
        await backend.setMediaAvailable(false)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("3")])])) )
        try await socket.waitForRead(5)
        try await stream.write(buffer)
        try await clock.waitForMediaSleep(1)
        let suspended = await media.snapshot()
        #expect(!suspended.authorized && !suspended.sendingAllowed && suspended.sentPackets == 0)
        if deadlineExpires {
            try clock.base.advance(by: .milliseconds(100))
            let playbackResult = await playback.result, runResult = await run.result
            var deadlineObserved = false
            if case .failure(let error) = playbackResult,
               error as? TransportFailure == .deadlineExceeded { deadlineObserved = true }
            if case .failure(let error) = runResult,
               error as? TransportFailure == .deadlineExceeded { deadlineObserved = true }
            #expect(deadlineObserved)
        } else {
            playback.cancel()
            await #expect(throws: CancellationError.self) { try await playback.value }
            try await run.value
        }
        #expect(await owner.snapshot().phase == .closed)
        #expect(await media.snapshot().closed)
        #expect(await udp.sentDatagrams().count == 1)
        #expect(await udp.lifecycle().closed)
        #expect(await backend.recorded().0)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Early external-sender bytes remain bounded and reach E2EE only after Session Description.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func earlyDAVEControlIsDeliveredAfterNegotiation() async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity)
        var frames = try initialFrames()
        frames.insert(.binary(Data([0, 1, 25, 0xab, 0xcd])), at: 1)
        let socket = SessionTestSocket(frames), udp = SessionTestDatagram(discovery()), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(5)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().phase == .ready)
        #expect(await backend.recorded().1 == [25])
        await owner.stop(); try await run.value
        #expect(clock.pendingSleepCount == 0)
    }

    /// A live scripted socket receives opcode 27 after negotiation. A zero-command
    /// result from the E2EE backend restores Voice readiness for the same session.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func emptyProposalBatchResponseRestoresVoiceReadiness() async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity)
        let frames = try initialFrames() + [.binary(Data([0, 1, 27, 0, 0]))]
        let socket = SessionTestSocket(frames), udp = SessionTestDatagram(discovery()), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(frames.count + 1)
        // The socket reader can advance before the FIFO worker applies opcode 27.
        // Its second backend authorization proves that zero-command effect finished.
        try await backend.waitForAuthorization(2)
        try await waitForPhase(owner, .ready)
        #expect(await backend.recorded().1 == [27])
        #expect(await owner.snapshot().phase == .ready)
        await owner.stop()
        try await run.value
        #expect(clock.pendingSleepCount == 0)
    }

    /// A late pre-negotiation participant removal cannot restore queued controls after stop.
    /// The admitted backend removal and cleanup share an explicit gate. The session first
    /// reaches closed, then the removal returns success; numeric control count/bytes must
    /// remain zero when the supervised run and backend cleanup have both completed.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func stopDuringEarlyRemovalDoesNotRestorePendingControls() async throws {
        let tuple = credentials(), started = TestBarrier(), release = TestBarrier()
        let backend = SessionTestE2EE(tuple.identity, beforeRemoval: { _ in
            started.open()
            await Task { try? await release.wait() }.value
        })
        var frames = try initialFrames()
        frames.insert(try sessionServerFrame(13, .object(["user_id": .string("99")])), at: 1)
        let socket = SessionTestSocket(frames), udp = SessionTestDatagram(discovery()), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await started.wait()
        let stop = Task { await owner.stop() }
        while await owner.snapshot().phase != .closed { try Task.checkCancellation(); await Task.yield() }
        release.open()
        await stop.value
        try await run.value
        let snapshot = await owner.snapshot()
        #expect(snapshot.phase == .closed && !snapshot.isRunning)
        #expect(snapshot.pendingControlCount == 0 && snapshot.pendingControlBytes == 0)
        #expect(snapshot.mappedSources == 0 && !snapshot.hasDatagramTransport)
        #expect(await backend.recorded().0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Heartbeat ACKs must clear debt while a separate FIFO effect waits for UDP discovery.
    /// Three observed heartbeat writes prove that the first two immediate ACKs were processed.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func timelyACKDuringDiscovery() async throws {
        let tuple = credentials(), clock = SessionTestClock()
        let socket = SessionTestSocket(Array(try initialFrames().prefix(2)), ackSequence: 0)
        let connector = SessionTestConnector([socket]), udp = SessionTestDatagram(nil)
        let finished = TestBarrier(), probe = SessionControlEventProbe()
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { _ in udp }, e2ee: SessionTestE2EE(tuple.identity), clock: clock,
            configuration: VoiceSessionConfiguration(maximumReconnectAttempts: 0))
        let run = Task {
            defer { finished.open() }
            try await DiscordLog.$loggerFactory.withValue({ probe.makeLogger($0) }) { try await owner.run() }
        }
        defer { run.cancel() }
        try await udp.mediaReadStarted.wait()
        try await clock.waitForHeartbeatSleep(1)
        try clock.base.advance(by: .seconds(1))
        try await socket.waitForHeartbeatWrite(1)
        try await probe.waitForACK(1)
        try await clock.waitForHeartbeatSleep(2)
        try clock.base.advance(by: .seconds(1))
        let second = try await effectBeforeTermination({ try await probe.waitForACK(2) }, finished: finished)
        if second {
            try await clock.waitForHeartbeatSleep(3)
            try clock.base.advance(by: .seconds(1))
            _ = try await effectBeforeTermination({ try await socket.waitForHeartbeatWrite(3) }, finished: finished)
        }
        let acksProcessed = probe.processedACKCount()
        let attempts = await connector.recorded().count
        #expect(acksProcessed >= 2 && attempts == 1)
        let acknowledgements = await socket.recorded().0.filter { $0.opcode == 3 }.compactMap { frame -> JSONValue? in
            guard case .json(.object(let body)) = frame.payload else { return nil }
            return body["seq_ack"]
        }
        #expect(acknowledgements == Array(repeating: voiceControlNumber(-1), count: 3))
        await owner.stop()
        _ = await run.result
        #expect(await udp.lifecycle().closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// A pre-selection ACK loss must retire partial UDP before a new Ready source is installed.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func freshIdentifyClearsPartialUDP() async throws {
        let tuple = credentials(), clock = SessionTestClock(), finished = TestBarrier()
        let first = SessionTestSocket(Array(try initialFrames().prefix(2)), acknowledge: false)
        let second = SessionTestSocket(try initialFrames(ssrc: 77))
        let connector = SessionTestConnector([first, second])
        let oldUDP = SessionTestDatagram(nil), newUDP = SessionTestDatagram(discovery(ssrc: 77))
        let factory = SessionTestDatagramFactory([oldUDP, newUDP])
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { try await factory.make($0) }, e2ee: SessionTestE2EE(tuple.identity), clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50), maximumReconnectAttempts: 1))
        let run = Task { defer { finished.open() }; try await owner.run() }
        defer { run.cancel() }
        try await oldUDP.mediaReadStarted.wait()
        try await clock.waitForHeartbeatSleep(1)
        try clock.base.advance(by: .seconds(1))
        try await first.waitForHeartbeatWrite(1)
        try await clock.waitForHeartbeatSleep(2)
        try clock.base.advance(by: .seconds(1))
        try await clock.retry.wait()
        // This old-attempt ACK cannot alter the fresh Identify's control authority.
        await first.enqueue(try sessionServerFrame(6, .object(["t": voiceControlNumber(1)]), sequence: 1))
        try clock.base.advance(by: .milliseconds(50))
        let selected = try await effectBeforeTermination({ try await second.waitForSend(1) }, finished: finished)
        if selected {
            await owner.stop()
            try await run.value
        } else {
            let result = await run.result
            guard case .failure(let error) = result else { Issue.record("Fresh Identify ended without selection"); return }
            #expect((error as? VoiceControlFailure) != .invalidTransition)
        }
        #expect(await oldUDP.lifecycle().closed)
        #expect(await factory.creationCount() == 2)
        #expect(await newUDP.sentDatagrams().first?.bytes == VoiceDiscovery.request(ssrc: 77))
        #expect(await connector.recorded().count == 2)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// A held discovery owns one active frame; the sole reader cannot retain a 33rd control.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func controlQueueOverflowDuringDiscovery() async throws {
        let tuple = credentials(), clock = ManualClock()
        let socket = SessionTestSocket(Array(try initialFrames().prefix(2)))
        let udp = SessionTestDatagram(nil), backend = SessionTestE2EE(tuple.identity)
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(maximumFrameBytes: 512))
        let run = Task { try await owner.run() }
        try await udp.mediaReadStarted.wait()
        for value in 0..<32 {
            await socket.enqueue(try sessionServerFrame(240, .object(["value": voiceControlNumber(value)]),
                sequence: UInt16(value)))
        }
        await #expect(throws: VoiceControlFailure.controlQueueCapacityExceeded) { try await run.value }
        #expect(await socket.concurrentReadCount() == 0)
        #expect(await udp.lifecycle().closed)
        #expect(await backend.lifecycle().closes == 1)
        #expect(clock.pendingSleepCount == 0)
    }

    /// A wrong ACK nonce fails the exact attempt while discovery is still held.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func wrongACKDuringDiscoveryFailsClosed() async throws {
        let tuple = credentials(), clock = SessionTestClock()
        let socket = SessionTestSocket(Array(try initialFrames().prefix(2)), acknowledge: false)
        let udp = SessionTestDatagram(nil), backend = SessionTestE2EE(tuple.identity)
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await udp.mediaReadStarted.wait()
        try await clock.waitForHeartbeatSleep(1)
        try clock.base.advance(by: .seconds(1))
        try await socket.waitForHeartbeatWrite(1)
        await socket.enqueue(try sessionServerFrame(6, .object(["t": voiceControlNumber(99)]), sequence: 0))
        await #expect(throws: VoiceControlFailure.invalidHeartbeatACK) { try await run.value }
        #expect(await socket.concurrentReadCount() == 0)
        #expect(await udp.lifecycle().closed)
        #expect(await backend.lifecycle().closes == 1)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// A late ACK held across the missed-deadline decision cannot change its retryable cause.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func lateACKAfterMissedDeadlineKeepsFreshIdentify() async throws {
        let tuple = credentials(), clock = SessionTestClock(), finished = TestBarrier()
        let ackEntered = TestBarrier(), releaseACK = TestBarrier()
        let probe = SessionControlEventProbe()
        let first = SessionTestSocket(Array(try initialFrames().prefix(2)))
        await first.completeNextACKRead {
            ackEntered.open()
            await Task { try? await releaseACK.wait() }.value
        }
        let second = SessionTestSocket(try initialFrames(ssrc: 77))
        let connector = SessionTestConnector([first, second])
        let oldUDP = SessionTestDatagram(nil), freshUDP = SessionTestDatagram(discovery(ssrc: 77))
        let factory = SessionTestDatagramFactory([oldUDP, freshUDP])
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { try await factory.make($0) }, e2ee: SessionTestE2EE(tuple.identity), clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50), maximumReconnectAttempts: 1))
        let run = Task {
            defer { finished.open() }
            try await DiscordLog.$loggerFactory.withValue({ probe.makeLogger($0) }) { try await owner.run() }
        }
        defer { run.cancel(); releaseACK.open() }
        try await oldUDP.mediaReadStarted.wait()
        try await clock.waitForHeartbeatSleep(1)
        try clock.base.advance(by: .seconds(1))
        try await first.waitForHeartbeatWrite(1)
        try await ackEntered.wait()
        try await clock.waitForHeartbeatSleep(2)
        try clock.base.advance(by: .seconds(1))
        try await probe.decided.wait()
        releaseACK.open()
        try await clock.waitForRetrySleep(1)
        try clock.base.advance(by: .milliseconds(50))
        let selected = try await effectBeforeTermination({ try await second.waitForSend(1) }, finished: finished)
        #expect(selected)
        await owner.stop()
        _ = await run.result
        #expect(await oldUDP.lifecycle().closed)
        #expect(await factory.creationCount() == 2)
        #expect(await connector.recorded().count == 2)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Two pre-selection losses each discard their partial UDP owner before a third Identify.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func repeatedFreshIdentifyReleasesPartialUDP() async throws {
        let tuple = credentials(), clock = SessionTestClock(), finished = TestBarrier()
        let first = SessionTestSocket(Array(try initialFrames().prefix(2)), acknowledge: false)
        let second = SessionTestSocket(Array(try initialFrames(ssrc: 77).prefix(2)), acknowledge: false)
        let third = SessionTestSocket(try initialFrames(ssrc: 99))
        let connector = SessionTestConnector([first, second, third])
        let oldA = SessionTestDatagram(nil), oldB = SessionTestDatagram(nil)
        let current = SessionTestDatagram(discovery(ssrc: 99))
        let factory = SessionTestDatagramFactory([oldA, oldB, current])
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { try await factory.make($0) }, e2ee: SessionTestE2EE(tuple.identity), clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50), maximumReconnectAttempts: 2))
        let run = Task { defer { finished.open() }; try await owner.run() }
        defer { run.cancel() }
        for (index, pair) in [(first, oldA), (second, oldB)].enumerated() {
            try await pair.1.mediaReadStarted.wait()
            let firstSleep = index * 2 + 1
            try await clock.waitForHeartbeatSleep(firstSleep)
            try clock.base.advance(by: .seconds(1))
            try await pair.0.waitForHeartbeatWrite(1)
            try await clock.waitForHeartbeatSleep(firstSleep + 1)
            try clock.base.advance(by: .seconds(1))
            try await clock.waitForRetrySleep(index + 1)
            try clock.base.advance(by: .milliseconds(50))
        }
        let selected = try await effectBeforeTermination({ try await third.waitForSend(1) }, finished: finished)
        #expect(selected)
        await owner.stop()
        _ = await run.result
        let firstClosed = await oldA.lifecycle().closed, secondClosed = await oldB.lifecycle().closed
        #expect(firstClosed && secondClosed)
        #expect(await current.sentDatagrams().first?.bytes == VoiceDiscovery.request(ssrc: 99))
        #expect(await factory.creationCount() == 3)
        #expect(await connector.recorded().count == 3)
        let firstOverlaps = await first.concurrentReadCount()
        let secondOverlaps = await second.concurrentReadCount()
        let thirdOverlaps = await third.concurrentReadCount()
        #expect(firstOverlaps + secondOverlaps + thirdOverlaps == 0)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Stop during partial-UDP or old-socket close cannot schedule a successor retry sleeper.
    /// - Parameter stage: Held physical UDP close or held resumable WebSocket close.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1)), arguments: ["udpClose", "socketClose"])
    func stopDuringRetryCleanupPreventsNewAttempt(stage: String) async throws {
        let tuple = credentials(), entered = TestBarrier(), release = TestBarrier()
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let socketGate = TestBarrier(onWaitScheduled: { entered.open() })
        let first = SessionTestSocket(Array(try initialFrames().prefix(2)), acknowledge: false,
            reconnectCloseGate: stage == "socketClose" ? socketGate : nil)
        let second = SessionTestSocket(try initialFrames(ssrc: 77))
        let connector = SessionTestConnector([first, second])
        let closeGate: (@Sendable () async -> Void)?
        if stage == "udpClose" {
            closeGate = { entered.open(); await Task { try? await release.wait() }.value }
        } else { closeGate = nil }
        let oldUDP = SessionTestDatagram(nil, beforeClose: closeGate)
        let freshUDP = SessionTestDatagram(discovery(ssrc: 77))
        let factory = SessionTestDatagramFactory([oldUDP, freshUDP])
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { try await factory.make($0) }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50), maximumReconnectAttempts: 1))
        let run = Task { try await owner.run() }
        defer { run.cancel(); release.open(); socketGate.open() }
        try await oldUDP.mediaReadStarted.wait()
        try await clock.waitForHeartbeatSleep(1)
        try clock.base.advance(by: .seconds(1))
        try await first.waitForHeartbeatWrite(1)
        try await clock.waitForHeartbeatSleep(2)
        try clock.base.advance(by: .seconds(1))
        try await entered.wait()
        let stopping = Task { await owner.stop() }
        try await backend.closeStarted.wait()
        release.open(); socketGate.open()
        await stopping.value
        _ = await run.result
        #expect(clock.retrySleepCount() == 0)
        #expect(await connector.recorded().count == 1)
        #expect(await factory.creationCount() == 1)
        #expect(await oldUDP.lifecycle().closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Stop during an awaited peer-close lookup returns normally without classifying closed state as rejoin.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func stopDuringPeerCloseClassificationReturnsNormally() async throws {
        let tuple = credentials(), entered = TestBarrier(), release = TestBarrier()
        let clock = SessionTestClock(), backend = SessionTestE2EE(tuple.identity)
        let socket = SessionTestSocket(try initialFrames(), beforePeerCloseCode: {
            entered.open(); await Task { try? await release.wait() }.value
        })
        let connector = SessionTestConnector([socket]), udp = SessionTestDatagram(discovery())
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50)))
        let run = Task { try await owner.run() }
        defer { run.cancel(); release.open() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        await socket.disconnect(code: 4015)
        try await entered.wait()
        let stopping = Task { await owner.stop() }
        try await backend.closeStarted.wait()
        release.open()
        await stopping.value
        try await run.value
        #expect(clock.retrySleepCount() == 0)
        #expect(await connector.recorded().count == 1)
        #expect(await udp.lifecycle().closed)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Stop joins every pre-selection discovery stage without retaining a stale UDP socket.
    /// - Parameter stage: Factory return, request send, reply wait, peer validation,
    ///   Select Protocol write or deferred local binding.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1)), arguments: ["factory", "request", "reply", "peer", "select", "bind"])
    func stopDuringDiscoveryStageJoinsOwners(stage: String) async throws {
        let tuple = credentials(), entered = TestBarrier(), release = TestBarrier()
        let socket = SessionTestSocket(try initialFrames()), clock = ManualClock()
        let sendGate: (@Sendable (Datagram) async -> Void)?
        if stage == "request" {
            sendGate = { _ in entered.open(); await Task { try? await release.wait() }.value }
        } else { sendGate = nil }
        let replyGate: (@Sendable (Datagram?) async -> Void)?
        if stage == "peer" {
            replyGate = { _ in entered.open(); await Task { try? await release.wait() }.value }
        } else { replyGate = nil }
        let udp = SessionTestDatagram(stage == "reply" ? nil : discovery(),
            beforeSend: sendGate, beforeReceiveCompletion: replyGate)
        let bindGate: (@Sendable (UserID) async -> Void)?
        if stage == "bind" {
            bindGate = { user in
                if user == tuple.userID { entered.open(); await Task { try? await release.wait() }.value }
            }
        } else { bindGate = nil }
        let backend = SessionTestE2EE(tuple.identity, beforeBind: bindGate)
        if stage == "select" {
            await socket.completeNextProtocolWrite { entered.open(); await Task { try? await release.wait() }.value }
        }
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in
                if stage == "factory" { entered.open(); await Task { try? await release.wait() }.value }
                return udp
            }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        defer { run.cancel(); release.open() }
        if stage == "reply" { try await udp.mediaReadStarted.wait() }
        else { try await entered.wait() }
        let stopping = Task { await owner.stop() }
        try await backend.closeStarted.wait()
        #expect(await owner.snapshot().phase == .closed)
        release.open()
        await stopping.value
        _ = await run.result
        #expect(await udp.lifecycle().closed)
        #expect(await socket.concurrentReadCount() == 0)
        #expect(await backend.lifecycle().closes == 1)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Discovery refuses a correctly formatted response from an unexpected UDP peer and closes all owners.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func discoveryRejectsUnexpectedPeer() async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket(try initialFrames())
        let udp = SessionTestDatagram(discovery(wrongPeer: true)), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        await #expect(throws: VoiceControlFailure.invalidPayload) { try await owner.run() }
        #expect(await backend.recorded().0)
        #expect(await owner.snapshot().phase == .closed)
        #expect(await socket.recorded().0.map(\.opcode) == [0])
        #expect(clock.pendingSleepCount == 0)
    }

    /// Session-invalidating/kick/rate/call-termination codes never consume a reconnect attempt.
    /// - Parameter code: Current documented terminal numeric peer code.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [1002, 4006, 4014, 4021, 4022])
    func terminalPeerCloseRequiresFreshJoin(code: Int) async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket(try initialFrames())
        let udp = SessionTestDatagram(discovery()), clock = ManualClock(), connector = SessionTestConnector([socket])
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let media = try #require(await owner.mediaPipeline())
        await socket.disconnect(code: code)
        await #expect(throws: VoiceSessionFailure.peerClosed(code)) { try await run.value }
        #expect(await connector.recorded().count == 1)
        #expect(await owner.snapshot().reconnectAttempts == 0)
        #expect(await media.snapshot().closed)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Speaking associations and participant controls update bounded source state without a rejoin.
    /// - Parameter maximumMediaBytes: Tiny or default aggregate budget; registration must honor either.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [128, 4_194_304])
    func participantMembershipUpdatesRouting(maximumMediaBytes: Int) async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket(try initialFrames())
        let udp = SessionTestDatagram(discovery()), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(maximumMediaBytes: maximumMediaBytes))
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        await socket.enqueue(try sessionServerFrame(5, .object(["user_id": .string("99"), "ssrc": voiceControlNumber(77),
                                                              "speaking": voiceControlNumber(1)])))
        try await socket.waitForRead(5)
        try await waitForMappedSources(owner, count: 1)
        #expect(await owner.snapshot().mappedSources == 1)
        await socket.enqueue(try sessionServerFrame(11, .object(["user_ids": .array([.string("2"), .string("99")])]), sequence: 1))
        try await socket.waitForRead(6)
        try await backend.waitForAuthorization(2)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().phase == .ready)
        await socket.enqueue(try sessionServerFrame(13, .object(["user_id": .string("99")]), sequence: 2))
        try await socket.waitForRead(7)
        try await waitForMappedSources(owner, count: 0)
        try await backend.waitForAuthorization(3)
        try await waitForPhase(owner, .ready)
        #expect(await owner.snapshot().mappedSources == 0)
        #expect(await backend.recorded().1 == [11, 13])
        await owner.stop(); try await run.value
        #expect(clock.pendingSleepCount == 0)
    }

    /// Terminal stop fences a successful late SSRC binding before source metadata can return.
    /// The backend's admitted remote binding waits independently of cancellation, and its
    /// close joins that hook. Releasing it after the session reaches closed must leave both
    /// session source diagnostics and the old media stream table empty.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func stopDuringParticipantBindingDoesNotRestoreSources() async throws {
        let tuple = credentials(), started = TestBarrier(), release = TestBarrier()
        let backend = SessionTestE2EE(tuple.identity, beforeBind: { userID in
            if userID.rawValue == 99 {
                started.open()
                await Task { try? await release.wait() }.value
            }
        })
        let socket = SessionTestSocket(try initialFrames()), udp = SessionTestDatagram(discovery()), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let media = try #require(await owner.mediaPipeline())
        await socket.enqueue(try sessionServerFrame(5, .object([
            "user_id": .string("99"), "ssrc": voiceControlNumber(77), "speaking": voiceControlNumber(1)])))
        try await started.wait()
        let stop = Task { await owner.stop() }
        while await owner.snapshot().phase != .closed { try Task.checkCancellation(); await Task.yield() }
        release.open()
        await stop.value
        try await run.value
        let snapshot = await owner.snapshot(), mediaSnapshot = await media.snapshot()
        #expect(snapshot.phase == .closed && snapshot.mappedSources == 0 && !snapshot.isRunning)
        #expect(mediaSnapshot.closed && mediaSnapshot.receiveStreamCount == 0)
        #expect(await backend.recorded().0)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Playback cancellation/source disappearance close session ownership without real device access.
    /// - Parameter sourceFailure: Whether an injected unplug-style source error replaces cancellation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func playbackCancellationAndSourceFailure(sourceFailure: Bool) async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket(try initialFrames())
        let udp = SessionTestDatagram(discovery()), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let stream = try PCMFrameStream()
        let playback = Task {
            if sourceFailure { try await owner.play(SessionFailingPCMSource()) }
            else { try await owner.play(stream) }
        }
        // The first Speaking came from readiness; the source failure/cancellation itself
        // remains valid even if it arrives before the playback task is scheduled.
        if !sourceFailure { playback.cancel() }
        if sourceFailure {
            await #expect(throws: VoiceManagerFailure.disconnected) { try await playback.value }
        } else {
            await #expect(throws: CancellationError.self) { try await playback.value }
        }
        try await run.value
        #expect(await backend.recorded().0)
        #expect(await owner.snapshot().phase == .closed)
        #expect(clock.pendingSleepCount == 0)
    }

    /// Session-owned stop/disconnect cancels a parked PCM source even when the play caller stays active.
    /// - Parameter cancelRun: True cancels the supervised run; false explicitly stops the session.
    /// The source gate proves playback reached iteration. Cleanup must finish and release its sole
    /// stream reader without externally cancelling playback or manufacturing a final PCM frame.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func terminalCleanupCancelsOwnedPlayback(cancelRun: Bool) async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket(try initialFrames())
        let udp = SessionTestDatagram(discovery()), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let stream = try PCMFrameStream(), started = TestBarrier()
        let playback = Task { try await owner.play(SessionWaitingPCMSource(stream: stream, readStarted: started)) }
        try await started.wait()
        if cancelRun { run.cancel() } else { await owner.stop() }
        await #expect(throws: CancellationError.self) { try await playback.value }
        if cancelRun { await #expect(throws: CancellationError.self) { try await run.value } }
        else { try await run.value }
        let source = await stream.snapshot()
        #expect(source.isFinished && !source.hasPendingReader && source.accountedBytes == 0)
        #expect(await backend.recorded().0)
        #expect(await owner.snapshot().phase == .closed)
        #expect(clock.pendingSleepCount == 0)
    }

    /// A finite PCM source sends its frame and five secure silence packets, then clears Speaking.
    /// Each explicit 20ms clock advance follows an observed pacing wait, with no timing sleeps.
    /// Receive admission remains available and a later explicit talkspurt
    /// can reopen outbound media without replacing the session or counter authorities.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func finitePlaybackTerminatesSpeakingAndCanRestart() async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket(try initialFrames())
        let udp = SessionTestDatagram(discovery()), clock = SessionTestClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        let media = try #require(await owner.mediaPipeline())
        let stream = try PCMFrameStream()
        try await stream.write(PCMBuffer(format: PCMFormat(sampleRate: 48_000, channelCount: 2),
                                         samples: Array(repeating: 0.1, count: 1_920)))
        await stream.finish()
        try clock.base.advance(by: .milliseconds(200))
        let playback = Task { try await owner.play(stream) }
        for count in 1...5 {
            try await clock.waitForMediaSleep(count)
            try clock.base.advance(by: .milliseconds(20))
        }
        try await playback.value
        let finished = await media.snapshot()
        #expect(finished.sentPackets == 6 && finished.authorized && !finished.sendingAllowed && !finished.closed)
        let controls = await socket.recorded().0
        let last = try #require(controls.last)
        guard case .json(.object(let fields)) = last.payload else { Issue.record("Speaking must be JSON"); return }
        #expect(last.opcode == 5 && fields["speaking"] == voiceControlNumber(0))
        await #expect(throws: VoiceMediaPipelineError.unauthorized) {
            try await media.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: .init(clock: clock))
        }
        try await owner.setSpeaking(true)
        try await media.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: .init(clock: clock))
        #expect(await media.snapshot().sentPackets == 7)
        await owner.stop(); try await run.value
        #expect(await backend.recorded().0)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Cancelling before HELLO releases the finite receive deadline and closes the acquired socket.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func cancellationDuringHelloRead() async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket([]), clock = ManualClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
            makeDatagram: { _ in throw TransportFailure.scriptExhausted }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(1)
        run.cancel()
        await #expect(throws: CancellationError.self) { try await run.value }
        #expect(await backend.recorded().0)
        #expect(await socket.recorded().1 == 1)
        #expect(clock.pendingSleepCount == 0)
    }

    /// A stalled encrypted handshake retains its first deadline error even when the cancelled
    /// receive subsequently reports local protocol-error closure 1002. No resume, plaintext
    /// authorization or media send occurs, and all structured children/resources finish.
    /// - Throws: Unexpected synthetic setup, clock or session failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func handshakeDeadlineSurvivesLocalProtocolErrorCleanup() async throws {
        let tuple = credentials()
        let backend = SessionTestE2EE(tuple.identity, authorizesMedia: false)
        let socket = SessionTestSocket(try initialFrames(), cancellationCloseCode: 1002)
        let connector = SessionTestConnector([socket]), udp = SessionTestDatagram(discovery())
        let clock = SessionTestClock()
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock,
            configuration: VoiceSessionConfiguration(handshakeTimeout: .milliseconds(100)))
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await clock.shortHandshake.wait()
        try await waitForPhase(owner, .awaitingE2EE)
        #expect(await owner.snapshot().phase == .awaitingE2EE)
        #expect(await owner.mediaPipeline() == nil)
        try clock.base.advance(by: .milliseconds(100))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await run.value }
        #expect(await socket.peerCloseCode() == 1002)
        #expect(await connector.recorded().count == 1)
        let final = await owner.snapshot()
        #expect(final.phase == .closed && !final.isRunning && !final.hasDatagramTransport)
        #expect(final.reconnectAttempts == 0 && final.pendingControlCount == 0)
        #expect(await backend.recorded().0)
        #expect(await udp.lifecycle().closed)
        #expect(await udp.sentDatagrams().count == 1)
        #expect(clock.base.pendingSleepCount == 0)
    }

    /// Adapter validation/capacity failures stay terminal and never create broken resume loops.
    /// - Parameter failure: Explicit bounded adapter error distinct from socket closure/loss.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [TransportFailure.invalidLimit, .concurrentRead, .chunkTooLarge(limit: 256, actual: 257)])
    func adapterValidationErrorsAreNotRetried(failure: TransportFailure) async throws {
        let tuple = credentials(), backend = SessionTestE2EE(tuple.identity), socket = SessionTestSocket(try initialFrames(), cancellationCloseCode: 1002)
        let udp = SessionTestDatagram(discovery()), clock = ManualClock(), connector = SessionTestConnector([socket])
        let owner = try VoiceSession(credentials: tuple, webSocket: connector,
            makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
        let run = Task { try await owner.run() }
        try await socket.waitForRead(4)
        try await waitForPhase(owner, .ready)
        await socket.failReceive(failure)
        await #expect(throws: failure) { try await run.value }
        #expect(await connector.recorded().count == 1)
        #expect(await owner.snapshot().reconnectAttempts == 0)
        #expect(await backend.recorded().0)
        #expect(clock.pendingSleepCount == 0)
    }
}

extension VoiceSessionTests {
    /// Captures explicit supervised lifetime and media readiness without logging voice credentials,
    /// discovery addresses, session identifiers, key arrays or per-frame media payloads.
    /// - Throws: Unexpected valid synthetic handshake or cleanup errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func structuredLoggingTracksReadinessWithoutCredentials() async throws {
        let recorder = LogRecorder()
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let tuple = credentials()
            let socket = SessionTestSocket(try initialFrames())
            let connector = SessionTestConnector([socket])
            let backend = SessionTestE2EE(tuple.identity)
            let clock = SessionTestClock()
            let udp = SessionTestDatagram(discovery())
            let owner = try VoiceSession(credentials: tuple, webSocket: connector, makeDatagram: { _ in udp }, e2ee: backend, clock: clock)
            #expect(recorder.entries.isEmpty)
            let run = Task { try await owner.run() }
            try await socket.waitForRead(4)
            try await waitForPhase(owner, .ready)
            // Readiness is published before the post-timer diagnostic; wait for
            // that observable log before Stop can suppress the final message.
            while !recorder.entries.contains(where: { $0.metadata["dk.event"] == .string("voice.media.authorized") }) {
                try Task.checkCancellation()
                await Task.yield()
            }
            #expect(await owner.snapshot().phase == .ready)
            await owner.stop()
            try await run.value
        }
        let entries = recorder.entries.filter { $0.label == "discordkit.voice.session" }
        #expect(entries.contains { $0.level == .info && $0.metadata["dk.event"] == "voice.session.running" })
        #expect(entries.contains { $0.level == .debug && $0.metadata["dk.event"] == "voice.discovery.completed" })
        #expect(entries.contains { $0.level == .info && $0.metadata["dk.event"] == "voice.media.authorized" })
        #expect(entries.contains { $0.level == .info && $0.metadata["dk.event"] == "voice.session.stopped" })
        let rendered = entries.map { $0.message + String(describing: $0.metadata) }.joined()
        for secret in ["synthetic-session", "synthetic-token", "voice.discord.media", "127.0.0.1", "secret_key"] {
            #expect(!rendered.contains(secret))
        }
        let timeline = entries.compactMap { $0.metadata["dk.event"]?.description }
        let ordered = ["voice.session.run.started", "voice.session.admitted", "voice.connection.opening",
                       "voice.connection.opened", "voice.hello.waiting", "voice.discovery.started",
                       "voice.discovery.transport.acquired", "voice.discovery.reply.validated",
                       "voice.discovery.completed", "voice.media.configuring", "voice.e2ee.starting",
                       "voice.media.authorized", "voice.session.cleanup.media", "voice.session.cleanup.crypto",
                       "voice.session.cleanup.transport", "voice.session.cleanup.completed", "voice.session.run.completed"]
        var cursor = timeline.startIndex
        for event in ordered {
            let index = try #require(timeline[cursor...].firstIndex(of: event))
            cursor = timeline.index(after: index)
        }
        #expect(entries.contains { $0.level == .trace && $0.metadata["dk.maximum_receive_streams"]?.description == "64" })
        #expect(entries.contains { $0.metadata["dk.phase"] == "awaiting_e2ee" })
        let runStart = try #require(entries.first { $0.metadata["dk.event"] == "voice.session.run.started" })
        let runTrace = try #require(runStart.metadata["dk.trace_id"])
        #expect(entries.filter { $0.metadata["dk.event"] != "voice.session.cleanup.shared" }.allSatisfy { $0.metadata["dk.trace_id"] == runTrace || $0.metadata["dk.event"] == "voice.session.closing" })
        #expect(entries.allSatisfy { $0.metadata["dk.module"] == "voice" })
    }
}

extension VoiceSessionTests {
    /// An advertised bad version closes the current generation before any handshake command or retry.
    /// - Parameters:
    ///   - version: Exact JSON spelling and its expected fixed diagnostic category.
    ///   - reconnecting: True to first establish a working session and lose its socket.
    /// - Throws: Unexpected fixture, resource or diagnostic errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1)), arguments: [
        ("7", "incompatible_version"), ("9", "incompatible_version"),
        ("null", "malformed_version"), (#""8""#, "malformed_version"), ("true", "malformed_version"),
        ("[]", "malformed_version"), ("{}", "malformed_version"), ("0", "malformed_version"),
        ("-1", "malformed_version"), ("8.0", "malformed_version"), ("8e0", "malformed_version"),
        ("65536", "malformed_version")
    ], [false, true])
    func rejectsAdvertisedHelloVersion(version: (String, String), reconnecting: Bool) async throws {
        let (wireVersion, reason) = version
        let recorder = LogRecorder()
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let tuple = credentials()
            let first = SessionTestSocket(try initialFrames(helloVersion: 8))
            let rejectedHello = WebSocketMessage.text(#"{"op":8,"seq":555,"d":{"heartbeat_interval":1000,"v":\#(wireVersion),"private-voice-control":true}}"#)
            // End an erroneous extra read/open promptly so a regression cannot stall the fixture.
            let unexpectedControl = WebSocketMessage.text(#"{"op":0,"d":null}"#)
            let rejected = SessionTestSocket([rejectedHello, unexpectedControl])
            let spare = SessionTestSocket([unexpectedControl])
            let connector = SessionTestConnector(reconnecting ? [first, rejected, spare] : [rejected, spare])
            let backend = SessionTestE2EE(tuple.identity), udp = SessionTestDatagram(discovery())
            let clock = SessionTestClock(), datagramOpens = Mutex(0)
            let owner = try VoiceSession(credentials: tuple, webSocket: connector, makeDatagram: { _ in
                datagramOpens.withLock { $0 += 1 }
                return udp
            }, e2ee: backend, clock: clock,
                configuration: VoiceSessionConfiguration(retryDelay: .milliseconds(50), maximumReconnectAttempts: 2))
            let run = Task { try await owner.run() }
            defer { run.cancel() }
            var media: VoiceMediaPipeline<SessionTestClock>?
            if reconnecting {
                try await first.waitForRead(4)
                try await udp.mediaReadStarted.wait()
                try await waitForPhase(owner, .ready)
                let readyMedia = try #require(await owner.mediaPipeline())
                media = readyMedia
                await first.disconnect(code: 4015)
                try await clock.retry.wait()
                #expect(await readyMedia.snapshot().authorized == false)
                #expect(await udp.lifecycle().closed == false)
                try clock.base.advance(by: .milliseconds(50))
            }
            await #expect(throws: VoiceControlFailure.invalidPayload) {
                try await withTaskCancellationHandler { try await run.value } onCancel: { run.cancel() }
            }
            let snapshot = await owner.snapshot()
            #expect(snapshot.phase == .closed && !snapshot.isRunning && !snapshot.hasDatagramTransport)
            #expect(snapshot.reconnectAttempts == (reconnecting ? 1 : 0))
            #expect(await owner.mediaPipeline() == nil)
            #expect(await connector.recorded().map(\.url.absoluteString) ==
                Array(repeating: "wss://voice.discord.media:443/?v=8", count: reconnecting ? 2 : 1))
            let rejectedCommands = await rejected.recorded()
            #expect(rejectedCommands.0.isEmpty && rejectedCommands.1 == 1 && rejectedCommands.2 == 0)
            #expect(datagramOpens.withLock { $0 } == (reconnecting ? 1 : 0))
            #expect(await udp.sentDatagrams().count == (reconnecting ? 1 : 0))
            #expect(await udp.lifecycle().closed == reconnecting)
            if let media {
                #expect(await media.snapshot().closed)
                #expect(await first.recorded().2 == 1)
            }
            let e2ee = await backend.lifecycle()
            #expect(e2ee.startedVersions == (reconnecting ? [1] : []))
            #expect(e2ee.authorizations == (reconnecting ? 1 : 0) && e2ee.closes == 1)
            #expect(clock.base.pendingSleepCount == 0)
            await owner.stop(); await owner.stop()
            #expect(await backend.lifecycle().closes == 1)
            #expect(await rejected.recorded().1 == 1)
        }
        let entries = recorder.entries.filter { $0.label == "discordkit.voice.session" }
        let rejected = entries.indices.filter { entries[$0].metadata["dk.event"] == "voice.session.hello.version_rejected" }
        #expect(rejected.count == 1)
        let diagnostic = try #require(rejected.first)
        let cleaned = try #require(entries.firstIndex { $0.metadata["dk.event"] == "voice.session.cleanup.completed" })
        let metadata = entries[diagnostic].metadata
        #expect(diagnostic < cleaned)
        #expect(metadata["dk.reason"]?.description == reason)
        #expect(metadata["dk.expected_version"]?.description == "8")
        #expect(metadata["dk.connection"]?.description == (reconnecting ? "reconnect" : "initial"))
        let rendered = entries.map { $0.message + String(describing: $0.metadata) }.joined()
        for privateValue in ["private-voice-control", "synthetic-session", "synthetic-token", "voice.discord.media"] {
            #expect(!rendered.contains(privateValue))
        }
    }

    /// Preserves a causal handshake failure before cleanup and emits no peer payload or retry.
    /// - Throws: Unexpected fixture construction or diagnostic timeline requirements.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func structuredLoggingKeepsTerminalCauseBeforeCleanup() async throws {
        let recorder = LogRecorder()
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let tuple = credentials()
            let socket = SessionTestSocket([.text(#"{"op":9,"d":{"private-voice-control":true}}"#)])
            let backend = SessionTestE2EE(tuple.identity)
            let udp = SessionTestDatagram(discovery())
            let owner = try VoiceSession(credentials: tuple, webSocket: SessionTestConnector([socket]),
                makeDatagram: { _ in udp }, e2ee: backend, clock: SessionTestClock())
            await #expect(throws: VoiceControlFailure.invalidTransition) { try await owner.run() }
            #expect(await owner.snapshot().reconnectAttempts == 0)
        }
        let entries = recorder.entries.filter { $0.label == "discordkit.voice.session" }
        let failed = try #require(entries.firstIndex { $0.metadata["dk.event"] == "voice.session.failed" })
        let cleaned = try #require(entries.firstIndex { $0.metadata["dk.event"] == "voice.session.cleanup.completed" })
        let terminal = try #require(entries.firstIndex { $0.metadata["dk.event"] == "voice.session.run.failed" })
        #expect(failed < cleaned && cleaned < terminal)
        #expect(entries[failed].level == .error)
        #expect(entries[failed].metadata["dk.failure"] == "control")
        #expect(entries[failed].metadata["dk.phase"] == "awaiting_hello")
        let rendered = entries.map { $0.message + String(describing: $0.metadata) }.joined()
        #expect(!rendered.contains("private-voice-control"))
    }
}
