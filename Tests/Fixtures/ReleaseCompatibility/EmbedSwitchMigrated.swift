// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/EmbedSwitchMigrated.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import DiscordModels

/// Treats audio previews as media while preserving the previous classifications.
func containsMedia(_ kind: MessageEmbedType) -> Bool {
    switch kind {
    case .rich, .article, .link, .poll_result, .components: false
    case .image, .video, .gifv, .audio: true
    }
}
