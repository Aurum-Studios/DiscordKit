// File: Sources/DiscordClient/OrderedProjectionQueue.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordGateway

/// Closed split-ingestion continuity failures; no event or resource content escapes.
package enum OrderedProjectionFailure: Error, Sendable, Equatable {
    case capacityExceeded
    case ordinalExhausted
    case projectionFailed
    case closed
}

/// One per-shard ordered transfer between trusted intake and public projection.
/// Reservations include the active projection and provisional private offer.
package actor OrderedProjectionQueue {
    /// A reserved raw event that becomes visible to projection only after private transfer.
    package struct Entry: Sendable {
        package let ordinal: UInt64
        package let event: GatewayEvent
        package var committed: Bool
    }

    private let maximumEvents: Int
    private let maximumBytes: Int
    private var entries: [Entry] = []
    private var active: Entry?
    private var retainedBytes = 0
    private var issuedOrdinal: UInt64 = 0
    private var completedOrdinal: UInt64 = 0
    private var valid = true
    private var inputFinished = false
    private let signal = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))

    /// Creates an empty bounded transfer without an iterator or task.
    /// - Parameters:
    ///   - maximumEvents: Same positive count ceiling as the owning raw shard queue.
    ///   - maximumBytes: Same positive envelope-byte ceiling as the owning raw shard queue.
    package init(maximumEvents: Int, maximumBytes: Int) {
        precondition(maximumEvents > 0 && maximumBytes > 0)
        self.maximumEvents = maximumEvents
        self.maximumBytes = maximumBytes
    }

    /// Reserves the next checked run-local ordinal and all retained bytes before private offer.
    /// - Parameter event: One event from the shard's sole raw consumer.
    /// - Returns: Its new ordinal; the entry remains invisible to projection until commit.
    /// - Throws: Closed continuity, event/byte capacity or ordinal exhaustion without partial retention.
    package func reserve(_ event: GatewayEvent) throws -> UInt64 {
        guard valid, !inputFinished else { throw OrderedProjectionFailure.closed }
        guard issuedOrdinal < UInt64.max else { throw OrderedProjectionFailure.ordinalExhausted }
        let activeCount = active == nil ? 0 : 1
        guard entries.count < maximumEvents - activeCount,
              event.retainedByteCount <= maximumBytes - retainedBytes else {
            throw OrderedProjectionFailure.capacityExceeded
        }
        issuedOrdinal += 1
        entries.append(Entry(ordinal: issuedOrdinal, event: event, committed: false))
        retainedBytes += event.retainedByteCount
        return issuedOrdinal
    }

    /// Makes one successfully transferred entry visible to the ordered projection child.
    /// - Parameter ordinal: The intake child's most recent provisional reservation.
    /// - Throws: Closed or inconsistent ownership; no public copy is published.
    package func commit(_ ordinal: UInt64) throws {
        guard valid else { throw OrderedProjectionFailure.closed }
        guard let index = entries.firstIndex(where: { $0.ordinal == ordinal }), !entries[index].committed else {
            throw OrderedProjectionFailure.closed
        }
        entries[index].committed = true
        signal.continuation.yield(())
    }

    /// Waits for the first committed item without holding the client or raw socket reader.
    /// - Returns: Next committed entry, or nil after permanent closure.
    /// - Throws: Caller cancellation; the supervisor closes and joins both children.
    package func nextCommitted() async throws -> Entry? {
        var iterator = signal.stream.makeAsyncIterator()
        while valid {
            try Task.checkCancellation()
            if active == nil, entries.first?.committed == true {
                let item = entries.removeFirst()
                active = item
                return item
            }
            if inputFinished, active == nil, entries.isEmpty { return nil }
            guard await iterator.next() != nil else { break }
        }
        try Task.checkCancellation()
        return nil
    }

    /// Releases the active entry only after ordered projection and public publication join.
    /// - Parameter ordinal: Active entry's exact run-local ordinal.
    /// - Throws: Inconsistent or closed ownership; no success is inferred after invalidation.
    package func complete(_ ordinal: UInt64) throws {
        guard valid else { throw OrderedProjectionFailure.closed }
        guard let active, active.ordinal == ordinal else { throw OrderedProjectionFailure.closed }
        retainedBytes -= active.event.retainedByteCount
        completedOrdinal = ordinal
        self.active = nil
        signal.continuation.yield(())
    }

    /// Reads the completed predecessor watermark and whether this run still admits work.
    /// - Returns: Monotonic completion and a live validity bit, never a Discord sequence.
    package func progress() -> (completed: UInt64, valid: Bool) {
        (completedOrdinal, valid)
    }

    /// Reads bounded retention for deterministic shutdown and overflow controls.
    /// - Returns: Pending plus active event count and exact envelope bytes.
    package func snapshot() -> (events: Int, bytes: Int) {
        (entries.count + (active == nil ? 0 : 1), retainedBytes)
    }

    /// Stops new intake while allowing every committed event to finish ordered publication.
    /// A later failure or Stop still uses `close` to discard unfinished work.
    package func finishInput() {
        guard valid else { return }
        inputFinished = true
        signal.continuation.yield(())
    }

    /// Invalidates private admission, discards all owned copies and wakes the projection waiter.
    /// Repeated closure is harmless; no subsequent reserve or commit can reopen the queue.
    package func close() {
        guard valid else { return }
        valid = false
        entries.removeAll()
        active = nil
        retainedBytes = 0
        signal.continuation.finish()
    }
}
