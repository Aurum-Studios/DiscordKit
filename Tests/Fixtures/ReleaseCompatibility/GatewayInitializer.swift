// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/GatewayInitializer.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordBotDSL
import DiscordCommandDSL
import DiscordCore
import DiscordInteractions

/// Exercises the shipped serialized-dispatch call with the caller's services, clock and admission.
/// Returns the configured adapter or propagates catalog and configuration errors without starting it.
public func makeAdapter<C: Clock>(
    _ applicationID: ApplicationID, _ commands: CompiledCommands, _ services: BotServiceAdapter<C>,
    _ clock: C, _ admission: InteractionAcknowledgementAdmission
) throws -> GatewayInteractionAdapter<C> where C.Duration == Duration {
    try GatewayInteractionAdapter(applicationID: applicationID, commands: commands, services: services,
        clock: clock, admission: admission, serializesPerShard: true)
}
