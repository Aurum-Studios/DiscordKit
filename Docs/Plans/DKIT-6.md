<!-- copyright:begin
File: Docs/Plans/DKIT-6.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-6 · Align OAuth token client authentication with Discord discovery

## Identity and approval

[DKIT-6](https://issues.aurum-studios.com/issue/DKIT-6) is a DiscordKit feature in
[the DiscordKit repository](https://github.com/Aurum-Studios/DiscordKit).
Run `20261206T142235Z` uses workspace key `DKIT6` and planning ref and
relative checkout path `plan/DKIT6`. The advertised default, remote `main`,
local `origin/main` and local `main` agreed on
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The planning coordinator
verified the issue in Backlog at the YouTrack revision displayed as
2026-12-06 02:04:06 and verified its transition to Planning. No prior DKIT-6
run, phase ref or checkout was found in the repository's task records,
Git-common receipts, refs or worktree inventory.

Approval is pending. The [run state](../Tasks/DKIT-6/20261206T142235Z/STATE.md)
and [evidence](../Tasks/DKIT-6/20261206T142235Z/EVIDENCE.md) identify the records
needed to approve and resume this plan.

## Problem and baseline

- [OAuthClient.swift](../../Sources/DiscordOAuth/OAuthClient.swift) exposes
  `OAuthClientAuthentication.confidential(clientID:secret:)` and
  `.publicPKCE(clientID:)`. The ordinary façade methods for code exchange,
  refresh, client credentials and both revocation overloads delegate to the
  corresponding public `OAuthEndpoints` factories and execute through
  `RESTClient`. The common form builder always sends `client_id` and adds
  `client_secret` for confidential clients. There is no Basic selection.
- Redirect exchange already binds client ID, exact redirect URI and the S256
  verifier from an `OAuthAuthorizationFlow` result. It validates optional
  provisional-merge fields as a pair. No-secret refresh and both no-secret
  revocations already send only the client ID alongside operation fields.
  Client credentials rejects `.publicPKCE` before I/O. Discord enforces
  app configuration. The library has no Developer Portal configuration lookup.
- [Endpoint.swift](../../Sources/DiscordHTTP/Endpoint.swift) rejects arbitrary
  Authorization and Proxy-Authorization headers case-insensitively. It builds
  versioned URLs on `https://discord.com` and ignores the REST client's bot or
  bearer credential for these `.none` endpoints.
  [RESTClient.swift](../../Sources/DiscordHTTP/RESTClient.swift) uses that
  policy for outbound-IP global admission when an egress identity is supplied.
  OAuth writes use bounded form requests, unsafe submission and no read reuse.
  Explicit 429 rejection takes the existing bounded retry path. Ambiguous
  submitted mutations and unsafe server failures have no automatic replay.
- [OAuthApp](../../Examples/OAuthApp/README.md) illustrates redirect ownership
  and feeds a validated result to the standard OAuth path in a real host.
  [DiscordKit's umbrella source](../../Sources/DiscordKit/DiscordKit.swift) exposes an OAuth
  façade alias. [ActivityHost](../../Examples/ActivityHost) calls a separate
  confidential Activity code exchange without a redirect URI.
  [Device authorization](../../Sources/DiscordOAuth/OAuthDeviceAuthorization.swift)
  and [partner device merge](../../Sources/DiscordGameServices/PartnerAccounts.swift)
  have independent confidential form paths.
  [OAuthTokenCoordinator](../../Sources/DiscordOAuth/TokenCoordinator.swift)
  owns rotation through injected operations. Keep those separate behaviors and
  the OAuth bearer/bot read descriptors in their existing contracts.
- [DKIT-12](DKIT-12.md) already covers token response scopes, including omitted
  installation scopes and empty scope strings. Preserve its fixtures and
  response semantics. The OAuth and HTTP source and focused test inputs match
  the integrated DKIT-12 tree. The [baseline evidence](../Tasks/DKIT-6/20261206T142235Z/EVIDENCE.md)
  records which checks were read and which were run during this stage.

Discord describes Basic, form credentials and client-ID-only requests on the
token endpoint. Its code-exchange rule applies to any application with the
matching S256 verifier. The public-client portal requirement applies to
no-secret refresh. Both discovery documents advertise the token methods.
The authorization-server document separately advertises the same methods for
revocation, and Discord's HTTP revocation example explicitly demonstrates
Basic. Verified on December 6, 2026 UTC.
[OAuth2 methods and grants](https://docs.discord.com/developers/topics/oauth2#shared-resources) ·
[HTTP revocation](https://docs.discord.com/developers/topics/oauth2#token-revocation-example) ·
[OpenID discovery](https://discord.com/.well-known/openid-configuration) ·
[Authorization-server metadata](https://discord.com/.well-known/oauth-authorization-server) ·
[Pinned documentation change](https://github.com/discord/discord-api-docs/commit/4e63fb63bd49c9a309f532a2f4958d898629060f)

## Acceptance criteria

| ID | Observable result and verification |
| --- | --- |
| AC-01 | Callers can explicitly select `client_secret_basic` on the usual `OAuthClient` and the corresponding direct factories for redirect exchange, refresh and client credentials. Existing Swift declarations, enum cases and default `client_secret_post` wire behavior pass compatibility and scripted regressions. |
| AC-02 | Each wire request uses exactly one client-authentication method. Basic sends one Authorization header and zero client authentication fields in the form. Post sends exactly one ID and one secret in the form with no Authorization header. The no-secret mode sends one form client ID and no secret or header. Fixtures cover RFC encoding, existing body bounds, bounded Basic metadata, fixed origin, ambient REST credentials, and invalid mode or input combinations with zero sends. |
| AC-03 | Redirect exchange in each mode preserves the validated client, redirect and S256 proof. No-secret refresh keeps its documented portal requirement and existing wire shape. No-secret client credentials fails before I/O. Tests and the grant matrix establish these distinctions without a portal lookup or new configuration flag. |
| AC-04 | Both revocation overloads support Basic using the independently evidenced revocation contract, preserve the existing form and client-ID-only shapes, and preserve token hints, acknowledgement decoding and caller-owned local erasure. Fixtures cover access/refresh hints and the existing 200 empty/empty-object and 204 variants. Public HTTP revocation eligibility stays qualified by the available evidence. |
| AC-05 | Credential and submission boundaries hold end to end. Synthetic raw, escaped and Base64 secrets and other grant material stay out of ordinary diagnostics, reflected values and surfaced error details. The existing REST path preserves egress admission, cancellation, bounded explicit 429 handling and single-send uncertainty without switching authentication. |
| AC-06 | Source API docs, guides, examples and parity records agree on the verified matrix and compatibility. Relevant public symbols are discoverable in rendered DocC. The review handoff records exact-candidate offline validation, environment and limits. |

## Ordered phases

### Phase 1 · Add explicit authentication to the standard OAuth path

**Entry.** Exact plan approval and confirmed base. Reuse the pinned Swift 6.4
SwiftPM package, current Foundation encoding tools, typed secrets, HTTP policy
and injected transport. Capture a focused offline baseline against the pinned
base before making behavior changes when resource admission permits it.

**Owned work.** `Sources/DiscordOAuth/OAuthClient.swift`,
`Sources/DiscordHTTP/Endpoint.swift` and the existing form encoder in
`Sources/DiscordHTTP/RequestBody.swift` if reused. Add implementation and wire
fixtures in `Tests/DiscordOAuthTests/OAuthClientTests.swift` and focused
`Tests/DiscordHTTPTests` cases for the descriptor boundary.

- Add a closed confidential method selector exposed as an additive value type
  with static Basic and post choices. Supply explicitly labelled overloads for
  the existing façade initializer and the five standard descriptor factories.
  Retain the exact legacy declarations and their default dispatch. An explicit
  confidential selector paired with `.publicPKCE` fails locally with a closed
  OAuth error. A single internal selection builds either the header or the
  correct body authentication fields. Never retry a rejected method using a
  different method. Ordinary code exchange keeps S256 for every selection.
- Form-encode the application ID and secret independently, join with one literal
  colon, then apply standard padded Base64 and a `Basic ` prefix. Reuse the
  existing component encoder without changing current form output. Keep the
  current nonzero ID, 8 KiB raw secret/field and 64 KiB form bounds. Bound the
  encoded header before descriptor admission since escape and Base64 expansion
  can exceed the NIO default 32 KiB aggregate header budget. Use a 24 KiB local
  combined name/value cap for the Basic field. Exercise the largest generated
  value that fits and the first over the cap. Retain the selected transport's
  framing and aggregate limits.
  [RFC 6749 client authentication](https://www.rfc-editor.org/rfc/rfc6749#section-2.3.1)
- Use a narrowly scoped package-only OAuth Basic binding in the HTTP descriptor
  for the versioned Discord POST token and revoke routes. Confine injection to
  wire construction, retain the public reserved-header checks, and reject
  conflicting auth/path credential or read/replay configurations. Keep
  `AuthenticationPolicy.none` for ambient credentials and existing IP-global
  admission. Count the header name/value bytes in the descriptor's applicable
  limits and queue reservation. Do not include Basic data in the public additional
  headers, rate identities, cache keys, URLs, errors or logs. Reviewed Foundation
  and NIO transport implementations already decline redirects. Preserve that
  boundary and the existing adapter contract.
- Add an offline table through the real façade and `ScriptedHTTPTransport`.
  Verify request count, exact case-insensitive header count and value, decoded
  form field multiplicity and exact encoding for synthetic punctuation and
  multibyte secret input, POST path and content type. Check ambient bot and bearer
  suppression, header override rejection, invalid selector pairing, invalid ID,
  size limits, client mismatch and merge pairing with zero sends. Exercise both
  revocations across the three methods. Extend existing synthetic diagnostics
  and submission tests to cover Basic on an unsafe request, a known rejection,
  pre-send cancellation and submitted uncertainty. Keep Activity, device,
  partner merge and token coordination regressions covered.

**Documentation.** Update Swift DocC comments for every affected symbol,
including helpers, tests, metadata accounting and operation errors. Record the
meaning of the existing `.publicPKCE` spelling for each supported operation.
Update the client, authentication and endpoint DocC contracts with the new API
so the source and reference agree at the Phase 1 commit.

**Exit.** AC-01 through AC-05 have focused passing results with recorded test
counts and commit. The public header guard, S256 binding and legacy bytes are
verified. Existing caller signatures and source behavior outside these methods
remain compatible. Check the actual API delta again in Phase 2.

### Phase 2 · Align the adoption contract and seal validation

**Entry.** Phase 1 committed and focused fixtures passing on its exact revision.

**Owned work.** Update [the OAuth guide](../OAuth.md), affected [setup](../Setup.md)
and [OAuthApp adoption](../../Examples/OAuthApp/README.md), and [the OAuth DocC
catalog](../../Sources/DiscordOAuth/DiscordOAuth.docc). Update the client,
authentication and endpoint references, the token exchange guide and any affected
umbrella topics or tutorial snippets. Show one Basic opt-in with backend-owned
credentials, existing default form usage and no-secret S256 usage. State separate
refresh and revocation conditions. Preserve existing example behavior where it
illustrates the default. Type-check changed snippets and keep paired DocC example
listings synchronized if their sources change.

Update the [parity evidence](../Parity/README.md) for `manual.9.AuthorizationFlow`,
`manual.9.TokenGrants` and `manual.9.TokenRevocation` with the reviewed source
pins and fixture links. Reconcile only relevant discovery or fingerprint rows,
keep historical source receipts and IDs, and run the established generation and
inventory checks. Record implemented behavior and evidence in the applicable
[roadmap](../Roadmap.md), [verification record](../Verification.md) and
[changelog draft](../Changelog-Draft.md).

**Validation.** Run the matrix below and record exact revision, environment,
checks and outcomes in the run evidence. Compare fresh base and candidate public
symbol snapshots, and run the maintained release API comparisons. Treat the
new API as an additive minor change. Keep published baselines intact. Validate
DocC references, rendered topics and Swift examples. Record discovery and
offline evidence separately from live eligibility.

**Exit.** AC-06 is complete and AC-01 through AC-05 remain covered on the sealed
candidate. Reconcile all required check results and any genuine baseline limits.
Commit the documentation and evidence. Prepare the exact candidate and base for
independent review under the repository workflow. Integration and hosted delivery
have their own authorization gates.

## Validation matrix

| Check | Procedure and evidence |
| --- | --- |
| Focused Swift contracts | Run the suite selector below and record actual suite and case counts. DKIT-12 found that an anchored selector silently selected zero cases. |
| Package and adoption | Run the configured `swift build --force-resolved-versions` and `swift test --force-resolved-versions`. Compile `swift build --package-path Examples/OAuthApp --force-resolved-versions` and type-check changed snippets. Retain an unchanged Activity or device caller in regression coverage. |
| API compatibility | Use `Tools/ci/emit_symbol_graphs.py` and `Tools/DiscordKitTools/scripts/api_baseline.py snapshot/check` with fresh, matching macOS base and candidate graphs. Compare to the current maintained release baselines per [release validation](../Release/README.md) at the CI-configured root candidate version 0.20.0. Inspect changed symbols for removals, signature changes and unintended additions. |
| Parity and documentation | Run `DiscordKitTools inventory validate`, `generate --check`, `parity check` and `documentation audit` via the pinned SwiftPM tooling package with `--repository .`. Validate examples with `python3 Tools/ci/documentation_examples.py`, verify curated guide links with `python3 Scripts/youtrack_knowledge_base.py verify --root .`, and build the strict DocC archive with `python3 Tools/ci/build_documentation_site.py --archive-only --jobs 1`. Inspect the rendered client, authentication, endpoint and token guide pages and their topic links. If graph generation fails after emission, verify complete exact-candidate graph inputs before any reuse and record the limitation. |
| Repository checks | Run `python3 -m unittest discover -s Tools/ci`, `node --test Browser/DiscordActivityBridge/*.test.mjs`, `python3 Scripts/sync_copyright.py` and `git diff --check`. Inspect the scoped staged and committed diff. |
| Hosted qualification | The configured TeamCity Offline certification chain covers Linux x64, macOS ARM64 and Apple SDK compilation for the exact candidate when authorized. Record hosted receipts separately from local Swift, public metadata and live Discord behavior. |

```sh
swift test --force-resolved-versions --filter 'OAuthClientTests|OAuthAuthorizationFlowTests|ActivityOAuthExchangeTests|OAuthDeviceAuthorizationTests|TokenCoordinatorTests|PartnerAccountTests|HTTPContractTests|PathCredentialTests|RESTLoggingTests'
```

## Compatibility, resources and open evidence

No package, deployment, credential store or data migration is needed. Existing
callers keep their authentication mode until they explicitly opt in. The
versioned API URLs stay pinned. The discovery documents supply contract evidence
for the implementation and adoption guides. Activity, device, SDK/RPC and
partner-specific eligibility stay with their existing contracts.

The general revocation reference gives a Basic HTTP example. Discovery separately
advertises `none`, and the existing Swift no-secret wire behavior is covered
offline. The Social SDK's public-revocation instructions apply to its own SDK
path. The approved plan can proceed with synthetic fixtures without assuming
that all applications or providers accept no-secret HTTP revocation.
[Social SDK public revocation](https://docs.discord.com/developers/discord-social-sdk/development-guides/account-linking-with-discord#revoking-access-tokens-for-public-clients)

The planning pass used no product build allocation. Before implementation,
remeasure the shared filesystem and active build roots against the
[cache budget](../Dependencies.md#cache-budgets-and-cleanup). The planning
observation was 315 GiB filesystem free, a 213 MiB shared SwiftPM cache and no
checkout build directory. Other compiler activity was visible. The implementation
coordinator owns one isolated mutable SwiftPM scratch root for the active variant
and one DocC output, serializes heavy work within the admitted aggregate budget,
and removes owned disposable output after retaining compact evidence. Use the
compatible locked shared dependency cache and record peak estimates and remaining
allocations before starting.
