// File: Sources/DiscordClient/OrderedProjectionQueue.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordGateway

/// Closed split-ingestion continuity failures; no event or resource content escapes.
package enum OrderedProjectionFailure: Error, Sendable, Equatable {
    /// The additional per-shard count or exact envelope-byte allocation is full.
    case capacityExceeded
    /// The run cannot safely issue another monotonically increasing ordinal.
    case ordinalExhausted
    /// The injected reducer failed before the event could be publicly published.
    case projectionFailed
    /// The transfer was invalidated or used after its owning run closed.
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
    /// An active event admitted to public publication before a racing continuity close.
    private var publishingOrdinal: UInt64?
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

    /// Claims public publication only while this run still preserves continuity.
    /// A later close invalidates new claims but retains this active event until its joined publish returns.
    /// - Parameter ordinal: Exact active event reserved by the projection child.
    /// - Throws: Cancellation, closed or inconsistent transfer ownership before any public copy can be sent.
    package func beginPublication(_ ordinal: UInt64) throws {
        try Task.checkCancellation()
        guard valid, let active, active.ordinal == ordinal, publishingOrdinal == nil else {
            throw OrderedProjectionFailure.closed
        }
        publishingOrdinal = ordinal
    }

    /// Releases the active entry only after its claimed public publication joins.
    /// - Parameter ordinal: Active entry's exact run-local ordinal.
    /// - Throws: Missing publication claim, inconsistent or closed ownership; a racing close still
    ///   releases this claim's bytes before reporting failure.
    package func complete(_ ordinal: UInt64) throws {
        guard let active, active.ordinal == ordinal else { throw OrderedProjectionFailure.closed }
        guard publishingOrdinal == ordinal else { throw OrderedProjectionFailure.closed }
        retainedBytes -= active.event.retainedByteCount
        if valid { completedOrdinal = ordinal }
        self.active = nil
        publishingOrdinal = nil
        if valid { signal.continuation.yield(()) }
        else { throw OrderedProjectionFailure.closed }
    }

    /// Reads the completed predecessor watermark and whether this run still admits work.
    /// - Returns: Monotonic completion and a live validity bit, never a Discord sequence.
    package func progress() -> (completed: UInt64, valid: Bool) {
        (completedOrdinal, valid)
    }

    /// Reads bounded retention and the oldest still unprojected socket-receipt age.
    /// - Returns: Pending plus active count, exact bytes and nonnegative receipt age.
    ///   Age is nil for an empty queue or input without trusted receipt provenance.
    package func snapshot() -> (events: Int, bytes: Int, oldestAge: Duration?) {
        let age = (active?.event ?? entries.first?.event)?.elapsedSinceIngestion
        return (entries.count + (active == nil ? 0 : 1), retainedBytes,
            age.flatMap { $0 >= .zero ? $0 : nil })
    }

    /// Stops new intake while allowing every committed event to finish ordered publication.
    /// A later failure or Stop still uses `close` to discard unfinished work.
    package func finishInput() {
        guard valid else { return }
        inputFinished = true
        signal.continuation.yield(())
    }

    /// Invalidates private admission, discards unclaimed copies and wakes the projection waiter.
    /// An already claimed public copy remains charged until its projector joins publication.
    /// Repeated closure is harmless; no subsequent reserve or commit can reopen the queue.
    package func close() {
        guard valid else { return }
        valid = false
        entries.removeAll()
        if publishingOrdinal == nil { active = nil; retainedBytes = 0 }
        else { retainedBytes = active?.event.retainedByteCount ?? 0 }
        signal.continuation.finish()
    }
}
