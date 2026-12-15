// File: Sources/DiscordVoice/VoiceControlQueue.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

/// A finite arrival ledger for one Voice Gateway socket attempt.
///
/// The owner calls every method under VoiceSession actor isolation. One worker
/// claims ordinary controls in order; the sole reader may validate an ACK and
/// mark its record applied while that worker awaits UDP or backend effects.
/// An applied ACK still occupies its position and byte charge until all earlier
/// records finish, so sequence acknowledgement never skips dependent work.
struct VoiceControlQueue {
    /// One claimed control whose effect belongs to the FIFO worker.
    struct Work {
        let id: UInt64
        let frame: VoiceGatewayFrame
    }

    /// Arrival-order accounting survives dropping an applied ACK's payload.
    private struct Entry {
        let id: UInt64
        var frame: VoiceGatewayFrame?
        let sequence: UInt16?
        let bytes: Int
        var claimed: Bool
        var applied: Bool
    }

    private let maximumFrameBytes: Int
    private let maximumQueuedBytes: Int
    private var entries: [Entry] = []
    private var retainedBytes = 0
    private var nextID: UInt64 = 0
    private var closed = false

    /// Validates the four-frame aggregate budget with checked multiplication.
    /// - Parameter maximumFrameBytes: Existing complete control-frame byte cap.
    /// - Throws: `invalidConfiguration` if the derived aggregate cannot fit `Int`.
    init(maximumFrameBytes: Int) throws {
        let (budget, overflow) = maximumFrameBytes.multipliedReportingOverflow(by: 4)
        guard maximumFrameBytes > 0, !overflow else { throw VoiceControlFailure.invalidConfiguration }
        self.maximumFrameBytes = maximumFrameBytes
        maximumQueuedBytes = budget
    }

    /// Charges one parsed frame before either FIFO work or immediate ACK application.
    /// - Parameters:
    ///   - frame: Once-parsed, bounded server control from the sole socket reader.
    ///   - byteCount: Exact complete wire-message byte count, including framing.
    ///   - acknowledged: True only after the reducer validated and cleared this ACK's nonce.
    /// - Returns: Sequences in the newly complete arrival prefix, in wire order.
    /// - Throws: `controlQueueCapacityExceeded` before mutation at 32 entries,
    ///   four frame budgets, invalid byte count or checked counter overflow.
    mutating func enqueue(_ frame: VoiceGatewayFrame, byteCount: Int, acknowledged: Bool = false) throws -> [UInt16] {
        let (total, overflow) = retainedBytes.addingReportingOverflow(byteCount)
        guard !closed, byteCount > 0, byteCount <= maximumFrameBytes,
              entries.count < 32, !overflow, total <= maximumQueuedBytes,
              nextID < UInt64.max else { throw VoiceControlFailure.controlQueueCapacityExceeded }
        nextID += 1
        entries.append(Entry(id: nextID, frame: acknowledged ? nil : frame,
                             sequence: frame.sequence, bytes: byteCount,
                             claimed: false, applied: acknowledged))
        retainedBytes = total
        return drainAppliedPrefix()
    }

    /// Claims the next ordinary control once, retaining it in the active budget.
    /// - Returns: Oldest unclaimed work, or nil until the reader admits another frame.
    mutating func claimNext() -> Work? {
        guard !closed, let index = entries.firstIndex(where: { !$0.claimed && !$0.applied }),
              let frame = entries[index].frame else { return nil }
        entries[index].claimed = true
        return Work(id: entries[index].id, frame: frame)
    }

    /// Marks the worker's exact active frame applied after its awaited effect finishes.
    /// - Parameter id: Record identity returned by `claimNext()` on this same attempt.
    /// - Returns: Newly contiguous sequences in arrival order, including UInt16 wrap.
    /// - Throws: `staleGeneration` if the attempt was cleared or another record was named.
    mutating func complete(_ id: UInt64) throws -> [UInt16] {
        guard !closed, let index = entries.firstIndex(where: { $0.id == id && $0.claimed && !$0.applied }) else {
            throw VoiceControlFailure.staleGeneration
        }
        entries[index].frame = nil
        entries[index].applied = true
        return drainAppliedPrefix()
    }

    /// Reports whether the worker can claim an already admitted ordinary frame.
    var hasUnclaimedWork: Bool { !closed && entries.contains { !$0.claimed && !$0.applied } }

    /// Counts active, pending and bypassed ACK markers still blocking the prefix.
    var retainedCount: Int { entries.count }

    /// Reports exact charged wire bytes for the active and pending prefix.
    var retainedByteCount: Int { retainedBytes }

    /// Discards the entire attempt after its reader and worker have been canceled.
    /// No sequence from an unfinished record is published during closure.
    mutating func close() {
        closed = true
        entries.removeAll(keepingCapacity: false)
        retainedBytes = 0
    }

    /// Releases only the contiguous applied arrival prefix and its byte charge.
    /// - Returns: Numbered sequences to commit in order; unnumbered frames do not reset it.
    private mutating func drainAppliedPrefix() -> [UInt16] {
        var sequences: [UInt16] = []
        while entries.first?.applied == true {
            let entry = entries.removeFirst()
            retainedBytes -= entry.bytes
            if let sequence = entry.sequence { sequences.append(sequence) }
        }
        return sequences
    }
}
