// File: Sources/DiscordBotDSL/BotProgressLedger.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Foundation

/// A copied constant-cardinality view of synchronous progress state.
internal struct BotProgressLedgerSnapshot: Sendable {
    /// Saturating transition sequence for this adapter run.
    let eventSequence: UInt64
    /// Trusted receipts and accepted private copies.
    let interactionReceipts: UInt64
    let privateOffers: UInt64
    /// Deepest and per-stage successful boundaries.
    let lastSuccessfulTransition: BotProgressStage?
    let stageSuccesses: [BotProgressStage: UInt64]
    let lastStageSuccessAt: [BotProgressStage: Duration]
    /// Latest and first failed boundary, without arbitrary error values.
    let lastFailureStage: BotProgressStage?
    let lastFailure: BotProgressFailure?
    let firstMissingStage: BotProgressStage?
    let firstMissingReason: BotProgressFailure?
    /// Current effect ownership and fixed-family terminal outcomes.
    let oldestActiveAge: Duration?
    /// Total live effects, including any whose age could not be retained.
    let activeEffects: UInt64
    let effects: [BotEffectKind: BotEffectCounts]
    /// Active-observation records that exceeded the fixed diagnostic cap.
    let internalObservationLoss: UInt64
    /// Refusal and unserved decisions, separate from confirmed effect outcomes.
    let refusalActive: Int
    let refused: UInt64
    let dropped: UInt64
    let expiredBeforeEntry: UInt64
}

/// Run-local synchronous aggregate shared by the actor and its already admitted callbacks.
/// The lock covers only numeric state, never a clock read, callback, async work or file I/O.
/// Active effect starts occupy at most `maximumActive` entries and are removed at terminal
/// outcome; completed commands and input identifiers are never retained.
package final class BotProgressLedger: @unchecked Sendable {
    private struct State {
        var eventSequence: UInt64 = 0
        var receipts: UInt64 = 0
        var offers: UInt64 = 0
        var deepest: BotProgressStage?
        var successes: [BotProgressStage: UInt64] = [:]
        var lastSuccessAt: [BotProgressStage: Duration] = [:]
        var lastFailureStage: BotProgressStage?
        var lastFailure: BotProgressFailure?
        var firstMissingStage: BotProgressStage?
        var firstMissingReason: BotProgressFailure?
        var effects: [BotEffectKind: BotEffectCounts] = [:]
        var active: [UInt64: Duration] = [:]
        var untrackedActive: UInt64 = 0
        var nextEffectID: UInt64 = 0
        var loss: UInt64 = 0
        var refusalActive = 0
        var refused: UInt64 = 0
        var dropped: UInt64 = 0
        var expiredBeforeEntry: UInt64 = 0
    }

    private let lock = NSLock()
    private let maximumActive: Int
    private var state = State()

    /// Chooses a fixed maximum of simultaneously timed effects; overflow loses only age detail.
    /// - Parameter maximumActive: Positive cap on live start records, default 1,024.
    init(maximumActive: Int = 1_024) {
        precondition(maximumActive > 0)
        self.maximumActive = maximumActive
    }

    /// Records a proven trusted receipt, including a later failed private offer.
    /// - Parameter at: Adapter-clock offset captured before the next actor suspension.
    func receipt(at: Duration) {
        lock.withLock {
            Self.increment(&state.receipts)
            Self.success(.interactionReceipt, at: at, state: &state)
        }
    }

    /// Records exactly one accepted private copy, independent of later publication.
    /// - Parameter at: Adapter-clock offset at accepted publication.
    func privateOffer(at: Duration) {
        lock.withLock {
            Self.increment(&state.offers)
            Self.success(.privateOffer, at: at, state: &state)
        }
    }

    /// Records a real completed stage without keeping a command or payload.
    /// - Parameters:
    ///   - stage: Fixed successful boundary.
    ///   - at: Adapter-clock offset after that boundary.
    func succeeded(_ stage: BotProgressStage, at: Duration) {
        lock.withLock { Self.success(stage, at: at, state: &state) }
    }

    /// Preserves both latest and first missing stages through later cancellation/cleanup.
    /// - Parameters:
    ///   - stage: Exact incomplete boundary.
    ///   - reason: Closed reason determined there, never from arbitrary error text.
    func failed(_ stage: BotProgressStage, reason: BotProgressFailure) {
        lock.withLock {
            Self.increment(&state.eventSequence)
            state.lastFailureStage = stage
            state.lastFailure = reason
            if state.firstMissingStage == nil {
                state.firstMissingStage = stage
                state.firstMissingReason = reason
            }
        }
    }

    /// Claims one bounded refusal child before it can attempt a callback.
    func beginRefusal() {
        lock.withLock {
            Self.increment(&state.refused)
            if state.refusalActive < Int.max { state.refusalActive += 1 }
        }
    }

    /// Releases one previously claimed refusal only after its callback has joined.
    func endRefusal() {
        lock.withLock { if state.refusalActive > 0 { state.refusalActive -= 1 } }
    }

    /// Counts a dropped/unserved invocation without implying a remote response.
    /// - Parameter expired: True only when the original receipt window elapsed before entry.
    func drop(expired: Bool) {
        lock.withLock {
            Self.increment(&state.dropped)
            if expired { Self.increment(&state.expiredBeforeEntry) }
        }
    }

    /// Begins one logical effect and keeps only a bounded live start for oldest-work age.
    /// - Parameters:
    ///   - kind: Initial callback, original edit or follow-up.
    ///   - at: Adapter-clock offset before the effect enters its owner.
    /// - Returns: Live numeric handle to remove at terminal outcome, or nil when age slots are full.
    func beginEffect(_ kind: BotEffectKind, at: Duration) -> UInt64? {
        lock.withLock {
            var counts = state.effects[kind] ?? BotEffectCounts()
            Self.increment(&counts.attempted)
            state.effects[kind] = counts
            guard state.active.count < maximumActive, state.nextEffectID < UInt64.max else {
                Self.increment(&state.loss)
                Self.increment(&state.untrackedActive)
                return nil
            }
            state.nextEffectID += 1
            let id = state.nextEffectID
            state.active[id] = at
            return id
        }
    }

    /// Adds physically observed submissions after the first for one logical effect.
    /// - Parameters:
    ///   - kind: Family whose transport supplied exact attempt evidence.
    ///   - additional: Number of further physical handoffs.
    func recordRetries(_ kind: BotEffectKind, additional: UInt64) {
        lock.withLock {
            var counts = state.effects[kind] ?? BotEffectCounts()
            let (sum, overflow) = (counts.retries ?? 0).addingReportingOverflow(additional)
            counts.retries = overflow ? UInt64.max : sum
            state.effects[kind] = counts
        }
    }

    /// Ends one logical effect exactly once at its already joined HTTP result.
    /// - Parameters:
    ///   - kind: Family originally charged by `beginEffect`.
    ///   - id: Optional age handle; nil means that age detail was lost at capacity.
    ///   - outcome: Definite or conservative terminal certainty.
    ///   - at: Adapter-clock offset of the terminal result.
    func endEffect(_ kind: BotEffectKind, id: UInt64?, outcome: BotEffectOutcome, at: Duration,
                   reason: BotProgressFailure? = nil) {
        lock.withLock {
            if let id { state.active.removeValue(forKey: id) }
            else if state.untrackedActive > 0 { state.untrackedActive -= 1 }
            var counts = state.effects[kind] ?? BotEffectCounts()
            switch outcome {
            case .confirmed: Self.increment(&counts.confirmed)
            case .definiteRejection: Self.increment(&counts.definiteRejections)
            case .definitelyUnsent: Self.increment(&counts.definitelyUnsent)
            case .expired: Self.increment(&counts.expired)
            case .uncertain: Self.increment(&counts.uncertain)
            }
            state.effects[kind] = counts
            if outcome == .confirmed {
                Self.success(kind == .initial ? .initialResponse : .continuation, at: at, state: &state)
            } else {
                Self.increment(&state.eventSequence)
                let stage: BotProgressStage = kind == .initial ? .initialResponse : .continuation
                let fallback: BotProgressFailure = switch outcome {
                case .definiteRejection: .definiteRejection
                case .definitelyUnsent: .definitelyUnsent
                case .expired: .expiredEffect
                case .uncertain: .uncertainEffect
                case .confirmed: .ownerFailure
                }
                state.lastFailureStage = stage
                state.lastFailure = reason ?? fallback
                if state.firstMissingStage == nil {
                    state.firstMissingStage = stage
                    state.firstMissingReason = reason ?? fallback
                }
            }
        }
    }

    /// Copies fixed aggregate evidence and computes nonnegative oldest-active age at one clock offset.
    /// - Parameter at: Adapter-clock sample offset, captured before external actor reads.
    /// - Returns: Bounded value snapshot, independent of subsequent transitions.
    func snapshot(at: Duration) -> BotProgressLedgerSnapshot {
        lock.withLock {
            let oldest = state.untrackedActive == 0 ? state.active.values.min().map {
                max(Duration.zero, at - $0)
            } : nil
            let (activeSum, overflow) = UInt64(state.active.count).addingReportingOverflow(state.untrackedActive)
            let activeEffects = overflow ? UInt64.max : activeSum
            return BotProgressLedgerSnapshot(eventSequence: state.eventSequence,
                interactionReceipts: state.receipts, privateOffers: state.offers,
                lastSuccessfulTransition: state.deepest, stageSuccesses: state.successes,
                lastStageSuccessAt: state.lastSuccessAt, lastFailureStage: state.lastFailureStage,
                lastFailure: state.lastFailure, firstMissingStage: state.firstMissingStage,
                firstMissingReason: state.firstMissingReason, oldestActiveAge: oldest,
                activeEffects: activeEffects,
                effects: state.effects, internalObservationLoss: state.loss,
                refusalActive: state.refusalActive, refused: state.refused,
                dropped: state.dropped, expiredBeforeEntry: state.expiredBeforeEntry)
        }
    }

    /// Applies one successful fixed stage while the numeric-state lock is held.
    /// - Parameters:
    ///   - stage: Exact completed boundary.
    ///   - at: Nonnegative monotonic adapter offset.
    ///   - state: Locked run-local aggregate.
    private static func success(_ stage: BotProgressStage, at: Duration, state: inout State) {
        increment(&state.eventSequence)
        var count = state.successes[stage] ?? 0
        increment(&count)
        state.successes[stage] = count
        state.lastSuccessAt[stage] = at
        if state.deepest.map({ stage.rank > $0.rank }) ?? true { state.deepest = stage }
    }

    /// Saturates a counter before UInt64 overflow rather than wrapping to zero.
    /// - Parameter value: Locked numeric count to increment.
    private static func increment(_ value: inout UInt64) {
        if value < UInt64.max { value += 1 }
    }
}
