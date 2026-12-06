<!-- copyright:begin
File: Docs/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Documentation

## Adoption and reference

- [DiscordKit setup](Setup.md), [available products](../README.md#available-products), and the [DocC catalogs](../Sources/DiscordKit/DiscordKit.docc/TableOfContents.md) cover adoption and API usage.
- [Architecture](Architecture.md) describes the library's products and dependency boundaries.
- [Roadmap](Roadmap.md) separates planned work from completed capabilities.

## Repository and engineering

- [Repository layout](Repository-Layout.md) describes component ownership, package boundaries, and the location of sources and tooling.
- [Engineering conventions](Engineering.md) describe component boundaries, state authority, explicit resource lifetimes, bounded measured work and structured diagnostics.
- [Editable copyright](../COPYRIGHT.md) defines the notice fields, tracked-file synchronization, central coverage and independent licensing.
- [Company identity](Identity.md) defines company-wide namespace allocation, stable keys, UUIDs and language-safe identifiers.
- [Hosted resource naming](Resource-Naming.md) covers provider labels, stable identifiers and compatibility when adopting names.
- [Documentation standards](Documentation.md) define Markdown, symbol contracts at every visibility, guides, examples and completion checks across the project.
- [Language guidance](Languages/README.md) routes selected language and framework conventions.
- [Dependencies and build variants](Dependencies.md) explains project ignore templates, exact pins, source submodules, compatible cache reuse and aggregate disk budgets/owned cleanup for concurrent agents.

## Validation and delivery

- [DiscordKit CI](CI.md), [service setup](TeamCitySetup.md), and [releases](ReleaseTooling.md) cover the project’s validation and delivery.
- [TeamCity build chains and parallel testing](Continuous-Integration.md) defines ordered platform/build/test phases with independent jobs, unique work partitions, bounded workers, artifact provenance and required aggregate gates.
- [Testing](Testing.md) describes real checks and evidence requirements.
- [Verification](Verification.md) records what has actually been established.
- [Release validation](Release/README.md) indexes API compatibility and release evidence.
- [Documentation publication](Publishing-Documentation.md) explains article ownership, audience review, exact candidate validation and DocC archives.
- [Changelog draft](Changelog-Draft.md) accumulates user-visible changes before release.

## Plans and workflow

- [Repository plans](Plans/README.md) routes the initialization baseline and issue plans.
- [Air operating contract](Air-Workflow/contract.md) routes named stages and tracker work.
- [Branches, worktrees and stage handoffs](Air-Workflow/worktree-lifecycle.md) defines one issue lineage, per-stage closure, safe checkout release, retained resources and preservation of the standard checkout.
- [YouTrack project template](YouTrack/README.md) supplies reusable project settings, native-template setup, issue/handoff text and a launch checklist.
- [Automatic YouTrack setup](YouTrack/Automatic-Setup.md) configures a supplied empty project's fields/defaults and optional board, records verified mapping and explains recovery.
- [YouTrack Knowledge Base](YouTrack/Knowledge-Base.md) describes the curated project guide inventory, repeatable connector sync, and issue-linked task articles.
- [Task records](Tasks/README.md) preserve plans, state, acceptance criteria and validation receipts.

Add architecture, setup, configuration, privacy, operations and troubleshooting guides as those concerns are implemented. Link new guides here or through a relevant section index. Keep examples reproducible and explain supported behavior and limits. Follow the documentation standards and selected language profiles for API documentation tools and conventions.
