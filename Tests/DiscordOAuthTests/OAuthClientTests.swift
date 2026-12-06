// File: Tests/DiscordOAuthTests/OAuthClientTests.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordHTTP
import DiscordModels
import DiscordTestSupport
import DiscordTransport
import Foundation
import Testing
@testable import DiscordOAuth

/// Offline OAuth form/execution/response tests. All secrets are synthetic and no Discord or browser requests occur.
@Suite(.timeLimit(.minutes(1))) struct OAuthClientTests {
    /// Preserves omitted refresh tokens, granted scopes, typed webhook/guild variants and redacted diagnostics.
    /// - Throws: Unexpected decoding errors from the complete synthetic responses.
    @Test func tokenResponseVariants() throws {
        let basic = try OAuthTokenResponse(data: Data(tokenJSON.utf8))
        #expect(basic.accessToken.withUnsafeValue { $0 } == "access_secret")
        #expect(basic.refreshToken?.withUnsafeValue { $0 } == "refresh_secret")
        #expect(basic.expiresIn == 60)
        #expect(basic.scopes == ["identify", "future.scope"])
        #expect(basic.webhook == nil)
        #expect(basic.guild == nil)
        let clientCredentials = try OAuthTokenResponse(data: Data("{\"access_token\":\"application_secret\",\"token_type\":\"bearer\",\"expires_in\":1,\"scope\":\"\",\"future\":\"unknown_secret\"}".utf8))
        #expect(clientCredentials.refreshToken == nil)
        #expect(clientCredentials.scopes.isEmpty)
        let botOnly = try OAuthTokenResponse(data: Data(botOnlyTokenJSON.utf8))
        #expect(botOnly.scopes.isEmpty)
        #expect(botOnly.guild?.id.rawValue == 1)
        #expect(botOnly.webhook == nil)
        let enriched = try OAuthTokenResponse(data: Data("""
        {"access_token":"access_secret","token_type":"Bearer","expires_in":60,"scope":"webhook.incoming", "guild":{"id":"18446744073709551615","name":"Synthetic guild","future":"unknown_secret"}, "webhook":{"id":"18446744073709551615","type":1,"channel_id":"2","name":"Synthetic","avatar":null,"application_id":"1","token":"webhook_secret","url":"https://discord.com/api/webhooks/1/webhook_secret"}}
        """.utf8))
        #expect(enriched.scopes == ["webhook.incoming"])
        #expect(enriched.guild?.id.rawValue == .max)
        #expect(enriched.guild?.name == "Synthetic guild")
        #expect(enriched.guild?.withUnsafeFields { $0["future"] } == .string("unknown_secret"))
        #expect(enriched.webhook?.id.rawValue == .max)
        guard case .value(let webhookToken) = enriched.webhook?.token else { Issue.record("Expected webhook token"); return }
        #expect(webhookToken.withUnsafeValue { $0 } == "webhook_secret")
        #expect(enriched.webhook?.withUnsafeURL { $0 } == "https://discord.com/api/webhooks/1/webhook_secret")
        #expect(basic.description == "OAuthTokenResponse(redacted)")
        #expect(String(reflecting: enriched) == "OAuthTokenResponse(redacted)")
        #expect(basic.customMirror.children.count == 1)
        #expect(enriched.guild?.description == "OAuthAuthorizedGuild(redacted)")
        #expect(enriched.guild?.debugDescription == enriched.guild?.description)
        #expect(enriched.guild?.customMirror.children.count == 1)
    }

    /// Rejects wrong/missing/null fields, nonintegral expiry, credential controls and invalid child variants safely.
    /// - Parameter json: A deliberately malformed token response, never sent to Discord.
    @Test(arguments: [
        "{}", "[]", "not JSON",
        "{\"access_token\":\"x\",\"token_type\":\"Bot\",\"expires_in\":1,\"scope\":\"identify\"}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":0,\"scope\":\"identify\"}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":-1,\"scope\":\"identify\"}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":1.0,\"scope\":\"identify\"}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":1e2,\"scope\":\"identify\"}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":99999999999999999999999999,\"scope\":\"identify\"}",
        "{\"access_token\":null,\"token_type\":\"Bearer\",\"expires_in\":1,\"scope\":\"identify\"}",
        "{\"access_token\":\"synthetic secret\",\"token_type\":\"Bearer\",\"expires_in\":1,\"scope\":\"identify\"}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":1,\"scope\":\" identify\"}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":1,\"scope\":\"identify\",\"refresh_token\":null}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":1,\"scope\":\"identify\",\"webhook\":null}",
        "{\"access_token\":\"x\",\"token_type\":\"Bearer\",\"expires_in\":1,\"scope\":\"identify\",\"guild\":{\"id\":\"bad\",\"name\":\"bad\"}}",
        "{\"access_token\":\"x\",\"access_token\":\"y\",\"token_type\":\"Bearer\",\"expires_in\":1,\"scope\":\"identify\"}"
    ]) func malformedTokenResponses(json: String) {
        #expect(throws: OAuthError.malformedResponse) { try OAuthTokenResponse(data: Data(json.utf8)) }
    }

    /// Enforces programmatic response lifetime/credential/scope bounds and documents zero-scope response support.
    @Test func tokenResponseInputBounds() throws {
        #expect(throws: OAuthError.invalidRequest) { try OAuthTokenResponse(accessToken: BearerToken("x"), expiresIn: 0, scopes: []) }
        #expect(throws: OAuthError.invalidRequest) { try OAuthTokenResponse(accessToken: BearerToken(String(repeating: "x", count: 8_193)), expiresIn: 1, scopes: []) }
        #expect(throws: OAuthError.invalidRequest) { try OAuthTokenResponse(accessToken: BearerToken("x"), refreshToken: OAuthRefreshToken(String(repeating: "x", count: 8_193)), expiresIn: 1, scopes: []) }
        #expect(throws: OAuthError.invalidRequest) { try OAuthTokenResponse(accessToken: BearerToken("x"), expiresIn: 1, scopes: ["bad scope"]) }
        #expect(throws: OAuthError.invalidRequest) { try oauthValidateScopes(Set((0..<129).map { "scope\($0)" })) }
        #expect(throws: OAuthError.invalidRequest) { try oauthValidateScopes(Set((0..<40).map { String(repeating: "x", count: 250) + String($0) })) }
        #expect(try oauthParseScopes("") == [])
        #expect(try oauthParseScopes("identify identify") == ["identify"])
    }

    /// Checks body-only confidential authentication, exactly-once escaping, explicit v10, S256 and optional merge grant fields.
    @Test func codeExchangeFormsAndClientMatching() async throws {
        let authorization = try await codeResult()
        let auth = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret("secret+&=é"))
        let endpoint = try OAuthEndpoints.authorizationCode(authorization, authentication: auth,
            externalAuthType: "DISCORD_BOT_ISSUED_ACCESS_TOKEN", externalAuthToken: BearerToken("external+secret"))
        let request = try endpoint.makeRequest(credential: .bot(BotToken("unused_bot")), userAgent: "test")
        #expect(request.url.absoluteString == "https://discord.com/api/v10/oauth2/token")
        #expect(request.method == "POST")
        #expect(!request.headers.contains { $0.name.lowercased() == "authorization" })
        #expect(request.headers.contains { $0.name.lowercased() == "content-type" && $0.value == "application/x-www-form-urlencoded" })
        let body = try #require(endpoint.body)
        let form = String(decoding: body.bytes, as: UTF8.self)
        #expect(form.contains("client_secret=secret%2B%26%3D%C3%A9"))
        #expect(form.contains("code=synthetic%2Bcode"))
        #expect(form.contains("redirect_uri=https%3A%2F%2Fexample.com%2Fcallback"))
        #expect(form.contains("code_verifier="))
        #expect(form.contains("grant_type=authorization_code"))
        #expect(form.contains("external_auth_type=DISCORD_BOT_ISSUED_ACCESS_TOKEN"))
        #expect(form.contains("external_auth_token=external%2Bsecret"))
        #expect(endpoint.authentication == .none)
        #expect(endpoint.retrySafety == .unsafe)
        #expect(endpoint.readPolicy == nil)
        #expect(!String(reflecting: endpoint).contains("secret"))
        #expect(auth.clientID.rawValue == 1)
        #expect(auth.description == "OAuthClientAuthentication(redacted)")
        #expect(auth.debugDescription == auth.description)
        #expect(auth.customMirror.children.count == 1)
        await request.body?.close()
        let publicAuth = OAuthClientAuthentication.publicPKCE(clientID: .init(rawValue: 1))
        let publicForm = try #require(OAuthEndpoints.authorizationCode(authorization, authentication: publicAuth).body)
        #expect(!String(decoding: publicForm.bytes, as: UTF8.self).contains("client_secret"))
        #expect(throws: OAuthError.invalidRequest) { try OAuthEndpoints.authorizationCode(authorization, authentication: .publicPKCE(clientID: .init(rawValue: 2))) }
        #expect(throws: OAuthError.invalidRequest) { try OAuthEndpoints.authorizationCode(authorization, authentication: publicAuth, externalAuthType: "STEAM") }
        #expect(throws: OAuthError.invalidRequest) { try OAuthEndpoints.authorizationCode(authorization, authentication: publicAuth, externalAuthType: "bad type", externalAuthToken: BearerToken("x")) }
    }

    /// Exercises refresh/client credentials and both revocation hints, accepted acknowledgement variants and body bounds.
    @Test func refreshCredentialsAndRevocationDescriptors() throws {
        let auth = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret("secret"))
        let refresh = try OAuthEndpoints.refresh(OAuthRefreshToken("refresh+secret"), authentication: auth)
        #expect(String(decoding: try #require(refresh.body).bytes, as: UTF8.self).contains("refresh_token=refresh%2Bsecret"))
        let credentials = try OAuthEndpoints.clientCredentials(scopes: ["identify", "applications.commands.update"], authentication: auth)
        let form = String(decoding: try #require(credentials.body).bytes, as: UTF8.self)
        #expect(form.contains("grant_type=client_credentials"))
        #expect(form.contains("scope=applications.commands.update+identify"))
        #expect(throws: OAuthError.unsupportedClient) { try OAuthEndpoints.clientCredentials(scopes: ["identify"], authentication: .publicPKCE(clientID: .init(rawValue: 1))) }
        #expect(throws: OAuthError.invalidRequest) { try OAuthEndpoints.clientCredentials(scopes: [], authentication: auth) }
        #expect(throws: OAuthError.invalidRequest) { try OAuthEndpoints.refresh(OAuthRefreshToken("x"), authentication: .publicPKCE(clientID: .init(rawValue: 0))) }
        #expect(throws: OAuthError.invalidRequest) { try OAuthEndpoints.refresh(OAuthRefreshToken(String(repeating: "x", count: 8_193)), authentication: auth) }
        let access = try OAuthEndpoints.revoke(accessToken: BearerToken("access"), authentication: auth)
        let refreshRevoke = try OAuthEndpoints.revoke(refreshToken: OAuthRefreshToken("refresh"), authentication: auth)
        #expect(access.path == ["oauth2", "token", "revoke"])
        #expect(access.successStatuses == [200, 204])
        #expect(String(decoding: try #require(access.body).bytes, as: UTF8.self).contains("token_type_hint=access_token"))
        #expect(String(decoding: try #require(refreshRevoke.body).bytes, as: UTF8.self).contains("token_type_hint=refresh_token"))
        _ = try access.decode(Data())
        _ = try access.decode(Data("{}".utf8))
        #expect(throws: OAuthError.malformedResponse) { try access.decode(Data("{\"token\":\"unexpected_secret\"}".utf8)) }
    }

    /// Exercises the grant facades and revocation through a finite scripted REST pipeline.
    /// Checks the scopes returned by bot-only and mixed code exchanges and by refresh.
    /// - Throws: Unexpected flow validation, scripted response or clock errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func facadeExecutesBoundedGrantSequence() async throws {
        let transport = try ScriptedHTTPTransport(steps: [
            { request in
                #expect(request.url.path == "/api/v10/oauth2/token")
                #expect(!request.headers.contains { $0.name == "Authorization" })
                return try oauthResponse(botOnlyTokenJSON)
            }, { _ in try oauthResponse(tokenJSON) }, { _ in try oauthResponse(tokenJSON) },
            { _ in try oauthResponse(tokenJSON) },
            { _ in HTTPResponse(status: 200) }, { _ in try oauthResponse("{}") }
        ])
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport, coordinator: rate, clock: clock)
        let client = OAuthClient(rest: rest, authentication: .confidential(clientID: .init(rawValue: 1), secret: try ClientSecret("secret")))
        #expect(await transport.executionCount == 0)
        let botOnly = try await client.exchange(codeResult(scopes: ["bot"], encodedCode: "synthetic%2Bbot%2Bcode"))
        #expect(botOnly.scopes.isEmpty)
        #expect(botOnly.guild?.id.rawValue == 1)
        try clock.advance(by: .seconds(1))
        let mixed = try await client.exchange(codeResult(scopes: ["bot", "identify", "future.scope"]))
        #expect(mixed.expiresIn == 60)
        #expect(mixed.scopes == ["identify", "future.scope"])
        try clock.advance(by: .seconds(1))
        let refreshToken = try #require(mixed.refreshToken)
        let refreshed = try await client.refresh(refreshToken: refreshToken)
        #expect(refreshed.scopes == ["identify", "future.scope"])
        try clock.advance(by: .seconds(1))
        #expect(try await client.clientCredentials(scopes: ["identify"]).refreshToken != nil)
        try await client.revoke(accessToken: BearerToken("access"))
        try clock.advance(by: .seconds(1))
        try await client.revoke(refreshToken: OAuthRefreshToken("refresh"))
        #expect(await transport.executionCount == 6)
        #expect(await rate.snapshot().activeCount == 0)
        #expect(client.description == "OAuthClient(redacted)")
        #expect(client.debugDescription == client.description)
        #expect(client.customMirror.children.count == 1)
        await rate.close()
    }

    /// Checks exactly one client-authentication method for each supported grant and revocation,
    /// including the exact redirect-bound verifier and encoded form field counts.
    /// - Parameters:
    ///   - mode: Confidential default, explicit post, explicit Basic or no secret.
    ///   - ambientBearer: Supplies a REST bearer instead of a REST bot token.
    /// - Throws: Unexpected fixture setup, validation or execution failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: ["default-post", "explicit-post", "basic", "none"], [false, true])
    func facadeAuthenticationMatrix(mode: String, ambientBearer: Bool) async throws {
        let authorization = try await codeResult()
        let verifier = authorization.pkce.verifier.withUnsafeValue { $0 }
        let clientFields: [String]
        switch mode {
        case "basic": clientFields = []
        case "none": clientFields = ["client_id=1"]
        default: clientFields = ["client_id=1", "client_secret=\(encodedClientSecret)"]
        }
        let header = mode == "basic" ? basicAuthorization : nil
        var steps: [ScriptedHTTPTransport.Step] = [
            { request in
                try await expectOAuthWire(request, fields: [
                    "grant_type=authorization_code", "code=synthetic%2Bcode",
                    "redirect_uri=https%3A%2F%2Fexample.com%2Fcallback", "code_verifier=\(verifier)",
                    "external_auth_type=STEAM", "external_auth_token=merge%2Bfixture"
                ] + clientFields, authorization: header)
                return try oauthResponse(tokenJSON)
            },
            { request in
                try await expectOAuthWire(request, fields: [
                    "grant_type=refresh_token", "refresh_token=refresh%2Bfixture"
                ] + clientFields, authorization: header)
                return try oauthResponse(tokenJSON)
            }
        ]
        if mode != "none" {
            steps.append { request in
                try await expectOAuthWire(request, fields: [
                    "grant_type=client_credentials", "scope=applications.commands.update+identify"
                ] + clientFields, authorization: header)
                return try oauthResponse(tokenJSON)
            }
        }
        steps += [
            { request in
                try await expectOAuthWire(request, path: "/api/v10/oauth2/token/revoke", fields: [
                    "token=access%2Bfixture", "token_type_hint=access_token"
                ] + clientFields, authorization: header)
                return HTTPResponse(status: 200)
            },
            { request in
                try await expectOAuthWire(request, path: "/api/v10/oauth2/token/revoke", fields: [
                    "token=refresh%2Bfixture", "token_type_hint=refresh_token"
                ] + clientFields, authorization: header)
                if ambientBearer { return HTTPResponse(status: 204) }
                return try oauthResponse("{}")
            }
        ]
        let transport = try ScriptedHTTPTransport(steps: steps)
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let credential: Credential = ambientBearer ? .bearer(try BearerToken("unused_rest_bearer")) : .bot(try BotToken("unused_rest_bot"))
        let rest = RESTClient(credential: credential, identity: RateLimitIdentity(), transport: transport,
            coordinator: rate, clock: clock, egress: UUID())
        let confidential = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret(rawClientSecret))
        let client: OAuthClient<ManualClock>
        switch mode {
        case "basic": client = try OAuthClient.confidential(rest: rest, authentication: confidential, method: .clientSecretBasic)
        case "explicit-post": client = try OAuthClient.confidential(rest: rest, authentication: confidential, method: .clientSecretPost)
        case "none": client = OAuthClient(rest: rest, authentication: .publicPKCE(clientID: .init(rawValue: 1)))
        default: client = OAuthClient(rest: rest, authentication: confidential)
        }
        let exchanged = try await client.exchange(authorization, externalAuthType: "STEAM", externalAuthToken: BearerToken("merge+fixture"))
        #expect(exchanged.scopes == ["identify", "future.scope"])
        try clock.advance(by: .seconds(1))
        let refresh = try OAuthRefreshToken("refresh+fixture")
        #expect(try await client.refresh(refreshToken: refresh).scopes == exchanged.scopes)
        try clock.advance(by: .seconds(1))
        let scopes: Set<String> = ["identify", "applications.commands.update"]
        if mode == "none" {
            await #expect(throws: OAuthError.unsupportedClient) { try await client.clientCredentials(scopes: scopes) }
            #expect(await transport.executionCount == 2)
        } else {
            #expect(try await client.clientCredentials(scopes: scopes).expiresIn == 60)
        }
        try await client.revoke(accessToken: BearerToken("access+fixture"))
        try clock.advance(by: .seconds(1))
        try await client.revoke(refreshToken: refresh)
        #expect(await transport.executionCount == steps.count)
        #expect(await rate.snapshot().activeCount == 0)
        await rate.close()
    }

    /// Verifies each named Basic factory preserves its operation fields and binds the exact header.
    /// - Throws: Unexpected descriptor construction or synthetic body collection failures.
    @Test func namedBasicFactoriesUseSingleAuthenticationMethod() async throws {
        let authorization = try await codeResult()
        let verifier = authorization.pkce.verifier.withUnsafeValue { $0 }
        let auth = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret(rawClientSecret))
        let access = try BearerToken("access+fixture")
        let refresh = try OAuthRefreshToken("refresh+fixture")
        let grants = [
            (try OAuthEndpoints.authorizationCodeWithConfidentialMethod(authorization, authentication: auth,
                method: .clientSecretBasic), [
                    "grant_type=authorization_code", "code=synthetic%2Bcode",
                    "redirect_uri=https%3A%2F%2Fexample.com%2Fcallback", "code_verifier=\(verifier)"
                ]),
            (try OAuthEndpoints.refreshWithConfidentialMethod(refresh, authentication: auth, method: .clientSecretBasic),
                ["grant_type=refresh_token", "refresh_token=refresh%2Bfixture"]),
            (try OAuthEndpoints.clientCredentialsWithConfidentialMethod(scopes: ["identify"],
                authentication: auth, method: .clientSecretBasic), ["grant_type=client_credentials", "scope=identify"])
        ]
        for (endpoint, fields) in grants {
            try await expectOAuthWire(endpoint.makeRequest(credential: .none, userAgent: "test"),
                fields: fields, authorization: basicAuthorization)
        }

        let revocations = [
            (try OAuthEndpoints.revokeWithConfidentialMethod(accessToken: access, authentication: auth,
                method: .clientSecretBasic), ["token=access%2Bfixture", "token_type_hint=access_token"]),
            (try OAuthEndpoints.revokeWithConfidentialMethod(refreshToken: refresh, authentication: auth,
                method: .clientSecretBasic), ["token=refresh%2Bfixture", "token_type_hint=refresh_token"])
        ]
        for (endpoint, fields) in revocations {
            try await expectOAuthWire(endpoint.makeRequest(credential: .none, userAgent: "test"),
                path: "/api/v10/oauth2/token/revoke", fields: fields, authorization: basicAuthorization)
        }
    }

    /// Rejects incompatible client modes, unbound codes and invalid grant fields before transport admission.
    /// - Throws: Unexpected synthetic fixture construction failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func basicRejectsInvalidSelectionsBeforeSending() async throws {
        let authorization = try await codeResult()
        let transport = try ScriptedHTTPTransport(steps: [])
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport, coordinator: rate, clock: clock)
        let noSecret = OAuthClientAuthentication.publicPKCE(clientID: .init(rawValue: 1))
        let refresh = try OAuthRefreshToken("refresh+fixture")
        let confidentialMethods: [OAuthConfidentialClientMethod] = [.clientSecretBasic, .clientSecretPost]
        for method in confidentialMethods {
            #expect(throws: OAuthError.unsupportedClient) { try OAuthClient.confidential(rest: rest, authentication: noSecret, method: method) }
            #expect(throws: OAuthError.unsupportedClient) { try OAuthEndpoints.refreshWithConfidentialMethod(refresh, authentication: noSecret, method: method) }
        }

        let secret = try ClientSecret(rawClientSecret)
        let auth = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: secret)
        let client = try OAuthClient.confidential(rest: rest, authentication: auth, method: .clientSecretBasic)
        await #expect(throws: OAuthError.invalidRequest) {
            try await client.exchange(authorization, externalAuthType: "STEAM")
        }
        await #expect(throws: OAuthError.invalidRequest) {
            try await client.exchange(authorization, externalAuthToken: BearerToken("unpaired"))
        }
        await #expect(throws: OAuthError.invalidRequest) {
            try await client.refresh(refreshToken: OAuthRefreshToken(String(repeating: "x", count: 8_193)))
        }
        await #expect(throws: OAuthError.invalidRequest) {
            let other = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 2), secret: secret)
            let mismatched = try OAuthClient.confidential(rest: rest, authentication: other, method: .clientSecretBasic)
            return try await mismatched.exchange(authorization)
        }
        await #expect(throws: OAuthError.invalidRequest) {
            let zero = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 0), secret: secret)
            let invalid = try OAuthClient.confidential(rest: rest, authentication: zero, method: .clientSecretBasic)
            return try await invalid.refresh(refreshToken: refresh)
        }
        await #expect(throws: OAuthError.invalidRequest) {
            let oversized = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1),
                secret: try ClientSecret(String(repeating: "x", count: 8_193)))
            let invalid = try OAuthClient.confidential(rest: rest, authentication: oversized, method: .clientSecretBasic)
            return try await invalid.refresh(refreshToken: refresh)
        }
        #expect(await transport.executionCount == 0)
        #expect(await rate.snapshot().activeCount == 0)
        await rate.close()
    }

    /// Exercises the largest attainable Basic header below the name/value cap and the first over it.
    /// - Throws: Unexpected finite request setup, header validation or scripted execution errors.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test func basicEncodedHeaderBoundary() async throws {
        // Escaping 6,138 percent signs uses 18,414 bytes. Application "1", colon and
        // suffix "x" make 18,417 Base64 input bytes. One more ASCII byte adds four Base64 bytes.
        let rawPrefix = String(repeating: "%", count: 6_138)
        let encodedPrefix = String(repeating: "%25", count: 6_138)
        let transport = try ScriptedHTTPTransport(steps: [{ request in
            let header = try #require(request.headers.first { $0.name.lowercased() == "authorization" })
            #expect(header.name.utf8.count + header.value.utf8.count == 24_575)
            let payload = try #require(Data(base64Encoded: String(header.value.dropFirst("Basic ".count))))
            #expect(String(decoding: payload, as: UTF8.self) == "1:\(encodedPrefix)x")
            try await expectOAuthWire(request, fields: [
                "grant_type=refresh_token", "refresh_token=limit"
            ], authorization: "Basic " + payload.base64EncodedString())
            return try oauthResponse(tokenJSON)
        }])
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport, coordinator: rate, clock: clock)
        let refresh = try OAuthRefreshToken("limit")
        await #expect(throws: DiscordError.validation(.limitExceeded)) {
            let oversized = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret(rawPrefix + "xy"))
            let invalid = try OAuthClient.confidential(rest: rest, authentication: oversized, method: .clientSecretBasic)
            return try await invalid.refresh(refreshToken: refresh)
        }
        #expect(await transport.executionCount == 0)
        let fits = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret(rawPrefix + "x"))
        let client = try OAuthClient.confidential(rest: rest, authentication: fits, method: .clientSecretBasic)
        #expect(try await client.refresh(refreshToken: refresh).expiresIn == 60)
        #expect(await transport.executionCount == 1)
        #expect(await rate.snapshot().activeCount == 0)
        await rate.close()
    }

    /// Maps exact invalid_grant distinctly; arbitrary descriptions/codes never become recoverable refresh signals.
    /// - Parameters:
    ///   - code: Machine error field supplied by the test server.
    ///   - expected: Closed category exposed by OAuthClient.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [("invalid_grant", OAuthError.invalidGrant), ("access_denied", .accessDenied),
        ("invalid_request", .invalidRequest), ("synthetic_secret", .authorizationFailed)])
    func oauthErrorMapping(code: String, expected: OAuthError) async throws {
        let transport = try ScriptedHTTPTransport(steps: [{ _ in
            try oauthResponse("{\"error\":\"\(code)\",\"error_description\":\"synthetic_secret\"}", status: 400)
        }])
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport, coordinator: rate, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let client = OAuthClient(rest: rest, authentication: .publicPKCE(clientID: .init(rawValue: 1)))
        await #expect(throws: expected) { try await client.refresh(refreshToken: OAuthRefreshToken("refresh")) }
        #expect(!String(reflecting: expected).contains("synthetic_secret"))
        #expect(await transport.executionCount == 1)
        #expect(await rate.snapshot().activeCount == 0)
        await rate.close()
    }

    /// Authentication/rate errors cannot masquerade as a revoked grant solely through a copied machine field.
    /// - Parameters:
    ///   - status: Non-400 status carrying invalid_grant. One finite attempt must fail generically.
    ///   - useBasic: Selects Basic instead of the no-secret reference path.
    /// - Throws: Unexpected scripted fixture failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [401, 403, 429], [false, true])
    func invalidGrantRequiresOAuthBadRequest(status: Int, useBasic: Bool) async throws {
        let transport = try ScriptedHTTPTransport(steps: [{ request in
            try await expectRefreshAuthentication(request, useBasic: useBasic)
            return try oauthResponse("{\"error\":\"invalid_grant\",\"retry_after\":0,\"error_description\":\"synthetic_secret\"}", status: status)
        }])
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
            coordinator: rate, clock: clock, retryPolicy: .init(maximumAttempts: 1))
        let client = try testOAuthClient(rest: rest, useBasic: useBasic)
        await #expect(throws: OAuthError.authorizationFailed) { try await client.refresh(refreshToken: OAuthRefreshToken("refresh")) }
        #expect(await transport.executionCount == 1)
        #expect(await rate.snapshot().activeCount == 0)
        await rate.close()
    }

    /// A lost grant reply stays indeterminate and already-cancelled callers perform no send.
    /// - Parameter useBasic: Selects Basic instead of the no-secret reference path.
    /// - Throws: Unexpected synthetic client or transport setup failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func transportUncertaintyAndCancellation(useBasic: Bool) async throws {
        let transport = try ScriptedHTTPTransport(steps: [{ request in
            try await expectRefreshAuthentication(request, useBasic: useBasic)
            throw TestSupportFailure.scripted("synthetic_secret")
        }])
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport, coordinator: rate, clock: clock)
        let client = try testOAuthClient(rest: rest, useBasic: useBasic)
        await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) { try await client.refresh(refreshToken: OAuthRefreshToken("refresh")) }
        #expect(await transport.executionCount == 1)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await client.refresh(refreshToken: OAuthRefreshToken("refresh"))
        }
        await #expect(throws: CancellationError.self) { try await cancelled.value }
        #expect(await transport.executionCount == 1)
        #expect(await rate.snapshot().activeCount == 0)
        await rate.close()
    }

    /// A complete 429 permits bounded replay with the same authentication. Submitted cancellation
    /// and deadlines stay indeterminate.
    /// - Parameter useBasic: Selects Basic instead of the no-secret reference path.
    /// - Throws: Unexpected fixture setup or virtual-clock failures. Gates prevent timing-dependent sleeps.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func rateRejectionCancellationAndDeadline(useBasic: Bool) async throws {
        let clock = ManualClock()
        let rate = RateLimitCoordinator(clock: clock)
        let rejected = TestBarrier()
        let transport = try ScriptedHTTPTransport(steps: [{ request in
            try await expectRefreshAuthentication(request, useBasic: useBasic)
            rejected.open()
            return try oauthResponse("{\"retry_after\":0.25,\"global\":true}", status: 429)
        }, { request in
            try await expectRefreshAuthentication(request, useBasic: useBasic)
            return try oauthResponse(tokenJSON)
        }])
        let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport, coordinator: rate, clock: clock,
            retryPolicy: .init(maximumAttempts: 2), egress: UUID())
        let client = try testOAuthClient(rest: rest, useBasic: useBasic)
        let task = Task { try await client.refresh(refreshToken: OAuthRefreshToken("refresh")) }
        try await rejected.wait()
        while await rate.snapshot().activeCount > 0 { try Task.checkCancellation(); await Task.yield() }
        try clock.advance(by: .milliseconds(249))
        #expect(await transport.executionCount == 1)
        try clock.advance(by: .seconds(1))
        #expect(try await task.value.expiresIn == 60)
        #expect(await transport.executionCount == 2)
        await rate.close()

        for timeout in [false, true] {
            let pending = TestBarrier()
            let entered = TestBarrier()
            let suspended = try ScriptedHTTPTransport(steps: [{ request in
                try await expectRefreshAuthentication(request, useBasic: useBasic)
                entered.open()
                try await pending.wait()
                return try oauthResponse(tokenJSON)
            }])
            let suspendedClock = ManualClock()
            let suspendedRate = RateLimitCoordinator(clock: suspendedClock)
            let suspendedREST = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: suspended,
                coordinator: suspendedRate, clock: suspendedClock, maximumExchangeDuration: .seconds(1))
            let suspendedClient = try testOAuthClient(rest: suspendedREST, useBasic: useBasic)
            let operation = Task { try await suspendedClient.refresh(refreshToken: OAuthRefreshToken("refresh")) }
            try await entered.wait()
            if timeout {
                try suspendedClock.advance(by: .seconds(1))
                await #expect(throws: DiscordError.unknownMutationOutcome(.deadlineAfterSubmission)) { try await operation.value }
            } else {
                operation.cancel()
                await #expect(throws: DiscordError.unknownMutationOutcome(.cancelledAfterSubmission)) { try await operation.value }
            }
            #expect(await suspended.executionCount == 1)
            #expect(await suspendedRate.snapshot().activeCount == 0)
            #expect(pending.waitingCount == 0)
            #expect(suspendedClock.pendingSleepCount == 0)
            await suspendedRate.close()
        }
    }

    /// Parses official partial authorization data, ISO timestamps and scoped user absence without over-projecting User.
    @Test func currentAuthorizationAndApplicationDescriptors() throws {
        let information = try OAuthAuthorizationInformation(data: Data("""
        {"application":{"id":"18446744073709551615","name":"Synthetic","icon":null,"future":"synthetic_secret"},"scopes":["identify","future.scope"],"expires":"2021-01-23T02:33:17.017000+00:00","user":{"id":"2","username":"Synthetic","avatar":null,"discriminator":"0","global_name":"Synthetic"}}
        """.utf8))
        #expect(information.application.id.rawValue == .max)
        #expect(information.application.name == "Synthetic")
        #expect(information.application.withUnsafeFields { $0["future"] } == .string("synthetic_secret"))
        #expect(information.application.description == "OAuthAuthorizationApplication(redacted)")
        #expect(information.application.debugDescription == information.application.description)
        #expect(information.application.customMirror.children.count == 1)
        #expect(information.scopes == ["identify", "future.scope"])
        #expect(information.user?.id.rawValue == 2)
        #expect(information.expires == "2021-01-23T02:33:17.017000+00:00")
        #expect(information.description == "OAuthAuthorizationInformation(redacted)")
        #expect(information.debugDescription == information.description)
        #expect(information.customMirror.children.count == 1)
        let noUser = try OAuthAuthorizationInformation(data: Data("{\"application\":{\"id\":\"1\",\"name\":\"Synthetic\"},\"scopes\":[],\"expires\":\"2030-01-01T00:00:00Z\"}".utf8))
        #expect(noUser.user == nil)
        #expect(throws: OAuthError.malformedResponse) { try OAuthAuthorizationInformation(data: Data("{\"application\":{\"id\":\"1\",\"name\":\"Synthetic\"},\"scopes\":[null],\"expires\":\"2030-01-01T00:00:00Z\"}".utf8)) }
        #expect(throws: OAuthError.malformedResponse) { try OAuthAuthorizationInformation(data: Data("{\"application\":{\"id\":\"1\",\"name\":\"Synthetic\"},\"scopes\":[],\"expires\":\"invalid\"}".utf8)) }
        #expect(try OAuthEndpoints.currentAuthorization().authentication == .bearer)
        #expect(try OAuthEndpoints.currentAuthorization().path == ["oauth2", "@me"])
        #expect(try OAuthEndpoints.currentBotApplication().authentication == .bot)
        #expect(try OAuthEndpoints.currentBotApplication().path == ["oauth2", "applications", "@me"])
    }
}

/// Synthetic client secret with separators, multibyte input, tilde and asterisk.
private let rawClientSecret = "dk6:client+&=%é~*"

/// Pinned legacy form bytes keep the tilde literal and escape the asterisk.
private let encodedClientSecret = "dk6%3Aclient%2B%26%3D%25%C3%A9~%2A"

/// Canonical UTF-8 form escaping for Basic encodes the tilde and keeps the asterisk.
private let basicEncodedClientSecret = "dk6%3Aclient%2B%26%3D%25%C3%A9%7E*"

/// Exact Basic header for the synthetic application ID and the canonical escaped secret.
private let basicAuthorization = "Basic MTpkazYlM0FjbGllbnQlMkIlMjYlM0QlMjUlQzMlQTklN0Uq"

/// Checks the request boundary, preserves multiplicity and compares exact form encoding.
/// - Parameters:
///   - request: Request owned by the scripted transport for this attempt.
///   - path: Expected absolute path on the versioned Discord API.
///   - fields: Complete encoded form pairs, including any authentication fields.
///   - authorization: Exact Basic field value, or nil when no Authorization field is expected.
/// - Throws: Missing body or an unexpected synthetic pull failure.
private func expectOAuthWire(_ request: HTTPRequest, path: String = "/api/v10/oauth2/token",
                             fields: [String], authorization: String?) async throws {
    #expect(request.url.absoluteString == "https://discord.com" + path)
    #expect(request.method == "POST")
    #expect(request.headers.filter { $0.name.lowercased() == "authorization" }.map(\.value) == (authorization.map { [$0] } ?? []))
    #expect(request.headers.filter { $0.name.lowercased() == "content-type" }.map(\.value) == ["application/x-www-form-urlencoded"])
    let body = try #require(request.body)
    var bytes = Data()
    for try await chunk in body { bytes.append(chunk) }
    let actualFields = String(decoding: bytes, as: UTF8.self).split(separator: "&", omittingEmptySubsequences: false).map(String.init)
    #expect(actualFields.sorted() == fields.sorted())
}

/// Checks the refresh request used by the retry and submission-uncertainty fixtures.
/// - Parameters:
///   - request: Submitted attempt owned by the scripted transport.
///   - useBasic: Whether the attempt should include the synthetic Basic header.
/// - Throws: Missing form data or an unexpected synthetic pull failure.
private func expectRefreshAuthentication(_ request: HTTPRequest, useBasic: Bool) async throws {
    var fields = ["grant_type=refresh_token", "refresh_token=refresh"]
    if !useBasic { fields.append("client_id=1") }
    try await expectOAuthWire(request, fields: fields, authorization: useBasic ? basicAuthorization : nil)
}

/// Checks that submitted request and header diagnostics conceal all forms of the credential.
/// - Parameters:
///   - request: Submitted attempt owned by the scripted transport.
///   - useBasic: Whether the attempt should include the synthetic Basic header.
///   - credentialMaterial: Raw, percent-encoded and Base64 forms of the synthetic secret.
/// - Throws: Missing form data or an unexpected synthetic pull failure.
private func expectRefreshDiagnostics(_ request: HTTPRequest, useBasic: Bool, credentialMaterial: [String]) async throws {
    var fields = ["grant_type=refresh_token", "refresh_token=private-refresh-secret"]
    if !useBasic { fields.append("client_id=1") }
    try await expectOAuthWire(request, fields: fields, authorization: useBasic ? basicAuthorization : nil)
    let diagnostics = [
        String(describing: request), String(reflecting: request),
        String(describing: Array(Mirror(reflecting: request).children)),
        String(reflecting: request.headers),
        String(describing: request.headers.flatMap { Array(Mirror(reflecting: $0).children) })
    ].joined(separator: " ")
    for secret in credentialMaterial + ["private-refresh-secret"] {
        #expect(!diagnostics.contains(secret))
    }
}

/// Supplies the two modes compared by existing failure and logging fixtures.
/// - Parameters:
///   - rest: REST pipeline owned by the test.
///   - useBasic: Enables Basic using the synthetic client secret.
/// - Returns: The selected client without auto-starting transport.
/// - Throws: Invalid synthetic confidential authentication configuration.
@available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
private func testOAuthClient(rest: RESTClient<ManualClock>, useBasic: Bool) throws -> OAuthClient<ManualClock> {
    if useBasic {
        let auth = OAuthClientAuthentication.confidential(clientID: .init(rawValue: 1), secret: try ClientSecret(rawClientSecret))
        return try OAuthClient.confidential(rest: rest, authentication: auth, method: .clientSecretBasic)
    }
    return OAuthClient(rest: rest, authentication: .publicPKCE(clientID: .init(rawValue: 1)))
}

/// Fixed redacted token payload shared by scripted successful grant responses.
private let tokenJSON = "{\"access_token\":\"access_secret\",\"refresh_token\":\"refresh_secret\",\"token_type\":\"Bearer\",\"expires_in\":60,\"scope\":\"identify future.scope\"}"

/// Synthetic advanced bot authorization response with guild data and no access-token scopes.
private let botOnlyTokenJSON = """
{"access_token":"access_secret","refresh_token":"refresh_secret","token_type":"Bearer","expires_in":60,"scope":"","guild":{"id":"1","name":"Synthetic guild"}}
"""

/// Produces one flow-validated synthetic authorization code, including percent-encoded literal plus handling.
/// - Parameters:
///   - scopes: Scope tokens requested in the synthetic browser authorization.
///   - encodedCode: Synthetic callback code, already percent-encoded for a query value.
/// - Returns: Bound code for application 1 with a fresh generated verifier.
/// - Throws: Unexpected validation errors from the requested test flow and callback.
private func codeResult(scopes: Set<String> = ["identify"], encodedCode: String = "synthetic%2Bcode") async throws -> OAuthAuthorizationCode {
    let state = "0123456789abcdefghijklmnopqrstuv"
    let flow = try OAuthAuthorizationFlow(clientID: .init(rawValue: 1), redirectURI: URL(string: "https://example.com/callback")!, scopes: scopes, state: state)
    let result = try await flow.consumeCallback(URL(string: "https://example.com/callback?code=\(encodedCode)&state=\(state)&iss=https%3A%2F%2Fdiscord.com")!)
    guard case .code(let code) = result else { throw OAuthError.malformedResponse }
    return code
}

/// Builds one bounded scripted response stream and transfers ownership to the REST pipeline.
/// - Parameters:
///   - text: Synthetic complete JSON response.
///   - status: HTTP status, default 200.
/// - Returns: Pull-based HTTP response whose stream closes after its single chunk.
/// - Throws: Unexpected body construction errors for the finite fixture.
private func oauthResponse(_ text: String, status: Int = 200) throws -> HTTPResponse {
    HTTPResponse(status: status, body: try RequestBody(bytes: Data(text.utf8), contentType: "application/json").makeStream())
}

extension OAuthClientTests {
    /// Captures successful/rejected/failed grants through native SwiftLog without exposing credentials,
    /// scopes, response fields or arbitrary transport error text; construction remains silent.
    /// - Parameter useBasic: Selects Basic instead of the no-secret reference path.
    /// - Throws: Unexpected fixture or successful grant failures.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, visionOS 2, *)
    @Test(arguments: [false, true]) func structuredLoggingRedactsGrantMaterial(useBasic: Bool) async throws {
        let recorder = LogRecorder()
        let credentialMaterial = [rawClientSecret, encodedClientSecret, basicEncodedClientSecret,
                                  String(basicAuthorization.dropFirst("Basic ".count))]
        let responseDetail = (["private-response-secret"] + credentialMaterial).joined(separator: " ")
        try await DiscordLog.$loggerFactory.withValue({ recorder.makeLogger($0) }) {
            let transport = try ScriptedHTTPTransport(steps: [
                { request in
                    try await expectRefreshDiagnostics(request, useBasic: useBasic, credentialMaterial: credentialMaterial)
                    return try oauthResponse(tokenJSON)
                },
                { _ in try oauthResponse("{\"error\":\"invalid_grant\",\"error_description\":\"\(responseDetail)\"}", status: 400) },
                { _ in throw TestSupportFailure.scripted("private-transport-secret " + responseDetail) }
            ])
            let clock = ManualClock()
            let rate = RateLimitCoordinator(clock: clock)
            let rest = RESTClient(credential: .none, identity: RateLimitIdentity(), transport: transport,
                coordinator: rate, clock: clock, retryPolicy: .init(maximumAttempts: 1))
            let client = try testOAuthClient(rest: rest, useBasic: useBasic)
            #expect(recorder.entries.isEmpty)
            for secret in credentialMaterial {
                #expect(!String(describing: client).contains(secret))
                #expect(!String(reflecting: client).contains(secret))
                #expect(!String(describing: Array(Mirror(reflecting: client).children)).contains(secret))
            }
            _ = try await client.refresh(refreshToken: OAuthRefreshToken("private-refresh-secret"))
            // Headerless responses retain the route's conservative one-second pacing.
            // Advance virtual time between completed calls so the fixture needs no sleeper.
            try clock.advance(by: .seconds(1))
            await #expect(throws: OAuthError.invalidGrant) {
                try await client.refresh(refreshToken: OAuthRefreshToken("private-refresh-secret"))
            }
            try clock.advance(by: .seconds(1))
            await #expect(throws: DiscordError.unknownMutationOutcome(.connectionLostAfterSubmission)) {
                try await client.refresh(refreshToken: OAuthRefreshToken("private-refresh-secret"))
            }
            #expect(await transport.executionCount == 3)
            #expect(await rate.snapshot().activeCount == 0)
            #expect(clock.pendingSleepCount == 0)
            await rate.close()
        }
        let entries = recorder.entries.filter { $0.label == "discordkit.oauth.http" }
        #expect(entries.contains { $0.level == .trace && $0.metadata["dk.event"] == "oauth.request.started" })
        #expect(entries.contains { $0.level == .debug && $0.metadata["dk.event"] == "oauth.request.completed" })
        #expect(entries.contains { $0.level == .debug && $0.metadata["dk.event"] == "oauth.request.rejected" })
        #expect(entries.contains { $0.level == .debug && $0.metadata["dk.event"] == "oauth.request.failed" })
        let rendered = recorder.entries.map { $0.message + String(describing: $0.metadata) }.joined()
        let sensitiveValues = ["private-refresh-secret", "private-response-secret", "private-transport-secret",
                               "access_secret", "refresh_secret", "future.scope"] + credentialMaterial
        for secret in sensitiveValues {
            #expect(!rendered.contains(secret))
        }
        let events = entries.compactMap { $0.metadata["dk.event"]?.description }
        let started = try #require(events.firstIndex(of: "oauth.exchange.started"))
        let admitted = try #require(events.firstIndex(of: "oauth.request.http.admitted"))
        let decoded = try #require(events.firstIndex(of: "oauth.request.response.decoded"))
        let completed = try #require(events.firstIndex(of: "oauth.exchange.completed"))
        #expect(started < admitted && admitted < decoded && decoded < completed)
        #expect(entries.contains { $0.metadata["dk.event"] == "oauth.request.failed" && $0.metadata["dk.failure"] == "execution" })
        #expect(entries.allSatisfy { $0.metadata["dk.module"] == "oauth" && $0.metadata["dk.trace_id"] != nil })
    }
}
