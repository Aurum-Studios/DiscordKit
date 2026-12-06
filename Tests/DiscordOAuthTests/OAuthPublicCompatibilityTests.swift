// File: Tests/DiscordOAuthTests/OAuthPublicCompatibilityTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore
import DiscordHTTP
import DiscordOAuth
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing

/// Exercises source compatibility from the public consumer surface.
@Suite struct OAuthPublicCompatibilityTests {
    /// Infers the original factory and initializer references and verifies their form-authentication default.
    /// - Throws: Unexpected descriptor validation or scripted refresh execution errors.
    @Test func legacyFactoryReferencesCanStillBeInferred() async throws {
        let makeRefresh = OAuthEndpoints.refresh
        let makeClientCredentials = OAuthEndpoints.clientCredentials
        let makeClient = OAuthClient<ContinuousClock>.init

        let auth = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret("consumer~*"))
        let token = try OAuthRefreshToken("refresh")
        let refreshBody = Data("grant_type=refresh_token&refresh_token=refresh&client_id=1&client_secret=consumer~%2A".utf8)
        let credentialsBody = Data("grant_type=client_credentials&scope=identify&client_id=1&client_secret=consumer~%2A".utf8)
        #expect(try makeRefresh(token, auth).body?.bytes == refreshBody)
        #expect(try makeClientCredentials(["identify"], auth).body?.bytes == credentialsBody)

        let transport = try ScriptedHTTPTransport(steps: [{ request in
            let body = try await ResponseBody.collect(request.body, maximumBytes: 256)
            #expect(body == refreshBody)
            #expect(!request.headers.contains { $0.name.lowercased() == "authorization" })
            let response = Data(#"{"access_token":"synthetic","token_type":"Bearer","expires_in":60,"scope":"identify"}"#.utf8)
            return HTTPResponse(status: 200, body: try RequestBody(bytes: response, contentType: "application/json").makeStream())
        }])
        let clock = ContinuousClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport, coordinator: rate, clock: clock)
        let client = makeClient(rest, auth)

        #expect(try await client.refresh(refreshToken: token).scopes == ["identify"])
        #expect(await transport.executionCount == 1)
        await rate.close()
    }
}
