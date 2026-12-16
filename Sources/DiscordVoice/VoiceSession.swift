// File: Sources/DiscordVoice/VoiceSession.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordMedia
import DiscordModels
import DiscordTransport
import DiscordVoiceCodecs
import DiscordVoiceCrypto
import Foundation

/// Classifies an injected backend's authorization failure without importing its implementation.
/// Only a temporary absence of a usable media epoch should return `isPending == true`.
/// Unknown and terminal errors close the supervised session; custom backends that previously
/// relied on every authorization error being retried must explicitly adopt this contract.
public protocol VoiceAuthorizationFailure: Error {
    /// Whether later authenticated signaling may establish this exact authorization epoch.
    var isPending: Bool {
        /// Supplies the synchronous classification used when authorization throws.
        get
    }
}

/// Injected owned DAVE signaling and complete-frame protection for one exact session.
/// Implementations serialize bounded cryptographic admission and authenticate actual MLS state.
/// Voice never imports a concrete DAVE implementation or trusts a boolean readiness flag.
public protocol VoiceSessionE2EE: VoiceFrameTransformer {
    /// Starts the authenticated negotiated version without opening a transport.
    /// - Parameter protocolVersion: Nonzero version from Session Description.
    /// - Returns: Ordered commands to send exactly once.
    /// - Throws: Cancellation, closure, version, key-establishment or admission failures.
    func start(protocolVersion: UInt16) async throws -> [VoiceGatewayFrame]
    /// Processes one authenticated DAVE or membership control in socket order.
    /// - Parameters:
    ///   - frame: Validated server control for this exact session.
    ///   - now: Nonnegative monotonically increasing seconds in the injected clock domain.
    /// - Returns: Bounded commands to send in order without replay.
    /// - Throws: Cancellation, malformed signaling, membership, epoch or key failures.
    func receive(_ frame: VoiceGatewayFrame, now: TimeInterval) async throws -> [VoiceGatewayFrame]
    /// Checks live MLS readiness and exact identity before authorizing the copied reducer.
    /// - Parameter state: Reducer currently awaiting E2EE.
    /// - Returns: Ready reducer only if current membership, epoch and identity match.
    /// - Throws: A `VoiceAuthorizationFailure` with `isPending == true` only for a temporary
    ///   unavailable epoch. Cancellation and all other failures terminate supervision.
    func authorizeGateway(_ state: VoiceGatewaySessionState) async throws -> VoiceGatewaySessionState
    /// Associates an authenticated Ready/Speaking SSRC with its account.
    /// - Parameters:
    ///   - ssrc: Audio source; RTP packets cannot establish this binding.
    ///   - userID: Nonzero authenticated account.
    /// - Throws: Closure, capacity or conflicting binding failures.
    func bindSSRC(_ ssrc: UInt32, userID: UserID) async throws
    /// Removes a departed account's source mapping; repeated removal is harmless.
    /// - Parameter userID: Account from an authenticated disconnect control.
    func removeParticipant(_ userID: UserID) async
    /// Rejects new work, awaits admitted operations and releases ephemeral keys idempotently.
    func close() async
}

/// Lets a package backend apply the supervisor's proposal output bound before publishing state.
package protocol VoiceSessionBoundedProposalOutput: VoiceSessionE2EE {
    /// Processes one authenticated control in socket order with a proposal output budget.
    /// - Parameters:
    ///   - frame: Validated server control for this session.
    ///   - now: Monotonic seconds in the injected clock domain.
    ///   - maximumProposalOutputBytes: Complete outbound proposal-command byte cap, including the opcode.
    /// - Returns: Ordered client controls. A candidate over this budget produces no command.
    /// - Throws: Cancellation, admission, signaling, or other backend failures.
    func receive(_ frame: VoiceGatewayFrame, now: TimeInterval,
                 maximumProposalOutputBytes: Int) async throws -> [VoiceGatewayFrame]
}

/// Sanitized supervised-session errors; no token, endpoint, key or payload is retained.
public enum VoiceSessionFailure: Error, Sendable, Equatable {
    case invalidEndpoint, alreadyRunning, unavailable, connectionLost, retryExhausted
    case peerClosed(Int), rejoinRequired, participantCapacity, concurrentPlayback
}

/// Explicit time, retry and memory policy for one supervised Voice v8 session.
public struct VoiceSessionConfiguration: Sendable {
    public let handshakeTimeout: Duration
    public let operationTimeout: Duration
    public let retryDelay: Duration
    public let maximumReconnectAttempts: Int
    /// Maximum bytes in a complete inbound or outbound Voice control, including framing.
    /// Also bounds the aggregate size of early controls buffered before E2EE starts.
    public let maximumFrameBytes: Int
    /// Concurrent decoder/source cap; departed sources release this live budget.
    public let maximumReceiveStreams: Int
    /// Lifetime authenticated SSRC replay-window cap for one transport key; departure does not release it.
    public let maximumReceiveHistoryStreams: Int
    public let maximumMediaBytes: Int

    /// Preserves the original configuration API with at least 256 retained replay windows.
    /// - Parameters:
    ///   - handshakeTimeout: Positive post-HELLO negotiation bound through one day, default 30 seconds.
    ///   - operationTimeout: Positive per connect/write/discovery bound through one day, default ten seconds.
    ///   - retryDelay: Positive retry spacing through one day, default one second.
    ///   - maximumReconnectAttempts: Lifetime resumable retries, 0...30, default five.
    ///   - maximumFrameBytes: Complete control message byte cap, 256...16 MiB, default 1 MiB.
    ///   - maximumReceiveStreams: Concurrent audio-source cap, 1...1024, default 64.
    ///   - maximumMediaBytes: Aggregate jitter storage cap, 1...64 MiB, default 4 MiB.
    /// - Throws: `invalidConfiguration` for invalid limits. Retry never raises a bound.
    public init(handshakeTimeout: Duration = .seconds(30), operationTimeout: Duration = .seconds(10),
                retryDelay: Duration = .seconds(1), maximumReconnectAttempts: Int = 5,
                maximumFrameBytes: Int = 1_048_576, maximumReceiveStreams: Int = 64,
                maximumMediaBytes: Int = 4_194_304) throws {
        try self.init(handshakeTimeout: handshakeTimeout, operationTimeout: operationTimeout,
            retryDelay: retryDelay, maximumReconnectAttempts: maximumReconnectAttempts,
            maximumFrameBytes: maximumFrameBytes, maximumReceiveStreams: maximumReceiveStreams,
            maximumReceiveHistoryStreams: max(256, maximumReceiveStreams), maximumMediaBytes: maximumMediaBytes)
    }

    /// Validates independent live and lifetime receive budgets without starting work.
    /// - Parameters:
    ///   - handshakeTimeout: Positive post-HELLO negotiation bound through one day, default 30 seconds.
    ///   - operationTimeout: Positive per connect/write/discovery bound through one day, default ten seconds.
    ///   - retryDelay: Positive retry spacing through one day, default one second.
    ///   - maximumReconnectAttempts: Lifetime resumable retries, 0...30, default five.
    ///   - maximumFrameBytes: Complete control message byte cap, 256...16 MiB, default 1 MiB.
    ///   - maximumReceiveStreams: Concurrent decoder/source cap, 1...1024, default 64.
    ///   - maximumReceiveHistoryStreams: Authenticated SSRC windows retained until the key closes,
    ///     from the live limit through 65,536. This is an additional memory ceiling beyond media bytes.
    ///   - maximumMediaBytes: Aggregate jitter storage cap, 1...64 MiB, default 4 MiB.
    /// - Throws: `invalidConfiguration` for invalid limits. Departure never reduces history use.
    public init(handshakeTimeout: Duration = .seconds(30), operationTimeout: Duration = .seconds(10),
                retryDelay: Duration = .seconds(1), maximumReconnectAttempts: Int = 5,
                maximumFrameBytes: Int = 1_048_576, maximumReceiveStreams: Int = 64,
                maximumReceiveHistoryStreams: Int, maximumMediaBytes: Int = 4_194_304) throws {
        guard handshakeTimeout > .zero, handshakeTimeout <= .seconds(86_400),
              operationTimeout > .zero, operationTimeout <= .seconds(86_400),
              retryDelay > .zero, retryDelay <= .seconds(86_400),
              (0...30).contains(maximumReconnectAttempts), (256...16_777_216).contains(maximumFrameBytes),
              (1...1024).contains(maximumReceiveStreams),
              (maximumReceiveStreams...65_536).contains(maximumReceiveHistoryStreams),
              (1...67_108_864).contains(maximumMediaBytes) else {
            throw VoiceControlFailure.invalidConfiguration
        }
        self.handshakeTimeout = handshakeTimeout; self.operationTimeout = operationTimeout
        self.retryDelay = retryDelay; self.maximumReconnectAttempts = maximumReconnectAttempts
        self.maximumFrameBytes = maximumFrameBytes; self.maximumReceiveStreams = maximumReceiveStreams
        self.maximumReceiveHistoryStreams = maximumReceiveHistoryStreams
        self.maximumMediaBytes = maximumMediaBytes
    }

    /// Finite default policy; construction performs no I/O and cannot fail.
    public static var standard: Self { try! Self() }
}

/// Payload-free session diagnostics; counts describe this local owner, not live capacity.
public struct VoiceSessionSnapshot: Sendable {
    public let phase: VoiceGatewayPhase
    public let isRunning: Bool
    public let reconnectAttempts: Int
    public let mappedSources: Int
    public let pendingControlCount: Int
    public let pendingControlBytes: Int
    public let rejectedDatagrams: UInt64
    public let hasDatagramTransport: Bool
}

/// Owns a Voice v8 WebSocket, UDP discovery, heartbeat/resume and bounded media composition.
///
/// Construction is inert. `run()` owns structured control, heartbeat and UDP children.
/// Media codecs and consumer sources/sinks never execute in the heartbeat child. A channel,
/// token or server replacement requires a fresh session, supplied by `VoiceManager`.
/// Transport and DAVE nonces survive resumable socket replacement. Media is suspended until
/// the actual E2EE owner reauthorizes the exact reducer; there is no plaintext fallback.
public actor VoiceSession<C: Clock>: VoiceManagedSession where C.Duration == Duration {
    /// Bounded timer reports carry no backend error or credential through supervision.
    private enum AuthorizationDeadlineEvent: Sendable {
        /// The clock reached the named authorization generation's original deadline.
        case elapsed(UInt64)
        /// The clock could not schedule or complete a noncancelled deadline sleep.
        case clockFailed(UInt64)

        /// Generation of the sleeper that produced this result.
        var epoch: UInt64 {
            switch self { case .elapsed(let value), .clockFailed(let value): value }
        }
    }

    /// Selection admission follows the control socket, independently of media authorization.
    private enum MediaSinkWantsAdmission: Equatable {
        /// No current socket is eligible to send selection.
        case betweenAttempts
        /// A newly acquired socket is waiting for validated Ready or Resumed.
        case awaitingHandshake
        /// The named socket attempt accepted Ready or Resumed.
        case admitted(Int)
        /// Terminal disposal or failure of the lifetime media reader ended admission.
        case closed
    }

    public nonisolated let identity: VoiceConnectionIdentity
    private let credentials: VoiceConnectionCredentials
    private let webSocket: any WebSocketTransport
    private let makeDatagram: @Sendable (TransportContext<C>) async throws -> any DatagramTransport
    private let e2ee: any VoiceSessionE2EE
    private let clock: C
    private let configuration: VoiceSessionConfiguration
    /// Creates a fresh exclusive codec owner whenever a secure media pipeline is constructed.
    private let makeEncoder: @Sendable () throws -> any OpusPCMEncoding
    private let now: @Sendable () -> TimeInterval
    private let url: URL
    private var state: VoiceGatewaySessionState
    private var connection: (any WebSocketConnection)?
    private var datagram: (any DatagramTransport)?
    private var peer: DatagramAddress?
    private var localSSRC: UInt32?
    private var cipher: VoiceTransportCipher?
    private var media: VoiceMediaPipeline<C>?
    private var sources: [UserID: UInt32] = [:]
    private var running = false
    private var stopped = false
    /// A proven per-key replay-history limit permanently fences this session before cleanup joins.
    private var receiveHistoryExhausted = false
    private var playing = false
    private var playback: Task<Void, any Error>?
    private var writingSpeaking = false
    /// At most the serial control reader waits for a caller's in-flight Speaking write.
    private var speakingWriterWaiter: CheckedContinuation<Void, Never>?
    /// Caller intent survives membership renewal and socket Resume; encoded clients start on.
    private var desiredSpeaking = true
    /// Last successful Speaking value on the current socket, reset for each new socket.
    private var confirmedSpeaking = false
    /// Fences writes to the exact acquired socket even though the transport protocol is value-typed.
    private var socketGeneration: UInt64 = 0
    /// Marks the attempt whose heartbeat failed before any sibling can apply a late control.
    private var missedHeartbeatAttempt: UInt64?
    /// Changes only when media authority is revoked, so later authorization work has one epoch.
    private var authorizationEpoch: UInt64 = 0
    /// The one absolute authorization deadline for initial, resumed or later pending work.
    private var authorizationDeadline: C.Instant?
    /// A cancellation-aware owned sleeper; cleanup and replacement join it before returning.
    private var authorizationTimer: Task<Void, Never>?
    /// Current socket attempt's bounded expiry channel; a replacement gets its own stream.
    private var authorizationExpiry: AsyncStream<AuthorizationDeadlineEvent>.Continuation?
    /// Orders every asynchronous pipeline gate update, including explicit Speaking off.
    private var mediaGateRevision: UInt64 = 0
    /// Selection admission for the owned control socket.
    private var mediaSinkWantsAdmission: MediaSinkWantsAdmission = .betweenAttempts
    /// The sole caller-owned selection write remains reserved until its transport call returns.
    private var writingMediaSinkWants = false
    private var attempts = 0
    private var rejected: UInt64 = 0
    private var heartbeatNonce: UInt64 = 0
    private var e2eeStarted = false
    private var discoveryComplete = false
    /// Prevents new session-level admission while an authenticated media revoke is applied.
    private var suspendingMedia = false
    private var pendingMembership: [VoiceGatewayFrame] = []
    private var pendingControlBytes = 0
    /// Active and pending control ownership for the exact socket attempt only.
    private var controlQueue: VoiceControlQueue?
    private var cleanup: Task<Void, Never>?
    private var diagnosticContext: Logger.Metadata?
    private let udpSignal = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))

    /// Creates one inert exact-identity session with injected adapters and monotonic time.
    /// - Parameters:
    ///   - credentials: Fresh two-event rendezvous result; never reused on a move/replacement.
    ///   - webSocket: TLS-capable adapter; construction does not connect it.
    ///   - makeDatagram: Opens one owned bounded UDP socket when Ready arrives; partial failure
    ///     cleanup belongs to the factory. The session closes every successfully returned socket.
    ///   - e2ee: Owned exact-identity DAVE backend with shared signing identity and trusted sender.
    ///   - clock: Monotonic clock for all deadlines, pacing and DAVE time.
    ///   - configuration: Explicit finite policy, default standard.
    ///   - encoder: Owned Opus policy, default 48-kHz stereo CELT/20ms/64kbps.
    ///   - now: Optional shared monotonic seconds source, using the same origin as the DAVE
    ///     adapter. Nil uses elapsed time since session construction; callers composing a
    ///     DAVE adapter should inject one shared closure into both owners.
    ///   - makeEncoder: Optional synchronous factory for a fresh exclusively owned fixed-format
    ///     encoder per secure media pipeline. When supplied, it takes precedence over `encoder`.
    ///     The factory must perform no I/O or task work and must not return shared mutable state.
    ///     Factory and geometry errors propagate during media configuration and join cleanup.
    /// - Throws: Invalid endpoint, configuration or codec errors before acquiring resources.
    public init(credentials: VoiceConnectionCredentials, webSocket: any WebSocketTransport,
                makeDatagram: @escaping @Sendable (TransportContext<C>) async throws -> any DatagramTransport,
                e2ee: any VoiceSessionE2EE, clock: C,
                configuration: VoiceSessionConfiguration = .standard,
                encoder: OpusAudioEncoder? = nil,
                now: (@Sendable () -> TimeInterval)? = nil,
                makeEncoder: (@Sendable () throws -> any OpusPCMEncoding)? = nil) throws {
        self.credentials = credentials; identity = credentials.identity
        self.webSocket = webSocket; self.makeDatagram = makeDatagram; self.e2ee = e2ee
        self.clock = clock; self.configuration = configuration
        let origin = clock.now
        self.now = now ?? {
            let elapsed = origin.duration(to: clock.now).components
            return Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
        }
        if let makeEncoder {
            self.makeEncoder = makeEncoder
        } else {
            let builtin = try encoder ?? OpusAudioEncoder(channelCount: 2)
            self.makeEncoder = { builtin }
        }
        url = try Self.endpointURL(credentials.endpoint)
        state = try VoiceGatewaySessionState(credentials: credentials, maximumDAVEProtocolVersion: 1)
    }

    /// Runs until stopped, cancelled, irrecoverable closure or the finite retry budget expires.
    /// - Throws: Concurrent-run/closed errors, sanitized protocol errors, timeout/cancellation,
    ///   or transport/backend failures. All acquired sockets, media and E2EE keys close before return.
    /// Resumable retries preserve counters; session-invalidating codes require new Gateway credentials.
    public func run() async throws {
        try await DiscordLog.withOperation("voice.session", event: "voice.session.run") {
            try await runOwned()
        }
    }

    /// Executes the admitted supervised lifetime inside its inherited diagnostic scope.
    /// - Throws: Original session failure after all owned children and resources close.
    private func runOwned() async throws {
        guard !running else { throw VoiceSessionFailure.alreadyRunning }
        guard !stopped else { throw VoiceControlFailure.closed }
        diagnosticContext = DiscordLog.context
        let logger = DiscordLog.makeLogger("voice.session")
        logger.info("Voice session running", metadata: ["dk.event": "voice.session.running"])
        logger.trace("Voice session ownership admitted", metadata: ["dk.event": "voice.session.admitted",
            "dk.maximum_reconnect_attempts": .stringConvertible(configuration.maximumReconnectAttempts),
            "dk.maximum_receive_streams": .stringConvertible(configuration.maximumReceiveStreams),
            "dk.maximum_receive_history_streams": .stringConvertible(configuration.maximumReceiveHistoryStreams),
            "dk.maximum_media_bytes": .stringConvertible(configuration.maximumMediaBytes)])
        running = true
        do {
            try await withThrowingTaskGroup(of: Void.self) { group in
                logger.trace("Voice control and datagram children starting", metadata: ["dk.event": "voice.session.children.starting"])
                group.addTask { try await self.runConnections() }
                group.addTask { try await self.receiveMedia() }
                defer { group.cancelAll() }
                while let _ = try await group.next() {
                    if stopped { group.cancelAll(); return }
                }
            }
            await dispose(); running = false
            logger.info("Voice session stopped", metadata: ["dk.event": "voice.session.stopped"])
        } catch {
            if error is CancellationError || Task.isCancelled {
                logger.trace("Voice session cancelled", metadata: ["dk.event": "voice.session.cancelled"])
            } else {
                logger.error("Voice session failed", metadata: ["dk.event": "voice.session.failed",
                    "dk.failure": .string(Self.failureCategory(error)), "dk.phase": .string(Self.phaseCategory(state.phase))])
            }
            await dispose(); running = false
            throw error
        }
    }

    /// Supervises successive WebSocket generations while the lifetime UDP reader remains active.
    /// Cancelling a per-attempt socket task must never cancel the UDP receive, because owned
    /// adapters may close UDP on receive cancellation. Only terminal session cleanup cancels it.
    /// The first protocol, crypto, capacity or deadline failure remains causal even when
    /// cancelling sibling reads changes the native socket status during cleanup. Only an
    /// actual connection-loss result is classified from observed peer-close evidence.
    /// - Throws: Original terminal protocol/deadline errors, observed peer errors,
    ///   cancellation or exhausted resume policy; cleanup never authorizes another retry.
    private func runConnections() async throws {
        while !stopped {
            DiscordLog.makeLogger("voice.session").trace("Voice connection attempt admitted", metadata: ["dk.event": "voice.connection.attempt",
                "dk.attempt": .stringConvertible(attempts + 1), "dk.phase": .string(Self.phaseCategory(state.phase))])
            do { try await attempt(); break }
            catch {
                endMediaSinkWantsAttempt()
                if stopped { break }
                if receiveHistoryExhausted { throw VoiceSessionFailure.rejoinRequired }
                await disarmAuthorizationDeadline()
                if stopped { break }
                if receiveHistoryExhausted { throw VoiceSessionFailure.rejoinRequired }
                suspendingMedia = true
                await revokeMediaAuthorization()
                if stopped { break }
                if receiveHistoryExhausted { throw VoiceSessionFailure.rejoinRequired }
                try Task.checkCancellation()
                // Only actual socket loss or heartbeat failure permits a resume. Malformed
                // signaling, crypto, discovery, timeout and capacity failures preserve their
                // causal error before sampling status that cancellation cleanup may change.
                let lost = (error as? VoiceSessionFailure) == .connectionLost
                let missed = (error as? VoiceControlFailure) == .missedHeartbeatACK
                guard lost || missed else {
                    DiscordLog.makeLogger("voice.session").trace("Voice failure cannot resume", metadata: ["dk.event": "voice.connection.resume.rejected",
                        "dk.failure": .string(Self.failureCategory(error))])
                    throw error
                }
                let code = await (connection as? any WebSocketSessionConnection)?.peerCloseCode()
                if stopped { break }
                if receiveHistoryExhausted { throw VoiceSessionFailure.rejoinRequired }
                if let code, !Self.canResume(closeCode: code) {
                    if lost { throw VoiceSessionFailure.peerClosed(code) }
                    throw error
                }
                guard let resumable = connection as? any WebSocketSessionConnection else {
                    throw VoiceSessionFailure.rejoinRequired
                }
                // A selected handshake without Session Description needs a fresh join, not a retry.
                let needsFreshIdentify = state.selectedMode == nil
                state.connectionLost()
                suspendingMedia = false
                guard state.phase != .closed else { throw VoiceSessionFailure.rejoinRequired }
                guard attempts < configuration.maximumReconnectAttempts else {
                    throw VoiceSessionFailure.retryExhausted
                }
                if needsFreshIdentify { await resetPartialDiscovery() }
                if stopped { break }
                try Task.checkCancellation()
                attempts += 1
                DiscordLog.makeLogger("voice.session").notice("Voice connection resuming", metadata: ["dk.event": "voice.connection.resuming",
                    "dk.attempt": .stringConvertible(attempts)])
                await resumable.closeForReconnect(); connection = nil
                if stopped { break }
                try Task.checkCancellation()
                try await clock.sleep(until: clock.now.advanced(by: configuration.retryDelay), tolerance: nil)
            }
        }
    }

    /// Releases only pre-selection UDP and early control ownership before fresh Identify.
    /// The attempt task group has already joined its reader and worker; a genuine Resume
    /// never calls this path and keeps the lifetime UDP reader and packet histories.
    private func resetPartialDiscovery() async {
        let oldUDP = datagram
        datagram = nil; peer = nil; localSSRC = nil; discoveryComplete = false
        pendingMembership.removeAll(); pendingControlBytes = 0
        let attemptedUsers = Array(sources.keys)
        sources.removeAll()
        await oldUDP?.close()
        for user in attemptedUsers { await e2ee.removeParticipant(user) }
    }

    /// Stops all owned resources idempotently, including in-flight reads and playback gates.
    /// The caller that owns `run()` should also await that task to join its structured children.
    /// No leave command is sent here; `VoiceManager.leave` owns main-Gateway control.
    public func stop() async { await dispose() }

    /// Reports numeric state without exposing any credential or packet contents.
    /// - Returns: Current phase, retry/source/rejection counts and ownership flags.
    public func snapshot() -> VoiceSessionSnapshot {
        .init(phase: state.phase, isRunning: running, reconnectAttempts: attempts,
              mappedSources: sources.count, pendingControlCount: pendingMembership.count,
              pendingControlBytes: pendingControlBytes, rejectedDatagrams: rejected,
              hasDatagramTransport: datagram != nil)
    }

    /// Obtains the bounded encoded/PCM send, playout and recording surface after E2EE readiness.
    /// - Returns: The owned pipeline, or nil while connecting/suspended/closed. Retained references
    ///   remain authorization-gated on later control transitions and close.
    public func mediaPipeline() -> VoiceMediaPipeline<C>? { state.phase == .ready && !suspendingMedia ? media : nil }

    /// Publishes Speaking before audio, or records off intent during media renewal.
    /// - Parameter speaking: True for microphone audio bit one; false clears all bits.
    /// - Throws: Unavailable/closed state, overlapping speaking write, stale socket/epoch,
    ///   cancellation or transport error. A failed on write cannot open outbound media.
    /// Off intent revokes outbound admission before its write and survives renewal/Resume.
    /// One caller owns a write at a time; no ambiguous command is retried automatically.
    public func setSpeaking(_ speaking: Bool) async throws {
        try Task.checkCancellation()
        guard !stopped, state.phase != .closed else { throw VoiceControlFailure.closed }
        guard let pipeline = media else { throw VoiceSessionFailure.unavailable }
        if !speaking, writingSpeaking, state.phase == .ready, !suspendingMedia {
            desiredSpeaking = false
            let revision = reserveMediaGateRevision()
            await pipeline.setSessionGates(authorized: true, sendingAllowed: false, revision: revision)
            return
        }
        if !speaking, state.phase != .ready || suspendingMedia {
            guard running, state.phase == .awaitingE2EE || state.phase == .reconnecting ||
                    state.phase == .resuming || (state.phase == .ready && suspendingMedia) else {
                throw VoiceSessionFailure.unavailable
            }
            desiredSpeaking = false
            let revision = reserveMediaGateRevision()
            await pipeline.setSessionGates(authorized: false, sendingAllowed: false, revision: revision)
            return
        }
        guard state.phase == .ready, !suspendingMedia,
              let localSSRC, let socket = connection, !writingSpeaking else {
            throw VoiceSessionFailure.unavailable
        }
        let epoch = authorizationEpoch, generation = socketGeneration
        desiredSpeaking = speaking
        writingSpeaking = true; defer { releaseSpeakingWriter() }
        if !speaking {
            let revision = reserveMediaGateRevision()
            await pipeline.setSessionGates(authorized: true, sendingAllowed: false, revision: revision)
            guard isCurrentReady(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else {
                throw VoiceControlFailure.staleGeneration
            }
        }
        try await sendSpeaking(speaking, ssrc: localSSRC, on: socket)
        guard isCurrentReady(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else {
            throw VoiceControlFailure.staleGeneration
        }
        confirmedSpeaking = speaking
        if speaking {
            if desiredSpeaking {
                let revision = reserveMediaGateRevision()
                await pipeline.setSessionGates(authorized: true, sendingAllowed: true, revision: revision)
                guard isCurrentReady(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else {
                    throw VoiceControlFailure.staleGeneration
                }
            }
            if !desiredSpeaking {
                let revision = reserveMediaGateRevision()
                await pipeline.setSessionGates(authorized: true, sendingAllowed: false, revision: revision)
                guard isCurrentReady(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else {
                    throw VoiceControlFailure.staleGeneration
                }
                try await sendSpeaking(false, ssrc: localSSRC, on: socket)
                guard isCurrentReady(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else {
                    throw VoiceControlFailure.staleGeneration
                }
                confirmedSpeaking = false
            }
        }
    }

    /// Replaces the complete incoming stream selection on the current Voice Gateway socket.
    /// Call after Gateway Ready or, on a resumed socket, after Resumed. On initial negotiation,
    /// the snapshot enters `.awaitingProtocolSelection` once Ready is accepted. The `.ready` phase
    /// also requires media authorization. An observed phase can change before the call begins.
    /// The session sends no selection by default. The caller owns reapplication after Resume.
    /// A successful write confirms transport completion only.
    /// - Parameter selection: Validated fallback and per-SSRC overrides for the current session.
    /// - Throws: `VoiceSessionFailure.unavailable` before admission or during another selection
    ///   write, `VoiceControlFailure.closed` on terminal closure, or
    ///   `VoiceControlFailure.staleGeneration` if the socket attempt ended during the write.
    ///   Frame bounds, cancellation and finite-deadline transport errors can also fail the call.
    ///   Once dispatched, failure can leave delivery uncertain. The session never retries the write.
    ///   An adapter may close the shared socket when an admitted write is cancelled or times out.
    ///   After socket loss, reapply following accepted Resumed or on a fresh session after Ready.
    public func setMediaSinkWants(_ selection: VoiceMediaSinkWants) async throws {
        try Task.checkCancellation()
        guard !stopped, mediaSinkWantsAdmission != .closed else { throw VoiceControlFailure.closed }
        guard !writingMediaSinkWants, case .admitted(let attempt) = mediaSinkWantsAdmission,
              let connection else { throw VoiceSessionFailure.unavailable }
        let frame = try VoiceGatewayFrame(mediaSinkWants: selection, limits: limits())
        try Task.checkCancellation()
        writingMediaSinkWants = true
        defer { writingMediaSinkWants = false }
        try await send(frame, on: connection)
        try Task.checkCancellation()
        guard !stopped, mediaSinkWantsAdmission != .closed else { throw VoiceControlFailure.closed }
        guard mediaSinkWantsAdmission == .admitted(attempt) else { throw VoiceControlFailure.staleGeneration }
    }

    /// Streams paced PCM from a caller-owned async source through the owned codec and DAVE path.
    /// - Parameter source: Finite or cancellation-aware normalized 48-kHz buffers matching the encoder.
    /// - Throws: Concurrent playback, source/format/codec/transport/cancellation errors. Failure stops
    ///   this session so device-unplug/source failures cannot leave a live unobserved talkspurt.
    /// Normal completion sends five authenticated silence frames then clears Speaking. Source
    /// iteration suspends independently from the structured heartbeat/control children. The
    /// session retains one playback task: stop and terminal disconnect cancel and await it,
    /// including a cooperative source parked waiting for its next buffer. Resumable socket
    /// loss and authenticated key transitions suspend source consumption until actual media
    /// reauthorization within the finite handshake budget. A frame invalidated while sending
    /// is discarded rather than replayed; format, crypto and transport failures remain terminal.
    public func play<S: AsyncSequence & Sendable>(_ source: S) async throws
    where S.Element == PCMBuffer, S.AsyncIterator: Sendable {
        guard !playing else { throw VoiceSessionFailure.concurrentPlayback }
        guard let media = mediaPipeline(), !writingSpeaking else { throw VoiceSessionFailure.unavailable }
        playing = true; defer { playing = false }
        // Reserve playback before signaling. A rejected admission has consumed no source
        // frame and must not close an otherwise healthy session.
        do { try await setSpeaking(true) }
        catch let failure as VoiceSessionFailure where failure == .unavailable { throw failure }
        catch let failure as VoiceControlFailure where failure == .staleGeneration { throw failure }
        catch { await dispose(); throw error }
        let operation = Task { [self] in
            try Task.checkCancellation()
            var iterator = source.makeAsyncIterator()
            while true {
                try await waitForPlaybackReadiness(media)
                guard let buffer = try await iterator.next() else { break }
                do { _ = try await media.send(buffer, context: context()) }
                catch let error as VoiceMediaPipelineError where error == .unauthorized || error == .staleOperation {
                    // The revocation guards fail before UDP dispatch. Drop this consumed frame;
                    // preserve the source and wait for the actual epoch owner to reauthorize.
                    try await waitForPlaybackReadiness(media)
                }
            }
            try await waitForPlaybackReadiness(media)
            try await media.sendTerminationSilence(context: context())
            try await setSpeaking(false)
        }
        playback = operation
        defer { playback = nil }
        do {
            try await withTaskCancellationHandler {
                try await operation.value
            } onCancel: { operation.cancel() }
            try Task.checkCancellation()
        } catch {
            await dispose(); throw error
        }
    }

    /// Suspends source consumption until the current session and media owner are authorized again.
    /// - Parameter media: Exact pipeline already owned by this playback operation.
    /// - Throws: Cancellation, permanent closure or the configured finite negotiation deadline.
    /// The pipeline owns pacing reset and cryptographic generations; no frame is retained or replayed.
    private func waitForPlaybackReadiness(_ media: VoiceMediaPipeline<C>) async throws {
        let deadline = clock.now.advanced(by: configuration.handshakeTimeout)
        while true {
            try Task.checkCancellation()
            guard !stopped, state.phase != .closed else { throw VoiceControlFailure.closed }
            let snapshot = await media.snapshot()
            try Task.checkCancellation()
            guard !stopped, !snapshot.closed else { throw VoiceControlFailure.closed }
            if state.phase == .ready, snapshot.authorized, snapshot.sendingAllowed { return }
            guard clock.now < deadline else { throw TransportFailure.deadlineExceeded }
            try await clock.sleep(until: min(clock.now.advanced(by: .milliseconds(20)), deadline), tolerance: nil)
        }
    }

    /// Validates Voice close policy from the current official opcode table (2026-10-18).
    /// - Parameter closeCode: Numeric peer close code; arbitrary reason text is never retained.
    /// - Returns: True only for abrupt/ordinary service loss and documented resumable cases.
    /// Authentication, invalid-session, disconnect, malformed/rate-limited/terminated calls fail closed.
    public nonisolated static func canResume(closeCode: Int) -> Bool {
        [1006, 1011, 1012, 1013, 4000, 4015].contains(closeCode)
    }

    /// Builds the explicit v8 secure URL from an authenticated bounded endpoint authority.
    /// - Parameter endpoint: Host and optional port only; schemes, credentials, paths and query are rejected.
    /// - Returns: A secure WebSocket URL with exactly the `v=8` query.
    /// - Throws: `invalidEndpoint` for malformed/empty authority or invalid port. DNS/TLS stay adapter-owned.
    private nonisolated static func endpointURL(_ endpoint: String) throws -> URL {
        guard !endpoint.isEmpty, endpoint.utf8.count <= 4_096,
              !endpoint.contains(where: { $0.isWhitespace || $0 == "/" || $0 == "?" || $0 == "#" || $0 == "@" }),
              var parts = URLComponents(string: "wss://" + endpoint),
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.port == nil || (1...65_535).contains(parts.port!) else { throw VoiceSessionFailure.invalidEndpoint }
        parts.path = "/"
        parts.queryItems = [URLQueryItem(name: "v", value: String(VoiceGatewayFrame.version))]
        guard let url = parts.url else { throw VoiceSessionFailure.invalidEndpoint }
        return url
    }

    /// Validates Hello for one socket generation before sending Identify or Resume and starting its children.
    /// - Throws: A terminal `invalidPayload` for a rejected Hello version, or the original protocol,
    ///   timeout or transport error. Started children are cancelled and joined.
    private func attempt() async throws {
        let logger = DiscordLog.makeLogger("voice.session")
        logger.trace("Voice WebSocket opening", metadata: ["dk.event": "voice.connection.opening"])
        let socket = try await webSocket.connectWebSocket(HTTPRequest(method: "GET", url: url), context: context())
        guard !stopped else { await socket.close(); throw VoiceControlFailure.closed }
        connection = socket
        socketGeneration &+= 1
        missedHeartbeatAttempt = nil
        confirmedSpeaking = false
        if mediaSinkWantsAdmission != .closed { mediaSinkWantsAdmission = .awaitingHandshake }
        logger.debug("Voice WebSocket acquired", metadata: ["dk.event": "voice.connection.opened"])
        logger.trace("Voice HELLO awaiting", metadata: ["dk.event": "voice.hello.waiting"])
        let helloContext = TransportContext(clock: clock, deadline: clock.now.advanced(by: configuration.operationTimeout))
        guard let message = try await socket.receive(context: helloContext) else { throw VoiceSessionFailure.connectionLost }
        let hello = try VoiceGatewayFrame(message, limits: limits())
        guard hello.opcode == 8 else { throw VoiceControlFailure.invalidTransition }
        try await consume(hello)
        logger.trace("Voice HELLO validated", metadata: ["dk.event": "voice.hello.validated"])
        guard let interval = state.heartbeatIntervalMilliseconds else { throw VoiceControlFailure.invalidPayload }
        logger.trace("Voice handshake supervisors starting", metadata: ["dk.event": "voice.handshake.children.starting",
            "dk.heartbeat_interval_ms": .stringConvertible(interval)])
        let expiry = AsyncStream<AuthorizationDeadlineEvent>.makeStream(bufferingPolicy: .bufferingNewest(1))
        authorizationExpiry = expiry.continuation
        defer { authorizationExpiry?.finish(); authorizationExpiry = nil }
        armAuthorizationDeadline()
        let generation = socketGeneration
        controlQueue = try VoiceControlQueue(maximumFrameBytes: configuration.maximumFrameBytes)
        let controlWake = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        defer {
            controlWake.continuation.finish()
            if socketGeneration == generation { controlQueue?.close(); controlQueue = nil }
        }
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await self.receiveControls(socket, generation: generation, wake: controlWake.continuation) }
            group.addTask { try await self.applyQueuedControls(generation: generation, wake: controlWake.stream) }
            group.addTask { try await self.heartbeat(interval: .milliseconds(Int64(interval))) }
            group.addTask { try await self.watchAuthorizationExpiry(expiry.stream) }
            defer { group.cancelAll() }
            while let _ = try await group.next() { if stopped { group.cancelAll(); return } }
        }
    }

    /// Reads one socket serially, admitting ordinary frames to the bounded FIFO worker.
    /// Validated ACKs clear heartbeat debt immediately without bypassing sequence order.
    /// - Parameters:
    ///   - socket: Exact attempt's socket; old generations never mutate the new reducer.
    ///   - generation: Logical attempt fence checked after each suspended receive.
    ///   - wake: One-slot worker notification; queue storage remains separately bounded.
    /// - Throws: EOF/loss, frame/protocol/queue failures, cancellation or transport errors.
    private func receiveControls(_ socket: any WebSocketConnection, generation: UInt64,
                                 wake: AsyncStream<Void>.Continuation) async throws {
        defer { endMediaSinkWantsAttempt() }
        while !stopped {
            let message: WebSocketMessage
            do {
                guard let received = try await socket.receive(context: TransportContext(clock: clock)) else {
                    throw VoiceSessionFailure.connectionLost
                }
                message = received
            } catch is CancellationError {
                if missedHeartbeatAttempt == generation { throw VoiceControlFailure.missedHeartbeatACK }
                throw CancellationError()
            }
            catch let failure as TransportFailure where failure != .closed {
                if missedHeartbeatAttempt == generation { throw VoiceControlFailure.missedHeartbeatACK }
                throw failure
            }
            catch {
                if missedHeartbeatAttempt == generation { throw VoiceControlFailure.missedHeartbeatACK }
                throw VoiceSessionFailure.connectionLost
            }
            try ensureCurrentAttempt(generation)
            let bytes: Int
            switch message {
            case .text(let value): bytes = value.utf8.count
            case .binary(let value): bytes = value.count
            }
            let frame = try VoiceGatewayFrame(message, limits: limits())
            guard controlQueue != nil else { throw VoiceControlFailure.staleGeneration }
            let applied: [UInt16]
            if frame.opcode == 6 {
                var candidate = state
                try candidate.acknowledgeHeartbeat(frame)
                applied = try controlQueue!.enqueue(frame, byteCount: bytes, acknowledged: true)
                state = candidate
                DiscordLog.makeLogger("voice.session").trace("Voice heartbeat ACK processed", metadata: [
                    "dk.event": "voice.heartbeat.ack"])
            } else {
                applied = try controlQueue!.enqueue(frame, byteCount: bytes)
                wake.yield(())
            }
            for sequence in applied { state.commitAppliedSequence(sequence) }
        }
    }

    /// Applies dependent controls in wire order while the sole reader continues admitting ACKs.
    /// - Parameters:
    ///   - generation: Exact socket attempt whose queue and reducer this worker owns.
    ///   - wake: Bounded signal emitted when at least one ordinary control is admitted.
    /// - Throws: The first effect, cancellation, queue or stale-attempt failure.
    private func applyQueuedControls(generation: UInt64, wake: AsyncStream<Void>) async throws {
        for await _ in wake {
            try ensureCurrentAttempt(generation)
            while let work = controlQueue?.claimNext() {
                try await consume(work.frame, commitSequence: false, attempt: generation)
                try ensureCurrentAttempt(generation)
                guard controlQueue != nil else { throw VoiceControlFailure.staleGeneration }
                let applied = try controlQueue!.complete(work.id)
                for sequence in applied { state.commitAppliedSequence(sequence) }
            }
        }
    }

    /// Schedules authoritative HELLO intervals and detects missing ACK before another send.
    /// - Parameter interval: Positive server interval; READY's obsolete interval is ignored.
    /// - Throws: Cancellation, missed ACK, nonce exhaustion or write errors.
    private func heartbeat(interval: Duration) async throws {
        defer { endMediaSinkWantsAttempt() }
        var next = clock.now.advanced(by: interval)
        while !stopped {
            try await clock.sleep(until: next, tolerance: nil)
            guard !stopped else { return }
            do { try state.heartbeatDeadlineElapsed() }
            catch {
                missedHeartbeatAttempt = socketGeneration
                suspendingMedia = true
                DiscordLog.makeLogger("voice.session").trace("Voice heartbeat ACK missed", metadata: [
                    "dk.event": "voice.heartbeat.missed"])
                throw error
            }
            guard heartbeatNonce < UInt64.max else { throw VoiceControlFailure.invalidConfiguration }
            heartbeatNonce += 1
            try await send(state.heartbeat(nonce: heartbeatNonce))
            next = clock.now.advanced(by: interval)
        }
    }

    /// Waits for UDP creation, then admits datagrams independently of control work.
    /// - Throws: Socket loss/cancellation, or `rejoinRequired` when an authenticated new
    ///   SSRC exceeds this key's retained replay history. Routine malformed media is counted.
    private func receiveMedia() async throws {
        defer {
            mediaSinkWantsAdmission = .closed
        }
        if !discoveryComplete {
            for await _ in udpSignal.stream { if discoveryComplete || stopped { break } }
        }
        guard let datagram else { return }
        while !stopped {
            guard let packet = try await datagram.receiveDatagram(context: TransportContext(clock: clock)) else {
                if stopped { return }; throw VoiceSessionFailure.connectionLost
            }
            guard let media else { continue }
            do { try await media.receive(packet) }
            catch is CancellationError { throw CancellationError() }
            catch VoiceCryptoError.receiveStreamLimit {
                receiveHistoryExhausted = true
                suspendingMedia = true
                endMediaSinkWantsAttempt()
                try? state.suspendMedia()
                authorizationEpoch &+= 1
                let revision = reserveMediaGateRevision()
                await media.setSessionGates(authorized: false, sendingAllowed: false, revision: revision)
                if stopped { return }
                DiscordLog.makeLogger("voice.session").error("Voice receive history exhausted", metadata: [
                    "dk.event": "voice.media.receive.history_exhausted",
                    "dk.reason": "receive_stream_history_exhausted"])
                throw VoiceSessionFailure.rejoinRequired
            }
            catch { if rejected < UInt64.max { rejected += 1 } }
        }
    }

    /// Reports only the current expired authorization epoch to the attempt task group.
    /// An obsolete expiry cannot close a recovered or replaced socket generation.
    /// - Parameter stream: Bounded event stream owned by the exact socket attempt.
    /// - Throws: Cancellation or the current epoch's finite handshake deadline.
    private func watchAuthorizationExpiry(_ stream: AsyncStream<AuthorizationDeadlineEvent>) async throws {
        for await event in stream {
            try Task.checkCancellation()
            guard !stopped, authorizationEpoch == event.epoch, let deadline = authorizationDeadline,
                  state.phase != .ready || suspendingMedia else { continue }
            let revision = reserveMediaGateRevision()
            await media?.setSessionGates(authorized: false, sendingAllowed: false, revision: revision)
            guard !stopped, authorizationEpoch == event.epoch, authorizationDeadline == deadline,
                  state.phase != .ready || suspendingMedia else { continue }
            endMediaSinkWantsAttempt()
            let reason: String
            switch event { case .elapsed: reason = "elapsed"; case .clockFailed: reason = "clock_failed" }
            DiscordLog.makeLogger("voice.session").warning("Voice authorization deadline failed", metadata: [
                "dk.event": "voice.handshake.expired", "dk.phase": .string(Self.phaseCategory(state.phase)),
                "dk.reason": .string(reason)])
            switch event {
            case .elapsed: throw TransportFailure.deadlineExceeded
            case .clockFailed: throw VoiceSessionFailure.unavailable
            }
        }
    }

    /// Reduces one control and executes its bounded ownership effects.
    /// - Parameters:
    ///   - frame: Complete authenticated socket frame.
    ///   - commitSequence: False until a queued frame's awaited effect finishes.
    ///   - attempt: Exact socket generation for queued work, nil for the initial Hello.
    /// - Throws: Protocol, discovery, crypto, bounds or send failures; no command is retried.
    private func consume(_ frame: VoiceGatewayFrame, commitSequence: Bool = true,
                         attempt: UInt64? = nil) async throws {
        let logger = DiscordLog.makeLogger("voice.session")
        let suspendsAuthorizedMedia = state.phase == .ready && (21...31).contains(frame.opcode)
        if suspendsAuthorizedMedia {
            suspendingMedia = true
            await revokeMediaAuthorization(armDeadline: true)
            guard !stopped else { throw VoiceControlFailure.closed }
        }
        defer { if suspendsAuthorizedMedia { suspendingMedia = false } }
        logger.trace("Voice control admitted", metadata: ["dk.event": "voice.control.admitted",
            "dk.opcode": .stringConvertible(frame.opcode), "dk.phase": .string(Self.phaseCategory(state.phase))])
        let effect: VoiceGatewayEffect
        do {
            effect = try state.receiveReportingHelloVersionRejection(frame, commitSequence: commitSequence)
        } catch let rejection as VoiceGatewayHelloVersionRejection {
            logger.warning("Voice Hello version rejected", metadata: [
                "dk.event": "voice.session.hello.version_rejected",
                "dk.reason": .string(rejection.rawValue),
                "dk.expected_version": .stringConvertible(VoiceGatewayFrame.version),
                "dk.connection": .string(state.phase == .reconnecting ? "reconnect" : "initial"),
            ])
            throw VoiceControlFailure.invalidPayload
        }
        if mediaSinkWantsAdmission == .awaitingHandshake, frame.opcode == 2 || frame.opcode == 9 {
            mediaSinkWantsAdmission = .admitted(attempts)
        }
        logger.trace("Voice control reduced", metadata: ["dk.event": "voice.control.reduced",
            "dk.opcode": .stringConvertible(frame.opcode), "dk.phase": .string(Self.phaseCategory(state.phase))])
        guard !stopped else { throw VoiceControlFailure.closed }
        if let attempt { try ensureCurrentAttempt(attempt) }
        switch effect {
        case .send(let frame): try await send(frame)
        case .discoverUDP(let server):
            logger.debug("Voice datagram discovery starting", metadata: ["dk.event": "voice.discovery.started"])
            guard let attempt else { throw VoiceControlFailure.invalidTransition }
            try ensureDiscoveryAttempt(attempt)
            guard datagram == nil else { throw VoiceControlFailure.invalidTransition }
            let udp = try await makeDatagram(context())
            do { try ensureDiscoveryAttempt(attempt) }
            catch { await udp.close(); throw error }
            datagram = udp; localSSRC = server.ssrc
            logger.trace("Voice datagram transport acquired", metadata: ["dk.event": "voice.discovery.transport.acquired"])
            let destination = DatagramAddress(host: server.ip, port: server.port); peer = destination
            try await udp.sendDatagram(Datagram(bytes: VoiceDiscovery.request(ssrc: server.ssrc), peer: destination), context: context())
            try ensureDiscoveryAttempt(attempt)
            let response = try await udp.receiveDatagram(context: context())
            try ensureDiscoveryAttempt(attempt)
            guard let response, response.peer == destination else {
                throw VoiceControlFailure.invalidPayload
            }
            logger.trace("Voice datagram discovery reply received", metadata: ["dk.event": "voice.discovery.reply.received"])
            let external = try VoiceDiscovery.response(response.bytes, ssrc: server.ssrc)
            try ensureDiscoveryAttempt(attempt)
            logger.trace("Voice datagram discovery reply validated", metadata: ["dk.event": "voice.discovery.reply.validated"])
            try await send(state.selectProtocol(address: external.host, port: external.port))
            try ensureCurrentAttempt(attempt)
            guard state.phase == .awaitingSessionDescription else { throw VoiceControlFailure.staleGeneration }
            logger.trace("Voice transport protocol selected", metadata: ["dk.event": "voice.discovery.protocol.selected"])
            discoveryComplete = true
            DiscordLog.makeLogger("voice.session").debug("Voice datagram discovery completed", metadata: ["dk.event": "voice.discovery.completed"])
            udpSignal.continuation.yield(())
        case .configureMedia(let description):
            logger.debug("Voice media configuration starting", metadata: ["dk.event": "voice.media.configuring"])
            guard let datagram, let peer, let localSSRC,
                  let mode = VoiceEncryptionMode(rawValue: description.mode) else { throw VoiceControlFailure.invalidTransition }
            if let attempt { try ensureCurrentAttempt(attempt) }
            try await e2ee.bindSSRC(localSSRC, userID: identity.userID)
            if let attempt { try ensureCurrentAttempt(attempt) }
            let keyOwner = try VoiceTransportCipher(mode: mode, key: description.secretKey,
                maximumReceiveStreams: configuration.maximumReceiveHistoryStreams)
            cipher = keyOwner
            let pipeline = try VoiceMediaPipeline(clock: clock, transport: datagram, peer: peer, cipher: keyOwner,
                transformer: e2ee, ssrc: localSSRC, encoder: makeEncoder(),
                maximumReceiveStreams: configuration.maximumReceiveStreams, maximumBufferedBytes: configuration.maximumMediaBytes)
            await pipeline.claimSessionGateAuthority()
            if let attempt {
                do { try ensureCurrentAttempt(attempt) }
                catch { await pipeline.close(); throw error }
            }
            guard !stopped else { await pipeline.close(); throw VoiceControlFailure.closed }
            media = pipeline
            await pipeline.setSessionGates(authorized: false, sendingAllowed: false,
                revision: mediaGateRevision)
            if let attempt { try ensureCurrentAttempt(attempt) }
            for (user, source) in sources {
                try await e2ee.bindSSRC(source, userID: user)
                if let attempt { try ensureCurrentAttempt(attempt) }
                try await pipeline.registerReceiveStream(ssrc: source,
                    maximumBytes: min(262_144, configuration.maximumMediaBytes))
                if let attempt { try ensureCurrentAttempt(attempt) }
            }
            logger.trace("Voice E2EE establishment starting", metadata: ["dk.event": "voice.e2ee.starting"])
            let commands = try await e2ee.start(protocolVersion: description.daveProtocolVersion)
            if let attempt { try ensureCurrentAttempt(attempt) }
            logger.trace("Voice E2EE establishment commands prepared", metadata: ["dk.event": "voice.e2ee.commands.prepared",
                "dk.commands": .stringConvertible(commands.count)])
            for command in commands {
                if let attempt { try ensureCurrentAttempt(attempt) }
                try await send(command)
            }
            if let attempt { try ensureCurrentAttempt(attempt) }
            guard !stopped else { throw VoiceControlFailure.closed }
            e2eeStarted = true
            DiscordLog.makeLogger("voice.session").debug("Voice media configured", metadata: ["dk.event": "voice.media.configured"])
            logger.trace("Voice early controls draining", metadata: ["dk.event": "voice.control.early.draining",
                "dk.pending": .stringConvertible(pendingMembership.count), "dk.pending_bytes": .stringConvertible(pendingControlBytes)])
            let pending = pendingMembership; pendingMembership.removeAll(); pendingControlBytes = 0
            for event in pending { try await processE2EE(event, attempt: attempt) }
            try await authorizeIfAvailable()
        case .processE2EE(let frame):
            if e2eeStarted { try await processE2EE(frame, attempt: attempt) } else { try retainEarlyControl(frame) }
        case .event(let frame): try await membership(frame, attempt: attempt)
        case .none:
            if frame.opcode == 9 { try await authorizeIfAvailable() }
        }
        guard !stopped else { throw VoiceControlFailure.closed }
        if let attempt { try ensureCurrentAttempt(attempt) }
    }

    /// Applies DAVE signaling once and keeps media suspended until the actual epoch is available.
    /// - Parameters:
    ///   - frame: DAVE/member server control.
    ///   - attempt: Exact socket owner whose returned commands may be sent.
    /// - Throws: Backend or transport errors; all returned commands are sent once in order.
    private func processE2EE(_ frame: VoiceGatewayFrame, attempt: UInt64? = nil) async throws {
        let logger = DiscordLog.makeLogger("voice.session")
        logger.trace("Voice E2EE control processing", metadata: ["dk.event": "voice.e2ee.control.started",
            "dk.opcode": .stringConvertible(frame.opcode)])
        let receivedAt = now()
        let commands: [VoiceGatewayFrame]
        if let bounded = e2ee as? any VoiceSessionBoundedProposalOutput {
            commands = try await bounded.receive(frame, now: receivedAt,
                maximumProposalOutputBytes: configuration.maximumFrameBytes)
        } else {
            commands = try await e2ee.receive(frame, now: receivedAt)
        }
        if let attempt { try ensureCurrentAttempt(attempt) }
        logger.trace("Voice E2EE control processed", metadata: ["dk.event": "voice.e2ee.control.completed",
            "dk.commands": .stringConvertible(commands.count)])
        for command in commands {
            if let attempt { try ensureCurrentAttempt(attempt) }
            try await send(command)
        }
        if let attempt { try ensureCurrentAttempt(attempt) }
        try await authorizeIfAvailable()
    }

    /// Attempts readiness after every authenticated transition, publishing only after signaling.
    /// Backend receive failures already propagate; a pending readiness result stays suspended.
    /// - Throws: Cancellation or an admitted Speaking write/gate validation failure.
    private func authorizeIfAvailable() async throws {
        guard !stopped, !receiveHistoryExhausted, state.phase == .awaitingE2EE,
              let pipeline = media, let socket = connection, let localSSRC else { return }
        let epoch = authorizationEpoch, generation = socketGeneration
        let logger = DiscordLog.makeLogger("voice.session")
        logger.trace("Voice media authorization checking", metadata: ["dk.event": "voice.media.authorization.checking"])
        let authorized: VoiceGatewaySessionState
        do {
            authorized = try await e2ee.authorizeGateway(state)
        } catch is CancellationError { throw CancellationError() }
        catch let failure as any VoiceAuthorizationFailure where failure.isPending {
            logger.trace("Voice media authorization pending", metadata: ["dk.event": "voice.media.authorization.pending"])
            return
        } catch {
            throw error
        }
        guard isCurrentAuthorization(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else { return }
        guard try await requireAuthorizationDeadline(epoch: epoch, socketGeneration: generation,
            pipeline: pipeline) else { return }
        try state.validateAuthorization(from: authorized)
        await waitForSpeakingWriter()
        guard isCurrentAuthorization(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else { return }
        guard try await requireAuthorizationDeadline(epoch: epoch, socketGeneration: generation,
            pipeline: pipeline) else { return }
        writingSpeaking = true
        var ownsSpeakingWriter = true
        defer { if ownsSpeakingWriter { releaseSpeakingWriter() } }
        // Encoded-pipeline clients start with explicit on intent. Each newly authorized
        // outbound phase repeats that signal on the captured socket before any send gate opens.
        if desiredSpeaking {
            try await sendSpeaking(true, ssrc: localSSRC, on: socket)
            guard isCurrentAuthorization(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else { return }
            guard try await requireAuthorizationDeadline(epoch: epoch, socketGeneration: generation,
                pipeline: pipeline) else { return }
            confirmedSpeaking = true
        }
        while true {
            // An off arriving during the held on write must be confirmed before readiness.
            if !desiredSpeaking && confirmedSpeaking {
                try await sendSpeaking(false, ssrc: localSSRC, on: socket)
                guard isCurrentAuthorization(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else { return }
                guard try await requireAuthorizationDeadline(epoch: epoch, socketGeneration: generation,
                    pipeline: pipeline) else { return }
                confirmedSpeaking = false
            }
            let intent = desiredSpeaking
            let revision = reserveMediaGateRevision()
            await pipeline.setSessionGates(authorized: true, sendingAllowed: intent && confirmedSpeaking,
                revision: revision)
            guard isCurrentAuthorization(epoch: epoch, socketGeneration: generation, pipeline: pipeline) else { return }
            guard try await requireAuthorizationDeadline(epoch: epoch, socketGeneration: generation,
                pipeline: pipeline) else { return }
            guard revision == mediaGateRevision, intent == desiredSpeaking else { continue }
            try state.acceptAuthorization(from: authorized)
            suspendingMedia = false
            // Readiness is public now; release its writer before joining the old timer.
            ownsSpeakingWriter = false
            releaseSpeakingWriter()
            await disarmAuthorizationDeadline()
            guard !stopped, state.phase == .ready, authorizationEpoch == epoch,
                  socketGeneration == generation else { return }
            logger.info("Voice media authorized", metadata: ["dk.event": "voice.media.authorized"])
            return
        }
    }

    /// Sends one local Speaking command on a previously captured socket without selecting a successor.
    /// - Parameters:
    ///   - speaking: Confirmed outbound intent to publish, one for on or zero for off.
    ///   - ssrc: Local source from authenticated Ready.
    ///   - socket: Exact socket whose generation the caller checks again after suspension.
    /// - Throws: Serialization, cancellation or the bounded adapter write error.
    private func sendSpeaking(_ speaking: Bool, ssrc: UInt32, on socket: any WebSocketConnection) async throws {
        try await send(VoiceGatewayFrame(opcode: 5, data: .object([
            "speaking": voiceControlNumber(speaking ? 1 : 0), "delay": voiceControlNumber(0),
            "ssrc": voiceControlNumber(ssrc)])), on: socket)
    }

    /// Advances the session's monotonic gate revision before an asynchronous pipeline update.
    /// - Returns: Revision captured by this one update; older callbacks cannot reopen media.
    private func reserveMediaGateRevision() -> UInt64 {
        mediaGateRevision &+= 1
        return mediaGateRevision
    }

    /// Revokes old receive/send authority before later socket or membership work can publish it.
    /// A new authorization epoch begins only here, not for ACKs or repeated pending checks.
    private func revokeMediaAuthorization(armDeadline: Bool = false) async {
        authorizationEpoch &+= 1
        if armDeadline { armAuthorizationDeadline() }
        let revision = reserveMediaGateRevision()
        await media?.setSessionGates(authorized: false, sendingAllowed: false, revision: revision)
    }

    /// Starts one joined finite sleeper for the current uninterrupted authorization epoch.
    /// Repeated pending checks and heartbeat ACKs leave its absolute deadline unchanged.
    private func armAuthorizationDeadline() {
        guard !stopped, authorizationTimer == nil, let expiry = authorizationExpiry else { return }
        let deadline = clock.now.advanced(by: configuration.handshakeTimeout)
        let epoch = authorizationEpoch, clock = clock
        authorizationDeadline = deadline
        authorizationTimer = Task {
            do {
                try await clock.sleep(until: deadline, tolerance: nil)
                expiry.yield(.elapsed(epoch))
            } catch is CancellationError {
                // Only owner cancellation disarms; a spontaneous clock cancellation is terminal.
                if !Task.isCancelled { expiry.yield(.clockFailed(epoch)) }
            } catch {
                expiry.yield(.clockFailed(epoch))
            }
        }
    }

    /// Disarms and joins the one current sleeper before replacing a socket or completing readiness.
    private func disarmAuthorizationDeadline() async {
        let timer = authorizationTimer
        authorizationTimer = nil; authorizationDeadline = nil
        timer?.cancel()
        await timer?.value
    }

    /// Rejects a backend or Speaking completion at or after its original deadline.
    /// - Parameters:
    ///   - epoch: Exact authorization epoch checked again after pipeline revocation.
    ///   - socketGeneration: Captured socket generation, never inferred from a later replacement.
    ///   - pipeline: Captured media owner whose old gates are revoked on expiry.
    /// - Returns: False when a newer owner superseded this one during the gate update.
    /// - Throws: Current deadline expiry even if the watcher has not consumed its notification.
    private func requireAuthorizationDeadline(epoch: UInt64, socketGeneration: UInt64,
                                              pipeline: VoiceMediaPipeline<C>) async throws -> Bool {
        guard let deadline = authorizationDeadline, clock.now < deadline else {
            let revision = reserveMediaGateRevision()
            await pipeline.setSessionGates(authorized: false, sendingAllowed: false, revision: revision)
            guard isCurrentAuthorization(epoch: epoch, socketGeneration: socketGeneration,
                                         pipeline: pipeline) else { return false }
            throw TransportFailure.deadlineExceeded
        }
        return true
    }

    /// Checks the exact suspended authorization owner before any post-await gate or phase change.
    /// - Parameters:
    ///   - epoch: Authority generation captured before backend validation.
    ///   - socketGeneration: Logical acquired socket generation captured with the socket value.
    ///   - pipeline: Exact owned media pipeline, also held by external encoded clients.
    /// - Returns: True only while the same session is still awaiting this authorization.
    private func isCurrentAuthorization(epoch: UInt64, socketGeneration: UInt64,
                                        pipeline: VoiceMediaPipeline<C>) -> Bool {
        !stopped && !receiveHistoryExhausted && state.phase == .awaitingE2EE && authorizationEpoch == epoch &&
            self.socketGeneration == socketGeneration && media === pipeline
    }

    /// Checks a public Speaking write against the live ready phase after suspension.
    /// - Parameters:
    ///   - epoch: Authority generation captured when the caller was admitted.
    ///   - socketGeneration: Exact logical socket generation for the command.
    ///   - pipeline: Exact media owner whose outbound gate may change.
    /// - Returns: False after any revocation, replacement or terminal closure.
    private func isCurrentReady(epoch: UInt64, socketGeneration: UInt64,
                                pipeline: VoiceMediaPipeline<C>) -> Bool {
        !stopped && !suspendingMedia && state.phase == .ready && authorizationEpoch == epoch &&
            self.socketGeneration == socketGeneration && media === pipeline
    }

    /// Waits for the one public writer before reserving an authorization Speaking command.
    /// The serial control reader is the only waiter; stop resumes it during terminal cleanup.
    private func waitForSpeakingWriter() async {
        guard writingSpeaking else { return }
        await withCheckedContinuation { continuation in
            if writingSpeaking { speakingWriterWaiter = continuation }
            else { continuation.resume() }
        }
    }

    /// Releases a Speaking write and wakes its bounded authorization waiter once.
    private func releaseSpeakingWriter() {
        writingSpeaking = false
        let waiter = speakingWriterWaiter; speakingWriterWaiter = nil
        waiter?.resume()
    }

    /// Routes authenticated speaking/member events into bounded source and DAVE state.
    /// - Parameters:
    ///   - frame: Server event; unknown future events require no retained queue.
    ///   - attempt: Exact socket generation that may publish binding effects.
    /// - Throws: Malformed mappings, source-capacity, cryptographic or write errors.
    /// Closure is rechecked after binding/stream suspension so admitted backend work cannot
    /// restore session source metadata after terminal cleanup has cleared it.
    private func membership(_ frame: VoiceGatewayFrame, attempt: UInt64? = nil) async throws {
        if frame.opcode == 5 {
            guard case .json(.object(let data)) = frame.payload, case .string(let value) = data["user_id"],
                  let rawID = UInt64(value), rawID > 0, case .number(let number) = data["ssrc"],
                  let ssrc = UInt32(number.rawValue) else { throw VoiceControlFailure.invalidPayload }
            let user = UserID(rawValue: rawID)
            guard sources[user] != nil || sources.count < configuration.maximumReceiveStreams else {
                throw VoiceSessionFailure.participantCapacity
            }
            try await e2ee.bindSSRC(ssrc, userID: user)
            if let attempt {
                do { try ensureCurrentAttempt(attempt) }
                catch { await e2ee.removeParticipant(user); throw error }
            }
            guard !stopped, state.phase != .closed else { throw VoiceControlFailure.closed }
            if let previous = sources[user], previous != ssrc { await media?.removeReceiveStream(ssrc: previous) }
            if let attempt { try ensureCurrentAttempt(attempt) }
            guard !stopped, state.phase != .closed else { throw VoiceControlFailure.closed }
            if sources[user] != ssrc {
                try await media?.registerReceiveStream(ssrc: ssrc,
                    maximumBytes: min(262_144, configuration.maximumMediaBytes))
            }
            if let attempt { try ensureCurrentAttempt(attempt) }
            guard !stopped, state.phase != .closed else { throw VoiceControlFailure.closed }
            sources[user] = ssrc
            DiscordLog.makeLogger("voice.session").trace("Voice authenticated source mapping installed", metadata: ["dk.event": "voice.membership.source.installed",
                "dk.sources": .stringConvertible(sources.count)])
        } else if frame.opcode == 11 || frame.opcode == 13 {
            let wasReady = state.phase == .ready
            if wasReady {
                suspendingMedia = true
                await revokeMediaAuthorization(armDeadline: true)
                if let attempt { try ensureCurrentAttempt(attempt) }
                guard !stopped else { throw VoiceControlFailure.closed }
            }
            defer { if wasReady { suspendingMedia = false } }
            try state.suspendMedia()
            DiscordLog.makeLogger("voice.session").debug("Voice media suspended for membership transition", metadata: ["dk.event": "voice.membership.media.suspended",
                "dk.sources": .stringConvertible(sources.count)])
            if frame.opcode == 13, case .json(.object(let data)) = frame.payload,
               case .string(let value) = data["user_id"], let rawID = UInt64(value) {
                let user = UserID(rawValue: rawID)
                if let source = sources.removeValue(forKey: user) { await media?.removeReceiveStream(ssrc: source) }
                await e2ee.removeParticipant(user)
                if let attempt { try ensureCurrentAttempt(attempt) }
            }
            if e2eeStarted { try await processE2EE(frame, attempt: attempt) }
            else {
                try retainEarlyControl(frame)
            }
        }
    }

    /// Revokes selection admission before an ended socket's sibling tasks finish cleanup.
    /// Terminal admission remains permanently closed when the lifetime reader or disposal ends.
    private func endMediaSinkWantsAttempt() {
        if mediaSinkWantsAdmission != .closed { mediaSinkWantsAdmission = .betweenAttempts }
    }

    /// Writes a complete control under a finite operation deadline without replay.
    /// - Parameters:
    ///   - frame: Validated client command.
    ///   - socket: Exact previously admitted connection, or nil to use the current connection.
    /// - Throws: Closure, serialization, cancellation or transport failures.
    private func send(_ frame: VoiceGatewayFrame, on socket: (any WebSocketConnection)? = nil) async throws {
        guard !stopped, let connection = socket ?? connection else { throw VoiceControlFailure.closed }
        let logger = DiscordLog.makeLogger("voice.session")
        logger.trace("Voice control write starting", metadata: ["dk.event": "voice.control.write.started", "dk.opcode": .stringConvertible(frame.opcode)])
        try await connection.send(frame.message(limits: limits()), context: context())
        logger.trace("Voice control write completed", metadata: ["dk.event": "voice.control.write.completed", "dk.opcode": .stringConvertible(frame.opcode)])
        guard !stopped else { throw VoiceControlFailure.closed }
    }

    /// Builds a fresh operation deadline so long playback does not inherit an expired one.
    /// - Returns: Session clock with operationTimeout from the current instant.
    private func context() -> TransportContext<C> { .init(clock: clock, deadline: clock.now.advanced(by: configuration.operationTimeout)) }

    /// Rejects a canceled, stopped or replaced socket after an awaited adapter call.
    /// - Parameter generation: Logical socket generation captured before suspension.
    /// - Throws: Cancellation, `closed`, terminal receive-history exhaustion or
    ///   `staleGeneration` before stale publication.
    private func ensureCurrentAttempt(_ generation: UInt64) throws {
        guard !stopped else { throw VoiceControlFailure.closed }
        if receiveHistoryExhausted { throw VoiceSessionFailure.rejoinRequired }
        if missedHeartbeatAttempt == generation { throw VoiceControlFailure.missedHeartbeatACK }
        try Task.checkCancellation()
        guard socketGeneration == generation else { throw VoiceControlFailure.staleGeneration }
    }

    /// Keeps every suspended UDP discovery stage inside the same pre-selection attempt.
    /// - Parameter generation: Exact socket generation whose Ready requested discovery.
    /// - Throws: Cancellation or stale ownership before local state or Select Protocol changes.
    private func ensureDiscoveryAttempt(_ generation: UInt64) throws {
        try ensureCurrentAttempt(generation)
        guard state.phase == .awaitingProtocolSelection else { throw VoiceControlFailure.staleGeneration }
    }

    /// Bounds every JSON and binary control before state mutation.
    /// - Returns: Whole-frame cap with finite depth/node limits.
    private func limits() -> JSONLimits { .init(maximumBytes: configuration.maximumFrameBytes) }

    /// Retains pre-negotiation authenticated controls under both count and aggregate byte bounds.
    /// - Parameter frame: Early DAVE/member frame whose order must survive Session Description.
    /// - Throws: Closure, capacity or bounded serialization errors before retaining the complete
    ///   frame. A late admitted backend result cannot repopulate the queue after stop clears it.
    private func retainEarlyControl(_ frame: VoiceGatewayFrame) throws {
        guard !stopped else { throw VoiceControlFailure.closed }
        let count: Int
        switch try frame.message(limits: limits()) {
        case .text(let value): count = value.utf8.count
        case .binary(let value): count = value.count
        }
        guard pendingMembership.count < configuration.maximumReceiveStreams,
              count <= configuration.maximumFrameBytes - pendingControlBytes else { throw VoiceSessionFailure.participantCapacity }
        pendingMembership.append(frame); pendingControlBytes += count
        DiscordLog.makeLogger("voice.session").trace("Voice early control retained", metadata: ["dk.event": "voice.control.early.retained",
            "dk.pending": .stringConvertible(pendingMembership.count), "dk.pending_bytes": .stringConvertible(pendingControlBytes)])
    }

    /// Maps reducer phases to fixed semantic metadata without reflecting retained session state.
    /// - Parameter phase: Current pure reducer phase.
    /// - Returns: Stable lifecycle category with no associated session values.
    private nonisolated static func phaseCategory(_ phase: VoiceGatewayPhase) -> String {
        switch phase {
        case .awaitingHello: "awaiting_hello"
        case .identifying: "identifying"
        case .awaitingProtocolSelection: "awaiting_protocol_selection"
        case .awaitingSessionDescription: "awaiting_session_description"
        case .awaitingE2EE: "awaiting_e2ee"
        case .ready: "ready"
        case .reconnecting: "reconnecting"
        case .resuming: "resuming"
        case .closed: "closed"
        }
    }

    /// Classifies terminal failures into a finite vocabulary without rendering adapter errors.
    /// - Parameter error: Original causal failure, which can contain private adapter data.
    /// - Returns: A fixed diagnostic category, independent of error text and payloads.
    private nonisolated static func failureCategory(_ error: any Error) -> String {
        if error is CancellationError { return "cancelled" }
        if error as? TransportFailure == .deadlineExceeded { return "deadline" }
        if error is TransportFailure { return "transport" }
        if error is VoiceControlFailure { return "control" }
        if error is VoiceSessionFailure { return "session" }
        return "dependency"
    }

    /// Reserves terminal closure before suspension and shares complete cleanup among all callers.
    /// Resources acquired after stop are closed by their startup guards before ownership transfer.
    private func dispose() async {
        await DiscordLog.$context.withValue(diagnosticContext ?? DiscordLog.context) {
            await disposeOwned()
        }
    }

    /// Releases terminal ownership under the explicit session lifetime diagnostic scope.
    /// All callers share the same cancellation-independent cleanup task.
    private func disposeOwned() async {
        if let cleanup {
            DiscordLog.makeLogger("voice.session").trace("Voice session cleanup shared", metadata: ["dk.event": "voice.session.cleanup.shared"])
            await cleanup.value; return
        }
        DiscordLog.makeLogger("voice.session").debug("Voice session closing", metadata: ["dk.event": "voice.session.closing",
            "dk.rejected_packets": .stringConvertible(rejected), "dk.sources": .stringConvertible(sources.count)])
        mediaSinkWantsAdmission = .closed
        stopped = true; authorizationEpoch &+= 1; _ = reserveMediaGateRevision()
        let authorizationTimer = authorizationTimer
        self.authorizationTimer = nil; authorizationDeadline = nil
        authorizationTimer?.cancel(); authorizationExpiry?.finish(); authorizationExpiry = nil
        desiredSpeaking = false; confirmedSpeaking = false
        let speakingWaiter = speakingWriterWaiter; speakingWriterWaiter = nil
        speakingWaiter?.resume()
        state.close(); udpSignal.continuation.finish(); sources.removeAll(); pendingMembership.removeAll(); pendingControlBytes = 0
        let media = media, cipher = cipher, e2ee = e2ee, connection = connection, datagram = datagram
        let playback = playback
        playback?.cancel()
        self.playback = nil
        self.media = nil; self.cipher = nil; self.connection = nil; self.datagram = nil; peer = nil
        let task = Task {
            let logger = DiscordLog.makeLogger("voice.session")
            await authorizationTimer?.value
            logger.trace("Voice media ownership releasing", metadata: ["dk.event": "voice.session.cleanup.media"])
            await media?.close()
            _ = await playback?.result
            logger.trace("Voice cryptographic ownership releasing", metadata: ["dk.event": "voice.session.cleanup.crypto"])
            await cipher?.close(); await e2ee.close()
            logger.trace("Voice transport ownership releasing", metadata: ["dk.event": "voice.session.cleanup.transport"])
            await connection?.close(); await datagram?.close()
            logger.debug("Voice owned resources released", metadata: ["dk.event": "voice.session.cleanup.completed"])
        }
        cleanup = task
        await task.value
    }
}
