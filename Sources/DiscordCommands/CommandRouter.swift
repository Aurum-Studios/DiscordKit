// File: Sources/DiscordCommands/CommandRouter.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordInteractions
import DiscordModels
import Foundation

/// Package-only single-use claim for one exact route and its bounded handler credit.
/// A failed handoff must release the claim; consuming it transfers release to the router.
package struct CommandRouterReservation: Sendable {
    /// Exact router instance that issued this claim.
    fileprivate let owner: UUID
    /// Single-use key in the router's bounded pending map.
    fileprivate let id: UUID
    /// Immutable route identity validated again at consumption.
    fileprivate let key: CommandRouteKey
}

/// An exact, validated route identity. Command types and subcommand paths never collide,
/// and autocomplete, component and modal namespaces are independent. Component and modal
/// custom IDs match by literal UTF-8; command and autocomplete names retain `String` equality.
public struct CommandRouteKey: Sendable, Hashable {
    /// Gives only the custom-ID namespaces literal equality and hashing.
    private enum Name: Sendable, Hashable {
        /// Command or autocomplete name, with ordinary Swift string equivalence.
        case command(String)
        /// Component or modal identifier, without Unicode normalization.
        case customID(LiteralCustomID)

        /// Returns the original text for metadata and retained-size accounting.
        var text: String {
            switch self {
            case .command(let name): name
            case .customID(let id): id.text
            }
        }
    }

    private let kind: Int
    private let commandType: Int
    private let name: Name
    private let path: [String]
    private let focusedOption: String?

    /// Stores a factory-validated route without additional work or resource ownership.
    /// - Parameters:
    ///   - kind: Internal namespace: 2 command, 3 component, 4 autocomplete or 5 modal.
    ///   - commandType: Known command discriminator, or zero for custom-ID routes.
    ///   - name: Validated command name or exact bounded custom ID.
    ///   - path: Zero, one or two validated subcommand path elements.
    ///   - focusedOption: Required validated leaf name only for autocomplete.
    private init(kind: Int, commandType: Int, name: Name, path: [String] = [], focusedOption: String? = nil) {
        self.kind = kind; self.commandType = commandType; self.name = name
        self.path = path; self.focusedOption = focusedOption
    }

    /// Defines an exact command/subcommand route; context-menu and entry-point commands cannot have paths.
    /// - Parameters:
    ///   - name: Valid command name, using the selected type's naming rules.
    ///   - type: Known command kind; defaults to chatInput.
    ///   - path: Empty for a root command, one subcommand, or group followed by subcommand; default empty.
    /// - Returns: Validated identity independent of command ID, registration scope and delivery transport.
    /// - Throws: Invalid-value for invalid names, more than two path segments, or paths on non-slash kinds.
    public static func command(name: String, type: ApplicationCommandType = .chatInput, path: [String] = []) throws -> Self {
        _ = try ApplicationCommandCreate(name: name, type: type,
            description: type == .chatInput || type == .primaryEntryPoint ? "route" : nil)
        guard path.count <= 2, type == .chatInput || path.isEmpty else { throw DiscordError.validation(.invalidValue) }
        for name in path { _ = try ApplicationCommandOptionCreate(type: .subcommand, name: name, description: "route") }
        return Self(kind: 2, commandType: type.rawValue, name: .command(name), path: path)
    }

    /// Defines one focused autocomplete leaf, separate from the corresponding command handler.
    /// - Parameters:
    ///   - name: Valid lowercase slash-command name.
    ///   - path: Root, subcommand, or group/subcommand path, at most two segments; default empty.
    ///   - focusedOption: Exact valid name of the focused string/integer/number leaf.
    /// - Returns: Validated autocomplete key; incomplete values and resolved objects remain available in the context.
    /// - Throws: Invalid-value for invalid names or excessive path depth; no registrations or callbacks occur.
    public static func autocomplete(name: String, path: [String] = [], focusedOption: String) throws -> Self {
        _ = try command(name: name, path: path)
        _ = try ApplicationCommandOptionCreate(type: .string, name: focusedOption, description: "route")
        return Self(kind: 4, commandType: ApplicationCommandType.chatInput.rawValue, name: .command(name),
            path: path, focusedOption: focusedOption)
    }

    /// Defines an exact component custom-ID route; no prefix matching, regex work or input capture occurs.
    /// - Parameter customID: Nonempty identifier of at most 100 Unicode scalars, matching Discord's custom_id limit.
    /// - Returns: A component identity that cannot collide with a modal of the same ID.
    /// - Throws: Invalid-value for empty or oversized identifiers; actual component values are not retained in this key.
    public static func component(customID: String) throws -> Self {
        guard (1...100).contains(customID.unicodeScalars.count) else { throw DiscordError.validation(.invalidValue) }
        return Self(kind: 3, commandType: 0, name: .customID(LiteralCustomID(customID)))
    }

    /// Defines an exact submitted-modal custom-ID route without routing display-only component embeds.
    /// - Parameter customID: Exact identifier of 1...100 Unicode scalars.
    /// - Returns: Validated modal namespace identity; modal inputs stay on the typed context.
    /// - Throws: Invalid-value for empty or oversized custom IDs.
    public static func modal(customID: String) throws -> Self {
        guard (1...100).contains(customID.unicodeScalars.count) else { throw DiscordError.validation(.invalidValue) }
        return Self(kind: 5, commandType: 0, name: .customID(LiteralCustomID(customID)))
    }

    /// Exact inert route identity for deterministic catalogs and retained-text admission.
    /// The object contains the namespace, command discriminator, name, ordered path and optional
    /// focused option. It includes author metadata only and never submitted interaction values.
    public var metadata: JSONValue {
        var fields: [String: JSONValue] = ["kind": .string(String(kind)),
            "command_type": .string(String(commandType)), "name": .string(name.text),
            "path": .array(path.map(JSONValue.string))]
        if let focusedOption { fields["focused_option"] = .string(focusedOption) }
        return .object(fields)
    }

    /// Accounts retained variable-sized route text before router adoption.
    /// - Returns: UTF-8 name, path and focused-leaf bytes; fixed structure overhead is bounded by maximumRoutes.
    fileprivate func retainedTextBytes() -> Int { name.text.utf8.count + path.reduce(0) { $0 + $1.utf8.count } + (focusedOption?.utf8.count ?? 0) }

    /// Selects one exact route from a normalized authenticated context without executing application work.
    /// - Parameter interaction: Already authenticated HTTP or trusted Gateway interaction; unknown types are unhandled.
    /// - Returns: Validated route or nil for unsupported, malformed, ambiguous or incomplete command paths/focus.
    ///   Inspection is bounded to three levels of at most 25 siblings; submitted values never become route keys.
    package static func incoming(_ interaction: Interaction) -> Self? {
        guard case .value(let data) = interaction.data else { return nil }
        switch (interaction.type.knownValue, data) {
        case (.applicationCommand, .command(let command)), (.applicationCommandAutocomplete, .command(let command)):
            guard let type = command.type.knownValue else { return nil }
            var path: [String] = [], options: [InteractionCommandOption]
            switch command.options {
            case .absent: options = []
            case .value(let supplied): options = supplied
            case .null: return nil
            }
            for depth in 0...2 {
                guard options.count <= 25, Set(options.map(\.name)).count == options.count else { return nil }
                let containers = options.filter { $0.type.knownValue == .subcommand || $0.type.knownValue == .subcommandGroup }
                guard !containers.isEmpty else { break }
                guard depth < 2, containers.count == 1, options.count == 1,
                      let container = containers.first, container.focused == .absent, container.value == .absent,
                      (depth == 0 || container.type.knownValue == .subcommand),
                      !(depth == 1 && path.count == 1 && options.first?.type.knownValue == .subcommandGroup) else { return nil }
                let children: [InteractionCommandOption]
                switch container.options {
                case .absent: children = []
                case .value(let supplied): children = supplied
                case .null: return nil
                }
                if container.type.knownValue == .subcommandGroup {
                    guard children.count == 1, children.first?.type.knownValue == .subcommand else { return nil }
                } else if children.contains(where: { $0.type.knownValue == .subcommand || $0.type.knownValue == .subcommandGroup }) {
                    return nil
                }
                path.append(container.name); options = children
            }
            if interaction.type.knownValue == .applicationCommandAutocomplete {
                let focused = options.filter { $0.focused == .value(true) }
                guard type == .chatInput, focused.count == 1, let leaf = focused.first,
                      [.string, .integer, .number].contains(leaf.type.knownValue) else { return nil }
                return try? autocomplete(name: command.name, path: path, focusedOption: leaf.name)
            }
            return try? self.command(name: command.name, type: type, path: path)
        case (.messageComponent, .component(let component)): return try? self.component(customID: component.customID)
        case (.modalSubmit, .modal(let modal)): return try? self.modal(customID: modal.customID)
        default: return nil
        }
    }
}

/// One exact route and its caller-owned async handler. The context retains its original delivery mechanics.
public struct CommandRoute: Sendable {
    /// Exact validated key; registration does not imply a matching Discord registration exists.
    public let key: CommandRouteKey
    fileprivate let prepare: @Sendable (InteractionContext) throws -> @Sendable () async throws -> Void

    /// Adopts a handler without executing it, registering a Discord command, or starting background work.
    /// - Parameters:
    ///   - key: Validated command/autocomplete/component/modal identity.
    ///   - handler: Cancellation-cooperative application work. Respond through context.responder;
    ///     errors propagate unchanged and do not trigger an invented acknowledgment or auto-defer.
    ///     Configure explicit auto-defer through the interaction lifecycle when the selected kind permits it.
    public init(key: CommandRouteKey, handler: @escaping @Sendable (InteractionContext) async throws -> Void) {
        self.init(key: key, prepare: { context in { try await handler(context) } })
    }

    /// Separates complete synchronous invocation admission from caller-task execution. Preparation
    /// occurs after router admission and before any execution wrapper, without taking response ownership.
    /// - Parameters:
    ///   - key: Exact validated route identity; no registration or remote lookup occurs.
    ///   - prepare: Cancellation-cooperative synchronous envelope/schema validation. Return a fresh
    ///     Sendable operation capturing only this invocation's admitted values. Preparation must perform
    ///     no acknowledgement, handler execution, tasks or I/O. Throwing prevents all execution wrappers.
    ///     The returned operation owns the existing asynchronous handler and response behavior.
    public init(key: CommandRouteKey,
        prepare: @escaping @Sendable (InteractionContext) throws -> @Sendable () async throws -> Void) {
        self.key = key
        self.prepare = { context in
            let execute = try prepare(context)
            return {
                try await context.checkExecutionAdmission()
                try await execute()
            }
        }
    }

    /// Intercepts admitted execution while preserving the original route's complete preparation.
    /// Construction is inert; malformed invocation input throws before the wrapper is entered.
    /// - Parameter wrapper: Caller-task behavior receiving the original context and freshly prepared
    ///   execution. Invoke the operation at most once, or reject by returning/throwing without invoking
    ///   it. Wrappers must honor cancellation; no task, retry, queue, acknowledgement or fallback is
    ///   introduced. Repeated wrapping enters the most recently supplied wrapper first and unwinds
    ///   through normal Swift return/error semantics. Captured application state remains caller-owned.
    /// - Returns: A route with the same exact identity and synchronous validation, retaining this wrapper.
    public func wrappingExecution(_ wrapper: @escaping @Sendable
        (InteractionContext, @escaping @Sendable () async throws -> Void) async throws -> Void) -> CommandRoute {
        let prepare = self.prepare
        return CommandRoute(key: key, prepare: { context in
            let execute = try prepare(context)
            return { try await wrapper(context, execute) }
        })
    }
}

/// Bounded exact routing, independent of DiscordClient and Gateway. Fixed routes cannot grow at runtime.
/// Admission fails immediately when busy; no hidden handler queue or task is created. Share an instance
/// across consumers requiring one aggregate handler bound, and coordinate broader per-identity limits externally.
public actor CommandRouter {
    private let routes: [CommandRouteKey: CommandRoute]
    private let maximumConcurrentHandlers: Int
    private let reservationOwner = UUID()
    private var pendingReservations: [UUID: CommandRouteKey] = [:]
    private var activeHandlers = 0
    private nonisolated let intervals: DiscordIntervalTiming?

    /// Validates fixed route count/text budgets and concurrency without running handlers or network work.
    /// - Parameters:
    ///   - routes: Finite routes with unique exact keys; default no routes. Different namespaces can reuse names.
    ///   - intervals: Optional caller-entry workflow and owner admission/preparation/handler intervals.
    ///   - maximumRoutes: Positive route-count cap, default 1024; fixed closure captures remain caller-owned.
    ///   - maximumRouteTextBytes: Positive aggregate retained UTF-8 key budget, default 256 KiB.
    ///   - maximumConcurrentHandlers: Positive total admitted handler cap, default 64; excess callers fail immediately.
    /// - Throws: Invalid-value for invalid bounds or duplicate keys; limitExceeded for route-count/text excess.
    public init(routes: [CommandRoute] = [], maximumRoutes: Int = 1024,
        maximumRouteTextBytes: Int = 262_144, maximumConcurrentHandlers: Int = 64,
        intervals: DiscordIntervalTiming? = nil) throws {
        guard maximumRoutes > 0, maximumRouteTextBytes > 0, maximumConcurrentHandlers > 0,
              Set(routes.map(\.key)).count == routes.count else { throw DiscordError.validation(.invalidValue) }
        guard routes.count <= maximumRoutes else { throw DiscordError.validation(.limitExceeded) }
        var bytes = 0
        for route in routes {
            let size = route.key.retainedTextBytes()
            guard size <= maximumRouteTextBytes - bytes else { throw DiscordError.validation(.limitExceeded) }
            bytes += size
        }
        self.intervals = intervals
        self.routes = Dictionary(uniqueKeysWithValues: routes.map { ($0.key, $0) })
        self.maximumConcurrentHandlers = maximumConcurrentHandlers
    }

    /// Number of currently admitted handlers, including suspended handlers; inspection performs no work.
    public var activeHandlerCount: Int { activeHandlers }

    /// Checks immutable exact registration without taking handler capacity or running a route.
    /// - Parameter key: Validated incoming route identity.
    /// - Returns: Whether this router owns the exact route.
    package func contains(_ key: CommandRouteKey) -> Bool { routes[key] != nil }

    /// Claims an exact existing route and one handler credit before the caller starts application work.
    /// - Parameter key: Previously validated bounded route key.
    /// - Returns: One-use claim, or nil for a route absent from this catalog.
    /// - Throws: Cancellation or `limitExceeded` without changing ownership.
    package func reserve(_ key: CommandRouteKey) throws -> CommandRouterReservation? {
        try Task.checkCancellation()
        guard routes[key] != nil else { return nil }
        guard activeHandlers < maximumConcurrentHandlers else { throw DiscordError.validation(.limitExceeded) }
        let id = UUID()
        activeHandlers += 1
        pendingReservations[id] = key
        return CommandRouterReservation(owner: reservationOwner, id: id, key: key)
    }

    /// Returns an unused reserved credit after a failed earlier admission stage.
    /// - Parameter reservation: Exact claim from this router; repeated or foreign release is inert.
    package func release(_ reservation: CommandRouterReservation) {
        guard reservation.owner == reservationOwner,
              pendingReservations.removeValue(forKey: reservation.id) == reservation.key else { return }
        activeHandlers -= 1
    }

    /// Consumes one prior claim before preparation, retaining the handler credit through cleanup.
    /// - Parameters:
    ///   - context: Original authenticated interaction and response owner.
    ///   - reservation: Exact single-use route claim made before dispatcher execution.
    ///   - onAdmitted: Optional prompt, nonthrowing numeric observer invoked after real handler admission.
    /// - Returns: True after its matched handler completes.
    /// - Throws: Invalid or reused claim, cancellation, preparation or handler failure.
    package nonisolated func route(_ context: InteractionContext,
                                   reserved reservation: CommandRouterReservation,
                                   onAdmitted: (@Sendable () -> Void)? = nil) async throws -> Bool {
        try await routeOwned(context, reserved: reservation, onAdmitted: onAdmitted)
    }

    /// Routes through the existing owned admission path and reports only actual admitted entry.
    /// - Parameters:
    ///   - context: Authenticated interaction and response owner.
    ///   - onAdmitted: Prompt nonthrowing observer, called inside the router actor after capacity claim.
    /// - Returns: True after a matched handler joins; false when no route matches.
    /// - Throws: Existing admission, preparation, callback or cancellation failures.
    package nonisolated func route(_ context: InteractionContext,
                                   onAdmitted: @escaping @Sendable () -> Void) async throws -> Bool {
        try await routeOwned(context, onAdmitted: onAdmitted)
    }

    /// Invokes one matching handler in the caller's task after bounded actor-isolated admission.
    /// - Parameter context: Shared normalized interaction context, authenticated before routing. HTTP and Gateway
    ///   responses retain their distinct mechanics through its responder; this method does not acknowledge automatically.
    /// - Returns: True after a matched handler completes; false for unknown kinds, unmatched keys or ambiguous input paths.
    /// - Throws: Cancellation before admission/execution, limitExceeded at capacity, or the original
    ///   synchronous preparation, execution-wrapper or handler error/cancellation. Complete preparation
    ///   precedes wrappers; a preparation failure invokes neither wrapper nor handler.
    ///   Every completion releases admission, including thrown errors. Suspension is reentrant and concurrency remains bounded.
    public nonisolated func route(_ context: InteractionContext) async throws -> Bool {
        guard let interval = intervals?.begin(.commandRouting, stage: .operation) else {
            return try await routeOwned(context)
        }
        do {
            let result = try await DiscordIntervalScope.$context.withValue(interval.context) {
                try await routeOwned(context)
            }
            interval.end()
            return result
        } catch {
            interval.end(Self.intervalOutcome(error))
            throw error
        }
    }

    /// Preserves finite cancellation and mutation uncertainty through routing and application wrappers.
    private nonisolated static func intervalOutcome(_ error: any Error) -> DiscordIntervalOutcome {
        if error is CancellationError || (error as? DiscordError) == .cancelled { return .cancelled }
        if (error as? InteractionDeliveryError) == .indeterminate { return .uncertain }
        if case .unknownMutationOutcome = error as? DiscordError { return .uncertain }
        return .failed
    }

    /// Owns admission, complete preparation and execution after the measured caller-to-actor hop.
    private func routeOwned(_ context: InteractionContext,
                            reserved reservation: CommandRouterReservation? = nil,
                            onAdmitted: (@Sendable () -> Void)? = nil) async throws -> Bool {
        DiscordLog.makeLogger("commands.router").debug("Command routing started", metadata: ["dk.event": "commands.route.started"])
        let admissionInterval = intervals?.begin(.commandRouting, stage: .admission)
        defer { admissionInterval?.end(Task.isCancelled ? .cancelled : .failed) }
        try Task.checkCancellation()
        guard let key = CommandRouteKey.incoming(context.interaction), let route = routes[key] else {
            DiscordLog.makeLogger("commands.router").debug("No command route matched", metadata: ["dk.event": "commands.route.unmatched"])
            admissionInterval?.end()
            return false
        }
        DiscordLog.makeLogger("commands.router").trace("Exact command route matched", metadata: ["dk.event": "commands.route.matched"])
        if let reservation {
            guard reservation.owner == reservationOwner, reservation.key == key,
                  pendingReservations.removeValue(forKey: reservation.id) == key else {
                throw DiscordError.validation(.invalidValue)
            }
        } else {
            guard activeHandlers < maximumConcurrentHandlers else {
                DiscordLog.makeLogger("commands.router").debug("Command handler capacity exhausted", metadata: ["dk.event": "commands.route.overloaded", "dk.active": .stringConvertible(activeHandlers)])
                throw DiscordError.validation(.limitExceeded)
            }
            activeHandlers += 1
        }
        admissionInterval?.end()
        DiscordLog.makeLogger("commands.router").trace("Command route admitted", metadata: ["dk.event": "commands.route.admitted", "dk.active": .stringConvertible(activeHandlers)])
        onAdmitted?()
        defer {
            activeHandlers -= 1
            DiscordLog.makeLogger("commands.router").trace("Command route admission released", metadata: ["dk.event": "commands.route.released", "dk.active": .stringConvertible(activeHandlers)])
        }
        return try await InteractionFailureScope.withOperationCapture {
            let execute: @Sendable () async throws -> Void
            DiscordLog.makeLogger("commands.router").trace("Preparing complete command input", metadata: ["dk.event": "commands.route.preparing"])
            let preparation = intervals?.begin(.commandRouting, stage: .preparation)
            do { execute = try route.prepare(context); preparation?.end() }
            catch {
                preparation?.end(Self.intervalOutcome(error))
                DiscordLog.makeLogger("commands.router").debug("Command input preparation failed", metadata: ["dk.event": "commands.route.preparation_failed"])
                throw await InteractionFailureScope.annotate(error, at: .preparation)
            }
            DiscordLog.makeLogger("commands.router").trace("Complete command input prepared", metadata: ["dk.event": "commands.route.prepared"])
            try Task.checkCancellation()
            try await context.checkExecutionAdmission()
            DiscordLog.makeLogger("commands.router").trace("Executing prepared command", metadata: ["dk.event": "commands.route.executing"])
            let handler = intervals?.begin(.commandRouting, stage: .handler)
            do {
                if let handler {
                    try await DiscordIntervalScope.$context.withValue(handler.context) { try await execute() }
                } else { try await execute() }
                handler?.end()
            }
            catch {
                handler?.end(Self.intervalOutcome(error))
                if error is CancellationError {
                    DiscordLog.makeLogger("commands.router").debug("Command route cancelled", metadata: ["dk.event": "commands.route.cancelled"])
                } else {
                    DiscordLog.makeLogger("commands.router").error("Command handler failed", metadata: ["dk.event": "commands.route.failed"])
                }
                throw await InteractionFailureScope.annotate(error, at: .handler)
            }
            DiscordLog.makeLogger("commands.router").debug("Command route completed", metadata: ["dk.event": "commands.route.completed"])
            return true
        }
    }
}
