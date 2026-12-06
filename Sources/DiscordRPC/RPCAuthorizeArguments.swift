// File: Sources/DiscordRPC/RPCAuthorizeArguments.swift
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com

import DiscordCore

/// Wire representation of a nonnull Desktop RPC OAuth scope selection.
/// Use `Field<RPCAuthorizeScope>` to express omission or explicit null.
public enum RPCAuthorizeScope: Sendable {
    /// Nonempty scope tokens separated by single ASCII spaces.
    /// Each token excludes Unicode whitespace scalars.
    case string(String)
    /// Nonempty ordered list of individual scope tokens.
    case array([String])

    /// Preserves the caller's scope representation and token order in the request.
    fileprivate var argument: JSONValue {
        switch self {
        case .string(let value): .string(value)
        case .array(let values): .array(values.map(JSONValue.string))
        }
    }
}

/// Optional Desktop RPC AUTHORIZE arguments, with redacted diagnostic output.
/// Construction stores the requested presence and values. The request factory validates
/// the options together with the selected scopes before any transport activity.
public struct RPCAuthorizeOptions: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    /// Authorization response mode. Discord defaults omitted or null values to `code`.
    public let responseType: Field<String>
    /// Caller-generated, canonical unpadded base64url SHA-256 challenge used with the PKCE method.
    public let codeChallenge: Field<String>
    /// Explicit `S256` method when a challenge is provided.
    public let codeChallengeMethod: Field<String>
    /// Caller-owned OAuth state carried as an opaque string.
    public let state: Field<String>
    /// Existing-consent handling, either `consent` or `none` when specified.
    public let prompt: Field<String>
    /// Opaque OAuth request nonce. The RPC client generates its own frame correlation nonce.
    public let nonce: Field<String>
    /// Optional one-time RPC token. The request rejects it with the effective `messages.read` scope.
    public let rpcToken: String?
    /// Optional nonempty guest-account name.
    public let username: String?

    /// Stores Desktop authorization options for validation by the request factory.
    /// - Parameters:
    ///   - responseType: Absent, null, or the explicit authorization-code mode `code`.
    ///   - codeChallenge: Absent, null, or a canonical 43-character S256 challenge paired with its method.
    ///   - codeChallengeMethod: Absent, null, or `S256` paired with its challenge.
    ///   - state: Absent, null, or opaque state managed by the caller.
    ///   - prompt: Absent, null, `consent`, or `none`.
    ///   - nonce: Absent, null, or an opaque OAuth argument nonce.
    ///   - rpcToken: Nonempty one-time token or nil to omit the argument.
    ///   - username: Nonempty guest-account name or nil to omit the argument.
    public init(responseType: Field<String> = .absent,
                codeChallenge: Field<String> = .absent,
                codeChallengeMethod: Field<String> = .absent,
                state: Field<String> = .absent,
                prompt: Field<String> = .absent,
                nonce: Field<String> = .absent,
                rpcToken: String? = nil,
                username: String? = nil) {
        self.responseType = responseType
        self.codeChallenge = codeChallenge
        self.codeChallengeMethod = codeChallengeMethod
        self.state = state
        self.prompt = prompt
        self.nonce = nonce
        self.rpcToken = rpcToken
        self.username = username
    }

    /// Conceals OAuth values and guest-account data in interpolation and collections.
    public var description: String { "RPCAuthorizeOptions(redacted)" }
    /// Uses the same redaction for debugging-oriented diagnostics.
    public var debugDescription: String { description }
    /// Prevents reflection from traversing the stored option values.
    public var customMirror: Mirror { Mirror(self, children: ["redacted": true]) }
}

extension RPCRequest {
    /// Creates a Desktop RPC AUTHORIZE request using the canonical `scope` key.
    ///
    /// The desktop client controls approval and granted scopes. The caller owns the
    /// PKCE verifier, authorization-code exchange, and credential storage.
    /// - Parameters:
    ///   - clientID: Exact nonzero OAuth application snowflake.
    ///   - scope: Omit the key, send null for no requested scopes, or provide a string or array.
    ///   - options: OAuth and guest options. Absent values are omitted and supported nulls are preserved.
    /// - Returns: A redacted request descriptor whose response carries an authorization code.
    /// - Throws: Sanitized `RPCCatalogError.invalidArguments` for an invalid application ID, scope or option.
    ///   Argument serialization can also throw `JSONValueError` when a JSON limit is exceeded.
    public static func authorizeWithScope(clientID: ApplicationID,
                                          scope: Field<RPCAuthorizeScope> = .absent,
                                          options: RPCAuthorizeOptions = .init()) throws -> Self {
        var arguments: [String: JSONValue] = ["client_id": .string(clientID.description)]
        arguments["scope"] = rpcAuthorizeArgument(scope) { $0.argument }
        arguments["response_type"] = rpcAuthorizeArgument(options.responseType, JSONValue.string)
        arguments["code_challenge"] = rpcAuthorizeArgument(options.codeChallenge, JSONValue.string)
        arguments["code_challenge_method"] = rpcAuthorizeArgument(options.codeChallengeMethod, JSONValue.string)
        arguments["state"] = rpcAuthorizeArgument(options.state, JSONValue.string)
        arguments["prompt"] = rpcAuthorizeArgument(options.prompt, JSONValue.string)
        arguments["nonce"] = rpcAuthorizeArgument(options.nonce, JSONValue.string)
        arguments["rpc_token"] = options.rpcToken.map(JSONValue.string)
        arguments["username"] = options.username.map(JSONValue.string)
        return try Self(command: .authorize, arguments: arguments)
    }
}

/// Maps a presence-aware option to a dictionary value without collapsing JSON null.
/// - Parameters:
///   - field: Value presence as caller-supplied absence, null, or payload.
///   - encode: Converts the payload to its exact JSON representation.
/// - Returns: Nil to omit a field, JSON null, or an encoded value.
private func rpcAuthorizeArgument<Value>(_ field: Field<Value>, _ encode: (Value) -> JSONValue) -> JSONValue? {
    switch field {
    case .absent: nil
    case .null: .null
    case .value(let value): encode(value)
    }
}

/// Validates known AUTHORIZE fields without rewriting their wire representation.
/// - Parameter object: Complete argument object already checked against the caller's JSON bounds.
/// - Throws: Catalog errors normalized by the request validator without exposing field values.
func rpcValidateAuthorizeArguments(_ object: RPCObject) throws {
    let _: ApplicationID = try object.id("client_id")
    let scope = try rpcRequestedScopes(object.fields["scope"])
    let scopes = try rpcRequestedScopes(object.fields["scopes"])
    let requestedScopes = scopes ?? scope ?? []
    guard !requestedScopes.contains("bot") else { throw RPCCatalogError.invalidArguments }
    if let token = object.fields["rpc_token"] {
        guard !(try RPCObject.string(token)).isEmpty, !requestedScopes.contains("messages.read")
        else { throw RPCCatalogError.invalidArguments }
    }
    if let username = object.fields["username"], try RPCObject.string(username).isEmpty {
        throw RPCCatalogError.invalidArguments
    }

    if let responseType = try rpcAuthorizeOptionalString(object.fields["response_type"]), responseType != "code" {
        throw RPCCatalogError.invalidArguments
    }
    if let prompt = try rpcAuthorizeOptionalString(object.fields["prompt"]), prompt != "consent", prompt != "none" {
        throw RPCCatalogError.invalidArguments
    }
    _ = try rpcAuthorizeOptionalString(object.fields["state"])
    _ = try rpcAuthorizeOptionalString(object.fields["nonce"])

    let challenge = try rpcAuthorizeOptionalString(object.fields["code_challenge"])
    let method = try rpcAuthorizeOptionalString(object.fields["code_challenge_method"])
    if challenge != nil || method != nil {
        guard let challenge, method == "S256", rpcIsCanonicalS256Challenge(challenge)
        else { throw RPCCatalogError.invalidArguments }
    }
}

/// Reads a supplied scope form for validation and effective-scope checks only.
/// String forms reject whitespace by scalar. Arrays keep their original character-based validation.
/// - Parameter field: One of the two raw scope aliases, possibly absent or null.
/// - Returns: Ordered tokens, or nil if the alias has no value.
/// - Throws: A catalog error for a malformed form, empty token or whitespace within a token.
private func rpcRequestedScopes(_ field: JSONValue?) throws -> [String]? {
    let tokens: [String]
    let hasWhitespace: (String) -> Bool
    switch field {
    case nil, .some(.null): return nil
    case .some(.string(let value)):
        tokens = value.utf8.split(separator: 32, omittingEmptySubsequences: false)
            .map { String(decoding: $0, as: UTF8.self) }
        hasWhitespace = { $0.unicodeScalars.contains { $0.properties.isWhitespace } }
    case .some(.array(let values)):
        tokens = try values.map(RPCObject.string)
        hasWhitespace = { $0.contains(where: \.isWhitespace) }
    default: throw RPCCatalogError.invalidArguments
    }
    guard !tokens.isEmpty, tokens.allSatisfy({ !$0.isEmpty && !hasWhitespace($0) })
    else { throw RPCCatalogError.invalidArguments }
    return tokens
}

/// Reads a nullable OAuth argument for validation while leaving its raw presence intact.
/// - Parameter field: Optional JSON argument presence.
/// - Returns: The supplied string or nil for absence or explicit null.
/// - Throws: A catalog error when a nonnull value has the wrong type.
private func rpcAuthorizeOptionalString(_ field: JSONValue?) throws -> String? {
    guard let field, field != .null else { return nil }
    return try RPCObject.string(field)
}

/// Validates the canonical, unpadded base64url representation of a 32-byte digest.
/// - Parameter challenge: Caller-supplied S256 challenge to validate without changing its wire value.
/// - Returns: Whether the challenge uses 43 base64url characters with zero unused bits in the final character.
private func rpcIsCanonicalS256Challenge(_ challenge: String) -> Bool {
    let bytes = challenge.utf8
    // A 256-bit digest uses four bits of the final sextet. Its alphabet index must be a multiple of four.
    guard bytes.count == 43, let last = bytes.last, "AEIMQUYcgkosw048".utf8.contains(last) else { return false }
    return bytes.allSatisfy(rpcIsBase64URL)
}

/// Checks one ASCII byte of an unpadded base64url PKCE challenge.
/// - Parameter byte: A byte from the UTF-8 representation of the challenge.
/// - Returns: Whether the byte is a letter, digit, hyphen or underscore.
private func rpcIsBase64URL(_ byte: UInt8) -> Bool {
    switch byte {
    case 65...90, 97...122, 48...57, 45, 95: true
    default: false
    }
}
