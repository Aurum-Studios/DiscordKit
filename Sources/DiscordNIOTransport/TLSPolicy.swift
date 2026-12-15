// File: Sources/DiscordNIOTransport/TLSPolicy.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import Foundation
import NIOCore
import NIOConcurrencyHelpers
import NIOHTTP1
import NIOSSL
import DiscordTransport

/// Redacted adapter failures. Native errors may contain URLs, headers or paths and
/// are intentionally not retained. This layer never retries an uncertain send.
public enum NIOAdapterFailure: Error, Equatable, Sendable {
    case invalidRequest
    case capacityExceeded
    case requestTooLarge
    case responseTooLarge
    case invalidResponse
    case connectionFailed
    case upgradeRejected
    case invalidFrame
    case messageTooLarge
}

extension NIOAdapterFailure: HTTPTransportAdmissionFailure {
    /// Preserve pool exhaustion and invalid uploads while the submission gate remains closed.
    package var isPreflightRefusal: Bool { self == .capacityExceeded || self == .invalidRequest }
}

/// Full certificate-chain and hostname verification, with optional explicit roots.
/// There is deliberately no insecure verification mode or client-certificate API.
public struct TLSPolicy: Sendable {
    let context: NIOSSLContext

    /// Prepares the TLS context once, before opening sockets.
    /// - Parameter additionalTrustRootsPEM: Optional PEM trust-anchor bytes. When
    ///   supplied these replace system roots, for private PKI/local tests; `nil`
    ///   selects NIOSSL's platform default roots. Never pass an untrusted peer's
    ///   certificate here merely to suppress a verification failure.
    /// - Throws: `NIOAdapterFailure.connectionFailed` for malformed certificates or
    ///   unavailable TLS configuration. No certificate text is included in errors.
    public init(additionalTrustRootsPEM: [UInt8]? = nil) throws {
        do {
            var configuration = TLSConfiguration.makeClientConfiguration()
            configuration.certificateVerification = .fullVerification
            configuration.minimumTLSVersion = .tlsv12
            if let additionalTrustRootsPEM {
                configuration.trustRoots = .certificates(try NIOSSLCertificate.fromPEMBytes(additionalTrustRootsPEM))
            }
            context = try NIOSSLContext(configuration: configuration)
        } catch { throw NIOAdapterFailure.connectionFailed }
    }
}

/// Shared wire validation; authentication and Discord endpoint policy stay above
/// transport. Requests use origin-form targets and adapter-owned framing headers.
struct NIORequestTarget: Sendable, Hashable {
    let host: String
    let port: Int
    let secure: Bool
    let path: String
    let hostHeader: String

    /// Validates a destination without resolving DNS or exposing it in failures.
    /// - Parameters:
    ///   - request: Request with a valid method, URL and ordered wire headers.
    ///   - webSocket: Whether to require ws/wss instead of http/https schemes.
    ///   - headerLimit: Maximum UTF-8 bytes across names and values, including Host.
    /// - Throws: `invalidRequest` for credentials/fragments, invalid ports, wire
    ///   syntax, excessive headers or caller-owned framing/upgrade fields.
    init(_ request: HTTPRequest, webSocket: Bool = false, headerLimit: Int) throws {
        guard let parts = URLComponents(url: request.url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(),
              let host = parts.host, !host.isEmpty,
              host.utf8.allSatisfy({ $0 > 32 && $0 != 127 }),
              // Foundation can leave an encoded control byte in `host`.
              let decodedHost = parts.percentEncodedHost?.removingPercentEncoding,
              decodedHost.utf8.allSatisfy({ $0 > 32 && $0 != 127 }),
              parts.user == nil, parts.password == nil, parts.fragment == nil,
              (webSocket ? ["ws", "wss"] : ["http", "https"]).contains(scheme),
              Self.isToken(request.method), !webSocket || request.method == "GET",
              !webSocket || request.body == nil else { throw NIOAdapterFailure.invalidRequest }
        let secure = scheme == "https" || scheme == "wss"
        let port = parts.port ?? (secure ? 443 : 80)
        guard (1...65535).contains(port) else { throw NIOAdapterFailure.invalidRequest }
        self.host = host.hasPrefix("[") ? String(host.dropFirst().dropLast()) : host
        self.port = port
        self.secure = secure
        let literal = self.host.contains(":") ? "[\(self.host)]" : self.host
        self.hostHeader = port == (secure ? 443 : 80) ? literal : "\(literal):\(port)"
        path = (parts.percentEncodedPath.isEmpty ? "/" : parts.percentEncodedPath)
            + (parts.percentEncodedQuery.map { "?" + $0 } ?? "")
        var size = hostHeader.utf8.count + 4
        let reserved = ["host", "content-length", "transfer-encoding", "connection", "upgrade", "expect", "trailer", "te"]
        for header in request.headers {
            guard Self.isToken(header.name),
                  header.value.utf8.allSatisfy({ $0 == 9 || ($0 >= 32 && $0 != 127) }),
                  !reserved.contains(header.name.lowercased()),
                  !webSocket || !header.name.lowercased().hasPrefix("sec-websocket-") else {
                throw NIOAdapterFailure.invalidRequest
            }
            guard header.name.utf8.count <= headerLimit - min(size, headerLimit) else {
                throw NIOAdapterFailure.invalidRequest
            }
            size += header.name.utf8.count
            guard header.value.utf8.count <= headerLimit - min(size, headerLimit) else {
                throw NIOAdapterFailure.invalidRequest
            }
            size += header.value.utf8.count
        }
        guard size <= headerLimit, path.utf8.count <= headerLimit else { throw NIOAdapterFailure.invalidRequest }
    }

    /// Recognizes RFC HTTP token bytes using ASCII only.
    /// - Parameter value: Nonempty method or header field name to validate.
    /// - Returns: Whether every byte is a permitted token character.
    static func isToken(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0)
                || Array("!#$%&'*+-.^_`|~".utf8).contains($0)
        }
    }
}

/// A cancellation latch installed before TCP connect completes. Happy Eyeballs
/// may initialize several channels before returning one; each remains owned until
/// selection, native closure, or terminal cancellation. A late channel closes.
final class NIOConnectionAttempt: Sendable {
    private struct State: Sendable {
        var channels: [ObjectIdentifier: any Channel] = [:]
        var closing: Set<ObjectIdentifier> = []
        var initializers: [UUID: EventLoopFuture<Void>] = [:]
        var selected: ObjectIdentifier?
        var cancelled = false
    }
    private let state = NIOLockedValueBox(State())

    /// Registers one candidate before channel initialization can suspend. A
    /// completed close forgets its identity without retaining this attempt.
    /// - Parameter channel: Operation-owned candidate channel.
    func install(_ channel: any Channel) {
        let id = ObjectIdentifier(channel)
        let installed = state.withLockedValue { state in
            guard state.channels[id] == nil else { return false }
            state.channels[id] = channel
            if state.cancelled || state.selected != nil {
                Self.scheduleClose(id, state: &state)
            }
            return true
        }
        guard installed else { return }
        channel.closeFuture.whenComplete { [weak self] _ in self?.forget(id) }
    }

    /// Selects the connected live candidate and retires all losing candidates.
    /// The selection and cancellation latch share one lock, so cancellation cannot
    /// subsequently retarget a losing socket or return a stale winner.
    /// - Parameter channel: Exact channel returned by the typed connector.
    /// - Throws: `NIOAdapterFailure.connectionFailed` for a stale, inactive or
    ///   cancelled candidate.
    func select(_ channel: any Channel) throws {
        let id = ObjectIdentifier(channel)
        try state.withLockedValue { state in
            guard !state.cancelled, state.selected == nil,
                  state.channels[id] != nil, channel.isActive else {
                throw NIOAdapterFailure.connectionFailed
            }
            state.selected = id
            for loser in state.channels.keys where loser != id {
                Self.scheduleClose(loser, state: &state)
            }
        }
    }

    /// Terminates pending connect/read/write without blocking the calling executor.
    /// Before selection all live candidates close; afterward only the selected
    /// channel is targeted, since selection already closed the losers. Each native
    /// close is scheduled once while holding the latch so cleanup cannot overtake
    /// a preempted cancellation submission. Future installs observe cancellation.
    func cancel() {
        state.withLockedValue { state in
            guard !state.cancelled else { return }
            state.cancelled = true
            if let selected = state.selected {
                Self.scheduleClose(selected, state: &state)
            } else {
                for id in state.channels.keys { Self.scheduleClose(id, state: &state) }
            }
        }
    }

    /// Tracks an initializer future from the point after candidate registration
    /// through pipeline setup. A held initializer remains owned when the connector
    /// has already returned another channel.
    /// - Parameter future: Candidate-local initializer result, successful or failed.
    /// - Returns: The unchanged future for the typed connector.
    func trackInitialization<Output: Sendable>(_ future: EventLoopFuture<Output>) -> EventLoopFuture<Output> {
        let id = UUID()
        let completion = future.eventLoop.makePromise(of: Void.self)
        state.withLockedValue { $0.initializers[id] = completion.futureResult }
        future.whenComplete { [weak self] _ in
            completion.succeed(())
            self?.forgetInitialization(id)
        }
        return future
    }

    /// Joins the candidate-local setup futures before a successful HTTP wire
    /// leaves its lease for idle reuse. Loser channels were closed at selection.
    func joinLosingCandidates() async {
        await joinInitializers()
        let losers = state.withLockedValue { state in
            state.channels.filter { $0.key != state.selected }.map { $0.value }
        }
        for channel in losers { try? await channel.closeFuture.get() }
    }

    /// Joins tracked initializer callbacks and native closure after cancellation
    /// and connector completion. Initializers are registered before their first
    /// suspension, so a held loser cannot escape the channel snapshot.
    func joinClosure() async {
        await joinInitializers()
        let channels = state.withLockedValue { Array($0.channels.values) }
        for channel in channels { try? await channel.closeFuture.get() }
    }

    /// Waits for every candidate-local initializer result currently owned by
    /// this completed connector, including failures that already closed a channel.
    private func joinInitializers() async {
        let initializers = state.withLockedValue { Array($0.initializers.values) }
        for initializer in initializers { try? await initializer.get() }
    }

    /// Schedules one native close while state is locked; the channel's event loop
    /// owns physical closure and its future releases the registration.
    /// - Parameters:
    ///   - id: Identity of one registered channel.
    ///   - state: Locked candidate and close state to mutate.
    private static func scheduleClose(_ id: ObjectIdentifier, state: inout State) {
        guard !state.closing.contains(id), let channel = state.channels[id] else { return }
        state.closing.insert(id)
        channel.eventLoop.execute { channel.close(promise: nil) }
    }

    /// Drops one closed candidate without retaining its channel through a callback cycle.
    /// - Parameter id: Closed channel identity.
    private func forget(_ id: ObjectIdentifier) {
        state.withLockedValue { state in
            state.channels.removeValue(forKey: id)
            state.closing.remove(id)
        }
    }

    /// Removes one settled initializer after waking any concurrent joiner.
    /// - Parameter id: Initializer identity.
    private func forgetInitialization(_ id: UUID) {
        _ = state.withLockedValue { $0.initializers.removeValue(forKey: id) }
    }
}
