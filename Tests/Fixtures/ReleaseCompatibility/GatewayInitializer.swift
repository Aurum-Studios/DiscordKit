// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/GatewayInitializer.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordBotDSL
import DiscordClient
import DiscordCommandDSL
import DiscordCore
import DiscordGateway
import DiscordHTTP
import DiscordInteractions
import DiscordLogging
import DiscordModels
import DiscordTransport

/// Exercises the shipped serialized-dispatch call without the opt-in concurrency label.
/// Returns an inert adapter or propagates catalog and configuration errors.
public func makeAdapter<C: Clock>(
    _ applicationID: ApplicationID, _ commands: CompiledCommands, _ services: BotServiceAdapter<C>,
    _ clock: C, _ admission: InteractionAcknowledgementAdmission
) throws -> GatewayInteractionAdapter<C> where C.Duration == Duration {
    try GatewayInteractionAdapter(applicationID: applicationID, commands: commands, services: services,
        clock: clock, admission: admission)
}

/// Exercises the shipped explicit dispatcher-concurrency overload independently.
/// Returns an inert adapter; the caller still owns its services and admission authority.
public func makeExplicitAdapter<C: Clock>(
    _ applicationID: ApplicationID, _ commands: CompiledCommands, _ services: BotServiceAdapter<C>,
    _ clock: C, _ admission: InteractionAcknowledgementAdmission
) throws -> GatewayInteractionAdapter<C> where C.Duration == Duration {
    try GatewayInteractionAdapter(applicationID: applicationID, commands: commands, services: services,
        clock: clock, admission: admission, serializesPerShard: true)
}

/// Compiles the shipped four-argument service composition without new observation readers.
/// Returns inert token factories; no client is created until an interaction executes.
public func makeServices<C: Clock>(
    _ services: ServiceContext<C>, _ clock: C,
    initialClient: @escaping @Sendable (Interaction) -> RESTClient<C>,
    continuationServices: @escaping @Sendable (Interaction) -> ServiceContext<C>
) -> BotServiceAdapter<C> where C.Duration == Duration {
    BotServiceAdapter(services: services, clock: clock,
        initialClient: initialClient, continuationServices: continuationServices)
}

/// Compiles the shipped six-argument runtime initializer with the original client and catalogs.
/// Returns an inert single-use runtime or its configuration error; no run starts here.
public func makeRuntime<C: Clock, Leases: ShardLeaseStore>(
    _ client: DiscordClient<C, Leases>, events: CompiledEvents,
    configuration: GatewayEventHandlerConfiguration,
    authority: GatewayHandlerAuthority?, interactions: GatewayInteractionAdapter<C>?,
    failureObserver: BotFailureObserver?
) throws -> BotRuntime where C.Duration == Duration, Leases.LeaseClock == C {
    try BotRuntime(client: client, events: events, handlerConfiguration: configuration,
        handlerAuthority: authority, interactions: interactions, failureObserver: failureObserver)
}

/// Compiles both shipped dispatcher initializer labels before the admission-observer addition.
/// Returns two inert dispatchers; neither subscribes to a Gateway event source.
public func makeDispatchers(
    configuration: GatewayEventHandlerConfiguration, authority: GatewayHandlerAuthority?,
    timing: OperationTiming?, intervals: DiscordIntervalTiming?
) -> (GatewayEventHandlerDispatcher, GatewayEventHandlerDispatcher) {
    let serialized = GatewayEventHandlerDispatcher(configuration: configuration, authority: authority,
        timing: timing, intervals: intervals)
    let concurrent = GatewayEventHandlerDispatcher(configuration: configuration, authority: authority,
        serializesPerShard: false, timing: timing, intervals: intervals)
    return (serialized, concurrent)
}
