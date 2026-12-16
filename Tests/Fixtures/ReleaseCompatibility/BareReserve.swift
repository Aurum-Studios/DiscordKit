// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/BareReserve.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordHTTP

/// Stores the original untyped rate-store method reference used by external clients.
/// The new overload makes this source form ambiguous while direct calls still work.
public func captureReserve(_ store: InProcessRateLimitStore<ContinuousClock.Instant>) {
    let reference = store.reserve
    _ = reference
}
