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
    /// Every row that a supported response may need, including exempt global rejections.
    let keys: Set<RateLimitKey>
    /// Scopes that can delay this request before the wire; response-only pins cannot remove exemptions.
    let admissionKeys: Set<RateLimitKey>
}

/// One irreversible flag per partition, never one per retired route. The partition revokes
/// the flag when its hints cease to be reliable. A grant that excluded a sibling using a hint
/// checks the flag synchronously at publication without suspending between the two actors.
final class RateLimitHintValidity: @unchecked Sendable {
    /// Protects only the monotonic validity bit across the partition and ownership actors.
    private let lock = NSLock()
    private var valid = true

    /// Withdraws trust before the partition discards hints. Repeated withdrawal is harmless.
    func invalidate() { lock.withLock { valid = false } }

    /// Reads the partition's decision at the admission linearization point.
    var isValid: Bool { lock.withLock { valid } }
}

/// The scope of a pending observation. Cross-credential claims conflict only for actual
/// shared-resource, invalid-request or outbound-IP changes, never for a private success.
struct RateLimitImpact: Sendable {
    let request: RateLimitRequest
    let shared: Bool
    let global: Bool
    let invalid: Bool
    /// A pending hash observation can withdraw a template used by another major of this identity.
    let mayChangeHints: Bool

    /// Returns whether this observation can restrict the given acquiring request.
    func affects(_ other: RateLimitRequest) -> Bool {
        let sameIP = request.egress != nil && request.egress == other.egress
        let sameMajor = request.majorResource == other.majorResource
        if shared && sameMajor && !request.majorResource.isEmpty { return true }
        if invalid && sameIP { return true }
        // An exempt reporter can still carry an explicit global rejection for normal siblings.
        if global && other.usesGlobalLimit &&
            request.usesEgressGlobalLimit == other.usesEgressGlobalLimit {
            if request.usesEgressGlobalLimit ? sameIP : request.identity == other.identity { return true }
        }
        // Routes can join a previously unknown bucket within this credential and major.
        return request.identity == other.identity && sameMajor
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
