[//]: # "File: Sources/DiscordGameServices/DiscordGameServices.docc/Guides/BackendAccountLinking.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Backend account provisioning and publisher linking

Bind approved account operations to an authenticated external identity and backend-held credentials.

## Overview

### Provision only the intended account

``PartnerAccountEndpoints`` describes published bot-created and externally proven provisional account flows. The host must authenticate its game/external user before selecting the opaque account key. A provisional account is a limited identity, not an implicit full Discord account or proof of every user consent.

```swift
import DiscordGameServices

let endpoint = try PartnerAccountEndpoints.provisionalBot(
    externalUserID: "synthetic-game-account-42",
    preferredGlobalName: "Player")
// Execute using the owning application's authorized backend bot REST client.
```

Constructing this synthetic descriptor performs no I/O. Provider keys remain exact strings and must not be parsed as snowflakes. Externally proven flows use fresh configured provider proof plus confidential client credentials on the backend. A proof token is not interchangeable with the external account key.

``PartnerTokenResponse`` and secret wrappers redact ordinary diagnostics. Unsafe field access deliberately exposes sensitive data; retain it only through authorized storage/adapter boundaries. Reauthenticate explicitly using the original documented method when provisional credentials expire. Do not invent an OAuth refresh grant for a provisional account.

### Link and unmerge deliberately

Code-based account linking uses the validated OAuth flow and explicit paired external proof. Console/device merge uses the published confidential exchange. The backend authenticates both the host session and intended account association before initiating migration.

For standard OAuth account linking, revoke the game's Discord authorization and clear the game's link and stored credentials when a user unlinks. Deleting only the local link leaves the Discord authorization active. If the Discord account was merged with a provisional account, use the documented unmerge flow for that identity. Unmerge invalidates access and refresh tokens and sessions upstream. See Discord's [OAuth unlinking guide](https://docs.discord.com/developers/discord-social-sdk/development-guides/unlinking-accounts#always-revoke-tokens-when-unlinking).

A successful OAuth revocation response acknowledges the request even when the submitted token was already invalid. A successful backend unmerge response yields a bounded ``PartnerAccountAcknowledgement``. After an ambiguous transport failure, the server outcome can remain unknown. Discord handles relationship migration asynchronously. An acknowledgement provides neither a replacement account nor migration status.

The app owns local grant invalidation and session cleanup. Constructing an unmerge descriptor leaves local storage untouched. After an observed deauthorization, invalidate the affected stored grant and fence stale sessions. The `APPLICATION_DEAUTHORIZED` webhook and an `invalid_grant` response on refresh are authorization signals. Refresh can also return `invalid_grant` for expired or invalid credentials. Handle invalid credentials locally and use the applicable documented account flow to recover. These signals provide no relationship migration result or ban classification. See Discord's [out-of-band unmerge guide](https://docs.discord.com/developers/discord-social-sdk/development-guides/provisional-accounts/unmerging-accounts#out-of-band-unmerge) and [refresh failure guidance](https://docs.discord.com/developers/discord-social-sdk/development-guides/account-linking-with-discord#when-refresh-fails).

Post-create native-only naming, public-client provisional creation/unmerge and other unpublished native contracts are not synthesized from guessed endpoints. Require the approved published wire contract or a separate supported integration before exposing those actions in a product.

### Relationship effects of deauthorization

Permanent deauthorization clears this game's relationships from the original Discord account. When a previously merged account unmerges, Discord creates a new provisional account with a new user ID. Game friends and incoming and outgoing game friend requests can move to it asynchronously when the counterpart's Discord account still authorizes the same game with `sdk.social_layer` or `sdk.social_layer_presence`. Blocks and game relationship limits can prevent a transfer.

Discord deletes any game relationships that do not transfer after permanent deauthorization. Ordinary Discord friendships on the original account remain intact. When a temporary ban causes an unmerge, game relationships that cannot transfer stay on the original account. Design the relink flow without assuming it will restore deleted game friendships or requests. See Discord's [unmerge migration guide](https://docs.discord.com/developers/discord-social-sdk/development-guides/provisional-accounts/unmerging-accounts#data-migration-during-unmerging) and [deauthorization announcement](https://docs.discord.com/developers/change-log#game-deauthorization-removes-game-relationships).

### Retain publisher lineage

Publisher child exchange requires the approved parent/child relationship and appropriate confidential credentials. Child credentials have another application audience and no direct refresh. Their expiry is capped to the original parent's remaining grant; refreshing the parent does not silently extend existing children.

Use DiscordOAuth's storage/coordinator contracts for atomic lineage checks and root invalidation. Removing a root must invalidate descendants durably. Publisher hierarchy changes and migrations can affect account data beyond a token, so the backend must coordinate its actual application state and external access configuration.

### Preserve uncertain outcomes

All account mutations are unsafe after uncertain submission. A network failure can occur after provisioning or migration began; reconcile using documented state instead of resubmitting automatically. Bound requests, retry budgets, store work and host sessions independently.

Use scripted REST peers and synthetic proof tokens to test credential category, exact opaque keys, malformed responses, redaction, 429 behavior, account-already-linked errors, cancellation and indeterminate submission. These tests do not establish approved publisher access or live migration qualification.
