// copyright:begin
// File: Tests/Fixtures/ReleaseCompatibility/EmbedSwitch.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

// Exhaustive Swift 6 consumer of the public enum cases present in v1.1.69.
import DiscordModels

/// Classifies all embed kinds exported by the pinned consumer revision.
func containsMedia(_ kind: MessageEmbedType) -> Bool {
    switch kind {
    case .rich, .article, .link, .poll_result, .components: false
    case .image, .video, .gifv: true
    }
}
