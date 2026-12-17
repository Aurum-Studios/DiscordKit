[//]: # "File: Sources/DiscordKit/DiscordKit.docc/BuildingDocumentation.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Build and maintain the documentation

Generate independent product archives and a combined library archive with strict DocC diagnostics.

## Overview

### Build locally

Use the swift.org Swift 6.4.2 toolchain pinned by CI and its accompanying DocC. From a
cold checkout or source export with no root or nested `.build`, run the complete
local archive command:

```sh
python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
```

Before each fresh root, macro and extension graph emission, the helper runs a
bounded native `swift build --build-tests` with committed dependency pins. This
prepares SwiftPM's `PackageTests` module without executing tests or assuming a
warm build. It then normalizes public graphs into each package's
`.build/out/symbolgraph`, explicitly requests extension-block symbols for
foreign namespaces, checks curation and the 32 source-backed example listings,
and converts each public module with warnings as errors. The umbrella resolves
cross-product links against the converted archives. DocC merges them into
`.build/DiscordKitLibrary.doccarchive` with one library navigator. A selected
`--jobs` count is bounded by actual host capacity. The local `--skip-symbol-graphs`
mode requires already restored valid graphs and never falls back to a build;
sealed CI inputs retain their separate exact-source checks.

Open the merged archive in Xcode, or preview the umbrella catalog with the installed DocC command and the appropriate symbol graphs.

### Build the full library archive

The TeamCity certification chain retains the archive parts. Follow the [download and reconstruction steps](https://github.com/Aurum-Studios/DiscordKit/blob/main/Docs/CI.md#documentation), then open `DiscordKitLibrary.doccarchive` in Xcode. The macOS documentation job merges same-chain runtime, macro and DSL extension conversions from the macOS core test configuration, which verifies the source revision, toolchain and checkout path before using the compiled graphs.

The cold command above produces `.build/DiscordKitLibrary.doccarchive`; open
that archive in Xcode. For another local build, choose a fresh output path
because archive-only mode refuses to replace an existing archive:

```sh
python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2 \
  --output .build/DiscordKitLibrary-review.doccarchive
```

The static preview includes direct article and symbol routes and a root
redirect to the library landing page. To generate it, omit `--archive-only`
and set `--hosting-base-path ""` to serve `.build/documentation-site` from the
root path. The maintained project guides live in the YouTrack Knowledge Base.

### Documentation layout

Each product has a catalog alongside its Swift source. The module page curates authored guides and an APIReference article. Reference pages extend the matching symbols and group initializers, cases, properties, methods, nested types and other members while retaining inline declaration documentation. Source comments describe precise parameter, error, concurrency and ownership contracts; guides explain how the pieces compose.

The umbrella catalog contains the package contents, learning paths, application recipes, operational guides, tutorial contents and twelve tutorials. Tutorial code resources mirror the independent examples and selected extension-library source. They use text resource suffixes to keep displayed manifest/example listings separate from compiled target source.

### Update a public API

1. Update the declaration's documentation and meaningful tests with its implementation.
2. Emit fresh public symbol graphs on the same platform/toolchain scope.
3. Run `python3 Tools/ci/curate_docc.py --write` and review the type/member curation diff.
4. Update the relevant task guide, tutorial or example for changed behavior.
5. Run `python3 Tools/ci/documentation_examples.py --write` when example code changes, then review its displayed snapshots.
6. Run the nonwriting checks and strict conversion again.

Reference generation uses compiler-produced ownership/member relationships and unambiguous symbol links. It never fetches upstream documentation or executes during a consumer build. Platform-specific public declarations require graphs from that platform; a macOS-generated reference inventory cannot establish the availability of a conditionally compiled Windows or Android API.

After changing the CI toolchain, emit fresh graphs with that same compiler and rerun curation with `--write` for the root, macro and extension packages. Compiler changes can expose additional public API even when source declarations are unchanged. For example, Swift 6.4.1 includes the public `@TaskLocal` projections `$configuration`, `$context` and `$loggerFactory` in `DiscordLog`'s graph; these provide the scoped `withValue` API and belong in its reference navigation. Review the generated diff, then run the nonwriting checks and strict conversion again.

### Validate content as well as syntax

```sh
python3 -m unittest discover -s Tools/ci -p 'test_*.py'
swift run --package-path Tools/DiscordKitTools DiscordKitTools documentation audit --repository .
python3 Tools/DiscordKitTools/scripts/release_check.py graph --repository .
```

Build each affected independent example, run its offline tests, and inspect representative rendered articles, tutorial listings and type pages. DocC validates syntax, resources and symbol links; it does not typecheck arbitrary fenced snippets or prove semantic completeness. Documentation coverage and source-comment presence are separate checks from live-service, device, platform and cryptographic qualification.

See the [DocC documentation](https://www.swift.org/documentation/docc) for authoring directives and the [repository validation guide](https://github.com/Aurum-Studios/DiscordKit/blob/main/Docs/CI.md) for the broader pipeline.
