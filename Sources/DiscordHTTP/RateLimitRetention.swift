// copyright:begin
// File: Sources/DiscordHTTP/RateLimitRetention.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import Foundation

/// A bounded key; secrets are excluded by the public admission contract.
enum RateLimitKey: Hashable, Sendable {
    case route(RateLimitIdentity, String, String)
    case bucket(RateLimitIdentity, String, String)
    case global(RateLimitIdentity)
    case shared(String)
    case egress(UUID)
    case egressGlobal(UUID)
}

/// A distinct lifecycle edge for instrumented authority implementations. No scopes cross the hook.
enum RateLimitStage: Sendable {
    case acquiring, prepared, egressDebited, routeDebited, observing
}

/// Charges a single partition once for the union of all scopes required by one attempt.
struct RateLimitClaimRequest: Sendable {
    let id: UUID
    let partition: Int
    let keys: Set<RateLimitKey>
    /// Invalidation is irreversible during acquisition. Each new owner starts with its own version.
    let version: UUID

    /// A cold route can turn into both a bucket and an alias. All other rows cost one.
    var maximumGrowth: Int {
        keys.reduce(0) { count, key in
            if case .route = key { return count + 2 }
            return count + 1
        }
    }
}

/// One partition's response capacity, pinned until the last observation is applied or admission aborts.
struct RateLimitClaim<Instant: InstantProtocol>: Sendable {
    let pinned: Set<RateLimitKey>
    let incrementalCredits: Int
    let observedVersion: UUID
    let blockedUntil: Instant?
}

extension RateLimitRequest {
    /// Conservative overlap for completion fencing, including aliases and cross-credential restrictions.
    /// - Parameter other: Scope entering finalization while this request is still acquiring.
    /// - Returns: Whether the response could change any of this request's admission decisions.
    func overlaps(_ other: Self) -> Bool {
        identity == other.identity || (!majorResource.isEmpty && majorResource == other.majorResource)
            || (egress != nil && egress == other.egress)
    }
}

/// Groups a credential's routes by major while leaving independent restrictions separately reclaimable.
enum RateLimitGroup: Hashable {
    case routes(RateLimitIdentity, String)
    case independent(RateLimitKey)
}

/// An opaque, credential-local method and route template, without major-specific allowance.
struct RateLimitTemplate: Hashable {
    let identity: RateLimitIdentity
    let route: String
}

extension RateLimitKey {
    /// Aliases, unresolved routes and learned buckets for one major must retire together.
    var group: RateLimitGroup {
        switch self {
        case let .route(identity, _, major), let .bucket(identity, _, major): .routes(identity, major)
        default: .independent(self)
        }
    }
}
