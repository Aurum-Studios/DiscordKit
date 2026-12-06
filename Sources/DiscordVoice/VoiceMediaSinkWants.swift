// File: Sources/DiscordVoice/VoiceMediaSinkWants.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore

/// A complete Voice Gateway Media Sink Wants receive selection.
/// A preference of zero suppresses delivery and 100 requests delivery. Intermediate levels
/// express video quality preferences. Each submitted selection replaces the previous map.
public struct VoiceMediaSinkWants: Sendable, Equatable {
    /// The preference applied to any SSRC absent from the explicit overrides.
    public let fallback: Int
    /// Per-stream preferences keyed by the current unsigned 32-bit SSRC.
    public let overrides: [UInt32: Int]

    /// JSON nodes occupied by the envelope, its opcode, the data object and the fallback.
    static let fixedJSONNodes = 4

    /// Validates the complete selection before it can be encoded or submitted.
    /// - Parameters:
    ///   - fallback: Required preference from 0 through 100 for all unmatched streams.
    ///   - overrides: Explicit SSRC preferences from 0 through 100. An empty map uses only the fallback.
    /// - Throws: `VoiceControlFailure.invalidPayload` for a level outside the supported range,
    ///   or `JSONValueError.maximumNodesExceeded` when the default JSON node bound would be exceeded.
    ///   The active frame bounds are checked when constructing a Voice Gateway frame.
    public init(fallback: Int, overrides: [UInt32: Int] = [:]) throws {
        guard overrides.count <= JSONLimits.default.maximumNodes - Self.fixedJSONNodes else {
            throw JSONValueError.maximumNodesExceeded
        }
        guard (0...100).contains(fallback), overrides.values.allSatisfy({ (0...100).contains($0) }) else {
            throw VoiceControlFailure.invalidPayload
        }
        self.fallback = fallback
        self.overrides = overrides
    }
}
