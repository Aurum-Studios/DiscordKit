// File: Tests/DiscordRPCTests/RPCClientTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordTransport
import DiscordTestSupport
import Foundation
import Synchronization
import Testing
@testable import DiscordRPC

/// Signals when both the caller startup deadline and physical-send watchdog are registered.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class RPCStartupSleeps: Sendable {
    private let count = Mutex(0)
    /// Gate for both the startup caller deadline and the current physical write timer.
    let both = TestBarrier(maximumWaiters: 1)

    /// Opens after the second monotonic sleeper is registered, independent of task scheduling.
    func signal() {
        let ready = count.withLock { value in value += 1; return value >= 2 }
        if ready { both.open() }
    }
}

/// Deterministic local RPC peer; barriers synchronize on actual reads/writes, never sleeps.
actor RPCPeer: RPCConnection {
    private var incoming: [RPCFrame] = []
    private var receiveWaiter: CheckedContinuation<RPCFrame?, Never>?
    private var sent: [RPCFrame] = []
    private var sentWaiter: CheckedContinuation<RPCFrame, Never>?
    private var boundedSentWaiter: (id: UUID, continuation: CheckedContinuation<RPCFrame, any Error>)?
    private var closed = false
    private var holdingWrites = false
    private var heldWrite: CheckedContinuation<Void, Never>?
    /// Whether the next startup handshake should park after actual entry.
    private var holdingHandshake = false
    /// Physical handshake held until peer close in startup cancellation tests.
    private var heldHandshake: CheckedContinuation<Void, Never>?
    /// Observer resolved when the held handshake enters the peer.
    private var handshakeEntered: CheckedContinuation<Void, Never>?
    /// Guards the arrival-before-observer order for the handshake barrier.
    private var handshakeWaiting = false
    /// Payload bytes retained by the single parked physical send, excluding queued correlation.
    private(set) var heldWriteBytes = 0
    /// Total physical send entries, including writes later interrupted by close.
    private(set) var enteredWrites = 0
    /// Sends that actually returned while the peer was open.
    private(set) var completedWrites = 0
    private var readEntered: CheckedContinuation<Void, Never>?
    private var isReading = false
    private(set) var closeCount = 0
    private(set) var handshakes = 0

    /// Creates a fresh peer with a valid v1 READY or supplied startup sequence.
    /// - Parameter startup: Explicit startup sequence; nil uses a synthetic v1 READY.
    init(startup: [RPCFrame]? = nil) {
        incoming = startup ?? [.init(opcode: .frame, payload: Data("{\"cmd\":\"DISPATCH\",\"evt\":\"READY\",\"data\":{\"v\":1}}".utf8))]
    }

    /// Records handshake admission without automatically authorizing the application.
    /// - Parameters:
    ///   - applicationID: Test application identifier, deliberately not a bot token.
    ///   - context: Checked clock/deadline/cancellation.
    /// - Throws: Cancellation/deadline or closed peer.
    func handshake<C: Clock>(applicationID: ApplicationID, context: TransportContext<C>) async throws where C.Duration == Duration {
        try context.check(); guard !closed else { throw RPCFailure.closed }; handshakes += 1
        if holdingHandshake {
            handshakeWaiting = true
            handshakeEntered?.resume(); handshakeEntered = nil
            await withCheckedContinuation { heldHandshake = $0 }
            handshakeWaiting = false
            guard !closed else { throw RPCFailure.closed }
        }
    }

    /// Holds an admitted startup handshake until physical close or explicit release.
    func holdHandshake() { holdingHandshake = true }

    /// Observes actual handshake entry without a clock or polling delay.
    func waitForHandshake() async {
        if handshakeWaiting { return }
        await withCheckedContinuation { handshakeEntered = $0 }
    }

    /// Records one write and wakes an awaiting test observer atomically.
    /// - Parameters:
    ///   - frame: Complete runtime output frame.
    ///   - context: Checked write context.
    /// - Throws: Cancellation/deadline or closed peer.
    func send<C: Clock>(_ frame: RPCFrame, context: TransportContext<C>) async throws where C.Duration == Duration {
        try context.check(); guard !closed else { throw RPCFailure.closed }
        enteredWrites += 1
        DiscordLog.makeLogger("rpc.test_transport").trace("Synthetic transport send entered", metadata: ["dk.event": "test.rpc.transport.send"])
        if holdingWrites { heldWriteBytes = frame.payload.count }
        if let waiter = boundedSentWaiter {
            boundedSentWaiter = nil
            waiter.continuation.resume(returning: frame)
        } else if let waiter = sentWaiter {
            sentWaiter = nil
            waiter.resume(returning: frame)
        } else {
            sent.append(frame)
        }
        if holdingWrites {
            await withCheckedContinuation { heldWrite = $0 }
            heldWriteBytes = 0
        }
        guard !closed else { throw RPCFailure.closed }
        completedWrites += 1
    }

    /// Parks subsequent writes after observation so concurrent callers share the same client writer.
    func holdWrites() { holdingWrites = true }

    /// Resumes the single parked writer and permits later writes without suspension.
    func releaseWrites() { holdingWrites = false; heldWrite?.resume(); heldWrite = nil }

    /// Returns queued input or suspends until explicit test input/cleanup.
    /// - Parameter context: Checked read context with independently cancellable continuation.
    /// - Returns: Input frame or nil on close/cancellation.
    /// - Throws: Cancellation/deadline before admission.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> RPCFrame? where C.Duration == Duration {
        try context.check()
        if !incoming.isEmpty { return incoming.removeFirst() }
        guard !closed else { return nil }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                receiveWaiter = continuation; isReading = true
                readEntered?.resume(); readEntered = nil
            }
        } onCancel: { Task { await self.close() } }
    }

    /// Injects one server frame, resuming the sole reader or retaining it until read.
    /// - Parameter frame: Synthetic remote frame, including malicious variants.
    func push(_ frame: RPCFrame) {
        if let waiter = receiveWaiter { receiveWaiter = nil; isReading = false; waiter.resume(returning: frame) }
        else { incoming.append(frame) }
    }

    /// Injects a JSON object while preserving exact server wire spellings in the fixture string.
    /// - Parameter json: Complete synthetic envelope text.
    func pushJSON(_ json: String) { push(.init(opcode: .frame, payload: Data(json.utf8))) }

    /// Waits until a runtime write is observed, providing deterministic request admission.
    /// - Returns: The next written frame in wire order.
    func nextSent() async -> RPCFrame {
        if !sent.isEmpty { return sent.removeFirst() }
        return await withCheckedContinuation { sentWaiter = $0 }
    }

    /// Observes one write under a deadline, preserving explicit wire-order barriers.
    /// - Parameters:
    ///   - context: Clock and deadline for this observation.
    ///   - onWaitScheduled: Test hook called when a suspended observer is registered.
    /// - Returns: The next written frame in wire order.
    /// - Throws: Cancellation, deadline, peer close, or a concurrent observation.
    func nextSent<C: Clock>(
        context: TransportContext<C>,
        onWaitScheduled: @escaping @Sendable () -> Void = {}
    ) async throws -> RPCFrame where C.Duration == Duration {
        try await context.run { try await self.observeSent(onWaitScheduled: onWaitScheduled) }
    }

    /// Installs a single cancellation-aware observer for the next transport write.
    /// - Parameter onWaitScheduled: Hook called after the continuation is stored.
    /// - Returns: The queued or newly written frame.
    /// - Throws: Cancellation, peer close, or a concurrent observation.
    private func observeSent(onWaitScheduled: @Sendable () -> Void) async throws -> RPCFrame {
        let id = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            if !sent.isEmpty { return sent.removeFirst() }
            guard !closed else { throw RPCFailure.closed }
            guard boundedSentWaiter == nil, sentWaiter == nil else { throw RPCFailure.concurrentRead }
            return try await withCheckedThrowingContinuation { continuation in
                boundedSentWaiter = (id, continuation)
                onWaitScheduled()
            }
        } onCancel: {
            Task { await self.cancelSentObservation(id: id) }
        }
    }

    /// Removes and resumes only the observer owned by the cancelled call.
    /// - Parameter id: Identifier assigned at observation entry.
    private func cancelSentObservation(id: UUID) {
        guard let waiter = boundedSentWaiter, waiter.id == id else { return }
        boundedSentWaiter = nil
        waiter.continuation.resume(throwing: CancellationError())
    }

    /// Waits until the session reader is suspended after consuming all input.
    func waitForRead() async {
        if isReading { return }
        await withCheckedContinuation { readEntered = $0 }
    }

    /// Echoes correlation metadata from a recorded request, allowing custom data/error/event.
    /// - Parameters:
    ///   - request: Recorded FRAME carrying command/nonce.
    ///   - data: Synthetic server data; defaults to explicit null.
    ///   - event: Optional event name such as ERROR.
    ///   - command: Optional malicious command override to test correlation rejection.
    /// - Throws: Malformed local fixture or serialization failure.
    func reply(to request: RPCFrame, data: JSONValue = .null, event: String? = nil, command: String? = nil) throws {
        guard request.opcode == .frame,
              case .object(let object) = try JSONValue.parse(request.payload),
              case .string(let requestCommand)? = object["cmd"], !requestCommand.isEmpty,
              case .string(let nonce)? = object["nonce"], !nonce.isEmpty else { throw RPCFailure.invalidPayload }
        var response: [String: JSONValue] = ["cmd": .string(command ?? requestCommand), "nonce": .string(nonce), "data": data]
        if let event { response["evt"] = .string(event) }
        push(.init(opcode: .frame, payload: try JSONValue.object(response).serialized()))
    }

    /// Physically closes the peer, releasing its held send, reader and observer exactly once.
    func close() async {
        guard !closed else { return }; closed = true; closeCount += 1
        heldHandshake?.resume(); heldHandshake = nil
        heldWrite?.resume(); heldWrite = nil
        receiveWaiter?.resume(returning: nil); receiveWaiter = nil; isReading = false
        let observer = boundedSentWaiter
        boundedSentWaiter = nil
        observer?.continuation.resume(throwing: RPCFailure.closed)
    }
}

/// Fresh connection sequence for reconnect/correlation fencing tests.
actor RPCPeerConnector: RPCConnector {
    private var peers: [RPCPeer]
    /// Stores finite peers without opening I/O or consuming a script entry.
    /// - Parameter peers: Returned in order for successive explicit connection generations.
    init(_ peers: [RPCPeer]) { self.peers = peers }
    /// Transfers the next peer or reports an absent desktop without retrying.
    /// - Parameters:
    ///   - applicationID: Synthetic registered app ID.
    ///   - context: Checked startup context.
    /// - Returns: Next explicitly supplied owned peer.
    /// - Throws: Cancellation/deadline or script exhaustion as unavailable.
    func connect<C: Clock>(applicationID: ApplicationID, context: TransportContext<C>) async throws -> any RPCConnection where C.Duration == Duration {
        try context.check(); guard !peers.isEmpty else { throw RPCFailure.unavailable }; return peers.removeFirst()
    }
}

/// Runtime regressions use lossless synthetic RPC v1 peers and direct async tasks.
@Suite struct RPCClientTests {
    /// Creates an unconnected client with tiny deterministic request/event budgets.
    /// - Parameters:
    ///   - peers: Explicit fresh connection generations.
    ///   - maximumPending: Pending request cap, default two.
    ///   - maximumEvents: Event count cap, default two.
    /// - Returns: Client with no started tasks or network I/O.
    /// - Throws: Invalid local budget configuration.
    private func client(_ peers: [RPCPeer], maximumPending: Int = 2, maximumEvents: Int = 2) throws -> RPCClient<ContinuousClock> {
        try RPCClient(applicationID: ApplicationID(rawValue: UInt64.max), clock: ContinuousClock(), connector: RPCPeerConnector(peers), maximumPendingRequests: maximumPending, maximumEvents: maximumEvents)
    }

    /// Supplies a real monotonic context with no timing assumptions or real-time sleeps.
    /// - Returns: Nonexpiring test context; synchronization is through explicit peer barriers.
    private func context() -> TransportContext<ContinuousClock> { .init(clock: ContinuousClock()) }

    /// A session-owned timer physically closes a blocked handshake before joining startup.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func blockedHandshakeUsesSessionWriteBudget() async throws {
        let sleeps = RPCStartupSleeps()
        let clock = ManualClock(onSleepScheduled: { sleeps.signal() })
        let peer = RPCPeer(), replacement = RPCPeer()
        await peer.holdHandshake()
        let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
            connector: RPCPeerConnector([peer, replacement]), maximumWriteDuration: .seconds(3))
        let startup = Task { try await rpc.connect(context: .init(clock: clock,
            deadline: clock.now.advanced(by: .seconds(20)))) }
        await peer.waitForHandshake()
        try await sleeps.both.wait()
        try clock.advance(by: .seconds(3))
        await #expect(throws: RPCFailure.connectionLost) { try await startup.value }
        _ = try await rpc.connect(context: .init(clock: clock))
        await rpc.close()
        #expect(await peer.closeCount == 1 && clock.pendingSleepCount == 0)
        #expect(await replacement.closeCount == 1)
    }

    /// A shorter caller deadline closes the published wire before awaiting blocked startup completion.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func startupCallerDeadlineClosesBlockedHandshake() async throws {
        let sleeps = RPCStartupSleeps()
        let clock = ManualClock(onSleepScheduled: { sleeps.signal() })
        let peer = RPCPeer()
        await peer.holdHandshake()
        let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
            connector: RPCPeerConnector([peer]), maximumWriteDuration: .seconds(10))
        let startup = Task { try await rpc.connect(context: .init(clock: clock,
            deadline: clock.now.advanced(by: .seconds(2)))) }
        await peer.waitForHandshake()
        try await sleeps.both.wait()
        try clock.advance(by: .seconds(2))
        await #expect(throws: (any Error).self) { try await startup.value }
        await rpc.close()
        #expect(await peer.closeCount == 1 && clock.pendingSleepCount == 0)
    }

    /// Caller cancellation closes the physical handshake before its session timer has expired.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func startupCallerCancellationClosesBlockedHandshake() async throws {
        let armed = TestBarrier(maximumWaiters: 1)
        let clock = ManualClock(onSleepScheduled: { armed.open() })
        let peer = RPCPeer()
        await peer.holdHandshake()
        let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
            connector: RPCPeerConnector([peer]), maximumWriteDuration: .seconds(10))
        let startup = Task { try await rpc.connect(context: .init(clock: clock)) }
        await peer.waitForHandshake()
        try await armed.wait()
        startup.cancel()
        await #expect(throws: CancellationError.self) { try await startup.value }
        await rpc.close()
        #expect(await peer.closeCount == 1 && clock.pendingSleepCount == 0)
    }

    /// A pre-READY PING response has the same bounded physical-write ownership as ordinary PONGs.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func preReadyPongUsesSessionWriteBudget() async throws {
        let sleeps = RPCStartupSleeps()
        let clock = ManualClock(onSleepScheduled: { sleeps.signal() })
        let peer = RPCPeer(startup: [
            .init(opcode: .ping, payload: Data([0, 255])),
            .init(opcode: .frame, payload: Data("{\"cmd\":\"DISPATCH\",\"evt\":\"READY\",\"data\":{\"v\":1}}".utf8)),
        ])
        await peer.holdWrites()
        let rpc = try RPCClient(applicationID: .init(rawValue: 1), clock: clock,
            connector: RPCPeerConnector([peer]), maximumWriteDuration: .seconds(3))
        let startup = Task { try await rpc.connect(context: .init(clock: clock,
            deadline: clock.now.advanced(by: .seconds(20)))) }
        let pong = await peer.nextSent()
        #expect(pong.opcode == .pong && pong.payload == Data([0, 255]))
        try await sleeps.both.wait()
        try clock.advance(by: .seconds(3))
        await #expect(throws: RPCFailure.connectionLost) { try await startup.value }
        await rpc.close()
        #expect(await peer.closeCount == 1 && clock.pendingSleepCount == 0)
    }

    /// Two reversed replies resolve their exact callers and ERROR retains only numeric code.
    /// - Throws: Unexpected connection or request behavior.
    @Test func correlationAndErrors() async throws {
        let peer = RPCPeer(); let rpc = try client([peer]); try await rpc.connect(context: context())
        #expect(await peer.handshakes == 1)
        let first = Task { try await rpc.request(.getGuilds(), context: context()) }
        let sent1 = await peer.nextSent()
        let second = Task { try await rpc.request(.getVoiceSettings(), context: context()) }
        let sent2 = await peer.nextSent()
        try await peer.reply(to: sent2, data: .string("second"))
        try await peer.reply(to: sent1, data: .string("first"))
        #expect(try await first.value == .string("first")); #expect(try await second.value == .string("second"))
        let rejected = Task { try await rpc.request(.getGuilds(), context: context()) }
        let sent3 = await peer.nextSent()
        try await peer.reply(to: sent3, data: .object(["code": .number(try JSONNumber(rawValue: "4006")), "message": .string("secret")]), event: "ERROR")
        await #expect(throws: RPCFailure.server(code: 4006)) { try await rejected.value }
        #expect(await rpc.resourceCounts().pending == 0)
        await rpc.close(); await rpc.close()
        #expect(await peer.closeCount == 1)
    }

    /// Verifies exact legacy and expanded AUTHORIZE frames, reverse reply correlation, and sanitized logs.
    /// - Throws: Unexpected catalog, transport, or typed response error in the synthetic session.
    @Test func authorizeFramesKeepOAuthNonceSeparateFromCorrelation() async throws {
        let recorder = LogRecorder()
        let clientID = ApplicationID(rawValue: UInt64.max)
        let token = "synthetic-rpc-token"
        let username = "synthetic-rpc-guest"
        let challenge = String(repeating: "K", count: 42) + "A"
        let state = "synthetic-oauth-state"
        let oauthNonce = "synthetic-oauth-nonce"
        let invalidResponseType = "synthetic-invalid-response-type"
        let legacyCode = "synthetic-legacy-code"
        let canonicalCode = "synthetic-canonical-code"
        let aliasCode = "synthetic-alias-code"

        let legacy = try RPCRequest.authorize(clientID: clientID, scopes: ["rpc", "identify"],
                                              rpcToken: token, username: username)
        let canonical = try RPCRequest.authorizeWithScope(
            clientID: clientID,
            scope: .value(.array(["identify", "rpc"])),
            options: .init(responseType: .null, codeChallenge: .value(challenge),
                           codeChallengeMethod: .value("S256"), state: .value(state),
                           prompt: .value("none"), nonce: .value(oauthNonce)))
        let aliasArguments: [String: JSONValue] = [
            "client_id": .string(clientID.description),
            "scope": .null,
            "scopes": .string("rpc identify"),
            "response_type": .string("code"),
            "nonce": .string(oauthNonce)
        ]
        let alias = try RPCRequest(command: .authorize, arguments: aliasArguments)

        let clock = ContinuousClock()
        let deadline = TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(20)))
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let peer = RPCPeer()
            let rpc = try client([peer])
            do {
                try await rpc.connect(context: deadline)
                var invalidArguments = aliasArguments
                invalidArguments["response_type"] = .string(invalidResponseType)
                #expect(throws: RPCCatalogError.invalidArguments) {
                    try RPCRequest(command: .authorize, arguments: invalidArguments)
                }
                #expect(await rpc.resourceCounts().pending == 0)
                #expect(!recorder.entries.contains { $0.metadata["dk.event"] == "rpc.request.admitted" ||
                    $0.metadata["dk.event"] == "test.rpc.transport.send" })

                async let legacyResponse = rpc.request(legacy, context: deadline)
                let legacyFrame = try await peer.nextSent(context: deadline)
                let legacyNonce = try authorizationCorrelationNonce(in: legacyFrame, arguments: [
                    "client_id": .string(clientID.description),
                    "scopes": .array([.string("rpc"), .string("identify")]),
                    "rpc_token": .string(token),
                    "username": .string(username)
                ])
                try await peer.reply(to: legacyFrame, data: .object(["code": .string(legacyCode)]))
                let legacyData = try await legacyResponse
                #expect(try authorizationCode(from: legacyData) == legacyCode)

                async let canonicalResponse = rpc.request(canonical, context: deadline)
                let canonicalFrame = try await peer.nextSent(context: deadline)
                let canonicalNonce = try authorizationCorrelationNonce(in: canonicalFrame, arguments: [
                    "client_id": .string(clientID.description),
                    "scope": .array([.string("identify"), .string("rpc")]),
                    "response_type": .null,
                    "code_challenge": .string(challenge),
                    "code_challenge_method": .string("S256"),
                    "state": .string(state),
                    "prompt": .string("none"),
                    "nonce": .string(oauthNonce)
                ])
                async let aliasResponse = rpc.request(alias, context: deadline)
                let aliasFrame = try await peer.nextSent(context: deadline)
                let aliasNonce = try authorizationCorrelationNonce(in: aliasFrame, arguments: aliasArguments)
                try #require(Set([legacyNonce, canonicalNonce, aliasNonce, oauthNonce]).count == 4)
                #expect(await rpc.resourceCounts().pending == 2)
                try await peer.reply(to: aliasFrame, data: .object(["code": .string(aliasCode)]))
                try await peer.reply(to: canonicalFrame, data: .object(["code": .string(canonicalCode)]))
                let (canonicalData, aliasData) = try await (canonicalResponse, aliasResponse)
                #expect(try authorizationCode(from: canonicalData) == canonicalCode)
                #expect(try authorizationCode(from: aliasData) == aliasCode)
                #expect(await rpc.resourceCounts().pending == 0)
            } catch {
                await rpc.close()
                throw error
            }
            await rpc.close()
        }

        let events = recorder.entries.compactMap { $0.metadata["dk.event"]?.description }
        for event in ["rpc.request.admitted", "test.rpc.transport.send", "rpc.reply.correlated"] {
            #expect(events.filter { $0 == event }.count == 3)
        }
        let rendered = recorder.entries.map { $0.message + String(describing: $0.metadata) }.joined(separator: "\n")
        for value in [token, username, challenge, state, oauthNonce, invalidResponseType,
                      legacyCode, canonicalCode, aliasCode] {
            #expect(!rendered.contains(value))
        }
    }

    /// Checks the complete emitted AUTHORIZE envelope and returns its frame-correlation nonce.
    /// - Parameters:
    ///   - frame: Recorded synthetic transport write.
    ///   - arguments: Independently specified exact wire arguments.
    /// - Returns: The UUID string carried by the outer envelope.
    /// - Throws: Malformed payload or an envelope mismatch before the peer can reply.
    private func authorizationCorrelationNonce(in frame: RPCFrame, arguments: [String: JSONValue]) throws -> String {
        try #require(frame.opcode == .frame)
        guard case .object(let envelope) = try JSONValue.parse(frame.payload),
              case .string(let nonce)? = envelope["nonce"] else { throw RPCFailure.invalidPayload }
        try #require(envelope == ["cmd": .string("AUTHORIZE"), "args": .object(arguments), "nonce": .string(nonce)])
        try #require(UUID(uuidString: nonce) != nil)
        return nonce
    }

    /// Projects a correlated AUTHORIZE response through the catalog.
    /// - Parameter data: Response body returned by the RPC client to the matching request.
    /// - Returns: The authorization code for that request.
    /// - Throws: A payload error for a malformed or unexpected response.
    private func authorizationCode(from data: JSONValue) throws -> String {
        guard case .authorized(let authorization) = try RPCResponsePayload.decode(command: .authorize, data: data)
        else { throw RPCCatalogError.invalidPayload }
        return authorization.code
    }

    /// Control actions that must end a pending frame observation without a transport write.
    enum SentObservationStop: Equatable, Sendable {
        /// Discards the waiting test's observation.
        case cancellation
        /// Closes the scripted peer.
        case close
        /// Expires the observation's virtual deadline.
        case deadline
    }

    /// Releases registered observers on all terminal paths without consuming later frames.
    /// - Parameter stop: Action taken after observing registration.
    /// - Throws: Unexpected barrier, clock or transport failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [SentObservationStop.cancellation, .close, .deadline])
    func boundedSendObservationStopsWithoutAFrame(_ stop: SentObservationStop) async throws {
        let peer = RPCPeer()
        let clock = ManualClock()
        let deadline = TransportContext(clock: clock, deadline: clock.now.advanced(by: .seconds(1)))
        let wallClock = ContinuousClock()
        let harness = TransportContext(clock: wallClock, deadline: wallClock.now.advanced(by: .seconds(20)))
        let registered = TestBarrier()
        let finished = TestBarrier()
        let waiting = Task {
            defer { finished.open() }
            return try await peer.nextSent(context: deadline, onWaitScheduled: { registered.open() })
        }
        defer { waiting.cancel() }
        do {
            try await harness.run { try await registered.wait() }
            switch stop {
            case .cancellation:
                waiting.cancel()
            case .close:
                await peer.close()
            case .deadline:
                try clock.advance(by: .seconds(1))
            }
            // Give the test its own deadline so an observer regression can be reported.
            try await harness.run { try await finished.wait() }
        } catch {
            await peer.close()
            throw error
        }

        switch stop {
        case .cancellation:
            await #expect(throws: CancellationError.self) { try await waiting.value }
        case .close:
            await #expect(throws: RPCFailure.closed) { try await waiting.value }
        case .deadline:
            await #expect(throws: TransportFailure.deadlineExceeded) { try await waiting.value }
        }
        if stop != .close {
            let frame = RPCFrame(opcode: .pong, payload: Data())
            try await peer.send(frame, context: harness)
            #expect(try await peer.nextSent(context: harness) == frame)
        }
        await peer.close()
    }

    /// Rejects malformed captured commands even when a reply command override is present.
    /// - Parameter payload: Object missing a required field or carrying a nonstring field.
    @Test(arguments: [
        #"{"cmd":"AUTHORIZE"}"#,
        #"{"nonce":"test-nonce"}"#,
        #"{"cmd":null,"nonce":"test-nonce"}"#,
        #"{"cmd":"AUTHORIZE","nonce":null}"#
    ])
    func scriptedReplyRejectsMalformedEnvelope(_ payload: String) async {
        let peer = RPCPeer()
        let frame = RPCFrame(opcode: .frame, payload: Data(payload.utf8))
        await #expect(throws: RPCFailure.invalidPayload) { try await peer.reply(to: frame, command: "AUTHORIZE") }
        await peer.close()
    }

    /// Admission overload and cancellation release only the owned waiter; late replies cannot cross callers.
    /// - Throws: Unexpected valid runtime setup/request behavior.
    @Test func overloadCancellationAndLateReply() async throws {
        let peer = RPCPeer(); let rpc = try client([peer], maximumPending: 1); try await rpc.connect(context: context())
        let first = Task { try await rpc.request(.getGuilds(), context: context()) }
        let old = await peer.nextSent()
        await #expect(throws: RPCFailure.overloaded) { try await rpc.request(.getGuilds(), context: context()) }
        first.cancel(); await #expect(throws: CancellationError.self) { try await first.value }
        #expect(await rpc.resourceCounts().pendingBytes == 0)
        let second = Task { try await rpc.request(.getGuilds(), context: context()) }
        let current = await peer.nextSent()
        try await peer.reply(to: old, data: .string("stale"))
        try await peer.reply(to: current, data: .string("current"))
        #expect(try await second.value == .string("current"))
        await rpc.close()
        let preCanceled = Task { try Task.checkCancellation(); return try await rpc.request(.getGuilds(), context: context()) }
        preCanceled.cancel()
        await #expect(throws: CancellationError.self) { try await preCanceled.value }
    }

    /// Explicit reconnect rejects old pending work and starts independent nonce/auth/subscription ownership.
    /// - Throws: Unexpected reconnect or response error.
    @Test func reconnectAndClose() async throws {
        let firstPeer = RPCPeer(); let secondPeer = RPCPeer(); let rpc = try client([firstPeer, secondPeer])
        await #expect(throws: RPCFailure.notConnected) { try await rpc.request(.getGuilds(), context: context()) }
        try await rpc.connect(context: context())
        await #expect(throws: RPCFailure.alreadyConnected) { try await rpc.connect(context: context()) }
        let old = Task { try await rpc.request(.getGuilds(), context: context()) }
        _ = await firstPeer.nextSent()
        try await rpc.reconnect(context: context())
        await #expect(throws: RPCFailure.closed) { try await old.value }
        #expect(await firstPeer.closeCount == 1)
        let active = Task { try await rpc.request(.getGuilds(), context: context()) }
        let request = await secondPeer.nextSent(); try await secondPeer.reply(to: request)
        #expect(try await active.value == .null)
        let event = Task { try await rpc.nextEvent(context: context()) }
        await rpc.close()
        #expect(try await event.value == nil)
        let counts = await rpc.resourceCounts()
        #expect(counts.pending == 0 && counts.pendingBytes == 0 && counts.events == 0 && counts.eventBytes == 0)
        #expect(await secondPeer.closeCount == 1)
    }

    /// Malformed or wrong-command replies fail the generation and resolve pending continuations.
    /// - Parameter wrongCommand: Whether corruption is a mismatched command or malformed JSON.
    /// - Throws: Unexpected setup error.
    @Test(arguments: [false, true]) func invalidResponses(wrongCommand: Bool) async throws {
        let peer = RPCPeer(); let rpc = try client([peer]); try await rpc.connect(context: context())
        let pending = Task { try await rpc.request(.getGuilds(), context: context()) }
        let sent = await peer.nextSent()
        if wrongCommand { try await peer.reply(to: sent, command: "AUTHENTICATE") }
        else { await peer.pushJSON("{bad-secret") }
        await #expect(throws: RPCFailure.invalidPayload) { try await pending.value }
        await rpc.close()
        #expect(await peer.closeCount == 1)
    }

    /// Pings preserve exact opaque bytes and unknown dispatches retain arbitrary numeric lexemes.
    /// - Throws: Unexpected protocol/setup error.
    @Test func pingAndEvents() async throws {
        let peer = RPCPeer(); let rpc = try client([peer]); try await rpc.connect(context: context())
        await peer.push(.init(opcode: .ping, payload: Data([255, 0, 128])))
        let pong = await peer.nextSent()
        #expect(pong == .init(opcode: .pong, payload: Data([255, 0, 128])))
        await peer.pushJSON("{\"cmd\":\"DISPATCH\",\"evt\":\"FUTURE\",\"nonce\":null,\"data\":{\"n\":1.2300e100}}")
        let event = try #require(try await rpc.nextEvent(context: context()))
        #expect(event.name == "FUTURE")
        #expect(event.data == .object(["n": .number(try JSONNumber(rawValue: "1.2300e100"))]))
        #expect(event.description == event.debugDescription)
        #expect(event.customMirror.children.count == 1)
        await rpc.close()
    }

    /// Invalid/unsupported READY and EOF terminate startup and close the peer exactly once.
    /// - Parameter json: Malformed, unsupported-version or ERROR startup response.
    /// - Throws: Unexpected constructor error.
    @Test(arguments: ["{}", "[]", "{\"cmd\":\"DISPATCH\",\"evt\":\"READY\",\"data\":{\"v\":2}}", "{\"evt\":\"ERROR\",\"data\":{\"code\":4006}}"])
    func startupFailure(json: String) async throws {
        let peer = RPCPeer(startup: [.init(opcode: .frame, payload: Data(json.utf8))]); let rpc = try client([peer])
        await #expect(throws: (any Error).self) { try await rpc.connect(context: context()) }
        #expect(await peer.closeCount == 1)
        #expect(await rpc.resourceCounts().pending == 0)
        await rpc.close()
    }

    /// Event count/byte overflow closes the session and rejects an unrelated pending request.
    /// - Parameter byteOverflow: Selects byte or count exhaustion without dropping a dispatch silently.
    /// - Throws: Unexpected setup or request construction failure.
    @Test(arguments: [false, true]) func eventOverload(byteOverflow: Bool) async throws {
        let peer = RPCPeer()
        let rpc = try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: ContinuousClock(), connector: RPCPeerConnector([peer]), maximumEvents: 1, maximumEventBytes: byteOverflow ? 1 : 1024)
        try await rpc.connect(context: context())
        let pending = Task { try await rpc.request(.getGuilds(), context: context()) }
        _ = await peer.nextSent()
        await peer.pushJSON("{\"cmd\":\"DISPATCH\",\"evt\":\"FUTURE\",\"data\":null}")
        if !byteOverflow { await peer.pushJSON("{\"cmd\":\"DISPATCH\",\"evt\":\"NEXT\",\"data\":null}") }
        await #expect(throws: RPCFailure.overloaded) { try await pending.value }
        await #expect(throws: RPCFailure.overloaded) { try await rpc.nextEvent(context: context()) }
        let counts = await rpc.resourceCounts()
        #expect(counts.pending == 0 && counts.pendingBytes == 0 && counts.events == 0 && counts.eventBytes == 0)
        await rpc.close()
    }

    /// Subscription replies must echo their exact event; ordinary replies cannot impersonate events.
    /// - Parameter subscription: Whether the request requires a named subscription echo.
    /// - Throws: Unexpected setup/fixture errors.
    @Test(arguments: [false, true]) func replyEventCorrelation(subscription: Bool) async throws {
        let peer = RPCPeer(); let rpc = try client([peer]); try await rpc.connect(context: context())
        let request = Task { try await rpc.request(subscription ? .subscribe(.guildCreate) : .getGuilds(), context: context()) }
        let frame = await peer.nextSent()
        try await peer.reply(to: frame, event: "WRONG_EVENT")
        await #expect(throws: RPCFailure.invalidPayload) { try await request.value }
        await rpc.close()
    }

    /// Accepts the documented data.evt acknowledgement and reconnects directly after malformed-session failure.
    /// - Throws: Unexpected valid subscription, reconnect or response failure.
    @Test func documentedSubscriptionAndConnectAfterFailure() async throws {
        let first = RPCPeer(); let second = RPCPeer(); let rpc = try client([first, second])
        try await rpc.connect(context: context())
        for command in [RPCCommand.subscribe, .unsubscribe] {
            let result = Task { try await rpc.request(RPCRequest(command: command, event: .guildCreate), context: context()) }
            let frame = await first.nextSent()
            try await first.reply(to: frame, data: .object(["evt": .string("GUILD_CREATE")]))
            #expect(try await result.value == .object(["evt": .string("GUILD_CREATE")]))
        }
        let failure = Task { try await rpc.request(.getGuilds(), context: context()) }
        _ = await first.nextSent(); await first.pushJSON("{invalid}")
        await #expect(throws: RPCFailure.invalidPayload) { try await failure.value }
        try await rpc.connect(context: context())
        let fresh = Task { try await rpc.request(.getGuilds(), context: context()) }
        let frame = await second.nextSent(); try await second.reply(to: frame)
        #expect(try await fresh.value == .null)
        await rpc.close()
        #expect(await first.closeCount == 1)
        #expect(await second.closeCount == 1)
    }

    /// Handshake cancellation and explicit close both await the owned startup reader's cleanup.
    /// - Parameter cancel: Whether caller cancellation or explicit close terminates startup.
    /// - Throws: Unexpected constructor failure.
    @Test(arguments: [false, true]) func startupCleanup(cancel: Bool) async throws {
        let peer = RPCPeer(startup: []); let rpc = try client([peer])
        let startup = Task { try await rpc.connect(context: context()) }
        await peer.waitForRead()
        if cancel { startup.cancel() } else { await rpc.close() }
        await #expect(throws: (any Error).self) { try await startup.value }
        #expect(await peer.closeCount == 1)
        await rpc.close()
    }

    /// Local request byte budgets and malformed budgets reject work before any command write.
    /// - Throws: Unexpected valid-budget setup failure.
    @Test func budgetValidation() async throws {
        let clock = ContinuousClock(); let connector = RPCPeerConnector([])
        #expect(throws: RPCFailure.invalidConfiguration) { try RPCClient(applicationID: ApplicationID(rawValue: 0), clock: clock, connector: connector) }
        for cap in [0, -1, 65_537] {
            #expect(throws: RPCFailure.invalidConfiguration) { try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: connector, maximumPendingRequests: cap) }
            #expect(throws: RPCFailure.invalidConfiguration) { try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: connector, maximumEvents: cap) }
        }
        #expect(throws: RPCFailure.invalidConfiguration) { try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: connector, maximumPendingBytes: 0) }
        #expect(throws: RPCFailure.invalidConfiguration) { try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: connector, maximumEventBytes: 0) }
        for duration in [Duration.zero, .seconds(-1), .seconds(86_401)] {
            #expect(throws: RPCFailure.invalidConfiguration) {
                try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: connector,
                    maximumWriteDuration: duration)
            }
        }
        _ = try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: connector,
            maximumWriteDuration: .seconds(86_400))
        let peer = RPCPeer()
        let rpc = try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: RPCPeerConnector([peer]), maximumPendingBytes: 1)
        try await rpc.connect(context: context())
        await #expect(throws: RPCFailure.overloaded) { try await rpc.request(.getGuilds(), context: context()) }
        #expect(await rpc.resourceCounts().pending == 0)
        await rpc.close()
    }

    /// Virtual deadlines cancel sent requests while preserving independent session ownership.
    /// - Throws: Unexpected virtual-clock setup or runtime error.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func deadlineAndEventCancellation() async throws {
        let clock = ManualClock()
        let peer = RPCPeer()
        let rpc = try RPCClient(applicationID: ApplicationID(rawValue: 1), clock: clock, connector: RPCPeerConnector([peer]))
        let context = TransportContext(clock: clock)
        try await rpc.connect(context: context)
        let request = Task { try await rpc.request(.getGuilds(), context: .init(clock: clock, deadline: clock.now.advanced(by: .seconds(1)))) }
        _ = await peer.nextSent()
        try clock.advance(by: .seconds(1))
        await #expect(throws: TransportFailure.deadlineExceeded) { try await request.value }
        #expect(await rpc.resourceCounts().pending == 0)
        let event = Task { try await rpc.nextEvent(context: context) }
        event.cancel(); await #expect(throws: CancellationError.self) { try await event.value }
        await peer.pushJSON("{\"cmd\":\"DISPATCH\",\"evt\":\"NEXT\",\"data\":null}")
        #expect(try await rpc.nextEvent(context: context)?.name == "NEXT")
        await rpc.close()
    }
}

extension RPCClientTests {
    /// Captures connection/request success and terminal startup failure without logging peer payloads,
    /// application identifiers, request arguments or server-controlled diagnostic text.
    /// - Throws: Unexpected valid synthetic session behavior.
    @Test func structuredLoggingTracksLifecycleWithoutPayloads() async throws {
        let recorder = LogRecorder()
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let peer = RPCPeer()
            let rpc = try client([peer])
            #expect(recorder.entries.isEmpty)
            try await rpc.connect(context: context())
            let operation = Task { try await rpc.request(.getGuilds(), context: context()) }
            let request = await peer.nextSent()
            try await peer.reply(to: request, data: .string("private-rpc-payload"))
            #expect(try await operation.value == .string("private-rpc-payload"))
            await rpc.close()
            let badPeer = RPCPeer(startup: [.init(opcode: .frame, payload: Data("{\"private-rpc-error\":true}".utf8))])
            let failing = try client([badPeer])
            await #expect(throws: RPCFailure.invalidPayload) { try await failing.connect(context: context()) }
            await failing.close()
        }
        let entries = recorder.entries.filter { $0.label == "discordkit.rpc.client" }
        #expect(entries.contains { $0.level == .info && $0.metadata["dk.event"] == "rpc.connection.ready" })
        #expect(entries.contains { $0.level == .debug && $0.metadata["dk.event"] == "rpc.request.completed" })
        #expect(entries.contains { $0.level == .error && $0.metadata["dk.event"] == "rpc.connection.failed" })
        let rendered = entries.map { $0.message + String(describing: $0.metadata) }.joined()
        for secret in ["private-rpc-payload", "private-rpc-error", String(UInt64.max)] {
            #expect(!rendered.contains(secret))
        }
        let events = entries.compactMap { $0.metadata["dk.event"]?.description }
        let admission = try #require(events.firstIndex(of: "rpc.request.admitted"))
        let write = try #require(events.firstIndex(of: "rpc.write.started"))
        let reply = try #require(events.firstIndex(of: "rpc.reply.correlated"))
        let completion = try #require(events.firstIndex(of: "rpc.request.operation.completed"))
        #expect(admission < write && write < reply && reply < completion)
        #expect(entries.contains { $0.metadata["dk.event"] == "rpc.request.admitted" && $0.metadata["dk.pending"]?.description == "1" })
        #expect(entries.contains { $0.metadata["dk.event"] == "rpc.reply.correlated" && $0.metadata["dk.pending_bytes"]?.description == "0" })
        #expect(entries.allSatisfy { $0.metadata["dk.event"] != nil && $0.metadata["dk.module"] == "rpc" })
        #expect(entries.contains { $0.metadata["dk.event"] == "rpc.request.operation.completed" && $0.metadata["dk.duration_ns"] != nil })
    }
}

extension RPCClientTests {
    /// Correlates queued requests across one shared writer and reverse-ordered replies without peer IDs.
    /// - Throws: Unexpected synthetic exchange or missing diagnostic continuity.
    @Test func queuedRequestsKeepIndependentDiagnosticSpans() async throws {
        let recorder = LogRecorder()
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let peer = RPCPeer()
            let rpc = try client([peer])
            try await rpc.connect(context: context())
            await peer.holdWrites()
            let first = Task { try await rpc.request(.getGuilds(), context: context()) }
            let firstWire = await peer.nextSent()
            let second = Task { try await rpc.request(.getGuilds(), context: context()) }
            for _ in 0..<10_000 {
                if await rpc.resourceCounts().pending == 2 { break }
                await Task.yield()
            }
            let pending = await rpc.resourceCounts().pending
            await peer.releaseWrites()
            #expect(pending == 2)
            let secondWire = await peer.nextSent()
            try await peer.reply(to: secondWire, data: .null)
            _ = try await second.value
            try await peer.reply(to: firstWire, data: .null)
            _ = try await first.value
            await rpc.close()
        }
        let entries = recorder.entries.filter { $0.label == "discordkit.rpc.client" }
        let nested = recorder.entries.filter { $0.label == "discordkit.rpc.test_transport" && $0.metadata["dk.event"] == "test.rpc.transport.send" }
        let admitted = entries.filter { $0.metadata["dk.event"] == "rpc.request.admitted" }
        let writes = entries.filter { $0.metadata["dk.event"] == "rpc.write.started" }
        let replies = entries.filter { $0.metadata["dk.event"] == "rpc.reply.correlated" }
        #expect(admitted.count == 2 && writes.count == 2 && replies.count == 2)
        #expect(Set(admitted.compactMap { $0.metadata["dk.span_id"]?.description }).count == 2)
        #expect(writes.map { $0.metadata["dk.span_id"] } == admitted.map { $0.metadata["dk.span_id"] })
        #expect(nested.count == 2)
        #expect(nested.map { $0.metadata["dk.span_id"] } == admitted.map { $0.metadata["dk.span_id"] })
        #expect(nested.map { $0.metadata["dk.trace_id"] } == admitted.map { $0.metadata["dk.trace_id"] })
        #expect(replies.map { $0.metadata["dk.span_id"] } == admitted.reversed().map { $0.metadata["dk.span_id"] })
        #expect(replies.map { $0.metadata["dk.trace_id"] } == admitted.reversed().map { $0.metadata["dk.trace_id"] })
    }
}
