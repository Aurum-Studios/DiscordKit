// File: Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/ReliabilityDurationRunner.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordBenchmarkSupport
import DiscordBotDSL
import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordDSL
import DiscordGateway
import DiscordHTTP
import DiscordInteractions
import DiscordModels
import DiscordTransport
import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Joined evidence from one real-clock runtime, including bounded partial reports.
struct ReliabilityDurationEvidence: Sendable {
    let status: ReliabilityStatus
    let session: ReliabilityDurationSession?
    let checkpoints: [ReliabilityCheckpoint]
    let continuity: ReliabilityContinuity?
    let finalOwners: Int?
    /// Actual same-runtime RSS/descriptor/thread trend classification.
    let resourcePlateau: ReliabilityPlateauEvidence
}

/// One externally releasable, noncancelable fixture boundary whose registered
/// continuation is the actual held-owner witness.
private actor DurationHold {
    private var waiter: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var entries = 0
    private(set) var releases = 0

    /// Registers one current handler before suspension; cancellation joins after release.
    /// - Throws: A duplicate hold or cancellation after the owner resumes.
    func park() async throws {
        guard !released, waiter == nil else { throw LoadFailure.unexpectedResponse }
        entries += 1
        await withCheckedContinuation { waiter = $0 }
        try Task.checkCancellation()
    }

    /// Releases one registered owner or makes an early cleanup release idempotent.
    func release() {
        guard !released else { return }
        released = true
        releases += 1
        waiter?.resume()
        waiter = nil
    }

    /// Reports a stored continuation, not just route entry.
    func isParked() -> Bool { waiter != nil }
    /// Counts a live waiter and unreleased gate as separate retained fixture owners.
    func retainedOwners() -> Int { (waiter == nil ? 0 : 1) + (released ? 0 : 1) }
}

/// Fixed scalar scheduled heartbeat evidence shared by two physical socket generations.
private actor DurationHeartbeats {
    private let limitMilliseconds: Int
    private var lastSent: ContinuousClock.Instant?
    private var sent = 0
    private var acknowledged = 0
    private var maximumGap = 0
    private var missed = 0

    /// Sets one bounded cadence tolerance for the selected full or diagnostic profile.
    /// - Parameter limitMilliseconds: Positive maximum permitted scheduled gap.
    init(limitMilliseconds: Int) { self.limitMilliseconds = limitMilliseconds }

    /// Records one actual outbound scheduled heartbeat before the peer offers its ACK.
    /// - Parameter instant: Monotonic socket-send observation.
    func didSend(at instant: ContinuousClock.Instant) {
        if let lastSent {
            let gap = DurationMath.milliseconds(lastSent.duration(to: instant))
            maximumGap = max(maximumGap, gap)
            if gap > limitMilliseconds { missed += 1 }
        }
        lastSent = instant
        sent += 1
    }

    /// Counts only an ACK physically received by the shard's socket adapter.
    func didReceiveACK() { acknowledged += 1 }

    /// Copies fixed counts without retaining frame identities or timing history.
    func snapshot() -> (sent: Int, acknowledged: Int, maximumGap: Int, missed: Int) {
        (sent, acknowledged, maximumGap, missed)
    }
}

/// Bounded arithmetic for real monotonic samples; no wall-clock rounding grants work.
private enum DurationMath {
    /// Converts a nonnegative duration to whole milliseconds, saturating bad samples.
    /// - Parameter value: ContinuousClock interval.
    /// - Returns: Whole nonnegative milliseconds, or Int.max on overflow/regression.
    static func milliseconds(_ value: Duration) -> Int {
        guard value >= .zero else { return Int.max }
        let parts = value.components
        guard parts.seconds >= 0, parts.seconds <= Int64(Int.max / 1_000) else { return Int.max }
        let base = Int(parts.seconds) * 1_000
        let fractional = Int(parts.attoseconds / 1_000_000_000_000_000)
        let result = base.addingReportingOverflow(fractional)
        return result.overflow ? Int.max : result.partialValue
    }

    /// Converts an explicitly bounded schedule offset to the clock's duration.
    /// - Parameter milliseconds: Nonnegative whole milliseconds below seven days.
    /// - Returns: Matching monotonic duration.
    static func offset(_ milliseconds: Int) -> Duration { .milliseconds(Int64(milliseconds)) }

    /// Converts one nonnegative effect interval to checked histogram nanoseconds.
    /// - Parameter value: Socket receipt through typed effect completion.
    /// - Returns: Exact whole nanoseconds, or nil on invalid/overflowing evidence.
    static func nanoseconds(_ value: Duration) -> UInt64? {
        guard value >= .zero else { return nil }
        let parts = value.components
        guard parts.seconds >= 0 else { return nil }
        let seconds = UInt64(parts.seconds).multipliedReportingOverflow(by: 1_000_000_000)
        let total = seconds.partialValue.addingReportingOverflow(
            UInt64(parts.attoseconds / 1_000_000_000))
        return seconds.overflow || total.overflow ? nil : total.partialValue
    }
}

/// Fixed actual command and effect counts after one real-clock session.
private struct DurationProgressSnapshot: Sendable {
    let completed: Int
    let first: Int?
    let last: Int?
    let miss: Int?
    let duplicates: Int
    let missedSlots: Int
    let maximumLateness: Int
    let daily: [Int]
    let shapes: [Int]
    let postQuiet: Int
    let firstPostQuiet: Int
    let lastConfirmed: Int
    let latency: [ReliabilityLatencyReport]
}

/// One current ordinal's terminal observation, never a retained event history.
private enum DurationTerminal: Sendable {
    case pending, confirmed, failed
}

/// One current trusted interaction and four bounded full-population histograms.
/// No completed payload, token or per-command history is retained.
private actor DurationProgress {
    private struct Current {
        let ordinal: Int
        let shape: ReliabilityArmID
        let targetMilliseconds: Int
        var receivedAt: ContinuousClock.Instant?
        var confirmed: Set<ReliabilityLatencyClass> = []
    }

    private var anchor: ContinuousClock.Instant?
    private let quietEndMilliseconds: Int
    private let latenessLimitMilliseconds: Int
    private var current: Current?
    private var completed = 0
    private var first: Int?
    private var last: Int?
    private var miss: Int?
    private var duplicates = 0
    private var missedSlots = 0
    private var maximumLateness = 0
    private var daily = Array(repeating: 0, count: 7)
    private var shapes = Array(repeating: 0, count: ReliabilityArmID.allCases.count)
    private var postQuiet = 0
    private var firstPostQuiet = 0
    private var lastConfirmed = 0
    private var initialHistogram: BoundedHistogram
    private var botHistogram: BoundedHistogram
    private var editHistogram: BoundedHistogram
    private var followupHistogram: BoundedHistogram

    /// Creates four fixed, bounded distributions in the real receipt clock domain.
    /// - Parameters:
    ///   - quietEndMilliseconds: First renewed eligible slot offset.
    ///   - latenessLimitMilliseconds: Allowed actual confirmation lateness.
    /// - Throws: Invalid histogram dimensions.
    init(quietEndMilliseconds: Int, latenessLimitMilliseconds: Int) throws {
        self.quietEndMilliseconds = quietEndMilliseconds
        self.latenessLimitMilliseconds = latenessLimitMilliseconds
        let configuration = try HistogramConfiguration(lowerBoundNanoseconds: 0,
            upperBoundNanoseconds: ReliabilityPolicy.maximumLatencyNanoseconds,
            bucketWidthNanoseconds: ReliabilityPolicy.latencyBucketNanoseconds)
        initialHistogram = BoundedHistogram(configuration: configuration)
        botHistogram = BoundedHistogram(configuration: configuration)
        editHistogram = BoundedHistogram(configuration: configuration)
        followupHistogram = BoundedHistogram(configuration: configuration)
    }

    /// Starts the sole command clock only after real READY and heartbeat admission.
    /// - Parameter instant: Monotonic READY/first-ACK ownership boundary.
    /// - Throws: Repeated start or prior offered work.
    func start(at instant: ContinuousClock.Instant) throws {
        guard anchor == nil, current == nil, completed == 0 else {
            throw LoadFailure.unexpectedResponse
        }
        anchor = instant
    }

    /// Reserves exactly the next eligible ordinal before the scripted socket offer.
    /// - Parameters:
    ///   - ordinal: One-based fresh interaction ordinal.
    ///   - shape: Selected operation shape in the ten-position schedule.
    ///   - targetMilliseconds: READY-anchored nominal send slot.
    /// - Throws: Overlap, replay or out-of-order admission.
    func offer(_ ordinal: Int, shape: ReliabilityArmID, targetMilliseconds: Int) throws {
        guard anchor != nil, current == nil, ordinal == completed + 1 else {
            duplicates += 1
            throw LoadFailure.unexpectedResponse
        }
        current = Current(ordinal: ordinal, shape: shape,
            targetMilliseconds: targetMilliseconds)
    }

    /// Binds a real socket read to the current offered interaction before routing.
    /// - Parameters:
    ///   - ordinal: Actual wire ID interpreted as a positive bounded ordinal.
    ///   - instant: Original socket receive observation.
    /// - Throws: Missing offer, duplicate read or stale interaction identity.
    func received(_ ordinal: Int, at instant: ContinuousClock.Instant) throws {
        guard var current, current.ordinal == ordinal, current.receivedAt == nil else {
            duplicates += 1
            throw LoadFailure.unexpectedResponse
        }
        current.receivedAt = instant
        self.current = current
    }

    /// Records one genuine typed effect completion for the current command.
    /// - Parameters:
    ///   - kind: Initial, bot REST, original edit or follow-up effect family.
    ///   - ordinal: Exact current trusted interaction.
    /// - Throws: Unsupported/duplicate family or missing receipt.
    func confirmed(_ kind: ReliabilityLatencyClass, ordinal: Int) throws {
        guard var current, current.ordinal == ordinal, let receivedAt = current.receivedAt,
              Self.classes(for: current.shape).contains(kind),
              current.confirmed.insert(kind).inserted else {
            duplicates += 1
            throw LoadFailure.unexpectedResponse
        }
        self.current = current
        let elapsed = receivedAt.duration(to: ContinuousClock.now)
        switch kind {
        case .initial:
            if let sample = DurationMath.nanoseconds(elapsed) { initialHistogram.record(sample) }
            else { initialHistogram.recordLoss() }
        case .botRest:
            if let sample = DurationMath.nanoseconds(elapsed) { botHistogram.record(sample) }
            else { botHistogram.recordLoss() }
        case .originalEdit:
            if let sample = DurationMath.nanoseconds(elapsed) { editHistogram.record(sample) }
            else { editHistogram.recordLoss() }
        case .followup:
            if let sample = DurationMath.nanoseconds(elapsed) { followupHistogram.record(sample) }
            else { followupHistogram.recordLoss() }
        }
    }

    /// Completes only a command with its entire selected effect family confirmed.
    /// - Parameter ordinal: Current one-based interaction.
    /// - Throws: Missing effect or duplicate completion.
    func finish(_ ordinal: Int) throws {
        guard let anchor, let current, current.ordinal == ordinal, current.receivedAt != nil,
              current.confirmed == Self.classes(for: current.shape) else {
            duplicates += 1
            throw LoadFailure.unexpectedResponse
        }
        let elapsed = DurationMath.milliseconds(anchor.duration(to: ContinuousClock.now))
        let lateness = max(0, elapsed - current.targetMilliseconds)
        maximumLateness = max(maximumLateness, lateness)
        if lateness > latenessLimitMilliseconds { missedSlots += 1 }
        completed += 1
        first = first ?? ordinal
        last = ordinal
        lastConfirmed = elapsed
        daily[min(6, elapsed / 86_400_000)] += 1
        if let index = ReliabilityArmID.allCases.firstIndex(of: current.shape) {
            shapes[index] += 1
        }
        if current.targetMilliseconds >= quietEndMilliseconds {
            postQuiet += 1
            if firstPostQuiet == 0 { firstPostQuiet = elapsed }
        }
        self.current = nil
    }

    /// Marks the first route error for the sole waiting driver to observe.
    /// - Parameter ordinal: Failed current command.
    func fail(_ ordinal: Int) {
        miss = miss ?? ordinal
        current = nil
    }

    /// Reads only one ordinal's current scalar result; no waiter task is retained.
    /// - Parameter ordinal: Current offered interaction.
    /// - Returns: Pending, confirmed or failed for this exact ordinal.
    func terminal(for ordinal: Int) -> DurationTerminal {
        if miss == ordinal { return .failed }
        if completed == ordinal, last == ordinal { return .confirmed }
        return .pending
    }

    /// Captures content-free current route state only for a bounded timeout.
    /// - Returns: Completed count, current shape and confirmed family count.
    func timeoutState() -> (completed: Int, shape: String, families: Int) {
        (completed, current?.shape.rawValue ?? "none", current?.confirmed.count ?? 0)
    }

    /// Returns the actual complete logical command count for checkpoint samples.
    func completedCount() -> Int { completed }

    /// Copies only fixed counters and full-population bounded histograms.
    func snapshot() -> DurationProgressSnapshot {
        DurationProgressSnapshot(completed: completed, first: first, last: last, miss: miss,
            duplicates: duplicates, missedSlots: missedSlots,
            maximumLateness: maximumLateness, daily: daily, shapes: shapes,
            postQuiet: postQuiet, firstPostQuiet: firstPostQuiet,
            lastConfirmed: lastConfirmed,
            latency: [ReliabilityLatencyReport(kind: .initial,
                distribution: initialHistogram.snapshot()),
                ReliabilityLatencyReport(kind: .botRest,
                    distribution: botHistogram.snapshot()),
                ReliabilityLatencyReport(kind: .originalEdit,
                    distribution: editHistogram.snapshot()),
                ReliabilityLatencyReport(kind: .followup,
                    distribution: followupHistogram.snapshot())])
    }

    /// Selects typed traffic only. Duration positions named `.hotPartition`,
    /// `.aliasMigration` and `.mixedShards` do not themselves prove cap-eight
    /// pressure, depleted alias restriction or a second physical shard. Their
    /// separate accelerated arms own those claims; the last position is initial-only.
    /// - Parameter shape: Fixed duration schedule position.
    /// - Returns: Families whose typed outcomes must be confirmed once.
    private static func classes(for shape: ReliabilityArmID) -> Set<ReliabilityLatencyClass> {
        switch shape {
        case .stableBotRepeated, .stableBotDistinct, .aliasMigration, .hotPartition:
            [.initial, .botRest]
        case .continuation: [.initial, .originalEdit, .followup]
        default: [.initial]
        }
    }
}

/// One socket with actual Hello/Identify or Resume, READY/RESUMED and finite input.
private actor DurationSocket: WebSocketSessionConnection {
    private let input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(16))
    private let heartbeatMilliseconds: Int
    private let heartbeats: DurationHeartbeats
    private let progress: DurationProgress
    private var firstRead = true
    private var handshakeOpcode: Int?
    private var closed = false
    private var bufferedFrames = 0
    private var bufferedBytes = 0
    private var pendingHeartbeatACKs = 0

    /// Configures one inert physical peer without starting a task or clock.
    /// - Parameters:
    ///   - heartbeatMilliseconds: Positive Hello cadence for this real-clock session.
    ///   - heartbeats: Fixed aggregate send and ACK owner.
    ///   - progress: Sole current interaction receipt owner.
    init(heartbeatMilliseconds: Int, heartbeats: DurationHeartbeats, progress: DurationProgress) {
        self.heartbeatMilliseconds = heartbeatMilliseconds
        self.heartbeats = heartbeats
        self.progress = progress
    }

    /// Enqueues one complete bounded Gateway frame or fails on close/overflow.
    /// - Parameter json: Synthetic local frame with no real credential.
    /// - Throws: Retired or full peer input.
    func emit(_ json: String) throws {
        guard !closed, case .enqueued = input.continuation.yield(.text(json)) else {
            throw LoadFailure.unexpectedResponse
        }
        bufferedFrames += 1
        bufferedBytes += json.utf8.count
    }

    /// Observes a real production Identify/Resume or scheduled heartbeat write.
    /// - Parameters:
    ///   - message: Production control frame.
    ///   - context: Original deadline and cancellation owner.
    /// - Throws: Invalid framing or a full/retired ACK queue.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard !closed, case .text(let json) = message,
              case .object(let fields) = try JSONValue.parse(json),
              case .number(let opcode) = fields["op"], let value = Int(opcode.rawValue) else {
            throw LoadFailure.unexpectedResponse
        }
        if value == 2 || value == 6 { handshakeOpcode = value }
        if value == 1 {
            let sentAt = ContinuousClock.now
            try emit(Self.ackFrame)
            pendingHeartbeatACKs += 1
            await heartbeats.didSend(at: sentAt)
        }
    }

    /// Supplies Hello once and then one owned receive from the bounded frame ring.
    /// - Parameter context: Original transport deadline/cancellation authority.
    /// - Returns: One frame or nil after physical close.
    /// - Throws: Invalid context or duplicate/missing interaction receipt.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        if firstRead {
            firstRead = false
            return .text("{\"op\":10,\"d\":{\"heartbeat_interval\":\(heartbeatMilliseconds)}}")
        }
        var iterator = input.stream.makeAsyncIterator()
        let message = await iterator.next()
        let receivedAt = ContinuousClock.now
        if let message, case .text(let json) = message {
            bufferedFrames -= 1
            bufferedBytes -= json.utf8.count
            if !closed, json == Self.ackFrame {
                await heartbeats.didReceiveACK()
                pendingHeartbeatACKs -= 1
            }
            if !closed, case .object(let fields) = try? JSONValue.parse(json),
               fields["t"] == .string("INTERACTION_CREATE"),
               case .object(let payload) = fields["d"],
               case .string(let rawID) = payload["id"], let ordinal = Int(rawID) {
                try await progress.received(ordinal, at: receivedAt)
            }
        }
        return closed ? nil : message
    }

    /// Retires the generation and wakes its sole shard-owned receive.
    /// Ring draining waits until that receive task has joined.
    func close() {
        guard !closed else { return }
        closed = true
        input.continuation.finish()
    }

    /// Retires a scripted reconnect only after its admitted ACKs have left
    /// this peer. The check and close are one socket-actor operation.
    /// - Returns: Whether the live generation was deliberately closed.
    func closeAfterHeartbeats() -> Bool {
        guard !closed, pendingHeartbeatACKs == 0 else { return false }
        close()
        return true
    }

    /// Dequeues residual fixed-ring frames only after the runtime reader joined.
    /// No second iterator races the production receive owner during close.
    func drainAfterJoin() async {
        var iterator = input.stream.makeAsyncIterator()
        while let message = await iterator.next() {
            if case .text(let json) = message {
                bufferedFrames -= 1
                bufferedBytes -= json.utf8.count
            }
        }
    }
    /// Uses the same physical close when the production shard requests replacement.
    func closeForReconnect() async { close() }
    /// This synthetic peer supplies no protocol close code.
    func peerCloseCode() -> Int? { nil }
    /// Reports an actual outbound Identify or Resume write on this socket.
    func didHandshake() -> Bool { handshakeOpcode != nil }
    /// Reports a real Resume write, excluding a fresh Identify on replacement.
    func didResume() -> Bool { handshakeOpcode == 6 }
    /// Reports open and still-buffered peer ownership independently.
    func snapshot() -> (closed: Bool, frames: Int, bytes: Int) {
        (closed, bufferedFrames, bufferedBytes)
    }

    /// Complete Gateway heartbeat ACK offered only after a scheduled write.
    private static let ackFrame = #"{"op":11,"d":null}"#
}

/// Two fixed physical sockets selected only when the shard actually dials.
private actor DurationSocketTransport: WebSocketTransport {
    private let first: DurationSocket
    private let replacement: DurationSocket
    private var dials = 0

    /// Retains the two bounded peers under one dial authority.
    /// - Parameters:
    ///   - first: Initial Identify connection.
    ///   - replacement: One later Resume connection.
    init(first: DurationSocket, replacement: DurationSocket) {
        self.first = first
        self.replacement = replacement
    }

    /// Selects a fresh socket for each production dial; a third is a fixture failure.
    /// - Parameters:
    ///   - request: Validated Gateway URL.
    ///   - context: Original dial deadline/cancellation authority.
    /// - Returns: The exact selected physical peer.
    /// - Throws: Extra dial or invalid context.
    func connectWebSocket<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> any WebSocketConnection where C.Duration == Duration {
        try context.check()
        dials += 1
        if dials == 1 { return first }
        if dials == 2 { return replacement }
        throw LoadFailure.unexpectedResponse
    }

    /// Counts physical dial entries, excluding constructed but unused peers.
    func connectionCount() -> Int { dials }
}

/// Fixed peer totals from the actual typed callback, bot REST and webhook requests.
private struct DurationPeerCounts: Sendable {
    let initial: Int
    let bot: Int
    let edits: Int
    let followups: Int
    let discovery: Int
    /// Sums initial, bot REST and continuation peer sends without setup discovery.
    var effects: Int { initial + bot + edits + followups }
}

/// One in-memory HTTP peer validating the current ordinal and typed route path.
/// Its state is scalar, so a seven-day run does not retain an interaction history.
private actor DurationHTTPPeer: HTTPTransport {
    private var initial = 0
    private var bot = 0
    private var edits = 0
    private var followups = 0
    private var discovery = 0
    private var currentOrdinal = 0
    private var editForCurrent = false
    private var followupForCurrent = false

    /// Executes one real production REST descriptor against a bounded local response.
    /// - Parameters:
    ///   - request: Gateway discovery, initial callback, typed bot history or webhook effect.
    ///   - context: Original transport deadline/cancellation authority.
    /// - Returns: Complete bounded synthetic response, never an inferred confirmation.
    /// - Throws: Unexpected method, route, identity, body or extra request.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> HTTPResponse where C.Duration == Duration {
        try context.check()
        let path = request.url.path
        if request.method == "GET", path == "/api/v10/gateway/bot" {
            guard discovery == 0 else { throw LoadFailure.unexpectedResponse }
            discovery += 1
            let payload = #"{"url":"wss://gateway.discord.gg","shards":1,"session_start_limit":{"total":100,"remaining":100,"reset_after":3600000,"max_concurrency":2}}"#
            return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(payload.utf8),
                contentType: "application/json").makeStream())
        }
        if request.method == "POST", path.hasSuffix("/callback") {
            let ordinal = initial + 1
            guard path == "/api/v10/interactions/\(ordinal)/duration-\(ordinal)/callback" else {
                throw LoadFailure.unexpectedResponse
            }
            _ = try JSONValue.parse(try await ResponseBody.collect(request.body,
                maximumBytes: 65_536))
            initial += 1
            currentOrdinal = ordinal
            editForCurrent = false
            followupForCurrent = false
            return HTTPResponse(status: 204, headers: Self.callbackHeaders(
                for: Self.shape(ordinal)))
        }
        if request.method == "GET", path.contains("/channels/"),
           path.hasSuffix("/messages") {
            let shape = Self.shape(currentOrdinal)
            let major: UInt64
            switch shape {
            case .stableBotRepeated, .aliasMigration: major = 5_001
            case .stableBotDistinct, .hotPartition: major = UInt64(5_000 + currentOrdinal)
            default: throw LoadFailure.unexpectedResponse
            }
            guard path == "/api/v10/channels/\(major)/messages" else {
                throw LoadFailure.unexpectedResponse
            }
            bot += 1
            let alias = shape == .aliasMigration && (bot / 128).isMultiple(of: 2)
            let headers = [HTTPHeader(name: "X-RateLimit-Bucket",
                value: alias ? "duration-alias-b" : "duration-bot"),
                HTTPHeader(name: "X-RateLimit-Limit", value: "1000000"),
                HTTPHeader(name: "X-RateLimit-Remaining", value: "999999"),
                HTTPHeader(name: "X-RateLimit-Reset-After", value: "0.001")]
            return HTTPResponse(status: 200, headers: headers,
                body: try RequestBody(bytes: Data("[]".utf8),
                    contentType: "application/json").makeStream())
        }
        if request.method == "PATCH", path.hasSuffix("/messages/@original") {
            guard Self.shape(currentOrdinal) == .continuation, !editForCurrent,
                  path == "/api/v10/webhooks/9/duration-\(currentOrdinal)/messages/@original" else {
                throw LoadFailure.unexpectedResponse
            }
            _ = try JSONValue.parse(try await ResponseBody.collect(request.body,
                maximumBytes: 65_536))
            editForCurrent = true
            edits += 1
            return try Self.messageResponse()
        }
        if request.method == "POST", path.contains("/webhooks/") {
            guard Self.shape(currentOrdinal) == .continuation, editForCurrent,
                  !followupForCurrent,
                  path == "/api/v10/webhooks/9/duration-\(currentOrdinal)" else {
                throw LoadFailure.unexpectedResponse
            }
            _ = try JSONValue.parse(try await ResponseBody.collect(request.body,
                maximumBytes: 65_536))
            followupForCurrent = true
            followups += 1
            return try Self.messageResponse()
        }
        throw LoadFailure.unexpectedResponse
    }

    /// Reads physical handoffs by family, excluding Gateway discovery.
    func snapshot() -> DurationPeerCounts {
        DurationPeerCounts(initial: initial, bot: bot, edits: edits,
            followups: followups, discovery: discovery)
    }

    /// Selects the current ten-position command shape from its positive ordinal.
    /// - Parameter ordinal: Current one-based trusted interaction.
    /// - Returns: Fixed report shape, or the first only for an invalid preflight ordinal.
    private static func shape(_ ordinal: Int) -> ReliabilityArmID {
        ReliabilityArmID.allCases[max(0, (ordinal - 1) % ReliabilityArmID.allCases.count)]
    }

    /// Supplies only the current callback's reviewed rate-header shape.
    /// - Parameter shape: Fixed operation-shape position.
    /// - Returns: No headers, bucket-only, remaining-only or full synthetic learning.
    private static func callbackHeaders(for shape: ReliabilityArmID) -> [HTTPHeader] {
        switch shape {
        case .noHeaders: []
        case .bucketOnly: [.init(name: "X-RateLimit-Bucket", value: "duration-initial")]
        case .remainingOnly: [
            .init(name: "X-RateLimit-Limit", value: "1000000"),
            .init(name: "X-RateLimit-Remaining", value: "999999"),
            .init(name: "X-RateLimit-Reset-After", value: "0.001")]
        default: [
            .init(name: "X-RateLimit-Bucket", value: "duration-initial"),
            .init(name: "X-RateLimit-Limit", value: "1000000"),
            .init(name: "X-RateLimit-Remaining", value: "999999"),
            .init(name: "X-RateLimit-Reset-After", value: "0.001")]
        }
    }

    /// Returns one complete typed Message body for continuation mutations.
    /// - Returns: Status-200 response with bounded JSON stream.
    /// - Throws: Invalid body-stream construction.
    private static func messageResponse() throws -> HTTPResponse {
        HTTPResponse(status: 200, body: try RequestBody(bytes: Data(message.utf8),
            contentType: "application/json").makeStream())
    }

    /// Minimal synthetic Message accepted by the production typed decoder.
    private static let message =
        #"{"id":"7","channel_id":"4","author":{"id":"5","username":"local","discriminator":"0","avatar":null},"content":"local","timestamp":"2026-10-18T12:00:00Z","edited_timestamp":null,"tts":false,"mention_everyone":false,"mentions":[],"mention_roles":[],"attachments":[],"embeds":[],"pinned":false,"type":20}"#
}

/// One persistent real-clock bot composition with fixed scalar evidence.
/// The accelerated ten-arm runner separately owns two-shard and hot-cap probes.
struct ReliabilityDurationRunner: Sendable {
    private let onStorageParked: (@Sendable () -> Void)?
    private let waitForCancellation: Bool

    /// Installs an optional test-only hold notification without starting work.
    /// - Parameters:
    ///   - onStorageParked: Called after the storage continuation is actually registered.
    ///   - waitForCancellation: Test-only hold that remains parked until caller cancellation.
    init(onStorageParked: (@Sendable () -> Void)? = nil,
         waitForCancellation: Bool = false) {
        self.onStorageParked = onStorageParked
        self.waitForCancellation = waitForCancellation
    }

    /// Drives one BotRuntime, client, shard, lease and authority set on ContinuousClock.
    /// A short run is diagnostic; only 604,800 seconds may be a wall-clock candidate.
    /// - Parameters:
    ///   - schedule: Exact selected command, heartbeat, quiet and final-hour dimensions.
    ///   - durationSeconds: One real process horizon, never virtualized or restarted.
    ///   - seed: Fixed fixture seed carried through the caller's report identity.
    /// - Returns: Joined complete evidence or bounded failed/cancelled partial evidence.
    func run(schedule: ReliabilityDurationSchedule, durationSeconds: Int,
             seed: UInt64) async -> ReliabilityDurationEvidence {
        _ = seed
        let processStartedAt = ContinuousClock.now
        let startedDate = Date()
        let startedPID = getpid()
        let clock = ContinuousClock()
        var checkpoints: [ReliabilityCheckpoint] = []
        var status: ReliabilityStatus = .failed
        var session: ReliabilityDurationSession?
        var finalOwners: Int?
        var plateau: ReliabilityPlateauEvidence = .unavailable
        var anchor: ContinuousClock.Instant?
        do {
            guard (1...604_800).contains(durationSeconds) else {
                throw LoadFailure.invalidArguments
            }
            let planned = try schedule.expectedProgress(durationSeconds: durationSeconds)
            let expectedEligible = planned.daily.reduce(0, +)
            let durationMilliseconds = durationSeconds * 1_000
            let cadence = schedule.commandCadenceMilliseconds
            let totalSlots = durationMilliseconds / cadence +
                (durationMilliseconds % cadence == 0 ? 0 : 1)
            guard (1...1_000_000).contains(totalSlots), expectedEligible > 0 else {
                throw LoadFailure.invalidArguments
            }
            let quietStart = durationMilliseconds - schedule.quietMilliseconds -
                schedule.finalRenewalMilliseconds
            let quietEnd = durationMilliseconds - schedule.finalRenewalMilliseconds
            let isFull = durationSeconds == 604_800
            let heartbeatGapLimit = isFull ? 32_000 : max(1_000,
                min(schedule.heartbeatCadenceMilliseconds, durationMilliseconds) * 2)
            let heartbeats = DurationHeartbeats(limitMilliseconds: heartbeatGapLimit)
            let progress = try DurationProgress(quietEndMilliseconds: quietEnd,
                latenessLimitMilliseconds: isFull ? 30_000 : 1_000)
            let firstSocket = DurationSocket(heartbeatMilliseconds:
                schedule.heartbeatCadenceMilliseconds, heartbeats: heartbeats, progress: progress)
            let secondSocket = DurationSocket(heartbeatMilliseconds:
                schedule.heartbeatCadenceMilliseconds, heartbeats: heartbeats, progress: progress)
            let transport = DurationSocketTransport(first: firstSocket,
                replacement: secondSocket)
            let peer = DurationHTTPPeer()
            // Separate initial and continuation queues share one rate store so
            // the same token preserves learned restrictions across both lanes.
            let interactionStore = InProcessRateLimitStore<ContinuousClock.Instant>()
            let initialRate = RateLimitCoordinator(clock: clock, store: interactionStore)
            let continuationRate = RateLimitCoordinator(clock: clock,
                store: interactionStore)
            let botRate = RateLimitCoordinator(clock: clock)
            let discoveryRate = RateLimitCoordinator(clock: clock)
            let token = try BotToken("duration-local-only")
            let botREST = RESTClient(credential: .bot(token), identity: .init(),
                transport: peer, coordinator: botRate, clock: clock,
                retryPolicy: .init(maximumAttempts: 1))
            let discoveryREST = RESTClient(credential: .bot(token), identity: .init(),
                transport: peer, coordinator: discoveryRate, clock: clock,
                retryPolicy: .init(maximumAttempts: 1))
            let services = BotServiceAdapter(services: ServiceContext(rest: botREST),
                clock: clock, initialClient: { interaction in
                    RESTClient(credential: .interaction(interaction.token),
                        identity: Self.identity(for: interaction.id.rawValue),
                        transport: peer, coordinator: initialRate, clock: clock,
                        retryPolicy: .init(maximumAttempts: 1))
                }, continuationServices: { interaction in
                    ServiceContext(rest: RESTClient(
                        credential: .interaction(interaction.token),
                        identity: Self.identity(for: interaction.id.rawValue),
                        transport: peer, coordinator: continuationRate, clock: clock,
                        retryPolicy: .init(maximumAttempts: 1)))
                })
            let budget = try ClientResourceBudget()
            let leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
            let hub = GatewayEventHub(configuration: try .init())
            let acknowledgement = try InteractionAcknowledgementAdmission()
            let handlers = try GatewayHandlerAuthority(maximumActiveHandlers: 4)
            let client = DiscordClient(token: token,
                configuration: try .init(intents: [], shard: .init(
                    maximumBufferedEvents: ReliabilityPolicy.maximumQueue,
                    maximumReconnectAttempts: 1, leaseLifetime: .seconds(1_300_000),
                    retryBase: .milliseconds(1), retryMaximum: .milliseconds(1))),
                services: ServiceContext(rest: discoveryREST), transport: transport,
                clock: clock, leases: leases,
                authority: try ClientAuthority(botID: .init(rawValue: 42),
                    clock: clock, budget: budget), events: hub)
            let storageHold = DurationHold(), handlerHold = DurationHold()
            let commands = try CommandCompilation.compile(ExistingCommandFamily(
                id: "duration-session", definitions: [
                    .slash(name: "probe", description: "Offline duration probe") {}],
                routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                    let ordinal = Int(context.interaction.id.rawValue)
                    let shape = ReliabilityArmID.allCases[
                        (ordinal - 1) % ReliabilityArmID.allCases.count]
                    do {
                        if ordinal == 2 { try await storageHold.park() }
                        if ordinal == 3 { try await handlerHold.park() }
                        try await context.responder.deferResponse(ephemeral: true)
                        try await progress.confirmed(.initial, ordinal: ordinal)
                        if [.stableBotRepeated, .stableBotDistinct, .aliasMigration,
                            .hotPartition].contains(shape) {
                            let major: UInt64 = shape == .stableBotRepeated ||
                                shape == .aliasMigration ? 5_001 : UInt64(5_000 + ordinal)
                            _ = try await botREST.execute(MessageEndpoints.history(
                                channelID: .init(rawValue: major), readPolicy: nil))
                            try await progress.confirmed(.botRest, ordinal: ordinal)
                        }
                        if shape == .continuation {
                            _ = try await context.responder.editOriginal(
                                InteractionMessageEdit(content: .value("edited")))
                            try await progress.confirmed(.originalEdit, ordinal: ordinal)
                            _ = try await context.responder.followup(
                                InteractionMessageCreate(content: .value("followup")))
                            try await progress.confirmed(.followup, ordinal: ordinal)
                        }
                        try await progress.finish(ordinal)
                    } catch {
                        await progress.fail(ordinal)
                        throw error
                    }
                })]))
            let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
                commands: commands, services: services, clock: clock,
                admission: acknowledgement, authority: handlers,
                maximumPendingInteractions: ReliabilityPolicy.maximumQueue)
            let events = try EventCompilation.compile(Module(id: "duration-events") {},
                intents: [])
            let runtime = try BotRuntime(client: client, events: events,
                handlerConfiguration: .init(), handlerAuthority: handlers,
                interactions: adapter)
            let runtimeIncarnation = UUID(), authorityIncarnation = UUID()
            // Fixed role order: shared interaction rate store, bot rate store,
            // discovery rate store, lease, budget, public hub,
            // acknowledgement and handler authority.
            // These local labels track the fixed `let` owners; they are not an
            // independent external attestation of process or store incarnation.
            let storeIncarnations = (0..<8).map { _ in UUID() }
            let owner = Task { try await runtime.run() }
            var joinedOwner = false
            var sessionCompletedWithoutError = false
            var joinedCount = 0
            var firstGeneration: UInt64 = 0
            var actualQuiet = 0
            var previousPeerAtQuiet = 0
            var firstPostQuietSucceeded = false
            var finalCommandSucceeded = false
            var enteredQuiet = false
            var nextPeriodic = 5_400_000
            var eligibleOrdinal = 0
            let reconnectAfter = max(4, expectedEligible / 2)
            let holdDelay: Duration = isFull ? .milliseconds(500) : .milliseconds(12)
            let readyFrame = Self.readyFrame
            do {
                try await Self.waitFor("Identify", timeout: .seconds(10)) {
                    await firstSocket.didHandshake()
                }
                try await firstSocket.emit(readyFrame)
                try await Self.waitFor("READY", timeout: .seconds(10)) {
                    await client.snapshot().ready
                }
                try await Self.waitFor("initial scheduled ACK", timeout:
                    isFull ? .seconds(45) : .seconds(5)) {
                    let state = await client.snapshot()
                    guard state.ready, state.shards.count == 1 else { return false }
                    let shard = state.shards[0]
                    // A peer handing off the ACK is not yet proof that the
                    // Gateway actor consumed it.
                    return shard.socketGeneration == 1 &&
                        shard.pendingHeartbeatACKAge == nil && shard.lastHeartbeatACKAge != nil
                }
                firstGeneration = 1
                checkpoints.append(try await Self.checkpoint(phase: .start,
                    anchor: nil, previousPeakBytes: 0, completed: 0, client: client,
                    adapter: adapter, hub: hub, budget: budget,
                    leases: leases, rates: [initialRate, continuationRate, botRate, discoveryRate],
                    acknowledgement: acknowledgement, handlers: handlers,
                    sockets: [firstSocket, secondSocket]))
                // The baseline sample precedes the traffic interval. Starting
                // the clock before those asynchronous reads charged their
                // scheduling delay to a checkpoint required to be at zero.
                let commandAnchor = clock.now
                anchor = commandAnchor
                try await progress.start(at: commandAnchor)
                for slot in 0..<totalSlots {
                    try Task.checkCancellation()
                    let target = slot * cadence
                    if !enteredQuiet, target >= quietStart {
                        try await clock.sleep(until: commandAnchor.advanced(by:
                            DurationMath.offset(quietStart)), tolerance: .zero)
                        checkpoints.append(try await Self.checkpoint(phase: .quiescence,
                            anchor: commandAnchor, previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0,
                            completed: eligibleOrdinal,
                            client: client, adapter: adapter, hub: hub, budget: budget,
                            leases: leases, rates: [initialRate, continuationRate, botRate, discoveryRate],
                            acknowledgement: acknowledgement, handlers: handlers,
                            sockets: [firstSocket, secondSocket]))
                        previousPeerAtQuiet = await peer.snapshot().effects
                        let actualQuietStart = clock.now
                        try await clock.sleep(until: actualQuietStart.advanced(by:
                            DurationMath.offset(schedule.quietMilliseconds)), tolerance: .zero)
                        actualQuiet = DurationMath.milliseconds(
                            actualQuietStart.duration(to: clock.now))
                        guard await peer.snapshot().effects == previousPeerAtQuiet else {
                            throw LoadFailure.unexpectedResponse
                        }
                        checkpoints.append(try await Self.checkpoint(phase: .recovery,
                            anchor: commandAnchor, previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0,
                            completed: eligibleOrdinal,
                            client: client, adapter: adapter, hub: hub, budget: budget,
                            leases: leases, rates: [initialRate, continuationRate, botRate, discoveryRate],
                            acknowledgement: acknowledgement, handlers: handlers,
                            sockets: [firstSocket, secondSocket]))
                        enteredQuiet = true
                    }
                    if target >= quietStart && target < quietEnd { continue }
                    try await clock.sleep(until: commandAnchor.advanced(by:
                        DurationMath.offset(target)), tolerance: .zero)
                    eligibleOrdinal += 1
                    let shape = ReliabilityArmID.allCases[
                        (eligibleOrdinal - 1) % ReliabilityArmID.allCases.count]
                    try await progress.offer(eligibleOrdinal, shape: shape,
                        targetMilliseconds: target)
                    let selected = eligibleOrdinal <= reconnectAfter ? firstSocket : secondSocket
                    let sequence = eligibleOrdinal + 1 + (eligibleOrdinal > reconnectAfter ? 1 : 0)
                    try await selected.emit(Self.commandFrame(ordinal: eligibleOrdinal,
                        sequence: sequence))
                    if eligibleOrdinal == 2 || eligibleOrdinal == 3 {
                        let hold = eligibleOrdinal == 2 ? storageHold : handlerHold
                        try await Self.waitFor("held dependency", timeout: .seconds(10)) {
                            await hold.isParked()
                        }
                        let before = await peer.snapshot()
                        guard before.initial == eligibleOrdinal - 1 else {
                            throw LoadFailure.unexpectedResponse
                        }
                        if eligibleOrdinal == 2 {
                            onStorageParked?()
                            if waitForCancellation {
                                try await Task.sleep(for: .seconds(10))
                            }
                        }
                        try await Task.sleep(for: holdDelay)
                        await hold.release()
                    }
                    try await Self.waitForCompletion(progress, ordinal: eligibleOrdinal)
                    if eligibleOrdinal == 1, !isFull {
                        checkpoints.append(try await Self.checkpoint(phase: .steady,
                            anchor: commandAnchor, previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0,
                            completed: eligibleOrdinal,
                            client: client, adapter: adapter, hub: hub, budget: budget,
                            leases: leases, rates: [initialRate, continuationRate, botRate, discoveryRate],
                            acknowledgement: acknowledgement, handlers: handlers,
                            sockets: [firstSocket, secondSocket]))
                    }
                    if isFull, target >= nextPeriodic, target < quietStart {
                        checkpoints.append(try await Self.checkpoint(phase: .steady,
                            anchor: commandAnchor, previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0,
                            completed: eligibleOrdinal,
                            client: client, adapter: adapter, hub: hub, budget: budget,
                            leases: leases, rates: [initialRate, continuationRate, botRate, discoveryRate],
                            acknowledgement: acknowledgement, handlers: handlers,
                            sockets: [firstSocket, secondSocket]))
                        nextPeriodic += 5_400_000
                    }
                    if eligibleOrdinal == reconnectAfter {
                        try await Self.waitFor("planned reconnect ACK settlement", timeout: .seconds(10)) {
                            await firstSocket.closeAfterHeartbeats()
                        }
                        try await Self.waitFor("Resume write", timeout: .seconds(10)) {
                            await secondSocket.didHandshake()
                        }
                        guard await secondSocket.didResume() else {
                            throw LoadFailure.unexpectedResponse
                        }
                        try await secondSocket.emit(Self.resumedFrame(sequence: sequence + 1))
                        try await Self.waitFor("RESUMED", timeout: .seconds(10)) {
                            let state = await client.snapshot()
                            return state.ready && state.shards.count == 1 &&
                                state.shards[0].socketGeneration == 2
                        }
                    }
                    if target >= quietEnd, eligibleOrdinal == expectedEligible - planned.postQuiet + 1 {
                        firstPostQuietSucceeded = true
                    }
                    if eligibleOrdinal == expectedEligible { finalCommandSucceeded = true }
                }
                guard enteredQuiet, eligibleOrdinal == expectedEligible else {
                    throw LoadFailure.unexpectedResponse
                }
                try await clock.sleep(until: commandAnchor.advanced(by:
                    DurationMath.offset(durationMilliseconds)), tolerance: .zero)
                try await Self.waitFor("final ACK settlement", timeout: .seconds(10)) {
                    let beats = await heartbeats.snapshot()
                    return beats.sent == beats.acknowledged
                }
                try await runtime.shutdown()
                try await owner.value
                joinedOwner = true
                sessionCompletedWithoutError = true
                joinedCount = 1
            } catch {
                if !(error is CancellationError) {
                    let beats = await heartbeats.snapshot()
                    let summary = "reliability.duration.failure sent=\(beats.sent) "
                        + "acknowledged=\(beats.acknowledged) missed=\(beats.missed)\n"
                    FileHandle.standardError.write(Data(summary.utf8))
                }
                await storageHold.release()
                await handlerHold.release()
                owner.cancel()
                await firstSocket.close()
                await secondSocket.close()
                _ = await owner.result
                joinedOwner = true
                joinedCount = 1
                status = error is CancellationError ? .cancelled : .failed
            }
            let firstProductionClosed = await firstSocket.snapshot().closed
            let secondProductionClosed = await secondSocket.snapshot().closed
            let productionClosed = firstProductionClosed && secondProductionClosed
            await firstSocket.close()
            await secondSocket.close()
            await firstSocket.drainAfterJoin()
            await secondSocket.drainAfterJoin()
            await storageHold.release()
            await handlerHold.release()
            await initialRate.close()
            await continuationRate.close()
            await botRate.close()
            await discoveryRate.close()
            let completed = await progress.snapshot()
            let physical = await peer.snapshot()
            let beats = await heartbeats.snapshot()
            let finalClient = await client.snapshot()
            let finalAdapter = await adapter.progressSnapshot()
            let finalHub = await hub.snapshot()
            let finalBudget = await budget.snapshot()
            let finalLeases = await leases.retainedLeaseCount()
            let finalAck = await acknowledgement.snapshot()
            let finalHandlers = await handlers.snapshot()
            let finalRates = [await initialRate.snapshot(),
                await continuationRate.snapshot(), await botRate.snapshot(),
                await discoveryRate.snapshot()]
            let firstPeer = await firstSocket.snapshot()
            let secondPeer = await secondSocket.snapshot()
            let dials = await transport.connectionCount()
            let holds = (storage: await storageHold.entries,
                handler: await handlerHold.entries,
                storageReleased: await storageHold.releases,
                handlerReleased: await handlerHold.releases,
                retained: await storageHold.retainedOwners() +
                    (await handlerHold.retainedOwners()))
            let owners = Self.ownerResidue(client: finalClient, adapter: finalAdapter,
                hub: finalHub, budget: finalBudget, leases: finalLeases,
                rates: finalRates, acknowledgement: finalAck, handlers: finalHandlers,
                peers: [firstPeer, secondPeer], holdOwners: holds.retained)
            finalOwners = owners
            if let commandAnchor = anchor {
                checkpoints.append(try await Self.checkpoint(phase: .final,
                    anchor: commandAnchor, previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0,
                    completed: completed.completed,
                    client: client, adapter: adapter, hub: hub, budget: budget,
                    leases: leases, rates: [initialRate, continuationRate, botRate, discoveryRate],
                    acknowledgement: acknowledgement, handlers: handlers,
                    sockets: [firstSocket, secondSocket]))
            }
            if isFull { plateau = Self.classifyPlateau(checkpoints) }
            let botEffects = completed.shapes[4] + completed.shapes[5] +
                completed.shapes[7] + completed.shapes[8]
            let continuationEffects = completed.shapes[6]
            let expectedPhysical = completed.completed + botEffects +
                2 * continuationEffects
            if sessionCompletedWithoutError, joinedOwner,
               completed.completed == expectedEligible,
               completed.miss == nil, completed.duplicates == 0,
               completed.missedSlots == 0, physical.discovery == 1,
               physical.effects == expectedPhysical,
               beats.sent >= 2, beats.sent == beats.acknowledged,
               beats.missed == 0,
               dials == 2, productionClosed, owners == 0,
               (!isFull || (plateau.rss == .withinPolicy &&
                    plateau.descriptors != .growthOverTenPercent &&
                    plateau.threads != .growthOverTenPercent)),
               holds.storage == 1, holds.handler == 1,
               holds.storageReleased == 1, holds.handlerReleased == 1,
               finalClient.shards.count == 1,
               finalClient.shards[0].socketGeneration == 2,
               let commandAnchor = anchor {
                let generationEnd = finalClient.shards[0].socketGeneration
                session = ReliabilityDurationSession(
                    scope: isFull ? .wallClockCandidate : .diagnostic,
                    schedule: schedule, eligibleCommands: completed.completed,
                    confirmedCommands: completed.completed, terminalRejected: 0,
                    terminalUnsent: 0, terminalExpired: 0, terminalUncertain: 0,
                    peerSends: physical.effects, scheduledHeartbeats: beats.sent,
                    heartbeatACKs: beats.acknowledged,
                    maximumHeartbeatGapMilliseconds: beats.maximumGap,
                    missedHeartbeatSlots: beats.missed,
                    missedCommandSlots: completed.missedSlots,
                    maximumCommandLatenessMilliseconds: completed.maximumLateness,
                    dailyConfirmed: completed.daily, shapeCounts: completed.shapes,
                    firstSuccessOrdinal: completed.first, lastSuccessOrdinal: completed.last,
                    firstMissOrdinal: completed.miss, generationStart: firstGeneration,
                    generationEnd: generationEnd, observedReconnects: dials - 1,
                    storageHolds: holds.storage, handlerHolds: holds.handler,
                    actualQuietMilliseconds: actualQuiet,
                    postQuietConfirmed: completed.postQuiet,
                    firstPostQuietMilliseconds: completed.firstPostQuiet,
                    lastConfirmedMilliseconds: completed.lastConfirmed,
                    firstPostQuietSucceeded: firstPostQuietSucceeded,
                    finalCommandSucceeded: finalCommandSucceeded,
                    duplicateEffects: completed.duplicates, earlySends: 0,
                    expiredSends: 0, ownersAfterStop: owners,
                    runtimeIncarnationStart: runtimeIncarnation,
                    runtimeIncarnationEnd: runtimeIncarnation,
                    authoritySetIncarnationStart: authorityIncarnation,
                    authoritySetIncarnationEnd: authorityIncarnation,
                    authorityStoreIncarnationsStart: storeIncarnations,
                    authorityStoreIncarnationsEnd: storeIncarnations,
                    authorityStoreCount: storeIncarnations.count,
                    runtimeStarts: 1, runtimeJoinedStops: joinedCount,
                    authoritySetCreations: 1, latencyByClass: completed.latency)
                _ = commandAnchor
                status = .complete
            }
        } catch {
            status = error is CancellationError ? .cancelled : .failed
        }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let continuity = ReliabilityContinuity(startProcessID: startedPID,
            endProcessID: getpid(), startedAtUTC: formatter.string(from: startedDate),
            endedAtUTC: formatter.string(from: Date()),
            monotonicSeconds: Double(DurationMath.milliseconds(
                processStartedAt.duration(to: clock.now))) / 1_000,
            restartCount: 0)
        return ReliabilityDurationEvidence(status: status, session: session,
            checkpoints: checkpoints, continuity: continuity,
            finalOwners: finalOwners, resourcePlateau: plateau)
    }

    /// Classifies only actually observed checkpoint gauges after warm-up and quiet.
    /// Missing live RSS on the full Linux host remains unavailable and blocks
    /// candidate completion; optional descriptor/thread gauges stay explicit.
    /// - Parameter checkpoints: Bounded same-runtime ordered milestone samples.
    /// - Returns: Measured RSS/descriptor/thread trend categories.
    private static func classifyPlateau(_ checkpoints: [ReliabilityCheckpoint])
        -> ReliabilityPlateauEvidence {
        guard let warm = checkpoints.last(where: { $0.phase == .steady }),
              let quietIndex = checkpoints.firstIndex(where: { $0.phase == .quiescence }) else {
            return .unavailable
        }
        let quiet = checkpoints[quietIndex]
        let later = Array(checkpoints[quietIndex...])
        /// Compares one observed gauge against the preceding steady/quiet values.
        /// - Returns: Unavailable for a missing sample, otherwise policy outcome.
        func classify(_ steady: UInt64?, _ quiet: UInt64?,
            _ after: [UInt64?]) -> ReliabilityPlateauStatus {
            guard let steady, let quiet, after.allSatisfy({ $0 != nil }) else {
                return .unavailable
            }
            let steadyLimit = steady.addingReportingOverflow(steady / 10)
            let quietLimit = quiet.addingReportingOverflow(quiet / 10)
            guard !steadyLimit.overflow, !quietLimit.overflow,
                  quiet <= steadyLimit.partialValue,
                  after.allSatisfy({ $0.map { $0 <= quietLimit.partialValue } ?? false }) else {
                return .growthOverTenPercent
            }
            return .withinPolicy
        }
        return ReliabilityPlateauEvidence(
            rss: classify(warm.liveRSSBytes, quiet.liveRSSBytes,
                later.map(\.liveRSSBytes)),
            descriptors: classify(warm.descriptors.map(UInt64.init),
                quiet.descriptors.map(UInt64.init),
                later.map { $0.descriptors.map(UInt64.init) }),
            threads: classify(warm.threads.map(UInt64.init),
                quiet.threads.map(UInt64.init),
                later.map { $0.threads.map(UInt64.init) }))
    }

    /// Samples fixed process and actor gauges without claiming an atomic cross-actor instant.
    /// - Parameters:
    ///   - phase: Start, steady, quiet, recovery or final milestone.
    ///   - anchor: Command clock origin, absent for the baseline before traffic.
    ///   - previousPeakBytes: Cumulative observed RSS peak before this sample.
    ///   - completed: Actual terminal eligible command count at this milestone.
    ///   - client: Sole production client and shard owner.
    ///   - adapter: Trusted private interaction and effect owner.
    ///   - hub: Independent public subscription owner.
    ///   - budget: Shared bounded client/shard/queue resource ledger.
    ///   - leases: Production fenced shard ownership store.
    ///   - rates: Exact initial, bot and discovery admission authorities.
    ///   - acknowledgement: Shared initial-response encoded-byte owner.
    ///   - handlers: Shared handler permit owner.
    ///   - sockets: Initial and replacement scripted physical peers.
    /// - Returns: One bounded source/host observation for this same runtime.
    /// - Throws: Missing process peak or invalid count arithmetic.
    private static func checkpoint(phase: ReliabilityCheckpointPhase,
        anchor: ContinuousClock.Instant?, previousPeakBytes: UInt64, completed: Int,
        client: DiscordClient<ContinuousClock, InProcessShardLeaseStore<ContinuousClock>>,
        adapter: GatewayInteractionAdapter<ContinuousClock>, hub: GatewayEventHub,
        budget: ClientResourceBudget, leases: InProcessShardLeaseStore<ContinuousClock>,
        rates: [RateLimitCoordinator<ContinuousClock>],
        acknowledgement: InteractionAcknowledgementAdmission,
        handlers: GatewayHandlerAuthority, sockets: [DurationSocket]) async throws
        -> ReliabilityCheckpoint {
        let clientState = await client.snapshot()
        let adapterState = await adapter.progressSnapshot()
        let hubState = await hub.snapshot()
        let budgetState = await budget.snapshot()
        let leaseCount = await leases.retainedLeaseCount()
        let ackState = await acknowledgement.snapshot()
        let handlerState = await handlers.snapshot()
        var rateStates: [SchedulingSnapshot] = []
        for rate in rates { rateStates.append(await rate.snapshot()) }
        var peerStates: [(closed: Bool, frames: Int, bytes: Int)] = []
        for socket in sockets { peerStates.append(await socket.snapshot()) }
        let owners = ownerResidue(client: clientState, adapter: adapterState,
            hub: hubState, budget: budgetState, leases: leaseCount,
            rates: rateStates, acknowledgement: ackState, handlers: handlerState,
            peers: peerStates, holdOwners: 0)
        let queueParts = [clientState.rawBufferedEvents,
            clientState.orderedBufferedEvents, adapterState.privateBufferedEvents,
            hubState.bufferedEvents] + rateStates.map(\.queuedCount)
        var queued = 0
        for part in queueParts {
            let sum = queued.addingReportingOverflow(part)
            guard !sum.overflow, part >= 0 else { throw LoadFailure.unexpectedResponse }
            queued = sum.partialValue
        }
        let ages = [clientState.oldestUnprojectedAge] +
            clientState.shards.map(\.oldestBufferedEventAge)
        let oldest = ages.compactMap { $0 }.map(DurationMath.milliseconds).max()
        let metadata = rateStates.reduce(0) { $0 + $1.metadataCount }
        let process = ProcessSample.capture()
        // rusage peak precedes the live task_info/procfs read; the later live
        // observation may legitimately raise the measured high-water sample.
        let observedPeak = max(process.peakRSSBytes, process.residentBytes ?? 0)
        guard observedPeak > 0 else { throw LoadFailure.unexpectedResponse }
        // Retain the measured high-water mark even if current RSS falls later.
        let peak = max(previousPeakBytes, observedPeak)
        let wallSeconds = anchor.map {
            Double(DurationMath.milliseconds($0.duration(to: ContinuousClock.now))) / 1_000
        } ?? 0
        let sample = ReliabilityCheckpoint(phase: phase,
            completedEligibleOperations: completed,
            wallSeconds: wallSeconds,
            peakRSSBytes: peak,
            liveRSSBytes: process.residentBytes, descriptors: nil, threads: nil,
            activeOwners: owners, queued: queued,
            oldestQueueAgeMilliseconds: oldest.map(Double.init),
            metadataRows: metadata)
        // At most 121 driver-owned milestones write bounded, content-free
        // progress while a long run is still live. No heartbeat or response path
        // performs synchronous export, and final JSON remains stdout-only.
        let summary = "reliability.duration.checkpoint phase=\(phase.rawValue) "
            + "completed=\(completed) wallSeconds=\(Int(sample.wallSeconds)) "
            + "activeOwners=\(owners) queued=\(queued)\n"
        FileHandle.standardError.write(Data(summary.utf8))
        return sample
    }

    /// Counts independently sampled retained authorities, including unclosed rates
    /// and peer ring bytes. Missing pin provenance fails closed.
    /// - Returns: Nonzero gauge count; zero requires every sampled owner to be clear.
    private static func ownerResidue(client: ClientSnapshot,
        adapter: BotProgressSnapshot, hub: GatewayEventHubSnapshot,
        budget: (clients: Int, shards: Int, rawEvents: Int, rawBytes: Int),
        leases: Int, rates: [SchedulingSnapshot],
        acknowledgement: (activeCount: Int, encodedBytes: Int),
        handlers: GatewayHandlerAuthoritySnapshot,
        peers: [(closed: Bool, frames: Int, bytes: Int)],
        holdOwners: Int) -> Int {
        var count = [
            client.phase == .discovering || client.phase == .running || client.phase == .stopping,
            client.rawBufferedEvents > 0, client.rawBufferedBytes > 0,
            client.orderedBufferedEvents > 0, client.orderedBufferedBytes > 0,
            adapter.privateBufferedEvents > 0, adapter.privateBufferedBytes > 0,
            adapter.privateSubscriptions > 0, adapter.activeHandlers > 0,
            adapter.initialHandlers > 0, adapter.activeEffects > 0,
            hub.subscriptions > 0, hub.bufferedEvents > 0,
            hub.bufferedBytes > 0, hub.waitingConsumers > 0,
            budget.clients > 0, budget.shards > 0,
            budget.rawEvents > 0, budget.rawBytes > 0,
            acknowledgement.activeCount > 0, acknowledgement.encodedBytes > 0,
            handlers.activeHandlers > 0, handlers.waitingHandlers > 0,
            leases > 0, holdOwners > 0
        ].filter { $0 }.count
        if let admission = adapter.admission {
            count += [admission.queued > 0,
                (admission.preResponseActive ?? 0) > 0,
                (admission.postResponseActive ?? 0) > 0,
                (admission.sharedHeld ?? 0) > 0,
                (admission.sharedWaiting ?? 0) > 0,
                admission.refusalActive > 0].filter { $0 }.count
        } else { count += 1 }
        for shard in client.shards {
            count += [shard.phase != .stopped && shard.phase != .disconnected,
                shard.bufferedEvents > 0, shard.bufferedBytes > 0,
                shard.pendingRequests > 0, shard.reservedRequestKeys > 0,
                shard.submittedRequestKeys > 0, shard.pendingHeartbeatACKAge != nil,
                shard.renewalStage != .idle,
                shard.closeStartedAt != nil && shard.closeJoinedAt == nil].filter { $0 }.count
        }
        for rate in rates {
            count += [rate.queuedCount > 0, rate.queuedBytes > 0,
                rate.activeCount > 0, rate.orderedOperationsCount > 0,
                rate.orderedBytes > 0, rate.parkedAttemptCount > 0,
                rate.reservedMetadataCount > 0,
                rate.pinnedRows.map { $0 > 0 } ?? true,
                !rate.closed, rate.authorityUnavailable].filter { $0 }.count
        }
        for peer in peers {
            count += [!peer.closed, peer.frames > 0, peer.bytes > 0].filter { $0 }.count
        }
        return count
    }

    /// Waits for a bounded actor-owned boundary without scheduling an extra owner.
    /// - Parameters:
    ///   - label: Fixed diagnostic stage, with no token or payload.
    ///   - timeout: Positive finite host-time ceiling for this boundary.
    ///   - predicate: Current owner fact sampled at two-millisecond intervals.
    /// - Throws: Cancellation or a missing boundary at its monotonic deadline.
    private static func waitFor(_ label: String, timeout: Duration,
        _ predicate: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !(await predicate()) {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                let summary = "reliability.duration.timeout stage=\(label)\n"
                FileHandle.standardError.write(Data(summary.utf8))
                throw LoadFailure.unexpectedResponse
            }
            try await Task.sleep(for: .milliseconds(2))
        }
    }

    /// Observes the sole current route with a finite ten-second wall deadline.
    /// There is no child task or AsyncStream waiter for timeout teardown to join.
    /// - Parameters:
    ///   - progress: Bounded current-ordinal completion owner.
    ///   - ordinal: Exact offered command.
    /// - Throws: Route failure, missing completion or cancellation after joining both children.
    private static func waitForCompletion(_ progress: DurationProgress,
        ordinal: Int) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while true {
            try Task.checkCancellation()
            switch await progress.terminal(for: ordinal) {
            case .confirmed: return
            case .failed: throw LoadFailure.unexpectedResponse
            case .pending:
                guard ContinuousClock.now < deadline else {
                    let state = await progress.timeoutState()
                    let summary = "reliability.duration.timeout ordinal=\(ordinal) "
                        + "completed=\(state.completed) shape=\(state.shape) "
                        + "families=\(state.families)\n"
                    FileHandle.standardError.write(Data(summary.utf8))
                    throw LoadFailure.unexpectedResponse
                }
                try await Task.sleep(for: .milliseconds(2))
            }
        }
    }

    /// Derives one stable per-token opaque rate identity for its continuation.
    /// - Parameter ordinal: Positive synthetic interaction snowflake.
    /// - Returns: Deterministic token-local identity, never a credential string.
    private static func identity(for ordinal: UInt64) -> RateLimitIdentity {
        let uuid = UUID(uuidString: String(format:
            "00000000-0000-4000-8000-%012llx", ordinal))!
        return RateLimitIdentity(uuid)
    }

    /// Initial READY with one resumable local session and no real user content.
    private static let readyFrame =
        #"{"op":0,"s":1,"t":"READY","d":{"session_id":"duration","resume_gateway_url":"wss://resume.discord.gg"}}"#

    /// Preserves the prior session through the one same-runtime socket replacement.
    /// - Parameter sequence: Monotonically increasing Gateway sequence after the first socket.
    /// - Returns: Valid RESUMED frame for the new physical generation.
    private static func resumedFrame(sequence: Int) -> String {
        "{\"op\":0,\"s\":\(sequence),\"t\":\"RESUMED\",\"d\":{}}"
    }

    /// Builds one fresh trusted command with a path-only synthetic token.
    /// - Parameters:
    ///   - ordinal: One-based eligible interaction.
    ///   - sequence: Strictly increasing Gateway dispatch sequence.
    /// - Returns: Complete bounded INTERACTION_CREATE envelope.
    private static func commandFrame(ordinal: Int, sequence: Int) -> String {
        "{\"op\":0,\"s\":\(sequence),\"t\":\"INTERACTION_CREATE\",\"d\":{"
            + "\"id\":\"\(ordinal)\",\"application_id\":\"9\",\"type\":2,"
            + "\"token\":\"duration-\(ordinal)\",\"version\":1,\"guild_id\":\"100\","
            + "\"member\":{\"user\":{\"id\":\"300\"}},"
            + "\"data\":{\"id\":\"3\",\"name\":\"probe\",\"type\":1},"
            + "\"app_permissions\":\"0\",\"entitlements\":[],"
            + "\"authorizing_integration_owners\":{},\"attachment_size_limit\":1024}}"
    }
}
