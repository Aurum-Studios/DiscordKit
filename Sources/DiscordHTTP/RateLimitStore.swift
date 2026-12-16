// File: Sources/DiscordHTTP/RateLimitStore.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordTransport
import Foundation

/// An opaque credential/authorization partition. Reuse this value across clients
/// using the same credential; create a new value on credential or scope rotation.
/// Resource and egress restrictions remain separately scoped across that rotation.
public struct RateLimitIdentity: Sendable, Hashable {
    public let value: UUID

    /// Creates a non-secret partition identifier without retaining a credential.
    /// - Parameter value: Stable externally coordinated identifier, or a fresh UUID.
    public init(_ value: UUID = UUID()) { self.value = value }
}

/// Admission context containing no authorization header or raw credential.
public struct RateLimitRequest: Sendable, Hashable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let identity: RateLimitIdentity
    public let route: String
    public let majorResource: String
    public let egress: UUID?
    public let usesGlobalLimit: Bool
    /// Selects the outbound-IP global budget in place of the credential-global budget.
    /// REST endpoints with a `.none` ambient credential policy select this budget when an egress
    /// identity is configured. Such an endpoint can attach its own OAuth Basic Authorization header.
    /// A nonnil egress is required. Setting `usesGlobalLimit` to false bypasses both global budgets.
    public let usesEgressGlobalLimit: Bool
    public let queuedBytes: Int
    public let schedulingClass: SchedulingClass
    /// Set only by typed initial callback creation. External authorities can inspect this separately
    /// from the caller-selectable scheduling class when enforcing a reserved share.
    public internal(set) var isInitialCallback = false

    /// Conceals raw route/resource text, including tokens supplied through raw descriptors.
    public var description: String { "RateLimitRequest(redacted)" }
    /// Uses the same redacted marker in debug output.
    public var debugDescription: String { description }
    /// Prevents recursive diagnostics from exposing route or resource components.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }

    /// Defines rate and queue scopes for one attempt, including retries.
    /// - Parameters:
    ///   - identity: Shared opaque credential/authorization identity.
    ///   - route: Canonical method/route template; never include webhook tokens or query secrets.
    ///   - majorResource: Stable non-secret major resource identifier; empty for no major resource.
    ///   - egress: Shared outbound-IP partition, or nil when the caller cannot identify it.
    ///     Fleet clients sharing an egress must supply the same value to coordinate invalid responses
    ///     and the outbound-IP global window when `usesEgressGlobalLimit` is true.
    ///   - usesGlobalLimit: False for documented globally exempt interaction operations only.
    ///   - usesEgressGlobalLimit: Selects outbound-IP global admission instead of credential-global
    ///     admission. Defaults to false and requires a nonnil egress when true.
    ///     Setting `usesGlobalLimit` to false skips both global budgets.
    ///   - queuedBytes: Nonnegative retained request byte estimate, default zero.
    ///   - schedulingClass: FIFO scheduling class, ordinary by default.
    public init(identity: RateLimitIdentity, route: String, majorResource: String = "",
                egress: UUID? = nil, usesGlobalLimit: Bool = true, usesEgressGlobalLimit: Bool = false, queuedBytes: Int = 0,
                schedulingClass: SchedulingClass = .ordinary) {
        self.identity = identity
        self.route = route
        self.majorResource = majorResource
        self.egress = egress
        self.usesGlobalLimit = usesGlobalLimit
        self.usesEgressGlobalLimit = usesEgressGlobalLimit
        self.queuedBytes = queuedBytes
        self.schedulingClass = schedulingClass
    }
}

/// A single-use, expiring admission token. Start sending promptly and never start
/// a new send at or after expiry. Expiry cannot recall a network write already sent.
public struct RateLimitReservation<Instant: InstantProtocol>: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable where Instant.Duration == Duration {
    public let id: UUID
    public let request: RateLimitRequest
    public let expiresAt: Instant
    /// Internal observation horizon. A shorter interaction send cutoff does not stale a
    /// response that arrives while the store's original reservation is still live.
    let observationExpiresAt: Instant

    /// Conceals ownership tokens and potentially sensitive raw request scopes.
    public var description: String { "RateLimitReservation(redacted)" }
    /// Uses the same marker in debug output.
    public var debugDescription: String { description }
    /// Prevents reflection from expanding ownership or raw route metadata.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }

    /// Creates an adapter-issued reservation. External stores must ensure unique IDs.
    /// - Parameters:
    ///   - id: Unique, unguessable ownership token.
    ///   - request: Exact admitted scope; must not be changed after admission.
    ///   - expiresAt: Clock-local inclusive expiration; caller and store share a time domain.
    public init(id: UUID, request: RateLimitRequest, expiresAt: Instant) {
        self.id = id; self.request = request; self.expiresAt = expiresAt
        observationExpiresAt = expiresAt
    }

    /// Preserves the built-in store's original completion horizon behind a shorter send cutoff.
    /// - Parameters:
    ///   - id: Original ownership token.
    ///   - request: Exact admitted scope.
    ///   - expiresAt: Inclusive cutoff for a new send.
    ///   - observationExpiresAt: Original ownership cutoff for positive response evidence.
    init(id: UUID, request: RateLimitRequest, expiresAt: Instant, observationExpiresAt: Instant) {
        self.id = id; self.request = request; self.expiresAt = expiresAt
        self.observationExpiresAt = observationExpiresAt
    }
}

/// Atomic reservation result. A retry result never grants permission to send.
public enum RateLimitAdmission<Instant: InstantProtocol>: Sendable where Instant.Duration == Duration {
    case admitted(RateLimitReservation<Instant>)
    case retry(at: Instant)
}

/// Completion uncertainty. Neither outcome refunds rate quota: a reservation may
/// already have influenced overlapping requests, even if its own send was canceled.
public enum RateLimitReleaseOutcome: Sendable {
    case notSent
    case uncertain
}

/// Injectable atomic authority shared by every worker using a credential.
///
/// Implementations must atomically debit applicable budgets before granting a
/// token, bound ownership and metadata, reject stale completion and fail closed
/// during outages. Composite implementations may conservatively consume quota on
/// refused admission, but must never over-admit. Cancellation/release does not
/// refund possible sends. External stores must use a common monotonic time domain
/// or translate instants at their boundary; raw process-local instants are not a
/// cross-host clock protocol. Durable adapters require the same contract tests.
/// A final 429 head can precede a suspended body read. The in-process store
/// synchronously fences admission until observation joins. This protocol does
/// not deliver that early head to an injected backend; external adapters need
/// an independently shared head fence and racing-sibling qualification before
/// claiming the same guarantee across coordinators or processes.
public protocol RateLimitStore<Instant>: Sendable {
    associatedtype Instant: InstantProtocol where Instant.Duration == Duration

    /// Attempts one atomic admission without waiting for a budget reset.
    /// - Parameters:
    ///   - request: Non-secret scopes and nonnegative resource accounting.
    ///   - now: Current instant in the authority's shared time domain.
    /// - Returns: Expiring permission or the earliest useful retry instant.
    /// - Throws: Validation, capacity, cancellation or coordinator availability failures.
    func reserve(_ request: RateLimitRequest, now: Instant) async throws -> RateLimitAdmission<Instant>

    /// Reserves with the original optional interaction-token expiry in the authority's monotonic domain.
    /// - Parameters:
    ///   - request: Same opaque scopes as ordinary admission. Never use a raw token as identity.
    ///   - now: Current observation time.
    ///   - interactionExpiresAt: Immutable token horizon, independent of the initial-response cutoff.
    /// - Returns: A grant or finite retry under the same authority. Expired hints fail locally.
    /// - Throws: Invalid, expired, unavailable or exhausted admission.
    func reserve(_ request: RateLimitRequest, now: Instant,
                 interactionExpiresAt: Instant?) async throws -> RateLimitAdmission<Instant>

    /// Incorporates a response before releasing ownership; fractional relative delays
    /// take precedence over wall-clock reset timestamps, avoiding clock skew.
    /// An explicit global 429 from an admission-exempt request must bind normal sibling
    /// requests on the same credential or outbound IP. Later exempt callers still bypass
    /// ordinary global admission; response capacity is reserved before the original send.
    /// - Parameters:
    ///   - reservation: Exact issued token. A late 429 must retain its restrictions even after
    ///     the new-send deadline. A shorter interaction send cutoff leaves the original
    ///     observation lease intact for a complete response. An adapter unable to record
    ///     a late restriction must fail closed.
    ///   - status: HTTP response status.
    ///   - headers: Ordered wire headers, matched case-insensitively.
    ///   - retryAfter: Decoded 429 body delay, if valid; combined conservatively with headers.
    ///   - global: Decoded 429 body global flag; false when absent.
    ///   - now: Response observation instant.
    /// - Throws: Stale/unknown token, metadata capacity, or authority failure. Never bypass on failure.
    func complete(_ reservation: RateLimitReservation<Instant>, status: Int, headers: [HTTPHeader],
                  retryAfter: Duration?, global: Bool, now: Instant) async throws

    /// Releases in-flight ownership without refunding consumed quota.
    /// - Parameters:
    ///   - reservation: Token issued by this store; repeated releases are rejected.
    ///   - outcome: Whether no send occurred or the outcome is uncertain.
    ///   - now: Current instant, used for ownership expiry.
    /// - Throws: Unknown/expired token or authority failure.
    func release(_ reservation: RateLimitReservation<Instant>, outcome: RateLimitReleaseOutcome, now: Instant) async throws

    /// Captures aggregate counts without exposing credential/resource labels.
    /// - Returns: Active reservations and retained rate metadata; queue counters are zero.
    func snapshot() async -> SchedulingSnapshot
}

extension RateLimitStore {
    /// Preserves legacy adapter admission without assuming the backend can use a process-local instant.
    /// The coordinator still enforces the supplied deadline. Turnover requires independent conformance.
    public func reserve(_ request: RateLimitRequest, now: Instant,
                        interactionExpiresAt: Instant?) async throws -> RateLimitAdmission<Instant> {
        if let interactionExpiresAt, now >= interactionExpiresAt { throw RateLimitFailure.deadlineExceeded }
        return try await reserve(request, now: now)
    }
}

/// Bounded in-process authority with up to eight fixed rate-state partitions. Credential
/// route/global and outbound-IP global state select their own bounded partition; only finite
/// aggregate ownership accounting uses a common small gate. Share this instance across local
/// clients using the same credentials or outbound IP, including independently rotated tokens.
///
/// Each partition reserves space for possible responses before a send. Allocation pressure retires
/// only quiescent groups after their restriction horizons. Live skew can still refuse discovery.
public final class InProcessRateLimitStore<Instant: InstantProtocol>: RateLimitStore where Instant.Duration == Duration {
    private let policy: SchedulingPolicy
    private let partitions: [RateLimitPartition<Instant>]
    private let ownership: RateLimitOwnership<Instant>
    /// Shared synchronous gate for final 429 heads whose body is not yet observed.
    let responseFence: RateLimitResponseFence
    /// Optional stage boundary for controlled suspension or authority faults. Default admission has none.
    private let checkpoint: (@Sendable (RateLimitStage) async throws -> Void)?

    /// Creates fixed bounded partitions and no background tasks or network resources.
    /// - Parameter policy: Aggregate budgets, conservative discovery windows and lease duration.
    public convenience init(policy: SchedulingPolicy = .init()) {
        self.init(policy: policy, checkpoint: nil)
    }

    /// Creates the same authority with a fallible, content-free boundary between transaction stages.
    /// - Parameters:
    ///   - policy: Shared bounded admission and restriction rules.
    ///   - checkpoint: Optional cooperative operation. Observation failure permanently closes admission.
    init(policy: SchedulingPolicy, checkpoint: (@Sendable (RateLimitStage) async throws -> Void)?) {
        self.checkpoint = checkpoint
        self.policy = policy
        let responseFence = RateLimitResponseFence()
        self.responseFence = responseFence
        let count = min(8, max(1, policy.maximumMetadata / 8))
        self.partitions = (0..<count).map { index in
            RateLimitPartition(policy: policy,
                               capacity: policy.maximumMetadata / count + (index < policy.maximumMetadata % count ? 1 : 0))
        }
        self.ownership = RateLimitOwnership(policy: policy, responseFence: responseFence)
    }

    /// Atomically reserves bounded ownership and all applicable rate scopes.
    /// Staged scope refusal conservatively retains any already consumed quota.
    /// - Parameters:
    ///   - request: Request scopes; bytes/route length and required egress-global identity are validated.
    ///     Egress-global requests debit the shared IP window before their credential-scoped route;
    ///     route refusal/cancellation clears concurrency while conservatively retaining any earlier debit.
    ///   - now: Monotonic current instant.
    /// - Returns: A single-use token or finite retry instant.
    /// - Throws: Cancellation, invalid request or metadata exhaustion; never fails open.
    public func reserve(_ request: RateLimitRequest, now: Instant) async throws -> RateLimitAdmission<Instant> {
        try await reserve(request, now: now, interactionExpiresAt: nil)
    }

    /// Binds a receipt deadline once for an opaque interaction identity. A follow-up can only shorten it.
    /// Existing callers without a deadline use the same conservative idle retirement rules.
    public func reserve(_ request: RateLimitRequest, now: Instant,
                        interactionExpiresAt: Instant?) async throws -> RateLimitAdmission<Instant> {
        try Task.checkCancellation()
        if let interactionExpiresAt, now >= interactionExpiresAt { throw RateLimitFailure.deadlineExceeded }
        guard request.queuedBytes >= 0, !request.route.isEmpty, request.route.utf8.count <= 1_024,
              request.majorResource.utf8.count <= 256,
              !request.usesEgressGlobalLimit || request.egress != nil else { throw RateLimitFailure.invalidRequest }
        guard let token = try await ownership.reserve(request, now: now) else {
            return .retry(at: now.advanced(by: policy.fairnessInterval))
        }
        let requirements = claims(for: token)
        var egressReserved = false, routeReserved = false
        var wait: Instant?
        do {
            try await checkpoint?(.acquiring)
            for requirement in requirements {
                try Task.checkCancellation()
                let blockedUntil = try await partitions[requirement.partition].prepare(requirement, now: now)
                try await checkpoint?(.prepared)
                if let until = blockedUntil {
                    wait = until
                    break
                }
            }
            try Task.checkCancellation()
            if wait == nil, request.usesGlobalLimit, request.usesEgressGlobalLimit, let egress = request.egress {
                wait = try await partition(for: egress).reserveEgressGlobal(egress, now: now)
                egressReserved = wait == nil
                if egressReserved { try await checkpoint?(.egressDebited) }
            }
            try Task.checkCancellation()
            if wait == nil {
                let decision = try await partition(for: request.identity).reserve(request, claim: token.id, now: now,
                    interactionExpiresAt: interactionExpiresAt)
                wait = decision.wait
                routeReserved = wait == nil
                if routeReserved {
                    try await checkpoint?(.routeDebited)
                    try Task.checkCancellation()
                    let grant = RateLimitReservation(id: token.id, request: request,
                        expiresAt: min(token.expiresAt, decision.expiry ?? token.expiresAt),
                        observationExpiresAt: token.expiresAt)
                    if try await ownership.publish(grant, relyingOn: decision.hint) { return .admitted(grant) }
                }
            }
        } catch {
            await unwind(token, route: routeReserved, egress: egressReserved)
            throw error
        }
        await unwind(token, route: routeReserved, egress: egressReserved)
        return .retry(at: wait ?? now.advanced(by: policy.fairnessInterval))
    }

    /// Combines collocated route, major and IP claims in stable partition order.
    /// - Parameter token: Original scope and single-use ownership version.
    /// - Returns: At most three partition claims, each including all its possible response keys.
    private func claims(for token: RateLimitReservation<Instant>) -> [RateLimitClaimRequest] {
        let r = token.request
        let identity = index(for: r.identity)
        var groups: [Int: Set<RateLimitKey>] = [identity: [.route(r.identity, r.route, r.majorResource)]]
        if r.usesGlobalLimit && !r.usesEgressGlobalLimit { groups[identity]?.insert(.global(r.identity)) }
        if !r.majorResource.isEmpty {
            groups[index(for: r.majorResource), default: []].insert(.shared(r.majorResource))
        }
        if let ip = r.egress {
            groups[index(for: ip), default: []].insert(.egress(ip))
            if r.usesGlobalLimit && r.usesEgressGlobalLimit { groups[index(for: ip)]?.insert(.egressGlobal(ip)) }
        }
        let admission = groups
        // An exempt request never debits a global startup budget, but an explicit
        // global 429 from that request must have room for its response restriction.
        if !r.usesGlobalLimit {
            if r.usesEgressGlobalLimit, let ip = r.egress {
                groups[index(for: ip), default: []].insert(.egressGlobal(ip))
            } else {
                groups[identity]?.insert(.global(r.identity))
            }
        }
        return groups.map { RateLimitClaimRequest(id: token.id, partition: $0.key, keys: $0.value,
                                                   admissionKeys: admission[$0.key] ?? []) }
            .sorted { $0.partition < $1.partition }
    }

    /// Unwinds only acquired concurrency. Debits and other reservations' shared credits survive.
    /// - Parameters:
    ///   - token: The acquiring owner that will never publish.
    ///   - route: Whether identity accounting has been debited.
    ///   - egress: Whether an earlier IP debit owns concurrency.
    private func unwind(_ token: RateLimitReservation<Instant>, route: Bool, egress: Bool) async {
        if route { await partition(for: token.request.identity).release(token.request) }
        if egress, let ip = token.request.egress { await partition(for: ip).releaseEgressGlobal(ip) }
        await finish(token, committed: false)
    }

    /// Ends an aborted acquisition or finalization after all dependent partition work has joined.
    /// - Parameters:
    ///   - token: Exact owner previously validated by the ownership actor.
    ///   - committed: Whether all supported response effects were incorporated.
    private func finish(_ token: RateLimitReservation<Instant>, committed: Bool) async {
        for requirement in claims(for: token).reversed() {
            await partitions[requirement.partition].finishClaim(token.id, committed: committed)
        }
        await ownership.remove(token)
    }

    /// Learns headers, preserves outstanding debits and updates resource/IP-global/invalid-response protection.
    /// - Parameters:
    ///   - reservation: Owned token, consumed even if later metadata learning fails.
    ///   - status: HTTP status; 401/403/nonshared 429 count toward egress protection.
    ///   - headers: Wire rate metadata, parsed case-insensitively.
    ///   - retryAfter: Optional decoded relative 429 delay, nonnegative and finite.
    ///   - global: Optional decoded global 429 flag. A confirmed global rejection restricts
    ///     the credential or outbound-IP scope even when this reporting request was exempt
    ///     from debiting that scope on admission.
    ///   - now: Observation instant in this store's clock domain.
    /// - Throws: Ownership/expiry or metadata errors; original debits are never refunded.
    public func complete(_ reservation: RateLimitReservation<Instant>, status: Int, headers: [HTTPHeader],
                         retryAfter: Duration? = nil, global: Bool = false, now: Instant) async throws {
        let late = now >= reservation.observationExpiresAt
        let observation = RateLimitObservation(status: status, headers: headers, retryAfter: retryAfter, global: global, late: late)
        let ignored = late && status != 429 && status != 401 && status != 403
        let impact = RateLimitImpact(request: reservation.request, shared: status == 429 && observation.shared,
                                     global: status == 429 && observation.global, invalid: observation.countsInvalid,
                                     mayChangeHints: !ignored && (observation.bucket != nil || observation.ambiguousBucket))
        let owned = try await ownership.beginFinalization(reservation, impact: impact,
                                                           revokePregranted: status == 429)
        if ignored {
            await releaseConcurrency(owned.request, carryThrough: now)
            await finish(owned, committed: false)
            throw RateLimitFailure.reservationExpired
        }
        let request = owned.request
        do {
            try await checkpoint?(.observing)
            try await partition(for: request.identity).complete(request, claim: owned.id,
                observation: observation, now: now)
            if request.usesEgressGlobalLimit, let egress = request.egress {
                if request.usesGlobalLimit {
                    try await partition(for: egress).completeEgressGlobal(egress, observation: observation, now: now)
                } else if status == 429, observation.global {
                    try await partition(for: egress).block(.egressGlobal(egress),
                        delay: observation.retryAfter ?? policy.provisionalWindow, now: now)
                }
            }
            if observation.shared, status == 429, !request.majorResource.isEmpty {
                try await partition(for: request.majorResource).block(.shared(request.majorResource),
                    delay: observation.retryAfter ?? policy.provisionalWindow, now: now)
            }
            if let egress = request.egress, observation.countsInvalid {
                try await partition(for: egress).recordInvalid(egress, now: now)
            }
        } catch {
            responseFence.failClosed()
            await ownership.failClosed()
            await releaseConcurrency(request)
            await finish(owned, committed: false)
            throw RateLimitFailure.coordinatorUnavailable
        }
        await releaseConcurrency(request, carryThrough: late ? now : nil)
        await finish(owned, committed: true)
        if late && status != 429 { throw RateLimitFailure.reservationExpired }
    }

    /// Releases concurrency without refunding route, credential, IP-global or uncertainty budgets.
    /// - Parameters:
    ///   - reservation: Owned single-use token.
    ///   - outcome: Cancellation certainty; both cases retain the conservative debit.
    ///   - now: Current monotonic instant.
    /// - Throws: Unknown ownership or expired uncertain release. A matched unsent release succeeds at expiry.
    public func release(_ reservation: RateLimitReservation<Instant>, outcome: RateLimitReleaseOutcome, now: Instant) async throws {
        let owned = try await ownership.beginFinalization(reservation, impact: nil)
        await releaseConcurrency(owned.request, carryThrough: outcome == .uncertain ? now : nil)
        await finish(owned, committed: false)
        guard now < owned.expiresAt || outcome == .notSent else { throw RateLimitFailure.reservationExpired }
    }

    /// Captures finite ownership and metadata counts across the fixed partition set.
    /// - Returns: Store counts; queue ownership belongs to the coordinator.
    public func snapshot() async -> SchedulingSnapshot {
        await detailedSnapshot(at: nil)
    }

    /// Samples concrete partition classifications at the caller's monotonic instant.
    /// Reclamation is unknown when no instant is supplied by an owning coordinator.
    /// - Parameter now: The coordinator's observation instant, or nil for the protocol snapshot.
    /// - Returns: Bounded current occupancy and row classes without route or identity labels.
    func detailedSnapshot(at now: Instant?) async -> SchedulingSnapshot {
        var metadata = 0, reserved = 0, learned = 0, pinned = 0, largest = 0
        var reclaimable = 0
        for partition in partitions {
            let usage = await partition.usage(at: now)
            metadata += usage.committed
            reserved += usage.credits
            learned += usage.learned
            pinned += usage.pinned
            largest = max(largest, usage.committed + usage.credits)
            reclaimable += usage.reclaimable ?? 0
        }
        var result = SchedulingSnapshot(queuedCount: 0, queuedBytes: 0,
            activeCount: await ownership.count(), metadataCount: metadata,
            reservedMetadataCount: reserved)
        result.maximumPartitionOccupancy = largest
        result.learnedRows = learned
        result.pinnedRows = pinned
        result.reclaimableRows = now == nil ? nil : reclaimable
        return result
    }

    /// Permanently refuses new grants after an accepted response cannot be reconciled.
    /// Existing reservations retain completion and release ownership for joined cleanup.
    func invalidateAuthority() async {
        responseFence.failClosed()
        await ownership.failClosed()
    }

    /// Maps a scope to one fixed partition for both preparation and observation.
    private func index<Key: Hashable>(for key: Key) -> Int {
        Int(UInt(bitPattern: key.hashValue) % UInt(partitions.count))
    }

    /// Selects a stable process-local partition without retaining extra directory entries.
    /// - Parameter key: Non-secret identity, resource or egress key.
    /// - Returns: One of the fixed bounded rate-state actors.
    private func partition<Key: Hashable>(for key: Key) -> RateLimitPartition<Instant> {
        partitions[index(for: key)]
    }

    /// Clears all concurrency retained by a successfully admitted request, including inclusive lease expiry.
    /// - Parameters:
    ///   - request: Exact originally owned request, after ownership validation.
    ///   - now: Joined uncertain effect time when an elapsed window must carry the outstanding debit.
    /// No rate debit is refunded. The two fixed actors may suspend independently without granting new quota.
    private func releaseConcurrency(_ request: RateLimitRequest, carryThrough now: Instant? = nil) async {
        await partition(for: request.identity).release(request, carryThrough: now)
        if request.usesGlobalLimit, request.usesEgressGlobalLimit, let egress = request.egress {
            await partition(for: egress).releaseEgressGlobal(egress, carryThrough: now)
        }
    }
}

/// Synchronous in-process admission fence for final 429 heads awaiting body observation.
/// Only reservation IDs are retained, bounded by active ownership. Native head hooks
/// install the marker before returning; completion clears it after rate effects settle.
final class RateLimitResponseFence: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: Set<UUID> = []
    /// Unspent grants superseded by a completed restrictive response.
    private var revoked: Set<UUID> = []
    /// Permanent shared failure remains after the last pending response settles.
    private var unavailable = false

    /// Begins one final-head hold without storing response text or a body.
    /// - Parameter id: Original single-use rate reservation.
    func begin(_ id: UUID) { lock.withLock { _ = pending.insert(id) } }

    /// Releases a settled or failed owner after its observation or shared failure latch.
    /// - Parameter id: Original reservation, harmless if no 429 head was seen.
    func finish(_ id: UUID) { lock.withLock { _ = pending.remove(id) } }

    /// Removes an ended reservation from the bounded revoked-owner set.
    /// - Parameter id: Original reservation that can no longer start a write.
    func forget(_ id: UUID) { lock.withLock { _ = revoked.remove(id) } }

    /// Revokes affected pregranted owners before a completed 429 releases its head hold.
    /// - Parameter ids: Active admitted reservation IDs with overlapping rate scopes.
    func revoke(_ ids: [UUID]) { lock.withLock { revoked.formUnion(ids) } }

    /// Binds one physical first-write check to its original reservation identity.
    /// - Parameter id: Exact grant that may be superseded by a later response.
    /// - Returns: Package-local authority used by this grant's submission gate.
    func authority(for id: UUID) -> RateLimitSubmissionAuthority {
        RateLimitSubmissionAuthority(fence: self, id: id)
    }

    /// Latches shared authority loss before a pending response marker can be removed.
    func failClosed() { lock.withLock { unavailable = true } }

    /// Runs bounded actor-local admission mutation under the same lock as head publication.
    /// - Parameter operation: Synchronous ownership transition with no suspension.
    /// - Returns: The operation's result, or nil while any 429 body remains pending.
    /// - Throws: Shared authority loss or the operation's error.
    func withNoPending<Value>(_ operation: () throws -> Value) throws -> Value? {
        try lock.withLock {
            guard !unavailable else { throw RateLimitFailure.coordinatorUnavailable }
            guard pending.isEmpty else { return nil }
            return try operation()
        }
    }

    /// Atomically permits one grant's first-write claim only while shared authority allows it.
    /// - Parameters:
    ///   - id: Original grant, possibly revoked by a completed restrictive response.
    ///   - claim: Synchronous single-use gate transition; invoked once under this lock.
    /// - Throws: A safe local authority-change marker before any write, or the claim's failure.
    func withPermission(_ id: UUID, _ claim: () throws -> Void) throws {
        try lock.withLock {
            guard !unavailable else { throw HTTPSubmissionAuthorityChanged(unavailable: true) }
            guard pending.isEmpty else { throw HTTPSubmissionAuthorityChanged() }
            guard !revoked.contains(id) else { throw HTTPSubmissionAuthorityChanged() }
            try claim()
        }
    }
}

/// A single grant's physical submission check, without a public store API change.
struct RateLimitSubmissionAuthority: HTTPSubmissionAuthority, Sendable {
    /// Shared marker and revocation state for every coordinator using this store.
    let fence: RateLimitResponseFence
    /// Exact owner whose unspent first write may be revoked.
    let id: UUID

    /// Performs this reservation's first-write claim under the shared rate fence.
    /// - Parameter claim: Synchronous gate transition that must not suspend.
    /// - Throws: A pending, revoked or permanently unavailable local authority marker.
    package func withPermission(_ claim: () throws -> Void) throws {
        try fence.withPermission(id, claim)
    }
}

/// Minimal aggregate in-flight gate; substantive rate state lives in partition actors.
private actor RateLimitOwnership<Instant: InstantProtocol> where Instant.Duration == Duration {
    let policy: SchedulingPolicy
    let responseFence: RateLimitResponseFence
    /// A conflicting observation invalidates an unpublished version permanently.
    private enum Phase { case acquiring(UUID?), admitted, finalizing(RateLimitImpact?) }
    private var active: [UUID: (token: RateLimitReservation<Instant>, phase: Phase)] = [:]
    var perIdentity: [RateLimitIdentity: Int] = [:]
    var unavailable = false

    /// Stores finite limits without creating per-identity state before admission.
    /// - Parameters:
    ///   - policy: Aggregate and per-identity active limits.
    ///   - responseFence: Synchronous head-to-observation exclusion shared by all clients.
    init(policy: SchedulingPolicy, responseFence: RateLimitResponseFence) {
        self.policy = policy
        self.responseFence = responseFence
    }

    /// Allocates a token only when both active limits permit it.
    /// - Parameters:
    ///   - request: Admitted identity and request scopes.
    ///   - now: Instant used to assign the inclusive expiration.
    /// - Returns: Token, or nil for transient saturation.
    /// - Throws: coordinatorUnavailable when response metadata could not be retained.
    func reserve(_ request: RateLimitRequest, now: Instant) throws -> RateLimitReservation<Instant>? {
        try responseFence.withNoPending {
            guard !unavailable else { throw RateLimitFailure.coordinatorUnavailable }
            guard !active.values.contains(where: {
                if case .finalizing(let impact) = $0.phase { return impact?.affects(request) == true }
                return false
            }), active.count < policy.maximumConcurrentRequests,
                  perIdentity[request.identity, default: 0] < policy.maximumConcurrentRequestsPerIdentity else { return nil }
            let reserved = policy.reservedInitialRequests
            if reserved > 0 {
                let share = request.isInitialCallback ? reserved : policy.maximumConcurrentRequests - reserved
                let occupied = active.values.count { $0.token.request.isInitialCallback == request.isInitialCallback }
                guard occupied < share else { return nil }
            }
            let token = RateLimitReservation(id: UUID(), request: request, expiresAt: now.advanced(by: policy.reservationLifetime))
            active[token.id] = (token, .acquiring(token.id))
            perIdentity[request.identity, default: 0] += 1
            return token
        } ?? nil
    }

    /// Linearizes admission only if no overlapping finalization started during preparation or debit.
    /// - Parameters:
    ///   - token: Exact acquiring owner with its final expiry.
    ///   - hint: Partition validity only when a template hint ruled out a sibling on another hash.
    /// - Returns: False for a superseded attempt. Lost authority throws and never publishes.
    func publish(_ token: RateLimitReservation<Instant>, relyingOn hint: RateLimitHintValidity?) throws -> Bool {
        try Task.checkCancellation()
        return try responseFence.withNoPending {
            guard !unavailable else { throw RateLimitFailure.coordinatorUnavailable }
            guard case .acquiring(let version) = active[token.id]?.phase, version == token.id else { return false }
            if let hint {
                // A different major may be between registration and partition mutation. After
                // that observation joins, the shared bit covers any actual withdrawal of trust.
                guard hint.isValid, !active.values.contains(where: { owner in
                    guard case .finalizing(let impact?) = owner.phase else { return false }
                    return impact.mayChangeHints && impact.request.identity == token.request.identity
                }) else { return false }
            }
            active[token.id] = (token, .admitted)
            return true
        } ?? false
    }

    /// Validates all fields and fences competing acquisitions before suspending for an observation.
    /// - Parameters:
    ///   - reservation: Unmodified issued permission, possibly past its send horizon.
    ///   - impact: Scopes this response may restrict, or nil for release without observation.
    ///   - revokePregranted: True for a completed 429 that can invalidate unspent sibling writes.
    /// - Returns: The unique original owner. A forged or repeated attempt throws without mutation.
    func beginFinalization(_ reservation: RateLimitReservation<Instant>, impact: RateLimitImpact?,
                           revokePregranted: Bool = false) throws -> RateLimitReservation<Instant> {
        guard let (token, phase) = active[reservation.id], case .admitted = phase,
              token.request == reservation.request, token.expiresAt == reservation.expiresAt,
              token.observationExpiresAt == reservation.observationExpiresAt else {
            throw RateLimitFailure.unknownReservation
        }
        if revokePregranted, let impact {
            var affected: [UUID] = []
            for (id, other) in active where id != token.id && impact.affects(other.token.request) {
                if case .admitted = other.phase { affected.append(id) }
            }
            responseFence.revoke(affected)
        }
        active[token.id]?.phase = .finalizing(impact)
        if let impact {
            for (id, other) in active where impact.affects(other.token.request) {
                if case .acquiring = other.phase { active[id]?.phase = .acquiring(nil) }
            }
        }
        return token
    }

    /// Releases the active slot only after all partition claims are finished.
    func remove(_ token: RateLimitReservation<Instant>) {
        active.removeValue(forKey: token.id)
        responseFence.forget(token.id)
        let remaining = perIdentity[token.request.identity, default: 1] - 1
        if remaining == 0 { perIdentity.removeValue(forKey: token.request.identity) }
        else { perIdentity[token.request.identity] = remaining }
    }

    /// Stops future shared admission after response learning could not retain a restriction.
    func failClosed() { unavailable = true }

    /// Returns currently retained tokens, excluding completed/released requests.
    /// - Returns: Nonnegative active ownership count.
    func count() -> Int { active.count }
}

/// Shared validation for relative delays from the wire and injected authorities.
enum RateLimitDelay {
    /// Thirty days in seconds is the supported relative-delay bound.
    private static let maximumSeconds = 2_592_000.0

    /// Converts a numeric wire value only after validating it against the supported bound.
    /// - Parameter value: Relative seconds encoded in a response header or JSON number.
    /// - Returns: Validated delay, or nil for malformed, negative, nonfinite or oversized input.
    static func parse(_ value: String) -> Duration? {
        guard let seconds = Double(value), seconds.isFinite, seconds >= 0, seconds <= maximumSeconds else {
            return nil
        }
        return .seconds(seconds)
    }

    /// Applies the same bound to a delay already decoded by the caller.
    /// - Parameter delay: Relative delay supplied to the store's completion interface.
    /// - Returns: The original delay if valid, otherwise nil.
    static func validated(_ delay: Duration) -> Duration? {
        guard delay >= .zero, delay <= .seconds(maximumSeconds) else { return nil }
        return delay
    }
}


/// Parsed relative server metadata. Malformed values are ignored conservatively.
private struct RateLimitObservation: Sendable {
    let status: Int
    /// Only a single nonblank hash, repeated identically if present more than once, can teach an alias.
    let bucket: String?
    /// Contradictory bucket fields leave more than one possible target for this debit.
    let ambiguousBucket: Bool
    let limit: Int?
    /// An ambiguous limit may tighten a measured bound but never relax it.
    let consistentLimit: Bool
    let remaining: Int?
    /// A count must be timely and unambiguous to acknowledge its own send.
    let acknowledgesDebit: Bool
    let resetAfter: Duration?
    let retryAfter: Duration?
    let global: Bool
    let shared: Bool
    /// A late observation may only restrict future admission.
    let late: Bool
    /// Only an unambiguously shared 429 is exempt from independent invalid-request pressure.
    let countsInvalid: Bool

    /// Folds the supported fields independently of order, casing and native header coalescing.
    /// - Parameters:
    ///   - status: Final HTTP status for rejection and invalid-response treatment.
    ///   - headers: Ordered wire metadata or the same fields combined by the native adapter.
    ///   - retryAfter: Decoded body delay, if available and within the supported interval.
    ///   - global: Global evidence in the response body. Header evidence can only add a restriction.
    ///   - late: Ignore positive allowance and retain the longest valid relative restriction.
    init(status: Int, headers: [HTTPHeader], retryAfter: Duration?, global: Bool, late: Bool) {
        self.late = late
        self.status = status
        var hash: String?
        var inconsistent = false
        Self.values("x-ratelimit-bucket", in: headers) { value in
            guard !value.isEmpty, value.utf8.count <= 256 else { inconsistent = true; return }
            if let hash { inconsistent = inconsistent || hash != value }
            else { hash = String(value) }
        }
        ambiguousBucket = inconsistent && hash != nil
        bucket = inconsistent ? nil : hash

        let limits = Self.counts("x-ratelimit-limit", in: headers, minimum: 1)
        limit = ambiguousBucket ? nil : limits.lowest
        consistentLimit = limits.consistent
        let available = Self.counts("x-ratelimit-remaining", in: headers, minimum: 0)
        acknowledgesDebit = !late && !ambiguousBucket && available.consistent && available.lowest != nil
        if late || ambiguousBucket {
            remaining = available.lowest == 0 ? 0 : nil
        } else {
            // Conflicting counts are not evidence of spare capacity. A malformed field
            // without any valid count leaves existing debits and the startup guard intact.
            remaining = available.consistent || available.lowest == nil ? available.lowest : 0
        }
        resetAfter = Self.delay("x-ratelimit-reset-after", headers: headers)
        let headerDelay = Self.delay("retry-after", headers: headers)
        let bodyDelay = retryAfter.flatMap(RateLimitDelay.validated)
        self.retryAfter = [headerDelay, bodyDelay, status == 429 ? resetAfter : nil].compactMap { $0 }.max()

        var observedShared = false, observedGlobal = global, otherScope = false
        Self.values("x-ratelimit-scope", in: headers) { scope in
            if scope.lowercased() == "shared" { observedShared = true }
            else {
                otherScope = true
                if scope.lowercased() == "global" { observedGlobal = true }
            }
        }
        Self.values("x-ratelimit-global", in: headers) { flag in
            if flag.lowercased() == "true" { observedGlobal = true }
        }
        self.global = observedGlobal
        shared = observedShared
        countsInvalid = status == 401 || status == 403 ||
            (status == 429 && (!observedShared || otherScope || observedGlobal))
    }

    /// Visits one token at a time without building a list of repeated fields. Only rate fields
    /// with known individual value syntax use this rule. Preserve empty tokens for conflict checks.
    /// - Parameters:
    ///   - name: Lowercase field to read.
    ///   - headers: Native response fields, including repeated names.
    ///   - visit: Consumes the next slice stripped of HTTP spaces and tabs.
    private static func values(_ name: String, in headers: [HTTPHeader], _ visit: (Substring) -> Void) {
        for header in headers where header.name.lowercased() == name {
            var rest = header.value[...]
            while true {
                let end = rest.firstIndex(of: ",") ?? rest.endIndex
                var token = rest[..<end]
                while token.first == " " || token.first == "\t" { token.removeFirst() }
                while token.last == " " || token.last == "\t" { token.removeLast() }
                visit(token)
                if end == rest.endIndex { break }
                rest = rest[end...].dropFirst()
            }
        }
    }

    /// Reads bounded integer fields, tracking disagreement independently of the smallest valid restriction.
    /// - Parameters:
    ///   - name: Lowercase limit or remaining field.
    ///   - headers: All native response fields.
    ///   - minimum: Zero for remaining counts or one for refill capacity.
    /// - Returns: Minimum valid count through one billion and whether every token agreed.
    private static func counts(_ name: String, in headers: [HTTPHeader], minimum: Int) -> (lowest: Int?, consistent: Bool) {
        var lowest: Int?
        var consistent = true
        values(name, in: headers) { token in
            guard let count = Int(token), (minimum...1_000_000_000).contains(count) else { consistent = false; return }
            if let previous = lowest, previous != count { consistent = false }
            lowest = min(lowest ?? count, count)
        }
        return (lowest, consistent)
    }

    /// Reads only relative seconds. HTTP dates fail numeric validation.
    /// - Parameters:
    ///   - name: Lowercase Retry-After or X-RateLimit-Reset-After field name.
    ///   - headers: Native response fields.
    /// - Returns: Longest valid delay through 30 days, or nil if no candidate qualifies.
    private static func delay(_ name: String, headers: [HTTPHeader]) -> Duration? {
        var longest: Duration?
        values(name, in: headers) { token in
            if let delay = RateLimitDelay.parse(String(token)) { longest = max(longest ?? .zero, delay) }
        }
        return longest
    }
}

/// One fixed actor-owned identity/resource partition. Metadata is never unbounded.
private actor RateLimitPartition<Instant: InstantProtocol> where Instant.Duration == Duration {
    /// One finite allowance floor; startup depletion is distinct from observed quota and explicit 429 restrictions.
    private struct Budget: Sendable {
        /// Known refill capacity. A cold route's one probe is a local guard, never a measured limit.
        var limit: Int?
        /// Conservative available allowance, including debits made after the last accepted observation.
        var remaining: Int
        /// Monotonic upper bound retained before the next local replenishment.
        var reset: Instant
        /// Known recurring interval, distinct from a temporary discovery deadline or a one-off block.
        var window: Duration?
        /// Owned sends still capable of completing; carried into a replenished window without refunding them.
        var inFlight: Int = 0
        /// Possible sends not acknowledged by their own valid remaining header in this window.
        /// Completed uncertain/missing-header sends remain counted until a proven reset; no per-send registry is added.
        var unrepresented: Int = 0
        /// A count or refill from an observed limit established this allowance, independently of reset evidence.
        var learned = false
        /// Replies already in flight during migration cannot relax the combined recurring bounds.
        var preserveRefill = false
        /// A one-off deadline can bind even if the observation cannot teach the next interval.
        var observedReset = false
        /// Preserve binding deadlines independently of any reported remaining count.
        var hasHorizon: Bool { observedReset || learned || blocked }
        /// Whether a rejection or late zero must survive subsequent metadata until the retained reset.
        var blocked: Bool = false
        /// Invalid responses retained by the independent outbound-IP quiet-window protection.
        var invalid: Int = 0
        /// Last debit or joined effect. Reading a deadline never extends this time.
        var lastEffect: Instant?
        /// Start of the current locally replenished window, used to retire older possible associations.
        var rolledAt: Instant?
        /// Bounded possible sends whose bucket was not proved before the response or release.
        var possibleAssociations = 0
        /// Observation time when the latest unresolved association entered the current window.
        var possibleAt: Instant?
        /// Latest applicable sibling horizon for those possible sends, without creating extra rows.
        var possibleUntil: Instant?
        /// A late hash may be stale. Fence every possible sibling through this restriction.
        var ambiguousUntil: Instant?
        /// Window carried by a rediscovery probe until its hash is known or its possible debit expires.
        var rediscoveryWindow: Duration?

        /// Applies response evidence to one refreshed row after transferring aliases and debits.
        /// - Parameters:
        ///   - observation: Independently validated counts, timing and status.
        ///   - moved: This response changed the grant's current bucket association.
        ///   - lateProbeReset: Latest plausible sibling horizon for an expired discovery attempt.
        ///   - now: Response receipt time on the shared monotonic clock.
        ///   - policy: Local fallback and minimum retry spacing, never server quota.
        mutating func apply(_ observation: RateLimitObservation, moved: Bool, lateProbeReset: Instant?,
                            now: Instant, policy: SchedulingPolicy) {
            let unresolvedProbe = rediscoveryWindow != nil
            let authoritative = learned || blocked || observation.late || unresolvedProbe
            let keepReset = hasHorizon || observation.late || unresolvedProbe
            if moved && inFlight > 1 { preserveRefill = true }
            // Only a later, uncontested confirmation of the current hash can replace the
            // recurring policy. A shorter partial reset still cannot move a live deadline back.
            let confirmed = observation.bucket != nil && !moved && !observation.late
                && !blocked && !preserveRefill && inFlight == 1
            if let bound = observation.limit {
                if observation.late || unresolvedProbe {
                    // Even an expired response may tighten an existing measurement. It
                    // cannot establish positive refill capacity on an unmeasured route.
                    if let current = limit { limit = min(current, bound) }
                    remaining = min(remaining, max(0, bound - unrepresented))
                } else {
                    limit = confirmed && observation.consistentLimit ? bound : min(limit ?? bound, bound)
                }
            }
            if let delay = observation.resetAfter {
                let interval = max(delay, policy.fairnessInterval)
                // Late or unconfirmed observations can extend a current deadline, but must
                // not speed up startup or turn its local fallback into a measured interval.
                let restrictiveOnly = observation.late || unresolvedProbe || observation.ambiguousBucket
                if !restrictiveOnly || window != nil || interval >= policy.provisionalWindow {
                    window = confirmed ? interval : max(window ?? interval, interval)
                }
                let until = now.advanced(by: delay)
                reset = keepReset ? max(reset, until) : until
                observedReset = true
            }
            if let until = lateProbeReset { reset = max(reset, until) }
            if let remaining = observation.remaining {
                let candidate = max(0, remaining - unrepresented)
                self.remaining = authoritative ? min(self.remaining, candidate) : candidate
                // An expired grant conveys only a zero floor. It cannot acknowledge a send
                // or teach the next refill a positive allowance.
                if observation.late { blocked = true }
                else if !unresolvedProbe { learned = true }
            }
            if let limit {
                remaining = min(remaining, max(0, limit - unrepresented))
            }
            if observation.status == 429 {
                remaining = 0
                let retry = now.advanced(by: observation.retryAfter ?? policy.provisionalWindow)
                reset = keepReset || observation.resetAfter != nil ? max(reset, retry) : retry
                blocked = true
            }
        }
    }

    /// Related scopes can delay a probe or extend its possible debit beyond its provisional reset.
    private struct Rediscovery {
        var retryAt: Instant?
        var siblingReset: Instant?
        var siblingWindow: Duration?
        /// Non-nil only when a retained cross-major hint excluded a potentially related row.
        var hint: RateLimitHintValidity?
    }

    private let policy: SchedulingPolicy
    private let capacity: Int
    private var budgets: [RateLimitKey: Budget] = [:]
    private var aliases: [RateLimitKey: RateLimitKey] = [:]
    /// At most one deadline per retained interaction identity. Discarded with its last route.
    private var expiries: [RateLimitIdentity: Instant] = [:]
    /// Only previously retired major scopes need template hints. They never carry positive quota.
    private var hints: [RateLimitTemplate: String] = [:]
    /// Losing even one hint requires conservative discovery without per-resource tombstones.
    private var hintValidity: RateLimitHintValidity? = RateLimitHintValidity()
    /// Conservative mode persists for the rest of this fixed partition's lifetime.
    private var conservative: Bool { hintValidity == nil }
    /// Fast path until a late restriction or conflicting hash makes bucket identity uncertain.
    private var hasAmbiguity = false
    /// Logical route pins follow hash migration. Shared keys are charged once across all their owners.
    private var claims: [UUID: Set<RateLimitKey>] = [:]
    /// The original bucket of each live grant survives alias migration until finalization.
    private var admittedKeys: [UUID: RateLimitKey] = [:]
    /// Live claims which added one possible cross-bucket debit during rediscovery.
    private var speculativeClaims: Set<UUID> = []

    /// Creates a fixed share of the total metadata cap.
    /// - Parameters:
    ///   - policy: Provisional/global/egress rules.
    ///   - capacity: Positive metadata slots assigned to this partition.
    init(policy: SchedulingPolicy, capacity: Int) { self.policy = policy; self.capacity = capacity }

    /// Recomputes finite row classes without retaining any route or credential label.
    /// - Parameter now: Shared clock instant for pressure reclamation, or nil when unavailable.
    /// - Returns: Materialized rows, promised credits and bounded classifications.
    func usage(at now: Instant?) -> (committed: Int, credits: Int, learned: Int, pinned: Int, reclaimable: Int?) {
        let pins = pinnedKeys()
        let pinned = pins.filter { budgets[$0] != nil || aliases[$0] != nil }.count
        let reclaimable = now.map { instant in
            Set(reclaimableGroups(at: instant, preserving: pins).flatMap { $0 }).count
        }
        return (metadataCount(), credits(for: pins), budgets.values.filter(\.learned).count,
            pinned, reclaimable)
    }

    /// Returns each logical scope exactly once even when several active owners share a row.
    private func pinnedKeys() -> Set<RateLimitKey> {
        claims.values.reduce(into: Set<RateLimitKey>()) { $0.formUnion($1) }
    }

    /// Counts only growth still needed by the pinned scopes. An unaliased route may also need an alias.
    private func credits(for required: Set<RateLimitKey>) -> Int {
        required.reduce(0) { count, key in
            if aliases[key] != nil { return count }
            let missing = budgets[key] == nil ? 1 : 0
            if case .route = key { return count + missing + 1 }
            return count + missing
        }
    }

    /// Pins every possible response scope before any rate debit. Existing blocks win over pressure.
    /// - Parameters:
    ///   - request: The union of required logical rows in this partition.
    ///   - now: Observation time used for independent shared and invalid-request blocks.
    /// - Returns: A refusal horizon, or nil when this partition owns the pins and credits.
    /// - Throws: Insufficient capacity before grant, leaving existing claims untouched.
    func prepare(_ request: RateLimitClaimRequest, now: Instant) throws -> Instant? {
        // Check the retained identity before a new major can trigger retirement of its last row.
        // A later supplied expiry cannot make a known-expired follow-up eligible during this sweep.
        for key in request.keys {
            if case let .route(identity, _, _) = key, let expiry = expiries[identity], now >= expiry {
                throw RateLimitFailure.deadlineExceeded
            }
        }
        let blocked = request.admissionKeys.compactMap { key -> Instant? in
            switch key {
            case .shared, .egress, .global, .egressGlobal: return scopeDelay(key, now: now)
            default: return nil
            }
        }.max()
        if let blocked { return blocked }
        claims[request.id] = request.keys
        let pins = pinnedKeys()
        let total = credits(for: pins)
        do {
            try makeRoom(for: total, now: now, preserving: pins)
        } catch {
            claims.removeValue(forKey: request.id)
            throw error
        }
        assert(metadataCount() + total <= capacity)
        return nil
    }

    /// Removes only this attempt's pins. Materialized rows and all applied debits survive either exit.
    /// - Parameters:
    ///   - id: The exact acquiring or finalizing owner.
    ///   - committed: True after observation. Aborted preparation may never have reached this partition.
    func finishClaim(_ id: UUID, committed: Bool) {
        let pins = claims.removeValue(forKey: id)
        admittedKeys.removeValue(forKey: id)
        speculativeClaims.remove(id)
        assert(!committed || pins != nil)
    }

    /// Debits a route and applicable credential-global window without suspension.
    /// - Parameters:
    ///   - request: Opaque identity/major-resource scopes.
    ///   - id: Existing bounded claim whose original physical bucket must survive migration.
    ///   - now: Admission time.
    ///   - interactionExpiresAt: Original token expiry, when known.
    /// - Returns: Required retry instant, credential cutoff and any hint dependency for publication.
    /// - Throws: Metadata exhaustion; existing depleted state remains retained.
    func reserve(_ request: RateLimitRequest, claim id: UUID, now: Instant,
                 interactionExpiresAt: Instant?) throws -> (wait: Instant?, expiry: Instant?, hint: RateLimitHintValidity?) {
        let expiry = [expiries[request.identity], interactionExpiresAt].compactMap { $0 }.min()
        if let expiry, expiry <= now { throw RateLimitFailure.deadlineExceeded }
        let route = RateLimitKey.route(request.identity, request.route, request.majorResource)
        let key = aliases[route] ?? route
        let discovery = rediscovery(request, key: key, now: now)
        if let wait = discovery.retryAt { return (wait, expiry, nil) }
        let global = RateLimitKey.global(request.identity)
        let credentialGlobal = request.usesGlobalLimit && !request.usesEgressGlobalLimit
        let required = [key] + (credentialGlobal ? [global] : [])
        try makeRoom(for: required.filter { budgets[$0] == nil }.count, now: now, preserving: Set(required))
        if budgets[key] == nil {
            budgets[key] = Budget(limit: nil, remaining: 1, reset: now.advanced(by: policy.provisionalWindow),
                                  window: nil)
        }
        if credentialGlobal, budgets[global] == nil {
            budgets[global] = Budget(limit: policy.initialGlobalRequestsPerSecond,
                remaining: policy.initialGlobalRequestsPerSecond, reset: now.advanced(by: .seconds(1)), window: .seconds(1))
        }
        var wait: Instant?
        for budgetKey in required {
            refresh(budgetKey, now: now)
            if let budget = budgets[budgetKey] {
                let possible = possibleDebit(for: budgetKey, now: now)
                if budget.remaining <= possible {
                    wait = max(wait ?? budget.reset, budget.reset)
                }
            }
        }
        if let expiry { expiries[request.identity] = expiry }
        if let wait { return (max(wait, now.advanced(by: policy.fairnessInterval)), expiry, nil) }
        if let reset = discovery.siblingReset, let window = discovery.siblingWindow, var budget = budgets[key] {
            // A probe may be spending the last unit in any of these siblings.
            // Keep their latest horizon on its own bounded row until the hash is known.
            budget.remaining = min(budget.remaining, 1)
            budget.reset = max(budget.reset, reset)
            budget.rediscoveryWindow = max(budget.rediscoveryWindow ?? window, window)
            budget.possibleAssociations = budget.possibleAssociations == Int.max ? Int.max : budget.possibleAssociations + 1
            budget.possibleAt = now
            budget.possibleUntil = max(budget.possibleUntil ?? budget.reset, budget.reset)
            budgets[key] = budget
            speculativeClaims.insert(id)
        }
        for budgetKey in required {
            budgets[budgetKey]?.lastEffect = now
            budgets[budgetKey]?.remaining -= 1
            budgets[budgetKey]?.inFlight += 1
            budgets[budgetKey]?.unrepresented += 1
        }
        admittedKeys[id] = key
        return (nil, expiry, discovery.hint)
    }

    /// Reserves the outbound-IP global startup window before an independently partitioned route.
    /// - Parameters:
    ///   - egress: Shared non-secret IP identity, independent of credential rotation.
    ///   - now: Common monotonic admission instant.
    /// - Returns: Required retry instant or nil after debiting one allowance and retaining one concurrency slot.
    /// - Throws: Bounded metadata exhaustion before permission is issued; callers never bypass this failure.
    /// The fixed one-second startup allowance uses the existing global-rate policy. Later route refusal
    /// clears concurrency but cannot refund this debit, preserving conservative composite admission.
    func reserveEgressGlobal(_ egress: UUID, now: Instant) throws -> Instant? {
        let key = RateLimitKey.egressGlobal(egress)
        try makeRoom(for: budgets[key] == nil ? 1 : 0, now: now, preserving: [key])
        if budgets[key] == nil {
            budgets[key] = Budget(limit: policy.initialGlobalRequestsPerSecond,
                remaining: policy.initialGlobalRequestsPerSecond, reset: now.advanced(by: .seconds(1)), window: .seconds(1))
        }
        refresh(key, now: now)
        if let budget = budgets[key], budget.remaining <= 0 {
            return max(budget.reset, now.advanced(by: policy.fairnessInterval))
        }
        budgets[key]?.remaining -= 1
        budgets[key]?.inFlight += 1
        budgets[key]?.unrepresented += 1
        return nil
    }

    /// Learns a global 429 for the exact outbound IP before releasing its retained concurrency.
    /// - Parameters:
    ///   - egress: Originally reserved IP-global identity; no credential identity participates in this key.
    ///   - observation: Complete parsed response metadata; only global 429 observations extend this scope.
    ///   - now: Response observation instant in the shared monotonic domain.
    /// - Throws: Metadata exhaustion while learning the restriction; the owning store then fails closed.
    /// Completion never refunds startup debits or changes limits from route-specific response headers.
    func completeEgressGlobal(_ egress: UUID, observation: RateLimitObservation, now: Instant) throws {
        // The request could have reached the server in this window. Roll while its debit is still open.
        refresh(.egressGlobal(egress), now: now)
        if observation.status == 429, observation.global {
            try block(.egressGlobal(egress), delay: observation.retryAfter ?? policy.provisionalWindow, now: now)
        }
    }

    /// Releases exactly one owned IP-global concurrency slot without refunding its consumed request allowance.
    /// - Parameters:
    ///   - egress: Original IP identity after validation.
    ///   - now: Optional uncertain completion time, applied before removing the owner.
    /// Missing state is tolerated defensively; live owned budgets are never reclaimed by metadata eviction.
    func releaseEgressGlobal(_ egress: UUID, carryThrough now: Instant? = nil) {
        let key = RateLimitKey.egressGlobal(egress)
        if let now { refresh(key, now: now) }
        if var budget = budgets[key] {
            budget.inFlight = max(0, budget.inFlight - 1)
            budgets[key] = budget
        }
    }

    /// Merges exact bucket scopes without treating a consumed startup token as learned exhaustion.
    /// Proven elapsed windows roll before response learning. A valid remaining header acknowledges
    /// only its own send; other uncertain debits remain charged across aliases and window changes.
    /// - Parameters:
    ///   - request: Original admitted request.
    ///   - id: Claim retaining the physical bucket chosen at admission.
    ///   - observation: Parsed server metadata.
    ///   - now: Response observation time.
    /// - Throws: Unexpected metadata failure. The store releases both debits after finalization.
    func complete(_ request: RateLimitRequest, claim id: UUID,
                  observation: RateLimitObservation, now: Instant) throws {
        let route = RateLimitKey.route(request.identity, request.route, request.majorResource)
        let original = aliases[route] ?? route
        let admittedKey = admittedKeys[id]
        var key = original
        // A timely binding resolves this grant's borrowed sibling debit. Earlier
        // unresolved sends on the same bounded row remain possible until their horizon.
        if !observation.late, observation.bucket != nil, speculativeClaims.contains(id),
           var probe = budgets[key] {
            let soleProbe = probe.possibleAssociations == 1 && !probe.hasHorizon &&
                probe.inFlight == 1 && probe.unrepresented == 1
            probe.possibleAssociations = max(0, probe.possibleAssociations - 1)
            if probe.possibleAssociations == 0 {
                probe.possibleAt = nil
                probe.possibleUntil = nil
                probe.rediscoveryWindow = nil
                if soleProbe, let admitted = probe.lastEffect {
                    probe.reset = admitted.advanced(by: policy.provisionalWindow)
                }
            }
            budgets[key] = probe
        }
        refreshForJoin(request, key: key, now: now)
        if request.usesGlobalLimit && !request.usesEgressGlobalLimit {
            // Completion may be the first operation to observe the reset. Carry this owner across it.
            refresh(.global(request.identity), now: now)
        }
        // A late observation can add restrictions but cannot prove where the unresolved probe spent quota.
        // Preserve its inherited horizon if the hash would merge the debit into a shorter existing window.
        let lateProbeReset: Instant? = observation.late ? budgets[key].flatMap {
            $0.rediscoveryWindow == nil ? nil : $0.reset
        } : nil
        if observation.acknowledgesDebit, var budget = budgets[key],
           budget.rediscoveryWindow == nil || observation.bucket != nil {
            // Ownership admits this completion once. Its own header represents this send, never another pending send.
            budget.unrepresented = max(0, budget.unrepresented - 1)
            budgets[key] = budget
        }
        if let hash = observation.bucket {
            reconcileHint(for: route, with: hash)
            let learnedKey = RateLimitKey.bucket(request.identity, hash, request.majorResource)
            if key != learnedKey {
                refresh(learnedKey, now: now)
                // Replacing a provisional budget needs one extra alias slot. Never drop an exhausted budget.
                let added = (budgets[learnedKey] == nil ? 1 : 0) + (aliases[route] == nil ? 1 : 0)
                try makeRoom(for: max(0, added - (budgets[key] == nil ? 0 : 1)), now: now)
                if let previous = budgets.removeValue(forKey: key) {
                    if let existing = budgets[learnedKey] {
                        budgets[learnedKey] = merge(existing, previous)
                    } else { budgets[learnedKey] = previous }
                    // Existing aliases can still point at an older learned bucket after a hash change.
                    for alias in aliases.keys where aliases[alias] == key {
                        reconcileHint(for: alias, with: hash)
                        aliases[alias] = learnedKey
                    }
                }
                aliases[route] = learnedKey
                key = learnedKey
            }
        }
        if var budget = budgets[key] {
            budget.lastEffect = now
            budget.apply(observation, moved: original != key, lateProbeReset: lateProbeReset, now: now, policy: policy)
            if observation.ambiguousBucket {
                // The same possible send can belong to any existing or subsequently learned
                // sibling. Keep it on this bounded row and charge each plausible window once.
                discardHints()
                budget.possibleAssociations = max(1, max(budget.possibleAssociations, budget.unrepresented))
                budget.possibleAt = now
                budget.possibleUntil = max(budget.possibleUntil ?? budget.reset, budget.reset)
                hasAmbiguity = true
            }
            // An outstanding operation can recreate a former hash even after its row was
            // removed. Retain the restrictive zero on the surviving group through its reset.
            let movedBucket = admittedKey != nil && admittedKey != route && admittedKey != key
            if observation.late && (observation.status == 429 || lateProbeReset != nil ||
                                     (observation.remaining == 0 && movedBucket)) {
                hasAmbiguity = true
                let horizon = budget.blocked ? budget.reset : lateProbeReset ?? budget.reset
                budget.ambiguousUntil = max(budget.ambiguousUntil ?? horizon, horizon)
            }
            budgets[key] = budget
        }
        extendPossibleAssociations(in: key.group, now: now)
        if !request.usesEgressGlobalLimit, observation.status == 429, observation.global {
            try block(.global(request.identity), delay: observation.retryAfter ?? policy.provisionalWindow, now: now)
        }
    }

    /// Combines two newly discovered aliases while charging each source's unrepresented debits once.
    /// A provisional startup floor supplies no server exhaustion/reset evidence. Two authoritative
    /// floors retain their conservative minimum and latest reset; uncertain releases never refund quota.
    /// - Parameters:
    ///   - existing: Current destination bucket, already refreshed at the observation instant.
    ///   - incoming: Removed source bucket, whose aliases and ownership move to the destination together.
    /// - Returns: A finite merged allowance retaining every outstanding owner and unrepresented debit.
    private func merge(_ existing: Budget, _ incoming: Budget) -> Budget {
        var merged = existing
        // Compare measured fields independently. Neither a startup guard nor an inherited
        // rediscovery deadline establishes the confirmed bucket's next refill policy.
        merged.limit = [existing.limit, incoming.limit].compactMap { $0 }.min()
        merged.window = [existing.window, incoming.window].compactMap { $0 }.max()
        if incoming.hasHorizon && !existing.hasHorizon { merged.reset = incoming.reset }
        else if existing.hasHorizon == incoming.hasHorizon { merged.reset = max(existing.reset, incoming.reset) }

        // Each floor already includes its own owners. Charge only the opposite row's possible
        // sends, once. Without any measured allowance, keep the more restrictive startup guard.
        let existingAllowance = existing.learned || existing.blocked
        let incomingAllowance = incoming.learned || incoming.blocked
        let left = max(0, existing.remaining - incoming.unrepresented)
        let right = max(0, incoming.remaining - existing.unrepresented)
        switch (existingAllowance, incomingAllowance) {
        case (true, true): merged.remaining = min(left, right)
        case (true, false): merged.remaining = left
        case (false, true): merged.remaining = right
        case (false, false): merged.remaining = min(existing.remaining, incoming.remaining)
        }
        merged.inFlight = existing.inFlight + incoming.inFlight
        merged.unrepresented = existing.unrepresented + incoming.unrepresented
        merged.observedReset = existing.observedReset || incoming.observedReset
        merged.preserveRefill = existing.preserveRefill || incoming.preserveRefill
        merged.learned = existing.learned || incoming.learned
        merged.blocked = existing.blocked || incoming.blocked
        merged.ambiguousUntil = [existing.ambiguousUntil, incoming.ambiguousUntil].compactMap { $0 }.max()
        merged.rolledAt = [existing.rolledAt, incoming.rolledAt].compactMap { $0 }.max()
        merged.possibleAssociations = existing.possibleAssociations > Int.max - incoming.possibleAssociations
            ? Int.max : existing.possibleAssociations + incoming.possibleAssociations
        merged.possibleAt = [existing.possibleAt, incoming.possibleAt].compactMap { $0 }.max()
        merged.possibleUntil = [existing.possibleUntil, incoming.possibleUntil].compactMap { $0 }.max()
        if let until = merged.ambiguousUntil { merged.reset = max(merged.reset, until) }
        return merged
    }

    /// Frees route/global concurrency without refunding uncertainty or rate debits.
    /// - Parameters:
    ///   - request: Original validated reservation.
    ///   - now: Optional uncertain completion time for carrying debits across elapsed windows.
    func release(_ request: RateLimitRequest, carryThrough now: Instant? = nil) {
        let route = RateLimitKey.route(request.identity, request.route, request.majorResource)
        let key = aliases[route] ?? route
        if let now {
            // Carry the possible effect into the current window before removing its in-flight debit.
            refreshForJoin(request, key: key, now: now)
            budgets[key]?.lastEffect = now
            if request.usesGlobalLimit && !request.usesEgressGlobalLimit {
                refresh(.global(request.identity), now: now)
            }
        }
        if var budget = budgets[key] {
            budget.inFlight = max(0, budget.inFlight - 1)
            if budget.inFlight == 0 { budget.preserveRefill = false }
            budgets[key] = budget
        }
        let global = RateLimitKey.global(request.identity)
        if request.usesGlobalLimit, !request.usesEgressGlobalLimit, var budget = budgets[global] {
            budget.inFlight = max(0, budget.inFlight - 1)
            budgets[global] = budget
        }
    }

    /// Reads a shared-resource/egress block without allocating metadata on every request.
    /// - Parameters:
    ///   - key: Applicable non-credential scope.
    ///   - now: Current instant.
    /// - Returns: Block expiry, or nil when eligible.
    func scopeDelay(_ key: RateLimitKey, now: Instant) -> Instant? {
        guard let budget = budgets[key], budget.reset > now, budget.remaining == 0 else { return nil }
        return budget.reset
    }

    /// Conservatively extends a resource/global block, retaining the latest deadline.
    /// - Parameters:
    ///   - key: Scope receiving the block.
    ///   - delay: Nonnegative relative wait.
    ///   - now: Response observation instant.
    /// - Throws: Metadata exhaustion without evicting live/exhausted state.
    func block(_ key: RateLimitKey, delay: Duration, now: Instant) throws {
        if budgets[key] == nil { try makeRoom(for: 1, now: now) }
        var budget = budgets[key] ?? Budget(limit: 1, remaining: 0, reset: now, window: policy.provisionalWindow)
        budget.remaining = 0
        budget.reset = max(budget.reset, now.advanced(by: delay))
        budget.blocked = true
        budgets[key] = budget
    }

    /// Counts invalid responses since the last full quiet interval and trips early.
    /// Extending the quiet interval conservatively covers rolling server windows
    /// with constant metadata; low continuous invalid traffic may trip earlier.
    /// - Parameters:
    ///   - egress: Opaque outbound-IP identity shared across credentials.
    ///   - now: Response observation time.
    /// - Throws: Metadata exhaustion; callers must stop admitting through a failed authority.
    func recordInvalid(_ egress: UUID, now: Instant) throws {
        let key = RateLimitKey.egress(egress)
        if budgets[key] == nil { try makeRoom(for: 1, now: now) }
        var budget = budgets[key] ?? Budget(limit: 1, remaining: 1, reset: now, window: policy.invalidRequestWindow)
        if budget.reset <= now {
            budget.invalid = 0; budget.remaining = 1
            budget.reset = now.advanced(by: policy.invalidRequestWindow)
        }
        // Reset only after a full quiet interval. This conservatively covers every
        // rolling server window without retaining one timestamp per response.
        budget.reset = max(budget.reset, now.advanced(by: policy.invalidRequestWindow))
        if budget.invalid < policy.invalidRequestThreshold { budget.invalid += 1 }
        if budget.invalid >= policy.invalidRequestThreshold { budget.remaining = 0 }
        budgets[key] = budget
    }

    /// Returns all retained rate records and aliases within this fixed partition.
    /// - Returns: A nonnegative count no greater than the assigned capacity.
    func metadataCount() -> Int { budgets.count + aliases.count + hints.count }

    /// Carries an unresolved probe across each plausible refill before the last owner leaves.
    /// - Parameters:
    ///   - request: Original route and identity whose hints governed discovery.
    ///   - key: Currently pinned provisional row or learned budget.
    ///   - now: Response or uncertain-release instant, inclusive of any matching reset.
    private func refreshForJoin(_ request: RateLimitRequest, key: RateLimitKey, now: Instant) {
        if let budget = budgets[key], budget.rediscoveryWindow != nil, let start = budget.lastEffect,
           now < budget.reset, now > start {
            // The latest reset has not elapsed, but a shorter sibling may have rolled.
            // The live probe pins its entire group. Revisit those bounded rows with the
            // original admission time instead of storing a list of sibling windows.
            if let until = rediscovery(request, key: key, now: start, joinedAt: now).siblingReset {
                budgets[key]?.reset = max(budget.reset, until)
                if budget.possibleAssociations > 0 {
                    budgets[key]?.possibleUntil = max(budget.possibleUntil ?? until, until)
                }
            }
        }
        refresh(key, now: now)
        if let budget = budgets[key], budget.possibleAssociations > 0 {
            budgets[key]?.possibleUntil = max(budget.possibleUntil ?? budget.reset, budget.reset)
        }
    }

    /// Rolls elapsed windows forward while reserving room for outstanding sends.
    /// - Parameters:
    ///   - key: Existing rate budget key.
    ///   - now: Current monotonic instant.
    private func refresh(_ key: RateLimitKey, now: Instant) {
        guard var budget = budgets[key], budget.reset <= now else { return }
        if budget.inFlight == 0 { budget.rediscoveryWindow = nil }
        let measured = budget.rediscoveryWindow == nil ? budget.limit : nil
        budget.remaining = max(0, (measured ?? 1) - budget.inFlight)
        // A previous count expires with its window. Preserve an outstanding owner's
        // conservative floor, but a fresh one-probe fallback is never an observed capacity.
        budget.learned = measured != nil
        budget.unrepresented = budget.inFlight
        budget.blocked = false
        budget.observedReset = budget.window != nil
        let interval = budget.window ?? policy.provisionalWindow
        budget.reset = now.advanced(by: max(interval, budget.rediscoveryWindow ?? interval))
        budget.rolledAt = now
        if let until = budget.possibleUntil, until <= now {
            budget.possibleAssociations = 0
            budget.possibleAt = nil
            budget.possibleUntil = nil
        }
        budgets[key] = budget
    }

    /// Counts unresolved sends which could have spent the target's current window.
    /// An old possible send stops charging this bucket once this bucket actually rolls.
    /// - Parameters:
    ///   - key: Bucket or provisional route whose next permission is being decided.
    ///   - now: Current monotonic admission instant.
    /// - Returns: Nonnegative possible debits already represented on their own bounded rows.
    private func possibleDebit(for key: RateLimitKey, now: Instant) -> Int {
        guard let target = budgets[key] else { return 0 }
        var count = 0
        for (sibling, budget) in budgets where sibling != key && sibling.group == key.group {
            guard budget.possibleAssociations > 0, let until = budget.possibleUntil, until > now else { continue }
            if let rolled = target.rolledAt, let possibleAt = budget.possibleAt, possibleAt < rolled { continue }
            count = min(Int.max - budget.possibleAssociations, count) + budget.possibleAssociations
        }
        return count
    }

    /// Reconciles a possible debit when a sibling teaches or extends its actual window.
    /// Expired sibling windows roll first so a reply after their reset charges the current
    /// window, while a later independent rollover ends only that sibling's old charge.
    /// - Parameters:
    ///   - group: One credential and major whose rows can share an unknown bucket.
    ///   - now: Observation instant used to distinguish live and elapsed windows.
    private func extendPossibleAssociations(in group: RateLimitGroup, now: Instant) {
        let possible = budgets.compactMap { key, budget -> RateLimitKey? in
            guard key.group == group, budget.possibleAssociations > 0,
                  let until = budget.possibleUntil, until > now else { return nil }
            return key
        }
        for key in possible {
            guard let marker = budgets[key], let at = marker.possibleAt else { continue }
            var until = marker.possibleUntil ?? now
            for sibling in Array(budgets.keys) where sibling != key && sibling.group == group {
                guard case .bucket = sibling else { continue }
                refresh(sibling, now: now)
                guard let current = budgets[sibling] else { continue }
                if let rolled = current.rolledAt, at < rolled { continue }
                until = max(until, current.reset)
            }
            budgets[key]?.possibleUntil = until
        }
    }

    /// Checks uncertain routing against potentially related siblings within one identity and major.
    /// - Parameters:
    ///   - request: Scope of the requested send and source of any retained template hint.
    ///   - key: Current route or learned bucket for the request.
    ///   - now: Admission instant in the shared monotonic domain.
    ///   - joinedAt: For a joining probe, extend only siblings that could already have refilled.
    /// - Returns: A delay for live sibling restrictions and bounds for retaining any unresolved probe debit.
    private func rediscovery(_ request: RateLimitRequest, key: RateLimitKey, now: Instant, joinedAt: Instant? = nil) -> Rediscovery {
        var result = Rediscovery()
        guard conservative || !hints.isEmpty || hasAmbiguity else { return result }
        if case .route = key, let unresolved = budgets[key], unresolved.possibleAssociations > 0,
           let until = unresolved.possibleUntil, until > now {
            // Its original send still has no proven bucket. A missing or retired sibling
            // must not turn this route's later provisional refill into another permission.
            result.retryAt = until
        }
        let template = RateLimitTemplate(identity: request.identity, route: request.route)
        let hint = hints[template]
        for (sibling, budget) in budgets where sibling != key && sibling.group == key.group {
            if let until = budget.ambiguousUntil, until > now {
                result.retryAt = max(result.retryAt ?? until, until)
            }
            guard conservative || !hints.isEmpty else { continue }
            // A hint can justify the first probe, but another major may contradict it
            // after publication or after an uncertain join. Keep the possible spend on
            // the probe's own row until a timely hash actually proves separation.
            if case .route = key {
                let interval = budget.window ?? policy.provisionalWindow
                let window = max(interval, budget.rediscoveryWindow ?? interval)
                var reset = budget.reset > now ? budget.reset : now.advanced(by: window)
                if let joinedAt, joinedAt >= reset { reset = joinedAt.advanced(by: window) }
                result.siblingReset = max(result.siblingReset ?? reset, reset)
                result.siblingWindow = max(result.siblingWindow ?? window, window)
            }
            switch (key, sibling) {
            case (.bucket, .bucket): continue
            case let (.route, .bucket(_, hash, _)) where !conservative && hint != nil && hint != hash:
                result.hint = hintValidity
                continue
            default: break
            }
            // An open owner can confirm spare headroom well before its reset. Ask the store
            // again after one interval. A settled debit or actual depletion keeps its own horizon.
            let settled = budget.unrepresented > budget.inFlight
            let depleted = budget.remaining <= possibleDebit(for: sibling, now: now) && budget.rediscoveryWindow == nil &&
                (budget.learned || budget.inFlight == 0)
            if budget.reset > now && (budget.blocked || depleted || settled) {
                result.retryAt = max(result.retryAt ?? budget.reset, budget.reset)
            } else if budget.inFlight > 0 {
                let recheck = now.advanced(by: policy.fairnessInterval)
                result.retryAt = max(result.retryAt ?? recheck, recheck)
            }
        }
        return result
    }

    /// Invalidates unpublished discoveries before forgetting the last trustworthy grouping.
    private func discardHints() {
        hintValidity?.invalidate()
        hintValidity = nil
        hints.removeAll()
    }

    /// Checks the reporting route and every indirectly moved alias against its retired template.
    /// - Parameters:
    ///   - route: Logical credential, method template and major whose mapping is moving.
    ///   - hash: Newly reported grouping. It carries no allowance across majors.
    private func reconcileHint(for route: RateLimitKey, with hash: String) {
        guard !hints.isEmpty, case let .route(identity, name, _) = route,
              let old = hints[RateLimitTemplate(identity: identity, route: name)] else { return }
        if old != hash { discardHints() }
    }

    /// Finds complete unowned groups before refreshing elapsed windows. Live owners, resets and
    /// counters take priority over token expiry. No positive budget is transferred across majors.
    /// - Parameters:
    ///   - now: Shared monotonic observation instant.
    ///   - preserving: Logical keys required by every prepared attempt, including this acquisition.
    /// - Returns: Expired interaction groups first, then safely idle groups.
    private func reclaimableGroups(at now: Instant, preserving: Set<RateLimitKey>) -> [[RateLimitKey]] {
        // A new route without a row has no historical state to pin. Protecting its entire major
        // would prevent a quiescent older sibling from ever making room for this very discovery.
        var excluded = Set(preserving.filter { budgets[$0] != nil || aliases[$0] != nil }.map(\.group))
        var groups: [RateLimitGroup: [RateLimitKey]] = [:]
        for (key, budget) in budgets {
            if budget.inFlight > 0 || budget.reset > now ||
                (budget.possibleUntil.map { $0 > now } ?? false) || (budget.lastEffect ?? now) > now {
                excluded.insert(key.group)
            }
            groups[key.group, default: []].append(key)
        }
        for route in aliases.keys { groups[route.group, default: []].append(route) }
        var expired: [[RateLimitKey]] = [], idle: [[RateLimitKey]] = []
        for (group, keys) in groups where !excluded.contains(group) {
            if case let .routes(identity, _) = group, let expiry = expiries[identity] {
                if expiry <= now { expired.append(keys) }
            } else { idle.append(keys) }
        }
        return expired + idle
    }

    /// Retires quiescent groups in bounded batches on pressure. Replacing an alias with a hint
    /// costs at most its former row. Discard hints before denying an otherwise affordable grant.
    /// - Throws: Metadata exhaustion when actual live restrictions prevent the requested growth.
    private func makeRoom(for additional: Int, now: Instant, preserving: Set<RateLimitKey> = []) throws {
        guard metadataCount() + additional > capacity else { return }
        let target = max(0, capacity - additional - capacity / 8)
        for group in reclaimableGroups(at: now, preserving: preserving) {
            for key in group {
                if case let .route(identity, route, major) = key,
                   case let .bucket(_, hash, _) = aliases.removeValue(forKey: key),
                   !conservative, expiries[identity] == nil {
                    let template = RateLimitTemplate(identity: identity, route: route)
                    // A different major may already have moved before this hint existed.
                    let conflicts = aliases.contains { alias, target in
                        guard case let .route(owner, name, _) = alias, owner == identity, name == route,
                              case let .bucket(_, live, _) = target else { return false }
                        return live != hash
                    }
                    if major.isEmpty || conflicts || (hints[template] != nil && hints[template] != hash) {
                        discardHints()
                    } else { hints[template] = hash }
                }
                budgets.removeValue(forKey: key)
            }
            if metadataCount() <= target { break }
        }
        if !expiries.isEmpty {
            let retained = Set(budgets.keys.compactMap { key -> RateLimitIdentity? in
                if case let .routes(identity, _) = key.group { return identity }
                return nil
            })
            expiries = expiries.filter { retained.contains($0.key) }
        }
        if metadataCount() + additional > capacity && !hints.isEmpty {
            discardHints()
        }
        guard metadataCount() + additional <= capacity else { throw RateLimitFailure.metadataFull }
    }
}
