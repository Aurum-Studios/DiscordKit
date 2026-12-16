// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/TypedReserve.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordHTTP

/// Selects the original store method after an overload is introduced.
/// Returns the retained async callable without beginning admission.
public func captureTypedReserve(
    _ store: InProcessRateLimitStore<ContinuousClock.Instant>
) -> (RateLimitRequest, ContinuousClock.Instant) async throws -> RateLimitAdmission<ContinuousClock.Instant> {
    let reference: (RateLimitRequest, ContinuousClock.Instant) async throws
        -> RateLimitAdmission<ContinuousClock.Instant> = store.reserve
    return reference
}
