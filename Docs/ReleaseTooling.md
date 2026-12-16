<!--
File: Docs/ReleaseTooling.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Release validation tools

Release tools audit product isolation, source compatibility, documentation,
reviewed protocol records and excluded qualifications. The validation scripts
use the Python standard library; graph and source API checks write only their
requested local outputs, while the CI driver writes under `.build/teamcity`.
The manual publication helper described below
creates release assets, a Git tag and a GitHub release when dispatched.
Consumer builds do not run the tools, fetch documentation or regenerate source.

The current root API candidate is **2.0.0**. Macro and extension packages have
independent baselines. A passed local check establishes its recorded scope; it
does not establish publication, a hosted CI run, platform/runtime qualification,
live Discord interoperability or independent cryptographic approval.

## Manual GitHub releases

1. In TeamCity, open the finished, successful **Offline certification** build
   on `main` that you want to release.
2. Choose **Actions → Promote → Release — GitHub**. Enter **Release
   version** as `major.minor` or `major.minor.patch`, with an optional leading
   `v`. Use nonnegative decimal integers without leading zeroes. TeamCity
   appends the selected certification's displayed build number as `+build`.
3. Submit the promotion. The configured approver must approve the deployment
   in TeamCity before it can publish.

For example, entering `1.2` on certification build `#1` creates the tag
`v1.2+1` at that build's commit and the release **DiscordKit 1.2+1**. SwiftPM
gives releases with the same base and different build metadata equal version
precedence. Choose the base version using the source API compatibility policy
below. Macro and extension packages retain independent baselines.

The release uses the current release tooling and reuses the selected
certification, including an older finished build whose commit is still on the
default branch. TeamCity transfers the selected build's `certification.json`
as a same-chain artifact and supplies its build metadata through the native
dependency. **Subtask — Prepare GitHub Release** validates the receipt against that
metadata, runs the release tool tests, and archives the exact certified Git
tree. After the preparation dependency finishes, the deployment downloads all
three assets using its exact TeamCity build ID and temporary TeamCity build
credentials. It rechecks the assets, recorded certification and default-branch
membership before making GitHub writes.

The `v1.2+1` release contains the following files. Asset names spell the build
suffix as `-build.1` so GitHub preserves the filenames used in the checksum
and manifest.

- `DiscordKit-1.2-build.1-source.tar.gz`, a platform-neutral SwiftPM source
  archive under one top-level directory. It preserves tracked root and nested
  package files, manifests, committed dependency pins, documentation, licenses
  and attribution notices. Local `.air`, `.build` and `.swiftpm` state is
  excluded. Consumers resolve dependencies from the committed pins and compile
  the source for their platform.
- A SHA-256 checksum sidecar for the source archive.
- A JSON manifest recording the version, tag, full revision, archive name and
  SHA-256. The manifest retains `1.2+1` as the version. The `ciRun` object
  identifies the successful TeamCity build, VCS root, branch, and checksum of
  the certification receipt.

Preparation reads GitHub repository metadata. Publication uses a
repository-scoped GitHub App token on the configured Linux agent.
GitHub API reads in both TeamCity jobs retry hostname lookup failures after one
and two seconds. If DNS still fails, check the hostname in the build log from
the Linux agent. The agent needs to reach `api.github.com` and
`uploads.github.com` before running the promotion again.
[TeamCity setup](TeamCitySetup.md#enable-github-release-publishing)

Publication runs are serialized. Any existing tag, release, or draft blocks
reuse of that version. The deployment creates the tag, uploads all three assets
to a draft, verifies each size and digest with GitHub, and publishes the draft.
An interruption can leave a tag or partial draft. Inspect the TeamCity build and
GitHub's tag, release, and asset state before choosing a new version or manually
recovering the interrupted release.

## Dependency and product isolation

```sh
python3 Tools/DiscordKitTools/scripts/release_check.py graph --repository .
```

The audit evaluates root, example, macro, extension and benchmark manifests with
`swift package dump-package` using temporary writable caches. It compares targets,
direct dependencies, products, source roots and resolved package identities/URLs
to the reviewed release policy. Every resolved pin needs an exact revision.

Actual Swift imports are inspected in every conditional compilation branch.
An imported module must be a direct dependency or an allowed system module.
The lexical scan handles comments, strings, interpolation and regex literals;
compilation remains necessary to establish Swift validity. Product closures and
consumer selections must exclude forbidden modules. Test support never enters a
public product. Macro/extension packages remain explicit downstream selections;
runtime products select no compiler plugin, SwiftSyntax or benchmark tooling.

## Source API baselines

Emit fresh compiler graphs and compare them to the locally reviewed shipped
root baseline. The [release line](Release/release-line.json) pins the local
`v1.1.69` tag, peeled revision, graph and snapshot digests, Swift compiler,
SDK, target and reviewed 2.0.0 comparison digest. A later source API change
requires a new graph and migration decision. At a release checkpoint,
independently verify the authoritative
previous stable release and update the reviewed baseline if it changed. The
local tag alone does not establish that shipping fact.

```sh
python3 Tools/ci/emit_symbol_graphs.py --jobs 5
python3 Tools/DiscordKitTools/scripts/api_baseline.py snapshot \
  --repository . --symbolgraphs .build/out/symbolgraph \
  --version 2.0.0 --output /tmp/discordkit-current-api.json
python3 Tools/DiscordKitTools/scripts/api_baseline.py check \
  --baseline Docs/Release/api-baseline-1.1.69.json \
  --candidate /tmp/discordkit-current-api.json --version 2.0.0
```

The [0.18.0-to-0.19.0 comparison](Release/publication-api-comparison.json)
records the historical pre-1.0 minor increment. It cannot substitute for
the shipped 1.1.69 comparison. The macOS prior-release build produces
`previous-release/{producer.json,previous.json,shipped.json,graphs.tar.gz}`
from an isolated tag export after platform qualification. TestCore verifies
its same-chain build ID, revision, toolchain, graph and fixture digests, then
publishes `api-compatibility/` with the release line, both snapshots,
comparison, fixtures, identity and decision JSON. A missing or mismatched
file blocks that job. The local Swift 6.4.2 evidence is distinct from
the hosted pinned toolchain and must be reproduced there.

Use the directory printed by SwiftPM if it differs. Compile for the same target,
architecture and deployment scope as the baseline. Preserve older versioned
baselines for compatibility review; record a new baseline only after reviewing
the changed API and semantic version. Do not rewrite a baseline to accept drift.

The macro product has a separate snapshot excluding compiler-plugin internals:

```sh
python3 Tools/ci/emit_symbol_graphs.py --repository Packages/DiscordDSLMacros --jobs 5
python3 Tools/DiscordKitTools/scripts/api_baseline.py snapshot \
  --repository . --authoring-package Packages/DiscordDSLMacros \
  --symbolgraphs Packages/DiscordDSLMacros/.build/out/symbolgraph \
  --version 0.15.0 --output /tmp/discordkit-current-macros-api.json
python3 Tools/DiscordKitTools/scripts/api_baseline.py check \
  --baseline Docs/Release/api-baseline-macros-0.15.0.json \
  --candidate /tmp/discordkit-current-macros-api.json --version 0.15.0
```

Extension libraries use the same separate-package mechanism:

```sh
python3 Tools/ci/emit_symbol_graphs.py --repository Packages/DiscordDSLExtensions --jobs 5
python3 Tools/DiscordKitTools/scripts/api_baseline.py snapshot \
  --repository . --authoring-package Packages/DiscordDSLExtensions \
  --symbolgraphs Packages/DiscordDSLExtensions/.build/out/symbolgraph \
  --version 0.15.0 --output /tmp/discordkit-current-extensions-api.json
python3 Tools/DiscordKitTools/scripts/api_baseline.py check \
  --baseline Docs/Release/api-baseline-extensions-0.15.0.json \
  --candidate /tmp/discordkit-current-extensions-api.json --version 0.15.0
```

Build and test independent packages. Run
`python3 Tools/ci/dsl_extension_fixtures.py --repository .` to verify external
adoption and missing/wrong typed dependencies. Macro compile fixtures check actual
signatures and generated behavior separately from text expansion.

Snapshots normalize graph shards, including external-type extensions, and reject
missing modules, conflicting duplicates and mixed platform scopes. They retain
signatures, defaults, access, constraints, availability and relationships. Source
locations and documentation do not affect signatures.

Removed APIs, changed signatures/availability/constraints, removed relationships,
new protocol requirements and enum cases conservatively require a major version
increment, or a minor increment before 1.0. Other additions require a minor
increment. Identical APIs permit a patch increment or same-version revalidation.
The checker accepts stable three-component versions. Source comparison does not
prove behavioral or binary compatibility. Compiler/SDK changes and other platforms
need separately reviewed compiler-produced evidence.

## Reports and explicit exclusions

```sh
python3 Tools/DiscordKitTools/scripts/release_check.py report --repository . \
  --report Docs/Release/publication-report.json
```

Reports identify candidate version, verification date, protocol versions, required
checks, evidence and supported claims. Each evidence object has a repository-relative
path and exact SHA-256. Missing/changed files, duplicate keys, path traversal and
escaped symlinks reject validation.

A check is `passed` only with scoped evidence. An unavailable check is `unverified`
with a reason and its canonical ID in `excludedClaims`. Every support claim names
passed check IDs and cannot depend on an unavailable check or contradict a global
exclusion. Unknown checks and failed status reject the report. Correct a failed
check or accurately exclude it; changing status does not create successful evidence.
A report with no passed checks can make no support claims. Hashes establish exact
evidence membership, not semantic accuracy, execution or independent attestation.

## Upstream review and dated transitions

```sh
python3 Tools/DiscordKitTools/scripts/release_check.py maintenance --repository . \
  --record Docs/Release/maintenance.json
```

Upstream review must be current, with its next deadline at most seven days after
its recorded date. Source rows bind exact evidence. The read-only maintenance
workflow fetches official material and publishes differences for human review;
it never applies protocol changes automatically or infers review from a hash.

Record upstream announcement/effective dates separately from local support dates.
Unknown upstream dates remain unknown. Dated transition fixtures include preceding
and effective days, with classifications computed from dates. The announced
`2026-11-16` HTTP channel-obfuscation transition has a source-linked fixture and
Swift regression tests. Future-effective behavior remains distinct from active
behavior. Use `--as-of YYYY-MM-DD` only to reproduce an older review; publication
requires current verification, and changing a date does not refresh evidence.

## Validation

```sh
python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_*.py'
```

Tooling tests cover import isolation, manifests/cycles, consumer selection,
evidence/path safety, excluded claims, source freshness, transition dates,
graph shards and conservative semantic versions. Root Swift, generation, parity,
DocC, examples, browser, load and platform checks retain independent scopes.
See [continuous validation](CI.md) and [release records](Release/README.md).
