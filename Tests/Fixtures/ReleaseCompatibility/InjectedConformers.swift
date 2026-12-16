// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/InjectedConformers.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordHTTP
import DiscordTransport

/// External store with only the shipped requirements. It grants no requests.
public actor InjectedRateStore: RateLimitStore {
    public typealias Instant = ContinuousClock.Instant

    /// Refuses admission without retaining a reservation.
    /// - Parameters:
    ///   - request: Caller rate scope, ignored by this compile fixture.
    ///   - now: Current monotonic instant returned as its retry hint.
    /// - Returns: A retry hint at the supplied instant.
    public func reserve(_ request: RateLimitRequest, now: Instant) async throws
        -> RateLimitAdmission<Instant> {
        .retry(at: now)
    }

    /// Accepts completion only as a compile-time witness; the fixture creates no grant.
    /// - Parameters:
    ///   - reservation: Caller token, unused.
    ///   - status: HTTP status, unused.
    ///   - headers: Wire headers, unused.
    ///   - retryAfter: Optional body delay, unused.
    ///   - global: Body global flag, unused.
    ///   - now: Observation instant, unused.
    public func complete(_ reservation: RateLimitReservation<Instant>, status: Int,
                         headers: [HTTPHeader], retryAfter: Duration?, global: Bool,
                         now: Instant) async throws {}

    /// Accepts a release only as a compile-time witness.
    /// - Parameters:
    ///   - reservation: Caller token, unused.
    ///   - outcome: Submission certainty, unused.
    ///   - now: Observation instant, unused.
    public func release(_ reservation: RateLimitReservation<Instant>,
                        outcome: RateLimitReleaseOutcome, now: Instant) async throws {}

    /// Reports an empty authority without owning any rate metadata.
    /// - Returns: Zero queued, active and metadata counts.
    public func snapshot() async -> SchedulingSnapshot {
        .init(queuedCount: 0, queuedBytes: 0, activeCount: 0, metadataCount: 0)
    }
}

/// External transport implementing only the shipped exchange call shape.
public actor InjectedTransport: HTTPTransport {
    /// Returns a local empty success without submitting the request.
    /// - Parameters:
    ///   - request: Unsent request, used only to check the protocol witness.
    ///   - context: Caller deadline, used only to check the protocol witness.
    /// - Returns: A synthetic empty 204 response.
    public func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>)
        async throws -> HTTPResponse where C.Duration == Duration {
        HTTPResponse(status: 204)
    }
}
