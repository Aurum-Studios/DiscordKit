// File: Sources/DiscordModels/Component.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import Foundation

/// A typed string-select, radio-group, or checkbox-group option, preserving unknown fields.
public struct ComponentOption: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Required display label.
    public let label: String
    /// Required opaque option value.
    public let value: String
    /// Optional display description; null is forbidden.
    public let optionDescription: Field<String>
    /// Optional emoji, currently writable only on string-select options.
    public let emoji: Field<PartialEmoji>
    /// Optional default-selection state.
    public let isDefault: Field<Bool>
    /// Complete original object with unknown fields and exact numeric spellings.
    public let rawFields: [String: JSONValue]

    /// Projects a bounded API v10 object without I/O, suspension, or payload diagnostics.
    /// - Parameters:
    ///   - data: Complete UTF-8 object; malformed modeled fields fail safely.
    ///   - limits: Shared parser and nested projection bounds, defaulting to 1 MiB/64 depth/100,000 nodes.
    /// - Throws: JSON bounds/syntax errors or sanitized invalid-response errors.
    public init(data: Data, limits: JSONLimits = .default) throws {
        try self.init(value: JSONValue.parse(data, limits: limits), limits: limits)
    }

    /// Projects one exact subtree already bounded by its containing document.
    /// - Parameters:
    ///   - value: Original object subtree; unknown keys are retained.
    ///   - limits: Bounds used by the containing model.
    /// - Throws: Safe malformed-field, type, missing-key, or JSON-bound errors.
    init(value: JSONValue, limits: JSONLimits) throws {
        let object = try PayloadObject(value, limits: limits)
        label = try object.required("label", String.self)
        self.value = try object.required("value", String.self)
        optionDescription = try object.field("description", String.self)
        emoji = try object.nested("emoji") { try PartialEmoji(value: $0, limits: limits) }
        isDefault = try object.field("default", Bool.self)
        rawFields = object.resource.fields
    }

    /// Redacts all payload content in ordinary diagnostics.
    public var description: String { "ComponentOption(redacted)" }
    /// Redacts debug output, including future raw fields.
    public var debugDescription: String { description }
    /// Prevents reflective diagnostics from traversing sensitive payload values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// An auto-populated select default; future default type strings remain available without inventing support.
public struct ComponentDefaultValue: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Exact unsigned 64-bit snowflake string.
    public let id: String
    /// User, role, channel, or a future type discriminator.
    public let type: String
    /// Complete original object with unknown fields and exact numeric spellings.
    public let rawFields: [String: JSONValue]

    /// Projects a bounded API v10 object without I/O, suspension, or payload diagnostics.
    /// - Parameters:
    ///   - data: Complete UTF-8 object; malformed modeled fields fail safely.
    ///   - limits: Shared parser and nested projection bounds, defaulting to 1 MiB/64 depth/100,000 nodes.
    /// - Throws: JSON bounds/syntax errors or sanitized invalid-response errors.
    public init(data: Data, limits: JSONLimits = .default) throws {
        try self.init(value: JSONValue.parse(data, limits: limits), limits: limits)
    }

    /// Projects one exact subtree already bounded by its containing document.
    /// - Parameters:
    ///   - value: Original object subtree; unknown keys are retained.
    ///   - limits: Bounds used by the containing model.
    /// - Throws: Safe malformed-field, type, missing-key, or JSON-bound errors.
    init(value: JSONValue, limits: JSONLimits) throws {
        let object = try PayloadObject(value, limits: limits)
        id = try object.required("id", String.self)
        guard !id.isEmpty, id.utf8.allSatisfy({ (48...57).contains($0) }), UInt64(id) != nil
        else { throw DiscordError.transport(.invalidResponse) }
        type = try object.required("type", String.self)
        rawFields = object.resource.fields
    }

    /// Redacts all payload content in ordinary diagnostics.
    public var description: String { "ComponentDefaultValue(redacted)" }
    /// Redacts debug output, including future raw fields.
    public var debugDescription: String { description }
    /// Prevents reflective diagnostics from traversing sensitive payload values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Complete API v10 component media projection, reviewed on 2026-11-05.
/// Only url is developer-settable; all other fields, including delayed content scans, are response metadata.
public struct UnfurledMediaItem: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Arbitrary media URL or attachment reference; parsing performs no fetch.
    public let url: String
    /// Optional Discord proxy URL.
    public let proxyURL: Field<String>
    /// Optional nullable image/video height in pixels.
    public let height: Field<UInt64>
    /// Optional nullable image/video width in pixels.
    public let width: Field<UInt64>
    /// Optional thumbhash placeholder.
    public let placeholder: Field<String>
    /// Optional integral placeholder version, retaining future values.
    public let placeholderVersion: Field<Int>
    /// Optional media type string.
    public let contentType: Field<String>
    /// Optional flags retaining unknown bits.
    public let flags: Field<UInt64>
    /// Optional response-only scan results, which can arrive in a later Message Update.
    /// Absence does not establish that the media has been scanned or is safe to repost.
    public let contentScanMetadata: Field<UnfurledMediaContentScanMetadata>
    /// Optional exact attachment snowflake string.
    public let attachmentID: Field<String>
    /// Complete original object with unknown fields and exact numeric spellings.
    public let rawFields: [String: JSONValue]

    /// Projects bounded API v10 media, including delayed content-scan metadata, without I/O or suspension.
    /// - Parameters:
    ///   - data: Complete UTF-8 object; malformed modeled fields fail safely.
    ///   - limits: Shared parser and nested projection bounds, defaulting to 1 MiB/64 depth/100,000 nodes.
    /// - Throws: JSON bounds/syntax errors or sanitized invalid-response errors.
    public init(data: Data, limits: JSONLimits = .default) throws {
        try self.init(value: JSONValue.parse(data, limits: limits), limits: limits)
    }

    /// Projects one bounded media subtree, validating present scan results and retaining unknown fields.
    /// - Parameters:
    ///   - value: Original object subtree; unknown keys are retained.
    ///   - limits: Bounds used by the containing model.
    /// - Throws: Safe malformed-field, type, missing-key, or JSON-bound errors.
    init(value: JSONValue, limits: JSONLimits) throws {
        let object = try PayloadObject(value, limits: limits)
        url = try object.required("url", String.self)
        proxyURL = try object.field("proxy_url", String.self)
        height = try object.field("height", UInt64.self, nullable: true)
        width = try object.field("width", UInt64.self, nullable: true)
        placeholder = try object.field("placeholder", String.self)
        placeholderVersion = try object.field("placeholder_version", Int.self)
        contentType = try object.field("content_type", String.self)
        flags = try object.field("flags", UInt64.self)
        contentScanMetadata = try object.nested("content_scan_metadata") {
            try UnfurledMediaContentScanMetadata(value: $0, limits: limits)
        }
        attachmentID = try object.field("attachment_id", String.self)
        if case .value(let id) = attachmentID {
            guard !id.isEmpty, id.utf8.allSatisfy({ (48...57).contains($0) }), UInt64(id) != nil
            else { throw DiscordError.transport(.invalidResponse) }
        }
        rawFields = object.resource.fields
    }

    /// Redacts all payload content in ordinary diagnostics.
    public var description: String { "UnfurledMediaItem(redacted)" }
    /// Redacts debug output, including future raw fields.
    public var debugDescription: String { description }
    /// Prevents reflective diagnostics from traversing sensitive payload values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// One gallery media item with nullable alternate text and optional spoiler state.
public struct MediaGalleryItem: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Required typed unfurled media.
    public let media: UnfurledMediaItem
    /// Optional nullable alternate text.
    public let itemDescription: Field<String>
    /// Optional spoiler state; absence uses the server default.
    public let spoiler: Field<Bool>
    /// Complete original object with unknown fields and exact numeric spellings.
    public let rawFields: [String: JSONValue]

    /// Projects a bounded API v10 object without I/O, suspension, or payload diagnostics.
    /// - Parameters:
    ///   - data: Complete UTF-8 object; malformed modeled fields fail safely.
    ///   - limits: Shared parser and nested projection bounds, defaulting to 1 MiB/64 depth/100,000 nodes.
    /// - Throws: JSON bounds/syntax errors or sanitized invalid-response errors.
    public init(data: Data, limits: JSONLimits = .default) throws {
        try self.init(value: JSONValue.parse(data, limits: limits), limits: limits)
    }

    /// Projects one exact subtree already bounded by its containing document.
    /// - Parameters:
    ///   - value: Original object subtree; unknown keys are retained.
    ///   - limits: Bounds used by the containing model.
    /// - Throws: Safe malformed-field, type, missing-key, or JSON-bound errors.
    init(value: JSONValue, limits: JSONLimits) throws {
        let object = try PayloadObject(value, limits: limits)
        guard let value = object.resource.fields["media"] else { throw DiscordError.transport(.invalidResponse) }
        media = try UnfurledMediaItem(value: value, limits: limits)
        itemDescription = try object.field("description", String.self, nullable: true)
        spoiler = try object.field("spoiler", Bool.self)
        rawFields = object.resource.fields
    }

    /// Redacts all payload content in ordinary diagnostics.
    public var description: String { "MediaGalleryItem(redacted)" }
    /// Redacts debug output, including future raw fields.
    public var debugDescription: String { description }
    /// Prevents reflective diagnostics from traversing sensitive payload values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// One labeled Collapsible item. Users expand and collapse items locally; no interaction is sent.
public struct CollapsibleItem: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Plain-text item label; requests require 1...100 Unicode scalars.
    public let label: String
    /// Optional plain-text line below the label; requests require 1...100 Unicode scalars when present.
    public let itemDescription: Field<String>
    /// Whether the item starts expanded; absence means collapsed.
    public let expanded: Field<Bool>
    /// Components shown when the item is expanded, in wire order.
    public let components: [MessageComponent]
    /// Complete original object with unknown fields and exact numeric spellings.
    public let rawFields: [String: JSONValue]

    /// Projects a bounded API v10 object without I/O, suspension, or payload diagnostics.
    /// - Parameters:
    ///   - data: Complete UTF-8 object with `label` and `components`.
    ///   - limits: Shared parser and nested projection bounds, defaulting to 1 MiB/64 depth/100,000 nodes.
    /// - Throws: JSON bounds/syntax errors or sanitized invalid-response errors.
    public init(data: Data, limits: JSONLimits = .default) throws {
        try self.init(value: JSONValue.parse(data, limits: limits), limits: limits)
    }

    /// Projects one exact subtree already bounded by its containing document.
    /// - Parameters:
    ///   - value: Original object subtree; unknown keys are retained.
    ///   - limits: Bounds used by the containing model.
    /// - Throws: Safe errors for a missing label or components list, explicit null, or malformed children.
    init(value: JSONValue, limits: JSONLimits) throws {
        let object = try PayloadObject(value, limits: limits)
        guard case .value(let text) = try object.componentText("label")
        else { throw DiscordError.transport(.invalidResponse) }
        label = text
        itemDescription = try object.componentText("description")
        expanded = try object.field("expanded", Bool.self)
        guard case .value(let children) = try object.array("components", transform: {
            try MessageComponent(verifiedValue: $0, limits: limits)
        }) else { throw DiscordError.transport(.invalidResponse) }
        components = children
        rawFields = object.resource.fields
    }

    /// Redacts all payload content in ordinary diagnostics.
    public var description: String { "CollapsibleItem(redacted)" }
    /// Redacts debug output, including future raw fields.
    public var debugDescription: String { description }
    /// Prevents reflective diagnostics from traversing sensitive payload values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// One Overflow Menu group: an optional header above its Menu Action Items.
public struct OverflowMenuGroup: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Optional header text; requests require 1...80 Unicode scalars when present.
    public let label: Field<String>
    /// Menu Action Items in display order.
    public let components: [MessageComponent]
    /// Complete original object with unknown fields and exact numeric spellings.
    public let rawFields: [String: JSONValue]

    /// Projects a bounded API v10 object without I/O, suspension, or payload diagnostics.
    /// - Parameters:
    ///   - data: Complete UTF-8 object with a `components` list.
    ///   - limits: Shared parser and nested projection bounds, defaulting to 1 MiB/64 depth/100,000 nodes.
    /// - Throws: JSON bounds/syntax errors or sanitized invalid-response errors.
    public init(data: Data, limits: JSONLimits = .default) throws {
        try self.init(value: JSONValue.parse(data, limits: limits), limits: limits)
    }

    /// Projects one exact subtree already bounded by its containing document.
    /// - Parameters:
    ///   - value: Original object subtree; unknown keys are retained.
    ///   - limits: Bounds used by the containing model.
    /// - Throws: Safe errors for a missing components list, explicit null, or malformed items.
    init(value: JSONValue, limits: JSONLimits) throws {
        let object = try PayloadObject(value, limits: limits)
        label = try object.componentText("label")
        guard case .value(let items) = try object.array("components", transform: {
            try MessageComponent(verifiedValue: $0, limits: limits)
        }) else { throw DiscordError.transport(.invalidResponse) }
        components = items
        rawFields = object.resource.fields
    }

    /// Redacts all payload content in ordinary diagnostics.
    public var description: String { "OverflowMenuGroup(redacted)" }
    /// Redacts debug output, including future raw fields.
    public var debugDescription: String { description }
    /// Prevents reflective diagnostics from traversing sensitive payload values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Documented Thumbnail display sizes. Thumbnails are square; responsive sizes shrink when the
/// message has less room. New documented sizes can be added without widening an exhaustive enum.
public struct ThumbnailSize: RawRepresentable, Hashable, Sendable {
    /// Exact documented wire size; `MessageComponent.size` also carries unrecognized values.
    public let rawValue: Int

    /// Recognizes one of the supported display sizes without performing any layout work.
    /// - Parameter rawValue: Exact integer from Discord; returns nil outside 0...4.
    public init?(rawValue: Int) {
        guard (0...4).contains(rawValue) else { return nil }
        self.init(rawValue)
    }

    /// Stores the value of a documented constant without rerunning recognition.
    /// - Parameter documented: Maintained wire value in 0...4.
    private init(_ documented: Int) { rawValue = documented }

    /// Large, shrinking on narrower layouts; Discord's default (0).
    public static let largeResponsive = Self(0)
    /// Always large (1).
    public static let large = Self(1)
    /// Medium, shrinking on narrower layouts (2).
    public static let mediumResponsive = Self(2)
    /// Always medium (3).
    public static let medium = Self(3)
    /// Always small (4).
    public static let small = Self(4)
}

/// Documented Menu Action Item styles; they decide which of `custom_id` and `url` is required.
/// New styles can be recognized without widening an exhaustive enum.
public struct MenuActionItemStyle: RawRepresentable, Hashable, Sendable {
    /// Exact documented style integer, independent of the item's current enabled state.
    public let rawValue: Int

    /// Recognizes a documented style without applying placement or identity validation.
    /// - Parameter rawValue: Exact integer from Discord; returns nil outside 1...3.
    public init?(rawValue: Int) {
        guard (1...3).contains(rawValue) else { return nil }
        self.init(rawValue)
    }

    /// Stores a documented constant without rerunning recognition.
    /// - Parameter documented: Maintained wire value in 1...3.
    private init(_ documented: Int) { rawValue = documented }

    /// A standard action that sends an interaction; requires `custom_id` (1, the default).
    public static let `default` = Self(1)
    /// An action with irreversible consequences that sends an interaction; requires `custom_id` (2).
    public static let danger = Self(2)
    /// Navigates to `url` and sends no interaction; forbids `custom_id` (3).
    public static let link = Self(3)
}

/// Original known component discriminators. Existing exhaustive switches remain valid.
/// Use `ComponentKind` for the December 17 additions and future integral types.
public enum ComponentType: Int, Sendable {
    /// The documented actionRow component (wire type 1).
    case actionRow = 1
    /// The documented button component (wire type 2).
    case button = 2
    /// The documented stringSelect component (wire type 3).
    case stringSelect = 3
    /// The documented textInput component (wire type 4).
    case textInput = 4
    /// The documented userSelect component (wire type 5).
    case userSelect = 5
    /// The documented roleSelect component (wire type 6).
    case roleSelect = 6
    /// The documented mentionableSelect component (wire type 7).
    case mentionableSelect = 7
    /// The documented channelSelect component (wire type 8).
    case channelSelect = 8
    /// The documented section component (wire type 9).
    case section = 9
    /// The documented textDisplay component (wire type 10).
    case textDisplay = 10
    /// The documented thumbnail component (wire type 11).
    case thumbnail = 11
    /// The documented mediaGallery component (wire type 12).
    case mediaGallery = 12
    /// The documented file component (wire type 13).
    case file = 13
    /// The documented separator component (wire type 14).
    case separator = 14
    /// The documented container component (wire type 17).
    case container = 17
    /// The documented label component (wire type 18).
    case label = 18
    /// The documented fileUpload component (wire type 19).
    case fileUpload = 19
    /// The documented radioGroup component (wire type 21).
    case radioGroup = 21
    /// The documented checkboxGroup component (wire type 22).
    case checkboxGroup = 22
    /// The documented checkbox component (wire type 23).
    case checkbox = 23
}

/// Extensible API v10 component discriminator. Future integer codes remain representable
/// without adding cases to `ComponentType` or changing existing exhaustive switches.
public struct ComponentKind: RawRepresentable, Hashable, Sendable {
    /// Exact Discord wire integer, including unknown values.
    public let rawValue: Int

    /// Retains a wire integer without applying message or modal placement rules.
    /// - Parameter rawValue: Exact known or future discriminator.
    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Lifts an original discriminator without changing its wire integer.
    /// - Parameter type: Known value of the existing `ComponentType` enum.
    public init(_ type: ComponentType) { self.init(rawValue: type.rawValue) }

    /// V2 layout of items that users expand or collapse locally (24).
    public static let collapsible = Self(rawValue: 24)
    /// V2 control that opens grouped actions (25).
    public static let overflowMenu = Self(rawValue: 25)
    /// Action inside an Overflow Menu group (26).
    public static let menuActionItem = Self(rawValue: 26)
    /// Modal Label child that selects an RGB color (28).
    public static let colorPicker = Self(rawValue: 28)
}

/// A typed interaction value; radio groups may additionally supply an explicit null field.
public enum ComponentInputValue: Sendable, Equatable {
    /// Text input or radio selection string, preserved without normalization.
    case text(String)
    /// Checkbox state.
    case checked(Bool)
}

/// Immutable exact projection of all current message/modal component fields. Only the
/// discriminator is required so partial interaction projections remain representable.
/// Incoming payloads are wire-typed; validateMessage applies stricter creation rules.
/// This final, immutable class permits recursive single accessories/label children;
/// equality compares complete exact raw objects rather than reference identity.
public final class MessageComponent: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Exact discriminator using the original `ComponentType` known cases.
    public let type: RawValue<ComponentType>
    /// Extensible discriminator, including Collapsible, Overflow Menu, Menu Action Item and Color Picker.
    public var kind: ComponentKind { ComponentKind(rawValue: type.rawValue) }
    /// Optional unsigned 32-bit component ID; zero asks Discord to generate one.
    public let id: Field<UInt32>
    /// Optional developer-defined interaction identifier.
    public let customID: Field<String>
    /// Optional ordered row/section/container child components.
    public let components: Field<[MessageComponent]>
    /// Optional section accessory, preserving omission.
    public let accessory: Field<MessageComponent>
    /// Optional label child; modal interactions can return this partial projection.
    public let component: Field<MessageComponent>
    /// Optional button, text-input or Menu Action Item style, retaining future integers.
    public let style: Field<Int>
    /// Documented Menu Action Item style when explicitly present and recognized; omission uses Discord's default.
    public var menuActionStyle: Field<MenuActionItemStyle> {
        guard kind == .menuActionItem, case .value(let raw) = style, let style = MenuActionItemStyle(rawValue: raw)
        else { return .absent }
        return .value(style)
    }
    /// Optional button, Menu Action Item or modal label text.
    public let label: Field<String>
    /// Optional typed button or Menu Action Item emoji.
    public let emoji: Field<PartialEmoji>
    /// Optional premium-button SKU snowflake string.
    public let skuID: Field<String>
    /// Optional link button or Menu Action Item URL; projection performs no navigation.
    public let url: Field<String>
    /// Optional message component disabled state.
    public let disabled: Field<Bool>
    /// Optional string-select/radio/checkbox options in server order.
    public let options: Field<[ComponentOption]>
    /// Optional select/text-input placeholder.
    public let placeholder: Field<String>
    /// Optional minimum selected/uploaded item count.
    public let minValues: Field<Int>
    /// Optional maximum selected/uploaded item count.
    public let maxValues: Field<Int>
    /// Optional modal required state; ignored for message selects.
    public let required: Field<Bool>
    /// Optional user/role/channel select defaults.
    public let defaultValues: Field<[ComponentDefaultValue]>
    /// Optional channel-type filters; integer lexemes are validated exactly.
    public let channelTypes: Field<[Int]>
    /// Optional text-input minimum length.
    public let minLength: Field<Int>
    /// Optional text-input maximum length.
    public let maxLength: Field<Int>
    /// Optional text/radio/checkbox interaction or text-input preset value; null is retained.
    /// Absent for Color Pickers, whose integer `value` uses `colorValue`.
    public let value: Field<ComponentInputValue>
    /// Optional selected/uploaded values; snowflake IDs remain decimal strings.
    public let values: Field<[String]>
    /// Optional exact resolved-data object; entity schemas remain separate projections.
    public let resolved: Field<JSONValue>
    /// Optional Markdown text-display content; mention policy belongs to the message.
    public let content: Field<String>
    /// Optional thumbnail media.
    public let media: Field<UnfurledMediaItem>
    /// Optional description; thumbnail alternate text permits null.
    public let componentDescription: Field<String>
    /// Optional thumbnail/file/container spoiler state.
    public let spoiler: Field<Bool>
    /// Optional media gallery items; absent for Collapsibles, whose `items` use `collapsibleItems`.
    public let items: Field<[MediaGalleryItem]>
    /// Optional Collapsible items, projected from a Collapsible's `items`.
    public let collapsibleItems: Field<[CollapsibleItem]>
    /// Optional Overflow Menu groups.
    public let groups: Field<[OverflowMenuGroup]>
    /// Optional Color Picker preselected RGB color in 0...16777215, projected from its `default`.
    public let defaultColor: Field<UInt32>
    /// Optional submitted Color Picker RGB color, projected from its `value`. Null means no color
    /// was selected in an optional picker.
    public let colorValue: Field<UInt32>
    /// Optional attached-file media.
    public let file: Field<UnfurledMediaItem>
    /// Optional response-only file name.
    public let name: Field<String>
    /// Optional response-only File size in bytes, or a Thumbnail's display size: 0 Large Responsive
    /// (the default), 1 Large, 2 Medium Responsive, 3 Medium or 4 Small. Responsive sizes shrink on
    /// narrower layouts. Messages validate Thumbnail sizes 0...4.
    public let size: Field<UInt64>
    /// Documented Thumbnail size when explicitly present and recognized; omission uses Discord's default.
    public var thumbnailSize: Field<ThumbnailSize> {
        guard type.knownValue == .thumbnail, case .value(let raw) = size,
              let number = Int(exactly: raw), let size = ThumbnailSize(rawValue: number) else { return .absent }
        return .value(size)
    }
    /// Optional separator divider state.
    public let divider: Field<Bool>
    /// Optional separator spacing discriminator.
    public let spacing: Field<Int>
    /// Optional nullable RGB container accent.
    public let accentColor: Field<Int>
    /// Optional file-upload filters.
    public let fileTypes: Field<[String]>
    /// Optional checkbox default state; absent for Color Pickers, whose `default` uses `defaultColor`.
    public let isDefault: Field<Bool>
    /// Complete exact original object, including unmodeled future variants and fields.
    public let rawFields: [String: JSONValue]

    /// Parses one bounded component definition or partial interaction component.
    /// - Parameters:
    ///   - data: Complete untrusted UTF-8 JSON object with an integral type discriminator.
    ///   - limits: Byte/depth/node bounds, shared by nested projections; defaults to the library policy.
    /// - Throws: Safe JSON errors or invalid-response errors for malformed modeled fields.
    /// The extended kinds project recognizable fields without rejecting previously opaque payloads.
    /// A malformed extended field remains in `rawFields` and is rejected by applicable request or input validation.
    /// Already decoded IDs and component text are not re-encoded against the input byte limit.
    public convenience init(data: Data, limits: JSONLimits = .default) throws {
        try self.init(verifiedValue: JSONValue.parse(data, limits: limits), limits: limits)
    }

    /// Projects an exact JSON object under explicit bounds; convenient for offline request composition.
    /// - Parameters:
    ///   - jsonValue: Complete JSON component object, including unknown fields to retain.
    ///   - limits: Bounds enforced before traversal; defaults to 1 MiB, depth 64, and 100,000 nodes.
    /// - Throws: Safe JSON bounds errors or malformed-field errors; no I/O or mutation occurs.
    public convenience init(jsonValue: JSONValue, limits: JSONLimits = .default) throws {
        _ = try jsonValue.serialized(limits: limits)
        try self.init(verifiedValue: jsonValue, limits: limits)
    }

    /// Projects an already bounded subtree without serializing each recursive child again.
    /// - Parameters:
    ///   - verifiedValue: Object from a complete tree that passed the caller's JSON bounds.
    ///   - limits: Bounds enforced at the tree's public entry point.
    /// - Throws: Safe invalid-response errors for missing or malformed modeled fields.
    /// Immutable raw dictionaries share tree storage; no I/O or state mutation occurs.
    init(verifiedValue: JSONValue, limits: JSONLimits) throws {
        let object = try PayloadObject(verifiedValue, limits: limits)
        let wireType = try object.required("type", RawValue<ComponentType>.self)
        type = wireType
        let knownType = wireType.knownValue
        rawFields = object.resource.fields
        let kind = ComponentKind(rawValue: wireType.rawValue)
        let menuItem = kind == .menuActionItem, picker = kind == .colorPicker
        let extended = menuItem || picker || kind == .collapsible || kind == .overflowMenu
        let projected = knownType == nil ? try PayloadObject(.object([:]), limits: limits) : object
        id = extended ? (try? object.field("id", UInt32.self)) ?? .absent : try projected.field("id", UInt32.self)
        customID = menuItem || picker ? (try? object.customIDField()) ?? .absent : try projected.customIDField()
        components = try projected.array("components") { try MessageComponent(verifiedValue: $0, limits: limits) }
        accessory = try projected.nested("accessory") { try MessageComponent(verifiedValue: $0, limits: limits) }
        component = try projected.nested("component") { try MessageComponent(verifiedValue: $0, limits: limits) }
        style = menuItem ? (try? object.field("style", Int.self)) ?? .absent : try projected.field("style", Int.self)
        label = menuItem ? (try? object.componentText("label")) ?? .absent : try projected.componentText("label")
        if menuItem {
            emoji = (try? object.nested("emoji") { try PartialEmoji(value: $0, limits: limits) }) ?? .absent
        } else {
            emoji = try projected.nested("emoji") { try PartialEmoji(value: $0, limits: limits) }
        }
        skuID = try projected.field("sku_id", String.self)
        url = menuItem ? (try? object.componentText("url")) ?? .absent : try projected.componentText("url")
        disabled = menuItem ? (try? object.field("disabled", Bool.self)) ?? .absent : try projected.field("disabled", Bool.self)
        options = try projected.array("options") { try ComponentOption(value: $0, limits: limits) }
        placeholder = try projected.field("placeholder", String.self)
        minValues = try projected.field("min_values", Int.self)
        maxValues = try projected.field("max_values", Int.self)
        required = picker ? (try? object.field("required", Bool.self)) ?? .absent : try projected.field("required", Bool.self)
        defaultValues = try projected.array("default_values") { try ComponentDefaultValue(value: $0, limits: limits) }
        channelTypes = try projected.array("channel_types") { value in
            let element = try PayloadObject(.object(["value": value]), limits: limits)
            return try element.required("value", Int.self)
        }
        minLength = try projected.field("min_length", Int.self)
        maxLength = try projected.field("max_length", Int.self)
        value = try projected.nested("value", nullable: knownType == .radioGroup) { value in
            if knownType == .checkbox {
                guard case .bool(let checked) = value else { throw DiscordError.transport(.invalidResponse) }
                return ComponentInputValue.checked(checked)
            }
            if knownType == .textInput || knownType == .radioGroup {
                guard case .string(let text) = value else { throw DiscordError.transport(.invalidResponse) }
                return ComponentInputValue.text(text)
            }
            switch value {
            case .string(let text): return ComponentInputValue.text(text)
            case .bool(let checked): return ComponentInputValue.checked(checked)
            default: throw DiscordError.transport(.invalidResponse)
            }
        }
        values = try projected.field("values", [String].self)
        resolved = try projected.nested("resolved") { value in
            guard case .object = value else { throw DiscordError.transport(.invalidResponse) }
            return value
        }
        content = try projected.componentText("content")
        media = try projected.nested("media") { try UnfurledMediaItem(value: $0, limits: limits) }
        componentDescription = menuItem ? (try? object.componentText("description")) ?? .absent
            : try projected.componentText("description", nullable: knownType == .thumbnail)
        spoiler = try projected.field("spoiler", Bool.self)
        items = try projected.array("items") { try MediaGalleryItem(value: $0, limits: limits) }
        collapsibleItems = kind == .collapsible
            ? (try? object.array("items") { try CollapsibleItem(value: $0, limits: limits) }) ?? .absent : .absent
        groups = kind == .overflowMenu
            ? (try? object.array("groups") { try OverflowMenuGroup(value: $0, limits: limits) }) ?? .absent : .absent
        defaultColor = picker ? Self.rgbField("default", in: object) : .absent
        colorValue = picker ? Self.rgbField("value", in: object, nullable: true) : .absent
        file = try projected.nested("file") { try UnfurledMediaItem(value: $0, limits: limits) }
        name = try projected.field("name", String.self)
        size = try projected.field("size", UInt64.self)
        divider = try projected.field("divider", Bool.self)
        spacing = try projected.field("spacing", Int.self)
        accentColor = try projected.field("accent_color", Int.self, nullable: true)
        fileTypes = try projected.field("file_types", [String].self)
        isDefault = try projected.field("default", Bool.self)
        for field in [skuID] {
            if case .value(let id) = field {
                guard !id.isEmpty, id.utf8.allSatisfy({ (48...57).contains($0) }), UInt64(id) != nil
                else { throw DiscordError.transport(.invalidResponse) }
            }
        }
    }

    /// Projects an RGB member without accepting out-of-range or malformed wire values as a color.
    /// - Parameters:
    ///   - key: Picker member name.
    ///   - object: Original bounded picker object; malformed members remain in its raw fields.
    ///   - nullable: Whether to project explicit null, used only for submitted values.
    /// - Returns: A valid 24-bit RGB value, a permitted null, or absence.
    private static func rgbField(_ key: String, in object: PayloadObject, nullable: Bool = false) -> Field<UInt32> {
        guard let field = try? object.field(key, UInt32.self, nullable: nullable) else { return .absent }
        switch field {
        case .value(let color) where color <= 0xFFFFFF: return .value(color)
        case .null: return .null
        default: return .absent
        }
    }

    /// Compares complete wire objects, including unknown keys and numeric lexemes.
    /// - Parameters:
    ///   - lhs: First immutable component projection.
    ///   - rhs: Second immutable component projection.
    /// - Returns: True for equal payloads regardless of object identity.
    public static func == (lhs: MessageComponent, rhs: MessageComponent) -> Bool { lhs.rawFields == rhs.rawFields }

    /// Exposes the exact immutable tree for explicitly validated request composition.
    /// - Returns: The complete original component object; callers must validate message context before sending.
    public func jsonValue() throws -> JSONValue { .object(rawFields) }

    /// Redacts all payload content in ordinary diagnostics.
    public var description: String { "MessageComponent(redacted)" }
    /// Redacts debug output, including future raw fields.
    public var debugDescription: String { description }
    /// Prevents reflective diagnostics from traversing sensitive payload values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

extension PayloadObject {
    /// Projects the exact decoded custom ID from a bounded component or interaction object.
    /// - Returns: The original string or absence, without normalizing it or applying a length policy.
    /// - Throws: Invalid-response for a present null or nonstring. The containing JSON was already
    ///   bounded; re-encoding a string here could expand escapes past its original input budget.
    func customIDField() throws -> Field<String> {
        try componentText("custom_id")
    }

    /// Reads an already bounded component string without re-encoding escapes.
    /// - Parameters:
    ///   - name: Wire key of the decoded member.
    ///   - nullable: Whether explicit null can be projected; omitted members remain absent.
    /// - Returns: The original decoded string, absence, or permitted null. Request length rules still apply separately.
    /// - Throws: Safe invalid-response for a nonstring or forbidden null.
    fileprivate func componentText(_ name: String, nullable: Bool = false) throws -> Field<String> {
        try nested(name, nullable: nullable) { value in
            guard case .string(let text) = value else { throw DiscordError.transport(.invalidResponse) }
            return text
        }
    }
}

/// Literal wire identity shared by component and modal custom IDs. Unlike `String`,
/// canonically equivalent Unicode spellings compare equal only when their UTF-8 bytes match.
package struct LiteralCustomID: Hashable, Sendable {
    /// Original spelling for wire data and metadata.
    package let text: String

    /// Retains the supplied text without normalizing it or replacing the caller's scalar-length checks.
    /// - Parameter text: The custom ID as supplied by an author or interaction.
    package init(_ text: String) { self.text = text }

    /// Returns true only when both IDs have the same UTF-8 code units in the same order.
    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.text.utf8.elementsEqual(rhs.text.utf8)
    }

    /// Feeds the literal UTF-8 length and bytes, not the canonical `String` hash, into `hasher`.
    package func hash(into hasher: inout Hasher) {
        hasher.combine(text.utf8.count)
        for byte in text.utf8 { hasher.combine(byte) }
    }
}

/// Counts type-10 content against one outgoing message or modal's shared limit.
struct TextDisplayBudget {
    /// Number of Unicode scalars still available to Text Displays in this payload.
    private var remainingScalars: Int

    /// Starts an independent budget for the complete outgoing payload.
    init() {
        remainingScalars = 4_000
    }

    /// Consumes the exact wire text, stopping once it exceeds the remaining allowance.
    /// - Parameter text: Content of a Text Display in this payload.
    /// - Throws: Redacted invalid-value error when the content would exceed the shared limit.
    mutating func consume(_ text: String) throws {
        let length = text.unicodeScalars.prefix(remainingScalars + 1).count
        guard length <= remainingScalars else { throw DiscordError.validation(.invalidValue) }
        remainingScalars -= length
    }
}

extension MessageComponent {
    /// Validates message component placement and request limits.
    ///
    /// All Text Displays in a V2 message share an inclusive budget of 4,000 Unicode
    /// scalars per invocation. The budget covers the supplied content strings at
    /// the root and inside sections, containers and collapsible items.
    ///
    /// V2 messages also accept the components documented on 2026-12-17:
    /// - Collapsible (24), at the root or in a Container, with one to ten items. Each item has a
    ///   1...100 scalar `label`, optional 1...100 scalar `description`, optional `expanded`
    ///   and at least one Action Row, Section, Text Display, Media Gallery, File or Separator.
    ///   Its children count toward the 40-component limit; its items do not.
    /// - Overflow Menu (25), in an Action Row with at most five Buttons and Overflow Menus
    ///   combined, or as a Section accessory. It has one to eight `groups`, each with an optional
    ///   1...80 scalar `label` and one to eight Menu Action Items, eight in total.
    /// - Menu Action Item (26), only inside an Overflow Menu group, with a 1...80 scalar `label`,
    ///   `style` 1 default, 2 danger or 3 link, optional 1...100 scalar `description`, `emoji`
    ///   and `disabled`. Default and danger items require `custom_id` and forbid `url`; link
    ///   items require a nonempty `url` of at most 512 scalars and forbid `custom_id`.
    /// - Thumbnail `size` 0...4.
    ///
    /// Explicit null is rejected for these optional fields. Color Pickers (28) are modal-only.
    /// - Parameters:
    ///   - components: Ordered top-level components; an empty array intentionally clears components on edit.
    ///   - componentsV2: Whether the containing message sets IS_COMPONENTS_V2. Legacy messages
    ///     allow five action rows; V2 allows forty total components including nested accessories.
    /// - Throws: `DiscordError.validation(.invalidValue)` for modal/unknown types, invalid nesting,
    ///   duplicate nonzero IDs or byte-identical custom IDs, response-only fields, incompatible button fields,
    ///   or documented count/string/range violations. Content/embed/poll/sticker conflicts belong
    ///   to the containing request validator. No payload content appears in errors.
    public static func validateMessage(_ components: [MessageComponent], componentsV2: Bool) throws {
        guard componentsV2 || components.count <= 5 else { throw DiscordError.validation(.invalidValue) }
        var pending = components.map { ($0, Optional<Int>.none) }
        var count = 0
        var ids = Set<UInt32>()
        var customIDs = Set<LiteralCustomID>()
        var textDisplayBudget = TextDisplayBudget()
        while let (component, parent) = pending.popLast() {
            count += 1
            guard !componentsV2 || count <= 40 else { throw DiscordError.validation(.invalidValue) }
            let node: ComponentValidationNode
            if [.collapsible, .overflowMenu, .menuActionItem].contains(component.kind) {
                node = try component.validateMenuOrCollapsible(parent: parent, componentsV2: componentsV2)
            } else {
                try component.validateDefinition(parent: parent, componentsV2: componentsV2, textDisplayBudget: &textDisplayBudget)
                let id: UInt32? = if case .value(let id) = component.id { id } else { nil }
                let customID: String? = if case .value(let customID) = component.customID { customID } else { nil }
                node = ComponentValidationNode(id: id, customID: customID)
            }
            if let id = node.id, id != 0 {
                guard ids.insert(id).inserted else { throw DiscordError.validation(.invalidValue) }
            }
            if let customID = node.customID {
                guard (1...100).contains(customID.unicodeScalars.count), customIDs.insert(LiteralCustomID(customID)).inserted
                else { throw DiscordError.validation(.invalidValue) }
            }
            pending.append(contentsOf: try component.messageChildren().map { ($0, component.type.rawValue) })
        }
    }

    /// Projects the immediate message children without revalidating or re-encoding them.
    /// - Returns: Nested components and accessories, including the components of Collapsible items
    ///   and Overflow Menu groups (the items and groups are not themselves nodes).
    /// - Throws: Invalid-value if a required item or group projection is unavailable before validation.
    func messageChildren() throws -> [MessageComponent] {
        switch kind {
        case .collapsible: return try require(collapsibleItems).flatMap(\.components)
        case .overflowMenu: return try require(groups).flatMap(\.components)
        default:
            var children: [MessageComponent] = []
            if case .value(let nested) = components { children = nested }
            if case .value(let accessory) = accessory { children.append(accessory) }
            return children
        }
    }

    /// Requires a present field while keeping response omission separate from request validity.
    /// - Parameter field: Optional projection that must contain a nonnull request value.
    /// - Returns: The unwrapped value without copying referenced component objects.
    /// - Throws: Safe invalid-value errors for absent/null fields.
    private func require<T>(_ field: Field<T>) throws -> T {
        guard case .value(let value) = field else { throw DiscordError.validation(.invalidValue) }
        return value
    }

    /// Applies one optional string length bound without changing omitted/null values.
    /// - Parameters:
    ///   - field: Optional string; null is accepted only when its response projector permits it.
    ///   - maximum: Inclusive maximum number of Unicode scalars, never encoded UTF-8 bytes.
    /// - Throws: Safe invalid-value errors when the string exceeds the current wire limit.
    private func length(_ field: Field<String>, maximum: Int) throws {
        if case .value(let value) = field, value.unicodeScalars.count > maximum {
            throw DiscordError.validation(.invalidValue)
        }
    }

    /// Validates a button/select emoji's documented writable keys and nonempty identity.
    /// - Parameter emoji: Typed partial emoji; ID range/type was checked during projection.
    /// - Throws: Invalid-value errors for missing identity or undocumented request keys.
    private func validateEmoji(_ emoji: PartialEmoji) throws {
        let fields = emoji.rawFields
        let hasID: Bool
        let hasName: Bool
        if case .value(let id) = emoji.id { hasID = !id.isEmpty } else { hasID = false }
        if case .value(let name) = emoji.name { hasName = !name.isEmpty } else { hasName = false }
        guard hasID || hasName, Set(fields.keys).isSubset(of: ["id", "name", "animated"])
        else { throw DiscordError.validation(.invalidValue) }
    }

    /// Rejects response metadata from developer-set media objects and checks attachment-only files.
    /// - Parameters:
    ///   - media: Exact typed unfurled media object.
    ///   - attachmentOnly: Whether the file component requires an attachment reference.
    /// - Throws: Invalid-value errors for missing URLs, response-only keys, or nonattachment file URLs.
    private func validateMedia(_ media: UnfurledMediaItem, attachmentOnly: Bool = false) throws {
        guard !media.url.isEmpty, Set(media.rawFields.keys) == ["url"],
              !attachmentOnly || (media.url.hasPrefix("attachment://") && media.url.count > "attachment://".count)
        else { throw DiscordError.validation(.invalidValue) }
    }

    /// Validates one node's current message schema and permitted parent relationship.
    /// - Parameters:
    ///   - parent: Parent wire type, or nil for a top-level component. Section accessories share the
    ///     section parent; Collapsible children use 24.
    ///   - componentsV2: Whether V2 content/layout component types are enabled by the containing message.
    ///   - textDisplayBudget: Shared remaining allowance for Text Display content in this message.
    /// - Throws: Sanitized invalid-value errors for all incompatible shapes. Recursion is handled
    ///   iteratively by validateMessage, keeping total-node and uniqueness accounting global.
    private func validateDefinition(parent: Int?, componentsV2: Bool,
                                    textDisplayBudget: inout TextDisplayBudget) throws {
        guard let type = type.knownValue else { throw DiscordError.validation(.invalidValue) }
        let allowedTop: Set<ComponentType> = componentsV2
            ? [.actionRow, .section, .textDisplay, .mediaGallery, .file, .separator, .container] : [.actionRow]
        if let parent {
            let allowed: Set<ComponentType>
            switch parent {
            case ComponentType.actionRow.rawValue:
                allowed = [.button, .stringSelect, .userSelect, .roleSelect, .mentionableSelect, .channelSelect]
            case ComponentType.section.rawValue: allowed = [.textDisplay, .button, .thumbnail]
            case ComponentType.container.rawValue: allowed = [.actionRow, .textDisplay, .section, .mediaGallery, .separator, .file]
            case ComponentKind.collapsible.rawValue:
                allowed = [.actionRow, .section, .textDisplay, .mediaGallery, .file, .separator]
            default: allowed = []
            }
            guard allowed.contains(type) else { throw DiscordError.validation(.invalidValue) }
        } else {
            guard allowedTop.contains(type) else { throw DiscordError.validation(.invalidValue) }
        }
        let keys: Set<String>
        switch type {
        case .actionRow: keys = ["components"]
        case .button: keys = ["style", "label", "emoji", "custom_id", "sku_id", "url", "disabled"]
        case .stringSelect: keys = ["custom_id", "options", "placeholder", "min_values", "max_values", "required", "disabled"]
        case .userSelect, .roleSelect, .mentionableSelect: keys = ["custom_id", "placeholder", "default_values", "min_values", "max_values", "required", "disabled"]
        case .channelSelect: keys = ["custom_id", "placeholder", "default_values", "min_values", "max_values", "required", "disabled", "channel_types"]
        case .section: keys = ["components", "accessory"]
        case .textDisplay: keys = ["content"]
        case .thumbnail: keys = ["media", "description", "spoiler", "size"]
        case .mediaGallery: keys = ["items"]
        case .file: keys = ["file", "spoiler"]
        case .separator: keys = ["divider", "spacing"]
        case .container: keys = ["components", "accent_color", "spoiler"]
        default: throw DiscordError.validation(.invalidValue)
        }
        guard Set(rawFields.keys).isSubset(of: keys.union(["type", "id"]))
        else { throw DiscordError.validation(.invalidValue) }
        switch type {
        case .actionRow:
            let children = try require(components)
            guard (1...5).contains(children.count),
                  children.allSatisfy({ $0.type.knownValue == .button || (componentsV2 && $0.kind == .overflowMenu) })
                    || (children.count == 1 && [3, 5, 6, 7, 8].contains(children[0].type.rawValue))
            else { throw DiscordError.validation(.invalidValue) }
        case .button:
            let style = try require(style)
            guard (1...6).contains(style) else { throw DiscordError.validation(.invalidValue) }
            try length(label, maximum: 80)
            try length(url, maximum: 512)
            if case .value(let emoji) = emoji { try validateEmoji(emoji) }
            switch style {
            case 5:
                guard !(try require(url)).isEmpty, customID == .absent, skuID == .absent
                else { throw DiscordError.validation(.invalidValue) }
            case 6:
                _ = try require(skuID)
                guard customID == .absent, label == .absent, url == .absent, emoji == .absent
                else { throw DiscordError.validation(.invalidValue) }
            default:
                _ = try require(customID)
                guard url == .absent, skuID == .absent else { throw DiscordError.validation(.invalidValue) }
            }
        case .stringSelect, .userSelect, .roleSelect, .mentionableSelect, .channelSelect:
            try validateSelect(type)
        case .section:
            let children = try require(components)
            let accessory = try require(accessory)
            guard (1...3).contains(children.count), children.allSatisfy({ $0.type.knownValue == .textDisplay }),
                  accessory.type.knownValue == .button || accessory.type.knownValue == .thumbnail || accessory.kind == .overflowMenu
            else { throw DiscordError.validation(.invalidValue) }
        case .textDisplay:
            try textDisplayBudget.consume(require(content))
        case .thumbnail:
            try validateMedia(require(media))
            try length(componentDescription, maximum: 1024)
            if case .value(let size) = size, size > 4 { throw DiscordError.validation(.invalidValue) }
        case .mediaGallery:
            let items = try require(items)
            guard (1...10).contains(items.count) else { throw DiscordError.validation(.invalidValue) }
            for item in items {
                guard Set(item.rawFields.keys).isSubset(of: ["media", "description", "spoiler"])
                else { throw DiscordError.validation(.invalidValue) }
                try validateMedia(item.media)
                try length(item.itemDescription, maximum: 1024)
            }
        case .file:
            try validateMedia(require(file), attachmentOnly: true)
        case .separator:
            if case .value(let spacing) = spacing, ![1, 2].contains(spacing) {
                throw DiscordError.validation(.invalidValue)
            }
        case .container:
            _ = try require(components)
            if case .value(let color) = accentColor, !(0...0xFFFFFF).contains(color) {
                throw DiscordError.validation(.invalidValue)
            }
        default: throw DiscordError.validation(.invalidValue)
        }
    }

    /// Applies message select constraints, retaining API defaults when fields are omitted.
    /// - Parameter type: Known string/user/role/mentionable/channel select type.
    /// - Throws: Invalid-value errors for missing IDs, invalid counts, duplicate option values,
    ///   malformed options/defaults, or default IDs whose types do not match the selected menu.
    private func validateSelect(_ type: ComponentType) throws {
        _ = try require(customID)
        try length(placeholder, maximum: 150)
        let minimum: Int
        let maximum: Int
        if case .value(let value) = minValues { minimum = value } else { minimum = 1 }
        if case .value(let value) = maxValues { maximum = value } else { maximum = 1 }
        guard (0...25).contains(minimum), (1...25).contains(maximum), minimum <= maximum
        else { throw DiscordError.validation(.invalidValue) }
        if type == .stringSelect {
            let options = try require(options)
            guard (1...25).contains(options.count), maximum <= options.count,
                  Set(options.map(\.value)).count == options.count
            else { throw DiscordError.validation(.invalidValue) }
            var defaultCount = 0
            for option in options {
                guard Set(option.rawFields.keys).isSubset(of: ["label", "value", "description", "emoji", "default"]),
                      (1...100).contains(option.label.unicodeScalars.count),
                      (1...100).contains(option.value.unicodeScalars.count)
                else { throw DiscordError.validation(.invalidValue) }
                try length(option.optionDescription, maximum: 100)
                if case .value(let emoji) = option.emoji { try validateEmoji(emoji) }
                if option.isDefault == .value(true) { defaultCount += 1 }
            }
            guard defaultCount <= maximum else { throw DiscordError.validation(.invalidValue) }
        } else if case .value(let defaults) = defaultValues {
            let allowed: Set<String>
            switch type {
            case .userSelect: allowed = ["user"]
            case .roleSelect: allowed = ["role"]
            case .mentionableSelect: allowed = ["user", "role"]
            default: allowed = ["channel"]
            }
            guard (minimum...maximum).contains(defaults.count),
                  Set(defaults.map { $0.type + ":" + $0.id }).count == defaults.count,
                  defaults.allSatisfy({ allowed.contains($0.type) && Set($0.rawFields.keys) == ["id", "type"] })
            else { throw DiscordError.validation(.invalidValue) }
        }
    }
}

/// IDs from one validated component for message-wide uniqueness checks.
struct ComponentValidationNode {
    /// Explicit component ID; zero and nil are excluded from uniqueness checks.
    let id: UInt32?
    /// Interaction identifier that must be unique across the message.
    let customID: String?
}

/// Strict request-side reader for exact component, item and group objects. It rejects explicit
/// null and undocumented keys that response projection accepts. Every failure is the redacted
/// request-validation error, so raw values never reach diagnostics.
struct RawComponentObject {
    /// Exact object members, including members rejected by `allowing(_:)`.
    let fields: [String: JSONValue]

    /// Requires a JSON object.
    /// - Parameter value: Raw component, item or group value.
    /// - Throws: Invalid-value for every non-object value.
    init(_ value: JSONValue) throws {
        guard case .object(let fields) = value else { throw DiscordError.validation(.invalidValue) }
        self.fields = fields
    }

    /// Rejects undocumented and response-only members.
    /// - Parameter keys: Every key the request shape documents.
    /// - Throws: Invalid-value when any other key is present.
    func allowing(_ keys: Set<String>) throws {
        guard Set(fields.keys).isSubset(of: keys) else { throw DiscordError.validation(.invalidValue) }
    }

    /// Reads a string whose length is counted in Unicode scalars.
    /// - Parameters:
    ///   - key: Member name.
    ///   - lengths: Inclusive scalar-count range.
    ///   - required: Whether omission is invalid.
    /// - Returns: The string, or nil when an optional member is omitted.
    /// - Throws: Invalid-value for omission of a required member, null, other types or lengths.
    func string(_ key: String, lengths: ClosedRange<Int>, required: Bool = false) throws -> String? {
        guard let value = fields[key] else {
            guard !required else { throw DiscordError.validation(.invalidValue) }
            return nil
        }
        guard case .string(let text) = value, lengths.contains(text.unicodeScalars.prefix(lengths.upperBound + 1).count)
        else { throw DiscordError.validation(.invalidValue) }
        return text
    }

    /// Reads an optional Boolean.
    /// - Parameter key: Member name.
    /// - Returns: The value, or nil when omitted.
    /// - Throws: Invalid-value for null and other types.
    func bool(_ key: String) throws -> Bool? {
        guard let value = fields[key] else { return nil }
        guard case .bool(let flag) = value else { throw DiscordError.validation(.invalidValue) }
        return flag
    }

    /// Reads an optional integer from its exact JSON lexeme.
    /// - Parameters:
    ///   - key: Member name.
    ///   - range: Inclusive accepted values.
    /// - Returns: The value, or nil when omitted.
    /// - Throws: Invalid-value for null, other types, fractions, exponents and out-of-range values.
    func integer(_ key: String, in range: ClosedRange<Int>) throws -> Int? {
        guard let value = fields[key] else { return nil }
        guard case .number(let number) = value, let integer = Int(number.rawValue), range.contains(integer)
        else { throw DiscordError.validation(.invalidValue) }
        return integer
    }

    /// Reads an array whose element count is bounded.
    /// - Parameters:
    ///   - key: Member name; the array is required.
    ///   - counts: Inclusive element-count range.
    /// - Returns: Elements in wire order.
    /// - Throws: Invalid-value for omission, null, other types or counts.
    func array(_ key: String, counts: ClosedRange<Int>) throws -> [JSONValue] {
        guard case .array(let values) = fields[key], counts.contains(values.count)
        else { throw DiscordError.validation(.invalidValue) }
        return values
    }

    /// Reads the shared optional component ID.
    /// - Returns: The unsigned 32-bit ID, or nil when omitted.
    /// - Throws: Invalid-value for null, other types and values outside `UInt32`.
    func componentID() throws -> UInt32? {
        guard let value = fields["id"] else { return nil }
        guard case .number(let number) = value, let id = UInt32(number.rawValue)
        else { throw DiscordError.validation(.invalidValue) }
        return id
    }
}

extension MessageComponent {
    /// Validates a Collapsible, Overflow Menu or Menu Action Item and returns its traversal contribution.
    /// - Parameters:
    ///   - parent: Parent wire type, or nil at the root. Menu Action Items use the Overflow Menu's 25.
    ///   - componentsV2: Whether the message sets IS_COMPONENTS_V2; legacy messages reject all three.
    /// - Returns: IDs to check globally before traversing this node's projected children.
    /// - Throws: Invalid-value for placement, undocumented keys, explicit null, wrong types, lengths,
    ///   counts, styles and style-dependent fields.
    func validateMenuOrCollapsible(parent: Int?, componentsV2: Bool) throws -> ComponentValidationNode {
        guard componentsV2 else { throw DiscordError.validation(.invalidValue) }
        let object = try RawComponentObject(.object(rawFields))
        switch kind {
        case .collapsible:
            guard parent == nil || parent == ComponentType.container.rawValue
            else { throw DiscordError.validation(.invalidValue) }
            try object.allowing(["type", "id", "items"])
            for value in try object.array("items", counts: 1...10) {
                let item = try RawComponentObject(value)
                try item.allowing(["label", "description", "expanded", "components"])
                _ = try item.string("label", lengths: 1...100, required: true)
                _ = try item.string("description", lengths: 1...100)
                _ = try item.bool("expanded")
                _ = try item.array("components", counts: 1...Int.max)
            }
            return ComponentValidationNode(id: try object.componentID(), customID: nil)
        case .overflowMenu:
            guard parent == ComponentType.actionRow.rawValue || parent == ComponentType.section.rawValue
            else { throw DiscordError.validation(.invalidValue) }
            try object.allowing(["type", "id", "groups"])
            var itemCount = 0
            for value in try object.array("groups", counts: 1...8) {
                let group = try RawComponentObject(value)
                try group.allowing(["label", "components"])
                _ = try group.string("label", lengths: 1...80)
                itemCount += try group.array("components", counts: 1...8).count
                guard itemCount <= 8 else { throw DiscordError.validation(.invalidValue) }
            }
            return ComponentValidationNode(id: try object.componentID(), customID: nil)
        case .menuActionItem:
            guard parent == ComponentKind.overflowMenu.rawValue else { throw DiscordError.validation(.invalidValue) }
            try object.allowing(["type", "id", "custom_id", "label", "style", "description", "url", "emoji", "disabled"])
            _ = try object.string("label", lengths: 1...80, required: true)
            _ = try object.string("description", lengths: 1...100)
            _ = try object.bool("disabled")
            if object.fields["emoji"] != nil { try validateEmoji(require(emoji)) }
            let isLink = try object.integer("style", in: 1...3) == MenuActionItemStyle.link.rawValue
            let url = try object.string("url", lengths: 1...512, required: isLink)
            let customID = try object.string("custom_id", lengths: 1...100, required: !isLink)
            guard isLink ? customID == nil : url == nil else { throw DiscordError.validation(.invalidValue) }
            return ComponentValidationNode(id: try object.componentID(), customID: customID)
        default:
            throw DiscordError.validation(.invalidValue)
        }
    }
}
