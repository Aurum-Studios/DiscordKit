// File: Tests/DiscordDAVETests/BoundedVoiceProposalTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Crypto
import DiscordCore
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
import DiscordDAVE
import DiscordMLS
@testable import DiscordVoice

/// A socket with explicit checkpoints between fully handled controls.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor ProposalControlSocket: WebSocketConnection {
    private var incoming: [WebSocketMessage]
    private var outgoing: [VoiceGatewayFrame] = []
    private var pendingRead: CheckedContinuation<WebSocketMessage?, any Error>?
    private var readCount = 0
    private var checkpoints: [Int: TestBarrier] = [:]
    private var commandGates: [UInt8: [Int: TestBarrier]] = [:]
    private var closed = false

    /// Stores the initial handshake frames without starting reads.
    /// - Parameter incoming: The finite server handshake script.
    init(_ incoming: [WebSocketMessage]) { self.incoming = incoming }

    /// Records complete commands sent by the supervisor.
    /// - Parameters:
    ///   - message: The serialized client command.
    ///   - context: The caller's cancellation and write deadline.
    /// - Throws: Deadline, cancellation, closure, or invalid client framing.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard !closed else { throw TransportFailure.closed }
        let frame = try VoiceGatewayFrame(message, direction: .clientToServer)
        outgoing.append(frame)
        let count = outgoing.filter { $0.opcode == frame.opcode }.count
        var gates = commandGates[frame.opcode] ?? [:]
        gates.removeValue(forKey: count)?.open()
        commandGates[frame.opcode] = gates
    }

    /// Starts one pull under the supervisor's read context.
    /// - Parameter context: The caller's cancellation and read deadline.
    /// - Returns: The next server control or nil after explicit close.
    /// - Throws: Deadline, cancellation, or overlapping reads.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try await context.run { try await self.read() }
    }

    /// Records the next pull, then supplies a frame or suspends the sole reader.
    /// - Returns: The next complete server frame or nil when closed.
    /// - Throws: Cancellation or an overlapping read.
    private func read() async throws -> WebSocketMessage? {
        try Task.checkCancellation()
        readCount += 1
        checkpoints.removeValue(forKey: readCount)?.open()
        guard !closed else { return nil }
        if !incoming.isEmpty { return incoming.removeFirst() }
        guard pendingRead == nil else { throw TransportFailure.concurrentRead }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                if Task.isCancelled { continuation.resume(throwing: CancellationError()); return }
                pendingRead = continuation
            }
        } onCancel: { Task { await self.cancelRead() } }
    }

    /// Cancels and detaches the pending socket read.
    private func cancelRead() {
        let waiter = pendingRead
        pendingRead = nil
        waiter?.resume(throwing: CancellationError())
    }

    /// Waits until the requested receive call starts, or reports early closure.
    /// - Parameter count: Exact pull count after processing the previous frame.
    /// - Throws: Cancellation or closure before the read checkpoint.
    func waitForRead(_ count: Int) async throws {
        if readCount < count && !closed {
            let gate = checkpoints[count] ?? TestBarrier()
            checkpoints[count] = gate
            try await gate.wait()
        }
        guard !closed, readCount >= count else { throw TransportFailure.closed }
    }

    /// Delivers one server frame and waits until the owner requests the next one.
    /// - Parameter message: The next synthetic authenticated control.
    /// - Throws: Cancellation or early closure, including a failed outgoing write.
    func deliver(_ message: WebSocketMessage) async throws {
        let nextRead = readCount + 1
        if let pendingRead {
            self.pendingRead = nil
            pendingRead.resume(returning: message)
        } else {
            incoming.append(message)
        }
        try await waitForRead(nextRead)
    }

    /// Returns the recorded client commands with a particular opcode.
    /// - Parameter opcode: Client opcode to select from the transcript.
    /// - Returns: Matching commands in socket order.
    func commands(_ opcode: UInt8) -> [VoiceGatewayFrame] {
        outgoing.filter { $0.opcode == opcode }
    }

    /// Waits for a completed client command rather than a new socket read.
    /// - Parameters:
    ///   - opcode: Output opcode whose effect must finish before inspection.
    ///   - count: One-based command occurrence for that opcode.
    /// - Throws: Cancellation or socket closure before the command is sent.
    func waitForCommand(_ opcode: UInt8, count: Int) async throws {
        if commands(opcode).count >= count { return }
        var gates = commandGates[opcode] ?? [:]
        let gate = gates[count] ?? TestBarrier()
        gates[count] = gate
        commandGates[opcode] = gates
        try await gate.wait()
        guard !closed, commands(opcode).count >= count else { throw TransportFailure.closed }
    }

    /// Ends the read and wakes all observers, including the failure path.
    func close() async {
        closed = true
        let waiter = pendingRead
        pendingRead = nil
        waiter?.resume(returning: nil)
        for gate in checkpoints.values { gate.open() }
        checkpoints.removeAll()
        for gates in commandGates.values { for gate in gates.values { gate.open() } }
        commandGates.removeAll()
    }
}

/// Supplies UDP discovery once and keeps the media reader alive until cleanup.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor ProposalDiscoverySocket: DatagramTransport {
    private var reply: Datagram?
    private let closed = TestBarrier()

    /// Builds the discovery reply matching the peer and SSRC in Ready.
    init() {
        var bytes = [UInt8](VoiceDiscovery.request(ssrc: 42))
        bytes[1] = 2
        for (index, byte) in "127.0.0.1".utf8.enumerated() { bytes[8 + index] = byte }
        bytes[72] = 0xc3
        bytes[73] = 0x50
        reply = Datagram(bytes: Data(bytes), peer: DatagramAddress(host: "127.0.0.1", port: 50_000))
    }

    /// Accepts synthetic discovery and media writes into the test sink.
    /// - Parameters:
    ///   - datagram: One complete datagram from the supervised owner.
    ///   - context: The caller's cancellation and write deadline.
    /// - Throws: Cancellation or expiry.
    func sendDatagram<C: Clock>(_ datagram: Datagram, context: TransportContext<C>) async throws
        where C.Duration == Duration { try context.check() }

    /// Returns discovery once, then waits for cancellation or closure.
    /// - Parameter context: The caller's cancellation and read deadline.
    /// - Returns: Discovery response or nil after close.
    /// - Throws: Cancellation or expiry.
    func receiveDatagram<C: Clock>(context: TransportContext<C>) async throws -> Datagram?
        where C.Duration == Duration {
        try context.check()
        if let reply { self.reply = nil; return reply }
        try await closed.wait()
        return nil
    }

    /// Releases the suspended media reader and discards undispatched discovery.
    func close() async { reply = nil; closed.open() }
}

/// Tests outgoing limits on the actual Voice supervisor and DAVE backend.
@Suite
struct BoundedVoiceProposalTests {

    /// Waits for the supervisor's completed authorization instead of a socket read entry.
    /// - Parameter supervisor: Exact session under this test's finite time limit.
    /// - Throws: Cancellation or terminal closure before media becomes ready.
    /// The FIFO control worker may still be applying an already-read DAVE control.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func waitForReady(_ supervisor: VoiceSession<ManualClock>) async throws {
        while true {
            try Task.checkCancellation()
            let phase = await supervisor.snapshot().phase
            if phase == .ready { return }
            if phase == .closed { throw VoiceControlFailure.closed }
            await Task.yield()
        }
    }

    /// Serializes a server JSON control.
    /// - Parameters:
    ///   - opcode: Documented Voice opcode.
    ///   - data: The complete body fields.
    /// - Returns: A complete server WebSocket message.
    /// - Throws: Bounded JSON encoding errors.
    private func json(_ opcode: UInt16, _ data: [String: JSONValue]) throws -> WebSocketMessage {
        .text(String(decoding: try JSONValue.object(["op": voiceControlNumber(opcode), "d": .object(data)]).serialized(), as: UTF8.self))
    }

    /// Constructs the append control with concatenated canonical proposal envelopes.
    /// - Parameters:
    ///   - proposals: Signed external Adds in delivery order, or an empty batch.
    ///   - sequence: The sequence number for the supervised server read.
    /// - Returns: An opcode-27 server frame.
    /// - Throws: MLS vector encoding errors.
    private func append(_ proposals: [Data], sequence: UInt8) throws -> WebSocketMessage {
        var body = MLSWriter()
        body.write(UInt8(0))
        try body.writeVector(proposals.reduce(into: Data()) { $0.append($1) })
        return .binary(Data([0, sequence, 27]) + body.data)
    }

    /// Sizes the synthetic batch with real DAVE encoding on a separate owner.
    /// - Parameters:
    ///   - session: An independent DAVE owner with the same group geometry.
    ///   - sender: Trusted external sender control.
    ///   - membership: Authenticated membership control.
    ///   - prior: The first signed Add.
    ///   - growth: The later append containing two further Adds.
    /// - Returns: A cap allowing the first candidate and rejecting the larger replacement.
    /// - Throws: Invalid or missing candidate commands.
    private func outboundBound(session: DAVEVoiceSession, sender: WebSocketMessage, membership: WebSocketMessage,
                               prior: WebSocketMessage, growth: WebSocketMessage) async throws -> Int {
        _ = try await session.start(protocolVersion: 1)
        _ = try await session.receive(VoiceGatewayFrame(sender), now: 0)
        _ = try await session.receive(VoiceGatewayFrame(membership), now: 0)
        let original = try await session.receive(VoiceGatewayFrame(prior), now: 0)
        let expanded = try await session.receive(VoiceGatewayFrame(growth), now: 0)
        let first = try #require(original.first)
        let replacement = try #require(expanded.first)
        guard case .binary(let firstBytes) = first.payload, case .binary(let replacementBytes) = replacement.payload else {
            throw DAVESessionError.invalidMessage
        }
        // The same geometry can use slightly different DER signature lengths on each owner.
        let cap = firstBytes.count + 1 + 64
        try #require(first.opcode == 28 && replacement.opcode == 28 && replacementBytes.count > cap + 64)
        return cap
    }

    /// Ensures a batch exceeding the Voice output cap leaves the live candidate selectable.
    /// - Throws: Invalid fixture geometry, transport setup, or unexpected closure or MLS errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(.timeLimit(.minutes(1))) func boundedVoiceRefusesLargerCandidateBeforePublication() async throws {
        let credentials = VoiceConnectionCredentials(guildID: GuildID(rawValue: 1), userID: UserID(rawValue: 1),
            channelID: ChannelID(rawValue: 3), sessionID: "bounded", token: "synthetic",
            endpoint: "voice.discord.media", generation: 1)
        let groupID = Data([0, 0, 0, 0, 0, 0, 0, 3])
        let externalKey = P256.Signing.PrivateKey(compactRepresentable: false)
        let external = try MLSExternalSender(signatureKey: externalKey.publicKey.x963Representation,
            credential: MLSCredential(identity: Data("bounded-fixture".utf8)))
        let sender = WebSocketMessage.binary(Data([0, 1, 25]) + (try external.encoded()))
        let membership = try json(11, ["user_ids": .array(["2", "3", "4"].map(JSONValue.string))])
        let proposals = try (2...4).map { id in
            let invitee = try MLSKeyPackageOwner(userID: UInt64(id))
            return try MLSProposal.add(invitee.keyPackage)
                .externalMessage(groupID: groupID, epoch: 0, signaturePrivateKey: externalKey.rawRepresentation)
        }
        let prior = try append([proposals[0]], sequence: 2)
        let growth = try append(Array(proposals.dropFirst()), sequence: 3)
        let scout = try DAVEVoiceSession(identity: credentials.identity, groupID: groupID,
            signaturePrivateKey: P256.Signing.PrivateKey(compactRepresentable: false).rawRepresentation,
            externalSender: external, now: { 0 })
        let cap: Int
        do {
            cap = try await outboundBound(session: scout, sender: sender, membership: membership, prior: prior, growth: growth)
        } catch {
            await scout.close()
            throw error
        }
        await scout.close()
        guard case .binary(let growthBytes) = growth else { throw DAVESessionError.invalidMessage }
        try #require(growthBytes.count <= cap)

        let mode = JSONValue.string("aead_xchacha20_poly1305_rtpsize")
        let handshake = [
            try json(8, ["heartbeat_interval": voiceControlNumber(1000)]),
            try json(2, ["ssrc": voiceControlNumber(42), "ip": .string("127.0.0.1"), "port": voiceControlNumber(50_000), "modes": .array([mode])]),
            try json(4, ["mode": mode, "secret_key": .array(Array(repeating: voiceControlNumber(1), count: 32)),
                         "dave_protocol_version": voiceControlNumber(1)]),
        ]
        let socket = ProposalControlSocket(handshake)
        let udp = ProposalDiscoverySocket()
        let backend = try DAVEVoiceSession(identity: credentials.identity, groupID: groupID,
            signaturePrivateKey: P256.Signing.PrivateKey(compactRepresentable: false).rawRepresentation,
            externalSender: external, now: { 0 })
        let supervisor = try VoiceSession(credentials: credentials, webSocket: ScriptedWebSocketTransport(connection: socket),
            makeDatagram: { _ in udp }, e2ee: backend, clock: ManualClock(),
            configuration: VoiceSessionConfiguration(maximumFrameBytes: cap))
        let run = Task { try await supervisor.run() }
        do {
            try await socket.waitForRead(handshake.count + 1)
            try await socket.deliver(sender)
            try await socket.deliver(json(21, ["transition_id": voiceControlNumber(0), "protocol_version": voiceControlNumber(1)]))
            try await socket.deliver(membership)
            try await socket.deliver(prior)
            try await socket.waitForCommand(28, count: 1)
            let initialCommands = await socket.commands(28)
            try #require(initialCommands.count == 1)
            let initial = try #require(initialCommands.first)
            guard case .binary(let payload) = initial.payload else { throw DAVESessionError.invalidMessage }
            let candidate = try MLSTentativeCommit.decodeDAVECommitWelcome(payload)
            try await socket.deliver(growth)
            // The empty batch follows the refused growth in the FIFO worker. Its
            // second output proves both effects finished before transcript checks.
            try await socket.deliver(append([], sequence: 4))
            try await socket.waitForCommand(28, count: 2)
            #expect(await socket.commands(28) == [initial, initial])
            try await waitForReady(supervisor)
            #expect(await supervisor.mediaPipeline() != nil)
            #expect(!(await backend.snapshot()).isClosed)
            #expect(!(try await backend.seal(Data([0xf8, 1, 2]), ssrc: 42)).isEmpty)

            try await socket.deliver(.binary(Data([0, 5, 29, 0, 7]) + candidate.commit))
            try await socket.waitForCommand(23, count: 1)
            #expect(await socket.commands(23).count == 1)
            #expect(await socket.commands(31).isEmpty)
            try await socket.deliver(json(22, ["transition_id": voiceControlNumber(7)]))
            try await waitForReady(supervisor)
        } catch {
            await supervisor.stop()
            _ = await run.result
            throw error
        }
        await supervisor.stop()
        try await run.value
    }
}
