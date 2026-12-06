<!-- copyright:begin
File: Docs/Repository-Layout.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Repository layout

Use this guide to place source, tests and tooling in the package that owns them.
The root SwiftPM package is the consumer entry point. Each nested package owns
its manifest, dependencies, sources, tests and any lockfile for its resolved
graph. Follow the existing path casing in commands and links.

## Package boundaries

| Path | What belongs there |
| --- | --- |
| [Root manifest](../Package.swift), [Sources](../Sources), [Tests](../Tests) | The supported Swift library products, their target sources and DocC catalogs, and the corresponding test targets. Shared test doubles live in [DiscordTestSupport](../Tests/DiscordTestSupport), an internal test target. |
| [Packages/DiscordDSLMacros](../Packages/DiscordDSLMacros/README.md) | Optional authoring macros, their compiler plugin and its pinned SwiftSyntax dependency. The package consumes the root command DSL. |
| [Packages/DiscordDSLExtensions](../Packages/DiscordDSLExtensions/README.md) | Independent command and bot extension products that exercise downstream module composition through public products. |
| [Browser/DiscordActivityBridge](../Browser/DiscordActivityBridge/README.md) | A private JavaScript package with direct ES module entry points for browser Activity transport. Its tests use the built-in Node runner. |
| [Examples](../Examples) | Independently buildable SwiftPM consumers, each with a manifest, selected public products and instructions. ActivityHost also owns its example web assets. |
| [Tests/Fixtures](../Tests/Fixtures) | Synthetic compile and platform probe consumers with their own manifests. Test-target data fixtures remain with the tests that load them. |
| [Tools](../Tools) | Development and qualification packages, dependency and API audits, benchmarks, and [CI drivers](../Tools/ci). The [artifact SDK adapter](../Tools/ci/artifact-sdk/README.md) owns its separate npm graph. |

Use a Swift target when a new library boundary can share the root graph and
toolchain. Introduce an independent package for an actual dependency, compiler,
execution or ownership boundary. Keep the dependency direction from nested
authoring packages, examples, fixtures and tools toward the root library. The
[architecture guide](Architecture.md#product-boundaries) explains the existing
runtime dependencies and the [product list](../README.md#available-products)
maps them to consumer choices.

Enroll each new shipped package or runnable example in the
[release audit policy](../Tools/DiscordKitTools/release-policy.json) and the
appropriate [TeamCity certification lane](CI.md#certification-chain). Update
the [reviewed scheduling inventory](../Tools/ci/scheduling-policy.v1.json) for
any new required checks. For an opt-in qualification tool, record its
prerequisites, invocation and coverage scope in the owning package's README.

## Source, build and delivery ownership

- Keep dependency requirements in their owning manifest and exact resolutions in
  the checked-in lockfiles for reproducible validation. Keep generated scratch,
  native build output, fetched sources and npm installations in ignored
  locations. [Dependency policy](Dependencies.md#requirements-resolved-pins-and-provenance)
- Keep compiler plugins, probes, benchmark harnesses and documentation generation
  out of the public runtime graph. DiscordKit's portable codec and protocol code
  is Swift. Pinned upstream Swift Crypto and NIOSSL can compile bundled native
  sources for their selected targets. Keep those upstream symbols and notices
  with their original owners. Development interoperability and codec reference
  builds use explicitly provisioned external sources.
  [Native dependency policy](Dependencies.md#production-adapter-addition) ·
  [DAVE reference tool](../Tools/DAVEInterop/README.md)
- Keep reusable repository utilities in [Scripts](../Scripts), product CI entry
  points in [Tools/ci](../Tools/ci), and versioned build orchestration in
  [.teamcity](../.teamcity). [CI chain](CI.md#certification-chain)
- Keep the relative paths that consumer manifests use inside source archives.
  A layout change can affect package path dependencies, imports, fixture
  discovery, DocC source mappings, CI working directories and release assets.
  Check all of them together before adopting a move.
  [Release assets and graph checks](ReleaseTooling.md)

Start at the [documentation index](README.md) for the handbook and workflow
records. To verify a package-boundary change, use the [Swift profile](Languages/swift.md#discordkit-package-validation)
and exercise the affected consumer from the same directory layout shipped in
the source archive.
