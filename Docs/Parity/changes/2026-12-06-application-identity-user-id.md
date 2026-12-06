<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-application-identity-user-id.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Application Identity lookup user IDs

Discord's current Application Identity object requires the Discord snowflake
`user_id`. The by-user and by-external-account lookups both return an ordered
`identities` list. The optional `provider_id` can be omitted when absent or
empty. The documentation revision adds `user_id` to the object table.
Both GETs use the owning application's bot token. The selected or matched user
must have granted `application_identities.write` to that application through
OAuth2.
[Discord resource](https://docs.discord.com/developers/resources/application-identity-profile#application-identity-object) ·
[Upstream change](https://github.com/discord/discord-api-docs/commit/6b99f0fe91fb1f4fa83e78b7d81bc0e42120730a)

## Compatibility

DiscordKit retains the public `ApplicationIdentity.userID: Field<UserID>`
projection. The returned snowflake is available as `.value`. Older responses
that omit the field continue to decode with `.absent`. An invalid supplied
ID, including null or JSON numbers, fails the entire lookup response.
An empty array is a successful lookup with zero records.

When resolving an external user, read the returned `userID` and handle
absence. The provider-issued account ID remains opaque, including leading
zeroes, and the by-user request ID stays separate from the response. A lookup
can supply data for an explicit deletion request. The write still requires
a selected Discord user ID, an exact provider key and authorization checked
by Discord. [Lookup guide](../../SocialGame.md#identity-keys-and-complete-statistics-replacement)

## Review and fixtures

The dated upstream review pins the current source at
`bb6484953b729f0ce67e80caa5509e9ec25796ae` with SHA-256
`bd2c487b0dc94b5de8b4f317284559d1abeaa4cf65ea734b628ccd721ff35ad4`.
The earlier discovery snapshot retains its original source and field
membership. [Reviewed source refresh](../reviewed-source-refresh-2026-12-06.json) ·
[Upstream maintenance sources](../../Release/sources/2026-12-06-upstream-review.json)

The model fixtures cover current and legacy records plus invalid Discord
IDs. Both typed HTTP lookups exercise present and absent `provider_id`, empty
lists, ordered records and malformed IDs. The Social scripted transport
exercises both GETs and the separate, explicitly invoked deletion call.
[Model fixtures](../../../Tests/DiscordModelsTests/ApplicationIdentityProfileTests.swift) ·
[HTTP fixtures](../../../Tests/DiscordHTTPTests/ApplicationIdentityEndpointTests.swift) ·
[Social fixtures](../../../Tests/DiscordSocialTests/SocialHTTPProviderTests.swift)

These fixtures establish the local decoding and request contract. Live
Discord and native-platform qualification remain separate.
[DKIT-7](https://issues.aurum-studios.com/issue/DKIT-7) ·
[Coverage guide](../coverage.md)
