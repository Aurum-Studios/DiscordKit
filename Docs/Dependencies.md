<!--
File: Docs/Dependencies.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Dependency policy and qualification

Integrated logging adds the official [SwiftLog 1.16.1](https://github.com/apple/swift-log/releases/tag/1.16.1)
`Logging` product with a next-major requirement and resolved revision
`4038b6a4f74a1426f47eb1dd5b4bb5628a15d597`. Its Swift tools 6.2 manifest
selects no external dependencies for `Logging`; it supports the required Swift 6.4
toolchain. The [pinned license](https://github.com/apple/swift-log/blob/4038b6a4f74a1426f47eb1dd5b4bb5628a15d597/LICENSE.txt)
is Apache-2.0. Preserve upstream notices in redistribution. `DiscordLogging` and
optional `DiscordLogHandlers` select this product; the latter also selects the
`DiscordLogging` foundation for opt-in timing outputs. Existing operation owners
select the logging foundation and never the outputs. Bits, Core, Models and
VoiceCrypto do not select the logging foundation. Media and its codec consumers
select it through their declared product graph. Local builds do not establish other-platform or device qualification;
see [logging](Logging.md) and its validation record.

The separate DiscordDSLMacros authoring package and DiscordKitTools audit package
select exact **swift-syntax 604.0.0**. The macro package uses its compiler-plugin
products; the audit tool uses SwiftSyntax/SwiftParser.
The [official release](https://github.com/swiftlang/swift-syntax/releases/tag/604.0.0)
was reverified 2026-10-18; this version matches Swift 6.4. Its tool lock pins
revision `050f1a346fbbac0ca2cfb15a95274f7bd1cf0ccf`; upstream Apache-2.0 terms
and notices remain applicable. No root runtime product selects the tool,
DocC plugin or SwiftSyntax. Root dependency pins remain unchanged. The
[actual graph audit](ReleaseTooling.md) covers direct imports, target DAG,
approved resolved packages and selected consumer product closures.

The independent Social product adds no package requirement and composes existing
Core/Models/Transport, HTTP/OAuth/GameServices/Commerce, RPC/Activities, Media and
DiscordLogging. Its selected dependencies include SwiftLog and Swift Crypto through
those existing products.
It selects neither concrete adapters nor Gateway/Client/Cache/Voice/MLS/DAVE, and no
existing product selects Social. The independent Social example audits this selected
graph. Device authorization reuses OAuth's existing HTTP/form/redaction policy. No
Discord-distributed native runtime or third-party Social SDK wrapper is selected.

Updated: 2026-10-18. DiscordKit provides approved Apple SwiftNIO/TLS dependencies only
to the concrete NIO/Unix adapters. Bits, Core, Transport, DiscordKit and Foundation
products do not import or link NIO. Separate development probes retain their
independent exact graphs. Runtime qualification remains capability/host-specific;
see [owned adapters](Transport.md) and [platform evidence](PlatformSupport.md).

Signed HTTP ingress selects Swift Crypto through Interactions, and consequently
through Commands and the umbrella facade. OAuth, VoiceCrypto, MLS and DAVE also
select Swift Crypto for their independently adopted capabilities. Bits/Core/Transport,
Models, HTTP and Foundation transport remain independent of Crypto. Its selected products and conditional native graph are recorded
[below](#signed-ingress-addition).

OAuth additionally selects the existing Swift Crypto product for RFC 7636
S256. GameServices depends on OAuth; Commerce selects
DiscordLogging/HTTP/Models/Core/Transport.
The locked versions and native/transitive graph remain unchanged. The independent
OAuthApp graph excludes Gateway, Cache, Client, Commands and Interactions. Browser
presentation and encrypted transactional token storage remain application supplied;
no native Social SDK or third-party storage dependency is introduced.

RPC adds no package requirement beyond the existing logging foundation. It depends
on DiscordLogging/Core/Transport; CertifiedDevices depends on
DiscordLogging/RPC/Core/Transport. Applications inject an existing
Unix IPC or WebSocket/HTTP adapter; importing either product does not select NIO,
Foundation networking, OAuth, Gateway or the umbrella facade. The independent
RPCApp consumer verifies the portable graph. Native Windows named-pipe I/O,
audio-device enumeration and Discord's distributed SDK remain outside this graph.

Activities adds no package requirement beyond the existing logging foundation and
selects DiscordLogging/Core/Transport. The browser bridge has no npm runtime
dependency and uses browser APIs and JavaScript built-ins;
Node's built-in runner is development-only. Official Embedded App SDK source is
pinned as protocol/schema evidence, without importing or vendoring its runtime or
transitive packages. Native/WebAssembly Swift-to-browser bindings are injected and
qualified separately. ActivityHost composes backend OAuth/Commerce explicitly.

VoiceCrypto additionally selects the existing **CryptoExtras** product for public
AES block permutation in the experimental truncated-tag adapter. Media uses
Foundation and DiscordLogging; VoiceCodecs depends on Media. Voice selects
DiscordLogging/Core/Models/Transport and those media/crypto products. Existing REST/Gateway/Client/Kit do not select
voice. This is a real native-graph expansion on Apple hosts: CryptoExtras imports
CCryptoBoringSSL, CryptoBoringWrapper, Crypto and SwiftASN1 even where Crypto alone
uses platform CryptoKit. No BoringSSL internal API is called from DiscordKit.
The recorded release is [Crypto 5.0.1](https://github.com/apple/swift-crypto/releases/tag/5.0.1),
published 2026-10-12 and reverified 2026-10-17; its Swift tools 6.2 manifest is
compatible with this package's Swift 6.4 baseline and preserves lower deployment
minima. The `from: "5.0.1"` requirement retains a next-major upper bound.
Resolved Crypto revision is `1c80d3aff53fedc445b60692980cb4f19a618657`; ASN.1
1.7.3 remains `3b6410f7dee09eb33cdd26260c5fd47fda19b0e2`.
The existing Apache-2.0/NOTICE and bundled BoringSSL ISC/OpenSSL attribution terms
apply to this newly selected native graph; preserve upstream component notices.
Full binary redistribution audit and other-host qualification remain open.
Current source/manifest hashes are in [voice sources](Parity/voice-media-current-sources.json).
The codec and DSP implementations add no external codec package: entropy, pulse
codebooks and processing use owned Swift. VoiceCodecs selects Media and its logging
foundation. ApplePlatform uses Media plus system AVFoundation/CoreAudio for the
explicit Apple audio adapter. Portable products never select that adapter.
Owned Swift adaptations of normative SILK/CELT tables and algorithms retain the
applicable Skype/Xiph/CSIRO BSD notices in their source files; preserve these notices
in source and binary redistributions. The transform FFT is independently implemented.
No native codec runtime or C implementation is vendored. Opt-in development verifiers
compile separately supplied official libopus source in temporary storage; no product
or normal test build downloads, vendors or links it. Full-frame verifiers may build
the temporary reference library as well as individual reference routines. Their
fixtures are development evidence, never a runtime dependency.
Published AEAD/AES vector tests establish local primitive behavior, not an external
crypto audit or MLS/DAVE interoperability. See [Voice](Voice.md).

The independently adopted [DiscordMLS](MLS.md) selects DiscordLogging and the
existing Swift Crypto product. Owned Swift implements MLS framing, labeled
derivations, HPKE base-mode composition and restricted group-handshake policy using
public P-256, SHA-256/HMAC/HKDF and AES-GCM APIs. It imports neither CryptoExtras
nor an external MLS library. Package requirements, resolved versions and platform
minima remain unchanged. On Apple hosts this uses the existing platform CryptoKit
backend; other-host native Crypto dependencies retain their conditional graph.
No undocumented cryptographic backend symbol or Discord native SDK is used.
Historical public MLS working-group vectors are development-only test resources,
with pinned provenance. They do not become runtime dependencies or require consumer
build-time downloads. Independent crypto review, complete-client interoperability
and other-platform/minimum-OS runtime qualification remain separate gates.

DiscordKit provides independently adopted [DiscordDAVE](DAVE.md), selecting
Voice/MLS/VoiceCrypto/Core/Transport plus the existing Crypto and CryptoExtras
products. CryptoExtras supplies public scrypt for version-zero verification
fingerprints, and VoiceCrypto supplies its existing truncated-tag adapter. Voice
and VoiceCrypto do not select DAVE/MLS. No package version, resolved pin, platform
minimum, external MLS/codec runtime or native Discord SDK is added. Official
libdave sources are pinned algorithm evidence only; the local codec oracle compiles
temporary development sources and is neither vendored nor linked by consumer builds.
Independent crypto/backend review and complete-client/live qualification remain open.

The foundational targets use the Swift standard library and Foundation. The internal
test-support clock uses the standard `Synchronization` module's `Mutex` with
explicit newer Apple availability; it does not raise the runtime product minima
or introduce a package dependency. The runtime adapter graph is now independently
resolved and committed in the root lockfile.

## Allowed graph

Allow approved Apple-origin or official Swift-project package families and their
normal maintained transitive and bundled implementations. Review the whole
resolved graph, including native sources and conditional/platform edges. A
permitted Apple package can legitimately ship maintained upstream code; this does
not permit independently introducing an unrelated dependency.

Standard library, Foundation, CryptoKit and system networking are platform
facilities rather than additional third-party packages. Record platform-specific
availability and deployment requirements when relying on them. Do not vendor a
disallowed package into an owned folder or wrap Discord's distributed native SDK
to evade the policy.

Add a dependency only when an implemented target needs it. Documentation,
generation and source-audit tools stay out of public runtime products. Reviewed
official Discord specification/source snapshots are development evidence, not
consumer runtime dependencies. Never fetch them during consumer builds.

## Stable release candidates

The official latest-release pages were checked on 2026-10-15 and resolved to these
stable tags. The table records release availability; selected probe evidence is
recorded separately below. Compatibility, licenses, full transitive revisions and
runtime behavior must be verified for the specific selected products before a
production addition. Publication dates for exercised packages appear in the probe
reports; dates for the other candidates remain unknown here and must be recorded
in their addition's dependency audit.

| Official package | Observed stable tag | Intended use when needed |
| --- | --- | --- |
| [swift-collections](https://github.com/apple/swift-collections/releases/tag/1.7.3) | 1.7.3 | Bounded queues and ordered collections |
| [swift-async-algorithms](https://github.com/apple/swift-async-algorithms/releases/tag/1.1.7) | 1.1.7 | Stable sequence/channel algorithms |
| [swift-http-types](https://github.com/apple/swift-http-types/releases/tag/1.8.0) | 1.8.0 | Shared HTTP value types |
| [swift-log](https://github.com/apple/swift-log/releases/tag/1.16.1) | 1.16.1 | Consumer-configured logging |
| [swift-crypto](https://github.com/apple/swift-crypto/releases/tag/5.0.1) | 5.0.1 | Supported signatures, hashes and AEAD primitives |
| [swift-nio](https://github.com/apple/swift-nio/releases/tag/2.104.0) | 2.104.0 | Owned HTTP, WebSocket, UDP and ingress adapters |
| [swift-nio-ssl](https://github.com/apple/swift-nio-ssl/releases/tag/2.37.5) | 2.37.5 | TLS for qualified NIO adapters |
| [swift-system](https://github.com/apple/swift-system/releases/tag/1.8.1) | 1.8.1 | Low-level system access where required |
| [swift-docc-plugin](https://github.com/swiftlang/swift-docc-plugin/releases/tag/1.5.0) | 1.5.0 | Development-only documentation tooling |
| [swift-syntax](https://github.com/swiftlang/swift-syntax/releases/tag/604.0.0) | 604.0.0 | Toolchain-aligned development-only declaration audits |

Use only stable public APIs. In particular, candidate availability does not
approve an experimental AsyncAlgorithms streaming trait or other unstable API.
SwiftSyntax must align with the compiler/toolchain used by the audit tool.

## Exercised development graphs and licenses

The [transport probe report](Feasibility/PlatformTransports.md) records the exact
locked NIO 2.104.0/NIOSSL 2.37.5 graph, including Atomics 1.3.1, Collections 1.7.3
and System 1.8.1. Its HTTP, TLS trust/hostname checks, WebSocket and UDP scenarios
ran on macOS arm64. The [voice primitive report](Feasibility/VoicePrimitives.md)
records Crypto 5.0.1 and ASN.1 1.7.3, their exact revisions and executed public
AES/ChaCha/HPKE primitive checks. These are isolated development dependencies,
with Apple-origin repository URLs recorded in their committed lockfiles. They
provide no Linux, Windows, Android or device-runtime results and no completed
Discord transport, MLS, DAVE or codec implementation.

License identification was checked against the transport checkouts at their
locked revisions: [NIO](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/LICENSE.txt)
and [NIOSSL](https://github.com/apple/swift-nio-ssl/blob/322f3c2a4a21df31c84ca416bf65ee5e9059e440/LICENSE.txt)
use Apache-2.0; Atomics, Collections and System include Apache-2.0 with the Swift
Runtime Library Exception. The pinned
[ASN.1 license](https://github.com/apple/swift-asn1/blob/3b6410f7dee09eb33cdd26260c5fd47fda19b0e2/LICENSE.txt)
is Apache-2.0, as is the pinned
[Crypto license](https://github.com/apple/swift-crypto/blob/1c80d3aff53fedc445b60692980cb4f19a618657/LICENSE.txt).
Crypto's [NOTICE](https://github.com/apple/swift-crypto/blob/1c80d3aff53fedc445b60692980cb4f19a618657/NOTICE.txt)
also directs consumers to component-specific license files. NIO's
[NOTICE](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/NOTICE.txt)
also identifies bundled MIT/BSD-3 components; NIOSSL's
[NOTICE](https://github.com/apple/swift-nio-ssl/blob/322f3c2a4a21df31c84ca416bf65ee5e9059e440/NOTICE.txt)
identifies bundled BoringSSL under combined ISC/OpenSSL terms. Preserve the
applicable license and attribution notices when distributing those components.
This identifies reviewed files rather than certifying a complete redistribution
audit: selected binaries' complete native-component attribution requirements remain
to be reviewed for distribution. The addition below records the selected
Crypto product. VoiceCrypto additionally selects CryptoExtras for the experimental
truncated-tag adapter described above; MLS selects Crypto and DiscordLogging.

## Requirements, resolved pins and provenance

For ordinary runtime libraries, use a compatible lower bound and next-major
upper bound, as recommended by
[SwiftPM's dependency reference](https://docs.swift.org/package-manager/PackageDescription/PackageDescription.html).
Do not impose exact manifest requirements merely to make a development run
repeatable; conflicting exact requirements can prevent consumers from resolving
their graphs. Record a narrower constraint and its rationale when compatibility
or a verified defect requires it.

Separately capture **exact stable versions and commit revisions** for feasibility
probes, CI and release audits. A tag name alone is insufficient evidence of which
source was tested. Retain the probe's resolved graph, platform/toolchain versions,
selected package products, conditional dependencies and exact Git revisions in
its evidence. Recheck for a newer suitable stable release before each addition,
and explain why any newer release is excluded.

For each addition/update, record:

1. Official repository/provenance, product/target importing it and concrete need.
2. Selected version range, exact resolved version/revision, upstream release date
   and verification date; mark unavailable dates explicitly unknown.
3. License at that revision, required attribution and bundled native components.
4. Swift tools/language requirements, deployment minima and migration notes.
5. Complete direct/transitive/bundled graph, platform conditions and policy review.
6. Compile and runtime test evidence per advertised capability/platform, plus
   gaps, fallback decisions and consumer product-isolation results.

Repository-level resolution is useful evidence for a development graph; it does
not force downstream consumers to adopt those same pins. Test supported manifest
ranges and consumer product separation independently.

## What belongs in Git

Commit authored source/assets, intended fixtures, licenses, dependency manifests
and locks, toolchain pins, build presets, wrapper scripts/bootstrap binaries and
their checksums, code generators and their inputs. Commit `.gitmodules` and each
submodule's gitlink: the parent repository stores that dependency's exact commit.
Keep generated code only when the project deliberately maintains it as source or
distribution and documents regeneration. Retain every input needed for restore.

Ignore downloaded packages, generated output, local runtime data, build trees,
caches, test reports and generated documentation when they can be restored from
those committed inputs. A directory name alone does not establish reproducibility:
preserve irreplaceable data, authored vendored patches and source assets. Do not
blanket-ignore libraries, archives or executables by extension; wrapper binaries
and intentional source fixtures may use those same extensions.

The root `.gitignore` starts with common rules and appends selected project
fragments, including inherited base languages. Editable reference copies live at
`Docs/Languages/<profile>/gitignore`; editing those references does not update the
root file. During setup, review the root rules against actual layout. In mixed
repositories, move conflicting rules into component `.gitignore` files or anchor
them to exact component paths. Do not use broad dependency/output names for authored
source. Keep source submodules outside ignored package-manager restore directories.

For example, a PHP/native repository may contain Composer output at
`Web/vendor/` and authored C++ at `Native/vendor/`. Replace the root `vendor/`
rule with `/Web/vendor/`, or put `vendor/` in `Web/.gitignore`. Apply the same
review to Unity directory names such as `Library` when another component authors
source there. Unity's fragment protects its own `Assets` and embedded `Packages`
trees, but later mixed-stack rules can still conflict. Match actual component
ownership before accepting the combined root file.

Review with `git status --short --untracked-files=all`, `git ls-files` and
`git check-ignore -v --no-index -- <path>` from the checkout root. The last command
reports which rule matches a candidate path, including tracked paths. Git ignore
rules do not untrack existing files. Review already-tracked output separately;
preserve source and durable evidence when changing tracking policy. See the
[Git ignore reference](https://git-scm.com/docs/gitignore).

## Pin the recipe and variant

Choose supported releases during setup or an intentional upgrade, verify them
against upstream and record the exact tested values. A preference for current
stable releases is a discovery rule, not a floating build input. Never resolve
`latest`, a moving branch, a mutable tag or an unlocked version range on every
build. Commit the ecosystem's complete resolved graph and use frozen/locked
restore mode in CI where supported. Library compatibility ranges may remain in
public manifests; the repository's tested graph and tools still need exact pins.

Record these inputs in committed native configuration and the project's setup
guide. Keep credentials and personal absolute paths out of it.

| Input | Required identity |
| --- | --- |
| Tools | Compiler/runtime/SDK/Editor, build tool, package manager, generators and plugins with exact tested versions/checksums |
| Dependencies | Complete resolved versions or Git commits, package source/registry and integrity/checksum metadata; local patches and submodule revisions |
| Target | OS, architecture, target triple/triplet, SDK/deployment target, ABI and runtime/standard-library choice |
| Variant | Debug/Release, static/shared linkage, enabled features, defines, optimization/sanitizers and platform/backend choices |
| Recipe | Relevant build files, lockfiles, presets, environment inputs and generator versions |

Give each incompatible variant its own local build directory/cache identity.
For example, a native preset can use `build/<preset-name>` with the compiler,
architecture, configuration and linkage committed in `CMakePresets.json`; keep
machine-specific `CMakeUserPresets.json` local. A preset's schema/minimum version
alone does not pin the installed CMake/compiler. See
[CMake presets](https://cmake.org/cmake/help/latest/manual/cmake-presets.7.html).

Persist dependency/compiler caches outside Git. Key each dependency's binary cache
by its own source and transitive dependency graph, toolchain, target, variant and
recipe; use the tool's ABI-aware cache when available. Application revision changes
alone must not discard compatible dependency caches. Application object caches also
track the relevant application source. Never reuse incompatible binaries merely
because a dependency has the same display version. Restore compatible cached
dependencies across source versions when their inputs match; invalidate only the
affected outputs when inputs change. Repeated unchanged builds should reuse their
outputs rather than clean/reinstall by default. Pins make reuse predictable;
toolchain/variant changes and missing caches can still require recompilation.
[vcpkg binary caching](https://learn.microsoft.com/en-us/vcpkg/users/binarycaching)
is one native implementation, not a requirement to change package managers.

## Tracked inputs and scoped outputs

Commit the [owning package](Repository-Layout.md#package-boundaries)'s manifest,
resolved graph, intended fixtures, source and attribution notices. Keep shared
SwiftPM configuration visible for review. Reviewed `.swiftpm` configuration
applies to the Git checkout. The GitHub source archive excludes `.swiftpm` at
every depth, so make release builds reproducible from the distributed manifests,
lockfiles and other archived inputs. [GitHub source archive](ReleaseTooling.md#manual-github-releases)

Scope ignore rules to generated directories and local settings, including
`.build/`, Xcode user state, generated DocC archives and the owning Node
package's `node_modules/`. For a new package, check the manifest, lockfile and
generated paths with `git check-ignore -v --no-index -- <path>` from the
checkout root.

## Cache budgets and cleanup

For DiscordKit, the TeamCity native jobs use checkout-local `.build/teamcity`
inputs and outputs and verify restored products from the same chain. The macOS
toolchain cache (`~/.cache/aurum/discordkit/toolchain`) and WSL checkout state
(`~/.cache/discordkit-teamcity` inside the distribution) have their own
agent-managed locks. Account for those separately from each job's mutable
scratch. [Agent setup and toolchain ownership](TeamCitySetup.md#qualify-the-three-build-agents)

Use this policy before dependency restores, builds, documentation generation,
large test fixtures or parallel worker admission. Caches are disposable reuse;
source, locks, runtime data and unique task/recovery evidence have separate
ownership. Ignoring a directory in Git does not make it safe to delete.

### Budget the whole filesystem

Unless an established host policy specifies otherwise, use these editable
starting limits. Record measured exceptions and their reason before allocating;
do not silently multiply a limit by the number of agents or worktrees.

| Setting | Starting policy |
| --- | --- |
| Aggregate footprint | 20 GiB for agent-managed caches, build output and scratch on one host filesystem, shared across repositories, worktrees and agents |
| Free-space reserve | Keep at least 10 GiB free after the estimated peak additional allocation; use a larger reserve when the workload requires it |
| Review threshold | At 80% of the aggregate ceiling, reclaim eligible owned output or reduce planned work before adding more |
| Reusable retention | Retain only useful compatible variants within the byte ceiling; review idle entries after seven days and remove only after verifying ownership and inactivity |
| Temporary retention | Remove owned disposable downloads, extraction trees, trial clones, test stores, duplicate artifacts and intermediate docs at phase completion or earlier when no longer needed |

Before heavy work, inspect free bytes on each destination filesystem and measure
the relevant known cache/build/scratch roots. Include package-manager caches,
compiler/module caches, DerivedData, temporary directories, generated sites and
artifact downloads outside the checkout. Use scoped measurements; do not scan
the entire home directory on every invocation. Count an existing shared root
once, and account for simultaneous downloads, extraction, archive/copy staging
and failed/cancelled runs. Budget peak additional bytes for all admitted workers,
alongside their CPU/memory demand. Free disk alone is not an allocation budget.

Name one coordinator for admission and cleanup using the available host/repository
mechanism. Separate repositories on the same filesystem must share the budget.
Without a real coordinator, record explicit ownership and serialize conflicting
heavy work; task records alone do not enforce a cross-session quota. If aggregate
usage or another agent's reservation cannot be established, avoid additional
large allocations until ownership/capacity is reconciled. At the ceiling or
reserve boundary, defer new heavy work, reclaim eligible owned output and
remeasure. If one worker still cannot fit, report the shortage with measured
paths/bytes rather than retrying in a fresh directory or increasing the ceiling
silently. These are operating rules, not an installed disk-quota service.

### Reuse without multiplying copies

Prefer the tool's existing compatible dependency/download or content-addressed
cache with its supported cross-process locking. Do not give every agent,
worktree, shard or retry a full private dependency cache. Never bypass cache
locks or share mutable build directories to save space. Keep writable build/test
output isolated when concurrent use is unsupported; serialize a compatible build
or reuse verified immutable products when that avoids another complete copy.

Reuse a stable build root for each supported variant instead of timestamping a
new root on every attempt. When isolation or a permission failure requires a
private cache, record its exact owner, purpose, estimated size and cleanup point
before creation. Reuse that owned root across retries. Keep only the variants
needed for the current task and a bounded useful warm set; evict eligible older
variants before expanding it. Do not routinely clean valid dependency caches,
reinstall everything, or archive whole disposable build trees for evidence.

### Clean up through the owner

Record cache/build/scratch roots, shared versus private use, owner, compatibility
identity, observed bytes, expected peak growth, retention and cleanup state in
task records. Keep machine paths and live ownership tokens in local uncommitted
records; committed plans use portable root labels. A parent tracks delegated
allocations and reconciles them when workers return. Recheck retained output
after success, failure, cancellation, context recovery and handoff; end-of-task
worktree cleanup is too late for long multi-phase runs.

Stop and join owned writers before removing their disposable output. Clean only
exact verified targets: resolve paths, reject unexpected symlink destinations,
confirm no active consumer or lease, and preserve source, locks, patches,
irreplaceable fixtures and compact useful evidence. Remove disposable private
scratch promptly; retain reusable caches only within their byte/retention limits.
A directory's age, name, ignored status or missing PID alone proves neither
ownership nor inactivity. Reconcile abandoned ownership before eviction.

Shared/global cache pruning belongs to its established owner during coordinated
idle access, using the tool's supported scoped cleanup where available. A worker
must not purge another agent's cache, delete lock files, kill unrelated processes
or run broad system/package/container prune commands. Do not force-unlock or
delete an active cache even under disk pressure. Unknown ownership stays pending;
record the exact candidate and blocker. Writing this policy grants no authority
to purge pre-existing host caches or another task's resources.

After cleanup, verify the named targets are gone or reduced, retained evidence
remains readable and unrelated resources are intact. Remeasure directory usage
and filesystem free space; report actual observations separately from estimates.
Open files, filesystem snapshots or shared storage can delay reclaimed bytes, so
a successful deletion is not proof of space recovered. Record remaining managed
usage, retained variants and unresolved cleanup at handoff.

## Source dependencies through Git

When consuming upstream source and its build supports a Git checkout, use a Git
submodule where an upstream Git repository is available. Keep the dependency's
history and revision rather than copying an unversioned source snapshot. Preserve
established SwiftPM, Gradle, NuGet, Composer, npm or Unity integration where package
metadata/resolution is required; do not replace it with a second unmanaged copy.
Document any dependency that cannot use submodules and how it is pinned/restored.

During authorized dependency setup, select a nonignored path such as
`ThirdParty/<dependency>`, add the reviewed upstream URL, check out a verified full
commit and commit both `.gitmodules` and the gitlink. Do not add placeholder
submodules or force-add them under ignored restore directories. Check upstream
licensing, nested submodules and local patches as part of that dependency choice.

After cloning or switching parent revisions, from the repository root run:

```sh
git submodule update --init --recursive --checkout
git submodule status --recursive
```

These commands can download source and check out the commits recorded by the
parent repositories. Inspect dirty submodules before updating; preserve local
work and use no force option. Ordinary restore/build must not use `--remote`:
that follows an upstream branch rather than the parent's committed dependency.
CI must initialize recursively and use the recorded revisions. When a reviewed
dependency URL changes, synchronize local URLs deliberately before updating.
Upgrade by testing and committing a new gitlink plus affected locks/recipe; review
nested revisions too. See the [Git submodule reference](https://git-scm.com/docs/git-submodule).

## Local and sibling dependencies

Preserve established local-path and sibling-repository relationships. Resolve the
actual dependency path from each task worktree before building; a sibling beside
the primary checkout may be absent beside an isolated worktree. Inspect its API
and supported configuration before use. Diagnose a missing path rather than
silently changing manifests, copying a dependency or editing another repository.

Record every tested local dependency's repository, exact commit and dirty state,
including relevant staged, unstaged and untracked source changes, alongside the
consumer revision. A commit SHA alone does not describe modified source; identify
the changed inputs and their effect on reproducibility. Changes to a separate
repository need their own authorized scope and ownership. For authorized changes,
validate the actual combined revisions and preserve both repositories' evidence;
a consumer-only pass does not establish the dependency's independent readiness.

## Verify actual setup

In a disposable clone, initialize recorded submodules, restore with committed pins
and run the actual configured checks. Verify expected outputs are ignored and all
restore inputs remain visible. Rebuild the unchanged variant with its cache and
observe whether the build reuses work; exercise another variant in a separate
directory. Record exact tools, graph, variants, commands and cache observations in
[verification](Verification.md). Template ignore tests establish file matching,
not product reproducibility or cache performance. Follow the
[testing guide](Testing.md) when configuring real commands.

## Feasibility gates

NIO HTTP, TLS, WebSocket and UDP need concrete runtime qualification on Windows
and Android as well as macOS/Linux before adapter selection is frozen. Apple
device and constrained/experimental hosts need their own capability evidence.
Do not preemptively author a second Windows network stack; create a fallback only
for a demonstrated unresolved gap. Compilation alone does not qualify networking.

Swift Crypto availability does not prove DAVE, MLS, XChaCha, truncated tags or
codec support. Establish exact primitive/public-API requirements and official
vectors, then isolate missing owned implementations. A native SDK wrapper, toy
cryptographic substitute or capability stub cannot close these gaps.

Current platform and voice findings, including checks unavailable on the current
host, belong in [platform support](PlatformSupport.md) and the
[parity evidence](Parity/README.md). The baseline includes the macOS development
probe evidence above; it makes no cross-platform adapter, production dependency
qualification or voice interoperability claim.

## Production adapter addition

Verified official latest stable tags on **2026-10-15**:
[NIO 2.104.0](https://github.com/apple/swift-nio/releases/tag/2.104.0)
(released 2026-10-06) and
[NIOSSL 2.37.5](https://github.com/apple/swift-nio-ssl/releases/tag/2.37.5)
(released 2026-09-17). Root requirements use `from: "2.104.0"` and
`from: "2.37.5"` (next-major upper bounds), preserving consumer resolution.
The lockfile records the exact graph tested, with these revisions:

| Package | Version | Git revision |
| --- | --- | --- |
| swift-nio | 2.104.0 | 6db9d9abd92ad7399b8a564cafbb87d3507245fa |
| swift-nio-ssl | 2.37.5 | 322f3c2a4a21df31c84ca416bf65ee5e9059e440 |
| swift-atomics | 1.3.1 | 0442cb5a3f98ab802acb777929fdb446bda11a34 |
| swift-collections | 1.7.3 | 35a1edcb8ebd2bfe251d587f0b69e62af28f508c |
| swift-system | 1.8.1 | 869129b7bf4ecc57b97d0193ad29690ca2134750 |

`DiscordNIOTransport` imports NIOCore/Posix/HTTP1/WebSocket/ConcurrencyHelpers and
NIOSSL. `DiscordUnixPlatform` imports Core/Posix/ConcurrencyHelpers. Test-only
NIOEmbedded is excluded from runtime products. The graph, license files and
bundled BoringSSL revision match the reviewed feasibility graph above; production
TLS uses full verification with no insecure toggle. NIO and SSL require Swift 6.1,
compatible with root 6.4. Root Apple deployment minima remain unchanged; other
hosts have no inferred qualification. No newer stable tag was shown by the
verified latest-release links. The existing Apache-2.0, Swift Runtime Library
Exception, NIO NOTICE and BoringSSL attribution obligations apply to distribution.
There are no dependency migrations for consumers of the portable products.

The independent load package resolves its own graph and remains outside runtime
products. Consumer product selection and exact root revisions are audited separately.

## Products (2026-10-16)

Models selects Core. HTTP and Gateway select DiscordLogging, Core/Models/Transport
and their existing SwiftLog dependency, alongside Swift standard concurrency and
Foundation JSON/date/URL facilities.
Gateway depends on HTTP only for authenticated discovery; HTTP does not import
Gateway or a concrete adapter. The RESTOnly example selects Foundation transport;
the separate load harness adopts HTTP/Gateway explicitly. Existing approved NIO/TLS
versions remain unchanged. Example resolution is pinned independently and build/test
support is excluded from all runtime products.

## Signed ingress addition

The recorded stable [Swift Crypto release](https://github.com/apple/swift-crypto/releases/tag/5.0.1)
was verified as **5.0.1 on 2026-10-17**; its upstream publication date is unknown in
this record. The root requirement is `from: "5.0.1"`, allowing compatible releases
below 6.0.0. `DiscordInteractions` selects `Crypto` for Ed25519 signature
verification and SHA-256 webhook delivery digests, alongside its logging foundation.
The interaction product does not select CryptoExtras or SwiftASN1 products.
Package-level resolution still includes ASN.1
because CryptoExtras declares it; the committed root and HTTPApp lockfiles retain
the exact two new pins:

| Package | Version | Git revision | Selected role |
| --- | --- | --- | --- |
| swift-crypto | 5.0.1 | 1c80d3aff53fedc445b60692980cb4f19a618657 | `Crypto` runtime product |
| swift-asn1 | 1.7.3 | 3b6410f7dee09eb33cdd26260c5fd47fda19b0e2 | Resolved, unselected product dependency |

The pinned [Crypto manifest](https://github.com/apple/swift-crypto/blob/1c80d3aff53fedc445b60692980cb4f19a618657/Package.swift)
requires Swift tools 6.2; ASN.1 requires 6.1, both compatible with the root's 6.4
minimum. Root Apple deployment minima remain unchanged. Darwin's Crypto module
reexports the platform CryptoKit implementation. On Linux, Android, Windows, WASI,
OpenBSD and FreeBSD its selected target conditionally includes CCryptoBoringSSL,
CryptoBoringWrapper, CXKCP and CXKCPShims. The vendored BoringSSL revision is
`0226f30467f540a3f62ef48d453f93927da199b6`; XKCP provenance and notices are
retained in the pinned package's source headers and vendored-source records.
Those edges describe source selection, not compilation or runtime qualification
on those hosts.

The pinned Crypto and ASN.1 top-level licenses are Apache-2.0, linked above.
Crypto's NOTICE and embedded native-source notices also apply to distributions
containing those components; the newer Crypto BoringSSL copy must not inherit
NIOSSL's separate older combined-license description by assumption. The checked
Crypto signing source includes Apache-2.0 and public-domain-origin attribution;
XKCP files carry their own notices. Preserve the applicable exact notices and
review the complete selected binary's attribution on each distributing platform.
The top-level license check is not a complete native redistribution audit.

Real-signature and digest tests run locally on macOS arm64/Swift 6.4. The independent
[HTTPApp](../Examples/HTTPApp/README.md) builds through Interactions/Commands and an
explicit NIO adapter without compiling Gateway, Client, Cache or the umbrella.
REST-only consumers still select HTTP without Crypto or Gateway. No authenticated
example execution, other-host native Crypto build, physical-device result or
voice/MLS interoperability is established by these checks. Existing NIO/TLS pins
are unchanged; see [the interaction guide](Interactions.md) for the implemented scope.

## Supervised composition (2026-10-18)

[Supervised voice](VoiceSessions.md) adds no package dependency or product. Voice
composes existing Core/Models/Transport/Media/VoiceCodecs/VoiceCrypto; DAVE supplies
an adapter over its existing Voice/MLS graph. Main-Gateway commands are injected
and do not introduce a Gateway/Client/HTTP/facade edge. The separate localhost
qualification tool explicitly selects the existing NIO adapter; ordinary VoiceBot
remains adapter-free. The MLS delivery decoder is bounded structural wire splitting,
with authentication still owned by the receiving MLS/DAVE session.

## Development measurement support

The [measurement guide](Measurements.md) describes runtime observer/output
composition separately from development capture and regression evaluation.
Applications explicitly select output products; importing a runtime owner never
selects benchmark packages, a subprocess supervisor or a network exporter.

[DiscordBenchmarkSupport](../Tools/DiscordBenchmarkSupport/README.md) adds no
external package. Load, DSL benchmarks and local voice qualification explicitly
select this separate Swift package for bounded statistics and common report
validation; its Python driver uses the standard library. Runtime manifests and
imports do not select the support library, report CLI or subprocess runner.

The [timing overhead executable](../Tools/DiscordTimingBenchmarks/README.md)
also selects that development support package and the existing logging, output
and transport products. It adds no external package. The optional output product
accepts logging's numeric interval/scalar values; Transport supplies the scalar
conversion without importing or selecting output adapters. Pure runtime products
and the umbrella gain no output, benchmark or subprocess dependency.

The separate [foundation CPU executable](../Tools/DiscordFoundationBenchmarks/README.md)
selects existing Bits, Core, Models, DSL/CommandDSL, Cache and RPC products plus
shared development support. It explicitly selects the existing swift-crypto
package for prepared-fixture SHA-256. No new external dependency or runtime
manifest/import edge is introduced; shared support stays dependency-free.
