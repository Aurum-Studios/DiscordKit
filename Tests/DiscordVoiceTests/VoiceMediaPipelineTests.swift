// File: Tests/DiscordVoiceTests/VoiceMediaPipelineTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordMedia
import DiscordTestSupport
import DiscordTransport
import DiscordVoiceCodecs
import DiscordVoiceCrypto
import Foundation
import Synchronization
import Testing
@testable import DiscordVoice

/// Synthetic full-duplex media tests use manual clocks, bounded peers and explicit fake E2EE.
@Suite struct VoiceMediaPipelineTests {
    /// An injected owner uses the ordinary encrypted transport and receives exactly one reset at close.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func injectedEncoderUsesSecurePathAndExclusiveReset() async throws {
        let clock = ManualClock(), transport = PipelineDatagrams(), transformer = PipelineTransform()
        let state = PipelineEncoderState()
        let output = OpusAudioEncodedPacket(data: Data([0xF8, 0xFF, 0xFE]),
            shouldTransmit: true, isDTX: false, packetByteBudget: 3, finalRange: 0)
        let encoder = PipelinePacketEncoder(output: output, state: state)
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transformer, encoder: encoder)
        #expect(state.counts.withLock { $0.encoded } == 0)
        await pipeline.setAuthorized(true)
        #expect(try await pipeline.send(pcm(), context: .init(clock: clock)))
        #expect(state.counts.withLock { $0.encoded } == 1)
        #expect(await transformer.sealed == [output.data])
        #expect(await transport.packets.count == 1)
        #expect(await pipeline.snapshot().encodedFrameCount == 1)
        await pipeline.close()
        await pipeline.close()
        #expect(state.counts.withLock { $0.reset } == 1)
    }

    /// External encoders cannot smuggle oversized packets, a new format or inconsistent DTX decisions past admission.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func injectedEncoderOutputIsValidatedBeforeProtection() async throws {
        let valid = Data([0xF8, 0xFF, 0xFE])
        let invalid: [OpusAudioEncodedPacket] = [
            .init(data: Data(), shouldTransmit: true, isDTX: false, packetByteBudget: 3, finalRange: 0),
            .init(data: valid, shouldTransmit: true, isDTX: false, packetByteBudget: 0, finalRange: 0),
            .init(data: valid, shouldTransmit: true, isDTX: false, packetByteBudget: 2, finalRange: 0),
            .init(data: valid, shouldTransmit: true, isDTX: false, packetByteBudget: 1_277, finalRange: 0),
            .init(data: valid + Data(repeating: 0, count: 1_274), shouldTransmit: true,
                  isDTX: false, packetByteBudget: 1_276, finalRange: 0),
            .init(data: Data([0xFF]), shouldTransmit: true, isDTX: false, packetByteBudget: 3, finalRange: 0),
            .init(data: Data([0xF0, 0xFF, 0xFE]), shouldTransmit: true, isDTX: false, packetByteBudget: 3, finalRange: 0),
            .init(data: Data([0xFC, 0xFF, 0xFE]), shouldTransmit: true, isDTX: false, packetByteBudget: 3, finalRange: 0),
            .init(data: valid, shouldTransmit: true, isDTX: true, packetByteBudget: 3, finalRange: 0),
            .init(data: valid, shouldTransmit: false, isDTX: false, packetByteBudget: 3, finalRange: 0),
        ]
        for output in invalid {
            let clock = ManualClock(), transport = PipelineDatagrams(), transformer = PipelineTransform()
            let encoder = PipelinePacketEncoder(output: output, state: PipelineEncoderState())
            let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transformer, encoder: encoder)
            await pipeline.setAuthorized(true)
            await #expect(throws: VoiceMediaPipelineError.invalidEncoderOutput) {
                try await pipeline.send(pcm(), context: .init(clock: clock))
            }
            #expect(await transformer.sealed.isEmpty)
            #expect(await transport.packets.isEmpty)
            #expect(await pipeline.snapshot().sentPackets == 0)
            await pipeline.close()
        }
    }

    /// Fixed format is validated at construction and cannot change inside an injected encode call.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func injectedEncoderGeometryRemainsFixed() async throws {
        let output = OpusAudioEncodedPacket(data: Data([0xF8, 0xFF, 0xFE]),
            shouldTransmit: true, isDTX: false, packetByteBudget: 3, finalRange: 0)
        for (channels, frames) in [(0, 960), (3, 960), (1, 0), (1, 121), (1, 1_920)] {
            let encoder = PipelinePacketEncoder(channelCount: channels, frameSampleCount: frames,
                output: output, state: PipelineEncoderState())
            #expect(throws: VoiceMediaPipelineError.invalidConfiguration) {
                try makePipeline(clock: ManualClock(), transport: PipelineDatagrams(),
                    transformer: PipelineTransform(), encoder: encoder)
            }
        }
        let clock = ManualClock(), transformer = PipelineTransform()
        let changing = PipelinePacketEncoder(output: output, state: PipelineEncoderState(), changesGeometry: true)
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: transformer, encoder: changing)
        await pipeline.setAuthorized(true)
        await #expect(throws: VoiceMediaPipelineError.invalidEncoderOutput) {
            try await pipeline.send(pcm(), context: .init(clock: clock))
        }
        #expect(await transformer.sealed.isEmpty)
        await pipeline.close()
    }

    /// Valid suppressed DTX advances RTP time without encryption, UDP or sequence consumption.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func injectedEncoderDTXAdvancesOnlyMediaTime() async throws {
        let clock = ManualClock(), transport = PipelineDatagrams(), transformer = PipelineTransform()
        let output = OpusAudioEncodedPacket(data: Data([0xF8]),
            shouldTransmit: false, isDTX: true, packetByteBudget: 3, finalRange: 0)
        let encoder = PipelinePacketEncoder(output: output, state: PipelineEncoderState())
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transformer, encoder: encoder)
        await pipeline.setAuthorized(true)
        #expect(try await pipeline.send(pcm(), context: .init(clock: clock)) == false)
        #expect(await transformer.sealed.isEmpty)
        #expect(await transport.packets.isEmpty)
        try clock.advance(by: .milliseconds(20))
        try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: .init(clock: clock))
        let packet = try #require(await transport.packets.first)
        #expect(packet.bytes[2] == 0 && packet.bytes[3] == 0)
        #expect(Array(packet.bytes[4..<8]) == [0, 0, 3, 0xC0])
        await pipeline.close()
    }

    /// Encoding budgets follow each PCM duration, and forty-millisecond dispatch equality is not an overrun.
    @Test func timingThresholdsUseFrameDurationAndStrictOverruns() {
        var timing = VoiceMediaPipelineTiming()
        timing.recordEncoding(duration: .nanoseconds(2_500_000), frameCount: 120)
        timing.recordEncoding(duration: .nanoseconds(2_500_001), frameCount: 120)
        timing.recordEncoding(duration: .milliseconds(20), frameCount: 960)
        timing.recordEncoding(duration: .milliseconds(21), frameCount: 960)
        #expect(timing.encodedFrameCount == 4)
        #expect(timing.encodingDeadlineMissCount == 2)
        #expect(timing.maximumEncodingDurationMilliseconds == 21)
        timing.recordSendInterval(.milliseconds(40))
        #expect(timing.sendIntervalOverrunCount == 0)
        timing.recordSendInterval(.nanoseconds(40_000_001))
        timing.recordSendInterval(.milliseconds(20))
        #expect(timing.sendIntervalOverrunCount == 1)
        #expect(timing.maximumSendIntervalMilliseconds > 40)
        #expect(timing.maximumSendIntervalMilliseconds < 40.001)
    }

    /// Actual encode calls and successful UDP dispatches update bounded diagnostics without counting paused gates.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func outboundTimingObservesSuccessFailureAndTalkspurtBoundaries() async throws {
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        let empty = await pipeline.snapshot()
        #expect(empty.encodedFrameCount == 0 && empty.maximumEncodingDurationMilliseconds == 0)
        #expect(empty.encodingDeadlineMissCount == 0 && empty.maximumSendIntervalMilliseconds == 0)
        #expect(empty.sendIntervalOverrunCount == 0)
        await pipeline.setAuthorized(true)
        try await sendFrame(pipeline, encoded: false, clock: clock)
        try clock.advance(by: .milliseconds(20))
        try await sendFrame(pipeline, encoded: true, clock: clock)
        try clock.advance(by: .milliseconds(40))
        try await sendFrame(pipeline, encoded: true, clock: clock)
        let regular = await pipeline.snapshot()
        #expect(regular.encodedFrameCount == 1)
        #expect(regular.maximumEncodingDurationMilliseconds.isFinite)
        #expect(regular.maximumEncodingDurationMilliseconds >= 0)
        #expect(regular.encodingDeadlineMissCount <= regular.encodedFrameCount)
        #expect(regular.maximumSendIntervalMilliseconds == 40 && regular.sendIntervalOverrunCount == 0)

        try clock.advance(by: .milliseconds(41))
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await pipeline.snapshot().sendIntervalOverrunCount == 1)
        await transport.setFailing(true)
        try clock.advance(by: .milliseconds(100))
        await #expect(throws: PipelineFixtureError.transport) {
            try await sendFrame(pipeline, encoded: true, clock: clock)
        }
        #expect(await pipeline.snapshot().maximumSendIntervalMilliseconds == 41)
        await transport.setFailing(false)
        try clock.advance(by: .milliseconds(20))
        try await sendFrame(pipeline, encoded: true, clock: clock)
        let interrupted = await pipeline.snapshot()
        #expect(interrupted.maximumSendIntervalMilliseconds == 120)
        #expect(interrupted.sendIntervalOverrunCount == 2)

        await pipeline.setAuthorized(false)
        try clock.advance(by: .seconds(3))
        await pipeline.setAuthorized(true)
        try await sendFrame(pipeline, encoded: true, clock: clock)
        await pipeline.setSendingAllowed(false)
        try clock.advance(by: .seconds(4))
        await pipeline.setSendingAllowed(true)
        try await sendFrame(pipeline, encoded: true, clock: clock)
        let restarted = await pipeline.snapshot()
        #expect(restarted.maximumSendIntervalMilliseconds == interrupted.maximumSendIntervalMilliseconds)
        #expect(restarted.sendIntervalOverrunCount == interrupted.sendIntervalOverrunCount)
        await pipeline.close()
        let closed = await pipeline.snapshot()
        #expect(closed.encodedFrameCount == restarted.encodedFrameCount)
        #expect(closed.maximumEncodingDurationMilliseconds == restarted.maximumEncodingDurationMilliseconds)
        #expect(closed.encodingDeadlineMissCount == restarted.encodingDeadlineMissCount)
        #expect(closed.maximumSendIntervalMilliseconds == restarted.maximumSendIntervalMilliseconds)
        #expect(closed.sendIntervalOverrunCount == restarted.sendIntervalOverrunCount)
    }

    /// A successful UDP call finishing after revocation cannot restore the previous talkspurt's timing origin.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func revokedInFlightDispatchDoesNotRestoreTimingOrigin() async throws {
        let started = TestBarrier()
        let release = TestBarrier()
        let clock = ManualClock()
        let transport = PipelineDatagrams(started: started, release: release)
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        let first = Task { try await sendFrame(pipeline, encoded: true, clock: clock) }
        defer { first.cancel() }
        try await started.wait()
        await pipeline.setAuthorized(false)
        await pipeline.setAuthorized(true)
        try clock.advance(by: .seconds(5))
        release.open()
        try await first.value
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await pipeline.snapshot().sentPackets == 2)
        #expect(await pipeline.snapshot().maximumSendIntervalMilliseconds == 0)
        #expect(await pipeline.snapshot().sendIntervalOverrunCount == 0)
        try clock.advance(by: .milliseconds(20))
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await pipeline.snapshot().maximumSendIntervalMilliseconds == 20)
    }

    /// Verifies encode/E2EE/RTP/AEAD ordering, sequence rollover, decoded recording and two sinks.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func authenticatedRoundTripAndLoss() async throws {
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let transform = PipelineTransform()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform,
                                        initialSequence: .max, initialTimestamp: .max - 100)
        let playback = try PCMFrameQueue()
        let recording = try PCMFrameQueue()
        try await pipeline.registerReceiveStream(ssrc: 7, playback: playback, recording: recording)
        await pipeline.setAuthorized(true)
        #expect(try await pipeline.playout(ssrc: 7) == nil)
        #expect(try await pipeline.send(pcm(), context: TransportContext(clock: clock)))
        let first = try #require(await transport.packets.first)
        #expect(first.bytes.count > 32)
        #expect(first.bytes[2] == 0xFF && first.bytes[3] == 0xFF)
        try await pipeline.receive(first)
        let played = try #require(try await pipeline.playout(ssrc: 7))
        #expect(played.sequence == .max)
        #expect(!played.concealed)
        #expect(played.pcm.frameCount == 960)
        #expect(played.pcm.format.sampleRate == 48_000)
        let sealed = await transform.sealed.first
        #expect(played.encodedOpus == sealed)
        #expect(try await playback.read() == played.pcm)
        #expect(try await recording.read() == played.pcm)
        let loss = try #require(try await pipeline.playout(ssrc: 7))
        #expect(loss.sequence == 0 && loss.concealed)
        #expect(loss.encodedOpus == nil && loss.pcm.frameCount == 960)
        let snapshot = await pipeline.snapshot()
        #expect(snapshot.sentPackets == 1 && snapshot.receivedPackets == 1)
        #expect(snapshot.concealedPackets == 1 && snapshot.bufferedBytes == 0)
        #expect(await transform.opened.count == 1)
    }

    /// Stream count, duplicate registration, format and byte budgets are independent hard limits.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func configurationAndRegistrationBounds() async throws {
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let transform = PipelineTransform()
        for count in [0, 4_097, Int.max] {
            #expect(throws: VoiceMediaPipelineError.invalidConfiguration) {
                try makePipeline(clock: clock, transport: transport, transformer: transform,
                                 maximumReceiveStreams: count)
            }
        }
        for bytes in [0, 67_108_865, Int.max] {
            #expect(throws: VoiceMediaPipelineError.invalidConfiguration) {
                try makePipeline(clock: clock, transport: transport, transformer: transform,
                                 maximumBufferedBytes: bytes)
            }
        }
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform,
                                        maximumReceiveStreams: 1)
        for count in [0, 121, 5_761, Int.max] {
            await #expect(throws: VoiceMediaPipelineError.invalidConfiguration) {
                try await pipeline.registerReceiveStream(ssrc: 7, packetSampleCount: count)
            }
        }
        await #expect(throws: CELTSynthesisError.invalidChannelCount) {
            try await pipeline.registerReceiveStream(ssrc: 7, channelCount: 3)
        }
        await #expect(throws: VoicePacketError.invalidConfiguration) {
            try await pipeline.registerReceiveStream(ssrc: 7, capacity: 0)
        }
        await #expect(throws: VoicePacketError.invalidConfiguration) {
            try await pipeline.registerReceiveStream(ssrc: 7, maximumBytes: 0)
        }
        try await pipeline.registerReceiveStream(ssrc: 7, nextSequence: 0)
        await #expect(throws: VoiceMediaPipelineError.streamExists) {
            try await pipeline.registerReceiveStream(ssrc: 7)
        }
        await #expect(throws: VoiceMediaPipelineError.capacityExceeded) {
            try await pipeline.registerReceiveStream(ssrc: 8)
        }
        await pipeline.removeReceiveStream(ssrc: 7)
        await pipeline.removeReceiveStream(ssrc: 7)
        try await pipeline.registerReceiveStream(ssrc: 8)
        #expect(await pipeline.snapshot().receiveStreamCount == 1)
    }

    /// Unauthorized, expired, invalid-format and cancelled sends consume no UDP operation.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func admissionCancellationAndClose() async throws {
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        await #expect(throws: VoiceMediaPipelineError.unauthorized) {
            try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        }
        await pipeline.setAuthorized(true)
        let wrong = try PCMBuffer(format: PCMFormat(sampleRate: 24_000, channelCount: 1),
                                  samples: Array(repeating: 0, count: 480))
        await #expect(throws: VoiceMediaPipelineError.invalidPCM) {
            try await pipeline.send(wrong, context: TransportContext(clock: clock))
        }
        await #expect(throws: TransportFailure.deadlineExceeded) {
            try await pipeline.send(pcm(), context: TransportContext(clock: clock, deadline: clock.now))
        }
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(await transport.packets.isEmpty)
        await pipeline.close()
        await pipeline.close()
        await pipeline.setAuthorized(true)
        let snapshot = await pipeline.snapshot()
        #expect(snapshot.closed && !snapshot.authorized && snapshot.receiveStreamCount == 0)
        await #expect(throws: VoiceMediaPipelineError.closed) {
            try await pipeline.registerReceiveStream(ssrc: 9)
        }
        await #expect(throws: VoiceMediaPipelineError.closed) {
            try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        }
        #expect(await !transport.closed)
    }

    /// A suspended E2EE call cannot cross revocation, reauthorization, or overlap another send.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func suspendedSendRevocationAndConcurrency() async throws {
        let started = TestBarrier()
        let release = TestBarrier()
        let transform = PipelineTransform(started: started, release: release)
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform)
        await pipeline.setAuthorized(true)
        let first = Task { try await pipeline.send(pcm(), context: TransportContext(clock: clock)) }
        try await started.wait()
        await #expect(throws: VoiceMediaPipelineError.concurrentSend) {
            try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        }
        await pipeline.setAuthorized(false)
        await pipeline.setAuthorized(true)
        release.open()
        await #expect(throws: VoiceMediaPipelineError.staleOperation) { try await first.value }
        #expect(await transport.packets.isEmpty)
        try clock.advance(by: .milliseconds(20))
        #expect(try await pipeline.send(pcm(), context: TransportContext(clock: clock)))
        let sent = try #require(await transport.packets.first)
        #expect(sent.bytes[3] == 1)
    }

    /// Pacing cancellation removes its sole sleeper, frees admission and sends no second packet.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pacingCancellation() async throws {
        let scheduled = TestBarrier()
        let clock = ManualClock(onSleepScheduled: { scheduled.open() })
        let transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        _ = try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        let second = Task { try await pipeline.send(pcm(), context: TransportContext(clock: clock)) }
        try await scheduled.wait()
        second.cancel()
        await #expect(throws: CancellationError.self) { try await second.value }
        #expect(clock.pendingSleepCount == 0)
        #expect(await transport.packets.count == 1)
        try clock.advance(by: .milliseconds(20))
        _ = try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        #expect(await transport.packets.count == 2)
    }

    /// Idle construction and a later interruption cannot accumulate immediately sendable slots.
    /// Both PCM and encoded entry points reserve one fresh interval while retaining RTP/nonce order.
    /// - Parameter encoded: True exercises complete encoded Opus; false exercises PCM encoding.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true])
    func idlePacingReanchorsWithoutCatchUp(encoded: Bool) async throws {
        let events = AsyncStream<PipelinePacingEvent>.makeStream(bufferingPolicy: .bufferingOldest(16))
        defer { events.continuation.finish() }
        let clock = ManualClock(onSleepScheduled: { events.continuation.yield(.sleep) })
        let transport = PipelineDatagrams(onSend: { events.continuation.yield(.sent) })
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        var observed = events.stream.makeAsyncIterator()
        await pipeline.setAuthorized(true)
        try clock.advance(by: .seconds(10))
        try await sendFrame(pipeline, encoded: encoded, clock: clock)
        #expect(await observed.next() == .sent)
        let second = Task { try await sendFrame(pipeline, encoded: encoded, clock: clock) }
        defer { second.cancel() }
        try #require(await observed.next() == .sleep)
        #expect(await transport.packets.count == 1)
        try clock.advance(by: .milliseconds(20))
        try #require(clock.pendingSleepCount == 0)
        try await second.value
        #expect(await observed.next() == .sent)
        try clock.advance(by: .seconds(60))
        try await sendFrame(pipeline, encoded: encoded, clock: clock)
        #expect(await observed.next() == .sent)
        let fourth = Task { try await sendFrame(pipeline, encoded: encoded, clock: clock) }
        defer { fourth.cancel() }
        try #require(await observed.next() == .sleep)
        #expect(await transport.packets.count == 3)
        try clock.advance(by: .milliseconds(19))
        #expect(clock.pendingSleepCount == 1)
        #expect(await transport.packets.count == 3)
        try clock.advance(by: .milliseconds(1))
        try #require(clock.pendingSleepCount == 0)
        try await fourth.value
        #expect(await observed.next() == .sent)
        let packets = await transport.packets
        #expect(packets.map { $0.bytes[3] } == [0, 1, 2, 3])
        #expect(packets.map { Array($0.bytes.suffix(4)) } == [[0, 0, 0, 0], [0, 0, 0, 1],
                                                           [0, 0, 0, 2], [0, 0, 0, 3]])
        // A sixty-second idle gap moves RTP sample time without sending a catch-up burst.
        #expect(Array(packets[3].bytes[4..<8]) == [0, 43, 249, 128])
    }

    /// A sender's resumed talkspurt remains due after caller-paced empty playout slots.
    /// The same authenticated SSRC, transport cipher and decoder survive all idle lengths.
    /// - Parameter idleSlots: Number of empty 20 ms playout slots after five terminal frames.
    /// - Throws: Synthetic transport, Opus, RTP, AEAD or playout failures other than the
    ///   measured late-packet rejection.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [0, 1, 10, 1_000])
    func sameSourcePlaysAfterIdle(idleSlots: Int) async throws {
        let events = AsyncStream<PipelinePacingEvent>.makeStream(bufferingPolicy: .bufferingOldest(16))
        defer { events.continuation.finish() }
        let clock = ManualClock(onSleepScheduled: { events.continuation.yield(.sleep) })
        let transport = PipelineDatagrams(onSend: { events.continuation.yield(.sent) })
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        try await pipeline.registerReceiveStream(ssrc: 7)
        await pipeline.setAuthorized(true)
        var observed = events.stream.makeAsyncIterator()
        let termination = Task { try await pipeline.sendTerminationSilence(context: .init(clock: clock)) }
        defer { termination.cancel() }
        for index in 0..<5 {
            try #require(await observed.next() == .sent)
            if index < 4 {
                try #require(await observed.next() == .sleep)
                try clock.advance(by: .milliseconds(20))
            }
        }
        try await termination.value
        let terminal = await transport.packets
        try #require(terminal.count == 5)
        for (index, packet) in terminal.enumerated() {
            #expect(try RTPPacket(bytes: packet.bytes).timestamp == UInt32(index * 960))
            try await pipeline.receive(packet)
            let played = try #require(try await pipeline.playout(ssrc: 7))
            #expect(!played.concealed && played.pcm.frameCount == 960)
        }
        await pipeline.setSendingAllowed(false)
        for _ in 0..<idleSlots {
            try clock.advance(by: .milliseconds(20))
            let concealed = try #require(try await pipeline.playout(ssrc: 7))
            #expect(concealed.concealed && concealed.pcm.frameCount == 960)
        }
        await pipeline.setSendingAllowed(true)
        try clock.advance(by: .milliseconds(20))
        var decodedNextFrames = 0
        var rejectedAsLate = 0
        let silence = Data([0xF8, 0xFF, 0xFE])
        for index in 0..<10 {
            if index > 0 { try clock.advance(by: .milliseconds(20)) }
            try await pipeline.sendOpus(silence, context: .init(clock: clock))
            let datagram = try #require(await transport.packets.last)
            let packet = try RTPPacket(bytes: datagram.bytes)
            #expect(packet.sequence == UInt16(5 + index))
            #expect(packet.timestamp == UInt32(4_800 + (idleSlots + index) * 960))
            do {
                try await pipeline.receive(datagram)
                let played = try #require(try await pipeline.playout(ssrc: 7))
                #expect(!played.concealed && played.pcm.frameCount == 960)
                #expect(played.pcm.samples.count == 960)
                decodedNextFrames += 1
            } catch VoicePacketError.duplicateOrLate {
                rejectedAsLate += 1
            }
        }
        #expect(decodedNextFrames == 10 && rejectedAsLate == 0)
        #expect(clock.pendingSleepCount == 0)
        await pipeline.close(); await transport.close()
    }

    /// Repeated 20.1 ms restart gaps eventually carry their fractional 48-kHz sample time.
    /// Each individual gap rounds to eight 120-sample quanta; the shared first anchor
    /// preserves the additional quantum after twenty-five such gaps.
    /// - Throws: Unexpected synthetic pacing, Opus or transport failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func fractionalIdleRemaindersCarryAcrossRestarts() async throws {
        let clock = ManualClock(), transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        for index in 0..<26 {
            if index > 0 {
                await pipeline.setSendingAllowed(false)
                try clock.advance(by: .microseconds(20_100))
                await pipeline.setSendingAllowed(true)
            }
            try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: .init(clock: clock))
        }
        let packets = await transport.packets
        #expect(packets.count == 26)
        #expect(try RTPPacket(bytes: packets[24].bytes).timestamp == 23_040)
        #expect(try RTPPacket(bytes: packets[25].bytes).timestamp == 24_120)
        await pipeline.close(); await transport.close()
    }

    /// The wire timestamp wraps while the owner's extended cursor and receive order continue.
    /// - Throws: Unexpected protected RTP, decoder or synthetic transport failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func wireTimestampWrapKeepsOneSampleTimeline() async throws {
        let clock = ManualClock(), transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform(),
                                        initialTimestamp: .max - 959)
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7)
        for index in 0..<2 {
            if index == 1 { try clock.advance(by: .milliseconds(20)) }
            try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: .init(clock: clock))
            let datagram = try #require(await transport.packets.last)
            let packet = try RTPPacket(bytes: datagram.bytes)
            #expect(packet.sequence == UInt16(index))
            #expect(packet.timestamp == (index == 0 ? UInt32.max - 959 : 0))
            try await pipeline.receive(datagram)
            let played = try #require(try await pipeline.playout(ssrc: 7))
            #expect(!played.concealed && played.pcm.frameCount == 960)
        }
        await pipeline.close(); await transport.close()
    }

    /// The last quantized sample below half-range remains orderable; the next quantum
    /// needs a fresh session before another RTP sequence or transport nonce is reserved.
    /// Exact 2^31 is not a 120-sample boundary, so 243 and 245 ms straddle it.
    /// - Parameter millisecondRemainder: Remainder after 44,739 whole seconds of idle time.
    /// - Throws: Unexpected synthetic clock, Opus or transport failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [243, 245])
    func halfRangeIdleJumpRequiresFreshSession(millisecondRemainder: Int) async throws {
        let clock = ManualClock(), transport = PipelineDatagrams(), transform = PipelineTransform()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform)
        await pipeline.setAuthorized(true)
        let silence = Data([0xF8, 0xFF, 0xFE])
        try await pipeline.sendOpus(silence, context: .init(clock: clock))
        try clock.advance(by: .seconds(44_739) + .milliseconds(Int64(millisecondRemainder)))
        if millisecondRemainder == 245 {
            await #expect(throws: VoiceSessionFailure.rejoinRequired) {
                try await pipeline.sendOpus(silence, context: .init(clock: clock))
            }
            #expect(await transport.packets.count == 1)
            #expect(await transform.sealed.count == 1)
        } else {
            try await pipeline.sendOpus(silence, context: .init(clock: clock))
            let packets = await transport.packets
            try #require(packets.count == 2)
            let second = try RTPPacket(bytes: packets[1].bytes)
            #expect(second.sequence == 1 && second.timestamp == 2_147_483_640)
            #expect(packets[1].bytes.suffix(4) == Data([0, 0, 0, 1]))
        }
        await pipeline.close(); await transport.close()
    }

    /// A failed UDP call may already have sent its packet, so its timestamp still bounds
    /// the next attempted wire emission after a long idle period.
    /// - Throws: Unexpected synthetic clock or pre-dispatch transport failure.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func ambiguousFailedSendStillBoundsHalfRange() async throws {
        let clock = ManualClock(), transport = PipelineDatagrams(), transform = PipelineTransform()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform)
        await pipeline.setAuthorized(true)
        await transport.setFailing(true)
        let silence = Data([0xF8, 0xFF, 0xFE])
        await #expect(throws: PipelineFixtureError.transport) {
            try await pipeline.sendOpus(silence, context: .init(clock: clock))
        }
        #expect(await transport.attempts == 1)
        try clock.advance(by: .seconds(44_739) + .milliseconds(245))
        await transport.setFailing(false)
        await #expect(throws: VoiceSessionFailure.rejoinRequired) {
            try await pipeline.sendOpus(silence, context: .init(clock: clock))
        }
        #expect(await transport.attempts == 1)
        #expect(await transport.packets.isEmpty)
        #expect(await transform.sealed.count == 1)
        await pipeline.close(); await transport.close()
    }

    /// Sub-frame lateness preserves cadence, but a delayed wake reserves a full fresh interval.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pacingRetainsSmallLatenessAndReanchorsDelayedWake() async throws {
        let events = AsyncStream<PipelinePacingEvent>.makeStream(bufferingPolicy: .bufferingOldest(16))
        defer { events.continuation.finish() }
        let clock = ManualClock(onSleepScheduled: { events.continuation.yield(.sleep) })
        let transport = PipelineDatagrams(onSend: { events.continuation.yield(.sent) })
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        var observed = events.stream.makeAsyncIterator()
        await pipeline.setAuthorized(true)
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await observed.next() == .sent)
        try clock.advance(by: .milliseconds(25))
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await observed.next() == .sent)
        let third = Task { try await sendFrame(pipeline, encoded: true, clock: clock) }
        defer { third.cancel() }
        try #require(await observed.next() == .sleep)
        try clock.advance(by: .milliseconds(15))
        try #require(clock.pendingSleepCount == 0)
        try await third.value
        #expect(await observed.next() == .sent)
        let fourth = Task { try await sendFrame(pipeline, encoded: true, clock: clock) }
        defer { fourth.cancel() }
        try #require(await observed.next() == .sleep)
        try clock.advance(by: .seconds(10))
        try await fourth.value
        #expect(await observed.next() == .sent)
        let fifth = Task { try await sendFrame(pipeline, encoded: true, clock: clock) }
        defer { fifth.cancel() }
        try #require(await observed.next() == .sleep)
        #expect(await transport.packets.count == 4)
        try clock.advance(by: .milliseconds(20))
        try #require(clock.pendingSleepCount == 0)
        try await fifth.value
        #expect(await transport.packets.count == 5)
    }

    /// Speaking restarts begin immediately; an old revoked sleeper cannot restore its deadline.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func pacingRestartsAndStaleWaitCannotCommit() async throws {
        let events = AsyncStream<PipelinePacingEvent>.makeStream(bufferingPolicy: .bufferingOldest(16))
        defer { events.continuation.finish() }
        let clock = ManualClock(onSleepScheduled: { events.continuation.yield(.sleep) })
        let transport = PipelineDatagrams(onSend: { events.continuation.yield(.sent) })
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: PipelineTransform())
        var observed = events.stream.makeAsyncIterator()
        await pipeline.setAuthorized(true)
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await observed.next() == .sent)
        await pipeline.setSendingAllowed(false)
        await pipeline.setSendingAllowed(true)
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await observed.next() == .sent)
        let stale = Task { try await sendFrame(pipeline, encoded: true, clock: clock) }
        defer { stale.cancel() }
        try #require(await observed.next() == .sleep)
        await pipeline.setAuthorized(false)
        await pipeline.setAuthorized(true)
        try clock.advance(by: .milliseconds(20))
        await #expect(throws: VoiceMediaPipelineError.staleOperation) { try await stale.value }
        #expect(await transport.packets.count == 2)
        try await sendFrame(pipeline, encoded: true, clock: clock)
        #expect(await observed.next() == .sent)
        let next = Task { try await sendFrame(pipeline, encoded: true, clock: clock) }
        defer { next.cancel() }
        try #require(await observed.next() == .sleep)
        try clock.advance(by: .milliseconds(20))
        try #require(clock.pendingSleepCount == 0)
        try await next.value
        #expect(await transport.packets.count == 4)
        #expect(await transport.packets.map { $0.bytes[3] } == [0, 1, 2, 3])
        let sent = await transport.packets
        #expect(try sent.map { try RTPPacket(bytes: $0.bytes).timestamp } == [0, 960, 1_920, 2_880])
    }

    /// Authentication, sender registration and expected-peer checks precede jitter admission.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func tamperReplayUnknownAndBudget() async throws {
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let transform = PipelineTransform()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform,
                                        maximumBufferedBytes: 20)
        await pipeline.setAuthorized(true)
        let sender = try cipher()
        let packet = try await wire(opus: Data([0xF8, 0xFF, 0xFE]), ssrc: 7, sequence: 0, cipher: sender)
        await #expect(throws: VoiceMediaPipelineError.unknownStream) { try await pipeline.receive(packet) }
        try await pipeline.registerReceiveStream(ssrc: 7, maximumBytes: 20)
        let other = Datagram(bytes: packet.bytes, peer: DatagramAddress(host: "wrong", port: 5000))
        await #expect(throws: VoiceMediaPipelineError.unexpectedPeer) { try await pipeline.receive(other) }
        var damaged = packet.bytes
        damaged[damaged.count - 5] ^= 1
        await #expect(throws: VoiceCryptoError.authenticationFailed) {
            try await pipeline.receive(Datagram(bytes: damaged, peer: peer))
        }
        try await pipeline.receive(packet)
        await #expect(throws: VoiceCryptoError.replayedPacket) { try await pipeline.receive(packet) }
        let second = try await wire(opus: Data([0xF8, 0xFF, 0xFE]), ssrc: 7, sequence: 1, cipher: sender)
        await #expect(throws: VoiceMediaPipelineError.capacityExceeded) { try await pipeline.receive(second) }
        #expect(await pipeline.snapshot().bufferedBytes == 15)
        await pipeline.setAuthorized(false)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
        await pipeline.setAuthorized(true)
        // Outer replay state survives the jitter reset.
        await #expect(throws: VoiceCryptoError.replayedPacket) { try await pipeline.receive(second) }
        let third = try await wire(opus: Data([0xF8, 0xFF, 0xFE]), ssrc: 7, sequence: 5_000, cipher: sender)
        try await pipeline.receive(third)
        #expect(await pipeline.snapshot().receivedPackets == 2)
        await pipeline.removeReceiveStream(ssrc: 7)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
        await #expect(throws: VoiceMediaPipelineError.unknownStream) { try await pipeline.playout(ssrc: 7) }
    }

    /// DTX advances timestamps without RTP sequence gaps and termination uses five E2EE frames.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func dtxAndTerminationSilence() async throws {
        let events = AsyncStream<PipelinePacingEvent>.makeStream(bufferingPolicy: .bufferingOldest(16))
        defer { events.continuation.finish() }
        let clock = ManualClock(onSleepScheduled: { events.continuation.yield(.sleep) })
        let transport = PipelineDatagrams(onSend: { events.continuation.yield(.sent) })
        var observed = events.stream.makeAsyncIterator()
        let transform = PipelineTransform()
        let encoder = try OpusAudioEncoder(dtx: OpusDTXPolicy(hangoverMilliseconds: 0))
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform,
                                        encoder: encoder)
        await pipeline.setAuthorized(true)
        #expect(try await pipeline.send(pcm(), context: TransportContext(clock: clock)))
        #expect(await observed.next() == .sent)
        try clock.advance(by: .milliseconds(20))
        #expect(try await !pipeline.send(pcm(), context: TransportContext(clock: clock)))
        try clock.advance(by: .seconds(1))
        let termination = Task { try await pipeline.sendTerminationSilence(context: TransportContext(clock: clock)) }
        defer { termination.cancel() }
        for index in 0..<5 {
            try #require(await observed.next() == .sent)
            if index < 4 {
                try #require(await observed.next() == .sleep)
                #expect(await transport.packets.count == index + 2)
                try clock.advance(by: .milliseconds(20))
                try #require(clock.pendingSleepCount == 0)
            }
        }
        try await termination.value
        let packets = await transport.packets
        #expect(packets.count == 6)
        #expect(await pipeline.snapshot().encodedFrameCount == 2)
        #expect(await transform.sealed.suffix(5).allSatisfy { $0 == Data([0xF8, 0xFF, 0xFE]) })
        #expect(packets[1].bytes[3] == 1)
        #expect(Array(packets[1].bytes[4..<8]) == [0, 0, 191, 64])
    }

    /// An E2EE failure never emits plaintext; an ambiguous UDP failure is never retried.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func transformAndTransportFailures() async throws {
        let clock = ManualClock()
        let transform = PipelineTransform()
        let transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform)
        await pipeline.setAuthorized(true)
        await transform.setFailing(true)
        await #expect(throws: PipelineFixtureError.transform) {
            try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        }
        #expect(await transport.packets.isEmpty)
        await transform.setFailing(false)
        await transport.setFailing(true)
        try clock.advance(by: .milliseconds(20))
        await #expect(throws: PipelineFixtureError.transport) {
            try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        }
        #expect(await transport.attempts == 1)
        #expect(await pipeline.snapshot().sentPackets == 0)
        await transport.setFailing(false)
        try clock.advance(by: .milliseconds(20))
        #expect(try await pipeline.send(pcm(), context: .init(clock: clock)))
        let packet = try #require(await transport.packets.first)
        let rtp = try RTPPacket(bytes: packet.bytes)
        // The failed transformer reserved RTP sequence zero; the ambiguous UDP send
        // reserved sequence one and transport nonce zero. Neither can be reused.
        #expect(rtp.sequence == 2 && rtp.timestamp == 1_920)
        #expect(packet.bytes.suffix(4) == Data([0, 0, 0, 1]))
    }

    /// Encoded input retains parsed durations, rejects malformed audio and honors speaking gates.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func encodedSourceAndSpeakingAdmission() async throws {
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let transform = PipelineTransform()
        let pipeline = try makePipeline(clock: clock, transport: transport, transformer: transform)
        await pipeline.setAuthorized(true)
        await pipeline.setSendingAllowed(false)
        await #expect(throws: VoiceMediaPipelineError.unauthorized) {
            try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: TransportContext(clock: clock))
        }
        await #expect(throws: VoiceMediaPipelineError.unauthorized) {
            try await pipeline.send(pcm(), context: TransportContext(clock: clock))
        }
        await #expect(throws: VoiceMediaPipelineError.unauthorized) {
            try await pipeline.sendTerminationSilence(context: TransportContext(clock: clock))
        }
        // Speaking admission is outbound-only; cold registered receive playout remains available.
        try await pipeline.registerReceiveStream(ssrc: 8, nextSequence: 10)
        #expect(try await pipeline.playout(ssrc: 8)?.concealed == true)
        await pipeline.setSendingAllowed(true)
        for invalid in [Data(), Data([0x83, 0]), Data([0x83, 49]), Data(repeating: 0, count: 65_537)] {
            await #expect(throws: (any Error).self) {
                try await pipeline.sendOpus(invalid, context: TransportContext(clock: clock))
            }
        }
        try await pipeline.sendOpus(Data([0x80]), context: TransportContext(clock: clock))
        try clock.advance(by: .milliseconds(3))
        try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: TransportContext(clock: clock))
        let packets = await transport.packets
        #expect(packets.count == 2 && packets[0].bytes[3] == 0 && packets[1].bytes[3] == 1)
        #expect(Array(packets[1].bytes[4..<8]) == [0, 0, 0, 120])
        #expect(await transform.sealed == [Data([0x80]), Data([0xF8, 0xFF, 0xFE])])
        await pipeline.close()
        await pipeline.setSendingAllowed(true)
        #expect(await !pipeline.snapshot().sendingAllowed)
    }

    /// Independent outbound revocation invalidates a suspended frame while preserving receive gates.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func speakingRevocationDuringEncodedSend() async throws {
        let started = TestBarrier()
        let release = TestBarrier()
        let clock = ManualClock()
        let transport = PipelineDatagrams()
        let pipeline = try makePipeline(clock: clock, transport: transport,
                                        transformer: PipelineTransform(started: started, release: release))
        await pipeline.setAuthorized(true)
        let sending = Task {
            try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: TransportContext(clock: clock))
        }
        try await started.wait()
        await #expect(throws: VoiceMediaPipelineError.concurrentSend) {
            try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: TransportContext(clock: clock))
        }
        await pipeline.setSendingAllowed(false)
        await pipeline.setSendingAllowed(true)
        release.open()
        await #expect(throws: VoiceMediaPipelineError.staleOperation) { try await sending.value }
        #expect(await transport.packets.isEmpty)
        #expect(await pipeline.snapshot().authorized)
    }

    /// Reordered authenticated streams retain separate decoder, sequence and bounded byte state.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func independentReceiveStreamsAndReorder() async throws {
        let clock = ManualClock()
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7, nextSequence: .max)
        try await pipeline.registerReceiveStream(ssrc: 8, nextSequence: 42, channelCount: 2)
        let sender = try cipher()
        let silence = Data([0xF8, 0xFF, 0xFE])
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 0, timestamp: 960, cipher: sender))
        try await pipeline.receive(wire(opus: silence, ssrc: 8, sequence: 42, cipher: sender))
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: .max, timestamp: 0, cipher: sender))
        let last = try #require(try await pipeline.playout(ssrc: 7))
        let other = try #require(try await pipeline.playout(ssrc: 8))
        let zero = try #require(try await pipeline.playout(ssrc: 7))
        #expect(last.sequence == .max && zero.sequence == 0 && other.sequence == 42)
        #expect(other.pcm.format.channelCount == 2 && other.pcm.samples.count == 1_920)
        #expect(!last.concealed && !zero.concealed && !other.concealed)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
    }

    /// Decoder removal permits turnover but never erases authenticated transport history.
    /// Registration and a bad tag cannot spend one of the two lifetime SSRC windows.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func liveDecoderTurnoverRetainsCipherHistory() async throws {
        let clock = ManualClock(), sender = try cipher()
        let transport = PipelineDatagrams()
        let receiver = try VoiceTransportCipher(mode: .aeadAES256GCMRTPSize,
            key: Data(repeating: 7, count: 32), maximumReceiveStreams: 2)
        let pipeline = try makePipeline(clock: clock, transport: transport,
            transformer: PipelineTransform(), maximumReceiveStreams: 1, receiveCipher: receiver)
        await pipeline.setAuthorized(true)
        let opus = Data([0xF8, 0xFF, 0xFE])
        try await pipeline.registerReceiveStream(ssrc: 7)
        let a = try await wire(opus: opus, ssrc: 7, sequence: 0, cipher: sender)
        try await pipeline.receive(a)
        #expect(try await pipeline.playout(ssrc: 7)?.encodedOpus == opus)
        await pipeline.removeReceiveStream(ssrc: 7)
        #expect(await pipeline.snapshot().receiveStreamCount == 0)

        try await pipeline.registerReceiveStream(ssrc: 9)
        let c = try await wire(opus: opus, ssrc: 9, sequence: 0, cipher: sender)
        var badBytes = c.bytes
        badBytes[badBytes.count - 5] ^= 1
        await #expect(throws: VoiceCryptoError.authenticationFailed) {
            try await pipeline.receive(Datagram(bytes: badBytes, peer: peer))
        }
        await pipeline.removeReceiveStream(ssrc: 9)
        try await pipeline.registerReceiveStream(ssrc: 8)
        let b = try await wire(opus: opus, ssrc: 8, sequence: 0, cipher: sender)
        try await pipeline.receive(b)
        #expect(try await pipeline.playout(ssrc: 8)?.encodedOpus == opus)
        await pipeline.removeReceiveStream(ssrc: 8)

        try await pipeline.registerReceiveStream(ssrc: 7)
        await #expect(throws: VoiceCryptoError.replayedPacket) { try await pipeline.receive(a) }
        await pipeline.removeReceiveStream(ssrc: 7)
        try await pipeline.registerReceiveStream(ssrc: 9)
        await #expect(throws: VoiceCryptoError.receiveStreamLimit) { try await pipeline.receive(c) }
        #expect(await pipeline.snapshot().receiveStreamCount == 1)
        #expect(await pipeline.snapshot().receivedPackets == 2)
        await pipeline.close()
        await transport.close(); await sender.close(); await receiver.close()
    }

    /// Removing/replacing a registration during E2EE cannot restore stale receive history.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func suspendedReceiveCannotRecreateStream() async throws {
        let started = TestBarrier()
        let release = TestBarrier()
        let clock = ManualClock()
        let transform = PipelineTransform(started: started, release: release, gatesOpening: true)
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: transform)
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7)
        let packet = try await wire(opus: Data([0xF8, 0xFF, 0xFE]), ssrc: 7, sequence: 0, cipher: cipher())
        let receiving = Task { try await pipeline.receive(packet) }
        try await started.wait()
        await #expect(throws: VoiceMediaPipelineError.concurrentReceive) { try await pipeline.receive(packet) }
        await pipeline.removeReceiveStream(ssrc: 7)
        try await pipeline.registerReceiveStream(ssrc: 7)
        release.open()
        await #expect(throws: VoiceMediaPipelineError.staleOperation) { try await receiving.value }
        #expect(await pipeline.snapshot().receiveStreamCount == 1)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
    }

    /// Sink backpressure allows receive work and fails overlapping playout without queuing tasks.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func boundedSinkConcurrencyAndRemoval() async throws {
        let started = TestBarrier()
        let release = TestBarrier()
        let playback = PipelineSink(started: started, release: release)
        let recording = try PCMFrameQueue()
        let clock = ManualClock()
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7, nextSequence: 0, playback: playback, recording: recording)
        let first = Task { try await pipeline.playout(ssrc: 7) }
        try await started.wait()
        await #expect(throws: VoiceMediaPipelineError.concurrentPlayout) { try await pipeline.playout(ssrc: 7) }
        let packet = try await wire(opus: Data([0xF8, 0xFF, 0xFE]), ssrc: 7, sequence: 1, cipher: cipher())
        try await pipeline.receive(packet)
        #expect(await pipeline.snapshot().bufferedBytes == 15)
        await pipeline.removeReceiveStream(ssrc: 7)
        release.open()
        await #expect(throws: VoiceMediaPipelineError.staleOperation) { try await first.value }
        #expect(try await recording.read() == nil)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
    }

    /// Idle PLC retains RTP sequence across DTX, accepts later losses and respects timestamp wrap.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func receiveDTXAndTimestampWrap() async throws {
        let clock = ManualClock()
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7)
        let sender = try cipher()
        let silence = Data([0xF8, 0xFF, 0xFE])
        let origin = UInt32.max - 959
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: .max,
                                        timestamp: origin, cipher: sender))
        #expect(try await pipeline.playout(ssrc: 7)?.sequence == .max)
        for _ in 0..<3 {
            let idle = try #require(try await pipeline.playout(ssrc: 7))
            #expect(idle.concealed && idle.sequence == 0)
        }
        // Three suppressed intervals consumed media time but no RTP sequence.
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 0,
                                        timestamp: 2_880, cipher: sender))
        let refresh = try #require(try await pipeline.playout(ssrc: 7))
        #expect(!refresh.concealed && refresh.sequence == 0)
        _ = try await pipeline.playout(ssrc: 7)
        // A transmitted packet was lost; the returning sequence can advance after idle PLC.
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 2,
                                        timestamp: 4_800, cipher: sender))
        let afterLoss = try #require(try await pipeline.playout(ssrc: 7))
        #expect(!afterLoss.concealed && afterLoss.sequence == 2)
        // Authenticated packets whose media interval already played remain late.
        let late = try await wire(opus: silence, ssrc: 7, sequence: 1, timestamp: 3_840, cipher: sender)
        await #expect(throws: VoicePacketError.duplicateOrLate) { try await pipeline.receive(late) }
    }

    /// Empty PLC retains the whole reversed arrival batch until playout, including both RTP wraps.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [UInt16(27), UInt16.max - 2], [UInt32(0), UInt32.max - 1_919])
    func emptyPLCThenReversedBatchPreservesDuePackets(sequence: UInt16, timestamp: UInt32) async throws {
        let clock = ManualClock()
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7, capacity: 4, maximumBytes: 30)
        let sender = try cipher(), silence = Data([0xF8, 0xFF, 0xFE])
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: sequence,
            timestamp: timestamp, cipher: sender))
        #expect(try await pipeline.playout(ssrc: 7)?.sequence == sequence)
        let loss = try #require(try await pipeline.playout(ssrc: 7))
        #expect(loss.concealed && loss.sequence == sequence &+ 1 && loss.pcm.frameCount == 960)
        // The lost next packet consumed media time. The still-due packet and its successor
        // arrive together, later first, reproducing the measured tick-30 impairment failure.
        let earlier = try await wire(opus: silence, ssrc: 7, sequence: sequence &+ 2,
            timestamp: timestamp &+ 1_920, cipher: sender)
        let later = try await wire(opus: silence, ssrc: 7, sequence: sequence &+ 3,
            timestamp: timestamp &+ 2_880, cipher: sender)
        try await pipeline.receive(later)
        try await pipeline.receive(earlier)
        #expect(await pipeline.snapshot().bufferedBytes == 30)
        let first = try #require(try await pipeline.playout(ssrc: 7))
        let second = try #require(try await pipeline.playout(ssrc: 7))
        #expect(!first.concealed && first.sequence == sequence &+ 2 && first.encodedOpus == silence)
        #expect(!second.concealed && second.sequence == sequence &+ 3 && second.encodedOpus == silence)
        #expect(first.pcm.frameCount == 960 && second.pcm.frameCount == 960)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
        let alreadyConcealed = try await wire(opus: silence, ssrc: 7, sequence: sequence &+ 1,
            timestamp: timestamp &+ 960, cipher: sender)
        await #expect(throws: VoicePacketError.duplicateOrLate) { try await pipeline.receive(alreadyConcealed) }
        let next = try await wire(opus: silence, ssrc: 7, sequence: sequence &+ 4,
            timestamp: timestamp &+ 3_840, cipher: sender)
        try await pipeline.receive(next)
        #expect(try await pipeline.playout(ssrc: 7)?.concealed == false)
        #expect(await pipeline.snapshot().concealedPackets == 1)
        await pipeline.close()
        await sender.close()
    }

    /// Future arrivals after idle PLC cannot reject an earlier sequence while its timestamp is still due.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func futurePostPLCPacketDoesNotReanchorBeforeDue() async throws {
        let pipeline = try makePipeline(clock: ManualClock(), transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7)
        let sender = try cipher(), silence = Data([0xF8, 0xFF, 0xFE])
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 0, timestamp: 0, cipher: sender))
        _ = try await pipeline.playout(ssrc: 7)
        _ = try await pipeline.playout(ssrc: 7)
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 3, timestamp: 3_840, cipher: sender))
        let gap = try #require(try await pipeline.playout(ssrc: 7))
        #expect(gap.concealed && gap.pcm.frameCount == 960)
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 2, timestamp: 2_880, cipher: sender))
        #expect(try await pipeline.playout(ssrc: 7)?.sequence == 2)
        let future = try #require(try await pipeline.playout(ssrc: 7))
        #expect(future.sequence == 3 && !future.concealed)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
        await pipeline.close()
        await sender.close()
    }

    /// Long already-concealed losses still resume, while the returning batch obeys finite packet/byte bounds.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func longPostPLCLossRetainsBoundedResumption() async throws {
        let pipeline = try makePipeline(clock: ManualClock(), transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7, capacity: 2, maximumBytes: 45)
        let sender = try cipher(), silence = Data([0xF8, 0xFF, 0xFE])
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 0, timestamp: 0, cipher: sender))
        _ = try await pipeline.playout(ssrc: 7)
        for _ in 0..<65 { _ = try await pipeline.playout(ssrc: 7) }
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 67, timestamp: 67 * 960, cipher: sender))
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 66, timestamp: 66 * 960, cipher: sender))
        let tooWide = try await wire(opus: silence, ssrc: 7, sequence: 68, timestamp: 68 * 960, cipher: sender)
        await #expect(throws: VoicePacketError.capacityExceeded) { try await pipeline.receive(tooWide) }
        #expect(await pipeline.snapshot().bufferedBytes == 30)
        let resumed = try #require(try await pipeline.playout(ssrc: 7))
        let following = try #require(try await pipeline.playout(ssrc: 7))
        #expect(!resumed.concealed && resumed.sequence == 66)
        #expect(!following.concealed && following.sequence == 67)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
        #expect(await pipeline.snapshot().concealedPackets == 65)
        await pipeline.close()
        await sender.close()
    }

    /// A future DTX refresh waits in jitter while bounded PLC fills its timestamp gap.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func futureTimestampDoesNotPlayEarly() async throws {
        let clock = ManualClock()
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7)
        let sender = try cipher()
        let silence = Data([0xF8, 0xFF, 0xFE])
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 0, timestamp: 0, cipher: sender))
        _ = try await pipeline.playout(ssrc: 7)
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 1, timestamp: 2_040, cipher: sender))
        let fullGap = try #require(try await pipeline.playout(ssrc: 7))
        let shortGap = try #require(try await pipeline.playout(ssrc: 7))
        let refresh = try #require(try await pipeline.playout(ssrc: 7))
        #expect(fullGap.concealed && fullGap.pcm.frameCount == 960)
        #expect(shortGap.concealed && shortGap.pcm.frameCount == 120)
        #expect(!refresh.concealed && refresh.sequence == 1)
        #expect(await pipeline.snapshot().bufferedBytes == 0)
    }

    /// Authenticated wrong types, invalid timestamps and inner failures never enter decoder queues.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func malformedAndInnerAuthenticationAdmission() async throws {
        let clock = ManualClock()
        let transform = PipelineTransform()
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: transform)
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7)
        let sender = try cipher()
        let silence = Data([0xF8, 0xFF, 0xFE])
        let wrongType = try await wire(opus: silence, ssrc: 7, sequence: 0, payloadType: 119, cipher: sender)
        await #expect(throws: VoiceMediaPipelineError.unexpectedPayloadType) { try await pipeline.receive(wrongType) }
        await transform.setFailing(true)
        let rejected = try await wire(opus: silence, ssrc: 7, sequence: 0, cipher: sender)
        await #expect(throws: PipelineFixtureError.transform) { try await pipeline.receive(rejected) }
        await transform.setFailing(false)
        await #expect(throws: VoiceCryptoError.replayedPacket) { try await pipeline.receive(rejected) }
        try await pipeline.receive(wire(opus: silence, ssrc: 7, sequence: 0, cipher: sender))
        _ = try await pipeline.playout(ssrc: 7)
        let badTimestamp = try await wire(opus: silence, ssrc: 7, sequence: 1, timestamp: 961, cipher: sender)
        await #expect(throws: VoicePacketError.malformedPacket) { try await pipeline.receive(badTimestamp) }
        #expect(await pipeline.snapshot().bufferedBytes == 0)
        #expect(await pipeline.snapshot().receivedPackets == 1)
    }

    /// Sink failure consumes a decoded packet once and releases its queue accounting before throwing.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func failedSinkConsumesSlot() async throws {
        let clock = ManualClock()
        let playback = try PCMFrameQueue()
        await playback.finish()
        let pipeline = try makePipeline(clock: clock, transport: PipelineDatagrams(), transformer: PipelineTransform())
        await pipeline.setAuthorized(true)
        try await pipeline.registerReceiveStream(ssrc: 7, playback: playback)
        let packet = try await wire(opus: Data([0xF8, 0xFF, 0xFE]), ssrc: 7, sequence: 0, cipher: cipher())
        try await pipeline.receive(packet)
        await #expect(throws: MediaError.closed) { try await pipeline.playout(ssrc: 7) }
        #expect(await pipeline.snapshot().bufferedBytes == 0)
        // Retrying playout produces a new PLC interval rather than repeating packet delivery.
        await #expect(throws: MediaError.closed) { try await pipeline.playout(ssrc: 7) }
        #expect(await pipeline.snapshot().concealedPackets == 1)
    }

    /// Produces a fresh synthetic exact-session cipher with no network or native state.
    /// - Returns: AES256-GCM rtpsize nonce authority with the test's fixed 32-byte key.
    /// - Throws: Cipher configuration errors if the fixture's constants are invalid.
    private func cipher() throws -> VoiceTransportCipher {
        try VoiceTransportCipher(mode: .aeadAES256GCMRTPSize, key: Data(repeating: 7, count: 32))
    }

    /// Builds a pipeline whose injected peers expose every network and E2EE side effect.
    /// - Parameters:
    ///   - clock: Manually advanced pacing clock.
    ///   - transport: Recording, fail-fast synthetic datagram peer.
    ///   - transformer: Explicit fake whole-frame authenticated boundary.
    ///   - maximumReceiveStreams: Stream bound under test; default 64.
    ///   - maximumBufferedBytes: Aggregate bound under test; default four MiB.
    ///   - receiveCipher: Optional transport owner with an independent lifetime SSRC budget.
    ///   - initialSequence: Outbound rollover position under test; default zero.
    ///   - initialTimestamp: Outbound timestamp position under test; default zero.
    ///   - encoder: Optional exclusively owned fixed-format encoder; nil selects ordinary mono CELT.
    /// - Returns: Initially unauthorized local stream with SSRC seven.
    /// - Throws: Codec, cipher or pipeline configuration errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func makePipeline(clock: ManualClock, transport: PipelineDatagrams,
                              transformer: PipelineTransform, maximumReceiveStreams: Int = 64,
                              maximumBufferedBytes: Int = 4_194_304, receiveCipher: VoiceTransportCipher? = nil,
                              initialSequence: UInt16 = 0,
                              initialTimestamp: UInt32 = 0, encoder: (any OpusPCMEncoding)? = nil) throws -> VoiceMediaPipeline<ManualClock> {
        try VoiceMediaPipeline(clock: clock, transport: transport, peer: peer, cipher: receiveCipher ?? cipher(),
                               transformer: transformer, ssrc: 7, encoder: encoder ?? OpusAudioEncoder(),
                               maximumReceiveStreams: maximumReceiveStreams,
                               maximumBufferedBytes: maximumBufferedBytes, initialSequence: initialSequence,
                               initialTimestamp: initialTimestamp)
    }

    /// Creates one exact twenty-millisecond normalized mono 48kHz silence block.
    /// - Returns: 960 zero sample frames, with no device or timestamp dependency.
    /// - Throws: PCM format/buffer errors if the fixture's constants are invalid.
    private func pcm() throws -> PCMBuffer {
        try PCMBuffer(format: PCMFormat(sampleRate: 48_000, channelCount: 1),
                      samples: Array(repeating: 0, count: 960))
    }

    /// Sends one twenty-millisecond test slot through the selected production source path.
    /// - Parameters:
    ///   - pipeline: Authorized finite media owner whose transport records send observations.
    ///   - encoded: True supplies complete Opus silence; false encodes normalized PCM silence.
    ///   - clock: Same manual timing source injected into the pipeline.
    /// - Throws: Production pacing/admission/codec/transport errors; PCM must transmit once.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    private func sendFrame(_ pipeline: VoiceMediaPipeline<ManualClock>, encoded: Bool,
                           clock: ManualClock) async throws {
        if encoded {
            try await pipeline.sendOpus(Data([0xF8, 0xFF, 0xFE]), context: TransportContext(clock: clock))
        } else {
            #expect(try await pipeline.send(pcm(), context: TransportContext(clock: clock)))
        }
    }

    /// Wraps a synthetic E2EE packet using real transport AEAD with a fresh nonce reservation.
    /// - Parameters:
    ///   - opus: Complete packet, used for valid silence or malformed-codec fixtures.
    ///   - ssrc: Trusted/untrusted stream registration under test.
    ///   - sequence: RTP sequence under test; timestamp uses its fixed twenty-millisecond slot.
    ///   - timestamp: Explicit RTP timing fixture, or nil to use sequence times 960.
    ///   - payloadType: Negotiated type or malformed-type fixture; default Opus 120.
    ///   - cipher: Shared sending authority; repeated calls never reset its nonce.
    /// - Returns: One complete encrypted packet from the expected peer.
    /// - Throws: RTP validation or real AEAD errors.
    private func wire(opus: Data, ssrc: UInt32, sequence: UInt16, timestamp: UInt32? = nil, payloadType: UInt8 = 120,
                      cipher: VoiceTransportCipher) async throws -> Datagram {
        let packet = try RTPPacket(payloadType: payloadType, sequence: sequence, timestamp: timestamp ?? UInt32(sequence) * 960,
                                   ssrc: ssrc, payload: Data([0xD1]) + opus)
        let bytes = packet.serialized()
        let header = Data(bytes.prefix(12))
        let sealed = try await cipher.seal(payload: Data(bytes.dropFirst(12)), authenticatedHeader: header)
        return Datagram(bytes: header + sealed, peer: peer)
    }

    /// Exact synthetic peer shared by recorded outbound packets and injected inbound packets.
    private var peer: DatagramAddress { DatagramAddress(host: "127.0.0.1", port: 5000) }
}

private enum PipelineFixtureError: Error { case transform, transport }

/// Independent lock-protected invocation evidence for an exclusively owned test codec.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private final class PipelineEncoderState: Sendable {
    /// Successful fake encodes and idempotent pipeline-close reset invocations.
    let counts = Mutex((encoded: 0, reset: 0))
}

/// Fixed result encoder exercising external ownership and rejected contract violations.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private struct PipelinePacketEncoder: OpusPCMEncoding {
    /// Declared fixed input/packet channel geometry, altered only by the malicious test mode.
    var channelCount = 1
    /// Declared fixed 48-kHz samples per channel, altered only by the malicious test mode.
    var frameSampleCount = 960
    /// Synthetic complete packet or rejected output returned to the real pipeline.
    let output: OpusAudioEncodedPacket
    /// Lock-protected observation with no PCM or codec history.
    let state: PipelineEncoderState
    /// Deliberately violates the immutable format contract during the next encode.
    var changesGeometry = false

    /// Records one synchronous invocation and returns the deliberately configured fixture.
    /// - Parameter samples: Already normalized fixed-duration PCM admitted by the real pipeline.
    /// - Returns: The test's immutable valid or invalid encoded result.
    mutating func encode(_ samples: [Float]) throws -> OpusAudioEncodedPacket {
        state.counts.withLock { $0.encoded += 1 }
        if changesGeometry { frameSampleCount = 480 }
        return output
    }

    /// Records exclusive owner cleanup without retaining media or starting tasks.
    mutating func reset() { state.counts.withLock { $0.reset += 1 } }
}

/// Observes actual sleep/send entry so regressions fail without depending on task start order.
private enum PipelinePacingEvent: Sendable, Equatable { case sleep, sent }

/// Explicit test-only framing; production never installs an automatic plaintext transform.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor PipelineTransform: VoiceFrameTransformer {
    var sealed: [Data] = []
    var opened: [Data] = []
    private var failing = false
    private let started: TestBarrier?
    private let release: TestBarrier?
    private let gatesOpening: Bool

    /// Stores optional deterministic suspension gates without spawning tasks.
    /// - Parameters:
    ///   - started: Opened after a seal begins; nil omits this notification.
    ///   - release: Seal waits here when supplied; nil makes sealing immediate.
    ///   - gatesOpening: True applies gates to open instead of seal; default false.
    init(started: TestBarrier? = nil, release: TestBarrier? = nil, gatesOpening: Bool = false) {
        self.started = started
        self.release = release
        self.gatesOpening = gatesOpening
    }

    /// Toggles a fixture failure at the exact E2EE boundary.
    /// - Parameter value: True makes subsequent seal/open calls fail before transformation.
    func setFailing(_ value: Bool) { failing = value }

    /// Records complete codec packets and adds an unmistakable test-only marker.
    /// - Parameters:
    ///   - opus: Complete codec packet; retained only in this finite test fixture.
    ///   - ssrc: Ignored test stream; production adapters validate participant identity.
    /// - Returns: Marker byte followed by unchanged codec bytes.
    /// - Throws: Scripted failure or gate cancellation.
    func seal(_ opus: Data, ssrc: UInt32) async throws -> Data {
        guard !failing else { throw PipelineFixtureError.transform }
        if !gatesOpening {
            started?.open()
            if let release { try await release.wait() }
        }
        sealed.append(opus)
        return Data([0xD1]) + opus
    }

    /// Verifies the test-only marker and records successful whole-frame opens.
    /// - Parameters:
    ///   - frame: Marker-prefixed complete packet.
    ///   - ssrc: Ignored fixture stream identity.
    /// - Returns: Complete ordinary Opus packet with the marker removed.
    /// - Throws: Scripted failure or a missing marker; plaintext never passes implicitly.
    func open(_ frame: Data, ssrc: UInt32) async throws -> Data {
        guard !failing, frame.first == 0xD1 else { throw PipelineFixtureError.transform }
        if gatesOpening {
            started?.open()
            if let release { try await release.wait() }
        }
        opened.append(frame)
        return Data(frame.dropFirst())
    }
}

/// A bounded one-call PCM fixture used to expose playout suspension and removal races.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor PipelineSink: PCMSink {
    private let started: TestBarrier
    private let release: TestBarrier

    /// Stores caller-controlled admission and release gates without starting work.
    /// - Parameters:
    ///   - started: Opened after write enters the sink.
    ///   - release: Awaited before completing the write.
    init(started: TestBarrier, release: TestBarrier) {
        self.started = started
        self.release = release
    }

    /// Holds one caller's PCM transfer until deterministic release.
    /// - Parameter buffer: Ignored immutable PCM; the pipeline owns the bounded value.
    /// - Throws: Cancellation while waiting for release.
    func write(_ buffer: PCMBuffer) async throws {
        started.open()
        try await release.wait()
    }
}

/// A single-test synthetic UDP peer which records exactly once and never opens a socket.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private actor PipelineDatagrams: DatagramTransport {
    var packets: [Datagram] = []
    var closed = false
    var attempts = 0
    private var failing = false
    private let onSend: @Sendable () -> Void
    /// Optional deterministic notification after the synthetic write has been accepted.
    private let started: TestBarrier?
    /// Optional deterministic completion gate, modeling an already executing UDP call.
    private let release: TestBarrier?

    /// Creates an inert recording peer with an optional synchronous send-observation hook.
    /// - Parameters:
    ///   - onSend: Invoked after a successful recorded send; must not block. The
    ///     default performs no work. Tests use a finite stream to observe pacing order.
    ///   - started: Optional notification after a write is recorded and before completion suspension.
    ///   - release: Optional completion gate; nil makes accepted writes finish immediately.
    init(onSend: @escaping @Sendable () -> Void = {}, started: TestBarrier? = nil, release: TestBarrier? = nil) {
        self.onSend = onSend
        self.started = started
        self.release = release
    }

    /// Toggles a deterministic send failure with an observable attempt count.
    /// - Parameter value: True makes sends throw after counting one attempt.
    func setFailing(_ value: Bool) { failing = value }

    /// Records a complete send once after checking cancellation and the inclusive deadline.
    /// - Parameters:
    ///   - datagram: Complete encrypted packet to record.
    ///   - context: Caller-owned clock and cancellation/deadline policy.
    /// - Throws: Expiration, cancellation, closed state or a scripted ambiguous send failure.
    func sendDatagram<C: Clock>(_ datagram: Datagram, context: TransportContext<C>) async throws where C.Duration == Duration {
        try context.check()
        guard !closed else { throw TransportFailure.closed }
        attempts += 1
        guard !failing else { throw PipelineFixtureError.transport }
        packets.append(datagram)
        started?.open()
        if let release { try await release.wait() }
        onSend()
    }

    /// Returns immediate EOF; inbound pipeline tests inject owned datagrams explicitly.
    /// - Parameter context: Checked deadline/cancellation policy.
    /// - Returns: Nil without storing waiters or creating read tasks.
    /// - Throws: Expiration or cancellation.
    func receiveDatagram<C: Clock>(context: TransportContext<C>) throws -> Datagram? where C.Duration == Duration {
        try context.check()
        return nil
    }

    /// Marks this fixture closed; pipeline close deliberately leaves caller-owned peers open.
    func close() { closed = true }
}
