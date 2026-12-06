// File: Tests/DiscordHTTPTests/TextDisplayEndpointTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordHTTP

/// Verifies the shared Text Display budget through typed HTTP message and modal routes.
@Suite(.timeLimit(.minutes(1))) struct TextDisplayEndpointTests {
    /// Outgoing route variants with distinct request models, envelopes or success contracts.
    enum Route: String, CaseIterable, Sendable {
        case channelCreate, channelEdit, forumStarter, webhookExecute, webhookEdit
        case originalEdit, followupCreate, followupEdit
        case messageCallback, updateCallback, modalCallback, messageCallbackWithResult
    }

    /// Rejects 4,001 scalars before transport and sends exactly 4,000 with unchanged text and array order.
    /// - Parameter route: Typed mutation exercised with the same valid routing context at both sizes.
    /// - Throws: Unexpected fixture, descriptor, transport or response validation errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: Route.allCases)
    func textDisplayBudget(route: Route) async throws {
        let exact = try Self.displays(secondLength: 2_000)
        let overflow = try Self.displays(secondLength: 2_001)
        let endpoint = try Self.endpoint(for: route, components: exact.components)
        let expectedBody = try Self.requestBody(for: route, displays: exact.wire)
        let response = Self.response(for: route)
        #expect(endpoint.successStatuses == [response.status])
        if route == .messageCallbackWithResult {
            #expect(endpoint.query == [.init(name: "with_response", value: "true")])
        }

        let transport = try ScriptedHTTPTransport(steps: [{ request in
            let sent = try await ResponseBody.collect(request.body, maximumBytes: 8_192)
            #expect(try JSONValue.parse(sent) == expectedBody)
            return try InteractionCatalogIntegrationTests.response(response.bytes, status: response.status)
        }])
        let credential = try WebhookEndpointTests.credential(endpoint)
        let clock = ManualClock()
        let coordinator = RateLimitCoordinator(clock: clock)
        let client = RESTClient(credential: credential, identity: RateLimitIdentity(),
            transport: transport, coordinator: coordinator, clock: clock,
            retryPolicy: .init(maximumAttempts: 1), egress: UUID())

        await #expect(throws: DiscordError.validation(.invalidValue)) {
            _ = try await client.execute(Self.endpoint(for: route, components: overflow.components))
        }
        #expect(await transport.executionCount == 0)

        do {
            let received = try await client.execute(endpoint)
            #expect(received == response.bytes)
        } catch {
            await coordinator.close()
            throw error
        }
        #expect(await transport.executionCount == 1)
        await coordinator.close()
    }

    /// Builds two individually admissible displays whose combined length depends on the second string.
    /// - Parameter secondLength: Number of ASCII scalars in the second display, following a fixed 2,000-scalar display.
    /// - Returns: Ordered typed components and their original JSON array for independent wire comparison.
    /// - Throws: Unexpected type-number or component projection errors.
    private static func displays(secondLength: Int) throws -> (components: [MessageComponent], wire: JSONValue) {
        let type = try JSONNumber(rawValue: "10")
        let values = [String(repeating: "a", count: 2_000), String(repeating: "b", count: secondLength)]
            .map { JSONValue.object(["type": .number(type), "content": .string($0)]) }
        return (try values.map { try MessageComponent(jsonValue: $0) }, .array(values))
    }

    /// Constructs the production endpoint with compatible V2 flags, trigger and webhook opt-in where applicable.
    /// - Parameters:
    ///   - route: Typed channel, webhook or interaction mutation.
    ///   - components: Complete replacement display array or modal root array.
    /// - Returns: Descriptor with the original response decoder retained through the test catalog's erasure.
    /// - Throws: Request validation, including Text Display overflow, or unexpected fixture construction errors.
    private static func endpoint(for route: Route, components: [MessageComponent]) throws -> Endpoint<Data> {
        let channel = ChannelID(rawValue: 1)
        let message = MessageID(rawValue: 2)
        let webhook = WebhookID(rawValue: 3)
        let webhookToken = try WebhookToken("synthetic-text-display")
        let application = ApplicationID(rawValue: 4)
        let interaction = InteractionID(rawValue: 5)
        let interactionToken = try InteractionEndpointTests.token()
        let previousV2Flags: UInt64 = 1 << 15
        switch route {
        case .channelCreate:
            let request = try MessageCreate(components: .value(components), flags: .value(.isComponentsV2))
            return try InteractionEndpointTests.erase(MessageEndpoints.create(channelID: channel, request: request))
        case .channelEdit:
            let request = try MessageEdit(components: .value(components), previousFlags: previousV2Flags)
            return try InteractionEndpointTests.erase(MessageEndpoints.edit(channelID: channel, messageID: message, request: request))
        case .forumStarter:
            let create = try MessageCreate(components: .value(components), flags: .value(.isComponentsV2))
            let request = try ForumThreadStart(name: "Thread", message: create)
            return try InteractionEndpointTests.erase(ChannelEndpoints.startForumThread(channelID: channel, request: request))
        case .webhookExecute:
            let create = try MessageCreate(components: .value(components), flags: .value(.isComponentsV2))
            let request = try WebhookExecute(message: create)
            return try InteractionEndpointTests.erase(WebhookEndpoints.execute(webhookID: webhook, token: webhookToken,
                request: request, wait: true, withComponents: true))
        case .webhookEdit:
            let request = try WebhookMessageEdit(components: .value(components), previousFlags: previousV2Flags)
            return try InteractionEndpointTests.erase(WebhookEndpoints.editMessage(webhookID: webhook, token: webhookToken,
                messageID: message, request: request, withComponents: true))
        case .originalEdit:
            let request = try InteractionMessageEdit(components: .value(components), deferredResponse: true, previousFlags: previousV2Flags)
            return try InteractionEndpointTests.erase(InteractionEndpoints.editOriginalResponse(applicationID: application,
                token: interactionToken, request: request))
        case .followupCreate:
            let request = try InteractionMessageCreate(components: .value(components), flags: .value(.isComponentsV2))
            return try InteractionEndpointTests.erase(InteractionEndpoints.createFollowup(applicationID: application,
                token: interactionToken, request: request))
        case .followupEdit:
            let request = try InteractionMessageEdit(components: .value(components), previousFlags: previousV2Flags)
            return try InteractionEndpointTests.erase(InteractionEndpoints.editFollowup(applicationID: application,
                token: interactionToken, messageID: message, request: request))
        case .messageCallback, .messageCallbackWithResult:
            let request = try InteractionMessageCreate(components: .value(components), flags: .value(.isComponentsV2))
            if route == .messageCallbackWithResult {
                return try InteractionEndpointTests.erase(InteractionEndpoints.createResponseWithResult(interactionID: interaction,
                    token: interactionToken, response: .message(request), interactionType: .applicationCommand))
            }
            return try InteractionEndpointTests.erase(InteractionEndpoints.createResponse(interactionID: interaction,
                token: interactionToken, response: .message(request), interactionType: .applicationCommand))
        case .updateCallback:
            let request = try InteractionMessageEdit(components: .value(components), previousFlags: previousV2Flags)
            return try InteractionEndpointTests.erase(InteractionEndpoints.createResponse(interactionID: interaction,
                token: interactionToken, response: .update(request), interactionType: .messageComponent))
        case .modalCallback:
            let request = try InteractionModal(customID: "modal", title: "Title", components: components)
            return try InteractionEndpointTests.erase(InteractionEndpoints.createResponse(interactionID: interaction,
                token: interactionToken, response: .modal(request), interactionType: .applicationCommand))
        }
    }

    /// Forms an independent expectation for each operation's complete request body.
    /// - Parameters:
    ///   - route: Selects the documented envelope, flags and identifying fields.
    ///   - displays: Original fixture JSON values, in transmission order.
    /// - Returns: Expected wire JSON without invoking any request serializer.
    /// - Throws: Unexpected fixture-number construction errors.
    private static func requestBody(for route: Route, displays: JSONValue) throws -> JSONValue {
        let create = JSONValue.object(["components": displays, "flags": .number(try JSONNumber(rawValue: "32768"))])
        let edit = JSONValue.object(["components": displays])
        switch route {
        case .channelCreate, .webhookExecute, .followupCreate:
            return create
        case .channelEdit, .webhookEdit, .originalEdit, .followupEdit:
            return edit
        case .forumStarter:
            return .object(["name": .string("Thread"), "message": create])
        case .messageCallback, .messageCallbackWithResult:
            return .object(["type": .number(try JSONNumber(rawValue: "4")), "data": create])
        case .updateCallback:
            return .object(["type": .number(try JSONNumber(rawValue: "7")), "data": edit])
        case .modalCallback:
            return .object(["type": .number(try JSONNumber(rawValue: "9")), "data": .object([
                "custom_id": .string("modal"), "title": .string("Title"), "components": displays])])
        }
    }

    /// Supplies the documented successful status and a finite fixture for the original typed decoder.
    /// - Parameter route: Mutation selecting an empty callback, callback result, created thread or message.
    /// - Returns: Scripted status and bytes independent of the outgoing payload.
    private static func response(for route: Route) -> (status: Int, bytes: Data) {
        switch route {
        case .messageCallback, .updateCallback, .modalCallback:
            return (204, Data())
        case .messageCallbackWithResult:
            return (200, Data(#"{"interaction":{"id":"5","type":2}}"#.utf8))
        case .forumStarter:
            return (201, Data(#"{"id":"6","type":11}"#.utf8))
        default:
            return (200, MessageEndpointTests.messageData())
        }
    }
}
