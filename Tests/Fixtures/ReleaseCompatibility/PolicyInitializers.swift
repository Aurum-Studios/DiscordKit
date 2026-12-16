// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/PolicyInitializers.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordHTTP

/// Compiles the shipped policy, store and coordinator initializer labels for an external client.
/// Returns fresh local owners without starting work or acquiring a rate reservation.
public func makePolicyOwners(
    clock: ContinuousClock
) -> (SchedulingPolicy, InProcessRateLimitStore<ContinuousClock.Instant>,
      RateLimitCoordinator<ContinuousClock>) {
    let policy = SchedulingPolicy(maximumQueuedRequests: 4, maximumConcurrentRequests: 2,
                                  maximumMetadata: 8, fairnessInterval: .milliseconds(10))
    let store = InProcessRateLimitStore<ContinuousClock.Instant>(policy: policy)
    let coordinator = RateLimitCoordinator(clock: clock, store: store, policy: policy)
    return (policy, store, coordinator)
}
