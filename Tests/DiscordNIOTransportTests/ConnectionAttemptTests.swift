// File: Tests/DiscordNIOTransportTests/ConnectionAttemptTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Testing
@testable import DiscordNIOTransport
import NIOCore
import NIOEmbedded
import NIOConcurrencyHelpers
@testable import NIOPosix

/// Deterministic cancellation-latch tests without sockets, clocks or host threads.
@Suite private struct ConnectionAttemptTests {
    /// Cancellation schedules exactly one close whether it precedes or follows
    /// channel installation. A held-close spy keeps the channel pipeline observable
    /// so repeated cancellation cannot hide behind native closed-channel behavior.
    /// - Parameter installFirst: Whether a channel exists before cancellation.
    /// Fixture cleanup forwards the held close; unexpected cleanup errors fail the test.
    @Test(arguments: [false, true])
    func cancellationSchedulesOneClose(_ installFirst: Bool) {
        let observer = HeldCloseObserver()
        let channel = EmbeddedChannel(handler: observer)
        defer {
            observer.forwardClose = true
            do { _ = try channel.finish() } catch { Issue.record(error) }
        }
        let attempt = NIOConnectionAttempt()
        if installFirst { attempt.install(channel) }
        attempt.cancel()
        attempt.cancel()
        if !installFirst {
            #expect(observer.closes == 0)
            attempt.install(channel)
        }
        channel.embeddedEventLoop.run()
        #expect(observer.closes == 1)
        for _ in 0..<16 { attempt.cancel() }
        channel.embeddedEventLoop.run()
        #expect(observer.closes == 1)
    }

    /// Two embedded dial candidates arrive a simulated 250 ms apart. Cancellation
    /// must close both live sockets before a winner is selected, even when the
    /// first candidate is still held by the connector.
    /// - Throws: Embedded channel setup failure.
    @Test func cancellationBeforeSelectionClosesEveryCandidate() throws {
        let race = try NIORace()
        defer { race.finish() }
        race.attempt.install(race.a)
        race.loop.scheduleTask(in: .milliseconds(250)) { race.attempt.install(race.b) }
        race.loop.advanceTime(by: .milliseconds(250))
        race.attempt.cancel()
        race.loop.run()
        #expect(!race.a.isActive && !race.b.isActive)
        #expect(race.aClose.closes == 1 && race.bClose.closes == 1)
    }

    /// Selection closes the losing candidate first; terminal cancellation then
    /// closes the selected live socket, for either Happy Eyeballs dial winner.
    /// - Parameter secondWins: Whether the 250 ms delayed candidate is selected.
    /// - Throws: Selection or native-close fixture failure.
    @Test(arguments: [false, true])
    func selectedChannelOwnsCancellation(_ secondWins: Bool) throws {
        let race = try NIORace()
        defer { race.finish() }
        race.attempt.install(race.a)
        race.loop.scheduleTask(in: .milliseconds(250)) { race.attempt.install(race.b) }
        race.loop.advanceTime(by: .milliseconds(250))
        let winner = secondWins ? race.b : race.a
        let loser = secondWins ? race.a : race.b
        let winnerClose = secondWins ? race.bClose : race.aClose
        let loserClose = secondWins ? race.aClose : race.bClose
        try race.attempt.select(winner)
        race.loop.run()
        #expect(winner.isActive && !loser.isActive && loserClose.inactive)
        race.attempt.cancel()
        race.attempt.cancel()
        race.loop.run()
        let winnerCloseCompleted = winnerClose.inactive
        let loserClosed = loserClose.inactive
        #expect(!winner.isActive && winnerCloseCompleted && loserClosed)
        #expect(winnerClose.closes == 1 && loserClose.closes == 1)
    }

    /// A terminal latch before the first install or between staggered installs
    /// closes every arrival once and rejects a later selection.
    /// - Parameter beforeFirst: Whether cancellation precedes candidate A.
    /// - Throws: Embedded channel setup failure.
    @Test(arguments: [false, true])
    func cancellationBeforeOrBetweenInstalls(_ beforeFirst: Bool) throws {
        let race = try NIORace()
        defer { race.finish() }
        if beforeFirst { race.attempt.cancel() }
        race.attempt.install(race.a)
        if !beforeFirst { race.attempt.cancel() }
        race.loop.scheduleTask(in: .milliseconds(250)) { race.attempt.install(race.b) }
        race.loop.advanceTime(by: .milliseconds(250))
        #expect(!race.a.isActive && !race.b.isActive)
        #expect(throws: NIOAdapterFailure.connectionFailed) { try race.attempt.select(race.a) }
        #expect(race.aClose.closes == 1 && race.bClose.closes == 1)
    }

    /// An arriving loser after selection closes immediately. A stale or already
    /// closed candidate cannot replace the winner or escape the terminal latch.
    /// - Throws: Live winner selection.
    @Test func lateCandidateCannotReplaceWinner() throws {
        let race = try NIORace()
        defer { race.finish() }
        race.attempt.install(race.a)
        try race.attempt.select(race.a)
        race.loop.scheduleTask(in: .milliseconds(250)) { race.attempt.install(race.b) }
        race.loop.advanceTime(by: .milliseconds(250))
        #expect(race.a.isActive && !race.b.isActive)
        #expect(throws: NIOAdapterFailure.connectionFailed) { try race.attempt.select(race.b) }
        race.attempt.cancel()
        race.loop.run()
        #expect(!race.a.isActive && race.aClose.closes == 1 && race.bClose.closes == 1)
    }

    /// A candidate that closes before connector selection cannot be returned as
    /// a valid wire, even if its registration was previously live.
    /// - Throws: Embedded channel setup failure.
    @Test func inactiveCandidateCannotWin() throws {
        let race = try NIORace()
        defer { race.finish() }
        race.attempt.install(race.a)
        race.a.close(promise: nil)
        race.loop.run()
        #expect(throws: NIOAdapterFailure.connectionFailed) { try race.attempt.select(race.a) }
    }

    /// The pinned Happy Eyeballs connector really starts a second embedded dial
    /// after 250 ms. Either returned candidate owns terminal cancellation; the
    /// other candidate closes and cannot settle a different typed result.
    /// - Parameter secondWins: Which held connector completion is released first.
    /// - Throws: Fixture setup, selection or an unexpected connector result.
    @Test(arguments: [false, true])
    func pinnedConnectorSelectsEitherWinner(_ secondWins: Bool) throws {
        let race = PinnedNIORace()
        defer { race.finish() }
        let result = try race.start()
        let candidates = try #require(race.candidates.withLockedValue { $0.count == 2 ? $0 : nil })
        let winner = candidates[secondWins ? 1 : 0]
        let loser = candidates[secondWins ? 0 : 1]
        winner.connect.succeed()
        race.loop.run()
        let returned = try result.wait()
        #expect(returned.0 === winner.channel && returned.1 == winner.id)
        try race.attempt.select(returned.0)
        race.loop.run()
        #expect(loser.close.inactive && winner.channel.isActive)
        race.attempt.cancel()
        race.loop.run()
        #expect(!winner.channel.isActive && winner.close.inactive && loser.close.inactive)
        #expect(winner.close.closes == 1 && loser.close.closes == 1)
    }

    /// A candidate failure after the 250 ms stagger cannot choose or close the
    /// remaining live dial; both failed candidates leave no active socket.
    /// - Parameter bothFail: Whether the second held dial also fails.
    /// - Throws: Fixture setup or an unexpected connector result.
    @Test(arguments: [false, true])
    func pinnedConnectorLosingFailure(_ bothFail: Bool) throws {
        let race = PinnedNIORace()
        defer { race.finish() }
        let result = try race.start()
        let candidates = try #require(race.candidates.withLockedValue { $0.count == 2 ? $0 : nil })
        candidates[0].connect.fail()
        race.loop.run()
        if bothFail {
            candidates[1].connect.fail()
            race.loop.run()
            #expect(throws: (any Error).self) { _ = try result.wait() }
            race.attempt.cancel()
        } else {
            candidates[1].connect.succeed()
            race.loop.run()
            let returned = try result.wait()
            #expect(returned.0 === candidates[1].channel && returned.1 == candidates[1].id)
            try race.attempt.select(returned.0)
            race.attempt.cancel()
        }
        race.loop.run()
        #expect(candidates.allSatisfy { !$0.channel.isActive && $0.close.inactive })
    }

    /// The second channel is installed before its initializer future suspends.
    /// Winner selection and cancellation close that registered loser even
    /// while its connector initializer result remains held.
    /// - Throws: Fixture setup or an unexpected connector/close result.
    @Test func pinnedConnectorLateInitializerAfterStop() throws {
        let race = PinnedNIORace()
        defer { race.finish() }
        let result = try race.start(holdSecondInitializer: true)
        let candidates = try #require(race.candidates.withLockedValue { $0.count == 2 ? $0 : nil })
        #expect(race.hasHeldInitializer)
        let closed = NIOLockedValueBox(0)
        for candidate in candidates {
            candidate.channel.closeFuture.whenComplete { _ in closed.withLockedValue { $0 += 1 } }
        }
        candidates[0].connect.succeed()
        race.loop.run()
        let returned = try result.wait()
        #expect(returned.0 === candidates[0].channel)
        try race.attempt.select(returned.0)
        race.attempt.cancel()
        race.loop.run()
        #expect(closed.withLockedValue { $0 } == 2)
        race.finishHeldInitializer()
        race.loop.run()
        #expect(candidates.allSatisfy { !$0.channel.isActive })
    }

    /// A thread-safe virtual event loop proves joined cleanup remains pending
    /// after channel closure until a held initializer callback settles.
    /// - Throws: Embedded channel setup or final cleanup failure.
    @Test func initializerCompletionPrecedesJoin() async throws {
        let loop = NIOAsyncTestingEventLoop()
        let channel = await NIOAsyncTestingChannel(handlers: [], loop: loop)
        let attempt = NIOConnectionAttempt()
        let held = loop.makePromise(of: Int.self)
        attempt.install(channel)
        _ = attempt.trackInitialization(held.futureResult)
        attempt.cancel()
        await loop.run()
        let joined = NIOLockedValueBox(false)
        let started = NIOLockedValueBox(false)
        let joiner = Task {
            started.withLockedValue { $0 = true }
            await attempt.joinClosure()
            joined.withLockedValue { $0 = true }
        }
        for _ in 0..<100 where !started.withLockedValue({ $0 }) { await Task.yield() }
        #expect(started.withLockedValue { $0 })
        for _ in 0..<20 { await Task.yield() }
        #expect(!joined.withLockedValue { $0 })
        held.succeed(1)
        await loop.run()
        await joiner.value
        #expect(joined.withLockedValue { $0 })
        _ = try await channel.finish(acceptAlreadyClosed: true)
    }
}

/// Local pinned-connector race: scripted address resolution, two held embedded
/// connect operations and the real attempt latch. No DNS lookup or socket occurs.
private final class PinnedNIORace {
    let loop = EmbeddedEventLoop()
    let attempt = NIOConnectionAttempt()
    let candidates = NIOLockedValueBox<[PinnedCandidate]>([])
    private let resolver: PinnedResolver
    private let heldInitializer = NIOLockedValueBox<EventLoopPromise<(any Channel, Int)>?>(nil)

    /// Whether the second candidate's channel initializer remains held.
    var hasHeldInitializer: Bool { heldInitializer.withLockedValue { $0 != nil } }

    /// Creates the resolver on the fixture's virtual event loop.
    init() { resolver = PinnedResolver(loop: loop) }

    /// Starts the actual NIO connector and releases both address results. The
    /// first held channel starts immediately; the second starts at 250 ms.
    /// - Returns: Future with the connector-selected channel and initializer ID.
    /// - Throws: Invalid embedded fixture addresses.
    /// - Parameter holdSecondInitializer: Suspend the second builder only after
    ///   its channel has been installed in the attempt latch.
    func start(holdSecondInitializer: Bool = false) throws -> EventLoopFuture<(any Channel, Int)> {
        let attempt = self.attempt
        let candidates = self.candidates
        let heldInitializer = self.heldInitializer
        let connector = HappyEyeballsConnector<Int>(resolver: resolver, loop: loop,
                                                    host: "fixture.invalid", port: 80,
                                                    connectTimeout: .seconds(10)) { loop, family in
            let close = HeldCloseObserver()
            close.forwardClose = true
            let connect = HeldConnect()
            let channel = EmbeddedChannel(handlers: [close, connect], loop: loop as! EmbeddedEventLoop)
            let id = family == .inet6 ? 0 : 1
            attempt.install(channel)
            candidates.withLockedValue { $0.append(PinnedCandidate(id: id, channel: channel, connect: connect, close: close)) }
            if id == 1 && holdSecondInitializer {
                let promise = loop.makePromise(of: (any Channel, Int).self)
                heldInitializer.withLockedValue { $0 = promise }
                return attempt.trackInitialization(promise.futureResult)
            }
            return attempt.trackInitialization(loop.makeSucceededFuture((channel, id)))
        }
        let result = connector.resolveAndConnect()
        loop.run()
        resolver.v6.succeed([try SocketAddress(ipAddress: "::1", port: 80)])
        resolver.v4.succeed([try SocketAddress(ipAddress: "127.0.0.1", port: 80)])
        loop.run()
        loop.advanceTime(by: .milliseconds(250))
        return result
    }

    /// Delivers a previously held initializer result after owner cleanup.
    func finishHeldInitializer() {
        guard let promise = heldInitializer.withLockedValue({ value in
            let pending = value; value = nil; return pending
        }), let candidate = candidates.withLockedValue({ $0.first(where: { $0.id == 1 }) }) else { return }
        promise.succeed((candidate.channel, candidate.id))
    }

    /// Closes any fixture channels and drains scheduled event-loop work.
    func finish() {
        attempt.cancel()
        loop.run()
        finishHeldInitializer()
        loop.run()
        for candidate in candidates.withLockedValue({ $0 }) {
            do { _ = try candidate.channel.finish(acceptAlreadyClosed: true) }
            catch { Issue.record(error) }
        }
    }
}

/// One typed initializer result retained only by the test's embedded connector.
/// The unchecked sendability is safe because all mutable handler state is used
/// only while advancing the fixture's single embedded event loop.
private final class PinnedCandidate: @unchecked Sendable {
    let id: Int
    let channel: EmbeddedChannel
    let connect: HeldConnect
    let close: HeldCloseObserver

    /// Retains the channel and its held callbacks under one candidate identity.
    /// - Parameters:
    ///   - id: Address-family candidate ID returned by the typed connector.
    ///   - channel: Embedded channel with no OS socket.
    ///   - connect: Held connect completion.
    ///   - close: Observable native close callback.
    init(id: Int, channel: EmbeddedChannel, connect: HeldConnect, close: HeldCloseObserver) {
        self.id = id; self.channel = channel; self.connect = connect; self.close = close
    }
}

/// Promise-backed resolver supplies both address families without DNS.
private final class PinnedResolver: Resolver, Sendable {
    let v4: EventLoopPromise<[SocketAddress]>
    let v6: EventLoopPromise<[SocketAddress]>

    /// Creates independent A and AAAA results on the embedded event loop.
    /// - Parameter loop: Virtual event loop used by the connector.
    init(loop: EventLoop) {
        v4 = loop.makePromise(); v6 = loop.makePromise()
    }

    /// Returns the script's IPv4 result without starting a lookup.
    /// - Parameters:
    ///   - host: Ignored script host.
    ///   - port: Ignored script port.
    /// - Returns: Held IPv4 resolution future.
    func initiateAQuery(host: String, port: Int) -> EventLoopFuture<[SocketAddress]> { v4.futureResult }

    /// Returns the script's IPv6 result without starting a lookup.
    /// - Parameters:
    ///   - host: Ignored script host.
    ///   - port: Ignored script port.
    /// - Returns: Held IPv6 resolution future.
    func initiateAAAAQuery(host: String, port: Int) -> EventLoopFuture<[SocketAddress]> { v6.futureResult }

    /// Stops future resolution work; both existing promises belong to the fixture.
    func cancelQueries() {}
}

/// Holds the native connect future until the test selects a completion order.
private final class HeldConnect: ChannelOutboundHandler {
    typealias OutboundIn = ByteBuffer
    private var pending: (ChannelHandlerContext, SocketAddress, EventLoopPromise<Void>?)?

    /// Captures the connector's request without activating the embedded channel.
    /// - Parameters:
    ///   - context: Candidate's event-loop pipeline context.
    ///   - to: Scripted local address.
    ///   - promise: Native connect completion held for the test.
    func connect(context: ChannelHandlerContext, to: SocketAddress, promise: EventLoopPromise<Void>?) {
        pending = (context, to, promise)
    }

    /// Forwards the held connect to the embedded core, making the channel active.
    func succeed() {
        guard let (context, address, promise) = pending else { return }
        pending = nil
        context.connect(to: address, promise: promise)
    }

    /// Rejects the held connect and closes its candidate without peer assistance.
    func fail() {
        guard let (context, _, promise) = pending else { return }
        pending = nil
        promise?.fail(NIOAdapterFailure.connectionFailed)
        context.close(promise: nil)
    }
}

/// Two candidate channels on one virtual event loop; no DNS or public socket exists.
private final class NIORace {
    let loop = EmbeddedEventLoop()
    let attempt = NIOConnectionAttempt()
    let aClose = HeldCloseObserver()
    let bClose = HeldCloseObserver()
    let a: EmbeddedChannel
    let b: EmbeddedChannel

    /// Creates and activates both candidates without advancing the held
    /// connector's virtual 250 ms stagger.
    /// - Throws: Embedded address or channel setup failure.
    init() throws {
        a = EmbeddedChannel(handlers: [aClose], loop: loop)
        b = EmbeddedChannel(handlers: [bClose], loop: loop)
        aClose.forwardClose = true
        bClose.forwardClose = true
        let address = try SocketAddress(ipAddress: "127.0.0.1", port: 1)
        try a.connect(to: address).wait()
        try b.connect(to: address).wait()
    }

    /// Joins the remaining embedded callbacks and closes fixture channels.
    func finish() {
        loop.run()
        do { _ = try a.finish(acceptAlreadyClosed: true) } catch { Issue.record(error) }
        do { _ = try b.finish(acceptAlreadyClosed: true) } catch { Issue.record(error) }
    }
}

/// Counts native-close requests without removing itself from the embedded pipeline.
private final class HeldCloseObserver: ChannelDuplexHandler {
    typealias InboundIn = ByteBuffer
    typealias OutboundIn = ByteBuffer
    var closes = 0
    var inactive = false
    var forwardClose = false

    /// Records the native channel-inactive callback after a forwarded close.
    /// - Parameter context: Embedded channel event loop context.
    func channelInactive(context: ChannelHandlerContext) {
        inactive = true
        context.fireChannelInactive()
    }

    /// Holds operation closes for observation, then forwards final fixture cleanup.
    /// - Parameters:
    ///   - context: Synchronous embedded event-loop context; no concurrent use occurs.
    ///   - mode: Requested native closure mode, preserved during final cleanup.
    ///   - promise: Optional completion; held closes complete without closing the core.
    func close(context: ChannelHandlerContext, mode: CloseMode, promise: EventLoopPromise<Void>?) {
        closes += 1
        if forwardClose { context.close(mode: mode, promise: promise) }
        else { promise?.succeed(()) }
    }
}
