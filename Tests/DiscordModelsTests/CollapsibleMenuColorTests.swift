// File: Tests/DiscordModelsTests/CollapsibleMenuColorTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import Foundation
import Testing
@testable import DiscordModels

/// Covers typed projection and strict validation for Collapsible (24), Overflow Menu (25),
/// Menu Action Item (26), Color Picker (28) and Thumbnail sizes.
/// Every fixture is local JSON; no request leaves the process.
@Suite struct CollapsibleMenuColorTests {
    /// Item children cover every documented kind, and a Collapsible is valid at the root and in a Container.
    /// - Throws: Unexpected fixture, validation or serialization failures fail the test.
    @Test func collapsibleAtRootAndInContainer() throws {
        let collapsible = """
        {"type":24,"id":7,"items":[
          {"label":"Rules","description":"Read first","expanded":true,"components":[
            {"type":10,"content":"One"},
            {"type":9,"components":[{"type":10,"content":"Two"}],"accessory":{"type":11,"media":{"url":"https://example.test/a.png"},"size":4}},
            {"type":1,"components":[{"type":2,"style":1,"custom_id":"accept"}]},
            {"type":12,"items":[{"media":{"url":"https://example.test/b.png"}}]},
            {"type":13,"file":{"url":"attachment://rules.txt"}},
            {"type":14,"divider":false}]},
          {"label":"FAQ","components":[{"type":10,"content":"Three"}]}]}
        """
        let root = try parse(collapsible)
        #expect(root.kind == .collapsible && root.type.knownValue == nil)
        try MessageComponent.validateMessage([root], componentsV2: true)
        try MessageComponent.validateMessage([parse("{\"type\":17,\"components\":[\(collapsible)]}")], componentsV2: true)
        let message = try MessageCreate(components: .value([root]), flags: .value(.isComponentsV2))
        #expect(try JSONValue.parse(message.serialized()) == .object([
            "flags": .number(try JSONNumber(rawValue: "32768")), "components": .array([try root.jsonValue()])]))
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([root], componentsV2: false) }
    }

    /// Message uniqueness checks literal custom IDs across old Buttons and new grouped Menu Action Items.
    /// - Throws: Unexpected fixture or valid V2 layout errors.
    @Test func messageCustomIDsAreLiteral() throws {
        let buttonID = "caf\u{00E9}"
        let row = try parse(#"{"type":1,"components":[{"type":2,"style":1,"label":"Button","custom_id":"\#(buttonID)"}]}"#)
        let distinct = try parse(#"{"type":1,"components":[{"type":25,"groups":[{"components":[{"type":26,"label":"Item","custom_id":"cafe\u0301"}]}]}]}"#)
        let repeated = try parse(#"{"type":1,"components":[{"type":25,"groups":[{"components":[{"type":26,"label":"Item","custom_id":"caf\u00E9"}]}]}]}"#)
        try MessageComponent.validateMessage([row, distinct], componentsV2: true)
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([row, repeated], componentsV2: true)
        }
    }

    /// Modal authoring distinguishes literal custom IDs while still rejecting an identical ID across leaf kinds.
    /// - Throws: Unexpected text input/Color Picker fixture or valid modal construction errors.
    @Test func authoredModalFieldIDsAreLiteral() throws {
        let input = try parse(#"{"type":1,"components":[{"type":4,"style":1,"label":"Text","custom_id":"caf\u00E9"}]}"#)
        let distinct = try InteractionModal.colorPickerLabel("Color", customID: "cafe\u{0301}")
        let repeated = try InteractionModal.colorPickerLabel("Color", customID: "caf\u{00E9}")
        _ = try InteractionModal(customID: "form", title: "Appearance", components: [input, distinct])
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try InteractionModal(customID: "form", title: "Appearance", components: [input, repeated])
        }
    }

    /// A compact Menu Action Item keeps a valid ID even when encoding that string would exceed the original budget.
    /// - Throws: Unexpected parse or projection errors at the inclusive input limit.
    @Test func menuItemIDKeepsOriginalByteLimit() throws {
        let id = String(repeating: "/", count: 100)
        let bytes = Data(#"{"components":[{"type":26,"label":"Open","custom_id":"\#(id)"}]}"#.utf8)
        let group = try OverflowMenuGroup(data: bytes, limits: JSONLimits(maximumBytes: bytes.count))
        let item = try #require(group.components.first)
        #expect(item.rawFields["custom_id"] == .string(id))
        #expect(item.customID == .value(id))
        #expect(throws: JSONValueError.maximumBytesExceeded) {
            try OverflowMenuGroup(data: bytes, limits: JSONLimits(maximumBytes: bytes.count - 1))
        }
        for invalid in [JSONValue.null, .bool(false)] {
            let child = try MessageComponent(jsonValue: .object([
                "type": .number(JSONNumber(rawValue: "26")), "custom_id": invalid]))
            #expect(child.rawFields["custom_id"] == invalid)
            #expect(child.customID == .absent)
        }
    }

    /// Known components also use the real input budget and continue to reject malformed IDs.
    /// - Throws: Unexpected parse, projection, or valid message validation errors.
    @Test func classicComponentIDKeepsOriginalByteLimit() throws {
        let id = String(repeating: "/", count: 100)
        let bytes = Data(#"{"type":1,"components":[{"type":2,"style":1,"label":"Open","custom_id":"\#(id)"}]}"#.utf8)
        let row = try MessageComponent(data: bytes, limits: JSONLimits(maximumBytes: bytes.count))
        try MessageComponent.validateMessage([row], componentsV2: false)
        #expect(throws: DiscordError.transport(.invalidResponse)) {
            try parse(#"{"type":2,"style":1,"label":"Open","custom_id":null}"#)
        }
    }

    /// A valid Collapsible still validates when escaping its item text would exceed the input budget.
    /// - Parameter field: The item label, description, or nested Text Display content to project.
    /// - Throws: Unexpected projection, validation, or missing-child failures at the inclusive limit.
    @Test(arguments: ["label", "description", "content"])
    func collapsibleTextKeepsOriginalByteLimit(field: String) throws {
        let text = String(repeating: "/", count: 100)
        let item = switch field {
        case "label": #"{"label":"\#(text)","components":[{"type":14}]}"#
        case "description": #"{"label":"L","description":"\#(text)","components":[{"type":14}]}"#
        default: #"{"label":"L","components":[{"type":10,"content":"\#(text)"}]}"#
        }
        let bytes = Data(#"{"type":24,"items":[\#(item)]}"#.utf8)
        let component = try MessageComponent(data: bytes, limits: JSONLimits(maximumBytes: bytes.count))
        try MessageComponent.validateMessage([component], componentsV2: true)
        let first: CollapsibleItem? = if case .value(let items) = component.collapsibleItems { items.first } else { nil }
        let projected = try #require(first)
        switch field {
        case "label": #expect(projected.label == text)
        case "description": #expect(projected.itemDescription == .value(text))
        default: #expect(projected.components.first?.content == .value(text))
        }
        #expect(throws: JSONValueError.maximumBytesExceeded) {
            try MessageComponent(data: bytes, limits: JSONLimits(maximumBytes: bytes.count - 1))
        }
    }

    /// The optional Overflow Menu header retains decoded text at the inclusive input byte limit.
    /// - Throws: Unexpected projection failure at that limit.
    @Test func overflowGroupHeaderKeepsOriginalByteLimit() throws {
        let header = String(repeating: "/", count: 80)
        let bytes = Data(#"{"label":"\#(header)","components":[{"type":26,"label":"A","custom_id":"a"}]}"#.utf8)
        let group = try OverflowMenuGroup(data: bytes, limits: JSONLimits(maximumBytes: bytes.count))
        #expect(group.label == .value(header))
    }

    /// Menu Action Items expose bounded decoded strings instead of silently omitting them.
    /// - Parameter field: Wire name of the projected item label, description, or link URL.
    /// - Throws: Unexpected parse or projection failure at the inclusive input limit.
    @Test(arguments: ["label", "description", "url"])
    func menuItemTextKeepsOriginalByteLimit(field: String) throws {
        let text: String
        let json: String
        switch field {
        case "label":
            text = String(repeating: "/", count: 80)
            json = #"{"type":26,"label":"\#(text)","custom_id":"a"}"#
        case "description":
            text = String(repeating: "/", count: 100)
            json = #"{"type":26,"label":"A","description":"\#(text)","custom_id":"a"}"#
        default:
            text = "https://example.test/" + String(repeating: "/", count: 200)
            json = #"{"type":26,"label":"A","style":3,"url":"\#(text)"}"#
        }
        let bytes = Data(json.utf8)
        let item = try MessageComponent(data: bytes, limits: JSONLimits(maximumBytes: bytes.count))
        #expect(item.rawFields[field] == .string(text))
        let projected = switch field {
        case "label": item.label
        case "description": item.componentDescription
        default: item.url
        }
        #expect(projected == .value(text))
    }

    /// Item counts and label/description lengths are inclusive; nesting, nulls and unknown keys fail.
    /// - Throws: Unexpected fixture failures fail the test.
    @Test func collapsibleBoundaries() throws {
        let item = #"{"label":"L","components":[{"type":10,"content":"A"}]}"#
        for count in [1, 10] { try MessageComponent.validateMessage([collapsible(Array(repeating: item, count: count))], componentsV2: true) }
        for count in [0, 11] {
            #expect(throws: DiscordError.validation(.invalidValue)) {
                try MessageComponent.validateMessage([collapsible(Array(repeating: item, count: count))], componentsV2: true)
            }
        }
        let longest = String(repeating: "😀", count: 100)
        try MessageComponent.validateMessage([collapsible([#"{"label":"\#(longest)","description":"\#(longest)","components":[{"type":14}]}"#])],
                                             componentsV2: true)
        for invalid in [#"{"label":"\#(longest)x","components":[{"type":14}]}"#, #"{"label":"","components":[{"type":14}]}"#,
                        #"{"label":"L","description":"","components":[{"type":14}]}"#,
                        #"{"label":"L","description":"\#(longest)x","components":[{"type":14}]}"#,
                        #"{"label":"L","description":null,"components":[{"type":14}]}"#, #"{"label":null,"components":[{"type":14}]}"#,
                        #"{"components":[{"type":14}]}"#, #"{"label":"L","components":[]}"#, #"{"label":"L"}"#,
                        #"{"label":"L","expanded":null,"components":[{"type":14}]}"#, #"{"label":"L","expanded":1,"components":[{"type":14}]}"#,
                        #"{"label":"L","components":[{"type":14}],"future":true}"#, #"{"label":"L","components":{"type":14}}"#, "[]"] {
            #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([collapsible([invalid])], componentsV2: true) }
        }
    }

    /// Placement follows the documented parents and children; malformed child projections fail as validation errors.
    /// - Parameter json: A V2 tree that places a Collapsible or one of its children where the reference forbids it.
    /// - Throws: Unexpected projection failures fail the test; validation must reject every fixture.
    @Test(arguments: [
        #"{"type":24,"items":[{"label":"L","components":[{"type":24,"items":[{"label":"M","components":[{"type":14}]}]}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":17,"components":[{"type":14}]}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":2,"style":1,"custom_id":"a"}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":11,"media":{"url":"u"}}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":10}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":10,"content":1}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":"10","content":"A"}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":25,"groups":[{"components":[{"type":26,"label":"A","custom_id":"a"}]}]}]}]}"#,
        #"{"type":24,"items":[{"label":"L","components":[{"type":14}]}],"future":true}"#,
        #"{"type":24,"items":null}"#, #"{"type":24}"#, #"{"type":24,"id":-1,"items":[{"label":"L","components":[{"type":14}]}]}"#,
        #"{"type":24,"id":4294967296,"items":[{"label":"L","components":[{"type":14}]}]}"#,
        #"{"type":1,"components":[{"type":24,"items":[{"label":"L","components":[{"type":14}]}]}]}"#,
        #"{"type":9,"components":[{"type":10,"content":"A"}],"accessory":{"type":24,"items":[{"label":"L","components":[{"type":14}]}]}}"#,
    ])
    func invalidCollapsiblePlacement(json: String) throws {
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([parse(json)], componentsV2: true) }
    }

    /// The Collapsible and its children count toward forty components, its items do not, and Text Displays inside it
    /// share the message's 4,000-scalar budget.
    /// - Throws: Unexpected fixture failures fail the test.
    @Test func collapsibleSharesMessageLimits() throws {
        let text = #"{"type":10,"content":"A"}"#
        let fits = try collapsible([#"{"label":"L","components":[\#(Array(repeating: text, count: 20).joined(separator: ","))]}"#,
                                    #"{"label":"M","components":[\#(Array(repeating: text, count: 19).joined(separator: ","))]}"#])
        try MessageComponent.validateMessage([fits], componentsV2: true)
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([fits, parse(text)], componentsV2: true) }
        let long = String(repeating: "a", count: 2_000)
        let budget = try collapsible([#"{"label":"L","components":[{"type":10,"content":"\#(long)"}]}"#])
        try MessageComponent.validateMessage([budget, parse(#"{"type":10,"content":"\#(long)"}"#)], componentsV2: true)
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([budget, parse(#"{"type":10,"content":"\#(long)b"}"#)], componentsV2: true)
        }
        let duplicateID = try collapsible([#"{"label":"L","components":[{"type":10,"id":3,"content":"A"}]}"#], id: 3)
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([duplicateID], componentsV2: true) }
        let duplicateCustomID = try collapsible([#"{"label":"L","components":[{"type":1,"components":[{"type":2,"style":1,"custom_id":"same"}]}]}"#,
                                                 #"{"label":"M","components":[{"type":1,"components":[{"type":2,"style":1,"custom_id":"same"}]}]}"#])
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([duplicateCustomID], componentsV2: true) }
    }

    /// Overflow Menus share five Action Row slots with Buttons, serve as Section accessories, and count with their items.
    /// - Throws: Unexpected fixture failures fail the test.
    @Test func overflowMenuPlacementAndCounts() throws {
        let menu = #"{"type":25,"id":9,"groups":[{"label":"Edit","components":[{"type":26,"custom_id":"rename","label":"Rename"}]},{"components":[{"type":26,"style":2,"custom_id":"delete","label":"Delete","description":"Cannot be undone","emoji":{"name":"🗑️"},"disabled":false},{"type":26,"style":3,"label":"Docs","url":"https://example.test/docs","emoji":{"id":"1","name":"docs","animated":false}}]}]}"#
        let buttons = (0..<4).map { #"{"type":2,"style":1,"custom_id":"b\#($0)"}"# }
        try MessageComponent.validateMessage([row(buttons + [menu])], componentsV2: true)
        try MessageComponent.validateMessage([row([menu])], componentsV2: true)
        try MessageComponent.validateMessage([parse(#"{"type":9,"components":[{"type":10,"content":"A"}],"accessory":\#(menu)}"#)], componentsV2: true)
        try MessageComponent.validateMessage([parse(#"{"type":17,"components":[{"type":1,"components":[\#(menu)]}]}"#)], componentsV2: true)
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([row(buttons + [#"{"type":2,"style":1,"custom_id":"b4"}"#, menu])], componentsV2: true) }
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([row([menu])], componentsV2: false) }
        let select = #"{"type":3,"custom_id":"s","options":[{"label":"L","value":"V"}]}"#
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([row([select, menu])], componentsV2: true) }
        // Row, menu and three items use five slots, leaving thirty-five Text Displays.
        let text = try parse(#"{"type":10,"content":"A"}"#)
        try MessageComponent.validateMessage([row([menu])] + Array(repeating: text, count: 35), componentsV2: true)
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([row([menu])] + Array(repeating: text, count: 36), componentsV2: true) }
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([row([menu, #"{"type":2,"style":1,"custom_id":"rename"}"#])], componentsV2: true)
        }
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([row([menu]), parse(#"{"type":10,"id":9,"content":"A"}"#)], componentsV2: true)
        }
    }

    /// Group and item counts are inclusive at eight, and group labels at eighty scalars.
    /// - Throws: Unexpected fixture failures fail the test.
    @Test func overflowMenuBoundaries() throws {
        let item = { (index: Int) in #"{"type":26,"custom_id":"i\#(index)","label":"Item"}"# }
        let oneGroup = { (count: Int) in #"[{"components":[\#((0..<count).map(item).joined(separator: ","))]}]"# }
        let groupEach = { (count: Int) in "[" + (0..<count).map { #"{"components":[\#(item($0))]}"# }.joined(separator: ",") + "]" }
        let split = #"[{"components":[\#((0..<5).map(item).joined(separator: ","))]},{"components":[\#((5..<9).map(item).joined(separator: ","))]}]"#
        for groups in [oneGroup(1), oneGroup(8), groupEach(8)] { try MessageComponent.validateMessage([overflow(groups)], componentsV2: true) }
        for groups in ["[]", oneGroup(0), oneGroup(9), groupEach(9), split, "null", "{}"] {
            #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([overflow(groups)], componentsV2: true) }
        }
        let label = String(repeating: "😀", count: 80)
        try MessageComponent.validateMessage([overflow(#"[{"label":"\#(label)","components":[\#(item(0))]}]"#)], componentsV2: true)
        for group in [#"{"label":"\#(label)x","components":[\#(item(0))]}"#, #"{"label":"","components":[\#(item(0))]}"#,
                      #"{"label":null,"components":[\#(item(0))]}"#, #"{"label":"L","components":[\#(item(0))],"future":1}"#,
                      #"{"components":[{"type":2,"style":1,"custom_id":"b"}]}"#,
                      #"{"components":[{"type":25,"groups":[{"components":[\#(item(1))]}]}]}"#] {
            #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([overflow("[\(group)]")], componentsV2: true) }
        }
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([row([#"{"type":25,"groups":[{"components":[\#(item(0))]}],"label":"Menu"}"#])], componentsV2: true)
        }
    }

    /// Overflow Menus and Menu Action Items fail outside their documented parents.
    /// - Parameter json: A V2 root that misplaces either component.
    /// - Throws: Unexpected projection failures fail the test; validation must reject every fixture.
    @Test(arguments: [
        #"{"type":25,"groups":[{"components":[{"type":26,"custom_id":"a","label":"A"}]}]}"#,
        #"{"type":17,"components":[{"type":25,"groups":[{"components":[{"type":26,"custom_id":"a","label":"A"}]}]}]}"#,
        #"{"type":26,"custom_id":"a","label":"A"}"#,
        #"{"type":1,"components":[{"type":26,"custom_id":"a","label":"A"}]}"#,
        #"{"type":9,"components":[{"type":10,"content":"A"}],"accessory":{"type":26,"custom_id":"a","label":"A"}}"#,
        #"{"type":9,"components":[{"type":25,"groups":[{"components":[{"type":26,"custom_id":"a","label":"A"}]}]}],"accessory":{"type":2,"style":1,"custom_id":"b"}}"#,
    ])
    func invalidOverflowPlacement(json: String) throws {
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([parse(json)], componentsV2: true) }
    }

    /// Link items require a URL and no custom ID; default and danger items require the reverse.
    /// - Parameter item: A Menu Action Item whose style, fields, lengths or types break the reference.
    /// - Throws: Unexpected projection failures fail the test; validation must reject every fixture.
    @Test(arguments: [
        #"{"type":26,"label":"A"}"#, #"{"type":26,"style":2,"label":"A"}"#,
        #"{"type":26,"custom_id":"a","label":"A","url":"https://example.test"}"#,
        #"{"type":26,"style":3,"label":"A"}"#, #"{"type":26,"style":3,"label":"A","url":"https://example.test","custom_id":"a"}"#,
        #"{"type":26,"style":3,"label":"A","url":""}"#, #"{"type":26,"style":0,"custom_id":"a","label":"A"}"#,
        #"{"type":26,"style":4,"custom_id":"a","label":"A"}"#, #"{"type":26,"style":null,"custom_id":"a","label":"A"}"#,
        #"{"type":26,"style":1.0,"custom_id":"a","label":"A"}"#, #"{"type":26,"custom_id":"a"}"#,
        #"{"type":26,"custom_id":"a","label":""}"#, #"{"type":26,"custom_id":"","label":"A"}"#,
        #"{"type":26,"custom_id":"a","label":"A","description":""}"#, #"{"type":26,"custom_id":"a","label":"A","description":null}"#,
        #"{"type":26,"custom_id":"a","label":"A","emoji":{}}"#, #"{"type":26,"custom_id":"a","label":"A","emoji":{"name":"x","future":1}}"#,
        #"{"type":26,"custom_id":"a","label":"A","emoji":{"id":"x"}}"#, #"{"type":26,"custom_id":"a","label":"A","disabled":"no"}"#,
        #"{"type":26,"custom_id":"a","label":"A","sku_id":"1"}"#, #"{"type":26,"custom_id":"a","label":"A","id":null}"#,
    ])
    func invalidMenuActionItems(item: String) throws {
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([overflow(#"[{"components":[\#(item)]}]"#)], componentsV2: true)
        }
    }

    /// Menu Action Item strings are inclusive at their documented maxima.
    /// - Throws: Unexpected fixture failures fail the test.
    @Test func menuActionItemLengths() throws {
        let label = String(repeating: "😀", count: 80), description = String(repeating: "d", count: 100)
        let customID = String(repeating: "c", count: 100), url = "https://example.test/" + String(repeating: "u", count: 491)
        try MessageComponent.validateMessage([overflow(#"[{"components":[{"type":26,"custom_id":"\#(customID)","label":"\#(label)","description":"\#(description)"},{"type":26,"style":3,"label":"L","url":"\#(url)"}]}]"#)], componentsV2: true)
        for item in [#"{"type":26,"custom_id":"\#(customID)c","label":"L"}"#, #"{"type":26,"custom_id":"a","label":"\#(label)x"}"#,
                     #"{"type":26,"custom_id":"a","label":"L","description":"\#(description)d"}"#, #"{"type":26,"style":3,"label":"L","url":"\#(url)u"}"#] {
            #expect(throws: DiscordError.validation(.invalidValue)) {
                try MessageComponent.validateMessage([overflow(#"[{"components":[\#(item)]}]"#)], componentsV2: true)
            }
        }
    }

    /// Thumbnail sizes 0 through 4 are accepted; larger values fail validation and negative or null values fail parsing.
    /// - Throws: Unexpected fixture failures fail the test.
    @Test func thumbnailSizes() throws {
        for size in 0...4 { try MessageComponent.validateMessage([section(thumbnailSize: String(size))], componentsV2: true) }
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([section(thumbnailSize: "5")], componentsV2: true) }
        for size in ["-1", "null", "1.5", "\"1\""] {
            #expect(throws: DiscordError.transport(.invalidResponse)) { try section(thumbnailSize: size) }
        }
        let thumbnail = try parse(#"{"type":11,"media":{"url":"u"},"size":3}"#)
        #expect(thumbnail.size == .value(3) && thumbnail.thumbnailSize == .value(.medium))
        #expect(try parse(#"{"type":11,"media":{"url":"u"}}"#).thumbnailSize == .absent)
        #expect(try parse(#"{"type":11,"media":{"url":"u"},"size":5}"#).thumbnailSize == .absent)
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([parse(#"{"type":13,"file":{"url":"attachment://f"},"size":2}"#)], componentsV2: true)
        }
        let embedThumbnail = try section(thumbnailSize: "2")
        _ = try ComponentEmbed(components: [embedThumbnail])
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try ComponentEmbed(components: [collapsible([#"{"label":"L","components":[{"type":10,"content":"A"}]}"#])])
        }
    }

    /// Color Pickers are valid only as Label children, with a unique custom ID, optional required and an RGB default.
    /// - Throws: Unexpected fixture failures fail the test.
    @Test func colorPickerModalChildren() throws {
        for picker in [#"{"type":28,"custom_id":"color"}"#, #"{"type":28,"id":2,"custom_id":"color","required":false,"default":0}"#,
                       #"{"type":28,"custom_id":"\#(String(repeating: "c", count: 100))","required":true,"default":16777215}"#] {
            let modal = try InteractionModal(customID: "m", title: "Colors", components: [label(picker)])
            #expect(modal.jsonValue() == .object(["custom_id": .string("m"), "title": .string("Colors"),
                                                  "components": .array([try label(picker).jsonValue()])]))
        }
        let second = try label(#"{"type":28,"custom_id":"accent"}"#)
        _ = try InteractionModal(customID: "m", title: "Colors", components: [label(#"{"type":28,"custom_id":"color"}"#), second])
        for picker in [#"{"type":28}"#, #"{"type":28,"custom_id":""}"#, #"{"type":28,"custom_id":"\#(String(repeating: "c", count: 101))"}"#,
                       #"{"type":28,"custom_id":null}"#, #"{"type":28,"custom_id":"c","default":16777216}"#, #"{"type":28,"custom_id":"c","default":-1}"#,
                       #"{"type":28,"custom_id":"c","default":1.5}"#, #"{"type":28,"custom_id":"c","default":1e2}"#,
                       #"{"type":28,"custom_id":"c","default":null}"#, ##"{"type":28,"custom_id":"c","default":"#FFFFFF"}"##,
                       #"{"type":28,"custom_id":"c","required":null}"#, #"{"type":28,"custom_id":"c","required":"false"}"#,
                       #"{"type":28,"custom_id":"c","value":1}"#, #"{"type":28,"custom_id":"c","label":"Color"}"#,
                       #"{"type":28,"custom_id":"c","id":4294967296}"#] {
            #expect(throws: DiscordError.validation(.invalidValue)) { try InteractionModal(customID: "m", title: "Colors", components: [label(picker)]) }
        }
        let duplicateCustomID = try label(#"{"type":4,"custom_id":"color","style":1}"#)
        let duplicateID = try MessageComponent(data: Data(#"{"type":18,"id":5,"label":"Name","component":{"type":4,"custom_id":"name","style":1}}"#.utf8))
        for other in [duplicateCustomID, duplicateID] {
            #expect(throws: DiscordError.validation(.invalidValue)) {
                try InteractionModal(customID: "m", title: "Colors", components: [label(#"{"type":28,"id":5,"custom_id":"color"}"#), other])
            }
        }
        for root in [#"{"type":28,"custom_id":"c"}"#, #"{"type":1,"components":[{"type":28,"custom_id":"c"}]}"#] {
            #expect(throws: DiscordError.validation(.invalidValue)) {
                try InteractionModal(customID: "m", title: "Colors", components: [MessageComponent(data: Data(root.utf8))])
            }
        }
        #expect(throws: DiscordError.validation(.invalidValue)) { try MessageComponent.validateMessage([row([#"{"type":28,"custom_id":"c"}"#])], componentsV2: true) }
    }

    /// Typed fields project from received messages, clicks and submissions without changing raw or legacy fields.
    /// - Throws: Unexpected projection failures fail the test.
    @Test func incomingProjectionsRetainRawFields() throws {
        let tree = try parse(#"{"type":24,"id":1,"items":[{"label":"L","description":"D","expanded":true,"future":1e2,"components":[{"type":1,"id":2,"components":[{"type":25,"id":3,"groups":[{"label":"G","components":[{"type":26,"id":4,"custom_id":"a","label":"A","style":2}]}]}]}]}]}"#)
        #expect(tree.kind == .collapsible && tree.type.knownValue == nil)
        #expect(tree.id == .value(1) && tree.components == .absent && tree.items == .absent)
        guard case .value(let items) = tree.collapsibleItems, let item = items.first,
              let row = item.components.first, case .value(let controls) = row.components, let menu = controls.first,
              case .value(let groups) = menu.groups, let group = groups.first, let action = group.components.first
        else { Issue.record("Expected typed item, menu group and action projections"); return }
        #expect(item.label == "L" && item.itemDescription == .value("D") && item.expanded == .value(true))
        #expect(item.rawFields["future"] == .number(try JSONNumber(rawValue: "1e2")))
        #expect(menu.kind == .overflowMenu && group.label == .value("G"))
        #expect(action.kind == .menuActionItem && action.customID == .value("a") && action.menuActionStyle == .value(.danger))
        #expect(try CollapsibleItem(data: JSONValue.object(item.rawFields).serialized()) == item)
        #expect(try OverflowMenuGroup(data: JSONValue.object(group.rawFields).serialized()) == group)
        #expect(try JSONValue.parse(tree.jsonValue().serialized()) == tree.jsonValue())
        let partialRow = try parse(#"{"type":1,"components":[{"type":2,"style":1,"custom_id":"b"},{"type":25,"id":3,"groups":[]}]}"#)
        guard case .value(let children) = partialRow.components else { Issue.record("Row children were not projected"); return }
        #expect(children[1].type.rawValue == 25 && children[1].rawFields["groups"] == .array([]))
        let click = try InteractionComponentData(data: Data(#"{"custom_id":"edit","component_type":26,"id":3}"#.utf8))
        #expect(click.kind == .menuActionItem && click.componentType.knownValue == nil)
        #expect(click.customID == "edit" && click.id == .value(3) && click.values == .absent)
        let submission = try InteractionModalData(data: Data(#"{"custom_id":"m","components":[{"type":18,"id":1,"component":{"type":28,"id":2,"custom_id":"color","value":16711680}},{"type":18,"id":3,"component":{"type":28,"id":4,"custom_id":"accent","value":null}}]}"#.utf8))
        let pickers = submission.components.compactMap { component -> MessageComponent? in
            guard case .value(let child) = component.component else { return nil }
            return child
        }
        #expect(pickers.map(\.kind) == [.colorPicker, .colorPicker])
        #expect(pickers.map(\.colorValue) == [.value(16711680), .null])
        #expect(pickers.map { $0.rawFields["value"] } == [.some(.number(try JSONNumber(rawValue: "16711680"))), .some(.null)])
        #expect(pickers.map(\.customID) == [.value("color"), .value("accent")])
        #expect(pickers.allSatisfy { $0.value == .absent && $0.isDefault == .absent })
    }

    /// Earlier opaque or future fields still round-trip; malformed data is not admitted for sending.
    /// - Throws: An unexpected projection or round-trip failure fails the test.
    @Test func malformedExtendedFieldsRetainExactRawData() throws {
        let source = #"{"type":25,"id":null,"groups":[{"components":[{"type":26,"custom_id":"i","label":"L","emoji":null}]}]}"#
        let model = try parse(source)
        #expect(model.kind == .overflowMenu && model.id == .absent)
        #expect(try model.jsonValue() == JSONValue.parse(Data(source.utf8)))
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try MessageComponent.validateMessage([row([source])], componentsV2: true)
        }
        let future = try parse(#"{"type":91,"items":false,"default":"later","groups":{},"value":-1}"#)
        #expect(future.kind == ComponentKind(rawValue: 91) && future.type.knownValue == nil)
        #expect(future.items == .absent && future.groups == .absent && future.colorValue == .absent)
        #expect(future.rawFields["default"] == .string("later"))
    }

    /// Typed Color Picker authoring emits the exact Label shape and retains request-side validation.
    /// - Throws: Unexpected authoring or projection failures fail the test.
    @Test func typedColorPickerLabel() throws {
        let formatted = try InteractionModal.colorPickerLabel("Accent", customID: "accent", description: "Choose one",
                                                               required: false, defaultColor: 0xFFFFFF)
        guard case .value(let child) = formatted.component else { Issue.record("Expected Color Picker child"); return }
        #expect(formatted.type.knownValue == .label && formatted.componentDescription == .value("Choose one"))
        #expect(child.kind == .colorPicker && child.required == .value(false) && child.defaultColor == .value(0xFFFFFF))
        #expect(child.colorValue == .absent && child.isDefault == .absent)
        let payload = try InteractionModal(customID: "form", title: "Theme", components: [formatted])
        #expect(payload.jsonValue() == .object(["custom_id": .string("form"), "title": .string("Theme"),
            "components": .array([try formatted.jsonValue()])]))
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try InteractionModal.colorPickerLabel("Accent", customID: "accent", defaultColor: 0x1000000)
        }
        #expect(throws: DiscordError.validation(.invalidValue)) {
            try InteractionModal.colorPickerLabel("", customID: "accent")
        }
    }

    /// Parses one local fixture through the public bounded component entry point.
    /// - Parameter json: Complete deterministic component JSON text.
    /// - Returns: The projected component with its exact raw fields.
    /// - Throws: Parser or projection errors.
    private func parse(_ json: String) throws -> MessageComponent { try MessageComponent(data: Data(json.utf8)) }

    /// Builds a Collapsible from item objects.
    /// - Parameters:
    ///   - items: Item JSON objects, or other values for negative cases.
    ///   - id: Optional Collapsible component ID.
    /// - Returns: The projected Collapsible.
    /// - Throws: Fixture syntax errors.
    private func collapsible(_ items: [String], id: Int? = nil) throws -> MessageComponent {
        try parse(#"{"type":24,\#(id.map { "\"id\":\($0)," } ?? "")"items":[\#(items.joined(separator: ","))]}"#)
    }

    /// Builds an Action Row containing a single Overflow Menu with the supplied groups.
    /// - Parameter groups: The `groups` member's JSON value.
    /// - Returns: The projected Action Row.
    /// - Throws: Fixture syntax errors.
    private func overflow(_ groups: String) throws -> MessageComponent { try row([#"{"type":25,"groups":\#(groups)}"#]) }

    /// Places child definitions inside an Action Row.
    /// - Parameter children: Child component objects in order.
    /// - Returns: The projected Action Row.
    /// - Throws: Fixture syntax or projection errors.
    private func row(_ children: [String]) throws -> MessageComponent {
        try parse("{\"type\":1,\"components\":[\(children.joined(separator: ","))]}")
    }

    /// Builds a Section whose Thumbnail accessory carries a size lexeme.
    /// - Parameter thumbnailSize: The `size` member's raw JSON value.
    /// - Returns: The projected Section.
    /// - Throws: Projection errors for sizes that are not unsigned integers.
    private func section(thumbnailSize: String) throws -> MessageComponent {
        try parse(#"{"type":9,"components":[{"type":10,"content":"A"}],"accessory":{"type":11,"media":{"url":"https://example.test/t.png"},"size":\#(thumbnailSize)}}"#)
    }

    /// Wraps a child in a modal Label.
    /// - Parameter child: The Label's child component object.
    /// - Returns: The projected Label.
    /// - Throws: Fixture syntax or projection errors.
    private func label(_ child: String) throws -> MessageComponent {
        try parse(#"{"type":18,"label":"Color","component":\#(child)}"#)
    }
}
