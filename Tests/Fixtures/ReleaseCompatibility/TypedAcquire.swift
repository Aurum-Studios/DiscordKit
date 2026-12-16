// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/TypedAcquire.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordHTTP

/// Selects the original coordinator method after an overload is introduced.
/// Returns the retained async callable without beginning admission.
public func captureTypedAcquire(
    _ rates: RateLimitCoordinator<ContinuousClock>
) -> (RateLimitRequest, ContinuousClock.Instant?) async throws -> RateLimitReservation<ContinuousClock.Instant> {
    let reference: (RateLimitRequest, ContinuousClock.Instant?) async throws
        -> RateLimitReservation<ContinuousClock.Instant> = rates.acquire
    return reference
}
