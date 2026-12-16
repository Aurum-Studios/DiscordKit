// File: Sources/DiscordGateway/EventHandlers.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordTransport
import Foundation

/// Validated scheduling bounds for one supervised handler run.
public struct GatewayEventHandlerConfiguration: Sendable {
    public let maximumConcurrentHandlers: Int
    public let maximumRetainedEvents: Int
    public let maximumRetainedBytes: Int

    /// Validates finite task and retained event bounds before callbacks can run.
    /// - Parameters:
    ///   - maximumConcurrentHandlers: Positive maximum callback/admission tasks, default four.
    ///   - maximumRetainedEvents: Positive sum of active and locally pending events, default 128.
    ///   - maximumRetainedBytes: Positive sum of active and pending envelope bytes, default 4 MiB.
    /// - Throws: `GatewayEventDeliveryFailure.invalidConfiguration` for nonpositive limits.
    public init(maximumConcurrentHandlers: Int = 4, maximumRetainedEvents: Int = 128,
                maximumRetainedBytes: Int = 4_194_304) throws {
        guard maximumConcurrentHandlers > 0, maximumRetainedEvents > 0, maximumRetainedBytes > 0 else {
            throw GatewayEventDeliveryFailure.invalidConfiguration
        }
        self.maximumConcurrentHandlers = maximumConcurrentHandlers
        self.maximumRetainedEvents = maximumRetainedEvents
        self.maximumRetainedBytes = maximumRetainedBytes
    }
}

/// Nonsecret aggregate callback/admission usage for a shared handler authority.
public struct GatewayHandlerAuthoritySnapshot: Sendable {
    public let activeHandlers: Int
    public let waitingHandlers: Int
    /// Definitive `acquire` capacity refusals, excluding nonblocking `tryAcquire` misses.
    public let refusedHandlers: UInt64
}

/// FIFO process-local callback authority shared across independently supervised clients.
///
/// Both active callbacks and queued permit requests are bounded. Cancelling a queued request
/// removes its continuation; a callback that already acquired a permit releases it after returning
/// or throwing. This authority does not execute user code or impose callback deadlines.
/// FIFO handoff releases consumed continuation slots immediately and compacts an amortized prefix;
/// cancellation retains its bounded identity search and never changes the remaining admission order.
public actor GatewayHandlerAuthority {
    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Void, any Error>
    }

    private let maximumActiveHandlers: Int
    private let maximumWaitingHandlers: Int
    private var activeHandlers = 0
    private var refusedHandlers: UInt64 = 0
    /// Optional slots let handoff release the oldest continuation without shifting every live waiter.
    private var waiters: [Waiter?] = []
    /// Slots before this index are nil; the suffix contains only live FIFO requests.
    private var waiterHead = 0
    /// Exact live continuation count, excluding the bounded consumed prefix.
    private var waitingCount: Int { waiters.count - waiterHead }

    /// Validates aggregate callback and queued-admission limits without starting tasks.
    /// - Parameters:
    ///   - maximumActiveHandlers: Positive simultaneous callbacks across all adopting dispatchers.
    ///   - maximumWaitingHandlers: Nonnegative FIFO permit-waiter cap; zero rejects excess immediately.
    /// - Throws: `GatewayEventDeliveryFailure.invalidConfiguration` for invalid limits.
    public init(maximumActiveHandlers: Int, maximumWaitingHandlers: Int = 128) throws {
        guard maximumActiveHandlers > 0, maximumWaitingHandlers >= 0 else {
            throw GatewayEventDeliveryFailure.invalidConfiguration
        }
        self.maximumActiveHandlers = maximumActiveHandlers
        self.maximumWaitingHandlers = maximumWaitingHandlers
    }

    /// Reports active callback permits and bounded admission waiters atomically.
    /// - Returns: Counters shared across all dispatchers using this authority.
    public func snapshot() -> GatewayHandlerAuthoritySnapshot {
        GatewayHandlerAuthoritySnapshot(activeHandlers: activeHandlers, waitingHandlers: waitingCount,
            refusedHandlers: refusedHandlers)
    }

    /// Acquires one aggregate callback permit with cancellation-safe FIFO waiting.
    /// - Parameter id: Fresh invocation identity used to remove only its own cancelled waiter.
    /// - Throws: Cancellation or `handlerCapacityExceeded` when the bounded waiting list is full.
    fileprivate func acquire(_ id: UUID) async throws {
        try Task.checkCancellation()
        if activeHandlers < maximumActiveHandlers {
            activeHandlers += 1
            return
        }
        guard waitingCount < maximumWaitingHandlers else {
            if refusedHandlers < UInt64.max { refusedHandlers += 1 }
            throw GatewayEventDeliveryFailure.handlerCapacityExceeded
        }
        try await withCheckedThrowingContinuation { continuation in
            waiters.append(Waiter(id: id, continuation: continuation))
        }
    }

    /// Takes one immediately available permit without joining or overtaking the shared FIFO.
    /// - Returns: Whether the caller owns a permit and must release it after its callback joins.
    fileprivate func tryAcquire() -> Bool {
        guard !Task.isCancelled, waitingCount == 0, activeHandlers < maximumActiveHandlers else { return false }
        activeHandlers += 1
        return true
    }

    /// Releases one owned permit, transferring it to the oldest live admission waiter if present.
    /// The dispatcher calls this exactly once after every successful acquire, even on user failure.
    fileprivate func release() {
        guard waiterHead < waiters.count else { activeHandlers -= 1; return }
        let waiter = waiters[waiterHead]
        waiters[waiterHead] = nil
        waiterHead += 1
        compactWaiters()
        waiter?.continuation.resume()
    }

    /// Removes a cancelled admission waiter without recalling a callback's already granted permit.
    /// - Parameter id: Invocation identity; stale or already granted identifiers are harmless.
    fileprivate func cancel(_ id: UUID) {
        guard let index = waiters[waiterHead...].firstIndex(where: { $0?.id == id }) else { return }
        let waiter = waiters.remove(at: index)
        compactWaiters()
        waiter?.continuation.resume(throwing: CancellationError())
    }

    /// Reclaims empty storage or an amortized consumed prefix without retaining granted continuations.
    /// With live requests, the prefix is smaller than 64 slots or the live suffix; total slot count
    /// therefore remains below twice the live count plus 64. The array may retain its bounded
    /// allocation highwater after draining; cleared slots retain no continuation. No eager allocation
    /// uses the configured cap.
    /// Cancellation may shrink the suffix, so it applies this same bound before returning.
    private func compactWaiters() {
        if waiterHead == waiters.count {
            waiters.removeAll(keepingCapacity: true)
            waiterHead = 0
        } else if waiterHead >= 64, waiterHead >= waitingCount {
            waiters.removeFirst(waiterHead)
            waiterHead = 0
        }
    }
}

/// Package-only overflow behavior for a trusted subscription. The dispatcher owns one refusal child
/// in the existing retention budget. It never queues a refusal or sends the event to a normal handler.
package struct GatewayEventHandlerOverload: Sendable {
    /// Checks whether a received event can take the refusal path after immediate normal admission fails.
    fileprivate let isEligible: @Sendable (GatewayEvent) throws -> Bool
    /// Performs one refusal, including any cancellation cleanup, from its structured child.
    fileprivate let refuse: @Sendable (GatewayEvent) async throws -> Void
    /// Observes an eligible event discarded because the refusal child is still owned.
    fileprivate let drop: @Sendable (GatewayEvent) -> Void

    /// Supplies bounded trusted overflow behavior without starting work or claiming a shared permit.
    /// - Parameters:
    ///   - isEligible: Synchronous trusted event check. Throws to terminate the run on invalid input.
    ///   - refuse: Cancellation-cooperative callback for one selected event. Its failure joins the run.
    ///   - drop: Prompt synchronous observer. The supplied event will never run as a callback.
    package init(isEligible: @escaping @Sendable (GatewayEvent) throws -> Bool,
                 refuse: @escaping @Sendable (GatewayEvent) async throws -> Void,
                 drop: @escaping @Sendable (GatewayEvent) -> Void) {
        self.isEligible = isEligible
        self.refuse = refuse
        self.drop = drop
    }
}

/// Fixed admission reasons used only by the package's trusted deadline dispatcher.
package enum GatewayEventHandlerDeadlineReason: Sendable, Equatable {
    /// Earlier projection has not published its public copy.
    case predecessorIncomplete
    /// A normal callback still owns this complete shard identity.
    case serialShardOccupied
    /// Local normal callback tasks are fully occupied.
    case localHandlersFull
    /// FIFO-aware shared permits are unavailable without waiting.
    case sharedHandlersFull
    /// Exact command router admission is full.
    case routerFull
    /// Initial-only normal response credits are full.
    case initialHandlersFull
    /// Dispatcher-retained input count or bytes cannot hold another event.
    case retainedCapacity
    /// Original pending response window has elapsed.
    case expiredBeforeExecution
    /// Socket or client-run capability has been invalidated.
    case invalidGeneration
    /// Interaction family cannot receive a generic command refusal.
    case unsupportedRefusal
}

/// One preflight choice made before reserving normal dispatcher capacity.
package enum GatewayEventHandlerPreflight: Sendable {
    /// Trusted input can attempt normal local/shared admission.
    case normal
    /// Supported command should use one private refusal child.
    case refuse(GatewayEventHandlerDeadlineReason)
    /// No callback is safe or bounded for this input.
    case unserved(GatewayEventHandlerDeadlineReason)
}

/// Package-only hooks for trusted, nonqueuing interaction admission.
/// Handler admission can decline before any application effect; a refusal owns one separate child.
package struct GatewayEventHandlerDeadline: Sendable {
    /// Asynchronous, finite trust and receipt check before local scheduling.
    package let preflight: @Sendable (GatewayEvent) async throws -> GatewayEventHandlerPreflight
    /// Normal callback after local/shared ownership; a reason declines before effects.
    package let handle: @Sendable (GatewayEvent) async throws -> GatewayEventHandlerDeadlineReason?
    /// One joined private callback outside normal handler capacity.
    package let refuse: @Sendable (GatewayEvent, GatewayEventHandlerDeadlineReason) async throws -> Void
    /// Prompt outcome when no refusal task or retained input can be held.
    package let unserved: @Sendable (GatewayEventHandlerDeadlineReason) -> Void

    /// Stores bounded callbacks without starting tasks or receiving public events.
    /// - Parameters:
    ///   - preflight: Validates provenance, shape and original receipt deadline before normal admission.
    ///   - handle: Executes only after local and FIFO-aware shared admission; a returned reason declines before effects.
    ///   - refuse: Joins one busy callback outside normal handler capacity.
    ///   - unserved: Observes an interaction for which no callback can be attempted.
    package init(preflight: @escaping @Sendable (GatewayEvent) async throws -> GatewayEventHandlerPreflight,
                 handle: @escaping @Sendable (GatewayEvent) async throws -> GatewayEventHandlerDeadlineReason?,
                 refuse: @escaping @Sendable (GatewayEvent, GatewayEventHandlerDeadlineReason) async throws -> Void,
                 unserved: @escaping @Sendable (GatewayEventHandlerDeadlineReason) -> Void) {
        self.preflight = preflight
        self.handle = handle
        self.refuse = refuse
        self.unserved = unserved
    }
}

/// Structured bounded scheduling with optional serialization per complete shard identity.
///
/// By default, different shards may execute concurrently while callbacks for one complete shard
/// identity finish in subscription order. Explicitly disabling serialization admits independent
/// same-shard callbacks concurrently under the same task, retention and aggregate authority limits.
/// This opt-in provides no callback completion order; ordinary event consumers should retain ordering.
/// A finite pending queue permits other shards to progress while one callback suspends; once
/// retained bounds are reached, input pauses and the subscription's explicit overflow policy applies.
/// Callback errors propagate unchanged and cancel sibling work. Callbacks must cooperate with
/// cancellation; a callback that never returns necessarily prevents structured cleanup from finishing.
/// No callbacks, subscriptions, or tasks are created by construction.
public struct GatewayEventHandlerDispatcher: Sendable {
    /// Messages returned to the single owner of local scheduling and retention counters.
    private enum Completion: Sendable {
        /// One fetched input, or end of the owned subscription.
        case input(GatewayEvent?)
        /// A normal callback that released any shared permit and its retained payload size.
        case handled(ShardIdentity, Int)
        /// A joined refusal and its retained payload size.
        case refused(Int)
        /// A normal child released its permits before requesting a private refusal.
        case declined(GatewayEvent, GatewayEventHandlerDeadlineReason)
    }

    private let configuration: GatewayEventHandlerConfiguration
    private let authority: GatewayHandlerAuthority?
    /// Explicit observer; nil bypasses all timing reads and invocation-local timing scope.
    private let timing: OperationTiming?
    /// Independent detailed observer; nil performs no interval clock reads or callbacks.
    private let intervals: DiscordIntervalTiming?
    /// Optional prompt counter hook after exact local/shared normal admission.
    private let admissionObserver: (@Sendable () -> Void)?
    /// True preserves subscription order within each complete shard identity.
    private let serializesPerShard: Bool

    /// Preserves complete-shard callback ordering with explicit scheduling bounds and shared admission.
    /// - Parameters:
    ///   - configuration: Validated local task, retained count and retained byte limits.
    ///   - authority: Optional shared process callback limit.
    ///   - timing: Optional prompt content-free observer; nil performs no timing work.
    ///   - intervals: Optional owner-boundary intervals; disabled observation performs no interval work.
    ///   - admissionObserver: Optional prompt nonthrowing hook called after normal permits are held.
    public init(configuration: GatewayEventHandlerConfiguration, authority: GatewayHandlerAuthority? = nil,
                timing: OperationTiming? = nil, intervals: DiscordIntervalTiming? = nil,
                admissionObserver: (@Sendable () -> Void)? = nil) {
        self.init(configuration: configuration, authority: authority, serializesPerShard: true,
            timing: timing, intervals: intervals, admissionObserver: admissionObserver)
    }

    /// Stores explicit scheduling bounds and an optional shared aggregate callback authority.
    /// - Parameters:
    ///   - configuration: Validated local task, retained count, and retained byte limits.
    ///   - authority: Optional shared process limit; nil applies only the local concurrency cap.
    ///   - serializesPerShard: True by default; false permits independent same-shard callbacks to overlap
    ///     without changing task, retained-event, retained-byte or shared authority limits.
    ///   - timing: Optional synchronous observer; enabled callbacks retain only numeric clock offsets.
    ///   - intervals: Optional synchronous detailed observer shared by queue, admission and handler intervals.
    ///   - admissionObserver: Optional prompt nonthrowing hook called after normal permits are held.
    public init(configuration: GatewayEventHandlerConfiguration, authority: GatewayHandlerAuthority? = nil,
                serializesPerShard: Bool, timing: OperationTiming? = nil, intervals: DiscordIntervalTiming? = nil,
                admissionObserver: (@Sendable () -> Void)? = nil) {
        self.configuration = configuration
        self.authority = authority
        self.serializesPerShard = serializesPerShard
        self.timing = timing
        self.intervals = intervals
        self.admissionObserver = admissionObserver
    }

    /// Consumes one owned subscription until completion, cancellation, admission failure, or user error.
    ///
    /// The operation owns and awaits every input/callback child task, then explicitly cancels its
    /// subscription on every exit. Reentrant callbacks may publish or use services; input processing
    /// and hub publication never await a callback. An event larger than retained byte capacity fails
    /// closed rather than running a callback beyond the configured bound.
    /// Detailed run intervals include child joining, shared-permit release and subscription cancellation.
    /// Handler intervals cover the callback through its cleanup and stop before shared-permit release;
    /// these owner stages are distinct from any later catalog metric covering full handler ownership.
    /// Cancelled pending-queue intervals end after children join. No preceding actor residence is claimed.
    /// Begin-observer and nested observer costs remain inside enclosing intervals; legacy samples retain
    /// their existing boundaries and are emitted before detailed terminal endpoints at shared boundaries.
    /// - Parameters:
    ///   - subscription: Dedicated single-consumer sequence; do not iterate it from another task.
    ///   - handler: Sendable async callback; no actor/executor affinity is assumed. Call an actor-isolated
    ///     service explicitly when needed. A handler may throw its own observable application error.
    /// - Throws: Cancellation, subscription overflow/iteration errors, bounded handler admission failure,
    ///   or the original callback error. After an error, concurrently completed side effects are not undone.
    public func run(subscription: GatewayEventSubscription,
                    handler: @escaping @Sendable (GatewayEvent) async throws -> Void) async throws {
        try await run(subscription: subscription, overload: nil, deadline: nil, handler: handler)
    }

    /// Runs a trusted subscription with an optional refusal path that never waits for normal admission.
    /// Owned input, normal callbacks and the one permitted refusal all join before the subscription closes.
    /// - Parameters:
    ///   - subscription: Dedicated single-consumer input with externally verified provenance.
    ///   - overload: Optional trusted refusal behavior, using the same retained event and byte bounds.
    ///   - handler: Normal callback that may run only after local and shared admission.
    /// - Throws: Original scheduling, input, callback, or cancellation failure after joined cleanup.
    package func run(subscription: GatewayEventSubscription, overload: GatewayEventHandlerOverload?,
                     handler: @escaping @Sendable (GatewayEvent) async throws -> Void) async throws {
        try await run(subscription: subscription, overload: overload, deadline: nil, handler: handler)
    }

    /// Runs the dedicated trusted deadline path without enqueuing blocked interactions.
    /// - Parameters:
    ///   - subscription: Sole private event consumer.
    ///   - deadline: Closed preflight, normal execution and one-slot refusal hooks.
    /// - Throws: Terminal input, owner, callback or cancellation failure after joined children.
    package func run(subscription: GatewayEventSubscription,
                     deadline: GatewayEventHandlerDeadline) async throws {
        try await run(subscription: subscription, overload: nil, deadline: deadline, handler: { _ in })
    }

    /// Shares one bounded owner loop across legacy and deadline-aware admission.
    /// - Parameters:
    ///   - subscription: Sole owned private sequence.
    ///   - overload: Existing optional busy response behavior.
    ///   - deadline: Optional dedicated nonqueuing policy.
    ///   - handler: Legacy normal callback, unused by the deadline policy.
    /// - Throws: Joined scheduling, input or callback failure.
    private func run(subscription: GatewayEventSubscription, overload: GatewayEventHandlerOverload?,
                     deadline: GatewayEventHandlerDeadline?,
                     handler: @escaping @Sendable (GatewayEvent) async throws -> Void) async throws {
        let interval = intervals?.begin(.gatewayDispatch, stage: .operation)
        do {
            if let interval {
                try await DiscordIntervalScope.$context.withValue(interval.context) {
                    try await runOwned(subscription: subscription, overload: overload, deadline: deadline, handler: handler)
                }
            } else {
                try await runOwned(subscription: subscription, overload: overload, deadline: deadline, handler: handler)
            }
            interval?.end()
        } catch {
            interval?.end(Self.intervalOutcome(for: error))
            throw error
        }
    }

    /// Owns bounded children and subscription cleanup; its caller ends the enclosing interval after return.
    /// - Parameters:
    ///   - subscription: Sole input sequence owned by this run.
    ///   - overload: Optional immediate refusal selection for trusted input.
    ///   - handler: Callback executed under explicit admission and detailed context.
    /// - Throws: The original callback, admission, input or cancellation failure after joined cleanup.
    private func runOwned(subscription: GatewayEventSubscription, overload: GatewayEventHandlerOverload?,
                          deadline: GatewayEventHandlerDeadline?,
                          handler: @escaping @Sendable (GatewayEvent) async throws -> Void) async throws {
        let runStarted = timing?.instant()
        let runContext = DiscordIntervalScope.context
        // Pending intervals remain bounded by the existing retained-event cap and are closed after joining.
        var pendingIntervals: [DiscordInterval]? = intervals.map { _ in [] }
        DiscordLog.makeLogger("gateway.handlers").info("Gateway handler dispatcher started", metadata: ["dk.event": "gateway.handlers.started"])
        do {
            try Task.checkCancellation()
            try await withThrowingTaskGroup(of: Completion.self) { group in
                var pending: [GatewayEvent] = []
                // Allocate offsets only for explicitly enabled observation, under the same event bound.
                var pendingTiming: [Duration]? = timing.map { _ in [] }
                var active: [ShardIdentity: Int] = [:]
                var activeCount = 0
                var refusalActive = false
                var retainedEvents = 0
                var retainedBytes = 0
                var inputScheduled = false
                var inputFinished = false
                defer { group.cancelAll() }
                while true {
                    try Task.checkCancellation()
                    while activeCount < configuration.maximumConcurrentHandlers,
                          let index = pending.firstIndex(where: { !serializesPerShard || active[$0.shard] == nil }) {
                        let event = pending.remove(at: index)
                        if let timing, let enqueuedAt = pendingTiming?.remove(at: index) {
                            timing.record(.gatewayLocalQueue, since: enqueuedAt)
                        }
                        pendingIntervals?.remove(at: index).end()
                        active[event.shard, default: 0] += 1
                        activeCount += 1
                        admissionObserver?()
                        group.addTask {
                            try await invoke(event, parent: runContext, handler: handler)
                            return .handled(event.shard, event.retainedByteCount)
                        }
                    }
                    if !inputFinished, !inputScheduled,
                       deadline != nil || (retainedEvents < configuration.maximumRetainedEvents &&
                                           retainedBytes < configuration.maximumRetainedBytes) {
                        inputScheduled = true
                        group.addTask {
                            var iterator = subscription.makeAsyncIterator()
                            return .input(try await iterator.next())
                        }
                    }
                    guard let completion = try await group.next() else { break }
                    switch completion {
                    case .input(let event):
                        inputScheduled = false
                        guard let event else { inputFinished = true; continue }
                        if let deadline,
                           (retainedEvents >= configuration.maximumRetainedEvents ||
                            event.retainedByteCount > configuration.maximumRetainedBytes - retainedBytes) {
                            let reason: GatewayEventHandlerDeadlineReason
                            switch try await deadline.preflight(event) {
                            case .normal: reason = .retainedCapacity
                            case .refuse(let blocked), .unserved(let blocked): reason = blocked
                            }
                            deadline.unserved(reason)
                            continue
                        }
                        guard event.retainedByteCount <= configuration.maximumRetainedBytes - retainedBytes else {
                            DiscordLog.makeLogger("gateway.handlers").error("Gateway handler retained capacity exhausted", metadata: ["dk.event": "gateway.handlers.overflow", "dk.retained": .stringConvertible(retainedEvents)])
                            throw GatewayEventDeliveryFailure.handlerCapacityExceeded
                        }
                        retainedEvents += 1
                        retainedBytes += event.retainedByteCount
                        if let deadline {
                            switch try await deadline.preflight(event) {
                            case .unserved(let reason):
                                deadline.unserved(reason)
                                retainedEvents -= 1
                                retainedBytes -= event.retainedByteCount
                                continue
                            case .refuse(let reason):
                                scheduleDeadlineRefusal(event, reason: reason, policy: deadline, group: &group,
                                    active: &refusalActive, retainedEvents: &retainedEvents, retainedBytes: &retainedBytes)
                                continue
                            case .normal: break
                            }
                            let blocked: GatewayEventHandlerDeadlineReason?
                            if serializesPerShard && active[event.shard] != nil {
                                blocked = .serialShardOccupied
                            } else if activeCount >= configuration.maximumConcurrentHandlers {
                                blocked = .localHandlersFull
                            } else if !(await tryImmediateSharedAdmission(parent: runContext)) {
                                blocked = .sharedHandlersFull
                            } else { blocked = nil }
                            if let blocked {
                                scheduleDeadlineRefusal(event, reason: blocked, policy: deadline, group: &group,
                                    active: &refusalActive, retainedEvents: &retainedEvents, retainedBytes: &retainedBytes)
                                continue
                            }
                            active[event.shard, default: 0] += 1
                            activeCount += 1
                            admissionObserver?()
                            group.addTask {
                                let refusal = try await invokeDeadline(event, parent: runContext, policy: deadline)
                                if let refusal { return .declined(event, refusal) }
                                return .handled(event.shard, event.retainedByteCount)
                            }
                            continue
                        }
                        if let overload {
                            try Task.checkCancellation()
                            // The scheduling loop above already promoted older eligible entries.
                            // Claim a shared permit atomically before handing normal ownership to a child.
                            if activeCount < configuration.maximumConcurrentHandlers,
                               !serializesPerShard || active[event.shard] == nil,
                               await tryImmediateSharedAdmission(parent: runContext) {
                                active[event.shard, default: 0] += 1
                                activeCount += 1
                                admissionObserver?()
                                group.addTask {
                                    try await invoke(event, parent: runContext, sharedPermitAlreadyHeld: true, handler: handler)
                                    return .handled(event.shard, event.retainedByteCount)
                                }
                                continue
                            }
                            try Task.checkCancellation()
                            if try overload.isEligible(event) {
                                if refusalActive {
                                    overload.drop(event)
                                    retainedEvents -= 1
                                    retainedBytes -= event.retainedByteCount
                                } else {
                                    refusalActive = true
                                    group.addTask {
                                        try await overload.refuse(event)
                                        return .refused(event.retainedByteCount)
                                    }
                                }
                                continue
                            }
                        }
                        pending.append(event)
                        if let timing { pendingTiming?.append(timing.instant()) }
                        if let intervals {
                            pendingIntervals?.append(intervals.begin(.gatewayDispatch, stage: .localQueue, parent: runContext))
                        }
                    case .handled(let shard, let bytes):
                        let remaining = active[shard, default: 1] - 1
                        if remaining == 0 { active.removeValue(forKey: shard) }
                        else { active[shard] = remaining }
                        activeCount -= 1
                        retainedEvents -= 1
                        retainedBytes -= bytes
                    case .refused(let bytes):
                        refusalActive = false
                        retainedEvents -= 1
                        retainedBytes -= bytes
                    case .declined(let event, let reason):
                        let remaining = active[event.shard, default: 1] - 1
                        if remaining == 0 { active.removeValue(forKey: event.shard) }
                        else { active[event.shard] = remaining }
                        activeCount -= 1
                        if let deadline {
                            scheduleDeadlineRefusal(event, reason: reason, policy: deadline, group: &group,
                                active: &refusalActive, retainedEvents: &retainedEvents, retainedBytes: &retainedBytes)
                        }
                    }
                }
            }
        } catch {
            await subscription.cancel()
            // Discarded entries never reached a handler or sink, so a sibling's uncertain mutation
            // cannot make their own local scheduling outcome uncertain.
            pendingIntervals?.forEach { $0.end(error is CancellationError ? .cancelled : .failed) }
            if let timing, let runStarted {
                timing.record(.gatewayRunJoined, since: runStarted, outcome: OperationTiming.outcome(for: error))
            }
            if error is CancellationError {
                DiscordLog.makeLogger("gateway.handlers").debug("Gateway handler dispatcher cancelled", metadata: ["dk.event": "gateway.handlers.cancelled"])
            } else {
                DiscordLog.makeLogger("gateway.handlers").error("Gateway handler dispatcher failed", metadata: ["dk.event": "gateway.handlers.failed"])
            }
            throw error
        }
        await subscription.cancel()
        if let timing, let runStarted { timing.record(.gatewayRunJoined, since: runStarted) }
        DiscordLog.makeLogger("gateway.handlers").info("Gateway handler dispatcher stopped", metadata: ["dk.event": "gateway.handlers.stopped"])
    }

    /// Schedules the one refusal child or records an unserved capacity result without normal waiters.
    /// - Parameters:
    ///   - event: Already retained private input; the child or drop path releases its count and bytes.
    ///   - reason: First normal-admission obstruction.
    ///   - policy: Package-owned prompt refusal and terminal observer hooks.
    ///   - group: Owning structured dispatcher children.
    ///   - active: Whether a refusal child is already retained.
    ///   - retainedEvents: Shared finite count to release on immediate drop.
    ///   - retainedBytes: Shared finite bytes to release on immediate drop.
    private func scheduleDeadlineRefusal(_ event: GatewayEvent, reason: GatewayEventHandlerDeadlineReason,
        policy: GatewayEventHandlerDeadline, group: inout ThrowingTaskGroup<Completion, any Error>,
        active: inout Bool, retainedEvents: inout Int, retainedBytes: inout Int) {
        if active {
            policy.unserved(reason)
            retainedEvents -= 1
            retainedBytes -= event.retainedByteCount
        } else {
            active = true
            group.addTask {
                try await policy.refuse(event, reason)
                return .refused(event.retainedByteCount)
            }
        }
    }

    /// Invokes only work with already claimed local/shared permits and releases shared ownership after cleanup.
    /// - Parameters:
    ///   - event: Private input admitted by the dispatcher.
    ///   - parent: Dispatcher interval parent for the complete callback.
    ///   - policy: Deadline policy whose normal callback may decline before application effects.
    /// - Returns: Nil after normal completion, or the first early refusal reason.
    /// - Throws: Original callback or cancellation failure after releasing the shared permit.
    private func invokeDeadline(_ event: GatewayEvent, parent: DiscordIntervalContext?,
                                policy: GatewayEventHandlerDeadline) async throws
        -> GatewayEventHandlerDeadlineReason? {
        let interval = intervals?.begin(.gatewayDispatch, stage: .handler, parent: parent)
        do {
            try Task.checkCancellation()
            let invoke: @Sendable () async throws -> GatewayEventHandlerDeadlineReason? = {
                if let timing {
                    return try await OperationTimingScope.$gatewayAdmission.withValue(timing.instant()) {
                        try await policy.handle(event)
                    }
                }
                return try await policy.handle(event)
            }
            let refusal: GatewayEventHandlerDeadlineReason?
            if let interval {
                refusal = try await DiscordIntervalScope.$context.withValue(interval.context, operation: invoke)
            } else { refusal = try await invoke() }
            if let authority { await authority.release() }
            interval?.end(refusal == nil ? .succeeded : .failed)
            return refusal
        } catch {
            if let authority { await authority.release() }
            interval?.end(Self.intervalOutcome(for: error))
            throw error
        }
    }

    /// Tries immediate aggregate admission and records the result before scheduling a callback.
    /// - Parameter parent: Owning dispatcher run context for the attempted admission interval.
    /// - Returns: Whether normal scheduling may proceed. On success with a shared authority, the caller
    ///   transfers the already granted permit directly to a child that releases it even if cancelled.
    private func tryImmediateSharedAdmission(parent: DiscordIntervalContext?) async -> Bool {
        guard let authority else { return true }
        let admissionStarted = timing?.instant()
        let interval = intervals?.begin(.gatewayDispatch, stage: .admission, parent: parent)
        let acquired = await authority.tryAcquire()
        if let timing, let admissionStarted {
            timing.record(.gatewaySharedAdmission, since: admissionStarted, outcome: acquired ? .succeeded : .failed)
        }
        interval?.end(acquired ? .succeeded : .failed)
        return acquired
    }

    /// Executes one callback under optional aggregate admission, releasing ownership on every path.
    /// - Parameters:
    ///   - event: Already counted local event retained until this method completes.
    ///   - parent: Explicit run identity carried through the child-task admission boundary.
    ///   - sharedPermitAlreadyHeld: Whether the run owner transferred a granted shared permit.
    ///   - handler: Caller-owned callback, invoked once after cancellation/admission checks.
    /// - Throws: Original user error, cancellation, or aggregate waiting-capacity failure.
    private func invoke(_ event: GatewayEvent, parent: DiscordIntervalContext?, sharedPermitAlreadyHeld: Bool = false,
                        handler: @Sendable (GatewayEvent) async throws -> Void) async throws {
        DiscordLog.makeLogger("gateway.handlers").trace("Gateway event handler requesting admission", metadata: ["dk.event": "gateway.handler.admission", "dk.shared_authority": .stringConvertible(authority != nil)])
        if let authority {
            if !sharedPermitAlreadyHeld {
                try await waitForSharedAdmission(authority, parent: parent)
            }
            do {
                try Task.checkCancellation()
                DiscordLog.makeLogger("gateway.handlers").trace("Gateway event handler invoked", metadata: ["dk.event": "gateway.handler.invoked"])
                try await admittedHandler(event, parent: parent, handler: handler)
            } catch {
                await authority.release()
                DiscordLog.makeLogger("gateway.handlers").trace("Gateway event handler failed after releasing admission", metadata: ["dk.event": "gateway.handler.failed"])
                throw error
            }
            await authority.release()
            DiscordLog.makeLogger("gateway.handlers").trace("Gateway event handler completed after releasing admission", metadata: ["dk.event": "gateway.handler.completed"])
        } else {
            try Task.checkCancellation()
            DiscordLog.makeLogger("gateway.handlers").trace("Gateway event handler invoked", metadata: ["dk.event": "gateway.handler.invoked"])
            try await admittedHandler(event, parent: parent, handler: handler)
            DiscordLog.makeLogger("gateway.handlers").trace("Gateway event handler completed", metadata: ["dk.event": "gateway.handler.completed"])
        }
    }

    /// Waits for a normal shared permit, preserving the existing FIFO and instrumentation.
    /// - Parameters:
    ///   - authority: Shared owner that transfers the permit or cancels its single waiter.
    ///   - parent: Owning run context for the queued admission interval.
    /// - Throws: Cancellation or bounded shared-capacity failure. A successful return owns one permit.
    private func waitForSharedAdmission(_ authority: GatewayHandlerAuthority,
                                        parent: DiscordIntervalContext?) async throws {
        let id = UUID()
        let admissionStarted = timing?.instant()
        let interval = intervals?.begin(.gatewayDispatch, stage: .admission, parent: parent)
        do {
            try await withTaskCancellationHandler {
                try await authority.acquire(id)
            } onCancel: {
                // A cancellation callback cannot await; the short actor hop resolves its parked
                // continuation. Successful admission belongs to the invoking child.
                Task { await authority.cancel(id) }
            }
        } catch {
            if let timing, let admissionStarted {
                timing.record(.gatewaySharedAdmission, since: admissionStarted, outcome: OperationTiming.outcome(for: error))
            }
            interval?.end(Self.intervalOutcome(for: error))
            throw error
        }
        if let timing, let admissionStarted { timing.record(.gatewaySharedAdmission, since: admissionStarted) }
        interval?.end()
    }

    /// Installs the numeric admission origin only for enabled callbacks; disabled callbacks run directly.
    /// - Parameters:
    ///   - event: Existing retained event, without any change to its receipt provenance.
    ///   - parent: Explicit run identity, independent of any authority actor task-local state.
    ///   - handler: Exactly-once callback after local and shared admission.
    /// - Throws: Original callback error or cancellation, unchanged.
    private func admittedHandler(_ event: GatewayEvent, parent: DiscordIntervalContext?,
                                 handler: @Sendable (GatewayEvent) async throws -> Void) async throws {
        let interval = intervals?.begin(.gatewayDispatch, stage: .handler, parent: parent)
        do {
            if let interval {
                try await DiscordIntervalScope.$context.withValue(interval.context) {
                    try await scopedHandler(event, handler: handler)
                }
            } else { try await scopedHandler(event, handler: handler) }
            interval?.end()
        } catch {
            interval?.end(Self.intervalOutcome(for: error))
            throw error
        }
    }

    /// Retains the existing scalar admission origin without requiring detailed observation.
    /// - Parameters:
    ///   - event: Callback input retaining its original receipt provenance.
    ///   - handler: Exactly-once callback invoked with the existing scalar scope when enabled.
    /// - Throws: Original callback failure or cancellation after callback-owned cleanup.
    private func scopedHandler(_ event: GatewayEvent,
                               handler: @Sendable (GatewayEvent) async throws -> Void) async throws {
        if let timing {
            try await OperationTimingScope.$gatewayAdmission.withValue(timing.instant()) {
                try await handler(event)
            }
        } else { try await handler(event) }
    }

    /// Converts the existing finite scalar failure classification without inspecting arbitrary error text.
    /// - Parameter error: Existing operation failure, preserved unchanged for the caller.
    /// - Returns: Matching detailed terminal outcome.
    private static func intervalOutcome(for error: any Error) -> DiscordIntervalOutcome {
        switch OperationTiming.outcome(for: error) {
        case .succeeded: .succeeded
        case .failed: .failed
        case .cancelled: .cancelled
        case .uncertain: .uncertain
        }
    }
}
