<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-oauth-client-authentication.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# OAuth token and revocation client authentication

DKIT-6 adds an explicit HTTP Basic choice through `OAuthClient.confidential`
and named descriptor factories. Confidential form credentials remain the
default. The existing initializer and factory names preserve Swift function
type inference.

## Reviewed contract

On December 6, 2026 UTC, the reviewed OpenID discovery listed Basic, form,
and no-secret token authentication with S256. Authorization-server metadata
separately advertised those three methods for token and revocation, and
listed authorization code, refresh token and client credentials as the
supported grants. The general OAuth2 reference allows a no-secret code exchange
for any app with the matching S256 verifier. It requires public-client
configuration for no-secret refresh and authentication for client credentials.
The HTTP revocation example independently demonstrates Basic with the token
and optional token-type hint in the form.
[OAuth2 reference](https://docs.discord.com/developers/topics/oauth2#shared-resources) ·
[Revocation example](https://docs.discord.com/developers/topics/oauth2#token-revocation-example) ·
[Upstream documentation change](https://github.com/discord/discord-api-docs/commit/4e63fb63bd49c9a309f532a2f4958d898629060f)

| Source | SHA-256 of reviewed bytes |
| --- | --- |
| [OpenID discovery](https://discord.com/.well-known/openid-configuration) | `cbc6adf95a70292fba56db160ecbd3b1848120cc2cb1866ce91f4939ffc87fa5` |
| [Authorization-server metadata](https://discord.com/.well-known/oauth-authorization-server) | `d8ced2fd12936a4703e146f1637be018de3b78fa867a28be636c8ad7fc11a461` |
| [Pinned written OAuth2 source](https://github.com/discord/discord-api-docs/blob/bb6484953b729f0ce67e80caa5509e9ec25796ae/developers/topics/oauth2.mdx) | `b5d32f7ac8a25735f7cda23af09c127197a2edc59fe70d9017b0952943cdbb3e` |

The source hashes supplement the existing [December 6 review](2026-12-06-upstream-review.md)
and the [historical OAuth fingerprint record](../oauth-game-commerce-current-sources.json).
The exact dates when the upstream behaviors were enabled remain unknown.

## Wire behavior and evidence

Basic sends one Authorization header with individually form-encoded ID and
secret, a literal colon, and standard Base64. Basic credential serialization
escapes tilde as `%7E` and preserves asterisk. The request form contains only
the selected grant or revocation fields. Form auth supplies both client
credentials in the body. The no-secret mode supplies only the client ID
alongside those fields. Redirect exchange binds the same application,
redirect and verifier in all cases. Revocation preserves access and refresh
token hints and the bounded acknowledgement variants. The local store owner
handles erasure. When egress is configured, OAuth requests use the outbound-IP
global budget even when the descriptor supplies a Basic header.
[OAuth adoption and grant matrix](../../OAuth.md#token-operations-and-request-policy)

The scripted façade and HTTP descriptor fixtures cover method exclusivity,
credential redaction and representation, request bounds, and retained
unsafe-submission behavior. A separate consumer fixture exercises inference
for the existing initializer and factory references. Live portal, public HTTP
revocation and Social SDK qualification remain pending.
[OAuth fixtures](../../../Tests/DiscordOAuthTests/OAuthClientTests.swift) ·
[Swift consumer fixture](../../../Tests/DiscordOAuthTests/OAuthPublicCompatibilityTests.swift) ·
[HTTP fixtures](../../../Tests/DiscordHTTPTests/HTTPContractTests.swift) ·
[Run evidence](../../Tasks/DKIT-6/20261206T142235Z/EVIDENCE.md)
