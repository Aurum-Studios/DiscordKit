// File: Tests/DiscordModelsTests/EmbeddedApplicationTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordModels
import Foundation
import Testing

/// Checks the same partial application across REST, search, attachments, Gateway and integrations.
@Suite struct EmbeddedApplicationTests {
    /// A nullable application discriminator is legal even without the optional Conjure ID.
    /// - Throws: If a valid message, referenced message or search result fails to decode.
    @Test func nullableMessageApplication() throws {
        let bytes = try message(application: ["type": .null])
        let decoded = try Message(data: bytes)
        try checkNullType(decoded.application)
        let expected = try MessageApplication(data: Data(#"{"type":null}"#.utf8))
        #expect(decoded.applicationDetails == .value(expected))
        #expect(expected.type == .null)
        #expect(expected.conjureProjectID == .absent)
        let source = try JSONValue.parse(bytes)
        let page = try MessageSearchResults(data: JSONValue.object([
            "total_results": try JSONValue.parse("1"), "doing_deep_historical_index": .bool(false),
            "messages": .array([.array([source])])
        ]).serialized())
        let hit = try #require(page.messages.first?.first)
        #expect(hit == decoded)
        try checkNullType(hit.application)
        let reply = try GatewayMessageUpdate(data: JSONValue.object([
            "id": .string("7"), "channel_id": .string("9"), "referenced_message": source
        ]).serialized())
        #expect(reply.referencedMessage == .value(decoded))
    }

    /// Gateway create and partial update projections must agree with the REST application view.
    /// - Throws: For unexpected payload or projection errors.
    @Test func nullableGatewayApplication() throws {
        let create = try GatewayMessageCreate(data: message(application: ["type": .null]))
        try checkNullType(create.message.application)
        let update = try GatewayMessageUpdate(data: Data(#"{"id":"7","channel_id":"9","application":{"type":null}}"#.utf8))
        try checkNullType(update.application)
        #expect(update.applicationDetails == create.message.applicationDetails)
        let absent = try GatewayMessageUpdate(data: Data(#"{"id":"7","channel_id":"9"}"#.utf8))
        #expect(absent.application == .absent)
        #expect(absent.applicationDetails == .absent)
    }

    /// An attachment permits null on the outer application as well as on its nested type.
    /// - Throws: For unexpected bounded fixture or attachment parsing errors.
    @Test func nullableAttachmentApplication() throws {
        var fields = try MessageFixture.named("MessageAttachment").fields()
        fields["application"] = .object(["type": .null])
        let value = try MessageAttachment(data: JSONValue.object(fields).serialized())
        try checkNullType(value.application)
        fields["application"] = .null
        let empty = try MessageAttachment(data: JSONValue.object(fields).serialized())
        #expect(empty.application == .null)
        #expect(empty.applicationDetails == .null)
        fields.removeValue(forKey: "application")
        let absent = try MessageAttachment(data: JSONValue.object(fields).serialized())
        #expect(absent.application == .absent)
        #expect(absent.applicationDetails == .absent)
    }

    /// The exception belongs to the application type, not other resources or the message's outer key.
    /// - Throws: For unexpected fixture construction or successful-control failures.
    @Test func applicationNullabilityIsScoped() throws {
        let unrelated = Data(#"{"type":null}"#.utf8)
        #expect(throws: DiscordError.transport(.invalidResponse)) { try MessageRelatedResource(data: unrelated) }
        let badThread = Data(#"{"id":"7","channel_id":"9","thread":{"type":null}}"#.utf8)
        #expect(throws: DiscordError.transport(.invalidResponse)) { try GatewayMessageUpdate(data: badThread) }
        for input in ["null", "[]", #"{"type":"4"}"#, #"{"type":1.5}"#] {
            let bytes = Data(#"{"id":"7","channel_id":"9","application":\#(input)}"#.utf8)
            #expect(throws: DiscordError.transport(.invalidResponse)) { try GatewayMessageUpdate(data: bytes) }
        }
        let partial = try Message(data: message(application: [:]))
        guard case .value(let resource) = partial.application else {
            Issue.record("Expected partial application")
            return
        }
        #expect(resource.type == .absent)
        var outerNull = partial.rawFields
        outerNull["application"] = .null
        let invalidMessage = try JSONValue.object(outerNull).serialized()
        #expect(throws: DiscordError.transport(.invalidResponse)) { try Message(data: invalidMessage) }
        let generic = try MessageRelatedResource(data: Data(#"{"conjure_project_id":true}"#.utf8))
        #expect(generic.rawFields["conjure_project_id"] == .bool(true))
    }

    /// A current Conjure ID and an obsolete raw key vary independently without losing precision.
    /// - Parameters:
    ///   - conjure: Whether Discord included the optional typed project key.
    ///   - historical: Whether the historical response also carries a retired field.
    /// - Throws: For any unexpected model or fixture decoding error.
    @Test(arguments: [false, true], [false, true])
    func independentProjects(conjure: Bool, historical: Bool) throws {
        var fields: [String: JSONValue] = [
            "id": .string("7"), "name": .string("private application"), "type": .null,
            "icon": .null, "description": .string(""), "flags": try .parse("0"), "flags_new": .string("0"),
            "future": try .parse("1.23000000000001e1000")
        ]
        if conjure { fields["conjure_project_id"] = .string("18446744073709551615") }
        if historical { fields["vibegrations_project_id"] = .string("9007199254740993") }
        let project: Field<ApplicationProjectID> = conjure ? .value(.init(rawValue: UInt64.max)) : .absent
        let data = try JSONValue.object(fields).serialized()
        let view = try MessageApplication(data: data, limits: .init(maximumBytes: data.count))
        #expect(view.id == .value("7"))
        #expect(view.name == .value("private application"))
        #expect(view.type == .null)
        #expect(view.conjureProjectID == project)
        #expect(view.rawFields == fields)
        #expect(try view.jsonValue().serialized() == data)
        #expect(!String(reflecting: view).contains("private application"))
        #expect(Mirror(reflecting: view).children.count == 1)

        let bytes = try message(application: fields)
        let decoded = try Message(data: bytes)
        guard case .value(let original) = decoded.application else {
            Issue.record("Expected original application projection")
            return
        }
        #expect(original.rawFields == view.rawFields)
        #expect(decoded.applicationDetails == .value(view))
        let integration = try GuildIntegrationApplication(data: data)
        #expect(integration.type == .null)
        #expect(integration.conjureProjectID == project)
        #expect(integration.rawFields == fields)
        var attachment = try MessageFixture.named("MessageAttachment").fields()
        attachment["application"] = .object(fields)
        #expect(try MessageAttachment(data: JSONValue.object(attachment).serialized()).applicationDetails == .value(view))
    }

    /// The shared snowflake decoder accepts a padded Conjure ID without rewriting either raw application.
    /// - Throws: On an unexpected decoding failure for an otherwise valid application object.
    @Test func paddedProjectIDsKeepWireSpelling() throws {
        let data = Data(#"""
        {"id":"1","name":"app","icon":null,"description":"","type":null,
         "conjure_project_id":"007","vibegrations_project_id":"009"}
        """#.utf8)
        let message = try MessageApplication(data: data)
        let integration = try GuildIntegrationApplication(data: data)
        #expect(message.conjureProjectID == .value(.init(rawValue: 7)))
        #expect(integration.conjureProjectID == message.conjureProjectID)
        let original = try JSONValue.parse(data)
        #expect(message.jsonValue() == original)
        #expect(integration.jsonValue() == original)
    }

    /// A retired field is unknown data on partial applications, even when its value is not a snowflake.
    /// - Parameter extra: An old key's explicit null or arbitrary future payload, independent of Conjure.
    /// - Throws: On unexpected fixture construction or bounded serialization errors.
    @Test(arguments: [JSONValue.null, .object(["future": .bool(true)])])
    func retiredKeyIsRawOnly(extra: JSONValue) throws {
        let key = "vibegrations_project_id"
        let fields: [String: JSONValue] = [
            "id": .string("3"), "name": .string("app"), "icon": .null, "description": .string(""),
            "type": .null, "conjure_project_id": .string("42"), key: extra
        ]
        let data = try JSONValue.object(fields).serialized()
        let messageBytes = try message(application: fields)
        let updateBytes = try JSONValue.object([
            "id": .string("7"), "channel_id": .string("9"), "application": .object(fields)
        ]).serialized()
        var attachment = try MessageFixture.named("MessageAttachment").fields()
        attachment["application"] = .object(fields)
        let attachmentBytes = try JSONValue.object(attachment).serialized()
        let expected: Field<ApplicationProjectID> = .value(.init(rawValue: 42))
        let integration = try? GuildIntegrationApplication(data: data)
        #expect(integration?.rawFields == fields)
        #expect(integration?.conjureProjectID == expected)
        for application in [try? Message(data: messageBytes).applicationDetails,
                            try? GatewayMessageUpdate(data: updateBytes).applicationDetails,
                            try? MessageAttachment(data: attachmentBytes).applicationDetails] {
            guard case .value(let view)? = application else {
                Issue.record("A raw field prevented an embedded application from decoding")
                continue
            }
            #expect(view.rawFields == fields)
            #expect(view.conjureProjectID == expected)
        }
    }

    /// Full applications still provide the previously shipped accessor when an old response includes it.
    /// - Throws: On unexpected failure to project a current or historical application response.
    @Test func fullApplicationRetainsLegacyAccessor() throws {
        let data = Data(#"""
        {"id":"1","name":"app","icon":null,"description":"","type":null,
        "bot_public":true,"bot_require_code_grant":false,"verify_key":"test","team":null,
        "conjure_project_id":"7"}
        """#.utf8)
        let current = try Application(data: data)
        let original: Field<ApplicationProjectID> = current.vibegrationsProjectID
        #expect(original == .absent)
        var old = current.rawFields
        old["vibegrations_project_id"] = .string("9007199254740993")
        let historical = try Application(data: JSONValue.object(old).serialized())
        #expect(historical.vibegrationsProjectID == .value(.init(rawValue: 9_007_199_254_740_993)))
        #expect(historical.conjureProjectID == current.conjureProjectID)
        #expect(historical.rawFields == old)
    }

    /// Known and future application codes must agree between the typed and original projections.
    /// - Parameter code: A current code or a future integral discriminator.
    /// - Throws: On unexpected fixture or payload errors.
    @Test(arguments: [4, 9876])
    func applicationTypeCodes(code: Int) throws {
        let data = try message(application: ["type": try .parse(String(code)), "conjure_project_id": .string("0")])
        let decoded = try Message(data: data)
        guard case .value(let app) = decoded.applicationDetails,
              case .value(let type) = app.type, case .value(let original) = decoded.application else {
            Issue.record("Expected typed and original application views")
            return
        }
        #expect(type.rawValue == code)
        #expect(type.knownValue == (code == 4 ? .guildRoleSubscriptions : nil))
        #expect(original.type == .value(code))
        #expect(app.conjureProjectID == .value(.init(rawValue: 0)))
    }

    /// Standalone and nested application decoding must respect the original document bounds.
    /// - Throws: For unexpected fixture or object decoding errors.
    @Test func boundsAndPresence() throws {
        let empty = try MessageApplication(data: Data("{}".utf8))
        #expect(empty.type == .absent)
        #expect(empty.id == .absent)
        #expect(empty.name == .absent)
        let data = Data(#"{"type":null,"conjure_project_id":"1","other":{"n":1}}"#.utf8)
        #expect(throws: JSONValueError.maximumBytesExceeded) {
            try MessageApplication(data: data, limits: .init(maximumBytes: data.count - 1))
        }
        #expect(throws: JSONValueError.maximumNodesExceeded) {
            try MessageApplication(data: data, limits: .init(maximumNodes: 2))
        }
        #expect(throws: JSONValueError.maximumDepthExceeded) {
            try MessageApplication(data: data, limits: .init(maximumDepth: 1))
        }
        #expect(throws: DiscordError.transport(.invalidResponse)) { try MessageApplication(data: Data("[]".utf8)) }
        let update = Data(#"{"id":"7","channel_id":"9","application":{"type":null,"conjure_project_id":"1"}}"#.utf8)
        #expect(throws: JSONValueError.maximumDepthExceeded) {
            try GatewayMessageUpdate(data: update, limits: .init(maximumDepth: 1))
        }
    }

    /// Projecting an application must not charge the caller again for JSON-escaped display text.
    /// - Throws: On an unexpected failure to project the inclusive, original wire budget.
    @Test func messageApplicationTextAtByteLimit() throws {
        let name = String(repeating: "/", count: 80)
        let bytes = Data(#"{"name":"\#(name)","type":null,"conjure_project_id":"7"}"#.utf8)
        let view = try MessageApplication(data: bytes, limits: .init(maximumBytes: bytes.count))
        #expect(view.name == .value(name))
        #expect(view.conjureProjectID == .value(.init(rawValue: 7)))
        #expect(throws: JSONValueError.maximumBytesExceeded) {
            try MessageApplication(data: bytes, limits: .init(maximumBytes: bytes.count - 1))
        }
        for invalid in [#"{"name":null}"#, #"{"name":7}"#, #"{"id":false}"#] {
            #expect(throws: DiscordError.transport(.invalidResponse)) {
                try MessageApplication(data: Data(invalid.utf8))
            }
        }
    }

    /// Required integration application text also comes from the already bounded JSON tree.
    /// - Parameter field: A required text key with compact wire data that expands if re-encoded.
    /// - Throws: On unexpected integration projection errors at the exact input byte limit.
    @Test(arguments: ["name", "description"])
    func integrationApplicationTextAtByteLimit(field: String) throws {
        let text = String(repeating: "/", count: 128)
        let name = field == "name" ? text : "app"
        let description = field == "description" ? text : ""
        let bytes = Data(#"""
        {"id":"1","name":"\#(name)","icon":null,"description":"\#(description)","type":null,"conjure_project_id":"7"}
        """#.utf8)
        let view = try GuildIntegrationApplication(data: bytes, limits: .init(maximumBytes: bytes.count))
        #expect(view.name == name)
        #expect(view.applicationDescription == description)
        #expect(view.conjureProjectID == .value(.init(rawValue: 7)))
        #expect(throws: JSONValueError.maximumBytesExceeded) {
            try GuildIntegrationApplication(data: bytes, limits: .init(maximumBytes: bytes.count - 1))
        }
    }

    /// A historical full application can still carry both references and the same bounded description.
    /// - Throws: On unexpected decoding errors with a compact, exact-size description.
    @Test func fullApplicationTextAtByteLimit() throws {
        let text = String(repeating: "/", count: 256)
        let bytes = Data(#"""
        {"id":"1","name":"app","icon":null,"description":"\#(text)","type":null,
        "bot_public":true,"bot_require_code_grant":false,"verify_key":"test","team":null,
        "conjure_project_id":"7","vibegrations_project_id":"9"}
        """#.utf8)
        let view = try Application(data: bytes, limits: .init(maximumBytes: bytes.count))
        #expect(view.applicationDescription == text)
        #expect(view.conjureProjectID == .value(.init(rawValue: 7)))
        #expect(view.vibegrationsProjectID == .value(.init(rawValue: 9)))
        #expect(throws: JSONValueError.maximumBytesExceeded) {
            try Application(data: bytes, limits: .init(maximumBytes: bytes.count - 1))
        }
    }

    /// Conjure IDs reject null, non-strings, non-decimal text and overflow on every partial application.
    /// - Throws: For unexpected fixture or serialization errors; each response rejection is asserted.
    @Test func malformedProjectID() throws {
        var attachment = try MessageFixture.named("MessageAttachment").fields()
        for invalid in [JSONValue.null, .bool(false), try .parse("42"), .array([]), .object([:]),
                        .string(""), .string("-1"), .string("1.5"), .string(" 1"), .string("١"),
                        .string("18446744073709551616")] {
            let fields: [String: JSONValue] = ["id": .string("1"), "name": .string("sample"),
                "icon": .null, "description": .string(""), "type": try .parse("4"), "conjure_project_id": invalid]
            let messageBytes = try message(application: fields)
            let integrationBytes = try JSONValue.object(fields).serialized()
            attachment["application"] = .object(fields)
            let attachmentBytes = try JSONValue.object(attachment).serialized()
            let updateBytes = try JSONValue.object([
                "id": .string("7"), "channel_id": .string("9"), "application": .object(fields)
            ]).serialized()
            #expect(throws: DiscordError.transport(.invalidResponse)) { try Message(data: messageBytes) }
            #expect(throws: DiscordError.transport(.invalidResponse)) { try MessageAttachment(data: attachmentBytes) }
            #expect(throws: DiscordError.transport(.invalidResponse)) { try GatewayMessageUpdate(data: updateBytes) }
            #expect(throws: DiscordError.transport(.invalidResponse)) {
                try GuildIntegrationApplication(data: integrationBytes)
            }
        }
    }

    /// Supplies an independently authored, bounded message with only the application subtree replaced.
    /// - Parameter application: Fields present in the partial application object.
    /// - Returns: UTF-8 message bytes with an empty mention list, suitable for both REST and Gateway create.
    /// - Throws: For missing fixtures or invalid bounded JSON.
    private func message(application: [String: JSONValue]) throws -> Data {
        var fields = try MessageFixture.named("Message").fields()
        fields["mentions"] = .array([])
        fields["application"] = .object(application)
        return try JSONValue.object(fields).serialized()
    }

    /// Checks the shipped related-resource API still exposes the application and its explicit null.
    /// - Parameter value: The enclosing application's optional field.
    /// - Throws: If the retained JSON unexpectedly fails to serialize or parse.
    private func checkNullType(_ value: Field<MessageRelatedResource>) throws {
        guard case .value(let application) = value else {
            Issue.record("Missing application with a null type")
            return
        }
        #expect(application.type == .null)
        #expect(application.rawFields["type"] == .null)
        #expect(try JSONValue.parse(application.jsonValue().serialized()) == .object(["type": .null]))
    }
}
