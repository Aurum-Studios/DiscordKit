// File: Sources/DiscordOAuth/OAuthClient.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordLogging
import DiscordCore
import DiscordHTTP
import DiscordModels
import Foundation

/// OAuth client credentials owned by the application.
///
/// Confidential credentials use form authentication by default. Use
/// ``OAuthClient/confidential(rest:authentication:method:)`` or a named confidential
/// descriptor factory to select ``OAuthConfidentialClientMethod/clientSecretBasic``
/// for HTTP Basic or ``OAuthConfidentialClientMethod/clientSecretPost`` for form credentials.
/// Applications may exchange a redirect-bound S256 code without a secret. Discord
/// requires Developer Portal public-client configuration for no-secret refresh.
/// The authorization-server metadata advertises no-secret revocation separately.
public enum OAuthClientAuthentication: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Backend-owned application ID and secret. Never embed the secret in a distributed client.
    case confidential(clientID: ApplicationID, secret: ClientSecret)
    /// Client identity for no-secret S256 exchange, configured-public-client refresh or no-secret revocation.
    /// Discord determines whether a particular application can revoke without a secret.
    case publicPKCE(clientID: ApplicationID)

    /// Returns the initiating application's nonsecret identity without revealing a secret.
    public var clientID: ApplicationID {
        switch self {
        case .confidential(let clientID, _), .publicPKCE(let clientID): clientID
        }
    }
    /// Conceals all associated authentication data during normal diagnostics.
    public var description: String { "OAuthClientAuthentication(redacted)" }
    /// Conceals all associated authentication data during debug diagnostics.
    public var debugDescription: String { description }
    /// Prevents reflection from walking client authentication data.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Selects one wire method for confidential OAuth client credentials.
public struct OAuthConfidentialClientMethod: Sendable {
    /// Sends the form-encoded client ID and secret in a single HTTP Basic Authorization header.
    /// The grant form contains no client authentication fields. The header name and value together
    /// must fit within 24 KiB.
    public static let clientSecretBasic = Self(usesBasicHeader: true)
    /// Sends the client ID and secret in the URL-encoded form without an Authorization header.
    /// This is the default for existing confidential callers.
    public static let clientSecretPost = Self(usesBasicHeader: false)

    /// Whether this method keeps both client credentials in the Authorization header.
    fileprivate let usesBasicHeader: Bool

    /// Creates a supported confidential wire method without accepting custom schemes.
    /// - Parameter usesBasicHeader: Selects Basic when true and confidential form fields otherwise.
    private init(usesBasicHeader: Bool) { self.usesBasicHeader = usesBasicHeader }
}

/// Partial guild data returned by advanced bot authorization. It is a snapshot, never proof of current membership.
public struct OAuthAuthorizedGuild: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let id: GuildID
    public let name: String
    private let fields: [String: JSONValue]

    /// Validates the required partial guild identity and retains unknown future fields under the outer JSON bounds.
    /// - Parameter value: Already bounded guild object; no child resources are fetched.
    /// - Throws: `OAuthError.malformedResponse` for missing or invalid identity/name.
    fileprivate init(_ value: JSONValue) throws {
        guard case .object(let fields) = value, case .string(let id) = fields["id"],
              let parsed = GuildID(id), case .string(let name) = fields["name"] else { throw OAuthError.malformedResponse }
        self.id = parsed; self.name = name; self.fields = fields
    }
    /// Explicitly lends the bounded original guild fields to a synchronous caller operation.
    /// - Parameter body: Consumer responsible for sensitive membership/profile information and any unknown secrets.
    /// - Returns: Consumer result; this may retain copies.
    /// - Throws: Rethrows consumer errors without payload diagnostics.
    public func withUnsafeFields<Value>(_ body: ([String: JSONValue]) throws -> Value) rethrows -> Value { try body(fields) }
    /// Conceals guild information in normal diagnostics.
    public var description: String { "OAuthAuthorizedGuild(redacted)" }
    /// Conceals guild information in debug diagnostics.
    public var debugDescription: String { description }
    /// Prevents recursive payload diagnostics.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// A redacted token result. Refresh omission is preserved for rotation policy; a missing token is not an instruction to clear one.
/// No automatic persistence, refresh task, expiry clock or bearer-client reconfiguration is started.
public struct OAuthTokenResponse: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let accessToken: BearerToken
    public let refreshToken: OAuthRefreshToken?
    /// Whole seconds from token issuance; coordinators conservatively anchor this to request start.
    public let expiresIn: Int
    /// Access-token scopes returned by Discord, including valid future scope names.
    /// Discord omits the `bot` installation scope from code exchange and refresh responses. An advanced exchange
    /// requesting only `bot` returns an empty set.
    public let scopes: Set<String>
    public let webhook: Webhook?
    public let guild: OAuthAuthorizedGuild?

    /// Creates a caller-owned token result for injected providers and secure-store restoration.
    /// - Parameters:
    ///   - accessToken: Nonempty redacted bearer credential, at most 8 KiB of UTF-8.
    ///   - refreshToken: Optional refresh credential, at most 8 KiB; nil preserves server omission.
    ///   - expiresIn: Positive relative lifetime in seconds; zero/negative values fail.
    ///   - scopes: Bounded RFC scope tokens; empty explicitly means no granted scopes.
    /// - Throws: `OAuthError.invalidRequest` for invalid lifetime, oversized credentials or malformed/bounded-out scopes.
    public init(accessToken: BearerToken, refreshToken: OAuthRefreshToken? = nil, expiresIn: Int, scopes: Set<String>) throws {
        try oauthValidateScopes(scopes)
        guard expiresIn > 0, accessToken.withUnsafeValue({ $0.utf8.count <= 8_192 }),
              refreshToken?.withUnsafeValue({ $0.utf8.count <= 8_192 }) ?? true else { throw OAuthError.invalidRequest }
        self.accessToken = accessToken; self.refreshToken = refreshToken; self.expiresIn = expiresIn; self.scopes = scopes
        webhook = nil; guild = nil
    }

    /// Parses Discord's token, advanced bot and incoming-webhook token-response variants under 1 MiB JSON bounds.
    /// - Parameter data: Complete JSON response. Access/refresh secrets are wrapped; unknown top-level fields are ignored.
    /// - Throws: `OAuthError.malformedResponse` for invalid JSON, duplicate keys, missing fields, non-Bearer token type,
    ///   invalid positive expiry, credential syntax/size, malformed scopes or malformed present webhook/guild data.
    /// No server-provided error description or raw payload is included in failures.
    public init(data: Data) throws {
        do {
            guard case .object(let fields) = try JSONValue.parse(data),
                  case .string(let access) = fields["access_token"], case .string(let type) = fields["token_type"],
                  type.lowercased() == "bearer", case .number(let expiry) = fields["expires_in"],
                  expiry.rawValue.utf8.allSatisfy({ (48...57).contains($0) }), let seconds = Int(expiry.rawValue),
                  case .string(let scope) = fields["scope"] else { throw OAuthError.malformedResponse }
            let refresh: OAuthRefreshToken?
            if let value = fields["refresh_token"] {
                guard case .string(let text) = value else { throw OAuthError.malformedResponse }
                refresh = try OAuthRefreshToken(text)
            } else { refresh = nil }
            let validated = try Self(accessToken: BearerToken(access), refreshToken: refresh, expiresIn: seconds, scopes: oauthParseScopes(scope))
            accessToken = validated.accessToken; refreshToken = validated.refreshToken
            expiresIn = validated.expiresIn; scopes = validated.scopes
            if let value = fields["webhook"] { webhook = try Webhook(data: value.serialized()) } else { webhook = nil }
            if let value = fields["guild"] { guild = try OAuthAuthorizedGuild(value) } else { guild = nil }
        } catch { throw OAuthError.malformedResponse }
    }
    /// Conceals every response field, including webhook URL/token and guild data.
    public var description: String { "OAuthTokenResponse(redacted)" }
    /// Conceals every response field during debug formatting.
    public var debugDescription: String { description }
    /// Prevents recursive reflection from exposing tokens or associated payloads.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Partial application in authorization information; no full Application-resource coverage is implied.
public struct OAuthAuthorizationApplication: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let id: ApplicationID
    public let name: String
    private let fields: [String: JSONValue]
    /// Projects required partial identity while retaining the bounded original object for forward compatibility.
    /// - Parameter value: Nonnull partial application object with string id/name.
    /// - Throws: `OAuthError.malformedResponse` for missing or invalid identity/name.
    fileprivate init(_ value: JSONValue) throws {
        guard case .object(let fields) = value, case .string(let id) = fields["id"],
              let parsed = ApplicationID(id), case .string(let name) = fields["name"] else { throw OAuthError.malformedResponse }
        self.id = parsed; self.name = name; self.fields = fields
    }
    /// Deliberately lends the original bounded application subtree to a synchronous consumer.
    /// - Parameter body: Consumer responsible for keeping any sensitive future fields out of diagnostics.
    /// - Returns: Consumer result; it may retain copied data.
    /// - Throws: Rethrows consumer errors without unsafe details.
    public func withUnsafeFields<Value>(_ body: ([String: JSONValue]) throws -> Value) rethrows -> Value { try body(fields) }
    /// Conceals payload fields during normal diagnostics.
    public var description: String { "OAuthAuthorizationApplication(redacted)" }
    /// Conceals payload fields during debug diagnostics.
    public var debugDescription: String { description }
    /// Prevents recursive payload diagnostics.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Snapshot of GET /oauth2/@me. Returned scopes describe this bearer authorization, not future eligibility.
public struct OAuthAuthorizationInformation: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public let application: OAuthAuthorizationApplication
    public let scopes: Set<String>
    public let expires: String
    /// Optional partial User object: identify-gated fields may differ from the complete User resource's baseline.
    public let user: MessageAuthor?

    /// Parses a bounded current-authorization response while preserving an optional partial user as an owned resource.
    /// - Parameter data: Complete JSON with application, scope array and RFC3339 expiration timestamp.
    /// - Throws: `OAuthError.malformedResponse` for bounded JSON errors, malformed identity/scopes/timestamp or present user.
    /// This does not create a timer, refresh credentials, or establish the authorization is still current.
    public init(data: Data) throws {
        do {
            guard case .object(let fields) = try JSONValue.parse(data), let app = fields["application"],
                  case .array(let values) = fields["scopes"], values.count <= 128,
                  case .string(let expires) = fields["expires"], expires.utf8.count <= 128,
                  ((try? Date(expires, strategy: .iso8601)) != nil ||
                   (try? Date(expires, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))) != nil)
            else { throw OAuthError.malformedResponse }
            let scopes = try Set(values.map { value in
                guard case .string(let text) = value else { throw OAuthError.malformedResponse }; return text
            })
            try oauthValidateScopes(scopes)
            application = try OAuthAuthorizationApplication(app); self.scopes = scopes; self.expires = expires
            if let value = fields["user"] { user = try MessageAuthor(data: value.serialized()) } else { user = nil }
        } catch { throw OAuthError.malformedResponse }
    }
    /// Conceals all authorization and user fields in diagnostics.
    public var description: String { "OAuthAuthorizationInformation(redacted)" }
    /// Conceals payload fields during debug formatting.
    public var debugDescription: String { description }
    /// Prevents recursive payload diagnostics.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

/// Explicit API v10 OAuth descriptors with bounded form bodies for grants and revocations.
/// Each write selects one client-authentication method and uses unsafe submission semantics without read reuse.
/// Discord's server/resource/global admission remains in the injected REST pipeline.
public enum OAuthEndpoints {
    /// Exchanges one Activity AUTHORIZE code exclusively on a confidential backend, independently of redirect flows.
    /// The [official Activity tutorial](https://docs.discord.com/developers/activities/building-an-activity#step-5-authorizing--authenticating-users)
    /// uses code/client_id/client_secret/grant_type without a redirect URI; the Discord host owns iframe authorization.
    /// - Parameters:
    ///   - code: Single-use code from an authenticated Activity host and an application-authenticated backend session.
    ///     The backend must bind this request to its expected application/user session and enforce replay/CSRF policy.
    ///   - authentication: Confidential application credentials stored only on the backend. Public PKCE clients fail.
    ///   - pkceVerifier: Matching S256 verifier only if code_challenge was sent to AUTHORIZE; nil matches the tutorial.
    ///     Present values must satisfy RFC 7636's 43...128 unreserved ASCII characters; entropy is caller-owned.
    /// - Returns: Unsafe POST /api/v10/oauth2/token descriptor with form-only client authentication and bounded response.
    ///   It is never read-coalesced or automatically replayed after ambiguous submission. No I/O or storage occurs here.
    /// - Throws: `OAuthError.unsupportedClient` for public clients, `OAuthError.invalidRequest` for malformed proof/size,
    ///   or bounded descriptor/body errors. Execution may reject expired/reused/foreign codes; obtain fresh host consent.
    public static func activityAuthorizationCode(_ code: OAuthCode, authentication: OAuthClientAuthentication,
                                                 pkceVerifier: OAuthPKCEVerifier? = nil) throws -> Endpoint<OAuthTokenResponse> {
        guard case .confidential = authentication else { throw OAuthError.unsupportedClient }
        var fields = [QueryItem(name: "grant_type", value: "authorization_code"),
                      QueryItem(name: "code", value: code.withUnsafeValue { $0 })]
        if let pkceVerifier {
            let proof = try OAuthPKCE(verifier: pkceVerifier.withUnsafeValue { $0 })
            fields.append(QueryItem(name: "code_verifier", value: proof.verifier.withUnsafeValue { $0 }))
        }
        return try token(fields: fields, authentication: authentication)
    }

    /// Exchanges a redirect-validated authorization code, preserving its exact redirect and S256 verifier.
    /// - Parameters:
    ///   - authorization: One redirect-validated code result. The caller must avoid redeeming copied values repeatedly.
    ///   - authentication: Matching confidential client or a no-secret client with a bound S256 verifier.
    ///   - externalAuthType: Optional provisional-account merge credential type; paired with externalAuthToken.
    ///   - externalAuthToken: Optional redacted provisional access token; never an external user identifier.
    /// - Returns: Unsafe POST /oauth2/token descriptor; HTTP 200 decodes a bounded redacted token response.
    /// - Throws: Closed invalid-request errors for client mismatch/unpaired merge fields; bounded body/descriptor errors now.
    ///   Execution can fail with OAuth/API/admission/transport errors or indeterminate submitted mutation outcomes.
    public static func authorizationCode(_ authorization: OAuthAuthorizationCode, authentication: OAuthClientAuthentication,
                                         externalAuthType: String? = nil, externalAuthToken: BearerToken? = nil) throws -> Endpoint<OAuthTokenResponse> {
        try makeAuthorizationCode(authorization, authentication: authentication, confidentialMethod: nil,
            externalAuthType: externalAuthType, externalAuthToken: externalAuthToken)
    }

    /// Exchanges a redirect-bound code with an explicit confidential client-authentication method.
    /// - Parameters:
    ///   - authorization: Previously validated single-use result containing the client, redirect and S256 verifier.
    ///   - authentication: Confidential credentials for the same application as the code.
    ///   - method: Basic header or form credentials.
    ///   - externalAuthType: Optional provisional-account merge credential type, paired with the token.
    ///   - externalAuthToken: Optional redacted provisional access token, paired with its type.
    /// - Returns: Unsafe POST descriptor for a bounded token response with one authentication method.
    /// - Throws: `OAuthError.unsupportedClient` for public credentials or a validation error for invalid grant fields or bounds.
    public static func authorizationCodeWithConfidentialMethod(
        _ authorization: OAuthAuthorizationCode, authentication: OAuthClientAuthentication,
        method: OAuthConfidentialClientMethod, externalAuthType: String? = nil, externalAuthToken: BearerToken? = nil
    ) throws -> Endpoint<OAuthTokenResponse> {
        try makeAuthorizationCode(authorization, authentication: authentication, confidentialMethod: method,
            externalAuthType: externalAuthType, externalAuthToken: externalAuthToken)
    }

    /// Shares redirect and merge validation across legacy and explicitly selected methods.
    /// - Parameters:
    ///   - authorization: Validated code result containing the bound identity, redirect and S256 verifier.
    ///   - authentication: Credentials for that application.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the credentials' existing default.
    ///   - externalAuthType: Optional paired provisional merge type.
    ///   - externalAuthToken: Optional paired provisional merge token.
    /// - Returns: The bounded token endpoint.
    /// - Throws: Closed errors for invalid identity, merge fields, authentication or request bounds.
    fileprivate static func makeAuthorizationCode(_ authorization: OAuthAuthorizationCode, authentication: OAuthClientAuthentication,
                                              confidentialMethod: OAuthConfidentialClientMethod?, externalAuthType: String?,
                                              externalAuthToken: BearerToken?) throws -> Endpoint<OAuthTokenResponse> {
        guard authorization.clientID == authentication.clientID,
              (externalAuthType == nil) == (externalAuthToken == nil),
              externalAuthType.map({ !$0.isEmpty && $0.utf8.count <= 128 && $0.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) || $0 == 95 }) }) ?? true
        else { throw OAuthError.invalidRequest }
        var fields = [QueryItem(name: "grant_type", value: "authorization_code"),
            QueryItem(name: "code", value: authorization.code.withUnsafeValue { $0 }),
            QueryItem(name: "redirect_uri", value: authorization.redirectURI.absoluteString),
            QueryItem(name: "code_verifier", value: authorization.pkce.verifier.withUnsafeValue { $0 })]
        if let externalAuthType, let externalAuthToken {
            fields += [QueryItem(name: "external_auth_type", value: externalAuthType),
                QueryItem(name: "external_auth_token", value: externalAuthToken.withUnsafeValue { $0 })]
        }
        return try token(fields: fields, authentication: authentication, confidentialMethod: confidentialMethod)
    }

    /// Exchanges a refresh credential without caching or replaying an ambiguous send.
    /// - Parameters:
    ///   - refreshToken: The current stored refresh token. A successful response can rotate it.
    ///   - authentication: Owning confidential client or configured public client.
    /// - Returns: Unsafe POST /oauth2/token descriptor. Omitted refresh tokens remain nil for store policy.
    /// - Throws: Local size/client/body validation failures now; execution follows shared bounded HTTP policy.
    public static func refresh(_ refreshToken: OAuthRefreshToken, authentication: OAuthClientAuthentication) throws -> Endpoint<OAuthTokenResponse> {
        try makeRefresh(refreshToken, authentication: authentication, confidentialMethod: nil)
    }

    /// Exchanges an owned refresh token with an explicit confidential method.
    /// - Parameters:
    ///   - refreshToken: Current redacted refresh credential, which Discord may rotate.
    ///   - authentication: Confidential credentials for its application.
    ///   - method: Basic header or form credentials.
    /// - Returns: Unsafe token descriptor preserving refresh-token omission in its response.
    /// - Throws: `OAuthError.unsupportedClient` for public credentials or a request validation error.
    public static func refreshWithConfidentialMethod(
        _ refreshToken: OAuthRefreshToken, authentication: OAuthClientAuthentication,
        method: OAuthConfidentialClientMethod) throws -> Endpoint<OAuthTokenResponse> {
        try makeRefresh(refreshToken, authentication: authentication, confidentialMethod: method)
    }

    /// Builds a refresh grant through the shared authentication path.
    /// - Parameters:
    ///   - refreshToken: Current owned refresh token.
    ///   - authentication: Client credentials or identity.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing default.
    /// - Returns: A bounded, unsafe token descriptor.
    /// - Throws: Closed authentication or request validation errors.
    fileprivate static func makeRefresh(_ refreshToken: OAuthRefreshToken, authentication: OAuthClientAuthentication,
                                    confidentialMethod: OAuthConfidentialClientMethod?) throws -> Endpoint<OAuthTokenResponse> {
        try token(fields: [QueryItem(name: "grant_type", value: "refresh_token"),
            QueryItem(name: "refresh_token", value: refreshToken.withUnsafeValue { $0 })],
            authentication: authentication, confidentialMethod: confidentialMethod)
    }

    /// Requests an application bearer using confidential client credentials.
    /// - Parameters:
    ///   - scopes: Nonempty bounded requested scopes; Discord/team restrictions and approval remain server checks.
    ///   - authentication: Must be confidential; public PKCE has no client-credentials grant.
    /// - Returns: Unsafe POST /oauth2/token descriptor; client-credentials responses generally omit a refresh token.
    /// - Throws: `OAuthError.unsupportedClient` for public clients; scope/body/descriptor validation failures now.
    public static func clientCredentials(scopes: Set<String>, authentication: OAuthClientAuthentication) throws -> Endpoint<OAuthTokenResponse> {
        try makeClientCredentials(scopes: scopes, authentication: authentication, confidentialMethod: nil)
    }

    /// Requests an application bearer with an explicit confidential method.
    /// - Parameters:
    ///   - scopes: Nonempty, bounded requested scopes, subject to Discord approval and app eligibility.
    ///   - authentication: Confidential credentials for the requesting application.
    ///   - method: Basic header or form credentials.
    /// - Returns: Unsafe token descriptor with a bounded token response.
    /// - Throws: `OAuthError.unsupportedClient` for public credentials or a request validation error.
    public static func clientCredentialsWithConfidentialMethod(
        scopes: Set<String>, authentication: OAuthClientAuthentication,
        method: OAuthConfidentialClientMethod) throws -> Endpoint<OAuthTokenResponse> {
        try makeClientCredentials(scopes: scopes, authentication: authentication, confidentialMethod: method)
    }

    /// Validates client-credentials eligibility and scopes before building the shared token request.
    /// - Parameters:
    ///   - scopes: Nonempty requested scopes.
    ///   - authentication: Confidential credentials for the requesting application.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing form default.
    /// - Returns: A bounded, unsafe token descriptor.
    /// - Throws: Closed authentication, scope or request validation errors.
    fileprivate static func makeClientCredentials(scopes: Set<String>, authentication: OAuthClientAuthentication,
                                              confidentialMethod: OAuthConfidentialClientMethod?) throws -> Endpoint<OAuthTokenResponse> {
        guard case .confidential = authentication else { throw OAuthError.unsupportedClient }
        try oauthValidateScopes(scopes, allowEmpty: false)
        return try token(fields: [QueryItem(name: "grant_type", value: "client_credentials"),
            QueryItem(name: "scope", value: scopes.sorted().joined(separator: " "))],
            authentication: authentication, confidentialMethod: confidentialMethod)
    }

    /// Revokes an access token and every active token associated with that authorization, per Discord's contract.
    /// - Parameters:
    ///   - accessToken: Access credential to revoke; the response never echoes it.
    ///   - authentication: Owning configured client authentication.
    /// - Returns: Unsafe POST /oauth2/token/revoke accepting documented HTTP 200 empty or empty-object acknowledgement,
    ///   and 204 compatibility. Acknowledgement does not itself erase local secure storage.
    /// - Throws: Local client/body/descriptor errors now; submitted uncertainty requires caller reconciliation.
    public static func revoke(accessToken: BearerToken, authentication: OAuthClientAuthentication) throws -> Endpoint<EmptyResponse> {
        try makeRevocation(accessToken: accessToken, authentication: authentication, confidentialMethod: nil)
    }

    /// Revokes an access token and its authorization with an explicit confidential method.
    /// - Parameters:
    ///   - accessToken: Access credential to revoke.
    ///   - authentication: Confidential credentials for the owning application.
    ///   - method: Basic header or form credentials.
    /// - Returns: Unsafe revocation descriptor accepting the existing bounded acknowledgement variants.
    /// - Throws: `OAuthError.unsupportedClient` for public credentials or a request validation error.
    public static func revokeWithConfidentialMethod(
        accessToken: BearerToken, authentication: OAuthClientAuthentication,
        method: OAuthConfidentialClientMethod) throws -> Endpoint<EmptyResponse> {
        try makeRevocation(accessToken: accessToken, authentication: authentication, confidentialMethod: method)
    }

    /// Supplies the access-token hint to the common revocation request.
    /// - Parameters:
    ///   - accessToken: Access credential to revoke.
    ///   - authentication: Credentials or identity for its application.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing default.
    /// - Returns: Unsafe revocation descriptor.
    /// - Throws: Closed authentication or request validation errors.
    fileprivate static func makeRevocation(accessToken: BearerToken, authentication: OAuthClientAuthentication,
                                   confidentialMethod: OAuthConfidentialClientMethod?) throws -> Endpoint<EmptyResponse> {
        try revocation(token: accessToken.withUnsafeValue { $0 }, hint: "access_token",
            authentication: authentication, confidentialMethod: confidentialMethod)
    }

    /// Revokes a refresh token and its associated authorization tokens.
    /// - Parameters:
    ///   - refreshToken: Refresh credential to revoke.
    ///   - authentication: Owning configured client authentication.
    /// - Returns: The same bounded acknowledgement descriptor as access-token revocation, with refresh_token hint.
    /// - Throws: Local client/body/descriptor errors now; HTTP/API/transport/cancellation failures on execution.
    public static func revoke(refreshToken: OAuthRefreshToken, authentication: OAuthClientAuthentication) throws -> Endpoint<EmptyResponse> {
        try makeRevocation(refreshToken: refreshToken, authentication: authentication, confidentialMethod: nil)
    }

    /// Revokes a refresh token and its authorization with an explicit confidential method.
    /// - Parameters:
    ///   - refreshToken: Refresh credential to revoke.
    ///   - authentication: Confidential credentials for the owning application.
    ///   - method: Basic header or form credentials.
    /// - Returns: Unsafe revocation descriptor accepting the existing bounded acknowledgement variants.
    /// - Throws: `OAuthError.unsupportedClient` for public credentials or a request validation error.
    public static func revokeWithConfidentialMethod(
        refreshToken: OAuthRefreshToken, authentication: OAuthClientAuthentication,
        method: OAuthConfidentialClientMethod) throws -> Endpoint<EmptyResponse> {
        try makeRevocation(refreshToken: refreshToken, authentication: authentication, confidentialMethod: method)
    }

    /// Supplies the refresh-token hint to the common revocation request.
    /// - Parameters:
    ///   - refreshToken: Refresh credential to revoke.
    ///   - authentication: Credentials or identity for its application.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing default.
    /// - Returns: Unsafe revocation descriptor.
    /// - Throws: Closed authentication or request validation errors.
    fileprivate static func makeRevocation(refreshToken: OAuthRefreshToken, authentication: OAuthClientAuthentication,
                                   confidentialMethod: OAuthConfidentialClientMethod?) throws -> Endpoint<EmptyResponse> {
        try revocation(token: refreshToken.withUnsafeValue { $0 }, hint: "refresh_token",
            authentication: authentication, confidentialMethod: confidentialMethod)
    }

    /// Gets the current bearer authorization without retained read reuse.
    /// - Returns: Safe, bearer-authenticated GET /oauth2/@me; HTTP 200 partial application/user snapshot.
    /// - Throws: Descriptor errors now; bearer/API/transport/decode/admission failures at execution.
    public static func currentAuthorization() throws -> Endpoint<OAuthAuthorizationInformation> {
        try Endpoint(method: "GET", path: ["oauth2", "@me"], authentication: .bearer,
            retrySafety: .safe, decode: { try OAuthAuthorizationInformation(data: $0) })
    }

    /// Gets the bot's application through the OAuth reference's documented compatibility route.
    /// - Returns: Safe bot-authenticated GET /oauth2/applications/@me with complete owned Application projection.
    /// - Throws: Descriptor errors now; bot/API/transport/decode/admission failures at execution.
    public static func currentBotApplication() throws -> Endpoint<Application> {
        try Endpoint(method: "GET", path: ["oauth2", "applications", "@me"], authentication: .bot,
            retrySafety: .safe, decode: { try Application(data: $0) })
    }

    /// Builds an unsafe token endpoint with a bounded OAuth token response decoder.
    /// - Parameters:
    ///   - fields: Owned grant fields without client-authentication material.
    ///   - authentication: Application credentials or public identity.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing default.
    /// - Returns: Fixed-origin POST token descriptor without read reuse.
    /// - Throws: Closed authentication or request validation errors.
    private static func token(fields: [QueryItem], authentication: OAuthClientAuthentication,
                              confidentialMethod: OAuthConfidentialClientMethod? = nil) throws -> Endpoint<OAuthTokenResponse> {
        try oauthPost(path: ["oauth2", "token"], fields: fields, authentication: authentication,
            confidentialMethod: confidentialMethod, successStatuses: [200], decode: { try OAuthTokenResponse(data: $0) })
    }

    /// Builds an unsafe revocation endpoint for the selected token type.
    /// - Parameters:
    ///   - token: Raw access or refresh token used only in the form.
    ///   - hint: Closed access_token or refresh_token field value.
    ///   - authentication: Application credentials or public identity.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing default.
    /// - Returns: Fixed-origin descriptor accepting the bounded empty and empty-object acknowledgement variants.
    /// - Throws: Closed authentication or request validation errors. Malformed acknowledgement fails at execution.
    private static func revocation(token: String, hint: String, authentication: OAuthClientAuthentication,
                                   confidentialMethod: OAuthConfidentialClientMethod?) throws -> Endpoint<EmptyResponse> {
        try oauthPost(path: ["oauth2", "token", "revoke"],
            fields: [QueryItem(name: "token", value: token), QueryItem(name: "token_type_hint", value: hint)],
            authentication: authentication, confidentialMethod: confidentialMethod, successStatuses: [200, 204], decode: { data in
                if !data.isEmpty {
                    guard case .object(let value) = try JSONValue.parse(data), value.isEmpty else { throw OAuthError.malformedResponse }
                }
                return try EmptyResponse(data: Data())
            })
    }

    /// Places client authentication once, then builds a bounded OAuth POST without ambient REST credentials.
    /// - Parameters:
    ///   - path: Fixed token or revocation route.
    ///   - fields: Internal grant fields with raw values capped at 8 KiB.
    ///   - authentication: Nonzero application identity and optional backend secret.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing default.
    ///   - successStatuses: Expected HTTP success statuses for this operation.
    ///   - decode: Bounded success response decoder for the operation.
    /// - Returns: Redacted, unsafe descriptor with an encoded form and the selected authentication.
    /// - Throws: Closed errors for conflicting authentication, invalid identities, or exceeded request bounds.
    private static func oauthPost<Response: Sendable>(
        path: [String], fields: [QueryItem], authentication: OAuthClientAuthentication,
        confidentialMethod: OAuthConfidentialClientMethod?, successStatuses: Set<Int>,
        decode: @escaping @Sendable (Data) throws -> Response
    ) throws -> Endpoint<Response> {
        guard authentication.clientID.rawValue != 0,
              fields.allSatisfy({ ($0.value?.utf8.count ?? 0) <= 8_192 }) else { throw OAuthError.invalidRequest }
        let clientID = authentication.clientID.description
        var formFields = fields + [QueryItem(name: "client_id", value: clientID)]
        switch authentication {
        case .publicPKCE:
            guard confidentialMethod == nil else { throw OAuthError.unsupportedClient }
        case .confidential(_, let secret):
            let value = secret.withUnsafeValue { $0 }
            guard value.utf8.count <= 8_192 else { throw OAuthError.invalidRequest }
            if confidentialMethod?.usesBasicHeader == true {
                let credentials = RequestBody.oauthBasicCredentialComponent(clientID) + ":" + RequestBody.oauthBasicCredentialComponent(value)
                let authorization = "Basic " + Data(credentials.utf8).base64EncodedString()
                return try Endpoint(oauthBasicAuthorization: authorization, path: path, successStatuses: successStatuses,
                    formFields: fields, decode: decode)
            }
            formFields.append(QueryItem(name: "client_secret", value: value))
        }
        return try Endpoint(method: "POST", path: path, authentication: .none, successStatuses: successStatuses,
            body: RequestBody.form(formFields, maximumBytes: 65_536), decode: decode)
    }
}

/// Independently adopted OAuth execution through an injected, separately owned REST client.
/// Construction starts no tasks or network I/O. Share HTTP/rate authorities across workers and refresh coordinators
/// across consumers of one authorization; OAuth token exchanges are never eligible read-coalescing operations.
public struct OAuthClient<C: Clock>: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable where C.Duration == Duration {
    private let rest: RESTClient<C>
    private let authentication: OAuthClientAuthentication
    private let confidentialMethod: OAuthConfidentialClientMethod?

    /// Binds OAuth client authentication to an existing bounded HTTP pipeline without taking ownership of it.
    /// - Parameters:
    ///   - rest: REST pipeline with shared IP/egress admission and finite retry budgets. These OAuth
    ///     descriptors suppress any ambient REST bot or bearer authentication.
    ///   - authentication: Confidential form credentials or a client identity for no-secret operations.
    public init(rest: RESTClient<C>, authentication: OAuthClientAuthentication) {
        self.init(rest: rest, authentication: authentication, confidentialMethod: nil)
    }

    /// Binds an explicit confidential method to the ordinary token and revocation operations.
    /// Construction stores credentials without creating a request or starting I/O.
    /// - Parameters:
    ///   - rest: REST pipeline with shared IP/egress admission and finite retry budgets.
    ///   - authentication: Backend-owned confidential credentials.
    ///   - method: Basic header or form credentials for this client's token and revocation requests.
    /// - Returns: A client configured to send the selected confidential method.
    /// - Throws: `OAuthError.unsupportedClient` if `authentication` is public.
    public static func confidential(
        rest: RESTClient<C>, authentication: OAuthClientAuthentication, method: OAuthConfidentialClientMethod
    ) throws -> Self {
        guard case .confidential = authentication else { throw OAuthError.unsupportedClient }
        return Self(rest: rest, authentication: authentication, confidentialMethod: method)
    }

    /// Stores the REST client and already selected OAuth credential mode without sending a request.
    /// - Parameters:
    ///   - rest: Caller-owned REST client.
    ///   - authentication: Bound application identity and optional secret.
    ///   - confidentialMethod: Explicit confidential placement, or nil for the existing default.
    private init(rest: RESTClient<C>, authentication: OAuthClientAuthentication,
                 confidentialMethod: OAuthConfidentialClientMethod?) {
        self.rest = rest
        self.authentication = authentication
        self.confidentialMethod = confidentialMethod
    }

    /// Exchanges one redirect-validated code, optionally merging a provisional account in the same grant.
    /// - Parameters:
    ///   - authorization: Validated single-use code result; copies are not automatically coordinated by this value facade.
    ///   - externalAuthType: Optional documented merge credential-type spelling.
    ///   - externalAuthToken: Optional provisional access token paired with externalAuthType.
    /// - Returns: Bounded redacted token result. Caller or token coordinator owns persistence and expiry.
    /// - Throws: Closed OAuth invalid-grant/failure categories, local validation or safe bounded HTTP errors.
    ///   Ambiguous submitted requests are not blindly retried; 429 server rejection follows the injected finite budget.
    public func exchange(_ authorization: OAuthAuthorizationCode, externalAuthType: String? = nil,
                         externalAuthToken: BearerToken? = nil) async throws -> OAuthTokenResponse {
        try await execute(OAuthEndpoints.makeAuthorizationCode(authorization, authentication: authentication,
            confidentialMethod: confidentialMethod, externalAuthType: externalAuthType, externalAuthToken: externalAuthToken))
    }

    /// Exchanges the current refresh token. Coordinate simultaneous refreshes through OAuthTokenCoordinator.
    /// - Parameter refreshToken: Current redacted refresh credential; successful rotation must persist atomically.
    /// - Returns: New token response, preserving refresh-token omission.
    /// - Throws: `.invalidGrant` only for an explicit OAuth invalid_grant response, plus closed OAuth/HTTP failures.
    public func refresh(refreshToken: OAuthRefreshToken) async throws -> OAuthTokenResponse {
        try await execute(OAuthEndpoints.makeRefresh(refreshToken, authentication: authentication,
            confidentialMethod: confidentialMethod))
    }

    /// Requests an application bearer via the confidential-client credentials grant.
    /// - Parameter scopes: Nonempty, bounded requested scopes, subject to Discord/team approval policy.
    /// - Returns: New application bearer token; no scheduled work or persistence starts.
    /// - Throws: `.unsupportedClient` for public PKCE clients, plus closed OAuth and bounded HTTP failures.
    public func clientCredentials(scopes: Set<String>) async throws -> OAuthTokenResponse {
        try await execute(OAuthEndpoints.makeClientCredentials(scopes: scopes, authentication: authentication,
            confidentialMethod: confidentialMethod))
    }

    /// Revokes the supplied access token and associated authorization tokens remotely.
    /// - Parameter accessToken: Credential to revoke. Local secure-store erasure is a separate caller-owned transaction.
    /// - Throws: Closed OAuth failures and safe bounded HTTP errors; uncertain submitted outcomes require reconciliation.
    public func revoke(accessToken: BearerToken) async throws {
        _ = try await execute(OAuthEndpoints.makeRevocation(accessToken: accessToken, authentication: authentication,
            confidentialMethod: confidentialMethod))
    }

    /// Revokes the supplied refresh token and associated authorization tokens remotely.
    /// - Parameter refreshToken: Credential to revoke; the secure-store owner remains responsible for erasure.
    /// - Throws: Closed OAuth failures and safe bounded HTTP errors; cancellation/transport after submission can be uncertain.
    public func revoke(refreshToken: OAuthRefreshToken) async throws {
        _ = try await execute(OAuthEndpoints.makeRevocation(refreshToken: refreshToken, authentication: authentication,
            confidentialMethod: confidentialMethod))
    }

    /// Maps only recognized OAuth machine error codes; raw descriptions and payloads never escape this facade.
    /// - Parameter endpoint: Bounded OAuth descriptor owning the request's single client-authentication method.
    /// - Returns: Descriptor result after coordinated HTTP execution.
    /// - Throws: Explicit invalidGrant/accessDenied/invalidRequest or fixed authorizationFailed for API errors;
    ///   transport/admission/cancellation/uncertainty errors propagate with their existing safe categories.
    private func execute<Value: Sendable>(_ endpoint: Endpoint<Value>) async throws -> Value {
        return try await DiscordLog.withOperation("oauth.http", event: "oauth.exchange") {
            try await executeOwned(endpoint)
        }
    }

    /// Executes the credential-bearing descriptor within an inherited diagnostic scope.
    /// - Parameter endpoint: Original request whose URL, headers and body remain unlogged.
    /// - Returns: The unchanged coordinated HTTP result.
    /// - Throws: Recognized OAuth or original sanitized execution failures.
    private func executeOwned<Value: Sendable>(_ endpoint: Endpoint<Value>) async throws -> Value {
        let logger = DiscordLog.makeLogger("oauth.http")
        logger.trace("OAuth request started", metadata: ["dk.event": "oauth.request.started"])
        do {
            logger.trace("OAuth coordinated HTTP execution admitted", metadata: ["dk.event": "oauth.request.http.admitted"])
            let response = try await rest.execute(endpoint)
            logger.trace("OAuth response decoded", metadata: ["dk.event": "oauth.request.response.decoded"])
            logger.debug("OAuth request completed", metadata: ["dk.event": "oauth.request.completed"])
            return response
        }
        catch let error as APIResponseError {
            logger.debug("OAuth request rejected", metadata: ["dk.event": "oauth.request.rejected",
                "dk.status": .stringConvertible(error.status)])
            let code = error.withUnsafePayload { value -> String? in
                guard case .object(let fields) = value, case .string(let code) = fields["error"] else { return nil }; return code
            }
            switch code {
            case "invalid_grant" where error.status == 400: throw OAuthError.invalidGrant
            case "access_denied": throw OAuthError.accessDenied
            case "invalid_request": throw OAuthError.invalidRequest
            default: throw OAuthError.authorizationFailed
            }
        } catch {
            if error is CancellationError || Task.isCancelled {
                logger.trace("OAuth request cancelled", metadata: ["dk.event": "oauth.request.cancelled"])
            } else {
                logger.debug("OAuth request failed", metadata: ["dk.event": "oauth.request.failed",
                    "dk.failure": .string("execution")])
            }
            throw error
        }
    }
    /// Conceals the HTTP pipeline and client authentication.
    public var description: String { "OAuthClient(redacted)" }
    /// Conceals the HTTP pipeline and client authentication in debug diagnostics.
    public var debugDescription: String { description }
    /// Prevents recursive diagnostics from traversing injected owners.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}
