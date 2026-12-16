// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/BareAcquire.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordHTTP

/// Stores the original untyped coordinator method reference used by external clients.
/// The new overload requires the chosen callable shape to be explicit.
public func captureAcquire(_ rates: RateLimitCoordinator<ContinuousClock>) {
    let reference = rates.acquire
    _ = reference
}
