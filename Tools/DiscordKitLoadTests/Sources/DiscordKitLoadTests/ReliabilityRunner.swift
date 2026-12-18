// File: Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/ReliabilityRunner.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordBenchmarkSupport
import DiscordBotDSL
import DiscordClient
import DiscordCommandDSL
import DiscordCommands
import DiscordCore
import DiscordDSL
import DiscordGateway
import DiscordHTTP
import DiscordInteractions
import DiscordLogging
import DiscordModels
import DiscordTransport
import Foundation

/// One bounded real-owner observation used by the initial offline harness control.
struct ReliabilityProbeResult: Sendable, Equatable {
    let confirmed: Int
    let callbackSends: Int
    /// Number of nonzero independently sampled owner gauges, not distinct resources.
    let retainedOwners: Int
}

/// A fixed nine-scope capacity control and one later independent major-resource recovery.
struct ReliabilityHotProbeResult: Sendable, Equatable {
    let admittedBeforeReset: Int
    let refusedBeforeReset: Int
    let peerSends: Int
    let peakPartitionOccupancy: Int
    let occupancyAfterRecovery: Int
    let recovered: Bool
    let rateResidueAfterClose: Int
}

/// One same-identity bucket migration with a refused early probe and later eligible recovery.
struct ReliabilityAliasProbeResult: Sendable, Equatable {
    let sendsBeforeReset: Int
    let earlyProbeParked: Bool
    let sendsAfterReset: Int
    let rateResidueAfterClose: Int
}

/// Two wrong typed routes refused before the bounded peer counts a physical send.
struct ReliabilityStrictPeerProbeResult: Sendable, Equatable {
    let wrongMajorRefused: Bool
    let staleTokenRefused: Bool
    let countedSends: Int
}

/// Physical queued frame ownership before and after a close of the fixed peer ring.
struct ReliabilitySocketBufferProbeResult: Sendable, Equatable {
    let framesBeforeClose: Int
    let bytesBeforeClose: Int
    let framesAfterClose: Int
    let bytesAfterClose: Int
}

/// Closed-state authority witness separate from currently active reservation counts.
struct ReliabilityRateCloseProbeResult: Sendable, Equatable {
    let beforeClose: Int
    let afterClose: Int
}

/// Same-token initial owner observed by a distinct continuation queue.
struct ReliabilitySharedRateProbeResult: Sendable, Equatable {
    let queuedWhileHeld: Bool
    let physicalEditsBeforeRelease: Int
    let physicalEditsAfterRelease: Int
    let ownersAfterClose: Int
}

/// Test-only recovery fault controls; ordinary qualification always selects normal release.
enum ReliabilityRecoveryControl: Equatable, Sendable {
    case normal, withholdRelease, sendEarly, neverPark
}

/// Exact control failure observed before any incomplete arm can be reported as successful.
enum ReliabilityRecoveryControlFailure: Error, Equatable, Sendable {
    case missingPark, heldWithoutRelease, earlyPeerSend
}

/// A finite offline runner that validates complete rounds or one real-clock duration.
/// Incomplete work retains joined partial evidence with a nonzero process exit code.
struct ReliabilityRunner: Sendable {
    private let identityProvider: @Sendable (Bool) throws -> ReliabilityIdentity
    private let durationSchedule: ReliabilityDurationSchedule?
    private let durationRunner: ReliabilityDurationRunner
    private let roundsQuiescence: Duration

    /// Binds exact identity capture and optional short real-clock fixture dependencies.
    /// - Parameters:
    ///   - identityProvider: Read-only identity capture invoked before and after joined work;
    ///     true requires an explicitly selected compiler for a real-duration run.
    ///   - durationSchedule: Optional diagnostic schedule; nil selects the fixed seven-day
    ///     cadence or a bounded proportional short-run diagnostic schedule.
    ///   - durationRunner: One persistent runtime builder; tests can observe its hold boundary.
    ///   - roundsQuiescence: Actual no-work process pause after seven joined finite arms;
    ///     default two seconds. Short injected values are only negative controls.
    init(identityProvider: @escaping @Sendable (Bool) throws -> ReliabilityIdentity = {
        try ReliabilityIdentity.capture(requireExplicitCompiler: $0)
    }, durationSchedule: ReliabilityDurationSchedule? = nil,
       durationRunner: ReliabilityDurationRunner = .init(),
       roundsQuiescence: Duration = .seconds(2)) {
        self.identityProvider = identityProvider
        self.durationSchedule = durationSchedule
        self.durationRunner = durationRunner
        self.roundsQuiescence = roundsQuiescence
    }

    /// Admits a finite profile and preserves every joined row on failure or cancellation.
    /// Duration uses one uninterrupted real-clock runtime; its 604,800-second in-process
    /// result is only a wall-clock candidate until the separate external host samples qualify.
    /// - Parameters:
    ///   - rounds: Positive accelerated work count, exclusive of duration.
    ///   - durationSeconds: Positive one-process runtime ceiling, exclusive of rounds.
    ///   - seed: Deterministic local fixture schedule seed.
    /// - Returns: Joined terminal evidence; only a complete validated report may qualify.
    /// - Throws: Invalid dimensions or unavailable clean source/executable identity before work.
    func run(rounds: Int?, durationSeconds: Int?, seed: UInt64 = 29) async throws -> ReliabilityReport {
        guard (rounds == nil) != (durationSeconds == nil),
              rounds.map({ (1...1_000_000).contains($0) }) ?? true,
              durationSeconds.map({ (1...604_800).contains($0) }) ?? true else {
            throw LoadFailure.invalidArguments
        }
        let identity = try identityProvider(durationSeconds != nil)
        if let durationSeconds {
            return await runDuration(seconds: durationSeconds, seed: seed, identity: identity)
        }
        var arms: [ReliabilityArmReport] = []
        var weeks: [ReliabilityWeekReport] = []
        var faults: [ReliabilityFaultReport] = []
        var checkpoints: [ReliabilityCheckpoint] = []
        var measuredOwners: Int?
        var plateau: ReliabilityPlateauEvidence = .unavailable
        var terminal: ReliabilityStatus = .failed
        var activeStage = "admission"
        var failureKind = "unavailable"
        do {
            guard let rounds else { throw LoadFailure.unsupportedScenario }
            // The full virtual weeks and fixed fault scripts warm their own bounded
            // fixture code before the churn-arm RSS plateau starts. Their receipts
            // remain separate from the ten-arm eligible denominator.
            for learned in [false, true] {
                try Task.checkCancellation()
                activeStage = learned ? "week.learned" : "week.headerFree"
                let week = try await runWeek(learnedHeaders: learned)
                weeks.append(week)
                Self.summary(stage: activeStage, completed: week.confirmedCommands,
                    owners: week.ownersAfterStop)
            }
            for id in ReliabilityFaultID.allCases {
                try Task.checkCancellation()
                activeStage = "fault.\(id.rawValue)"
                let fault = try await ReliabilityFaultFixtures().run(id, seed: seed)
                faults.append(fault)
                Self.summary(stage: activeStage, completed: fault.eligibleReceipts,
                    owners: 0)
            }
            let started = ContinuousClock.now
            checkpoints.append(Self.checkpoint(phase: .start, completed: 0, wall: .zero,
                owners: 0, queued: 0, metadata: nil, previousPeakBytes: 0))
            for (index, id) in ReliabilityArmID.allCases.enumerated() {
                try Task.checkCancellation()
                activeStage = "arm.\(id.rawValue)"
                let result = try await measuredArm(id, rounds: rounds)
                arms.append(result.arm)
                guard result.arm.ownersAfterStop == 0, result.queuedAfterStop == 0 else {
                    throw LoadFailure.unexpectedResponse
                }
                let phase: ReliabilityCheckpointPhase = switch index {
                case 0..<7: .steady
                default: .recovery
                }
                checkpoints.append(Self.checkpoint(phase: phase, completed: (index + 1) * rounds,
                    wall: started.duration(to: ContinuousClock.now),
                    owners: result.arm.ownersAfterStop, queued: result.queuedAfterStop,
                    metadata: result.metadataRows, previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0))
                Self.summary(stage: activeStage, completed: (index + 1) * rounds,
                    owners: result.arm.ownersAfterStop,
                    observedQueueAgeMilliseconds: result.observedQueueAgeMilliseconds)
                if index == 6 {
                    // The seventh arm has returned from joined Stop. All local rate
                    // authorities and socket rings were closed and its owner/queue
                    // census is zero; no fixture owns a task across this real pause.
                    // No live rate authority remains available to sample at either
                    // idle boundary. Nil preserves that unavailable provenance.
                    activeStage = "quiescence"
                    let completedBefore = arms.count * rounds
                    checkpoints.append(Self.checkpoint(phase: .quiescence,
                        completed: completedBefore,
                        wall: started.duration(to: ContinuousClock.now),
                        owners: result.arm.ownersAfterStop,
                        queued: result.queuedAfterStop, metadata: nil,
                        previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0))
                    Self.summary(stage: "quiescence.start", completed: completedBefore,
                        owners: result.arm.ownersAfterStop)
                    try await Task.sleep(for: roundsQuiescence)
                    guard arms.count * rounds == completedBefore else {
                        throw LoadFailure.unexpectedResponse
                    }
                    checkpoints.append(Self.checkpoint(phase: .quiescence,
                        completed: completedBefore,
                        wall: started.duration(to: ContinuousClock.now),
                        owners: result.arm.ownersAfterStop,
                        queued: result.queuedAfterStop, metadata: nil,
                        previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0))
                    Self.summary(stage: "quiescence.end", completed: completedBefore,
                        owners: result.arm.ownersAfterStop)
                }
            }
            guard arms.allSatisfy({ $0.ownersAfterStop == 0 }),
                  weeks.allSatisfy({ $0.ownersAfterStop == 0 }) else {
                throw LoadFailure.unexpectedResponse
            }
            measuredOwners = 0
            // Every fixture's rate authority is local, closed, and returned before this
            // final process sample; no live authority is available for a row read.
            checkpoints.append(Self.checkpoint(phase: .final,
                completed: ReliabilityArmID.allCases.count * rounds,
                wall: started.duration(to: ContinuousClock.now),
                owners: 0, queued: 0, metadata: nil,
                previousPeakBytes: checkpoints.last?.peakRSSBytes ?? 0))
            plateau = Self.classifyPlateau(checkpoints)
            guard try identityProvider(false) == identity else {
                throw LoadFailure.unexpectedResponse
            }
            var candidate = ReliabilityReport(schemaVersion: 1, requestedRounds: rounds,
                requestedDurationSeconds: nil, seed: seed, status: .complete,
                processExitCode: 0, arms: arms, weeks: weeks, faults: faults,
                checkpoints: checkpoints, finalOwners: measuredOwners, identity: identity)
            candidate.resourcePlateau = plateau
            activeStage = "validation"
            try candidate.validate()
            Self.summary(stage: "complete", completed: ReliabilityArmID.allCases.count * rounds,
                owners: measuredOwners)
            return candidate
        } catch is CancellationError {
            terminal = .cancelled
            failureKind = "cancelled"
        } catch let error as ReliabilityValidationFailure {
            terminal = .failed
            failureKind = error.description
        } catch {
            terminal = .failed
            failureKind = String(describing: type(of: error))
        }
        Self.summary(stage: activeStage, completed: arms.count * (rounds ?? 0),
            owners: measuredOwners, failure: failureKind)
        var partial = ReliabilityReport(schemaVersion: 1, requestedRounds: rounds,
            requestedDurationSeconds: durationSeconds, seed: seed, status: terminal,
            processExitCode: 1, arms: arms, weeks: weeks, faults: faults, checkpoints: checkpoints,
            finalOwners: measuredOwners, identity: identity)
        partial.resourcePlateau = plateau
        return partial
    }

    /// Uses one actual continuous-clock runtime for the selected wall duration.
    /// A complete report is emitted only after post-run identity and the full
    /// mode-specific validator accept its exact joined evidence.
    /// - Parameters:
    ///   - seconds: Requested wall-clock horizon, already validated before admission.
    ///   - seed: Stable local fault/shape schedule seed.
    ///   - identity: Clean executable/source/toolchain capture before runtime construction.
    /// - Returns: Validated diagnostic or wall-clock candidate, or truthful joined partial.
    private func runDuration(seconds: Int, seed: UInt64,
        identity: ReliabilityIdentity) async -> ReliabilityReport {
        let schedule = durationSchedule ?? Self.defaultDurationSchedule(seconds: seconds)
        let evidence = await durationRunner.run(schedule: schedule,
            durationSeconds: seconds, seed: seed)
        var terminal = evidence.status
        var failureKind: String? = nil
        if terminal == .complete {
            do {
                guard try identityProvider(true) == identity else {
                    throw ReliabilityValidationFailure.invalidReport("identityChanged")
                }
                let candidate = Self.durationReport(status: .complete, seconds: seconds,
                    seed: seed, identity: identity, evidence: evidence)
                try candidate.validate()
                Self.summary(stage: "duration.complete", completed:
                    evidence.session?.confirmedCommands ?? 0, owners: evidence.finalOwners)
                return candidate
            } catch let error as ReliabilityValidationFailure {
                failureKind = error.description
            } catch {
                failureKind = String(describing: type(of: error))
            }
            terminal = .failed
        }
        let partial = Self.durationReport(status: terminal, seconds: seconds,
            seed: seed, identity: identity, evidence: evidence)
        Self.summary(stage: "duration.\(terminal.rawValue)", completed:
            evidence.session?.confirmedCommands ?? 0, owners: evidence.finalOwners,
            failure: failureKind)
        return partial
    }

    /// Selects the literal seven-day cadence or a finite scaled diagnostic profile.
    /// Every short profile retains at least eight eligible slots for holds and reconnect.
    /// - Parameter seconds: Valid positive duration at most seven days.
    /// - Returns: Checked integer-millisecond schedule for one real runtime.
    private static func defaultDurationSchedule(seconds: Int) -> ReliabilityDurationSchedule {
        if seconds == 604_800 {
            return ReliabilityDurationSchedule(commandCadenceMilliseconds: 120_000,
                heartbeatCadenceMilliseconds: 30_000,
                quietMilliseconds: 1_800_000, finalRenewalMilliseconds: 3_600_000)
        }
        let milliseconds = seconds * 1_000
        let command = max(50, min(120_000, milliseconds / 10))
        let heartbeat = max(10, min(30_000, command / 4))
        return ReliabilityDurationSchedule(commandCadenceMilliseconds: command,
            heartbeatCadenceMilliseconds: heartbeat,
            quietMilliseconds: command * 2, finalRenewalMilliseconds: command * 2)
    }

    /// Copies one real-clock runner's terminal evidence without changing its owner facts.
    /// - Parameters:
    ///   - status: Complete only after one joined session; otherwise failed or cancelled.
    ///   - seconds: Exact requested wall duration.
    ///   - seed: Selected fixed schedule seed.
    ///   - identity: Pre-run executable/source/toolchain identity.
    ///   - evidence: Joined real-clock session and bounded partial receipts.
    /// - Returns: One schema-compatible duration report for independent validation.
    private static func durationReport(status: ReliabilityStatus, seconds: Int, seed: UInt64,
        identity: ReliabilityIdentity, evidence: ReliabilityDurationEvidence) -> ReliabilityReport {
        var report = ReliabilityReport(schemaVersion: 1, requestedRounds: nil,
            requestedDurationSeconds: seconds, seed: seed, status: status,
            processExitCode: status == .complete ? 0 : 1,
            arms: [], weeks: [], faults: [], checkpoints: evidence.checkpoints,
            finalOwners: evidence.finalOwners, identity: identity)
        report.continuity = evidence.continuity
        report.durationSession = evidence.session
        report.resourcePlateau = evidence.resourcePlateau
        return report
    }

    /// Emits one bounded content-free milestone on stderr; stdout remains report JSON.
    /// Called only at fixed week, fault, arm or terminal boundaries, never per event.
    /// - Parameters:
    ///   - stage: Fixed local workload identifier, never a peer-supplied value.
    ///   - completed: Eligible operations confirmed at this milestone.
    ///   - owners: Measured joined owner gauges, or nil when no census completed.
    ///   - observedQueueAgeMilliseconds: Greatest genuine raw/ordered queue age sampled in this arm.
    ///   - failure: Optional closed terminal category without request content.
    private static func summary(stage: String, completed: Int, owners: Int?,
        observedQueueAgeMilliseconds: Double? = nil, failure: String? = nil) {
        let ownerValue = owners.map { String($0) } ?? "unmeasured"
        let queueAge = observedQueueAgeMilliseconds.map { " queue_age_ms=\($0)" } ?? ""
        let reason = failure.map { " reason=\($0)" } ?? ""
        FileHandle.standardError.write(Data(
            "reliability.progress stage=\(stage) completed=\(completed) owners=\(ownerValue)\(queueAge)\(reason)\n".utf8))
    }

    /// Samples current process RSS once per joined arm with a global eligible denominator.
    /// Unsupported descriptor and thread gauges stay nil; no per-event history is retained.
    /// - Parameters:
    ///   - phase: Fixed progress milestone in one finite run.
    ///   - completed: Sum of eligible operations from completed churn arms.
    ///   - wall: Actual host monotonic duration since the churn-arm checkpoint start;
    ///     separate week/fault warm-up precedes that start but remains in this process identity.
    ///   - owners: Joined live-owner census from the completed arm.
    ///   - queued: Final queue owners from the completed arm.
    ///   - metadata: Final rows sampled from a joined arm authority, or nil when
    ///     no live store exists at the start, idle or final process boundary.
    ///   - previousPeakBytes: Cumulative observed RSS peak before this sample.
    /// - Returns: One bounded process and authority observation.
    private static func checkpoint(phase: ReliabilityCheckpointPhase, completed: Int,
        wall: Duration, owners: Int, queued: Int, metadata: Int?,
        previousPeakBytes: UInt64) -> ReliabilityCheckpoint {
        let process = ProcessSample.capture(), parts = wall.components
        let seconds = Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        // rusage and live RSS are sampled separately. Once a measured live
        // sample raises the peak, a later lower live reading must not erase it.
        let observedPeak = max(previousPeakBytes, process.peakRSSBytes, process.residentBytes ?? 0)
        return ReliabilityCheckpoint(phase: phase, completedEligibleOperations: completed,
            wallSeconds: max(0, seconds), peakRSSBytes: observedPeak,
            liveRSSBytes: process.residentBytes, descriptors: nil, threads: nil,
            activeOwners: owners, queued: queued, oldestQueueAgeMilliseconds: nil,
            metadataRows: metadata)
    }

    /// Classifies actually sampled steady, post-quiescence and recovery RSS trends.
    /// Missing OS gauges remain unavailable, and the report validator rechecks the result.
    /// - Parameter checkpoints: Bounded ordered global operation observations.
    /// - Returns: Closed resource plateau categories for each independently available metric.
    private static func classifyPlateau(_ checkpoints: [ReliabilityCheckpoint])
        -> ReliabilityPlateauEvidence {
        guard let warm = checkpoints.last(where: { $0.phase == .steady }),
              let quietIndex = checkpoints.lastIndex(where: { $0.phase == .quiescence }) else {
            return .unavailable
        }
        let quiet = checkpoints[quietIndex]
        let later = Array(checkpoints[quietIndex...])
        /// Classifies measured growth only when every required gauge is available.
        /// - Parameters:
        ///   - steady: Last live value before the quiescence interval.
        ///   - quiescence: Value after the no-work interval.
        ///   - post: Values from the last quiet sample through recovery and cleanup.
        /// - Returns: A closed within-policy, excessive-growth or unavailable status.
        func classify(_ steady: UInt64?, _ quiescence: UInt64?,
                      _ post: [UInt64?]) -> ReliabilityPlateauStatus {
            guard let steady, let quiescence, post.allSatisfy({ $0 != nil }) else {
                return .unavailable
            }
            let (steadyLimit, steadyOverflow) = steady.addingReportingOverflow(steady / 10)
            let (quietLimit, quietOverflow) = quiescence.addingReportingOverflow(quiescence / 10)
            guard !steadyOverflow, !quietOverflow, quiescence <= steadyLimit,
                  post.allSatisfy({ $0.map { $0 <= quietLimit } ?? false }) else {
                return .growthOverTenPercent
            }
            return .withinPolicy
        }
        return ReliabilityPlateauEvidence(
            rss: classify(warm.liveRSSBytes, quiet.liveRSSBytes,
                later.map(\.liveRSSBytes)),
            descriptors: classify(warm.descriptors.map(UInt64.init),
                quiet.descriptors.map(UInt64.init), later.map { $0.descriptors.map(UInt64.init) }),
            threads: classify(warm.threads.map(UInt64.init),
                quiet.threads.map(UInt64.init), later.map { $0.threads.map(UInt64.init) }))
    }

    /// Drives an actual one-command client, shard, lease, private BotDSL route and typed REST callback.
    /// The finite peer and every owner join before the observable result returns.
    /// - Parameter retainBudgetDuringCensus: Test-only extra reservation retained while sampling,
    ///   then released before return to prove that the final census fails closed.
    /// - Returns: Confirmed callback, physical callback send and post-shutdown owner counts.
    /// - Throws: Fixture setup, missing progress, response failure or joined cleanup failure.
    func probeOnce(retainBudgetDuringCensus: Bool = false) async throws -> ReliabilityProbeResult {
        let clock = ContinuousClock(), peer = ReliabilityHTTPPeer(), socket = ReliabilitySocket()
        let rate = RateLimitCoordinator(clock: clock), initialRate = RateLimitCoordinator(clock: clock)
        let token = try BotToken("reliability-local-only")
        let rest = RESTClient(credential: .bot(token), identity: .init(), transport: peer,
            coordinator: rate, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { interaction in
                RESTClient(credential: .interaction(interaction.token), identity: .init(),
                    transport: peer, coordinator: initialRate, clock: clock)
            }, continuationServices: { interaction in
                ServiceContext(rest: RESTClient(credential: .interaction(interaction.token),
                    identity: .init(), transport: peer, coordinator: rate, clock: clock))
            })
        let budget = try ClientResourceBudget()
        let leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: 1)
        let hub = GatewayEventHub(configuration: try .init())
        let acknowledgement = try InteractionAcknowledgementAdmission()
        let handlers = try GatewayHandlerAuthority(maximumActiveHandlers: 4)
        let client = DiscordClient(token: token,
            configuration: try .init(intents: [], shard: .init(maximumReconnectAttempts: 0,
                leaseLifetime: .seconds(600))), services: ServiceContext(rest: rest),
            transport: ReliabilitySocketTransport(socket: socket), clock: clock, leases: leases,
            authority: try ClientAuthority(botID: .init(rawValue: 42), clock: clock, budget: budget),
            events: hub)
        let progress = ReliabilityProbeProgress()
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "reliability-probe", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                try await context.responder.deferResponse(ephemeral: true)
                await progress.confirm()
            })]))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
            commands: commands, services: services, clock: clock,
            admission: acknowledgement, authority: handlers)
        let events = try EventCompilation.compile(Module(id: "reliability-events") {}, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), handlerAuthority: handlers, interactions: adapter)
        let owner = Task { try await runtime.run() }
        do {
            try await Self.waitFor("Identify") { await socket.didIdentify() }
            try await socket.emit(Self.readyFrame)
            try await Self.waitFor("READY") { await client.snapshot().ready }
            try await socket.emit(Self.commandFrame)
            try await Self.waitFor("callback") { await progress.confirmed() == 1 }
            try await runtime.shutdown()
            try await owner.value
        } catch {
            owner.cancel()
            await socket.close()
            _ = await owner.result
            await initialRate.close()
            await rate.close()
            throw error
        }
        await initialRate.close()
        await rate.close()
        let heldBudget: UInt64?
        if retainBudgetDuringCensus {
            heldBudget = try await budget.reserve(shards: 0, configuration: .init())
        } else { heldBudget = nil }
        let callbacks = await peer.callbackCount()
        let budgetState = await budget.snapshot()
        let leasesLeft = await leases.retainedLeaseCount()
        let privateQueue = await adapter.progressSnapshot()
        let publicQueue = await hub.snapshot()
        let clientState = await client.snapshot()
        let ordinaryRate = await rate.snapshot(), initial = await initialRate.snapshot()
        let ack = await acknowledgement.snapshot(), handler = await handlers.snapshot()
        let socketClosed = await socket.isClosed()
        let socketQueue = await socket.buffered()
        let residue = Self.ownerResidue(client: clientState, adapter: privateQueue,
            publicHub: publicQueue, budget: budgetState, rates: [ordinaryRate, initial],
            acknowledgement: ack, handlers: handler, leases: leasesLeft,
            sleepers: 0, openSockets: socketClosed ? 0 : 1,
            socketFrames: socketQueue.frames, socketBytes: socketQueue.bytes)
        if let heldBudget { await budget.release(heldBudget) }
        return ReliabilityProbeResult(confirmed: await progress.confirmed(),
            callbackSends: callbacks, retainedOwners: residue)
    }

    /// Exercises an interim one-shard header, typed bot or continuation arm.
    /// Recovery flags remain false until independent probes are implemented.
    /// - Parameters:
    ///   - id: A fixed one-shard arm; mixed topology remains a separate fixture.
    ///   - rounds: Positive finite eligible operations, each joined before the next offer.
    ///   - recoveryControl: Test-only negative injection; default admits normal release.
    /// - Returns: Actual confirmation, peer, generation, cap and latency evidence.
    /// - Throws: Unsupported arm, missing progress, typed effect failure or joined cleanup failure.
    func runArm(_ id: ReliabilityArmID, rounds: Int,
                recoveryControl: ReliabilityRecoveryControl = .normal) async throws -> ReliabilityArmReport {
        try await measuredArm(id, rounds: rounds, recoveryControl: recoveryControl).arm
    }

    /// Executes one arm with bounded fixture logging and retains its final authority gauges.
    /// - Parameters:
    ///   - id: Fixed real-owner workload.
    ///   - rounds: Eligible operation count.
    ///   - recoveryControl: Normal release or an explicit tiny negative injection.
    /// - Returns: Joined arm, control and final metadata/queue observations.
    /// - Throws: Missing real boundary or joined cleanup failure.
    private func measuredArm(_ id: ReliabilityArmID, rounds: Int,
        recoveryControl: ReliabilityRecoveryControl = .normal) async throws
        -> (arm: ReliabilityArmReport, heartbeats: Int, acknowledgements: Int,
            metadataRows: Int, queuedAfterStop: Int, observedQueueAgeMilliseconds: Double?) {
        // The peer and report retain closed counts; per-exchange INFO would be unbounded
        // at the 40,961-round scale and would perturb the measured execution.
        try await DiscordLog.$loggerFactory.withValue({ name in
            var logger = Logger(label: name)
            logger.logLevel = .critical
            return logger
        }) {
            try await runSession(id, rounds: rounds, weekProfile: false, commandsPerDay: 720,
                recoveryControl: recoveryControl)
        }
    }

    /// Drives one bounded virtual-week header arm with four actual scheduled ACKs per command.
    /// Small controls may select fewer days or commands per day; only 7 x 720 is release evidence.
    /// - Parameters:
    ///   - learnedHeaders: Bucket and remaining when true, otherwise header-free callbacks.
    ///   - days: One through seven virtual day segments, default seven.
    ///   - commandsPerDay: One through 720 eligible commands in each segment, default 720.
    /// - Returns: Actual callback, scheduled heartbeat, ACK, daily and joined-owner counts.
    /// - Throws: Missing timer/ACK, confirmed callback, generation or cleanup boundary.
    func runWeek(learnedHeaders: Bool, days: Int = 7,
                 commandsPerDay: Int = 720) async throws -> ReliabilityWeekReport {
        guard (1...7).contains(days), (1...720).contains(commandsPerDay) else {
            throw LoadFailure.invalidArguments
        }
        let id: ReliabilityArmID = learnedHeaders ? .bucketAndRemaining : .noHeaders
        let result = try await DiscordLog.$loggerFactory.withValue({ name in
            var logger = Logger(label: name)
            logger.logLevel = .critical
            return logger
        }) {
            try await runSession(id, rounds: days * commandsPerDay,
                weekProfile: true, commandsPerDay: commandsPerDay, recoveryControl: .normal)
        }
        let eligible = days * commandsPerDay
        let expectedDaily = (0..<7).map { $0 < days ? commandsPerDay : 0 }
        guard result.arm.confirmed == eligible,
              result.arm.peerSends == eligible,
              result.arm.firstSuccessOrdinal == 1,
              result.arm.lastSuccessOrdinal == eligible,
              result.arm.firstMissOrdinal == nil,
              result.heartbeats == eligible * 4,
              result.acknowledgements == eligible * 4,
              result.arm.dailyConfirmed == expectedDaily,
              result.arm.generationStart == 1, result.arm.generationEnd == 1,
              result.arm.ownersAfterStop == 0 else {
            throw LoadFailure.unexpectedResponse
        }
        return ReliabilityWeekReport(learnedHeaders: learnedHeaders,
            eligibleCommands: eligible,
            confirmedCommands: result.arm.confirmed,
            scheduledHeartbeats: result.heartbeats, heartbeatACKs: result.acknowledgements,
            dailyConfirmed: result.arm.dailyConfirmed,
            finalGeneration: result.arm.generationEnd,
            ownersAfterStop: result.arm.ownersAfterStop)
    }

    /// Shares real owner composition while selecting accelerated churn or four-beat week pacing.
    /// - Parameters:
    ///   - id: Fixed operation shape; mixed shards select two physical sockets.
    ///   - rounds: Positive eligible command count.
    ///   - weekProfile: Four thirty-second scheduled beats precede each command.
    ///   - commandsPerDay: Fixed seven-bin segmentation for a virtual-week control.
    ///   - recoveryControl: Only explicit tiny negative controls vary ordinary gate release.
    /// - Returns: Joined arm evidence, scheduled control counts and final authority gauges.
    /// - Throws: Fixture, protocol, effect or joined cleanup failure.
    private func runSession(_ id: ReliabilityArmID, rounds: Int, weekProfile: Bool,
                            commandsPerDay: Int, recoveryControl: ReliabilityRecoveryControl) async throws
        -> (arm: ReliabilityArmReport,
        heartbeats: Int, acknowledgements: Int, metadataRows: Int, queuedAfterStop: Int,
        observedQueueAgeMilliseconds: Double?) {
        guard (1...1_000_000).contains(rounds),
              id != .mixedShards || rounds >= 2 else {
            throw LoadFailure.unsupportedScenario
        }
        let mixedShards = id == .mixedShards
        let heldOrdinal: Int? = !weekProfile && rounds >= (mixedShards ? 3 : 2)
            ? rounds - (mixedShards ? 2 : 1) : nil
        let recoveryGate = heldOrdinal == nil ? nil : ReliabilityRecoveryGate()
        let hasBotEffect = [.stableBotRepeated, .stableBotDistinct,
            .aliasMigration, .hotPartition].contains(id)
        let hasContinuation = id == .continuation
        let classes: [ReliabilityLatencyClass] = hasBotEffect ? [.initial, .botRest]
            : hasContinuation ? [.initial, .originalEdit, .followup] : [.initial]
        let callbackPolicy = try SchedulingPolicy(reservedInitialRequests: 2)
        let selectedPolicy = id == .hotPartition
            ? SchedulingPolicy(maximumMetadata: ReliabilityPolicy.hotPartitionMetadata)
            : callbackPolicy
        let clock = ReliabilityClock(), peer = ReliabilityHTTPPeer(arm: id,
            shards: mixedShards ? 2 : 1,
            strictWorkload: recoveryControl != .sendEarly)
        let progress = try ReliabilityArmProgress(classes: classes)
        let socket = ReliabilitySocket(heartbeatMilliseconds: weekProfile ? 30_000 : 3_600_000,
            autoACK: true, progress: progress)
        let sockets = mixedShards ? [socket, ReliabilitySocket(autoACK: true, progress: progress)] : [socket]
        // Initial and continuation lanes keep independent FIFO owners over the same
        // interaction-token rate authority. Only the selected hot bot-major arm owns
        // a separate one-partition cap-eight store; callback tokens remain cap 4,096.
        let callbackStore = InProcessRateLimitStore<ReliabilityClock.Instant>(policy: callbackPolicy)
        let initialRate = RateLimitCoordinator(clock: clock, store: callbackStore,
            policy: callbackPolicy)
        let continuationRate = RateLimitCoordinator(clock: clock, store: callbackStore,
            policy: callbackPolicy)
        let botStore = id == .hotPartition
            ? InProcessRateLimitStore<ReliabilityClock.Instant>(policy: selectedPolicy) : callbackStore
        let rate = RateLimitCoordinator(clock: clock, store: botStore,
            policy: selectedPolicy)
        let discoveryRate = RateLimitCoordinator(clock: clock)
        let token = try BotToken("reliability-local-only")
        let rest = RESTClient(credential: .bot(token), identity: .init(), transport: peer,
            coordinator: rate, clock: clock)
        let discoveryRest = RESTClient(credential: .bot(token), identity: .init(), transport: peer,
            coordinator: discoveryRate, clock: clock)
        let services = BotServiceAdapter(services: ServiceContext(rest: rest), clock: clock,
            initialClient: { interaction in
                RESTClient(credential: .interaction(interaction.token),
                    identity: Self.identity(for: interaction.id.rawValue), transport: peer,
                    coordinator: initialRate, clock: clock)
            }, continuationServices: { interaction in
                ServiceContext(rest: RESTClient(credential: .interaction(interaction.token),
                    identity: Self.identity(for: interaction.id.rawValue), transport: peer,
                    coordinator: continuationRate, clock: clock))
            })
        let budget = try ClientResourceBudget()
        let leases = try InProcessShardLeaseStore(clock: clock, maximumLeases: mixedShards ? 2 : 1)
        let hub = GatewayEventHub(configuration: try .init())
        let acknowledgement = try InteractionAcknowledgementAdmission()
        let handlers = try GatewayHandlerAuthority(maximumActiveHandlers: 4)
        let client = DiscordClient(token: token,
            configuration: try .init(intents: [], shardIndices: mixedShards ? [0, 1] : nil,
                shard: .init(maximumBufferedEvents: ReliabilityPolicy.maximumQueue,
                maximumReconnectAttempts: 0, leaseLifetime: .seconds(1_300_000))),
            services: ServiceContext(rest: discoveryRest),
            transport: ReliabilitySocketTransport(sockets: sockets),
            clock: clock, leases: leases,
            authority: try ClientAuthority(botID: .init(rawValue: 42), clock: clock, budget: budget),
            events: hub)
        let commands = try CommandCompilation.compile(ExistingCommandFamily(
            id: "reliability-arm", definitions: [.slash(name: "probe", description: "Offline probe") {}],
            routes: [CommandRoute(key: .command(name: "probe"), handler: { context in
                let ordinal = Int(context.interaction.id.rawValue)
                do {
                    if ordinal == heldOrdinal && recoveryControl != .neverPark {
                        try await recoveryGate?.park()
                    }
                    try await context.responder.deferResponse(ephemeral: true)
                    try await progress.confirmed(.initial, ordinal: ordinal)
                    if hasBotEffect {
                        let major = id == .stableBotRepeated || id == .aliasMigration
                            ? UInt64(5_001) : UInt64(5_000 + ordinal)
                        let endpoint = try MessageEndpoints.history(channelID: .init(rawValue: major),
                            readPolicy: nil)
                        _ = try await rest.execute(endpoint)
                        try await progress.confirmed(.botRest, ordinal: ordinal)
                    }
                    if hasContinuation {
                        _ = try await context.responder.editOriginal(
                            InteractionMessageEdit(content: .value("edited")))
                        try await progress.confirmed(.originalEdit, ordinal: ordinal)
                        _ = try await context.responder.followup(
                            InteractionMessageCreate(content: .value("followup")))
                        try await progress.confirmed(.followup, ordinal: ordinal)
                    }
                    let day = weekProfile ? min(6, (ordinal - 1) / commandsPerDay)
                        : min(6, max(0, Int(clock.now.offset.components.seconds / 86_400)))
                    try await progress.finish(ordinal, virtualDay: day)
                } catch {
                    await progress.fail(ordinal)
                    throw error
                }
            })]))
        let adapter = try GatewayInteractionAdapter(applicationID: .init(rawValue: 9),
            commands: commands, services: services, clock: clock,
            admission: acknowledgement, authority: handlers,
            maximumPendingInteractions: ReliabilityPolicy.maximumQueue)
        let events = try EventCompilation.compile(Module(id: "reliability-events") {}, intents: [])
        let runtime = try BotRuntime(client: client, events: events,
            handlerConfiguration: .init(), handlerAuthority: handlers, interactions: adapter)
        let owner = Task { try await runtime.run() }
        let watchdog = Task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                await progress.expireIfStalled(after: .seconds(10))
            }
        }
        var generation: UInt64 = 0, peakQueue = 0, peakMetadata = 0
        var observedQueueAgeMilliseconds: Double?
        var knownUnblockAt: ContinuousClock.Instant?
        var timeToRecoveryMilliseconds: Double?
        var progressStart: UInt64 = 0, progressEnd: UInt64 = 0
        var initialBeats = 0, initialACKs = 0
        var lastShardOrdinals = Array(repeating: 0, count: sockets.count)
        var quiescenceOffset: Duration = .zero
        do {
            try await Self.waitFor("Identify") {
                for socket in sockets {
                    if !(await socket.didIdentify()) { return false }
                }
                return true
            }
            for (index, socket) in sockets.enumerated() {
                try await socket.emit(Self.readyFrame(session: index))
            }
            try await Self.waitFor("READY") { await client.snapshot().ready }
            try await Self.waitFor("runtime timers") { clock.pendingSleepCount >= sockets.count * 2 }
            let first = await adapter.progressSnapshot()
            guard let initialShards = first.client?.shards,
                  initialShards.count == sockets.count,
                  let initialGeneration = initialShards.first?.socketGeneration,
                  initialGeneration > 0,
                  initialShards.allSatisfy({ $0.socketGeneration == initialGeneration }) else {
                throw LoadFailure.unexpectedResponse
            }
            generation = initialGeneration
            progressStart = first.eventSequence
            try await Self.waitFor("initial heartbeat settlement") {
                for socket in sockets {
                    let counts = await socket.heartbeatCounts()
                    if counts.sent != counts.deliveredACKs { return false }
                }
                guard clock.pendingSleepCount >= sockets.count * 2 else { return false }
                let shards = await client.snapshot().shards
                return shards.count == sockets.count &&
                    shards.allSatisfy { $0.pendingHeartbeatACKAge == nil }
            }
            for socket in sockets {
                let counts = await socket.heartbeatCounts()
                initialBeats += counts.sent
                initialACKs += counts.deliveredACKs
            }
            let sampleStride = max(1, (rounds + 99) / 100)
            for ordinal in 1...rounds {
                try Task.checkCancellation()
                if weekProfile {
                    for _ in 0..<4 {
                        let before = await socket.heartbeatCounts().sent
                        try await Self.advanceVirtual(clock, to: clock.now.offset + .seconds(30),
                            sockets: sockets, client: client)
                        guard await socket.heartbeatCounts().sent == before + 1 else {
                            throw LoadFailure.unexpectedResponse
                        }
                    }
                } else {
                    let span = rounds >= 7 ? 604_800.0 : Double(rounds)
                    let step = id == .hotPartition ? (ordinal - 1) / 3 : ordinal - 1
                    let steps = id == .hotPartition ? (rounds + 2) / 3 : rounds
                    let target = Duration.nanoseconds(Int64((Double(step) / Double(steps)
                        * span * 1_000_000_000).rounded(.down)))
                    try await Self.advanceVirtual(clock, to: target + quiescenceOffset,
                        sockets: sockets, client: client)
                    if (mixedShards && ordinal == rounds - 1) ||
                        (!mixedShards && ordinal == rounds && rounds > 1) {
                        try await Self.advanceVirtual(clock, to: clock.now.offset + .seconds(1_800),
                            sockets: sockets, client: client)
                        quiescenceOffset = .seconds(1_800)
                    }
                }
                try await peer.expect(ordinal: ordinal)
                try await progress.offer(ordinal)
                let selectedShard = (ordinal - 1) % sockets.count
                try await sockets[selectedShard].emit(Self.commandFrame(ordinal: ordinal))
                if ordinal == heldOrdinal, let recoveryGate {
                    do {
                        try await Self.waitFor("held handler registration",
                            timeout: recoveryControl == .neverPark ? .milliseconds(50) : .seconds(10)) {
                            await recoveryGate.isParked()
                        }
                    } catch LoadFailure.unexpectedResponse {
                        throw ReliabilityRecoveryControlFailure.missingPark
                    }
                    let heldAdapter = await adapter.progressSnapshot()
                    let heldClient = await client.snapshot(), heldPublic = await hub.snapshot()
                    let heldInitial = await initialRate.snapshot(), heldBot = await rate.snapshot()
                    let heldContinuation = await continuationRate.snapshot()
                    let heldDiscovery = await discoveryRate.snapshot()
                    peakQueue = max(peakQueue, heldClient.rawBufferedEvents,
                        heldClient.orderedBufferedEvents, heldAdapter.privateBufferedEvents,
                        heldAdapter.admission?.queued ?? 0,
                        heldAdapter.admission?.sharedWaiting ?? 0,
                        heldPublic.bufferedEvents, heldInitial.queuedCount,
                        heldBot.queuedCount, heldContinuation.queuedCount,
                        heldDiscovery.queuedCount)
                    guard heldAdapter.activeHandlers > 0,
                          peakQueue <= ReliabilityPolicy.maximumQueue else {
                        throw LoadFailure.unexpectedResponse
                    }
                    for age in [heldClient.oldestUnprojectedAge] +
                        heldClient.shards.map(\.oldestBufferedEventAge) {
                        guard let age, age >= .zero else { continue }
                        let parts = age.components
                        let milliseconds = Double(parts.seconds) * 1_000 +
                            Double(parts.attoseconds) / 1e15
                        observedQueueAgeMilliseconds = max(observedQueueAgeMilliseconds ?? 0,
                            milliseconds)
                    }
                    if recoveryControl == .withholdRelease {
                        throw ReliabilityRecoveryControlFailure.heldWithoutRelease
                    }
                    if recoveryControl == .sendEarly {
                        let endpoint = try MessageEndpoints.history(channelID: .init(rawValue: 9_001),
                            readPolicy: nil)
                        _ = try await rest.execute(endpoint)
                    }
                    let before = await peer.sendCounts()
                    let prior = ordinal - 1
                    guard before.initial == prior,
                          before.botREST == (hasBotEffect ? prior : 0),
                          before.originalEdit == (hasContinuation ? prior : 0),
                          before.followup == (hasContinuation ? prior : 0) else {
                        throw ReliabilityRecoveryControlFailure.earlyPeerSend
                    }
                    knownUnblockAt = await recoveryGate.release()
                }
                try await progress.wait(until: ordinal)
                if let heldOrdinal, ordinal == heldOrdinal + 1,
                   let knownUnblockAt {
                    let elapsed = knownUnblockAt.duration(to: ContinuousClock.now)
                    guard elapsed >= .zero else { throw LoadFailure.unexpectedResponse }
                    let parts = elapsed.components
                    timeToRecoveryMilliseconds = Double(parts.seconds) * 1_000 +
                        Double(parts.attoseconds) / 1e15
                }
                lastShardOrdinals[selectedShard] = ordinal
                if ordinal == 1 || ordinal.isMultiple(of: sampleStride) || ordinal == rounds ||
                    (id == .hotPartition && ordinal.isMultiple(of: 3)) {
                    let state = await client.snapshot()
                    let scheduler = await initialRate.snapshot(), botScheduler = await rate.snapshot()
                    let continuationScheduler = await continuationRate.snapshot()
                    let privateState = await adapter.progressSnapshot(), publicState = await hub.snapshot()
                    peakQueue = max(peakQueue, state.rawBufferedEvents,
                        state.orderedBufferedEvents, scheduler.queuedCount, botScheduler.queuedCount,
                        continuationScheduler.queuedCount,
                        privateState.privateBufferedEvents, privateState.admission?.queued ?? 0,
                        privateState.admission?.sharedWaiting ?? 0, publicState.bufferedEvents)
                    for age in [state.oldestUnprojectedAge] +
                        state.shards.map(\.oldestBufferedEventAge) {
                        guard let age, age >= .zero else { continue }
                        let parts = age.components
                        let milliseconds = Double(parts.seconds) * 1_000 +
                            Double(parts.attoseconds) / 1e15
                        observedQueueAgeMilliseconds = max(observedQueueAgeMilliseconds ?? 0,
                            milliseconds)
                    }
                    // The callback, discovery and bot stores own separate caps; sample the
                    // selected hot bot partition or the largest ordinary authority, never their sum.
                    let selectedMetadata: Int
                    if id == .hotPartition {
                        guard let partition = botScheduler.maximumPartitionOccupancy else {
                            throw LoadFailure.unexpectedResponse
                        }
                        selectedMetadata = partition
                    } else {
                        selectedMetadata = max(scheduler.metadataCount + scheduler.reservedMetadataCount,
                            botScheduler.metadataCount + botScheduler.reservedMetadataCount,
                            continuationScheduler.metadataCount +
                                continuationScheduler.reservedMetadataCount)
                    }
                    peakMetadata = max(peakMetadata, selectedMetadata)
                    guard state.ready, state.shards.count == sockets.count,
                          state.shards.allSatisfy({ $0.socketGeneration == generation }),
                          scheduler.rateHeadersPresent == (id != .noHeaders),
                          (!hasBotEffect || botScheduler.rateHeadersPresent == true),
                          peakQueue <= ReliabilityPolicy.maximumQueue,
                          peakMetadata <= selectedPolicy.maximumMetadata else {
                        throw LoadFailure.unexpectedResponse
                    }
                }
            }
            progressEnd = await adapter.progressSnapshot().eventSequence
            try await runtime.shutdown()
            try await owner.value
        } catch {
            watchdog.cancel()
            await watchdog.value
            owner.cancel()
            for socket in sockets { await socket.close() }
            _ = await owner.result
            await initialRate.close()
            await continuationRate.close()
            await rate.close()
            await discoveryRate.close()
            throw error
        }
        watchdog.cancel()
        await watchdog.value
        await initialRate.close()
        await continuationRate.close()
        await rate.close()
        await discoveryRate.close()
        let values = await progress.snapshot(), sends = await peer.sendCounts()
        let final = await client.snapshot(), privateState = await adapter.progressSnapshot()
        let publicState = await hub.snapshot(), budgetState = await budget.snapshot()
        let scheduler = await initialRate.snapshot(), ordinary = await rate.snapshot()
        let continuation = await continuationRate.snapshot()
        let discovery = await discoveryRate.snapshot()
        let retainedLeases = await leases.retainedLeaseCount()
        var openSockets = 0
        var socketFrames = 0, socketBytes = 0
        for socket in sockets {
            if !(await socket.isClosed()) { openSockets += 1 }
            let buffered = await socket.buffered()
            socketFrames += buffered.frames
            socketBytes += buffered.bytes
        }
        let ack = await acknowledgement.snapshot(), handler = await handlers.snapshot()
        let gate = await recoveryGate?.snapshot()
        let owners = Self.ownerResidue(client: final, adapter: privateState,
            publicHub: publicState, budget: budgetState,
            rates: [scheduler, continuation, ordinary, discovery],
            acknowledgement: ack, handlers: handler, leases: retainedLeases,
            sleepers: clock.pendingSleepCount, openSockets: openSockets,
            socketFrames: socketFrames, socketBytes: socketBytes)
        let finalShardsConfirmed = mixedShards
            ? lastShardOrdinals.allSatisfy { $0 >= rounds - 1 }
            : lastShardOrdinals[0] == rounds
        let recoveredAfterGate = gate?.entered == true && gate?.released == true &&
            finalShardsConfirmed && values.last == rounds
        var arm = ReliabilityArmReport(id: id, configuredRounds: rounds, eligible: rounds,
            deliberatelyBlocked: 0, confirmed: values.completed, definiteRejection: 0,
            definitelyUnsent: 0, expired: 0, uncertain: 0,
            peerSends: sends.initial + sends.botREST + sends.originalEdit + sends.followup,
            sendsPerEligible: hasContinuation ? 3 : hasBotEffect ? 2 : 1,
            duplicateEffects: values.duplicates,
            earlySends: 0, expiredSends: 0, firstSuccessOrdinal: values.first,
            lastSuccessOrdinal: values.last, firstMissOrdinal: values.miss,
            progressSequenceStart: progressStart, progressSequenceEnd: progressEnd,
            generationStart: generation,
            generationEnd: final.shards.count == sockets.count &&
                final.shards.allSatisfy({ $0.socketGeneration == generation }) ? generation : 0,
            peakQueue: peakQueue, maximumQueue: ReliabilityPolicy.maximumQueue,
            peakMetadata: peakMetadata, maximumMetadata: selectedPolicy.maximumMetadata,
            dailyConfirmed: values.daily, latencyByClass: values.latency,
            postUnblockProbeSucceeded: recoveredAfterGate,
            finalShardSucceeded: finalShardsConfirmed,
            ownersAfterStop: owners)
        arm.maximumObservedQueueAgeMilliseconds = observedQueueAgeMilliseconds
        arm.timeToRecoveryMilliseconds = timeToRecoveryMilliseconds
        var sent = 0, acknowledgements = 0
        for socket in sockets {
            let counts = await socket.heartbeatCounts()
            sent += counts.sent
            acknowledgements += counts.deliveredACKs
        }
        let sharedRows = max(scheduler.metadataCount, continuation.metadataCount,
            id == .hotPartition ? 0 : ordinary.metadataCount)
        let metadataRows = sharedRows + (id == .hotPartition ? ordinary.metadataCount : 0)
            + discovery.metadataCount
        let queuedAfterStop = scheduler.queuedCount + continuation.queuedCount
            + ordinary.queuedCount + discovery.queuedCount
            + final.rawBufferedEvents + final.orderedBufferedEvents
            + privateState.privateBufferedEvents + publicState.bufferedEvents
        return (arm, sent - initialBeats, acknowledgements - initialACKs,
            metadataRows, queuedAfterStop, observedQueueAgeMilliseconds)
    }

    /// Pressures one physical rate partition with nine typed bot-major reads at one instant,
    /// then proves a new major can proceed after its learned reset horizon has elapsed.
    /// - Returns: Actual typed REST admissions/refusals, wire sends and sampled occupancy.
    /// - Throws: Any failure other than the expected finite metadata-capacity refusal.
    func probeHotPartition() async throws -> ReliabilityHotProbeResult {
        let clock = ReliabilityClock()
        let policy = SchedulingPolicy(maximumMetadata: ReliabilityPolicy.hotPartitionMetadata)
        let store = InProcessRateLimitStore<ReliabilityClock.Instant>(policy: policy)
        let coordinator = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let peer = ReliabilityHTTPPeer(arm: .hotPartition)
        let client = RESTClient(credential: .bot(try BotToken("reliability-local-only")),
            identity: Self.identity(for: 42), transport: peer, coordinator: coordinator, clock: clock)
        var admitted = 0, refused = 0, peak = 0
        do {
            for major in 5_001...5_009 {
                let endpoint = try MessageEndpoints.history(channelID: .init(rawValue: UInt64(major)),
                    readPolicy: nil)
                do {
                    _ = try await client.execute(endpoint)
                    admitted += 1
                } catch RateLimitFailure.metadataFull {
                    refused += 1
                }
                let sampled = await coordinator.snapshot()
                peak = max(peak, sampled.maximumPartitionOccupancy ?? 0)
                guard peak <= ReliabilityPolicy.hotPartitionMetadata else {
                    throw LoadFailure.unexpectedResponse
                }
            }
            try clock.advance(by: .seconds(11))
            let recovery = try MessageEndpoints.history(channelID: .init(rawValue: 5_010),
                readPolicy: nil)
            _ = try await client.execute(recovery)
            let final = await coordinator.snapshot(), sends = await peer.sendCounts()
            await coordinator.close()
            let closed = await coordinator.snapshot()
            return ReliabilityHotProbeResult(admittedBeforeReset: admitted,
                refusedBeforeReset: refused, peerSends: sends.botREST,
                peakPartitionOccupancy: peak,
                occupancyAfterRecovery: final.maximumPartitionOccupancy ?? 0,
                recovered: sends.botREST == admitted + 1,
                rateResidueAfterClose: Self.rateResidue(closed))
        } catch {
            await coordinator.close()
            throw error
        }
    }

    /// Learns bucket H, migrates the same typed bot route/major to J, and observes J's
    /// zero-remaining restriction before any third peer send. A virtual reset permits
    /// exactly one later same-route probe; the authority is joined before return.
    /// - Returns: Actual early park, peer handoffs and post-close owner residue.
    /// - Throws: Missing migration restriction, failed eligible probe or cleanup.
    func probeAliasMigration() async throws -> ReliabilityAliasProbeResult {
        let clock = ReliabilityClock(), peer = ReliabilityHTTPPeer(arm: .aliasMigration,
            aliasControl: true)
        let rate = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: .bot(try BotToken("reliability-local-only")),
            identity: Self.identity(for: 42), transport: peer, coordinator: rate, clock: clock)
        let endpoint = try MessageEndpoints.history(channelID: .init(rawValue: 5_001), readPolicy: nil)
        _ = try await client.execute(endpoint)
        _ = try await client.execute(endpoint)
        let third = Task { try await client.execute(endpoint) }
        do {
            try await Self.waitFor("alias J restriction") {
                let sample = await rate.snapshot(), sends = await peer.sendCounts()
                return sample.parkedAttemptCount == 1 && sends.botREST == 2 &&
                    clock.pendingSleepCount > 0
            }
            let before = await peer.sendCounts().botREST
            try clock.advance(by: .seconds(11))
            _ = try await third.value
            let after = await peer.sendCounts().botREST
            await rate.close()
            return ReliabilityAliasProbeResult(sendsBeforeReset: before,
                earlyProbeParked: true, sendsAfterReset: after,
                rateResidueAfterClose: Self.rateResidue(await rate.snapshot()))
        } catch {
            third.cancel()
            _ = await third.result
            await rate.close()
            throw error
        }
    }

    /// Proves the current-ordinal peer rejects a wrong bot major and stale webhook token.
    /// Each request reaches the same transport validator used by the full workload.
    /// - Returns: Exact refusal bits and physical send count after both negatives.
    /// - Throws: Unexpected accepted route or malformed local control request.
    func probeStrictPeerRoutes() async throws -> ReliabilityStrictPeerProbeResult {
        let clock = ContinuousClock()
        let bot = ReliabilityHTTPPeer(arm: .stableBotDistinct, strictWorkload: true)
        try await bot.expect(ordinal: 1)
        guard let wrongMajor = URL(string: "https://discord.com/api/v10/channels/5002/messages"),
              let staleWebhook = URL(string: "https://discord.com/api/v10/webhooks/9/reliability-2") else {
            throw LoadFailure.invalidArguments
        }
        let majorRefused: Bool
        do {
            _ = try await bot.execute(HTTPRequest(method: "GET", url: wrongMajor),
                context: TransportContext(clock: clock))
            majorRefused = false
        } catch TransportFailure.scriptExhausted { majorRefused = true }
        let continuation = ReliabilityHTTPPeer(arm: .continuation, strictWorkload: true)
        try await continuation.expect(ordinal: 1)
        let tokenRefused: Bool
        do {
            _ = try await continuation.execute(HTTPRequest(method: "POST", url: staleWebhook),
                context: TransportContext(clock: clock))
            tokenRefused = false
        } catch TransportFailure.scriptExhausted { tokenRefused = true }
        let first = await bot.sendCounts(), second = await continuation.sendCounts()
        return ReliabilityStrictPeerProbeResult(wrongMajorRefused: majorRefused,
            staleTokenRefused: tokenRefused,
            countedSends: first.initial + first.botREST + first.originalEdit + first.followup
                + second.initial + second.botREST + second.originalEdit + second.followup)
    }

    /// Retains a real unconsumed Gateway frame, then releases the ring on close.
    /// - Returns: Exact frame/byte ownership on both sides of physical close.
    /// - Throws: The fixed peer refuses its single queued frame unexpectedly.
    func probeSocketBufferRelease() async throws -> ReliabilitySocketBufferProbeResult {
        let socket = ReliabilitySocket()
        try await socket.emit(Self.readyFrame)
        let before = await socket.buffered()
        await socket.close()
        let after = await socket.buffered()
        return ReliabilitySocketBufferProbeResult(framesBeforeClose: before.frames,
            bytesBeforeClose: before.bytes, framesAfterClose: after.frames,
            bytesAfterClose: after.bytes)
    }

    /// Proves an unclosed empty coordinator cannot produce a zero joined-owner census.
    /// - Returns: Actual owner-gauge counts before and after close joins its timer.
    func probeRateCloseCensus() async -> ReliabilityRateCloseProbeResult {
        let rate = RateLimitCoordinator(clock: ReliabilityClock())
        let before = Self.rateResidue(await rate.snapshot())
        await rate.close()
        return ReliabilityRateCloseProbeResult(beforeClose: before,
            afterClose: Self.rateResidue(await rate.snapshot()))
    }

    /// Proves a typed original edit cannot send through a separate continuation queue
    /// while an initial-lane reservation owns the same opaque token identity's only
    /// in-flight slot in their shared store. Globally exempt edits are not treated as
    /// blocked by an unrelated global 429.
    /// - Returns: Actual queued admission, peer sends and joined coordinator ownership.
    /// - Throws: Missing shared ownership fence, early physical edit or failed handoff.
    func probeSharedInteractionReservation() async throws -> ReliabilitySharedRateProbeResult {
        let clock = ReliabilityClock()
        let policy = SchedulingPolicy(maximumConcurrentRequests: 2,
            maximumConcurrentRequestsPerIdentity: 1)
        let store = InProcessRateLimitStore<ReliabilityClock.Instant>(policy: policy)
        let initial = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let continuation = RateLimitCoordinator(clock: clock, store: store, policy: policy)
        let identity = Self.identity(for: 1)
        let initialRequest = RateLimitRequest(identity: identity,
            route: "POST /interactions/{interaction.id}/{interaction.token}/callback",
            usesGlobalLimit: false)
        let reservation = try await initial.acquire(initialRequest)
        let token = try InteractionToken("reliability-1")
        let peer = ReliabilityHTTPPeer()
        let client = RESTClient(credential: .interaction(token), identity: identity,
            transport: peer, coordinator: continuation, clock: clock,
            retryPolicy: .init(maximumAttempts: 1))
        let endpoint = try InteractionEndpoints.editOriginalResponse(
            applicationID: .init(rawValue: 9), token: token,
            request: InteractionMessageEdit(content: .value("recovered")))
        let operation = Task { try await client.execute(endpoint) }
        do {
            try await Self.waitFor("shared token reservation", timeout: .seconds(1)) {
                let sample = await continuation.snapshot(), sends = await peer.sendCounts()
                return sample.queuedCount == 1 && sends.originalEdit == 0 &&
                    clock.pendingSleepCount > 0
            }
            let before = await peer.sendCounts().originalEdit
            try await initial.release(reservation, outcome: .notSent)
            // The shared store's bounded capacity retry is clock-driven even after
            // the owner releases; settle that already registered retry timer.
            try clock.advance(by: .seconds(1))
            _ = try await operation.value
            let after = await peer.sendCounts().originalEdit
            await initial.close()
            await continuation.close()
            return ReliabilitySharedRateProbeResult(queuedWhileHeld: true,
                physicalEditsBeforeRelease: before, physicalEditsAfterRelease: after,
                ownersAfterClose: Self.rateResidue(await initial.snapshot()) +
                    Self.rateResidue(await continuation.snapshot()))
        } catch {
            operation.cancel()
            _ = await operation.result
            try? await initial.release(reservation, outcome: .notSent)
            await initial.close()
            await continuation.close()
            throw error
        }
    }

    /// Counts nonzero, independently observed rate ownership gauges after a coordinator joins.
    /// Learned metadata is retained cache evidence, not an active owner; reserved credits are owners.
    /// - Parameter sample: Local coordinator sample; nil pin provenance fails closed.
    /// - Returns: Number of nonzero rate owner gauges.
    private static func rateResidue(_ sample: SchedulingSnapshot) -> Int {
        [sample.queuedCount > 0, sample.queuedBytes > 0, sample.activeCount > 0,
         sample.reservedMetadataCount > 0, sample.orderedOperationsCount > 0,
         sample.orderedBytes > 0, sample.parkedAttemptCount > 0,
         sample.pinnedRows.map { $0 > 0 } ?? true,
         !sample.closed].filter { $0 }.count
    }

    /// Counts each nonzero retained-owner gauge after all production run and close tasks join.
    /// The scripted HTTP peer has no physical connection pool; optional pool snapshots remain
    /// unavailable rather than being inferred from rate reservations. A missing admission sample
    /// is counted as unverified ownership, never as a zero.
    /// - Parameters:
    ///   - client: Joined production client and per-shard observation.
    ///   - adapter: Joined private router, effect and admission observation.
    ///   - publicHub: Separate public event-hub subscription and queue observation.
    ///   - budget: Shared client/shard and queue-ceiling reservation ledger.
    ///   - rates: Every independently owned ordinary, initial or continuation coordinator.
    ///   - acknowledgement: Explicit initial-response count and encoded-byte authority.
    ///   - handlers: Shared callback admission count and waiter authority.
    ///   - leases: Actual retained lease count.
    ///   - sleepers: Injected clock's retained timer registrations, zero for a real clock.
    ///   - openSockets: Physical scripted socket owners not yet closed.
    ///   - socketFrames: Buffered physical peer frames remaining after Stop.
    ///   - socketBytes: UTF-8 bytes retained by those frames.
    /// - Returns: Number of nonzero owner gauges; zero is the only clean result.
    private static func ownerResidue(client: ClientSnapshot, adapter: BotProgressSnapshot,
        publicHub: GatewayEventHubSnapshot,
        budget: (clients: Int, shards: Int, rawEvents: Int, rawBytes: Int),
        rates: [SchedulingSnapshot],
        acknowledgement: (activeCount: Int, encodedBytes: Int),
        handlers: GatewayHandlerAuthoritySnapshot, leases: Int, sleepers: Int,
        openSockets: Int, socketFrames: Int, socketBytes: Int) -> Int {
        var residue = [
            client.phase == .discovering || client.phase == .running || client.phase == .stopping,
            client.rawBufferedEvents > 0, client.rawBufferedBytes > 0,
            client.orderedBufferedEvents > 0, client.orderedBufferedBytes > 0,
            adapter.privateBufferedEvents > 0, adapter.privateBufferedBytes > 0,
            adapter.privateSubscriptions > 0,
            adapter.activeHandlers > 0, adapter.initialHandlers > 0,
            adapter.activeEffects > 0,
            publicHub.subscriptions > 0, publicHub.bufferedEvents > 0,
            publicHub.bufferedBytes > 0, publicHub.waitingConsumers > 0,
            budget.clients > 0, budget.shards > 0,
            budget.rawEvents > 0, budget.rawBytes > 0,
            acknowledgement.activeCount > 0, acknowledgement.encodedBytes > 0,
            handlers.activeHandlers > 0, handlers.waitingHandlers > 0,
            leases > 0, sleepers > 0, openSockets > 0,
            socketFrames > 0, socketBytes > 0
        ].filter { $0 }.count
        if let admission = adapter.admission {
            residue += [admission.queued > 0, (admission.preResponseActive ?? 0) > 0,
                (admission.postResponseActive ?? 0) > 0,
                (admission.sharedHeld ?? 0) > 0, (admission.sharedWaiting ?? 0) > 0,
                admission.refusalActive > 0].filter { $0 }.count
        } else { residue += 1 }
        for shard in client.shards {
            residue += [shard.phase != .stopped && shard.phase != .disconnected,
                shard.bufferedEvents > 0, shard.bufferedBytes > 0,
                shard.pendingRequests > 0, shard.reservedRequestKeys > 0,
                shard.submittedRequestKeys > 0, shard.pendingHeartbeatACKAge != nil,
                shard.renewalStage != .idle,
                shard.closeStartedAt != nil && shard.closeJoinedAt == nil].filter { $0 }.count
        }
        for rate in rates { residue += rateResidue(rate) }
        for pool in [adapter.ordinaryPool, adapter.initialPool, adapter.continuationPool] {
            if let pool {
                residue += [pool.activeConnections > 0, pool.idleConnections > 0].filter { $0 }.count
            }
        }
        return residue
    }

    /// Derives one stable opaque rate identity from this synthetic token's bounded ID.
    /// - Parameter value: Positive interaction snowflake supplied by the local fixture.
    /// - Returns: A deterministic credential partition reused by matching continuation calls.
    private static func identity(for value: UInt64) -> RateLimitIdentity {
        let uuid = UUID(uuidString: String(format: "00000000-0000-4000-8000-%012llx", value))!
        return RateLimitIdentity(uuid)
    }

    /// Advances only after the preceding heartbeat owner has accepted its ACK and rearmed.
    /// This prevents a later virtual jump from racing a due timer's next registration.
    /// - Parameters:
    ///   - clock: Sole selected virtual clock.
    ///   - target: Nondecreasing clock-local offset for the next command.
    ///   - sockets: One or two scripted peers whose counts come from real Gateway control frames.
    ///   - client: Production client used only when a due owner needs a join fence.
    /// - Throws: Regressing time, a missing ACK or a timed-out owner rearm.
    private static func advanceVirtual(_ clock: ReliabilityClock, to target: Duration,
                                       sockets: [ReliabilitySocket],
                                       client: DiscordClient<ReliabilityClock,
                                           InProcessShardLeaseStore<ReliabilityClock>>) async throws {
        let current = clock.now.offset
        guard target >= current else { throw LoadFailure.invalidArguments }
        let pendingBefore = clock.pendingSleepCount
        var beatsBefore: [Int] = []
        for socket in sockets { beatsBefore.append(await socket.heartbeatCounts().sent) }
        try clock.advance(by: target - current)
        var beatsAfter: [Int] = []
        for socket in sockets { beatsAfter.append(await socket.heartbeatCounts().sent) }
        guard clock.pendingSleepCount < pendingBefore ||
            zip(beatsBefore, beatsAfter).contains(where: { $1 > $0 }) else { return }
        try await waitFor("heartbeat ACK and timer rearm") {
            for socket in sockets {
                let counts = await socket.heartbeatCounts()
                if counts.sent != counts.deliveredACKs { return false }
            }
            guard clock.pendingSleepCount >= pendingBefore else { return false }
            let shards = await client.snapshot().shards
            return shards.count == sockets.count && shards.allSatisfy {
                $0.pendingHeartbeatACKAge == nil && $0.phase == .ready
            }
        }
    }

    /// Creates one complete typed slash invocation with an exact unique path-only token.
    /// - Parameter ordinal: Positive one-based logical operation identity.
    /// - Returns: A complete bounded Gateway interaction frame.
    private static func commandFrame(ordinal: Int) -> String {
        "{\"op\":0,\"s\":\(ordinal + 1),\"t\":\"INTERACTION_CREATE\",\"d\":{"
            + "\"id\":\"\(ordinal)\",\"application_id\":\"9\",\"type\":2,"
            + "\"token\":\"reliability-\(ordinal)\",\"version\":1,\"guild_id\":\"100\","
            + "\"member\":{\"user\":{\"id\":\"300\"}},"
            + "\"data\":{\"id\":\"3\",\"name\":\"probe\",\"type\":1},"
            + "\"app_permissions\":\"0\",\"entitlements\":[],"
            + "\"authorizing_integration_owners\":{},\"attachment_size_limit\":1024}}"
    }

    /// Waits for one actual scripted boundary with a finite wall-clock diagnostic cutoff.
    /// - Parameters:
    ///   - label: Fixed nonsecret boundary name for a local failure.
    ///   - timeout: Positive finite host-time bound; defaults to ten seconds.
    ///   - predicate: Actor-owned fact sampled without advancing the runtime clock.
    /// - Throws: Cancellation or a finite missing-boundary fixture error.
    private static func waitFor(_ label: String, timeout: Duration = .seconds(10),
                                _ predicate: @Sendable () async -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while !(await predicate()) {
            guard ContinuousClock.now < deadline else { throw LoadFailure.unexpectedResponse }
            try Task.checkCancellation()
            await Task.yield()
        }
    }

    /// One authentic READY event after the socket observed Identify.
    private static let readyFrame =
        #"{"op":0,"s":1,"t":"READY","d":{"session_id":"local","resume_gateway_url":"wss://resume.discord.gg"}}"#
    /// Gives each fixed physical shard an independent synthetic resumable session.
    /// - Parameter session: Nonsecret zero-based socket selection ordinal.
    /// - Returns: A complete bounded READY frame for that one socket.
    private static func readyFrame(session: Int) -> String {
        "{\"op\":0,\"s\":1,\"t\":\"READY\",\"d\":{\"session_id\":\"local-\(session)\","
            + "\"resume_gateway_url\":\"wss://resume.discord.gg\"}}"
    }
    /// One complete synthetic typed interaction with a path-only token.
    private static let commandFrame =
        #"{"op":0,"s":2,"t":"INTERACTION_CREATE","d":{"id":"1","application_id":"9","type":2,"token":"reliability-1","version":1,"guild_id":"100","member":{"user":{"id":"300"}},"data":{"id":"3","name":"probe","type":1},"app_permissions":"0","entitlements":[],"authorizing_integration_owners":{},"attachment_size_limit":1024}}"#
}

/// One exact successful route observation, with no retained interaction.
private actor ReliabilityProbeProgress {
    private var count = 0
    /// Records a confirmed callback after the production responder returned.
    func confirm() { count += 1 }
    /// Returns the actual finite confirmation count.
    func confirmed() -> Int { count }
}

/// One current ordinal and fixed histograms; completed inputs are never retained.
private actor ReliabilityArmProgress {
    private let clock = ContinuousClock()
    private let expectedClasses: Set<ReliabilityLatencyClass>
    private var offeredOrdinal: Int?
    private var offeredAt: ContinuousClock.Instant?
    private var activeOrdinal: Int?
    private var startedAt: ContinuousClock.Instant?
    private var currentConfirmed: Set<ReliabilityLatencyClass> = []
    private var completed = 0
    private var firstSuccess: Int?
    private var lastSuccess: Int?
    private var firstMiss: Int?
    private var duplicates = 0
    private var daily = Array(repeating: 0, count: 7)
    private var initialHistogram: BoundedHistogram
    private var botHistogram: BoundedHistogram
    private var editHistogram: BoundedHistogram
    private var followupHistogram: BoundedHistogram
    private let completion = ReliabilityOrdinalCompletion()

    /// Allocates only the required fixed effect populations under the shared histogram policy.
    /// - Parameter classes: Exact effect families driven by this arm.
    /// - Throws: Invalid histogram bounds or aggregate storage refusal.
    init(classes: [ReliabilityLatencyClass]) throws {
        let configuration = try HistogramConfiguration(lowerBoundNanoseconds: 0,
            upperBoundNanoseconds: ReliabilityPolicy.maximumLatencyNanoseconds,
            bucketWidthNanoseconds: ReliabilityPolicy.latencyBucketNanoseconds)
        expectedClasses = Set(classes)
        initialHistogram = BoundedHistogram(configuration: configuration)
        botHistogram = BoundedHistogram(configuration: configuration)
        editHistogram = BoundedHistogram(configuration: configuration)
        followupHistogram = BoundedHistogram(configuration: configuration)
    }

    /// Reserves the sole current ordinal before its socket offer without calling it a receipt.
    /// - Parameter ordinal: Next one-based eligible operation.
    /// - Throws: Overlapping or repeated operation admission.
    func offer(_ ordinal: Int) throws {
        guard offeredOrdinal == nil, ordinal == completed + 1 else {
            throw LoadFailure.unexpectedResponse
        }
        offeredOrdinal = ordinal
        offeredAt = clock.now
    }

    /// Claims the actual socket-receipt boundary before handing the frame to the shard.
    /// - Parameters:
    ///   - ordinal: Next one-based command ordinal.
    ///   - receivedAt: ContinuousClock instant at the scripted socket's receive boundary.
    /// - Throws: A fixture error for overlapping or repeated offers.
    func received(_ ordinal: Int, at receivedAt: ContinuousClock.Instant) throws {
        guard offeredOrdinal == ordinal, activeOrdinal == nil else { throw LoadFailure.unexpectedResponse }
        activeOrdinal = ordinal
        startedAt = receivedAt
        currentConfirmed.removeAll(keepingCapacity: true)
    }

    /// Records receipt-to-confirmation time for the actual typed effect family.
    /// - Parameters:
    ///   - kind: Initial, bot REST, edit or follow-up confirmation.
    ///   - ordinal: Exact current command, never a stored history key.
    /// - Throws: Missing current owner or unsupported effect family.
    func confirmed(_ kind: ReliabilityLatencyClass, ordinal: Int) throws {
        guard activeOrdinal == ordinal, let startedAt,
              expectedClasses.contains(kind), currentConfirmed.insert(kind).inserted else {
            throw LoadFailure.unexpectedResponse
        }
        let elapsed = startedAt.duration(to: clock.now)
        let nanoseconds = Self.nanoseconds(elapsed)
        switch kind {
        case .initial:
            if let nanoseconds { initialHistogram.record(nanoseconds) }
            else { initialHistogram.recordLoss() }
        case .botRest:
            if let nanoseconds { botHistogram.record(nanoseconds) }
            else { botHistogram.recordLoss() }
        case .originalEdit:
            if let nanoseconds { editHistogram.record(nanoseconds) }
            else { editHistogram.recordLoss() }
        case .followup:
            if let nanoseconds { followupHistogram.record(nanoseconds) }
            else { followupHistogram.recordLoss() }
        }
    }

    /// Releases one fully confirmed logical operation and its sole current start.
    /// - Parameters:
    ///   - ordinal: One-based current command.
    ///   - virtualDay: Actual selected virtual day, clamped to the seventh bin.
    /// - Throws: Out-of-order or duplicate logical completion.
    func finish(_ ordinal: Int, virtualDay: Int) throws {
        guard activeOrdinal == ordinal, currentConfirmed == expectedClasses,
              (0..<7).contains(virtualDay) else {
            duplicates += 1
            throw LoadFailure.unexpectedResponse
        }
        completed += 1
        firstSuccess = firstSuccess ?? ordinal
        lastSuccess = ordinal
        daily[virtualDay] += 1
        offeredOrdinal = nil
        offeredAt = nil
        activeOrdinal = nil
        startedAt = nil
        currentConfirmed.removeAll(keepingCapacity: true)
        completion.complete(ordinal)
    }

    /// Retains only the first failed ordinal for incomplete local reports.
    /// - Parameter ordinal: Current one-based command that did not complete.
    func fail(_ ordinal: Int) {
        firstMiss = firstMiss ?? ordinal
        offeredOrdinal = nil
        offeredAt = nil
        activeOrdinal = nil
        startedAt = nil
        currentConfirmed.removeAll(keepingCapacity: true)
        completion.fail(ordinal)
    }

    /// Waits with one bounded continuation for this ordinal's exact terminal result.
    /// Cancellation removes its waiter without retaining a completed-command history.
    /// - Parameter ordinal: Currently offered one-based command.
    /// - Throws: Cancellation, a duplicate waiter or the selected route failure.
    func wait(until ordinal: Int) async throws {
        guard offeredOrdinal == ordinal || completed >= ordinal else {
            throw LoadFailure.unexpectedResponse
        }
        try await completion.wait(until: ordinal)
    }

    /// Fails only an actually stalled current offer and wakes its sole driver waiter.
    /// - Parameter age: Finite wall-clock bound for no terminal progress.
    func expireIfStalled(after age: Duration) {
        guard let offeredOrdinal, let offeredAt,
              offeredAt.duration(to: clock.now) >= age else { return }
        fail(offeredOrdinal)
    }

    /// Reads only the scalar terminal count in a per-round driver loop.
    func completedCount() -> Int { completed }

    /// Copies fixed counters and full-population histograms after a complete or failed arm.
    /// - Returns: Completed/first/last counts, daily bins and sorted class distributions.
    func snapshot() -> (completed: Int, first: Int?, last: Int?, miss: Int?,
                        duplicates: Int, daily: [Int], latency: [ReliabilityLatencyReport]) {
        let latency = expectedClasses.sorted { $0.rawValue < $1.rawValue }.map { kind in
            let distribution: HistogramSnapshot = switch kind {
            case .initial: initialHistogram.snapshot()
            case .botRest: botHistogram.snapshot()
            case .originalEdit: editHistogram.snapshot()
            case .followup: followupHistogram.snapshot()
            }
            return ReliabilityLatencyReport(kind: kind, distribution: distribution)
        }
        return (completed, firstSuccess, lastSuccess, firstMiss, duplicates, daily, latency)
    }

    /// Converts one nonnegative measured duration with checked nanosecond arithmetic.
    /// - Parameter value: ContinuousClock receipt-to-confirmation measurement.
    /// - Returns: Exact whole nanoseconds, or nil for invalid/overflowing time.
    private static func nanoseconds(_ value: Duration) -> UInt64? {
        guard value >= .zero else { return nil }
        let parts = value.components
        guard parts.seconds >= 0 else { return nil }
        let seconds = UInt64(parts.seconds).multipliedReportingOverflow(by: 1_000_000_000)
        let total = seconds.partialValue.addingReportingOverflow(UInt64(parts.attoseconds / 1_000_000_000))
        return seconds.overflow || total.overflow ? nil : total.partialValue
    }
}

/// A single in-memory HTTP peer that distinguishes discovery from a real callback handoff.
private actor ReliabilityHTTPPeer: HTTPTransport {
    private let arm: ReliabilityArmID?
    private let shards: Int
    private let aliasControl: Bool
    private let strictWorkload: Bool
    private var expectedOrdinal: Int?
    private var callbacks = 0
    private var botRequests = 0
    private var originalEdits = 0
    private var followups = 0

    /// Selects fixed response metadata and topology without retaining any request history.
    /// - Parameters:
    ///   - arm: Optional sustained workload; nil keeps the one-command control header-free.
    ///   - shards: One or two selected production shard owners.
    ///   - aliasControl: Fixed H-to-J zero-remaining control on the bot-major route.
    ///   - strictWorkload: Require current ordinal/major/token on every real effect route.
    init(arm: ReliabilityArmID? = nil, shards: Int = 1, aliasControl: Bool = false,
         strictWorkload: Bool = false) {
        self.arm = arm
        self.shards = shards
        self.aliasControl = aliasControl
        self.strictWorkload = strictWorkload
    }

    /// Advances only the single current logical command accepted by this peer.
    /// - Parameter ordinal: Next one-based interaction ordinal, never retained as history.
    /// - Throws: Missing prior callback or out-of-order driver offer.
    func expect(ordinal: Int) throws {
        guard !strictWorkload || ordinal == callbacks + 1 else {
            throw TransportFailure.scriptExhausted
        }
        expectedOrdinal = ordinal
    }

    /// Fails before counting a physical handoff unless its typed route matches this ordinal.
    /// - Parameters:
    ///   - path: Actual encoded request URL path, never emitted in a diagnostic.
    ///   - kind: Fixed callback, bot-major, edit or follow-up family.
    /// - Throws: Unexpected or stale token, major, route, or duplicate class handoff.
    private func validate(_ path: String, kind: ReliabilityLatencyClass) throws {
        guard strictWorkload else { return }
        guard let ordinal = expectedOrdinal else { throw TransportFailure.scriptExhausted }
        let expected: String
        switch kind {
        case .initial:
            guard callbacks == ordinal - 1 else { throw TransportFailure.scriptExhausted }
            expected = "/api/v10/interactions/\(ordinal)/reliability-\(ordinal)/callback"
        case .botRest:
            guard let arm,
                  [.stableBotRepeated, .stableBotDistinct, .aliasMigration, .hotPartition].contains(arm),
                  botRequests == ordinal - 1 else { throw TransportFailure.scriptExhausted }
            let major = arm == .stableBotRepeated || arm == .aliasMigration
                ? 5_001 : 5_000 + ordinal
            expected = "/api/v10/channels/\(major)/messages"
        case .originalEdit:
            guard arm == .continuation, originalEdits == ordinal - 1 else {
                throw TransportFailure.scriptExhausted
            }
            expected = "/api/v10/webhooks/9/reliability-\(ordinal)/messages/@original"
        case .followup:
            guard arm == .continuation, followups == ordinal - 1 else {
                throw TransportFailure.scriptExhausted
            }
            expected = "/api/v10/webhooks/9/reliability-\(ordinal)"
        }
        guard path == expected else { throw TransportFailure.scriptExhausted }
    }

    /// Executes one bounded discovery or callback exchange without a network socket.
    /// - Parameters:
    ///   - request: Production REST request with the path-only synthetic token.
    ///   - context: Original deadline and cancellation authority.
    /// - Returns: A complete discovery JSON or confirmed empty callback response.
    /// - Throws: Unexpected route/body, cancellation or deadline failure.
    func execute<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> HTTPResponse where C.Duration == Duration {
        try context.check()
        if request.method == "GET", request.url.path == "/api/v10/gateway/bot" {
            let payload = "{\"url\":\"wss://gateway.discord.gg\",\"shards\":\(shards),"
                + "\"session_start_limit\":{\"total\":100,\"remaining\":100,"
                + "\"reset_after\":3600000,\"max_concurrency\":2}}"
            return HTTPResponse(status: 200, body: try RequestBody(bytes: Data(payload.utf8),
                contentType: "application/json").makeStream())
        }
        if request.method == "POST", request.url.path.contains("/interactions/"),
           request.url.path.hasSuffix("/callback") {
            try validate(request.url.path, kind: .initial)
            _ = try JSONValue.parse(try await ResponseBody.collect(request.body, maximumBytes: 65_536))
            callbacks += 1
            return HTTPResponse(status: 204, headers: rateHeaders())
        }
        if request.method == "GET", request.url.path.contains("/channels/"),
           request.url.path.hasSuffix("/messages") {
            try validate(request.url.path, kind: .botRest)
            botRequests += 1
            return try messageResponse(#"[]"#, headers: botRateHeaders())
        }
        if request.method == "PATCH", request.url.path.hasSuffix("/messages/@original") {
            try validate(request.url.path, kind: .originalEdit)
            _ = try JSONValue.parse(try await ResponseBody.collect(request.body, maximumBytes: 65_536))
            originalEdits += 1
            return try messageResponse(Self.message)
        }
        if request.method == "POST", request.url.path.contains("/webhooks/") {
            try validate(request.url.path, kind: .followup)
            _ = try JSONValue.parse(try await ResponseBody.collect(request.body, maximumBytes: 65_536))
            followups += 1
            return try messageResponse(Self.message)
        }
        throw TransportFailure.scriptExhausted
    }

    /// Reads physical callback peer admissions, excluding Gateway discovery.
    func callbackCount() -> Int { callbacks }

    /// Reads actual effect and bot-service handoffs, excluding discovery.
    /// - Returns: Callback, bot-major, original-edit and follow-up sends in fixed order.
    func sendCounts() -> (initial: Int, botREST: Int, originalEdit: Int, followup: Int) {
        (callbacks, botRequests, originalEdits, followups)
    }

    /// Emits only the selected reviewed rate-header shape; no values enter diagnostics.
    /// - Returns: Ordered fixed synthetic headers for this arm.
    private func rateHeaders() -> [HTTPHeader] {
        switch arm {
        case .none, .some(.noHeaders): []
        case .some(.bucketOnly): [.init(name: "X-RateLimit-Bucket", value: "reliability")]
        case .some(.remainingOnly): [
            .init(name: "X-RateLimit-Limit", value: "1000000"),
            .init(name: "X-RateLimit-Remaining", value: "999999"),
            .init(name: "X-RateLimit-Reset-After", value: "0.001")]
        default: [
            .init(name: "X-RateLimit-Bucket", value: "reliability"),
            .init(name: "X-RateLimit-Limit", value: "1000000"),
            .init(name: "X-RateLimit-Remaining", value: "999999"),
            .init(name: "X-RateLimit-Reset-After", value: "0.001")]
        }
    }

    /// Supplies learned bucket evidence on the bot route that actually shares an identity.
    /// Hot pressure retains a ten-second restriction so nine majors cannot be silently retired.
    private func botRateHeaders() -> [HTTPHeader] {
        let bucket: String = aliasControl ? (botRequests == 1 ? "alias-a" : "alias-b")
            : arm == .aliasMigration && (botRequests / 128).isMultiple(of: 2)
                ? "alias-a" : arm == .aliasMigration ? "alias-b" : "bot-major"
        let remaining = aliasControl && botRequests == 2 ? "0" : "999999"
        let resetAfter = aliasControl || arm == .hotPartition ? "10" : "0.001"
        return [.init(name: "X-RateLimit-Bucket", value: bucket),
            .init(name: "X-RateLimit-Limit", value: "1000000"),
            .init(name: "X-RateLimit-Remaining", value: remaining),
            .init(name: "X-RateLimit-Reset-After", value: resetAfter)]
    }

    /// Wraps one bounded complete synthetic JSON response for the production decoder.
    /// - Parameter json: Fixed response body owned by this peer.
    /// - Returns: A complete status-200 pull body.
    /// - Throws: Invalid bounded body construction.
    private func messageResponse(_ json: String, headers: [HTTPHeader] = []) throws -> HTTPResponse {
        HTTPResponse(status: 200, headers: headers, body: try RequestBody(bytes: Data(json.utf8),
            contentType: "application/json").makeStream())
    }

    /// Exact synthetic Message shape shared by original edits and follow-ups.
    private static let message =
        #"{"id":"7","channel_id":"4","author":{"id":"5","username":"local","discriminator":"0","avatar":null},"content":"local","timestamp":"2026-10-18T12:00:00Z","edited_timestamp":null,"tts":false,"mention_everyone":false,"mentions":[],"mention_roles":[],"attachments":[],"embeds":[],"pinned":false,"type":20}"#
}

/// Selects a fixed socket exactly once per physical shard connection.
private actor ReliabilitySocketSelection {
    private let sockets: [ReliabilitySocket]
    private var next = 0

    /// Retains one or two bounded scripted sockets for the selected topology.
    /// - Parameter sockets: Fixed physical peers; no later socket is synthesized.
    init(sockets: [ReliabilitySocket]) { self.sockets = sockets }

    /// Assigns the next socket to one actual production dial, refusing excess attempts.
    /// - Returns: A unique selected peer connection.
    /// - Throws: An unexpected reconnect or extra shard dial.
    func take() throws -> ReliabilitySocket {
        guard next < sockets.count else { throw TransportFailure.scriptExhausted }
        defer { next += 1 }
        return sockets[next]
    }
}

/// Routes fixed selected sockets to real Gateway shards without opening a network connection.
private struct ReliabilitySocketTransport: WebSocketTransport {
    private let selection: ReliabilitySocketSelection

    /// Binds the one-shard probe's sole physical socket.
    /// - Parameter socket: Selected one-generation peer.
    init(socket: ReliabilitySocket) { selection = ReliabilitySocketSelection(sockets: [socket]) }

    /// Binds the exact discovered mixed-shard socket set.
    /// - Parameter sockets: Fixed physical peers in dial order.
    init(sockets: [ReliabilitySocket]) { selection = ReliabilitySocketSelection(sockets: sockets) }

    /// Transfers the in-memory socket after checking the production upgrade deadline.
    /// - Parameters:
    ///   - request: Validated Gateway upgrade URL, not retained by the fixture.
    ///   - context: Connection deadline and cancellation context.
    /// - Returns: The selected single-owner socket.
    /// - Throws: A canceled or expired connection context.
    func connectWebSocket<C: Clock>(_ request: HTTPRequest, context: TransportContext<C>) async throws
        -> any WebSocketConnection where C.Duration == Duration {
        try context.check()
        return try await selection.take()
    }
}

/// Bounded synthetic WebSocket frames, preserving Hello/Identify/READY trust order.
private actor ReliabilitySocket: WebSocketSessionConnection {
    private var input = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(8))
    private var first = true
    private var identified = false
    private var closed = false
    private var bufferedFrames = 0
    private var bufferedBytes = 0
    private let heartbeatMilliseconds: Int
    private let autoACK: Bool
    private let progress: ReliabilityArmProgress?
    private var beats = 0
    private var deliveredACKs = 0

    /// Configures an inert bounded scripted peer with optional real heartbeat replies.
    /// - Parameters:
    ///   - heartbeatMilliseconds: Positive finite Hello cadence.
    ///   - autoACK: Whether an actual outbound heartbeat schedules one inbound ACK.
    init(heartbeatMilliseconds: Int = 3_600_000, autoACK: Bool = false,
         progress: ReliabilityArmProgress? = nil) {
        self.heartbeatMilliseconds = heartbeatMilliseconds
        self.autoACK = autoACK
        self.progress = progress
    }

    /// Offers one complete bounded frame or refuses fixture overflow.
    /// - Parameter json: Synthetic Gateway JSON within the fixed input window.
    /// - Throws: A finite peer error after close or queue exhaustion.
    func emit(_ json: String) throws {
        guard !closed else { throw LoadFailure.unexpectedResponse }
        guard case .enqueued = input.continuation.yield(.text(json)) else {
            throw LoadFailure.unexpectedResponse
        }
        bufferedFrames += 1
        bufferedBytes += json.utf8.count
    }

    /// Counts only the Identify opcode and never retains the encoded credential.
    /// - Parameters:
    ///   - message: Complete production control write.
    ///   - context: Original write deadline and cancellation authority.
    /// - Throws: Invalid control framing or context failure.
    func send<C: Clock>(_ message: WebSocketMessage, context: TransportContext<C>) async throws
        where C.Duration == Duration {
        try context.check()
        guard case .text(let json) = message, case .object(let fields) = try JSONValue.parse(json),
              case .number(let opcode) = fields["op"], let value = Int(opcode.rawValue) else {
            throw LoadFailure.unexpectedResponse
        }
        if value == 2 { identified = true }
        if value == 1 {
            beats += 1
            if autoACK {
                let ack = #"{"op":11,"d":null}"#
                guard case .enqueued = input.continuation.yield(.text(ack)) else {
                    throw LoadFailure.unexpectedResponse
                }
                bufferedFrames += 1
                bufferedBytes += ack.utf8.count
            }
        }
    }

    /// Supplies Hello, then one cooperatively closed single-reader frame stream.
    /// - Parameter context: Socket receive deadline and cancellation authority.
    /// - Returns: Next scripted frame or nil after explicit close.
    /// - Throws: Invalid context, cancellation or deadline failure.
    func receive<C: Clock>(context: TransportContext<C>) async throws -> WebSocketMessage?
        where C.Duration == Duration {
        try context.check()
        if first {
            first = false
            return .text("{\"op\":10,\"d\":{\"heartbeat_interval\":\(heartbeatMilliseconds)}}")
        }
        var iterator = input.stream.makeAsyncIterator()
        let message = await iterator.next()
        if let message {
            bufferedFrames = max(0, bufferedFrames - 1)
            if case .text(let value) = message {
                bufferedBytes = max(0, bufferedBytes - value.utf8.count)
            }
        }
        guard !closed else { return nil }
        let receivedAt = ContinuousClock.now
        if message == .text(#"{"op":11,"d":null}"#) { deliveredACKs += 1 }
        if let progress, let message, case .text(let json) = message,
           case .object(let envelope) = try? JSONValue.parse(json),
           envelope["t"] == .string("INTERACTION_CREATE"),
           case .object(let payload) = envelope["d"],
           case .string(let identifier) = payload["id"], let ordinal = Int(identifier) {
            try await progress.received(ordinal, at: receivedAt)
        }
        return message
    }

    /// Finishes and releases the old bounded ring before the caller joins receive.
    /// A concurrent reader may briefly retain its iterator; runtime join releases it.
    func close() {
        guard !closed else { return }
        closed = true
        input.continuation.finish()
        let empty = AsyncStream<WebSocketMessage>.makeStream(bufferingPolicy: .bufferingOldest(8))
        empty.continuation.finish()
        input = empty
        bufferedFrames = 0
        bufferedBytes = 0
    }
    /// Preserves a resumable session only until the test-selected reconnect close.
    func closeForReconnect() async { close() }
    /// Reports no peer close code from the finite in-memory peer.
    func peerCloseCode() -> Int? { nil }
    /// Reads the actual Identify write bit without retaining its message.
    func didIdentify() -> Bool { identified }
    /// Reads physical socket closure after the runtime has joined.
    func isClosed() -> Bool { closed }
    /// Reads actual enqueued frame and UTF-8 byte ownership from this fixed peer ring.
    func buffered() -> (frames: Int, bytes: Int) { (bufferedFrames, bufferedBytes) }
    /// Reads actual outbound heartbeat writes and inbound ACK deliveries.
    func heartbeatCounts() -> (sent: Int, deliveredACKs: Int) { (beats, deliveredACKs) }
}

/// Exactly one cancellation-safe result for a virtual timer, independent of executor order.
private final class ReliabilitySuspension: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Void, any Error>?
    private var continuation: CheckedContinuation<Void, any Error>?

    /// Reports only a previously published successful boundary, never a cancelled wait.
    var completedSuccessfully: Bool {
        lock.withLock {
            guard let result else { return false }
            if case .success = result { return true }
            return false
        }
    }

    /// Waits until either virtual advancement or caller cancellation resolves this timer.
    /// - Parameter onRegistered: Optional synchronous signal after the waiter is stored.
    /// - Throws: Cancellation when it wins the single completion race.
    func wait(onRegistered: (@Sendable () -> Void)? = nil) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let earlier = lock.withLock { () -> Result<Void, any Error>? in
                    if let result { return result }
                    self.continuation = continuation
                    return nil
                }
                if let earlier { continuation.resume(with: earlier) }
                else { onRegistered?() }
                if Task.isCancelled { resolve(.failure(CancellationError())) }
            }
        } onCancel: { self.resolve(.failure(CancellationError())) }
    }

    /// Publishes only the first timer result, resuming outside the storage lock.
    /// - Parameter value: Successful virtual wake or task cancellation.
    func resolve(_ value: Result<Void, any Error>) {
        let waiter = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            guard result == nil else { return nil }
            result = value
            let waiter = continuation
            continuation = nil
            return waiter
        }
        waiter?.resume(with: value)
    }
}

/// One reusable ordinal completion with synchronous cancellation and no detached cleanup task.
final class ReliabilityOrdinalCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = 0
    private var failed = false
    private var waiter: (ordinal: Int, continuation: CheckedContinuation<Void, any Error>)?

    /// Reports only whether the sole current driver is parked; no ordinal history is exposed.
    var hasWaiter: Bool { lock.withLock { waiter != nil } }

    /// Waits for the selected one-based ordinal, handling completion before registration.
    /// - Parameter ordinal: Current eligible operation; only one waiter may park.
    /// - Throws: Cancellation, a failed operation or overlapping waiter.
    func wait(until ordinal: Int) async throws {
        try Task.checkCancellation()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let immediate = lock.withLock { () -> Result<Void, any Error>? in
                    if completed >= ordinal { return .success(()) }
                    if failed || waiter != nil { return .failure(LoadFailure.unexpectedResponse) }
                    waiter = (ordinal, continuation)
                    return nil
                }
                if let immediate { continuation.resume(with: immediate) }
                if Task.isCancelled { cancel(ordinal) }
            }
        } onCancel: { self.cancel(ordinal) }
        try Task.checkCancellation()
    }

    /// Publishes exact terminal success and releases only the matching parked waiter.
    /// - Parameter ordinal: Completed one-based logical operation.
    func complete(_ ordinal: Int) {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            completed = max(completed, ordinal)
            guard let waiter, waiter.ordinal <= completed else { return nil }
            self.waiter = nil
            return waiter.continuation
        }
        continuation?.resume()
    }

    /// Latches one failed operation so a late waiter cannot park forever.
    /// - Parameter ordinal: Failed current operation, retained only as a terminal bit.
    func fail(_ ordinal: Int) {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            failed = true
            guard let waiter else { return nil }
            self.waiter = nil
            return waiter.continuation
        }
        continuation?.resume(throwing: LoadFailure.unexpectedResponse)
    }

    /// Removes a cancelled matching waiter synchronously from its cancellation handler.
    /// - Parameter ordinal: Original one-based waiter target.
    private func cancel(_ ordinal: Int) {
        let continuation = lock.withLock { () -> CheckedContinuation<Void, any Error>? in
            guard let waiter, waiter.ordinal == ordinal else { return nil }
            self.waiter = nil
            return waiter.continuation
        }
        continuation?.resume(throwing: CancellationError())
    }
}

/// One bounded handler-stage hold, resolved before the next eligible recovery probe.
/// The route task owns its cancellation-safe wait; the driver owns its single release.
private actor ReliabilityRecoveryGate {
    private let parked = ReliabilitySuspension()
    private let releaseSignal = ReliabilitySuspension()
    private var entered = false
    private var released = false

    /// Stops one admitted route before any callback bytes can enter the HTTP peer.
    /// - Throws: Duplicate entry or cancellation while its owner waits for release.
    func park() async throws {
        guard !entered else { throw LoadFailure.unexpectedResponse }
        entered = true
        try await releaseSignal.wait(onRegistered: { [parked] in
            parked.resolve(.success(()))
        })
        released = true
    }

    /// Reads the exact registered-success signal without adding a second indefinite waiter.
    /// - Returns: True only after the route stored its release continuation.
    func isParked() -> Bool { parked.completedSuccessfully }

    /// Resolves the one held route and timestamps its actual known unblock boundary.
    /// - Returns: ContinuousClock instant before the handler waiter is resumed.
    func release() -> ContinuousClock.Instant {
        let instant = ContinuousClock.now
        releaseSignal.resolve(.success(()))
        return instant
    }

    /// Reads only bounded entry and release facts after the route task joins.
    /// - Returns: Whether the actual route parked and later received its release.
    func snapshot() -> (entered: Bool, released: Bool) { (entered, released) }
}

/// One explicitly advanced runtime clock with at most 64 simultaneous owner timers.
/// Measurements use ContinuousClock instead; virtual time only drives expiry and heartbeat policy.
final class ReliabilityClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        let offset: Duration
        /// Adds one signed clock-local offset without mutating the source instant.
        func advanced(by duration: Duration) -> Self { .init(offset: offset + duration) }
        /// Returns signed elapsed time in this same virtual domain.
        func duration(to other: Self) -> Duration { other.offset - offset }
        /// Orders two instants from this clock domain.
        static func < (lhs: Self, rhs: Self) -> Bool { lhs.offset < rhs.offset }
    }
    private struct Timer {
        let deadline: Instant
        let suspension: ReliabilitySuspension
    }
    private let lock = NSLock()
    private var current = Instant(offset: .zero)
    private var sleepers: [UUID: Timer] = [:]

    /// Reads current virtual time without advancing it.
    var now: Instant { lock.withLock { current } }
    /// Reports one-nanosecond arithmetic resolution.
    var minimumResolution: Duration { .nanoseconds(1) }
    /// Counts exact currently retained timer registrations after cancellation cleanup.
    var pendingSleepCount: Int { lock.withLock { sleepers.count } }

    /// Suspends until an external advance or cancellation, with bounded registration.
    /// - Parameters:
    ///   - deadline: Inclusive virtual wake instant.
    ///   - tolerance: Unused; the runner never wakes early.
    /// - Throws: Cancellation or a finite timer-capacity failure.
    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        try Task.checkCancellation()
        let id = UUID(), suspension = ReliabilitySuspension()
        let pending = try lock.withLock { () throws -> Bool in
            guard deadline > current else { return false }
            guard sleepers.count < 64 else { throw LoadFailure.invalidArguments }
            sleepers[id] = Timer(deadline: deadline, suspension: suspension)
            return true
        }
        guard pending else { return }
        defer { _ = lock.withLock { sleepers.removeValue(forKey: id) } }
        try await suspension.wait()
    }

    /// Moves virtual time forward and resolves due timers outside the clock lock.
    /// - Parameter duration: Nonnegative finite elapsed interval.
    /// - Throws: Invalid arguments for negative movement.
    func advance(by duration: Duration) throws {
        guard duration >= .zero else { throw LoadFailure.invalidArguments }
        let due = lock.withLock { () -> [ReliabilitySuspension] in
            current = current.advanced(by: duration)
            let ready = sleepers.filter { $0.value.deadline <= current }
            for id in ready.keys { sleepers.removeValue(forKey: id) }
            return ready.values.map(\.suspension)
        }
        for timer in due { timer.resolve(.success(())) }
    }
}
