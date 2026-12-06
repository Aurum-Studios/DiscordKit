<!-- copyright:begin
File: Docs/Languages/swift.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Swift guidance

Apply this profile to Swift targets. Preserve the repository's supported platforms,
toolchain, frameworks and dependency choices; selection does not configure checks.

## Company identity

- Apply the `aurum-studios.com` / `com.aurum-studios` allocation in generated
  `Docs/Identity.md`; consult `identity.identifiers` before configuring targets.
  Keep the immutable namespace key separate from display names and Air slugs.
- Use the recorded Swift module spelling, for example
  `Com_AurumStudios_Projects_P_orbit_editor`, and the exact Apple bundle prefix
  `com.aurum-studios.projects.orbit-editor`. Modules and bundle IDs have different
  syntax; retain key boundaries rather than deleting hyphens. Allocate each
  product, target/module, test module, app extension, resource and documentation
  bundle under its owner, with collision-checked flat module aliases for components.
  Use the [established DiscordKit aliases](../Identity.md#discordkit-ecosystem-names)
  for existing modules and products.
- Shared libraries retain independent `com.aurum-studios.libraries.<key>`
  allocations across consumers and repositories. Verify SwiftPM product, package
  and registry identities separately; changing an exported module name affects
  ABI. Objective-C runtime names and exported C symbols need their own prefixes.
- Validate final IDs, platform-required prefixes, case rules and suffix lengths;
  reserve actual aliases before publication. Preserve third-party module names
  and deployed/signing identities until an explicit migration. Generation does
  not verify publisher rights or provision identifiers.
  [Apple bundle IDs](https://developer.apple.com/documentation/bundleresources/information-property-list/cfbundleidentifier),
  [Swift module identity](https://github.com/swiftlang/swift/blob/main/docs/Modules.md).

## Preferred tools and dependencies

Use applicable preferences for suitable new choices. Preserve explicit instructions
and established project choices; surface material conflicts. Entries do not install
tools or dependencies, clone repositories or authorize migrations.

### Toolchain and package management

- Use [Swift Package Manager](https://www.swift.org/documentation/package-manager/)
  for new Swift libraries, executables and shared modules, and for dependencies in
  Apple applications. Retain Xcode projects/schemes where application packaging,
  signing or platform resources require them; SwiftPM does not replace those tasks.
- Start new projects with Swift **6.4**, `// swift-tools-version: 6.4` and Swift 6
  language mode (`swiftLanguageModes: [.v6]` when set explicitly in Package.swift).
  The tools version is a minimum manifest/toolchain requirement, not a compiler
  patch pin. Record the exact compiler/Xcode version used locally and in CI.
- Keep this baseline current with the latest stable Swift and compatible stable
  Xcode. Check the [official releases](https://www.swift.org/download/) and
  [Xcode compatibility table](https://developer.apple.com/xcode/system-requirements)
  during setup and upgrades. As verified on 2026-11-08, Swift 6.4.2 is the stable
  patch supplied by Xcode 27.2; see its
  [release announcement](https://forums.swift.org/t/announcing-swift-6-4-2/90337).
  Review and update the preset, manifest, compiler pins, CI, SwiftLint and DocC
  together after build/test/documentation checks. Betas and snapshots require an
  explicit project decision; preserve older established support until a reviewed
  upgrade. Avoid floating `latest` in reproducible CI.
- Prefer stable semantic-version requirements for package dependencies, limited
  to products actually used by a target. Review changes to Package.resolved;
  commit application/executable resolution and follow the repository's explicit
  library lockfile policy. Do not replace existing pins as a side effect of setup.

### SwiftLint

- Install and configure [SwiftLint](https://github.com/realm/SwiftLint) for every
  new Swift project, including libraries. On macOS, `brew install swiftlint` is
  the preferred simple installation; use the upstream portable binary or documented
  [SwiftLintPlugins](https://github.com/SimplyDanny/SwiftLintPlugins) integration
  when the project needs another supported route. Pin a tested release in CI and
  document local installation/version selection. It is a development tool, not a
  library runtime dependency. Configure the actual lint command during setup.
- Start from the [commented swiftlint.yml](swift/swiftlint.yml). Copy it from
  this profile's `swift` directory to the Swift component root as `swiftlint.yml`,
  customize it, and always pass `--config swiftlint.yml`. Alternatively adopt
  the conventional `.swiftlint.yml` name deliberately and update all invocations.
  Keep test and example sources in scope; exclude generated/vendor output only.
- Run `swiftlint version`, then
  `swiftlint rules --config swiftlint.yml --enabled --verbose` to inspect the
  resolved options, and
  `swiftlint lint --config swiftlint.yml --strict --force-exclude` for linting.
  Keep normal per-file/progress output enabled. `lint` has no `--verbose` flag;
  verbose configuration output belongs to `rules`. The supplied configuration
  retains default rules, enables explicit opt-in rules and fails on warnings.
- Validate the configuration against the pinned release before upgrading.
  Prefer explicit, reviewed rule lists to enabling every new rule automatically.
  Review corrections before applying them; do not silently baseline violations.
  Compiler-backed analyzer rules require a clean compiler log and a separate
  `swiftlint analyze` command; ordinary lint does not run them.

### Preferred Swift packages

Prefer Apple-maintained or official Swift project packages for applicable new
dependencies. Package names below identify upstream repositories; import/product
names can differ. Verify the selected release's products, toolchain requirements
and platform support before adding it. Use only the products needed by the target.

| Upstream package | Preferred use and constraints |
| --- | --- |
| [apple/swift-log](https://github.com/apple/swift-log) | Structured logging through `Logging`; reusable libraries accept/use the logging API and leave backend/bootstrap selection to the application. |
| [apple/swift-crypto](https://github.com/apple/swift-crypto) | Supported cross-platform cryptographic primitives through `Crypto`; prefer supported APIs and platform CryptoKit integration rather than custom crypto. Use `CryptoExtras` only when required. |
| [apple/swift-nio](https://github.com/apple/swift-nio) | Event-driven networking and protocol infrastructure; add only needed NIO products, keep event loops nonblocking and give groups/channels explicit ownership and shutdown. |
| [apple/swift-collections](https://github.com/apple/swift-collections) | Established collections such as deques and ordered collections when standard-library structures do not fit. |
| [apple/swift-algorithms](https://github.com/apple/swift-algorithms) | Sequence/collection algorithms instead of bespoke equivalents. |
| [apple/swift-async-algorithms](https://github.com/apple/swift-async-algorithms) | Async sequence composition with explicit cancellation, buffering and lifetime behavior. |
| [apple/swift-argument-parser](https://github.com/apple/swift-argument-parser) | Typed CLI arguments, help and validation, including async commands. |
| [apple/swift-system](https://github.com/apple/swift-system) | Low-level system interfaces and file descriptors; document ownership and platform limits. |
| [apple/swift-atomics](https://github.com/apple/swift-atomics) | Necessary low-level atomic operations; prefer actors/structured concurrency for ordinary shared state. |
| [apple/swift-numerics](https://github.com/apple/swift-numerics) | Established numeric types/algorithms when the standard library is insufficient. |
| [apple/swift-metrics](https://github.com/apple/swift-metrics) | Backend-independent instrumentation; the executable owns bootstrap/export configuration. |
| [apple/swift-http-types](https://github.com/apple/swift-http-types) | Shared HTTP request/response types where compatible with the networking stack. |
| [swiftlang/swift-subprocess](https://github.com/swiftlang/swift-subprocess) | Supported asynchronous subprocess execution; check platform/deployment requirements and bound output and process lifetimes. |
| [swiftlang/swift-docc-plugin](https://github.com/swiftlang/swift-docc-plugin) | SwiftPM documentation generation/preview for libraries and executables; a documentation dependency, not a runtime product. |

For related needs, prefer the matching upstream projects such as
[swift-nio-ssl](https://github.com/apple/swift-nio-ssl),
[swift-nio-http2](https://github.com/apple/swift-nio-http2),
[swift-nio-extras](https://github.com/apple/swift-nio-extras) and
[swift-service-lifecycle](https://github.com/swift-server/swift-service-lifecycle).
Apple ownership is a preference, not a substitute for suitability and maintenance
review. Swift Testing ships with modern official toolchains; do not add an extra
package dependency merely to `import Testing`.

### Fundamental native dependencies

- Prefer original-producer implementations or established community upstreams
  for standardized foundations. Use Xiph's reference
  [libopus](https://opus-codec.org/development/) for Opus and upstream
  [FFmpeg](https://ffmpeg.org/download.html) for media processing when needed.
  Apply the same rule to other foundational libraries; avoid custom reimplementations
  and abandoned forks when a supported upstream fits.
- Choose a thin maintained SwiftPM binding, system-library target/module map or
  verified binary target around that upstream. Distinguish an official library
  from a third-party Swift wrapper or binary distributor. Do not call a wrapper
  official without producer endorsement; prefer traceable source and releases.
- Record native versions, supported architectures/platforms, headers/ABI, build
  flags/features, licensing and transitive dependencies. Verify binary checksums
  and provenance; document required system packages and linkage. Keep C pointers,
  buffers, errors and resource cleanup behind a small documented Swift boundary.
  FFmpeg feature/license choices depend on its actual build. Installing this
  guidance does not install codecs or modify host libraries.

## Ignored output and reproducible variants

- The [Swift ignore template](swift/gitignore) excludes SwiftPM/Xcode compiler
  output, DocC archives and lint cache at any component depth. Scope additional
  generated paths to their actual component. Keep `Package.swift`,
  `Package.resolved`, Xcode projects, shared schemes and `.swiftpm` configuration;
  never ignore `.swiftpm/` wholesale because it can contain shared project state.
- Pin the exact compiler/Xcode release, package resolution and build tools, then
  record SDK/deployment target, OS/architecture, Swift language mode, configuration,
  feature flags and sanitizer settings. Separate build directories/cache keys by
  those inputs and lockfile content so alternating variants retain compatible
  output. A toolchain or variant change still requires its own compilation.
- Prefer a Git submodule pinned by the superproject's full commit for Git-hosted
  source dependencies consumed directly by the build. Where appropriate, integrate
  its package with SwiftPM's local path dependency support. Keep `.gitmodules`
  and the gitlink tracked outside ignored output; restore recorded revisions with
  `git submodule update --init --recursive --checkout`. Preserve established SwiftPM remote
  dependencies and their reviewed resolution instead of duplicating them as
  submodules. Follow generated `Docs/Dependencies.md` for shared policy.
  [SwiftPM package dependencies](https://docs.swift.org/package-manager/PackageDescription/PackageDescription.html),
  [Xcode dependency resolution in CI](https://developer.apple.com/documentation/xcode/building-swift-packages-or-apps-that-use-them-in-continuous-integration-workflows).

## DiscordKit package validation

Use the [repository layout](../Repository-Layout.md) to find the package that
owns the change. Run `swift build` and `swift test` from that package's directory,
or pass `--package-path` from the checkout root. Add
`--force-resolved-versions` when validating a graph with a committed
`Package.resolved`. Choose the matching nested package for a macro, extension
or independent consumer change. Use the
[product and dependency graph audit](../ReleaseTooling.md#dependency-and-product-isolation)
when changing a manifest, resolved graph, import or target boundary.

TeamCity runs repository-owned drivers behind separate qualification, build
and test barriers. Match the actual compiler, SDK, platform, variant and
resolved graph to the repository's execution contract. Track SwiftPM's minimum
manifest version independently from its exact CI compiler. Give jobs private
scratch and bounded concurrency. Apply `--skip-build` to restored test products
only after verifying same-chain provenance and compatible checkout paths.
Retain build and test logs, inventories, documentation archives and results
under the producing job. [DiscordKit CI contract](../CI.md#certification-chain)

Keep DocC sources beside their target, use the owning package for symbol
graphs, and validate the affected catalog with the repository's documented
archive build. [DiscordKit DocC build](../../Sources/DiscordKit/DiscordKit.docc/BuildingDocumentation.md)

## TeamCity example for Swift

Use this walkthrough when wiring a project's Swift checks into versioned TeamCity
settings. Start with the supported targets in `Package.swift` or the checked-in
Xcode workspace, shared schemes and test plans. Give TeamCity build steps thin
entrypoints into the same repository scripts maintainers run locally.

### Qualify the required agents

| Work | Agent contract | Qualification smoke check |
| --- | --- | --- |
| SwiftPM targets supported on Linux | Project's Linux image/distribution, architecture, exact Swift compiler and native libraries | Restore pinned dependencies, compile a representative target and execute a small host smoke check. |
| SwiftPM targets supported on macOS | macOS and architecture with the exact Swift/Xcode toolchain and native libraries | Restore and compile on macOS, then execute a host smoke check. Include this lane when macOS support is part of the package contract. |
| Xcode Apple targets | macOS and architecture with the required Xcode build, Apple SDK and, for simulator tests, installed runtime and device type | Restore package pins and compile for the declared SDK. For a simulator lane, also boot the selected simulator and run a smoke check. Device SDK compilation covers compilation only. |

Assign authorized agent pools to the TeamCity project. For each build
configuration, require the reported OS, architecture and relevant tool/SDK
capabilities in those pools. Commit the expected values with the repository's
CI scripts and check the compatible agent list before running the chain. Pin a
Linux Swift container by digest or a Swift distribution by
exact release, platform and verified checksum. In each job, compare the actual
OS, architecture and `swift --version` with the required values. On macOS,
select Xcode through a job-local `DEVELOPER_DIR` pointing to that agent's
installation. Check `xcodebuild -version` for the Xcode version and build,
`xcrun swift --version` for the effective compiler, and, for the iOS simulator
example, `xcrun --sdk iphonesimulator --show-sdk-version` for the SDK. Check
available runtimes and devices with `xcrun simctl list --json` and confirm the
scheme's eligible destinations with `xcodebuild -showdestinations` plus its
workspace and scheme arguments. Compare the installed runtime version
separately from the SDK version. Fail preflight on any mismatch.

Keep the SwiftPM manifest tools version, compiler language mode, exact compiler
and resolved dependency graph in the execution contract. Use the root package's
or Xcode workspace's committed `Package.resolved` for the frozen commands below
when the project resolves remote dependencies. A library that leaves resolution
to its consumers can use a committed validation fixture that pins its CI graph.
Give qualification bounded work, record its receipt, and count any test drawn
from the required suite only once. Enforce tool and variant checks on each
downstream agent as well.

### Run the repository commands

Run each Bash snippet from the directory containing the owning `Package.swift`,
`.xcworkspace` or `.xcodeproj`. Use a fresh output directory per configuration, variant and attempt.
Set `-euo pipefail` in the invoking Bash script so failed tools fail the job
when their output goes through `tee`. For example, set
`CI_OUT="$PWD/.build/ci/$CI_JOB"` with a unique directory name in `CI_JOB`, then
run `mkdir -p "$CI_OUT"` before invoking a snippet. Version the actual commands and paths when adopting
them. For nested components, prefix TeamCity report and artifact paths with the
component directory relative to checkout.

For the lint job, pin the SwiftLint executable version on a supported host.
Compare `swiftlint version` with that pin. Use the adapted configuration at the
component root with production and test sources in scope.

```bash
swiftlint lint --config swiftlint.yml --strict --force-exclude \
  2>&1 | tee "$CI_OUT/swiftlint.log"
```

For a SwiftPM lane, build the package, then run the assigned tests after the
build barrier. This example uses the package's frozen graph and XCTest's
parallel runner with one worker to produce xUnit XML.

```bash
# Build job
swift build --only-use-versions-from-resolved-file --scratch-path "$CI_OUT/swiftpm" \
  2>&1 | tee "$CI_OUT/build.log"

# Test job
swift test --only-use-versions-from-resolved-file --scratch-path "$CI_OUT/swiftpm" \
  --parallel --num-workers 1 --xunit-output "$CI_OUT/tests.xml" \
  2>&1 | tee "$CI_OUT/test.log"
```

Here the test job compiles its own products when the earlier build output
cannot be reused. Retain its compile/test log and XML separately from the
required build job's evidence. To reuse compiled tests, build with
`swift build --build-tests` and use `swift test --skip-build` only after
qualifying the same package graph, toolchain, variant and restored scratch
layout. Treat SwiftPM build records with checkout paths as local to that layout.
On SwiftPM 6.4.2, mixed XCTest and Swift Testing runs can emit
`tests-swift-testing.xml` alongside `tests.xml`. Verify the expected report
and test counts for each enabled framework. The XCTest worker limit is specific
to its parallel runner. For serialized suites and other toolchains, choose and
qualify the reporting mode and concurrency appropriate to the suite.

For an Xcode simulator lane, set `WORKSPACE` and `SCHEME` to the checked-in
workspace and shared scheme. Use `-project` for a standalone project. Set
`SIM_UDID` to an agent-local device ID for the qualified runtime/device type.
Before booting or testing, allocate a simulator to the job or reserve an
existing simulator exclusively across all agents on the Mac. Serialize access
when jobs must reuse the same simulator. On success, failure or cancellation,
stop the job's child processes, remove any simulator it created and release
the reservation.

Set `XCODE_TEST_WORKERS` to a positive worker limit admitted by the host's
CPU and memory budget. Account for other jobs, agents and simulator clones.
Use one worker when shared capacity is uncertain and one worker fits. Defer
the job when even one worker cannot fit. The cap bounds parallel testing when
enabled by the scheme. Keep deliberately serial suites serial.

If the scheme's default test plan differs from the required coverage, pass
`-testPlan` on `build-for-testing` or on the scheme-based `test` fallback. Run
these jobs with their own output paths.

```bash
DESTINATION="platform=iOS Simulator,id=$SIM_UDID"

# Build job
xcodebuild -workspace "$WORKSPACE" -scheme "$SCHEME" -destination "$DESTINATION" \
  -derivedDataPath "$CI_OUT/DerivedData" -disableAutomaticPackageResolution \
  build-for-testing 2>&1 | tee "$CI_OUT/build.log"

# Test job, after restoring the verified bundle and selecting its .xctestrun file
xcodebuild -xctestrun "$TEST_RUN_FILE" -destination "$DESTINATION" \
  -maximum-parallel-testing-workers "$XCODE_TEST_WORKERS" \
  -resultBundlePath "$CI_OUT/tests.xcresult" test-without-building \
  2>&1 | tee "$CI_OUT/test.log"
```

Package the generated `.xctestrun` with the referenced test bundles, test hosts
and apps. Keep their relative layout and permissions. Check all resolved
product paths after restoration. Qualify split execution on the same
Xcode/SDK/runtime and compatible OS and architecture. If the layout or build
products cannot be transferred, use the scheme's `xcodebuild test` in the test
job with the same workspace, destination and frozen resolution settings.
Apply the same `-maximum-parallel-testing-workers` limit and record the rebuild.

For DocC, build selected documented targets with a pinned toolchain and plugin.
The [DocC guide](swift/DocC.md#build-preview-and-inspect) explains catalog
contents and rendered checks. For the SwiftPM example, set `DOCC_TARGET` to
the actual target, such as `SampleKit`. Retain each target's archive and
`swiftpm-<target>.docc.log`. If multiple packages build targets with the same
name, give each package a separate output directory.

```bash
swift package --only-use-versions-from-resolved-file --scratch-path "$CI_OUT/swiftpm" \
  --allow-writing-to-directory "$CI_OUT" generate-documentation --target "$DOCC_TARGET" \
  --output-path "$CI_OUT/$DOCC_TARGET.doccarchive" --analyze --warnings-as-errors \
  2>&1 | tee "$CI_OUT/swiftpm-$DOCC_TARGET.docc.log"
```

For an Apple target whose documentation requires its Xcode scheme and SDK, set
`DOC_DESTINATION` to a supported destination. Assign a distinct filename-safe
`DOCC_ID` to each scheme and destination in the job, such as `app-ios`. Use a
pinned DocC that supports `--warnings-as-errors`.

```bash
xcodebuild -workspace "$WORKSPACE" -scheme "$SCHEME" -destination "$DOC_DESTINATION" \
  -derivedDataPath "$CI_OUT/DerivedData-docs-$DOCC_ID" -disableAutomaticPackageResolution \
  'OTHER_DOCC_FLAGS=$(inherited) --warnings-as-errors' docbuild \
  2>&1 | tee "$CI_OUT/xcode-$DOCC_ID.docc.log"
```

Stage each expected `.doccarchive` under a distinct artifact path and retain
its corresponding `xcode-<id>.docc.log`. Check the rendered module, articles,
tutorials and links as part of qualification.

### Wire the chain and gate exact evidence

For example, a project with a Linux package and a macOS simulator app might
configure these parallel jobs inside each phase.

| Phase | Jobs | Required snapshot predecessors |
| --- | --- | --- |
| Platform | Qualify Linux package and macOS simulator contracts | Candidate selection |
| Build | Build Linux package, build Xcode test products, build DocC on its supported toolchain | Every required platform job |
| Test | Run Linux package suite, run simulator suite, lint | Every required build job |
| Aggregate | Verify all expected results and receipts | All required platform, build and test jobs |

Keep the VCS revision synchronized across snapshot dependencies. Configure
failed, cancelled or unstarted required predecessors to block dependent work.
Use a **Build from the same chain** artifact dependency for each consumed
producer, including the archive used by the simulator test. Use distinct
artifact paths per component and variant. In each producer receipt, record the
full Git SHA, TeamCity configuration and build IDs, observed execution
contract, dependency pins, and the output paths and digests. Match the
consumer's checkout and expected producer against the receipt, and check
archive checksums before extraction or reuse.

Publish the lint and build logs, test reports, native `.xcresult` bundles, DocC
archives and diagnostic logs under their job's checkout-relative output
directory. Retain diagnostics on failure. Configure TeamCity's XML Report
Processing feature with JUnit report type and the exact checkout-relative paths,
for example `.build/ci/linux-test-1/tests.xml`. Verify the import with the
pinned tool and reconcile test counts against the required inventory. If the
runner's xUnit format needs conversion, pin the converter and verify the
resulting JUnit reports. For Xcode, retain the
native result bundle and read counts with the pinned `xcresulttool`, for
example `xcrun xcresulttool get test-results summary --path "$CI_OUT/tests.xcresult"`. If importing
Xcode results into TeamCity, pin and qualify a conversion to JUnit XML and
verify its counts against the native bundle. Require every expected outcome
and artifact at the aggregate. Deferred jobs, missing reports, empty required
inventories, DocC errors (including warnings promoted to errors), and
incompatible producer evidence leave the candidate incomplete.

When the target needs a release, account for packaging, signing, notarization
and publication as applicable. Put release steps behind the required gate and
an explicit approval. Select the qualified producer build and verify its
revision and archive digest. Record any derived release archive and its own
checks and checksum. Use credentials scoped to the approved destination and
delivery job.

- [SwiftPM 6.4.2 build command](https://github.com/swiftlang/swift-package-manager/blob/swift-6.4.2-RELEASE/Sources/Commands/SwiftBuildCommand.swift)
  and [SwiftPM 6.4.2 test reporting implementation](https://github.com/swiftlang/swift-package-manager/blob/swift-6.4.2-RELEASE/Sources/Commands/SwiftTestCommand.swift).
- [Apple command-line tool selection](https://developer.apple.com/documentation/xcode/configuring-command-line-tools-settings),
  [Xcode build and test actions](https://developer.apple.com/library/archive/technotes/tn2339/_index.html),
  [parallel test worker controls](https://developer.apple.com/documentation/xcode-release-notes/xcode-10-release-notes)
  and [Xcode package resolution in CI](https://developer.apple.com/documentation/xcode/building-swift-packages-or-apps-that-use-them-in-continuous-integration-workflows).
- [Xcode documentation archives](https://developer.apple.com/documentation/xcode/distributing-documentation-to-other-developers),
  [Xcode build settings](https://developer.apple.com/documentation/xcode/build-settings-reference)
  and [Swift-DocC plugin](https://github.com/swiftlang/swift-docc-plugin).
- [TeamCity agent requirements](https://www.jetbrains.com/help/teamcity/configuring-agent-requirements.html),
  [snapshot dependencies](https://www.jetbrains.com/help/teamcity/configuring-dependencies.html),
  [same-chain artifacts](https://www.jetbrains.com/help/teamcity/artifact-dependencies.html)
  and [XML Report Processing](https://www.jetbrains.com/help/teamcity/xml-report-processing.html).

## Additional guidance

Use the defaults above for new Swift work. Keep repository-specific exceptions,
supported platforms and tested versions explicit in this project's profile.
Complete the [DocC setup and authoring guide](swift/DocC.md) during initialization
of every Swift project; revisit affected catalogs in each implementation phase.

## Discover before changing

- Inspect package manifests, resolved dependencies, Xcode projects/workspaces,
  schemes, test plans and existing scripts. Identify whether each target is a
  library, application, executable, plugin or macro before choosing commands.
- Record the Swift language mode, tools version, SDK/deployment targets and
  concurrency settings. Preserve existing package managers and version pins;
  inspect the documentation for that toolchain before using newer features.
- Discover the actual build, test and documentation entrypoints. A package check
  and an Xcode scheme check can exercise different targets and SDKs.

## Design and lifecycle

- Keep value semantics, ownership and mutation explicit. Respect actor isolation
  and existing main-actor UI boundaries; review state assumptions across `await`.
- Prefer direct `async`/`await` and structured concurrency for new asynchronous
  work where supported. Give unstructured tasks an owner, cancellation policy and
  error handling; cancellation is cooperative and needs appropriate handling.
- Keep networking, storage, clocks and UI boundaries testable using the project's
  existing abstractions. Preserve availability checks and platform-specific code.

## Logging and diagnostics

- Use the preferred SwiftLog API for meaningful operation decisions, outcomes and
  owned lifecycle transitions. Keep event names stable and attach safe structured
  metadata and correlation context; avoid payload dumps and noisy hot-path logs.
  Logging must preserve returned errors, cancellation and control flow.
- The application owns one process bootstrap, handler selection, thresholds,
  redaction, retention and any output flushing/shutdown. Reusable libraries accept
  or use the logging API without bootstrapping or selecting destinations. Keep
  credentials and unnecessary personal or payload data out of events and metadata;
  a downstream handler cannot infer which arbitrary values are sensitive.
- Inject loggers or capture handlers for relevant diagnostic tests. Verify useful
  events, context isolation and absence of sensitive values; keep process bootstrap
  tests isolated instead of repeatedly changing global logging state in unit tests.
  Use existing logging seams without introducing a separate diagnostics framework.

## Document every callable

- Use Swift documentation comments for functions, methods, initializers,
  deinitializers, subscripts and accessors at every visibility, including private
  helpers and test code. Describe behavior, parameters/results, errors, side effects,
  isolation, ownership and cancellation where relevant. For local closures or
  callbacks, put the behavioral explanation beside their declaration or use.
- Every Swift project must include a complete native DocC documentation package,
  including applications and executables. Create a catalog for each meaningful
  documented module/target with curated module and symbol topic groups, conceptual
  articles, tutorials and a tutorial overview, runnable examples and required
  resources. Follow the [catalog structure and completion checks](swift/DocC.md).
  Finish real product content during setup; a directory tree or generated symbol
  listing does not establish completeness. Keep symbol links release-correct.
- Validate the native DocC build in the project's TeamCity checks. Include
  symbols, articles, tutorials and resources. Keep maintained project guidance
  in YouTrack and link to the reference for the applicable release when available.
- Generate and inspect the documentation using the repository's supported tools.
  Review source comments separately: successful public DocC generation does not
  prove that private or test callables are documented.

## Tests and evidence

- Prefer Swift Testing for new unit tests when supported by the selected
  toolchain (`import Testing`, `@Suite`, `@Test`, `#expect`, `#require`). Preserve
  existing XCTest suites and UI testing infrastructure;
  introducing this profile alone does not authorize a test-framework migration.
- Await asynchronous operations directly in `async` tests. Use event confirmation
  or the existing callback-testing tools when the behavior requires them; avoid
  sleeps as synchronization. Isolate fixtures because tests can execute in parallel.
- Assert observable success, failure, cancellation and relevant state transitions.
  Run affected targets and the required regression gate; record exact toolchain,
  SDK, scheme/destination or package targets and excluded checks.
- Record host package tests, simulator SDK compilation, simulator execution,
  device SDK compilation, signed device execution, documentation builds and
  hosted CI as distinct checks. Include the OS and architecture for native
  package checks. [DiscordKit platform evidence](../PlatformSupport.md)
- When a project owns a deployed staging app, run its staging-configured build
  in a supported simulator wherever feasible. Use the
  [shared iOS staging procedure](../Cloudflare-Deployment.md#use-the-shared-ios-staging-simulators)
  for interactive checks. Reserve physical-device installation for authorized
  production verification and record hardware coverage gaps separately.

## Official references

- [Swift Testing](https://developer.apple.com/documentation/testing) and
  [testing asynchronous code](https://docs.swift.org/latest/documentation/testing/testing-asynchronous-code/).
- [Task lifecycle and cancellation](https://developer.apple.com/documentation/swift/task/).
- [DocC](https://www.swift.org/documentation/docc/) and
  [curating documentation structure](https://www.swift.org/documentation/docc/adding-structure-to-your-documentation-pages).
