// File: Sources/DiscordHTTP/SchedulingPolicy.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Foundation

/// Scheduling precedence. FIFO ordering is preserved within each identity/route/class.
/// Both classes have equal weight across eligible partitions and share aggregate caps.
public enum SchedulingClass: Sendable, Hashable {
    case ordinary
    case control
}

/// Finite process-local HTTP admission budgets; these are resource limits, not Discord quotas.
public struct SchedulingPolicy: Sendable {
    public let maximumQueuedRequests: Int
    public let maximumQueuedRequestsPerIdentity: Int
    public let maximumQueuedBytes: Int
    public let maximumQueuedBytesPerIdentity: Int
    public let maximumConcurrentRequests: Int
    public let maximumConcurrentRequestsPerIdentity: Int
    /// Active slots exclusively for typed initial responses. Zero keeps one shared pool.
    public private(set) var reservedInitialRequests: Int = 0
    public let maximumMetadata: Int
    public let maximumQueueAge: Duration
    public let fairnessInterval: Duration
    public let reservationLifetime: Duration
    public let provisionalWindow: Duration
    public let initialGlobalRequestsPerSecond: Int
    public let invalidRequestThreshold: Int
    public let invalidRequestWindow: Duration

    /// Validates finite scheduling, metadata, uncertainty and initial discovery budgets.
    /// - Parameters:
    ///   - maximumQueuedRequests: Total queued requests, default 1,024; positive.
    ///   - maximumQueuedRequestsPerIdentity: Queued requests per opaque identity, default 128; positive.
    ///   - maximumQueuedBytes: Accounted total request bytes, default 16 MiB; nonnegative.
    ///   - maximumQueuedBytesPerIdentity: Accounted bytes per identity, default 4 MiB; nonnegative.
    ///   - maximumConcurrentRequests: Total in-flight reservations, default 64; positive.
    ///   - maximumConcurrentRequestsPerIdentity: In-flight reservations per identity, default 8; positive.
    ///   - maximumMetadata: Total retained rate keys and aliases, default 4,096; positive.
    ///   - maximumQueueAge: Maximum queue residence, default 30 seconds; positive.
    ///   - fairnessInterval: Minimum authority retry delay and shared-store capacity
    ///     fallback, default 10 ms; positive. Local ownership handoff uses notifications.
    ///   - reservationLifetime: Maximum admission ownership, default 60 seconds; positive.
    ///   - provisionalWindow: Conservative unknown-route window, default one second; positive.
    ///   - initialGlobalRequestsPerSecond: Configurable initial credential-wide requests/second, default 50.
    ///     Learned global retry delays override this startup allowance. Interaction callbacks can opt out.
    ///   - invalidRequestThreshold: Egress invalid-response trip threshold, default 9,000; positive.
    ///   - invalidRequestWindow: Egress invalid-response counting window, default ten minutes; positive.
    /// - Precondition: Counts and durations satisfy the ranges described above.
    public init(
        maximumQueuedRequests: Int = 1_024,
        maximumQueuedRequestsPerIdentity: Int = 128,
        maximumQueuedBytes: Int = 16 * 1_024 * 1_024,
        maximumQueuedBytesPerIdentity: Int = 4 * 1_024 * 1_024,
        maximumConcurrentRequests: Int = 64,
        maximumConcurrentRequestsPerIdentity: Int = 8,
        maximumMetadata: Int = 4_096,
        maximumQueueAge: Duration = .seconds(30),
        fairnessInterval: Duration = .milliseconds(10),
        reservationLifetime: Duration = .seconds(60),
        provisionalWindow: Duration = .seconds(1),
        initialGlobalRequestsPerSecond: Int = 50,
        invalidRequestThreshold: Int = 9_000,
        invalidRequestWindow: Duration = .seconds(600)
    ) {
        precondition(maximumQueuedRequests > 0 && maximumQueuedRequestsPerIdentity > 0)
        precondition(maximumQueuedBytes >= 0 && maximumQueuedBytesPerIdentity >= 0)
        precondition(maximumConcurrentRequests > 0 && maximumConcurrentRequestsPerIdentity > 0)
        precondition(maximumMetadata > 0 && initialGlobalRequestsPerSecond > 0 && invalidRequestThreshold > 0)
        precondition(maximumQueueAge > .zero && fairnessInterval > .zero && reservationLifetime > .zero)
        precondition(provisionalWindow > .zero && invalidRequestWindow > .zero)
        self.maximumQueuedRequests = maximumQueuedRequests
        self.maximumQueuedRequestsPerIdentity = maximumQueuedRequestsPerIdentity
        self.maximumQueuedBytes = maximumQueuedBytes
        self.maximumQueuedBytesPerIdentity = maximumQueuedBytesPerIdentity
        self.maximumConcurrentRequests = maximumConcurrentRequests
        self.maximumConcurrentRequestsPerIdentity = maximumConcurrentRequestsPerIdentity
        self.maximumMetadata = maximumMetadata
        self.maximumQueueAge = maximumQueueAge
        self.fairnessInterval = fairnessInterval
        self.reservationLifetime = reservationLifetime
        self.provisionalWindow = provisionalWindow
        self.initialGlobalRequestsPerSecond = initialGlobalRequestsPerSecond
        self.invalidRequestThreshold = invalidRequestThreshold
        self.invalidRequestWindow = invalidRequestWindow
    }

    /// Partitions one shared store's wire budget. Use separate bounded coordinators and transports
    /// when initial responses need independent queue and physical connection capacity as well.
    /// - Parameters:
    ///   - reservedInitialRequests: Zero for shared admission, or a positive count strictly below
    ///     maximumConcurrentRequests. Both shares keep the same per-identity and rate restrictions.
    ///   - maximumConcurrentRequests: Total wire slots across both shares.
    ///   - maximumConcurrentRequestsPerIdentity: Combined active ceiling per credential.
    ///   - maximumQueuedRequests: Waiting count and separate held-operation count.
    ///   - maximumQueuedRequestsPerIdentity: Corresponding per-identity limits.
    ///   - maximumQueuedBytes: Waiting and separately held payload limits.
    ///   - maximumQueuedBytesPerIdentity: Per-identity ceilings for both byte pools.
    ///   - maximumMetadata: Shared metadata and completion credit ceiling.
    ///   - maximumQueueAge: Maximum residence at admission.
    ///   - fairnessInterval: Minimum retry spacing for the shared authority.
    ///   - reservationLifetime: New-send permission lifetime.
    ///   - provisionalWindow: Conservative interval for unknown routes.
    ///   - initialGlobalRequestsPerSecond: Starting global requests per second.
    ///   - invalidRequestThreshold: Egress pressure limit.
    ///   - invalidRequestWindow: Required quiet period after invalid traffic.
    /// - Throws: Invalid request if any bound or share would be unusable.
    public init(
        maximumQueuedRequests: Int = 1_024,
        maximumQueuedRequestsPerIdentity: Int = 128,
        maximumQueuedBytes: Int = 16 * 1_024 * 1_024,
        maximumQueuedBytesPerIdentity: Int = 4 * 1_024 * 1_024,
        maximumConcurrentRequests: Int = 64,
        maximumConcurrentRequestsPerIdentity: Int = 8,
        maximumMetadata: Int = 4_096,
        maximumQueueAge: Duration = .seconds(30),
        fairnessInterval: Duration = .milliseconds(10),
        reservationLifetime: Duration = .seconds(60),
        provisionalWindow: Duration = .seconds(1),
        initialGlobalRequestsPerSecond: Int = 50,
        invalidRequestThreshold: Int = 9_000,
        invalidRequestWindow: Duration = .seconds(600),
        reservedInitialRequests: Int
    ) throws {
        guard reservedInitialRequests >= 0, reservedInitialRequests < maximumConcurrentRequests,
              maximumQueuedRequests > 0, maximumQueuedRequestsPerIdentity > 0,
              maximumQueuedBytes >= 0, maximumQueuedBytesPerIdentity >= 0,
              maximumConcurrentRequestsPerIdentity > 0, maximumMetadata > 0,
              initialGlobalRequestsPerSecond > 0, invalidRequestThreshold > 0,
              maximumQueueAge > .zero, fairnessInterval > .zero, reservationLifetime > .zero,
              provisionalWindow > .zero, invalidRequestWindow > .zero else { throw RateLimitFailure.invalidRequest }
        self.init(
            maximumQueuedRequests: maximumQueuedRequests,
            maximumQueuedRequestsPerIdentity: maximumQueuedRequestsPerIdentity,
            maximumQueuedBytes: maximumQueuedBytes,
            maximumQueuedBytesPerIdentity: maximumQueuedBytesPerIdentity,
            maximumConcurrentRequests: maximumConcurrentRequests,
            maximumConcurrentRequestsPerIdentity: maximumConcurrentRequestsPerIdentity,
            maximumMetadata: maximumMetadata,
            maximumQueueAge: maximumQueueAge,
            fairnessInterval: fairnessInterval,
            reservationLifetime: reservationLifetime,
            provisionalWindow: provisionalWindow,
            initialGlobalRequestsPerSecond: initialGlobalRequestsPerSecond,
            invalidRequestThreshold: invalidRequestThreshold,
            invalidRequestWindow: invalidRequestWindow
        )
        self.reservedInitialRequests = reservedInitialRequests
    }
}

/// Fail-closed admission failures; none authorize bypassing a shared coordinator.
public enum RateLimitFailure: Error, Sendable, Equatable {
    case queueFull
    case metadataFull
    case deadlineExceeded
    case closed
    case invalidRequest
    case reservationExpired
    case unknownReservation
    case coordinatorUnavailable
}

/// Bounded, credential-free counters suitable for tests and aggregate diagnostics.
public struct SchedulingSnapshot: Sendable, Equatable {
    /// Coordinator-clock offset since its first sample, nil for an unclocked store or regression.
    public internal(set) var observedAt: Duration? = nil
    /// Saturating coordinator-local sample order, nil for a store without that owner.
    public internal(set) var sampleSequence: UInt64? = nil
    public let queuedCount: Int
    public let queuedBytes: Int
    public let activeCount: Int
    /// Committed records and aliases. Add reservedMetadataCount to measure capacity in use.
    public let metadataCount: Int
    /// Additional slots promised to live owners, excluding duplicate claims and materialized rows.
    public internal(set) var reservedMetadataCount = 0
    public let orderedOperationsCount: Int
    /// Bytes charged to held FIFO operations, excluding queued payloads and nested ticket metadata.
    public internal(set) var orderedBytes = 0
    /// Rate waiters currently suspended until a future authority retry or earlier queue deadline.
    public internal(set) var parkedAttemptCount = 0
    /// Largest current partition charge, including credits promised to live owners; nil for stores
    /// that do not expose their partition layout. This is a sample, not a lifetime high-water mark.
    public internal(set) var maximumPartitionOccupancy: Int? = nil
    /// Materialized budget rows with a confirmed quota observation; nil for opaque stores.
    public internal(set) var learnedRows: Int? = nil
    /// Materialized budget and alias row candidates currently eligible for pressure retirement.
    /// This is not net free capacity: retiring an alias can replace it with a retained hint.
    /// Hints themselves are excluded because losing one changes rediscovery behavior.
    public internal(set) var reclaimableRows: Int? = nil
    /// Materialized rows named by an outstanding claim, counted once per unique key.
    public internal(set) var pinnedRows: Int? = nil
    /// Whether the latest response passed to `complete` supplied a rate header, without values.
    /// Nil means no response has reached completion admission on this coordinator.
    public internal(set) var rateHeadersPresent: Bool? = nil
    /// Age of the oldest locally active grant in the coordinator's injected clock domain.
    public internal(set) var oldestGrantAge: Duration? = nil
    /// Local invalid-request, expired-before-queue and bounded-queue refusals, saturated.
    public internal(set) var preflightDenials: UInt64 = 0
    /// Whether this coordinator has lost rate authority and refuses new admissions.
    /// A normal explicit close is reported separately by `closed`.
    public internal(set) var authorityUnavailable = false
    /// Whether the caller explicitly closed this coordinator to new work.
    public internal(set) var closed = false

    /// Captures current aggregate resource ownership without identity labels.
    /// - Parameters:
    ///   - queuedCount: Nonnegative waiters currently retained.
    ///   - queuedBytes: Nonnegative accounted request bytes in that queue.
    ///   - activeCount: Nonnegative active reservations.
    ///   - metadataCount: Nonnegative retained rate keys and aliases.
    ///   - orderedOperationsCount: Locally held whole-operation ordering leases, default zero.
    public init(queuedCount: Int, queuedBytes: Int, activeCount: Int, metadataCount: Int, orderedOperationsCount: Int = 0) {
        self.init(queuedCount: queuedCount, queuedBytes: queuedBytes, activeCount: activeCount,
                  metadataCount: metadataCount, reservedMetadataCount: 0, orderedOperationsCount: orderedOperationsCount)
    }

    /// Captures committed and reserved occupancy for an injected rate-limit authority.
    /// - Parameters:
    ///   - queuedCount: Number of retained waiters.
    ///   - queuedBytes: Bytes charged to those waiters.
    ///   - activeCount: Number of live reservations.
    ///   - metadataCount: Committed metadata rows.
    ///   - reservedMetadataCount: Additional capacity held by live reservations, excluding rows already committed.
    ///   - orderedOperationsCount: Number of held whole-operation ordering leases, default zero.
    public init(queuedCount: Int, queuedBytes: Int, activeCount: Int, metadataCount: Int,
                reservedMetadataCount: Int, orderedOperationsCount: Int = 0) {
        self.reservedMetadataCount = reservedMetadataCount
        self.queuedCount = queuedCount
        self.queuedBytes = queuedBytes
        self.activeCount = activeCount
        self.metadataCount = metadataCount
        self.orderedOperationsCount = orderedOperationsCount
    }
}
