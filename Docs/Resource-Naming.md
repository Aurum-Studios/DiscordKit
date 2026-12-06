<!-- copyright:begin
File: Docs/Resource-Naming.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Hosted resource naming

Use this guide when naming DiscordKit resources or updating the configuration
that references them. The stable library key is `discordkit`. Its namespace
and ecosystem aliases are recorded in the [identity contract](Identity.md).

## Name new resources

- Use lowercase ASCII letters, digits and single hyphens where the provider
  accepts them. Use `discordkit-<purpose>` for a production resource and
  `discordkit-<purpose>-staging` for its staging counterpart when both exist.
  Name the role explicitly, such as `discordkit-builds` for build storage.
- Use **DiscordKit — Purpose** for human-facing resource labels and append
  **— Staging** for staging. In TeamCity, use **Role — Specific Task** for job
  labels and keep provider-facing configuration, pipeline and job IDs stable.
  [TeamCity job naming](Continuous-Integration.md#name-teamcity-jobs-by-purpose)
- For a shared agent, pool or service, use its owning platform's name. For a
  credential label, capture the owner, provider, permitted action and
  environment when applicable. Keep any provider-issued ID or secure reference
  in its original format.

Check character, case and length rules and look for collisions in the target
account before creating a resource. Keep aliases stable through project display
name or repository changes.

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

## Change an existing identifier

Record the current owner, purpose, environment, actual name, provider ID,
dependent bindings and any affected artifact consumers before editing settings.
Check whether automation matches the display label, including merge checks
and release promotion. Keep provider change receipts and secure values in
their approved locations. If a change affects a published package, storage
location or service identity, review compatibility and rollback, then verify
retained artifacts and continuing consumers after the authorized change.
