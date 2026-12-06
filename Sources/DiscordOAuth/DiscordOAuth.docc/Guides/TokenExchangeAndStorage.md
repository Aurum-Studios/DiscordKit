[//]: # "File: Sources/DiscordOAuth/DiscordOAuth.docc/Guides/TokenExchangeAndStorage.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Exchanging tokens and coordinating secure storage

Keep confidential authentication on the backend and make refresh replacement atomic.

## Overview

### Use the correct token client

``OAuthClient`` executes code exchange, refresh, client credentials and
revocation through an injected REST client. Confidential clients keep their
secrets on the backend. The existing initializer sends confidential credentials
as form fields. Use `OAuthClient.confidential(rest:authentication:method:)`
with `.clientSecretBasic` when the backend should send HTTP Basic. Basic
places the form-encoded client ID and secret in one Authorization header and
omits both credentials from the form. Select `.clientSecretPost` to send the
credentials as form fields explicitly. See
``OAuthClientAuthentication`` and ``OAuthConfidentialClientMethod`` for the
supported credential and method choices.

This example assumes an injected REST client and backend-owned application
credentials.

```swift
let oauth = try OAuthClient.confidential(
    rest: rest,
    authentication: .confidential(clientID: clientID, secret: clientSecret),
    method: .clientSecretBasic
)
```

Use `OAuthClientAuthentication.publicPKCE(clientID:)` to send the client ID
without a secret. The `confidential` factory requires confidential credentials
and rejects a public PKCE value. Each operation uses one method and leaves
ambient bot and bearer credentials out of the request. An egress identity still
selects outbound-IP admission when the descriptor supplies its own Basic header.

| Operation | Basic or form credentials | Client ID without a secret |
| --- | --- | --- |
| Authorization-code exchange | The exact redirect URI and the matching S256 verifier accompany the code. | Any application can exchange its code with the matching S256 verifier. |
| Refresh | Use the credentials that own the authorization. | Discord requires the application to be configured as a public client. |
| Client credentials | Client authentication is required. | The client rejects this grant before sending a request. |
| Access or refresh token revocation | Discord documents Basic for revocation and advertises Basic and form credentials. | Discord separately advertises `none` for revocation. The client sends the token, its type hint and the application ID. Eligibility for a specific application remains subject to Discord. |

Revoking either token can invalidate the active tokens for the authorization.
The storage owner handles any local erasure. These operations use bounded forms
on Discord's fixed HTTPS API origin. Current-authorization reads use their own
bearer policy.
[Discord OAuth2 methods and grants](https://docs.discord.com/developers/topics/oauth2#shared-resources) ·
[Discord HTTP revocation example](https://docs.discord.com/developers/topics/oauth2#token-revocation-example) ·
[Authorization-server metadata](https://discord.com/.well-known/oauth-authorization-server)

``OAuthEndpoints`` provides the corresponding descriptors. Choose the
`WithConfidentialMethod` factories to select authentication explicitly.
The existing REST policy bounds retries after an explicit 429. A submitted request with an
uncertain outcome needs reconciliation before retrying. Client authentication
never falls back to another method. ``OAuthClient`` maps OAuth failures to
closed categories and omits server descriptions that could reveal codes or
tokens. Executing a descriptor directly through the REST client uses the
redacted REST API error contract, with explicit bounded access to error details.

A response's scopes describe that authorization snapshot. Optional advanced-bot guild/webhook data remains partial and sensitive; it does not create another credential category or prove future membership.

### Inject storage with real transaction semantics

``OAuthTokenStorage`` is required; there is no insecure default persistent store. An implementation must atomically compare generations, validate publisher parent freshness/lineage, replace complete credentials and invalidate children when a root is removed. The backend owns encryption, authorization, durability and finite record/lineage retention.

``OAuthTokenIdentity`` separates application audience from an opaque authorization grant. Use the same grant identity for a publisher lineage and a distinct audience for each child. Avoid using access-token text as a storage key, log label or rate diagnostic.

### Refresh only through explicit access

``OAuthTokenCoordinator`` returns a fresh stored token without I/O or owns one local refresh flight per grant/audience. Defaults cap 128 active identities/mutations, 1,024 aggregate waiters and 128 waiters per identity, with a 30-second refresh skew. No timer starts at construction.

Expiry uses trusted UTC time because tokens persist across process lifetimes. Acquisition time anchors expiry conservatively before network work. Future install times and invalid lifetime/skew fail. Omitted refresh tokens preserve the previous refresh credential; rotations replace complete state atomically.

Generation comparison prevents stale storage replacement but does not coordinate remote token rotation across processes. Distributed deployments also need a single refresh owner or external grant lease. A transient or uncertain refresh retains storage without automatic replay. A definitive invalid grant invalidates local state.

### Preserve rotations when waiters cancel

Each cancelled waiter returns independently. Once a refresh is admitted, it continues even if all waiters cancel so a rotated credential can be persisted. `close` rejects new admission, releases waiters, cancels and joins owned exchanges. Storage/network operations must cooperate with cancellation. Install, revoke and invalidate mutations remain caller-owned and must be awaited before disposing storage.

Publisher child expiry is capped to its original parent's remaining lifetime. A child has no direct refresh; refreshing its parent does not extend an existing child. Re-exchange explicitly for a new child. Root revocation durably removes descendants before the remote attempt, while child revocation uses that child's application credentials.

### Validate races and failures

Test fresh hits, expiry boundaries, one-flight concurrent refresh, rotated/omitted refresh tokens, generation conflicts, parent removal racing child install, transient versus definitive failure, cancelled waiters and close. A deterministic in-memory test store validates protocol behavior; production secure-storage durability and cross-process correctness require their own evidence.
