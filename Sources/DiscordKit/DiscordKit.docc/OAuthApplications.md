[//]: # "File: Sources/DiscordKit/DiscordKit.docc/OAuthApplications.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Inject an OAuth host and token owner

Keep consent, browser lifecycle and transactional secure storage explicit.

```sh
swift build --package-path Examples/OAuthApp
```

The [OAuthApp consumer](https://github.com/CarsonAurum/DiscordKit/tree/main/Examples/OAuthApp)
builds an idle authorization flow with state, issuer and S256 PKCE binding.
It opens no browser, logs no authorization URL, sends no request and selects no
Gateway, Client, Cache, Commands or concrete network adapter.

Replace synthetic IDs and redirects with your registered application. Bind the
flow to the authenticated user session; an OS browser callback is input to validate,
not proof of account authority. Inject OAuthBrowserAdapter and transactional secure
storage with atomic generation replacement and publisher-child invalidation.
Keep confidential secrets on the backend. Use `publicPKCE` to exchange a matching
S256 code without a secret. No-secret refresh requires a configured public
client. A confidential backend can select HTTP Basic for ordinary token and
revocation requests through `OAuthClient.confidential(rest:authentication:method:)`.
Explicit bounded device polling belongs to the confidential backend.

Share the relevant REST/application authorities. Cancel browser sessions and
await token-owner shutdown as required by your composition. Secure storage and
real OS authentication UI have separate qualification gates. See the
[OAuth contract](https://github.com/CarsonAurum/DiscordKit/blob/main/Docs/OAuth.md).
