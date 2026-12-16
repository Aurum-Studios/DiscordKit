// File: Sources/DiscordBotDSL/GatewayInteractionDeadlinePolicy.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import Foundation

/// The first closed reason a trusted interaction could not enter deadline-aware execution.
/// The reason contains no command, token, user, shard or credential identity.
public enum GatewayInteractionDeadlineReason: String, Sendable, Equatable {
    /// An earlier same-shard projection has not completed public publication.
    case predecessorIncomplete
    /// Normal same-shard callback ownership is still active under serial scheduling.
    case serialShardOccupied
    /// The configured local normal callback task cap is full.
    case localHandlersFull
    /// The FIFO-aware shared normal handler authority has no immediate permit.
    case sharedHandlersFull
    /// The exact route has no remaining router handler credit.
    case routerFull
    /// Too many normal handlers still have an unconfirmed initial response.
    case initialHandlersFull
    /// Retained dispatcher count or bytes could not hold another refusal event.
    case retainedCapacity
    /// The original three-second pending window elapsed before business work could start.
    case expiredBeforeExecution
    /// The original client run or socket generation no longer authorizes this event.
    case invalidGeneration
    /// The input family has no safe generic busy response.
    case unsupportedRefusal
}

/// One terminal observation of a deadline-policy admission decision and its callback delivery.
/// A nil delivery means that no callback was attempted. A successful refusal retains its original
/// blocking reason; an uncertain callback never permits a replacement or normal route execution.
public struct GatewayInteractionDeadlineOutcome: Sendable, Equatable {
    /// First admission obstruction, never replaced by a later callback result.
    public let reason: GatewayInteractionDeadlineReason
    /// Joined callback disposition, or nil when no callback was attempted.
    public let delivery: GatewayInteractionOverloadOutcome?

    /// Stores one content-free admission and delivery result without starting observer work.
    /// - Parameters:
    ///   - reason: First terminal blocking reason.
    ///   - delivery: Joined initial callback result, or nil when no callback was attempted.
    public init(reason: GatewayInteractionDeadlineReason, delivery: GatewayInteractionOverloadOutcome?) {
        self.reason = reason
        self.delivery = delivery
    }
}

/// Explicit finite initial-response admission for trusted Gateway command dispatch.
/// This option selects split client intake; legacy queue and busy policies keep their behavior.
/// The optional observer must return promptly and be safe under concurrent shard callbacks.
public struct GatewayInteractionDeadlinePolicy: Sendable {
    /// Maximum unconfirmed normal handlers; the adapter checks the local task ceiling.
    public let maximumInitialHandlers: Int
    /// Optional prompt observer receiving only fixed categories and no submitted input.
    public let observer: (@Sendable (GatewayInteractionDeadlineOutcome) -> Void)?

    /// Validates the positive initial-handler ceiling without starting work or retaining input.
    /// The adapter also requires this ceiling to fit its configured local handler task limit.
    /// - Parameters:
    ///   - maximumInitialHandlers: Positive number of unconfirmed normal handlers.
    ///   - observer: Optional synchronous content-free terminal outcome callback.
    /// - Throws: Invalid-value validation for a nonpositive ceiling.
    public init(maximumInitialHandlers: Int,
                observer: (@Sendable (GatewayInteractionDeadlineOutcome) -> Void)? = nil) throws {
        guard maximumInitialHandlers > 0 else { throw DiscordError.validation(.invalidValue) }
        self.maximumInitialHandlers = maximumInitialHandlers
        self.observer = observer
    }
}

/// Run-local exact initial-handler claims; confirmed deferral releases only this credit.
internal actor GatewayInitialHandlerTickets {
    private let maximum: Int
    private var nextID: UInt64 = 0
    private var active: Set<UInt64> = []
    /// Confirmed responses whose bounded handler still owns route work.
    private var confirmedStillRunning: Set<UInt64> = []

    /// Retains a finite count without creating work or token-indexed history.
    /// - Parameter maximum: Validated positive initial-handler ceiling.
    init(maximum: Int) { self.maximum = maximum }

    /// Claims one initial slot immediately or reports bounded refusal.
    /// - Returns: Fresh opaque credit, or nil when full or the finite ordinal is exhausted.
    func reserve() -> UInt64? {
        guard active.count < maximum, nextID < UInt64.max else { return nil }
        nextID += 1
        active.insert(nextID)
        return nextID
    }

    /// Moves only a live initial credit to the bounded post-response handler set.
    /// Repeated confirmation cannot create a second owner or restore initial capacity.
    /// - Parameter id: Original run-local credit after responder confirmation.
    func confirm(_ id: UInt64) {
        guard active.remove(id) != nil else { return }
        confirmedStillRunning.insert(id)
    }

    /// Returns only a matching live credit or post-response handler; repeated completion is inert.
    /// - Parameter id: Original run-local credit.
    func release(_ id: UInt64) {
        active.remove(id)
        confirmedStillRunning.remove(id)
    }

    /// Reads aggregate active credits for deterministic joined cleanup checks.
    /// - Returns: Count of unconfirmed active handlers.
    func count() -> Int { active.count }

    /// Samples exact initial-credit and confirmed-but-running handler owners in one actor turn.
    /// - Returns: Current pre-response and post-response counts; neither includes completed handlers.
    func snapshot() -> (pre: Int, post: Int) { (active.count, confirmedStillRunning.count) }
}

/// One handler task remains live after its initial credit is released by confirmation.
internal final class GatewayInvocationLifetime: @unchecked Sendable {
    private let lock = NSLock()
    private var live = true

    /// Ends effect admission synchronously at the handler-return boundary, before any cleanup suspension.
    func finish() { lock.withLock { live = false } }

    /// Checks that no escaped context starts work after its bounded owner exited.
    /// - Returns: Whether the original task still owns application execution.
    func isLive() -> Bool { lock.withLock { live } }
}
