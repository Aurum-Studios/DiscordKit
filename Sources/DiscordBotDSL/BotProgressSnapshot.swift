// File: Sources/DiscordBotDSL/BotProgressSnapshot.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordClient
import DiscordGateway
import DiscordHTTP
import Foundation

/// Finite transitions in one trusted bot invocation. A later stage implies its predecessors
/// completed for that invocation, but separate actor samples are never a transaction.
public enum BotProgressStage: String, Sendable, Equatable, Hashable {
    /// A trusted interaction entered the private adapter from client ingestion.
    case interactionReceipt = "interaction_receipt"
    /// The private bounded subscription accepted an interaction copy.
    case privateOffer = "private_offer"
    /// A bounded envelope decoded and passed application and command-shape validation.
    case validatedInteraction = "validated_interaction"
    /// Local and shared handler admission completed before exact route entry.
    case admission = "admission"
    /// A command entered its route after local and shared handler admission.
    case routeStarted = "route_started"
    /// An initial callback received a definite terminal outcome.
    case initialResponse = "initial_response"
    /// An original edit or follow-up received a definite terminal outcome.
    case continuation = "continuation"
    /// A routed invocation completed after its handler and response ownership joined.
    case invocationCompleted = "invocation_completed"
    /// A supervised runtime completed cleanup of its children and dependencies.
    case cleanupCompleted = "cleanup_completed"

    /// Fixed pipeline order for selecting the deepest completed stage in one local run.
    package var rank: Int {
        switch self {
        case .interactionReceipt: 0
        case .privateOffer: 1
        case .validatedInteraction: 2
        case .admission: 3
        case .routeStarted: 4
        case .initialResponse: 5
        case .continuation: 6
        case .invocationCompleted: 7
        case .cleanupCompleted: 8
        }
    }
}

/// Content-free reasons for a transition that did not complete. These never contain
/// interaction, route, credential, header, payload or arbitrary dependency text.
public enum BotProgressFailure: String, Sendable, Equatable {
    /// Input lacks the client-owned socket receipt proof required for trusted admission.
    case untrustedReceipt
    /// The private event queue could not retain a complete next interaction.
    case privateQueueOverflow
    /// Input arrived without an active private subscriber, independently of capacity.
    case privateQueueClosed
    /// The bounded typed envelope or route shape is malformed.
    case malformedInteraction
    /// The decoded application does not match this bot's configured application.
    case wrongApplication
    /// No command route accepted an otherwise valid interaction.
    case unmatchedCommand
    /// A response owner reported a definite rejection before remote acceptance.
    case definiteRejection
    /// A callback was proved to have made no transport submission.
    case definitelyUnsent
    /// Local bounded rate admission refused before transport handoff.
    case preflightDenied
    /// Legacy busy policy could not claim normal local/shared admission; its precise owner is unavailable.
    case normalAdmissionUnavailable
    /// Local handler task capacity refused this invocation before route entry.
    case localHandlersFull
    /// Shared process handler permit capacity refused before route entry.
    case sharedHandlersFull
    /// The exact command router refused its finite handler slot.
    case routerFull
    /// All configured initial-response handler credits were held.
    case initialHandlersFull
    /// Bounded retained event or byte capacity could not preserve admission.
    case retainedCapacity
    /// Same-shard serialization still owned the preceding callback.
    case serialShardOccupied
    /// Required earlier ordered projection had not completed.
    case predecessorIncomplete
    /// Original receipt window expired before handler entry.
    case expiredBeforeEntry
    /// Socket or ordered-projection generation lost its authority.
    case invalidGeneration
    /// The invocation has no supported fixed-shape busy refusal.
    case unsupportedRefusal
    /// The injected rate authority failed closed before transport handoff.
    case authorityUnavailable
    /// The original response or token window elapsed before confirmation.
    case expiredEffect
    /// A response may have reached Discord without a confirmed result.
    case uncertainEffect
    /// The caller cancelled an owned operation before its normal completion.
    case cancellation
    /// A supervised child or cleanup dependency failed with a closed category.
    case ownerFailure
}

/// Fixed effect families kept separate so an original edit cannot count as a follow-up.
public enum BotEffectKind: String, Sendable, Hashable {
    /// One original interaction callback or deferral.
    case initial
    /// One edit of the original interaction response.
    case originalEdit
    /// One additional interaction response.
    case followup
}

/// Terminal certainty for one logical effect, independently of any HTTP retry attempts.
public enum BotEffectOutcome: String, Sendable {
    /// A complete success response confirmed the effect.
    case confirmed
    /// A complete API response definitely rejected the effect.
    case definiteRejection
    /// The transport or authority proved no request was submitted.
    case definitelyUnsent
    /// The original response or token deadline expired before effect confirmation.
    case expired
    /// Submission or server outcome could not be proved; no replay authority follows.
    case uncertain
}

/// Saturating logical-effect counters; attempts and retries are distinct from terminal outcomes.
public struct BotEffectCounts: Sendable, Equatable {
    /// Original logical operations entering the selected effect family.
    public internal(set) var attempted: UInt64 = 0
    /// Additional physical retries, excluding first attempts; nil without exact attempt evidence.
    public internal(set) var retries: UInt64?
    /// Confirmed complete successes.
    public internal(set) var confirmed: UInt64 = 0
    /// Confirmed complete API rejections.
    public internal(set) var definiteRejections: UInt64 = 0
    /// Proven no-send terminal operations.
    public internal(set) var definitelyUnsent: UInt64 = 0
    /// Terminal operations whose original deadline elapsed without confirmation.
    public internal(set) var expired: UInt64 = 0
    /// Outcomes that may have reached the remote API without confirmation.
    public internal(set) var uncertain: UInt64 = 0
}

/// Fixed current admission gauges and saturating decisions for a trusted adapter run.
/// Shared handler values include other users of the explicitly injected authority.
public struct BotAdmissionProgress: Sendable {
    /// Valid trusted interaction receipts that attempted private admission.
    public let attempted: UInt64
    /// Current bounded private queue copies awaiting dispatch.
    public let queued: Int
    /// Initial-only credits held by pre-route or admitted handlers, nil without the deadline policy.
    public let preResponseActive: Int?
    /// Admitted handlers after confirmed initial credit release; nil without an exact
    /// per-handler phase source. Never derive this by subtracting two unrelated gauges.
    public let postResponseActive: Int?
    /// Process-shared active and waiting handler permits, nil without that authority.
    public let sharedHeld: Int?
    public let sharedWaiting: Int?
    /// Process-shared blocking `acquire` capacity refusals, nil without that authority.
    /// Nonblocking `tryAcquire` misses are excluded and belong to local decisions.
    public let sharedRefused: UInt64?
    /// Current single refusal child count; a nonzero value remains owned until callback cleanup.
    public let refusalActive: Int
    /// Refusal attempts and unserved drops; neither implies a confirmed remote response.
    public let refused: UInt64
    public let dropped: UInt64
    /// Drops whose original receipt window elapsed before normal handler entry.
    public let expiredBeforeEntry: UInt64
    /// Real router admissions, independent of malformed or unmatched attempts.
    public let routeStarts: UInt64

    /// Copies separately sampled local and optional shared admission values.
    /// - Parameters:
    ///   - attempted: Valid trusted receipts.
    ///   - queued: Current private queue copies.
    ///   - preResponseActive: Current initial-credit owners when available.
    ///   - postResponseActive: Current post-response handlers when available.
    ///   - sharedHeld: Current process-wide shared permits when supplied.
    ///   - sharedWaiting: Current process-wide shared waiters when supplied.
    ///   - sharedRefused: Saturating shared admission refusals when supplied.
    ///   - refusalActive: Current private refusal child count.
    ///   - refused: Saturating refusal attempts.
    ///   - dropped: Saturating unserved decisions.
    ///   - expiredBeforeEntry: Saturating deadline-expired unserved decisions.
    ///   - routeStarts: Saturating real route admissions.
    package init(attempted: UInt64, queued: Int, preResponseActive: Int?, postResponseActive: Int?,
        sharedHeld: Int?, sharedWaiting: Int?, sharedRefused: UInt64?, refusalActive: Int,
        refused: UInt64, dropped: UInt64, expiredBeforeEntry: UInt64, routeStarts: UInt64) {
        self.attempted = attempted; self.queued = queued
        self.preResponseActive = preResponseActive; self.postResponseActive = postResponseActive
        self.sharedHeld = sharedHeld; self.sharedWaiting = sharedWaiting; self.sharedRefused = sharedRefused
        self.refusalActive = refusalActive; self.refused = refused; self.dropped = dropped
        self.expiredBeforeEntry = expiredBeforeEntry; self.routeStarts = routeStarts
    }
}

/// Actual bounded HTTP transport pool occupancy supplied by its owning adapter.
/// A rate reservation is not a physical connection, and nil means no pool owner was sampled.
public struct BotHTTPPoolSnapshot: Sendable, Equatable {
    /// Current connecting, sending or caller-held response-body slots.
    public let activeConnections: Int
    /// Reusable established idle connections retained by the owner.
    public let idleConnections: Int

    /// Validates a transport owner's nonnegative current connection counts.
    /// - Parameters:
    ///   - activeConnections: Connecting or actively retained slots.
    ///   - idleConnections: Reusable idle slots.
    /// - Returns: Nil for malformed negative source counts; no false zero is emitted.
    public init?(activeConnections: Int, idleConnections: Int) {
        guard activeConnections >= 0, idleConnections >= 0 else { return nil }
        self.activeConnections = activeConnections
        self.idleConnections = idleConnections
    }
}

/// Bounded aggregate observation of one local bot run. Counts saturate instead of wrapping.
/// Observation time is monotonic and local to the adapter; the embedded client, shard, queue,
/// handler and HTTP values are sequential actor reads and may describe different instants.
/// No completed command history or identifying input is retained.
public struct BotProgressSnapshot: Sendable {
    /// Adapter-clock offset at the start of this sample.
    public let observedAt: Duration
    /// Nonwrapping sequence incremented once per sampling call.
    public let sampleSequence: UInt64
    /// Nonwrapping sequence incremented at each recorded transition or failure.
    public let eventSequence: UInt64
    /// Total trusted interaction receipt attempts, including those rejected before queueing.
    public let interactionReceipts: UInt64
    /// Total accepted private offers, excluding overflow and closed-queue failures.
    public let privateOffers: UInt64
    /// Deepest successful transition seen in this local run; lower stages on later
    /// invocations do not erase evidence of earlier completed work.
    public let lastSuccessfulTransition: BotProgressStage?
    /// Saturating success counts per fixed stage, with at most nine keys.
    public let stageSuccesses: [BotProgressStage: UInt64]
    /// Last monotonic adapter-clock offset of success at each fixed stage.
    public let lastStageSuccessAt: [BotProgressStage: Duration]
    /// Exact stage whose most recent attempt failed, distinct from the last success.
    public let lastFailureStage: BotProgressStage?
    /// Most recent closed reason for an incomplete transition.
    public let lastFailure: BotProgressFailure?
    /// Current private subscription copies; bounded by its configured event and byte limits.
    public let privateBufferedEvents: Int
    /// Current private subscription envelope bytes.
    public let privateBufferedBytes: Int
    /// Current private input subscriptions, including an idle subscription that still owns its queue.
    public let privateSubscriptions: Int
    /// Current router tasks, including callbacks still joining.
    public let activeHandlers: Int
    /// Initial callback tasks retaining their special admission credit.
    public let initialHandlers: Int
    /// Adapter preparation generation, zero before preparation and one for this single-use adapter.
    public let runGeneration: UInt64
    /// Sequential client and shard observation, absent before the adapter is prepared.
    public let client: ClientSnapshot?
    /// Sequential ordinary REST authority observation.
    public let scheduling: SchedulingSnapshot?
    /// Separate initial-response authority, nil unless its owner supplies an aggregate read.
    public let initialScheduling: SchedulingSnapshot?
    /// Separate original-edit/follow-up authority, nil unless its owner supplies an aggregate read.
    public let continuationScheduling: SchedulingSnapshot?
    /// Actual transport pool counts from optional independent owner samplers.
    public internal(set) var ordinaryPool: BotHTTPPoolSnapshot? = nil
    public internal(set) var initialPool: BotHTTPPoolSnapshot? = nil
    public internal(set) var continuationPool: BotHTTPPoolSnapshot? = nil
    /// Number of content-free observations dropped by a configured bounded sink;
    /// nil when its owner did not provide loss accounting.
    public internal(set) var diagnosticLoss: UInt64?
    /// First missing boundary in this local run, preserved through later cancellation and cleanup.
    public internal(set) var firstMissingStage: BotProgressStage?
    /// Closed first-miss reason, paired with `firstMissingStage`.
    public internal(set) var firstMissingReason: BotProgressFailure?
    /// Age of the oldest bounded active effect at `observedAt`; nil when no effect is
    /// active or when a live effect exceeded the age cap. Check `activeEffects` to distinguish.
    public internal(set) var oldestActiveAge: Duration?
    /// Live logical effect owners, including any whose age slot exceeded the diagnostic cap.
    public internal(set) var activeEffects: UInt64 = 0
    /// Fixed-family effect counters; absent families have zero operations.
    public internal(set) var effects: [BotEffectKind: BotEffectCounts] = [:]
    /// Active age entries lost only when the fixed local ledger cap is reached.
    public internal(set) var internalObservationLoss: UInt64 = 0
    /// Current bounded private/shared handler admission and closed decision counters.
    public internal(set) var admission: BotAdmissionProgress?

    /// Binds one already sampled set of finite counts without acquiring more actor ownership.
    /// - Parameters:
    ///   - observedAt: Adapter monotonic offset when sampling began.
    ///   - sampleSequence: Saturating sample sequence.
    ///   - eventSequence: Saturating transition sequence.
    ///   - interactionReceipts: Trusted receipt attempts.
    ///   - privateOffers: Successful private queue offers.
    ///   - lastSuccessfulTransition: Deepest actual successful boundary, if any.
    ///   - stageSuccesses: Fixed per-stage saturating counters.
    ///   - lastStageSuccessAt: Fixed per-stage monotonic last-success offsets.
    ///   - lastFailureStage: Exact incomplete boundary, if any.
    ///   - lastFailure: Last closed incomplete-boundary reason, if any.
    ///   - privateBufferedEvents: Current private queue count.
    ///   - privateBufferedBytes: Current private queue bytes.
    ///   - privateSubscriptions: Current private input subscription owners.
    ///   - activeHandlers: Current router tasks.
    ///   - initialHandlers: Current initial-credit tasks.
    ///   - runGeneration: Single-use adapter preparation generation.
    ///   - client: Optional sequential client/shard sample.
    ///   - scheduling: Optional sequential ordinary REST sample.
    ///   - initialScheduling: Optional shared initial-response authority sample.
    ///   - continuationScheduling: Optional shared edit/follow-up authority sample.
    ///   - diagnosticLoss: Saturating bounded-observer loss count, or nil when unavailable.
    package init(observedAt: Duration, sampleSequence: UInt64, eventSequence: UInt64,
        interactionReceipts: UInt64, privateOffers: UInt64,
        lastSuccessfulTransition: BotProgressStage?, stageSuccesses: [BotProgressStage: UInt64],
        lastStageSuccessAt: [BotProgressStage: Duration], lastFailureStage: BotProgressStage?,
        lastFailure: BotProgressFailure?,
        privateBufferedEvents: Int, privateBufferedBytes: Int, privateSubscriptions: Int,
        activeHandlers: Int,
        initialHandlers: Int, runGeneration: UInt64, client: ClientSnapshot?, scheduling: SchedulingSnapshot?,
        initialScheduling: SchedulingSnapshot?, continuationScheduling: SchedulingSnapshot?,
        diagnosticLoss: UInt64?) {
        self.observedAt = observedAt
        self.sampleSequence = sampleSequence
        self.eventSequence = eventSequence
        self.interactionReceipts = interactionReceipts
        self.privateOffers = privateOffers
        self.lastSuccessfulTransition = lastSuccessfulTransition
        self.stageSuccesses = stageSuccesses
        self.lastStageSuccessAt = lastStageSuccessAt
        self.lastFailureStage = lastFailureStage
        self.lastFailure = lastFailure
        self.privateBufferedEvents = privateBufferedEvents
        self.privateBufferedBytes = privateBufferedBytes
        self.privateSubscriptions = privateSubscriptions
        self.activeHandlers = activeHandlers
        self.initialHandlers = initialHandlers
        self.runGeneration = runGeneration
        self.client = client
        self.scheduling = scheduling
        self.initialScheduling = initialScheduling
        self.continuationScheduling = continuationScheduling
        self.diagnosticLoss = diagnosticLoss
    }
}
