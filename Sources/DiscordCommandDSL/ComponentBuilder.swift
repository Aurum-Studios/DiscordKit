// File: Sources/DiscordCommandDSL/ComponentBuilder.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordDSL
import DiscordModels

/// Explicit message component grammar. Automatic mode selects V2 for non-row top-level nodes, Action Rows that hold
/// an Overflow Menu, or observed existing V2 state.
/// Explicit legacy mode rejects an already-V2 deferred message because the flag cannot be removed.
/// The existing Models validator remains authoritative for placement, identities and flag compatibility.
public enum MessageComponentMode: Sendable, Equatable {
    case automatic
    case legacy
    case v2
}

/// Typed interactive button styles; URL and premium buttons use their dedicated factories.
public enum ComponentButtonStyle: Int, Sendable { case primary = 1, secondary, success, danger }

/// Auto-populated select families supported in message action rows.
public enum ComponentSelectKind: Int, Sendable { case user = 5, role, mentionable, channel }

/// One Menu Action Item declaration for an Overflow Menu group. Construction performs no validation;
/// message validation checks labels, lengths, identities and URLs.
public struct ComponentMenuAction: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Exact Menu Action Item fields, including the type discriminator.
    let fields: [String: JSONValue]

    /// Declares an item that sends an interaction with its custom ID.
    /// - Parameters:
    ///   - label: Visible label of 1...80 Unicode scalars.
    ///   - customID: Globally unique interaction identity of 1...100 scalars.
    ///   - description: Optional text below the label, 1...100 scalars; nil omits it.
    ///   - danger: Whether to use the danger style for irreversible actions; defaults to false.
    ///   - emoji: Optional emoji with an ID or name; nil omits it.
    ///   - disabled: Explicit disabled state; defaults to false.
    /// - Returns: An inert item; a `MenuActionCommand` with the same ID can handle its clicks.
    public static func action(_ label: String, customID: String, description: String? = nil, danger: Bool = false,
                              emoji: PartialEmoji? = nil, disabled: Bool = false) -> ComponentMenuAction {
        var fields: [String: JSONValue] = ["type": componentNumber(ComponentKind.menuActionItem.rawValue), "label": .string(label),
            "custom_id": .string(customID), "disabled": .bool(disabled)]
        if danger { fields["style"] = componentNumber(MenuActionItemStyle.danger.rawValue) }
        if let description { fields["description"] = .string(description) }
        if let emoji { fields["emoji"] = .object(emoji.rawFields) }
        return ComponentMenuAction(fields: fields)
    }

    /// Declares a link item. Discord opens the URL and sends no interaction.
    /// - Parameters:
    ///   - label: Visible label of 1...80 Unicode scalars.
    ///   - url: Nonempty URL of at most 512 scalars; no request is made.
    ///   - description: Optional text below the label, 1...100 scalars; nil omits it.
    ///   - emoji: Optional emoji with an ID or name; nil omits it.
    ///   - disabled: Explicit disabled state; defaults to false.
    /// - Returns: An inert link item without a custom ID.
    public static func link(_ label: String, url: String, description: String? = nil,
                            emoji: PartialEmoji? = nil, disabled: Bool = false) -> ComponentMenuAction {
        var fields: [String: JSONValue] = ["type": componentNumber(ComponentKind.menuActionItem.rawValue), "style": componentNumber(MenuActionItemStyle.link.rawValue),
            "label": .string(label), "url": .string(url), "disabled": .bool(disabled)]
        if let description { fields["description"] = .string(description) }
        if let emoji { fields["emoji"] = .object(emoji.rawFields) }
        return ComponentMenuAction(fields: fields)
    }

    /// Conceals labels, URLs, and custom IDs in ordinary diagnostics.
    public var description: String { "ComponentMenuAction(redacted)" }
    /// Uses the same redaction in debug formatting.
    public var debugDescription: String { description }
    /// Prevents reflected traversal of retained payloads.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// One Overflow Menu group: an optional header and its Menu Action Items.
public struct ComponentMenuGroup: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Optional header text.
    let label: String?
    /// Items in display order; at most nine are retained so an overlong group still fails validation.
    let actions: [ComponentMenuAction]

    /// Declares a group without validating it.
    /// - Parameters:
    ///   - label: Optional header of 1...80 Unicode scalars; nil omits it.
    ///   - actions: One through eight items; a menu allows eight items across all groups.
    public init(_ label: String? = nil, actions: [ComponentMenuAction]) {
        self.label = label; self.actions = Array(actions.prefix(9))
    }

    /// Conceals the group header and retained action declarations.
    public var description: String { "ComponentMenuGroup(redacted)" }
    /// Uses the same redaction in debug formatting.
    public var debugDescription: String { description }
    /// Prevents reflected traversal of retained action declarations.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// One Collapsible item declaration. Its components share the message's limits.
public struct ComponentCollapsibleItem: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Exact item fields other than `components`.
    let fields: [String: JSONValue]
    /// Child declarations shown when the item is expanded.
    let content: ComponentList

    /// Declares an item without validating it.
    /// - Parameters:
    ///   - label: Plain-text label of 1...100 Unicode scalars.
    ///   - description: Optional plain text below the label, 1...100 scalars; nil omits it.
    ///   - expanded: Whether the item starts expanded; defaults to false.
    ///   - content: One or more Action Rows, Sections, Text Displays, Media Galleries, Files or Separators.
    public init(_ label: String, description: String? = nil, expanded: Bool = false,
                @ComponentBuilder _ content: () -> ComponentList) {
        var fields: [String: JSONValue] = ["label": .string(label), "expanded": .bool(expanded)]
        if let description { fields["description"] = .string(description) }
        self.fields = fields; self.content = content()
    }

    /// Conceals labels, descriptions and nested child declarations.
    public var description: String { "ComponentCollapsibleItem(redacted)" }
    /// Uses the same redaction in debug formatting.
    public var debugDescription: String { description }
    /// Prevents reflected traversal of retained component content.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// A bounded, inert component declaration, lowered through the existing `MessageComponent` projection.
/// Factories allocate no tasks or I/O. They deliberately postpone contextual validation until response construction.
/// Raw model adoption covers supported layouts without introducing a parallel outgoing wire contract.
public struct Component: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    private let declaration: ComponentDeclaration
    let count: Int
    let depth: Int
    let invalid: Bool

    /// Adopts an exact existing component without changing any omitted, null or unknown field.
    /// - Parameter component: Immutable existing model; unsupported outgoing fields still fail final validation.
    public init(_ component: MessageComponent) {
        declaration = .raw(component); count = 1; depth = 1; invalid = false
    }

    /// Retains one finite declaration; children and accessories contribute to sticky count/depth admission.
    /// - Parameters:
    ///   - fields: Existing component-schema fields, including the integral discriminator.
    ///   - children: Optional ordered nested declarations; omission differs from an explicit empty list.
    ///   - accessory: Optional section accessory, retained without executing work.
    ///   - text: Safe interpolated text, rendered only during response validation.
    ///   - leafCount: Components embedded directly in `fields`, such as Menu Action Items; defaults to zero.
    private init(fields: [String: JSONValue], children: ComponentList? = nil,
                 accessory: Component? = nil, text: MessageContent? = nil, leafCount: Int = 0) {
        let nestedCount = (children?.count ?? 0) + (accessory?.count ?? 0) + leafCount
        let nestedDepth = max(children?.depth ?? 0, accessory?.depth ?? 0, leafCount > 0 ? 1 : 0)
        count = min(41, 1 + nestedCount); depth = min(9, 1 + nestedDepth)
        invalid = children?.invalid == true || accessory?.invalid == true || count > 40 || depth > 8
        declaration = .definition(fields, children, accessory, text)
    }

    /// Retains a Collapsible whose items each own a child list.
    /// - Parameter items: Item declarations; at most eleven are retained so an overlong list still fails validation.
    private init(collapsible items: [ComponentCollapsibleItem]) {
        let retained = Array(items.prefix(11))
        count = min(41, 1 + retained.reduce(0) { $0 + $1.content.count })
        depth = min(9, 1 + (retained.map(\.content.depth).max() ?? 0))
        invalid = retained.contains { $0.content.invalid } || count > 40 || depth > 8
        declaration = .collapsible(["type": componentNumber(ComponentKind.collapsible.rawValue)], retained)
    }

    /// Declares an action row containing one select or one through five buttons; Models checks that grammar.
    /// - Parameter content: Synchronous ordered builder supporting branches, arrays and finite loops.
    /// - Returns: An inert row. Invalid/overflowed children remain rejected rather than silently truncated.
    public static func actionRow(@ComponentBuilder _ content: () -> ComponentList) -> Component {
        Component(fields: ["type": componentNumber(1)], children: content())
    }

    /// Declares a standard interaction button without registering a component handler.
    /// - Parameters:
    ///   - label: Visible label; Models enforces its 80-scalar maximum.
    ///   - customID: Explicit returned interaction identity, validated as 1...100 scalars and globally unique.
    ///   - style: Standard button style; defaults to primary.
    ///   - disabled: Explicit enabled state; defaults to false.
    /// - Returns: An inert button requiring a valid row or section parent.
    public static func button(_ label: String, customID: String,
                              style: ComponentButtonStyle = .primary, disabled: Bool = false) -> Component {
        Component(fields: ["type": componentNumber(2), "style": componentNumber(style.rawValue),
            "label": .string(label), "custom_id": .string(customID), "disabled": .bool(disabled)])
    }

    /// Declares a URL button without fetching or navigating to the URL.
    /// - Parameters:
    ///   - label: Visible label, limited by Models to 80 scalars.
    ///   - url: Explicit nonempty URL text, limited by Models to 512 scalars; no network request occurs.
    ///   - disabled: Explicit disabled state; defaults to false.
    /// - Returns: An inert link-style button with no custom interaction identity.
    public static func linkButton(_ label: String, url: String, disabled: Bool = false) -> Component {
        Component(fields: ["type": componentNumber(2), "style": componentNumber(5), "label": .string(label),
            "url": .string(url), "disabled": .bool(disabled)])
    }

    /// Declares a premium SKU button without performing purchase or entitlement work.
    /// - Parameters:
    ///   - skuID: Exact SKU snowflake, serialized without numeric rounding.
    ///   - disabled: Explicit disabled state; defaults to false.
    /// - Returns: An inert premium button with no forbidden label, URL or custom ID.
    public static func premiumButton(skuID: SKUID, disabled: Bool = false) -> Component {
        Component(fields: ["type": componentNumber(2), "style": componentNumber(6), "sku_id": .string(skuID.description),
            "disabled": .bool(disabled)])
    }

    /// Declares a string select using exact existing option values; option count/defaults remain model validated.
    /// - Parameters:
    ///   - customID: Explicit interaction identity, 1...100 scalars and globally unique.
    ///   - options: Existing typed options; Models checks 1...25 entries, labels, values and uniqueness.
    ///   - placeholder: Optional visible placeholder; nil omits it.
    ///   - minimum: Minimum selected entries, default one; Models checks 0...25 and ordering.
    ///   - maximum: Maximum selected entries, default one; Models checks available options and 1...25.
    ///   - disabled: Explicit disabled state, default false.
    /// - Returns: An inert menu requiring its own action row.
    public static func stringSelect(customID: String, options: [ComponentOption], placeholder: String? = nil,
                                    minimum: Int = 1, maximum: Int = 1, disabled: Bool = false) -> Component {
        var fields: [String: JSONValue] = ["type": componentNumber(3), "custom_id": .string(customID),
            "options": .array(options.prefix(26).map { .object($0.rawFields) }),
            "min_values": componentNumber(minimum),
            "max_values": componentNumber(maximum), "disabled": .bool(disabled)]
        if let placeholder { fields["placeholder"] = .string(placeholder) }
        return Component(fields: fields)
    }

    /// Declares one of Discord's auto-populated select menus without loading any entities.
    /// - Parameters:
    ///   - kind: Explicit user, role, mentionable or channel family.
    ///   - customID: Globally unique developer identity of 1...100 scalars.
    ///   - placeholder: Optional visible placeholder; nil omits it.
    ///   - minimum: Minimum selected entries, default one, validated as 0...25.
    ///   - maximum: Maximum selected entries, default one, validated as 1...25 and at least minimum.
    ///   - disabled: Explicit disabled state, default false.
    /// - Returns: An inert select; richer defaults/channel filters remain available through raw model adoption.
    public static func select(_ kind: ComponentSelectKind, customID: String, placeholder: String? = nil,
                              minimum: Int = 1, maximum: Int = 1, disabled: Bool = false) -> Component {
        var fields: [String: JSONValue] = ["type": componentNumber(kind.rawValue),
            "custom_id": .string(customID), "min_values": componentNumber(minimum),
            "max_values": componentNumber(maximum), "disabled": .bool(disabled)]
        if let placeholder { fields["placeholder"] = .string(placeholder) }
        return Component(fields: fields)
    }

    /// Declares V2 display text with safe interpolation and aggregate message mention ownership.
    /// - Parameter content: Safe text; typed user/role interpolations contribute to the message allowlist.
    /// - Returns: An inert display. Response construction counts rendered text from all Text Displays,
    ///   including nested and raw displays, against the message's shared limit of 4,000 Unicode scalars.
    public static func textDisplay(_ content: MessageContent) -> Component {
        Component(fields: ["type": componentNumber(10)], text: content)
    }

    /// Declares a V2 section without allowing accessory fields to escape complete model validation.
    /// - Parameters:
    ///   - accessory: Button or raw thumbnail declaration; Models rejects every other accessory kind.
    ///   - content: Ordered builder; Models requires one through three text displays.
    /// - Returns: An inert section whose children, accessory and IDs share global message limits.
    public static func section(accessory: Component, @ComponentBuilder _ content: () -> ComponentList) -> Component {
        Component(fields: ["type": componentNumber(9)], children: content(), accessory: accessory)
    }

    /// Declares a V2 container; nested containers and unsupported children are rejected by Models.
    /// - Parameters:
    ///   - accentColor: Optional RGB integer in 0...0xFFFFFF; nil omits the color.
    ///   - spoiler: Explicit spoiler state, default false.
    ///   - content: Ordered child builder supporting branches and finite loops.
    /// - Returns: An inert layout container, sharing the message's forty-node admission limit.
    public static func container(accentColor: Int? = nil, spoiler: Bool = false,
                                 @ComponentBuilder _ content: () -> ComponentList) -> Component {
        var fields: [String: JSONValue] = ["type": componentNumber(17), "spoiler": .bool(spoiler)]
        if let accentColor { fields["accent_color"] = componentNumber(accentColor) }
        return Component(fields: fields, children: content())
    }

    /// Declares a V2 visual separator with finite documented spacing values checked during lowering.
    /// - Parameters:
    ///   - divider: Whether a divider line is visible; defaults to true.
    ///   - spacing: Documented small (1) or large (2) spacing; defaults to one.
    /// - Returns: An inert separator, valid at top level or in a V2 container.
    public static func separator(divider: Bool = true, spacing: Int = 1) -> Component {
        Component(fields: ["type": componentNumber(14), "divider": .bool(divider),
            "spacing": componentNumber(spacing)])
    }

    /// Declares a V2 Thumbnail for a Section accessory.
    /// - Parameters:
    ///   - url: Image URL or `attachment://` reference; no request is made.
    ///   - description: Optional alternate text of at most 1,024 scalars; nil omits it.
    ///   - spoiler: Whether the image is blurred until clicked; defaults to false.
    ///   - size: Optional display size; nil omits it and Discord uses large responsive.
    /// - Returns: An inert Thumbnail, valid only as a Section accessory.
    public static func thumbnail(url: String, description: String? = nil, spoiler: Bool = false,
                                 size: ThumbnailSize? = nil) -> Component {
        var fields: [String: JSONValue] = ["type": componentNumber(11), "media": .object(["url": .string(url)]),
            "spoiler": .bool(spoiler)]
        if let description { fields["description"] = .string(description) }
        if let size { fields["size"] = componentNumber(size.rawValue) }
        return Component(fields: fields)
    }

    /// Declares a V2 Collapsible, valid at the root or inside a Container.
    /// - Parameter items: One through ten items. The Collapsible and every child count toward forty
    ///   components; the items themselves do not.
    /// - Returns: An inert Collapsible; Text Displays inside it share the message's text limit.
    public static func collapsible(_ items: [ComponentCollapsibleItem]) -> Component {
        Component(collapsible: items)
    }

    /// Declares a V2 Overflow Menu for an Action Row, with up to five Buttons and menus, or a Section accessory.
    /// - Parameter groups: One through eight groups with at most eight Menu Action Items in total.
    /// - Returns: An inert menu; the menu and each item count toward forty components.
    public static func overflowMenu(_ groups: [ComponentMenuGroup]) -> Component {
        let retained = Array(groups.prefix(9))
        let groupValues: [JSONValue] = retained.map { group in
            var fields: [String: JSONValue] = ["components": .array(group.actions.map { .object($0.fields) })]
            if let label = group.label { fields["label"] = .string(label) }
            return .object(fields)
        }
        return Component(fields: ["type": componentNumber(ComponentKind.overflowMenu.rawValue), "groups": .array(groupValues)],
                         leafCount: retained.reduce(0) { $0 + $1.actions.count })
    }

    /// Declares a V2 Overflow Menu with one unlabeled group.
    /// - Parameter actions: One through eight Menu Action Items.
    /// - Returns: An inert menu equivalent to `overflowMenu([ComponentMenuGroup(actions: actions)])`.
    public static func overflowMenu(actions: [ComponentMenuAction]) -> Component {
        overflowMenu([ComponentMenuGroup(actions: actions)])
    }

    /// Lowers a bounded declaration into an existing model while collecting safe text mention policies.
    /// - Parameter mentions: Inout explicit policies from text displays, in deterministic traversal order.
    /// - Returns: An exact existing component projection; containing-message validation still owns placement.
    /// - Throws: Sanitized validation, safe-content, JSON byte/depth/node or projection errors; no I/O occurs.
    func lower(mentions: inout [MessageAllowedMentions]) throws -> MessageComponent {
        guard !invalid else { throw DiscordError.validation(.invalidValue) }
        let value: JSONValue
        switch declaration {
        case .raw(let component): value = try component.jsonValue()
        case .definition(var fields, let children, let accessory, let text):
            if let children {
                guard !children.invalid else { throw DiscordError.validation(.invalidValue) }
                fields["components"] = .array(try children.values.map { try $0.lower(mentions: &mentions).jsonValue() })
            }
            if let accessory { fields["accessory"] = try accessory.lower(mentions: &mentions).jsonValue() }
            if let text {
                let rendered = try text.render(); fields["content"] = .string(rendered.content)
                mentions.append(rendered.allowedMentions)
            }
            value = .object(fields)
        case .collapsible(var fields, let items):
            var itemValues: [JSONValue] = []
            for item in items {
                guard !item.content.invalid else { throw DiscordError.validation(.invalidValue) }
                var itemFields = item.fields
                var children: [JSONValue] = []
                for child in item.content.values { children.append(try child.lower(mentions: &mentions).jsonValue()) }
                itemFields["components"] = .array(children)
                itemValues.append(.object(itemFields))
            }
            fields["items"] = .array(itemValues)
            value = .object(fields)
        }
        return try MessageComponent(jsonValue: value, limits: componentJSONLimits)
    }

    /// Conceals all content and interaction identities during ordinary diagnostics.
    public var description: String { "Component(redacted)" }
    /// Uses the same redacted debugger representation.
    public var debugDescription: String { description }
    /// Prevents reflective traversal into nested authoring data.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Internal recursive storage; public declarations remain immutable, bounded values.
private indirect enum ComponentDeclaration: Sendable {
    case raw(MessageComponent)
    case definition([String: JSONValue], ComponentList?, Component?, MessageContent?)
    case collapsible([String: JSONValue], [ComponentCollapsibleItem])
}

/// Shared component serialization budget: 64 KiB, 24 JSON containers and 4,096 JSON values.
let componentJSONLimits = JSONLimits(maximumBytes: 65_536, maximumDepth: 24, maximumNodes: 4_096)

/// Finite ordered result-builder storage. Overflow is sticky, so dropping excess retained nodes never admits a partial tree.
/// At most forty declarations are retained per fragment; typed descendants contribute to count/depth at construction.
public struct ComponentList: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    var values: [Component] = []
    var count = 0
    var depth = 0
    var invalid = false

    /// Creates an empty structural fragment without starting work or allocating unbounded storage.
    init() {}

    /// Appends finite declarations with saturating admission state; overflow can never recover in later branches.
    /// - Parameter other: Ordered fragment; at most forty stored declarations survive, solely for finite diagnostics.
    mutating func append(_ other: ComponentList) {
        count = min(41, count + other.count); depth = max(depth, other.depth)
        invalid = invalid || other.invalid || count > 40 || depth > 8
        values.append(contentsOf: other.values.prefix(max(0, 40 - values.count)))
    }

    /// Conceals retained component content during formatting.
    public var description: String { "ComponentList(redacted)" }
    /// Uses the redacted marker during debugger formatting.
    public var debugDescription: String { description }
    /// Prevents reflective traversal into structural payloads.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Ordered component authoring supporting conditionals, arrays and finite loops without transport ownership.
/// User-provided builder closures run synchronously; declaration bounds cannot terminate an infinite user loop.
@resultBuilder public enum ComponentBuilder {
    /// Adopts one typed declaration, including sticky descendant admission failures.
    /// - Parameter expression: Inert declaration.
    /// - Returns: One finite ordered fragment.
    public static func buildExpression(_ expression: Component) -> ComponentList {
        var result = ComponentList(); result.values = [expression]; result.count = expression.count
        result.depth = expression.depth; result.invalid = expression.invalid; return result
    }

    /// Adopts an exact existing model without changing its nullable fields.
    /// - Parameter expression: Existing model, contextually validated with the complete resulting message.
    /// - Returns: One raw declaration fragment.
    public static func buildExpression(_ expression: MessageComponent) -> ComponentList {
        buildExpression(Component(expression))
    }

    /// Adopts an ordered array using finite, sticky admission rather than retaining an unbounded copy.
    /// - Parameter expression: Typed declarations; excess count marks the entire result invalid.
    /// - Returns: Saturating fragment preserving source order.
    public static func buildExpression(_ expression: [Component]) -> ComponentList {
        var result = ComponentList()
        for component in expression { result.append(buildExpression(component)) }
        return result
    }

    /// Adopts an ordered existing-model array while retaining bounded storage and exact nullable field values.
    /// - Parameter expression: Existing components; more than forty entries marks the complete fragment invalid.
    /// - Returns: Finite raw declaration fragment, contextually validated with the whole message.
    public static func buildExpression(_ expression: [MessageComponent]) -> ComponentList {
        var result = ComponentList()
        for component in expression { result.append(buildExpression(component)) }
        return result
    }

    /// Starts an incremental result-builder block.
    /// - Parameter first: First finite fragment.
    /// - Returns: The unchanged fragment; no lowering or validation work executes.
    public static func buildPartialBlock(first: ComponentList) -> ComponentList { first }

    /// Combines adjacent expressions in source order with sticky count/depth admission.
    /// - Parameters:
    ///   - accumulated: Prior fragment.
    ///   - next: Next fragment, appended without executing any handler.
    /// - Returns: Finite combined fragment.
    public static func buildPartialBlock(accumulated: ComponentList, next: ComponentList) -> ComponentList {
        var result = accumulated; result.append(next); return result
    }

    /// Supplies an explicitly empty block, allowing Models to decide context-specific validity.
    /// - Returns: Empty fragment, useful for component clearing on deferred edits.
    public static func buildBlock() -> ComponentList { ComponentList() }

    /// Includes an optional conditional branch.
    /// - Parameter component: Present branch or nil when omitted.
    /// - Returns: The branch or an empty fragment without evaluating another branch.
    public static func buildOptional(_ component: ComponentList?) -> ComponentList { component ?? ComponentList() }

    /// Includes the selected first conditional branch.
    /// - Parameter component: Already evaluated first branch.
    /// - Returns: Unchanged finite branch.
    public static func buildEither(first component: ComponentList) -> ComponentList { component }

    /// Includes the selected second conditional branch.
    /// - Parameter component: Already evaluated second branch.
    /// - Returns: Unchanged finite branch.
    public static func buildEither(second component: ComponentList) -> ComponentList { component }

    /// Flattens finite loop iterations in their source order, preserving any earlier overflow failure.
    /// - Parameter components: Iteration fragments created synchronously by Swift's result-builder lowering.
    /// - Returns: A fragment retaining no more than forty declarations.
    public static func buildArray(_ components: [ComponentList]) -> ComponentList {
        var result = ComponentList()
        for component in components { result.append(component) }
        return result
    }

    /// Preserves an availability-checked branch without introducing runtime work.
    /// - Parameter component: Available branch's finite declaration fragment.
    /// - Returns: Unchanged fragment.
    public static func buildLimitedAvailability(_ component: ComponentList) -> ComponentList { component }
}

/// Converts a finite Swift integer into an exact JSON numeric lexeme without rounding.
/// - Parameter value: Complete signed integer, including boundary values; decimal conversion is always valid JSON.
/// - Returns: Exact JSON number; a defensive null fallback makes an unexpected formatting change fail Models validation.
private func componentNumber(_ value: Int) -> JSONValue {
    guard let number = try? JSONNumber(rawValue: String(value)) else { return .null }
    return .number(number)
}
