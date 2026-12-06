<!-- copyright:begin
File: Docs/Resource-Naming.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Hosted resource naming

Use these conventions when allocating new resources. DiscordKit's stable library
key is `discordkit`, with the namespace and aliases in the
[identity contract](Identity.md). The examples use `orbit-editor` and **Orbit
Editor** to illustrate application resources. Apply the relevant conventions
when the project owns that surface.

## Choose the owner, purpose and environment

- Use lowercase ASCII letters, digits and single hyphens for machine names
  where the provider accepts them. Use `<key>-<purpose>` for production and
  `<key>-<purpose>-staging` for staging. Choose a purpose that describes the
  resource's job, such as `library`, `private-assets` or `mail-dead-letter`.
  Label the environment explicitly in configuration and evidence.
- Use `<Product> — <Purpose>` for human-facing labels and append ` — Staging`
  for staging. Include the surface, protocol or role when it distinguishes two
  resources with the same owner. Keep issue keys, dates and branch names in
  task evidence and temporary fixtures.
- For a shared resource, use the owning platform or team's stable service key
  and a capability name. Record the shared owner and consumers. Reuse an
  approved common service when it meets the project's isolation requirements.
- Check the complete name for collisions, allowed characters and length in the
  actual provider account, zone, instance or registry. When the normal name is
  incompatible, reserve and record a stable provider-safe alias. Include its
  suffixes in that check and preserve it through display or repository renames.

## Cloudflare

| Resource | Production example | Staging example |
| --- | --- | --- |
| Application Worker | `orbit-editor` | `orbit-editor-staging` |
| D1 database | `orbit-editor-library` | `orbit-editor-library-staging` |
| R2 bucket | `orbit-editor-private-assets` | `orbit-editor-private-assets-staging` |
| KV namespace | `orbit-editor-sessions` | `orbit-editor-sessions-staging` |
| Queue and dead-letter queue | `orbit-editor-mail`, `orbit-editor-mail-dead-letter` | `orbit-editor-mail-staging`, `orbit-editor-mail-dead-letter-staging` |
| Workflow | `orbit-editor-search-index` | `orbit-editor-search-index-staging` |
| Access application | **Orbit Editor — Web** | **Orbit Editor — Web — Staging** |
| Product-owned Access policy | **Orbit Editor — Web — Allow Readers** | **Orbit Editor — Web — Allow Testers — Staging** |
| Deployment token label | `orbit-editor-cloudflare-release` | `orbit-editor-cloudflare-release-staging` |

Use just the two application Workers. Web, API and other application entry
points route within the Worker for their environment. Configure deployment
profiles to resolve to the exact names in the inventory. With Wrangler named
environments, check the effective Worker name before deploy because selecting
an environment can add a suffix. Check R2 bucket names against R2's own rules.
[Worker deployment](Cloudflare-Deployment.md) ·
[Wrangler environments](https://developers.cloudflare.com/workers/wrangler/environments/) ·
[R2 bucket names](https://developers.cloudflare.com/r2/buckets/create-buckets/)

Use the approved product domain for the public web origin. Prefer
`staging.<approved-product-domain>` for staging and `docs.<approved-product-domain>`
for hosted documentation. Route a separate `api.<approved-product-domain>` only
when warranted by the product contract. Give restricted documentation its own
Access application when applicable, such as **Orbit Editor — Docs**, on the
exact documentation host. Record the approved DNS zone and exact host for each
surface, including when documentation uses a different approved zone from the
application. Keep the docs host and assets outside staging.
[Documentation publication](Publishing-Documentation.md#publish-the-handbook-and-generated-reference)

Keep code bindings stable across environments, such as `DB`, `PRIVATE_ASSETS`
and `MAIL_QUEUE`. Bind them to the intended resources by the identifiers the
provider requires. Record the Worker name in its Cloudflare account, data
resource IDs where assigned, exact routes, and Access application IDs and
audience tags in their distinct fields. Name a dedicated Access identity
provider by product, surface and protocol, such as **Orbit Editor — Web — SAML
— Staging**, when a separate provider is needed.
[Wrangler bindings](https://developers.cloudflare.com/workers/wrangler/configuration/)

## Authentik

| Resource | Production example | Staging example |
| --- | --- | --- |
| Application label and slug | **Orbit Editor — Web**, `orbit-editor-web` | **Orbit Editor — Web — Staging**, `orbit-editor-web-staging` |
| SAML provider label | **Orbit Editor — Web — SAML** | **Orbit Editor — Web — SAML — Staging** |
| OIDC provider label and chosen client ID | **Orbit Editor — Native — OIDC**, `orbit-editor-native` | **Orbit Editor — Native — OIDC — Staging**, `orbit-editor-native-staging` |
| Project-owned group | `orbit-editor-readers` | `orbit-editor-testers-staging` |
| Project-owned policy | `orbit-editor-allow-readers` | `orbit-editor-allow-testers-staging` |

Use surface keys such as `web`, `native` and `docs` where the product has
distinct authentication registrations. Give an additional client or policy a
purpose such as `introspection` or `allow-operators`. Name dedicated flows,
certificate labels and claim mappings by their product, surface and function,
such as **Orbit Editor — Web — SAML Signing — Staging**. Use project-owned
groups or policy bindings to scope access for the shared `staging-a`, `staging-b`
and `staging-operator` identities. Preserve existing shared flows, groups and
providers with their shared owner and check their consumers before changes.

Use the shared Aurum Accounts flows for first-party registrations.

| Registration | Production authentication flow | Staging authentication flow | Authorization flow |
| --- | --- | --- | --- |
| Browser SAML | `default-authentication-flow` | `staging-browser-authentication` | `default-provider-authorization-implicit-consent` |
| Public native OIDC | `production-native-authentication` | `staging-native-authentication` | `default-provider-authorization-explicit-consent` |

Bind a project-owned access group to each application for its environment.
For public native OIDC, use policy engine **All** with that group, the shared
`Aurum Native OIDC - Require S256 PKCE` policy, and any project-specific gate
required for enrollment or rollout. Set the shared policy binding's failure
result to false. Keep the registration's issuer, redirect URIs, scopes and
signing trust specific to its provider.

Verify allowed and denied users through signed-in authorization with a fresh
session and with an existing Aurum Accounts session. For native clients, verify
that missing or invalid S256 PKCE yields no authorization code in either case.

Record the application slug and provider ID separately from their display
labels. Record the configured OIDC client ID, issuer, audience and exact
redirect URIs and scopes, or the SAML entity IDs, metadata and assertion
consumer service (ACS) URLs, as applicable.
Authentik uses application slugs in launch links and in OIDC discovery paths.
Check dependent integrations before changing a slug, a client registration,
access policies, signing trust or identity linkage.
[Authentik applications](https://docs.goauthentik.io/add-secure-apps/applications/manage_apps/) ·
[Authentik OAuth2 and OIDC](https://docs.goauthentik.io/add-secure-apps/providers/oauth2/)

## Delivery and repository services

| Resource | Convention and example |
| --- | --- |
| TeamCity project and builds | Use the product display name for the project. Use `Role — Specific Task` for build labels, such as **Release — Cloudflare Staging**. Keep build configuration IDs stable, for example `CloudflareStagingRelease`. |
| Credentials and service accounts | Include the owning key, provider or service, permitted action and staging suffix if applicable. Examples include `orbit-editor-cloudflare-verify-staging` and `orbit-editor-deploy`. Use the provider's issued reference for lookup and retain its actual scope separately. |
| Shared runner, agent pool or tunnel | Name it for its owning service and capability. Use a stable host or instance suffix when operators need to distinguish interchangeable instances. Record per-project principals and their permitted destinations. |
| Git hosting and YouTrack | Use the approved Git owner and a lowercase hyphenated repository name. Record the Git repository separately from the stable company key and the confirmed YouTrack project key, such as `ORB`. Use the verified tracker key in issue and task records. |

Use product-owned deployment configuration, such as `deploy/<provider>/`,
alongside the [TeamCity build naming guide](Continuous-Integration.md#name-teamcity-jobs-by-purpose).
Where a provider issues an opaque ID or credentials reference, use it as issued.

## Record and adopt names

Before provisioning, reconcile the proposed name against current resources in
the authorized provider account. Record owner, purpose, environment, actual
name or label, stable provider ID or reference, and dependent bindings, routes
or trust configuration as applicable. Keep identifiers and ownership metadata
with the appropriate project configuration or approved restricted inventory.
Keep secret values in the approved secret store. After authorized setup, read
back the resources and verify their configured consumers.

When adopting an existing project, record its deployed names and aliases first.
Check whether automation, including Authentik blueprints, resolves a label by
name. Coordinate any such selector changes with the label change and verify
that the same objects, permissions and bindings remain in use.
Treat changes to deployed Worker or storage names, hostnames, application slugs
and protocol IDs as reviewed migrations. Apply the same review to persistent
state identifiers such as Durable Object classes. Include dependency updates,
data and identity continuity, validation and rollback. Retain the previous
resource for its agreed recovery window and verify that consumers have moved
before retiring it. See **Reserve, validate and adopt** in the company identity
guide for allocation and compatibility decisions. [Service connections](Service-Connections.md)

## DiscordKit inventory

| Surface | Name or identifier used by DiscordKit |
| --- | --- |
| Source and GitHub releases | `Aurum-Studios/DiscordKit` with its established checkout URL and release asset names. [Release tooling](ReleaseTooling.md#manual-github-releases) |
| YouTrack issues and Knowledge Base | Project display name **DiscordKit**, canonical issue key `DKIT`, and Overview article `DKIT-A-1`. Historical `DISCORDKIT` lookups resolve to the same project. [DiscordKit Overview](https://issues.aurum-studios.com/articles/DKIT-A-1/DiscordKit-Overview) |
| TeamCity project and certification | Project **DiscordKit**, external ID `DiscordKit`, with certification configuration ID `DiscordKit_Certification`. [TeamCity setup](TeamCitySetup.md#import-the-teamcity-project) |
| R2 build artifacts | The optional private bucket is `discordkit-builds`. Its TeamCity storage feature ID is `DiscordKitPrivateArtifacts`, and its selector feature ID is `DiscordKitActiveArtifacts`. [Storage configuration](TeamCitySetup.md#configure-r2-artifact-storage) |
| Release publishing credentials | The project uses its assigned TeamCity GitHub App connection ID and a build-scoped token. Use TeamCity secure references for optional read credentials. [Release connection](TeamCitySetup.md#enable-github-release-publishing) |

The Git and storage entries describe the identifiers used by the repository
configuration. Verify the active settings, credentials and resource ownership
in the host before relying on them for a delivery.
