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

## Shared foundation

| Path | Purpose |
| --- | --- |
| `README.md`, `CONTRIBUTING.md`, `AGENTS.md`, `COPYRIGHT.md` | Product entry point, contributor workflow, repository instructions and editable attribution policy |
| `Docs/` | Authored project guidance, language references and durable records. Start at the [documentation index](README.md) and follow the [Docs layout](Documentation.md#docs-layout). |
| `Scripts/` | Shared repository tools such as copyright and Knowledge Base utilities. Keep component-only tooling with the component. |
| `.air/project.json`, `.agents/skills/` | Project identity and Air configuration, and the repository's stage skills |
| `.teamcity/` | Versioned build-chain settings that invoke the project's supported build, test and delivery entry points |

Keep the exact spelling of shared paths in links and commands, including
`Docs/` and `Scripts/`. Component paths follow their ecosystem's conventions.
For example, a Swift package may use root `Package.swift`, `Sources/` and
`Tests/`. A standalone TypeScript CLI can use root `package.json`, `src/`
and `tests/`. Use a workspace or additional package when a real build,
dependency or ownership boundary calls for it.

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

## Products with multiple components

Choose boundaries by what the product builds, runs and ships. A consuming
application that owns hosted API or native client components can use these
paths as those components appear.

| Example path | Owner and contents |
| --- | --- |
| `api/` | Server transport adapters. Use one routes directory for one interface or directories such as `api/web/`, `api/native/` and `api/mcp/` for distinct contracts. Adapters validate requests, resolve actors from verified credentials, call application operations and map responses. |
| `apps/<client>/` | Each shipped client, with its framework configuration, build manifest, source, resources and checks. For example, `apps/web/` and `apps/ios/` can use independent toolchains. |
| `contracts/` | Canonical wire schemas, compatibility fixtures and generator inputs when several components consume the same contract. Give the contract an explicit owner and put generated bindings in the consuming component or client package that checks them. |
| `worker/` | One possible composition root for a Worker that mounts API and web routes. Resolve host bindings and wire runtime dependencies here. Source paths, public URLs and deployment units have separate contracts. |
| `deploy/<provider>/` | Versioned provider profiles, provisioning definitions and delivery tooling. Keep staging and production targets explicit, with separate resources and secret bindings as described in [Worker delivery](Cloudflare-Deployment.md). |

For a Cloudflare product, use `deploy/cloudflare/` for Worker profiles. Put a
deployment runner definition owned by the repository in `deploy/teamcity-runner/`
when needed. Keep build-chain definitions in `.teamcity/`.

Keep domain rules and application operations with their own source and tests.
Give adapters and clients narrow interfaces to those operations and contracts.
See [engineering conventions](Engineering.md#shared-operations-and-client-contracts).
Keep schemas and ordered migrations with the persistence component that applies
them. Describe each environment's resource bindings in its deployment profile
while using the same migration source.
Put each component's manifests, configuration, locks, tests and local scripts
within its build-tool boundary. Put workspace configuration and any workspace
lock at the root that owns the dependency graph. Prefer root automation that calls
the same commands developers use locally.

## Examples, fixtures and output

- Put runnable usage samples beside their guide or under `Examples/<name>/`.
  For an independently runnable sample product, give it its own manifest,
  dependencies, setup instructions and checks. Include it in a release or
  workspace only when that membership is intentional.
- Link to third-party reference implementations from the relevant guide.
  When the project needs checked-in upstream code, give it an explicit owner,
  pinned provenance, update instructions and preserved licenses. Follow
  [dependency and submodule guidance](Dependencies.md#source-dependencies-through-git).
- Keep synthetic, reproducible fixtures with the tests or contracts that own
  them. Record provenance and regeneration steps. Give staging smoke data an
  environment-specific owner and cleanup procedure. Keep production records,
  credentials and local runtime state outside Git.
- Keep authored inputs visible and put restorable output in ignored paths.
  Use component-scoped ignores when one tool's output name is another
  component's source directory. For generated files deliberately tracked as
  source, identify the input, generator, owner and regeneration command.
  See [dependency and build guidance](Dependencies.md#what-belongs-in-git).

## Adopt changes in an existing repository

1. Inventory component owners, actual entry points, manifests, workspace roots,
   published contracts, deployment configuration, active work and documentation
   links. Choose a move that solves a concrete maintenance or build problem.
2. Update imports and aliases, workspace membership, test discovery, native
   project references, ignore rules, documentation and CI/delivery working
   directories together. Preserve supported public routes, identities and
   artifact contracts.
3. Verify the supported build and test commands from a clean checkout and
   exercise the affected entry points. Check documentation links and output
   paths. Preview source mappings before changing published documentation
   and verify hosted effects separately where authorized.
