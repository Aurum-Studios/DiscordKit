<!-- copyright:begin
File: Docs/Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-3 · Acceptance and evidence ledger

[State](STATE.md) · [Implementation plan](../../../Plans/LOCAL-3.md) ·
[Original upstream record](../../../Parity/changes/2026-12-17-upstream-review.md) ·
[December 22 follow-up](#december-22-application-follow-up)

## Original raw-validation checkpoint

The following original checks ran locally on 2026-12-17 (America/Chicago) on macOS 27.2 arm64 with
Apple Swift 6.4.2. The TeamCity macOS agent shares this host and was running the
2.0.0 certification chain for `411afc1f`, so Swift builds and tests ran under
`nice -n 19` with four jobs. This run started, cancelled and reordered no
TeamCity build.

## Commits

| Phase | Commit | Scope |
| --- | --- | --- |
| Plan | `6e59f361b780c6dbea1fba8db674c31b332b3150` | Plan, state and indexes |
| 1 | `4eb1fcdd2cad77430e409ccd24d481afe5d85df5` | Source snapshot, maintenance record, change record and history |
| 2 | `6e78c981a77d6789cf075148e6ab6a5a65ae92c7` | Archived-thread membership and Activities proxy-ticket guidance |
| 3 | `c23f5b4196db556c9aa71eb361b6bd18cf6951e3` | Component and modal validation, with tests |
| 4 | The commit that adds this ledger | Changelog, migration, guides, roadmap and run records |

## Acceptance

| ID | Result | Evidence |
| --- | --- | --- |
| AC-1 | Met | `release_check.py maintenance` reports 32 sources, reviewed 2026-12-17 and due 2026-12-24. The snapshot generator confirmed all 28 earlier hashes, sizes and blobs. Both upstream heads were unchanged when rechecked. |
| AC-2 | Met | The change record classifies every changed path. `history.json` has the `2026-12-17-upstream-review` entry. |
| AC-3 | Met | Descriptor comments and the channel guide describe both upstream sources. No runtime check changed. |
| AC-4 | Met | `ActivityCatalogTests` covers availability, documented scopes and empty required scopes. |
| AC-5 | Met | `thumbnailSizes` covers 0 through 4, rejects 5, negative, fractional, string and null values, and rejects `size` on a File. |
| AC-6 | Met | Four Collapsible tests cover root and Container placement, item and length bounds, nesting, wrong parents, unknown keys, nulls, legacy messages, the 40-component count, the shared Text Display budget and ID uniqueness. |
| AC-7 | Met | Five Overflow Menu and Menu Action Item tests cover Action Row and Section placement, the five-slot row limit, selects, group and item bounds, each style's field rules, emoji keys, lengths, counts and uniqueness. |
| AC-8 | Met | `colorPickerModalChildren` covers valid pickers, every documented field bound, unknown keys, null, root and legacy-row placement, and duplicate IDs. |
| AC-9 | Met | `incomingProjectionsRetainRawFields` parses the new kinds in messages, a `component_type` 26 click and integer and null Color Picker values. |
| AC-10 | Met for the diff and DiscordModels | No added or removed source line in `Sources` declares `public`, `open` or `package`. DiscordModels public symbol graphs from `411afc1f` and `c23f5b41` sources have the same 6,085 symbols, declarations and relationships. Other modules were not graph-compared. |
| AC-11 | Met | The changelog, draft, migration notes, builder, command-family and interaction guides, and roadmap describe the behavior and limits. Relative links and anchors in all 17 changed Markdown files resolve. |

## Checks

| Check | Revision | Result |
| --- | --- | --- |
| `swift build --target DiscordModelsTests`, then all DiscordModels tests through `swiftpm-testing-helper` | `c23f5b41` sources | 401 tests in 45 suites passed, including 12 new tests. |
| The same for DiscordActivitiesTests, DiscordCommandDSLTests and DiscordHTTPTests | `c23f5b41` sources | 47, 134 and 697 tests passed. |
| Mutation check: allow nine menu items and Thumbnail size 5 | Temporary, reverted | `overflowMenuBoundaries` and `thumbnailSizes` failed as expected. |
| `python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_*.py'` | Phase 4 tree | 261 tests passed. |
| `release_check.py maintenance --repository . --record Docs/Release/maintenance.json` | Phase 4 tree | Passed. |
| `python3 -m unittest discover -s Tools/ci` | Phase 4 tree | 774 tests ran with 9 skipped. One error: `GeneratedTeamCityReleaseWiringTests` needs Maven 3.9, which this host's shell lacks. This run changed no TeamCity tooling. |
| `python3 Tools/ci/documentation_examples.py` | Phase 4 tree | 32 DocC example listings verified. |
| `python3 Scripts/sync_copyright.py` and `git diff --check` | Each commit | Passed. |

The DiscordModels build reports the existing `premiumRequired` deprecation
warnings in `Interaction.swift` and `InteractionRequest.swift`; this run adds no
warning.

## Not run

The complete `swift test`, the Linux suite, the full multi-module symbol-graph
comparison, DocC archive builds, hosted TeamCity certification and any live
Discord or Activity request did not run. They remain separate gates. The
release line, API decision and default REST identification wait for 2.0.0
publication.

## Typed support checkpoint · 2026-12-18

The [typed amendment](../../../Plans/LOCAL-3.md#typed-support-amendment--2026-12-18)
extends the committed raw checkpoint, not its validation claims. The recovered
index and source patches were preserved and reverse-checked against the incoming
state in Git-common `air-workflow/handoffs/LOCAL-3/20261218T053011Z-takeover/`.
The amendment commit is `2377dd20bcf2cb3383e692feee19cfd201fd843e`.

### Implementation and execution

Typed product and guides are committed at
`0bf5b6851615c980b293cd39c805838f17d3b70f`, tree
`e90a9266b7b0ca795e494891fc4796c486678bad`. The test run began before the
commit. The implementation tree written from the reviewed index matches the
commit tree, and the Swift inputs did not change during the run. The
Git-common `validation-inputs.json` binds the base, staged tree, and tested
Swift diff. Its SHA-256 is
`71001c6a165af6548d8266eb57ea1c0e72e2145c4cffd74dd76d31d811989dfa`.

| Criterion | Local evidence |
| --- | --- |
| AC-T1 | Typed model tests cover nested layout projections and exact raw round trips, including future and malformed fields. Outgoing validation still rejects invalid placement, field combinations, numeric IDs and bounds. |
| AC-T2 | Builder tests cover typed and adopted Overflow Menus, automatic V2, explicit legacy rejection, sticky count and group limits, and Collapsible mentions and Thumbnail sizing. |
| AC-T3 | Command tests cover the immediate, deferred and manual menu response paths and no handler or callback for invalid input. Color Picker tests cover required RGB values, optional null and omission, malformed inputs, exact lookup, and validation before codecs. |
| AC-T5 | `nice -n 19 swift test --jobs 4 --no-parallel --force-resolved-versions` exited zero on macOS 27.2.1 arm64 with Apple Swift 6.4.2. The 34 Swift Testing reports totaled 3,150 tests in 363 suites. This is the root package, not the independent authoring packages or hosted selection. |
| AC-T5 | Explicit Swift Testing reruns against the built bundles passed all 403 DiscordModels tests and 142 DiscordCommandDSL tests. The root run also passed the DiscordHTTP and DiscordActivities suites. |
| AC-T5 | The DiscordKitTools Python suite passed 261 tests. This does not overwrite the separate Python CI result below. |

The root Swift log SHA-256 is
`779bcdc4aaab24a593bd582566f181358ba6a73cb6a404eca6f9538f68d7c634`.
The separate Python tooling log SHA-256 is
`b98946a87d6c84ca277b67180354029fe59290a81ab9a7f3b04b8b5637a5ef60`.
The initial Swift build that was interrupted before execution and helper
attempts with no tests are not evidence of a pass.

### Compatibility and reference

- AC-T4: Captured `DiscordModels` and `DiscordCommandDSL` public symbol graphs
  from the exact `411afc1f` archive and the typed source using Apple Swift
  6.4.2, SDK 27.2, targeting `arm64-apple-macosx14.0` with extension blocks.
  The checked comparison finds 97 added symbols and 137 added relationships,
  with no removed or changed declarations, removed relationships, or changed
  module coverage. It rejects `2.0.1` and accepts `2.1.0` for this limited
  comparison. These are policy test inputs, not assigned release versions.
  The 2.0.0 baseline has not shipped; this comparison does not establish a full
  shipped-source, native platform, or ABI result.
- An external public-import `swiftc -typecheck` fixture exhaustively switched
  on all 20 original `ComponentType` cases and four original `ModalInput`
  cases. Three new guide examples type-checked in the same fixture.
- AC-T5 documentation: Scoped curation reached zero drift after updating the
  18 affected reference files. Both affected DocC catalogs converted under
  `--warnings-as-errors`; six representative rendered routes were read back.
  The analyzer's preexisting abstract-coverage notices are not link warnings.
  All 32 source-backed example listings matched. The Node browser suite passed
  42 tests, and maintenance validated 32 sources and the unchanged transition.

### Known baseline findings

With checksum-verified Maven 3.9.16 and Java 21, the local Python CI run
executed 776 tests, with eight skipped, two failures and one error. The
generated TeamCity settings test reports `duplicate generated setting` and the
heartbeat test observes one heartbeat where it expects at least two. Both
reproduced in the exact `411afc1f` archive; the third test, for a probe deadline
after parent exit, passed on targeted reruns on both trees. The original whole
suite remains failed, not a pass on retry. The generated settings test is
updated on upstream `main` in `5b8b9584`; this branch deliberately retains its
original base. No CI scripts, TeamCity settings or provider state were changed.

### Open gates

Independent review has not accepted this candidate. Linux/native hosted
validation, the full library DocC archive, a full API comparison to shipped
2.0.0, and live Discord behavior were not run for this work. Reconcile against
the current integration target and retest before making a release decision.

## December 18 hosted upstream collection

[TeamCity #15 (8050)](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_UpstreamReview/8050)
passed on `main` at `fc3e9f58aa05ce74f8250e54e420390b8cc73bc7`. The
[semantic review](../../../Parity/changes/2026-12-18-upstream-review.md) verified
all 32 source rows from the reported official revisions. The only written
file delta clarifies two component contracts already implemented by LOCAL-3;
both OpenAPI files are unchanged. This refreshes the upstream maintenance
record, not the scoped product evidence above or the pending 2.1.0 Offline
certification.

## Pre-merge 2.1.0 validation

Consolidation commit `d8026b92ec54b952dceb4e1e1067e900a02f2f31` combines
shipped `v2.0.0+8` and the original implementation lineage with the latest
verified maintenance overlay. The [independent review](../../../Reviews/LOCAL-3.md)
found one more decoded-string boundary error. Before the correction, seven
new cases failed on the real compiler: Collapsible labels, descriptions and
nested Text Display content; Overflow Menu headers; and Menu Action Item
labels, descriptions and link URLs. After the correction, all 649 selected
Swift Testing tests passed in 75 suites, including the seven boundary cases.
The strict DiscordModels DocC conversion and output index check passed.

Separate shipped and candidate builds used the authenticated swift.org Swift
6.4.2 distribution and macOS 27.2 SDK. Both external consumer matrices passed.
The 33-module source comparison found 97 added symbols, 137 added relationships,
and no changed or removed declarations. The corrected build reproduced the
candidate API snapshot byte for byte. The [release line](../../../Release/release-line.json)
now binds the verified shipped and comparison digests. This is local macOS
source and behavior evidence, not Linux, live Discord, or hosted certification.

On the consolidated source the Python CI suite reported 780 tests with eight
skipped and no failures; the 73 release-tool tests passed with Maven 3.9.11 and
Java 21.0.11. The JavaScript bridge passed 42 tests, and the maintenance and
32-listing DocC example checks passed. The exact final review and certification
receipts are recorded after sealing the candidate.

## Hosted receipt reproducibility repair

[Offline certification 8066](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_Certification/8066)
failed on `7c17356049454ddda4630f2f9c9d312d2d8de78d`. The [macOS shipped-source job](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_MacBuildPrevious/8058)
compiled and observed the expected two overload ambiguities, but the local and
hosted receipts had different diagnostic hashes. A new build of `v2.0.0+8` on
the pinned swift.org compiler reproduced both old pairs of hashes by changing
only the checkout path in the note locations. The fixture now fingerprints
relative locations after the existing error checks. The normalized receipt
matches both paths; the shipped snapshot, graph and reviewed comparison
digests did not change. The release line updates only the shipped consumer
digest. No library source or public API changed in this repair.

The same required repository-check suite also reproduced a wall-clock cadence
failure on the pre-fix source. Its heartbeat test now advances a controlled
clock while reading a Swift-format marker from a real child process and then
reaping it. It models a late selector wakeup and a costly diagnostic snapshot,
then checks the exact anchored cadence. The new test passed on the unchanged
supervisor and rejected a scratch mutation that scheduled the next heartbeat
relative to the end of each diagnostic snapshot. The production supervisor
is unchanged.

## December 22 application follow-up

The [updated plan](../../../Plans/LOCAL-3.md#december-22-resumption--210)
continues on the `7f1f6bf9d904dfb0399eb502e82242cc60bbb152` settings merge.
The first working checks below cover the two-field proposal from TeamCity #18.
They predate [the later upstream correction](#same-day-upstream-correction)
and do not qualify the revised source.
The local results below are for **working files on top of that commit**, not
the commit itself. The original test run's input is frozen in the local
handoff. The SHA-256 of its path-to-SHA-256 map for the eleven added or
modified Swift source and test files (sorted keys, compact JSON) is
`5c7d42ef805e84a35abd803660dc39b33d5d34d8fc3f22129fca0789711bac4d`.

### Upstream and behavior

- [Upstream Review Evidence #18](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_UpstreamReview/8752)
  succeeded on `main`. All seven artifacts matched by name and size in
  TeamCity and R2. The [semantic review](../../../Parity/changes/2026-12-22-upstream-review.md)
  verified 32 previous and 32 current source blobs. Both official heads
  matched the collector on recheck. The maintenance check passed on December
  22 with one unchanged transition and a December 29 review deadline.
- Before the fix, messages and searches rejected embedded applications with
  `type: null` regardless of project ID presence. The original code also
  ignored malformed project IDs as unmodeled fields. Focused tests reproduced
  both outcomes before implementation. Four additional display-text cases
  failed at the inclusive input byte limit until projection stopped escaping
  decoded text a second time. All 131 focused Swift tests in ten suites passed
  after correction; these are a subset of the full run, not additional tests.
- An external Swift consumer exercised all four combinations of the optional
  IDs with both `4` and `null` across messages, search, guild integration,
  Gateway create/update and attachments. All 48 projections retained the
  correct type and exact project IDs. The original `application` types and
  exhaustive `ComponentType` and `ModalInput` switches compiled unchanged.

### Local verification and limitations

Xcode 27.2 (`27B52`), Apple Swift 6.4.2 (`swiftlang-6.4.2.1.9`), SDK `MacOSX27.2.sdk`,
arm64 macOS 14 deployment target. The native build and tests used locked
dependencies, no experimental prebuilts and serial test execution.

| Check | Observed result |
| --- | --- |
| Root `swift build` and `swift test` | Build succeeded. Swift Testing reported 3,179 tests in 364 suites; 3,177 passed, two opt-in MLS interoperability tests skipped, zero failures. |
| Tools Swift package | 106 tests passed. The first log filter failed on split UTF-8 after the test runner reported success. A separate skip-build rerun with a byte-safe filter exited successfully. |
| Python and browser tests | `Tools/ci` reported 781 tests with eight skips and no failures; all 261 Python tooling and 42 browser bridge tests passed. Maven 3.9.11 and Java 21.0.11 were available for DSL checks. |
| Inventory and generation | Current-date inventory and parity validation passed. All five generated artifacts matched byte for byte. The release dependency graph check passed for 33 products and 14 consumers. |
| Documentation | No missing comments in 12,255 audited callable declarations. All 32 example listings matched. All 33 root catalogs passed curation, strict conversion and merge. The merged navigator contained the new type, properties and guide links. The exact new example compiled and ran. |
| Compatibility | All nine existing consumer fixtures produced the expected Xcode results, including the three deliberate pre-2.0 diagnostics. Across 33 runtime modules, the development comparison to `v2.0.0+8` added 115 symbols and 161 relationships and changed or removed none. Only `DiscordModels` differed from the prior 2.1.0 source snapshot. |

After the full run, updates to the written evidence and the `Application`
comments distinguished stable and private response fields. A comparison of
the Swift inputs excluding documentation comments found no other changes.
The follow-up selection passed 166 tests in 13 suites, including the full
guild model and snowflake checks. The consumer probe and guide example ran
again, the source API snapshot was byte-identical, and the updated Models
catalog passed strict DocC conversion and a rendered-link check.

The offline guide preview rendered but reported two source links to the
new review file, which does not exist at the base commit. Verify again at
the sealed revision. No guides were published. The Xcode comparison did not
authorize a change to the component-only release decision. The separate
pinned check below supersedes that decision.

### Independent review follow-up

After [review of the first working snapshot](../../../Reviews/LOCAL-3.md#december-22-working-source-review),
the test-only follow-up added a direct rejection of `application: null` on
`Message`, a padded-ID preservation check and malformed-ID cases through
attachments and Gateway updates. The test file's SHA-256 is
`392753b09ea282181392fc86e9df1485514d6b352301ec7cbf4b5d87cf99ecc9`.
No runtime behavior changed. The updated targeted selection passed **167
tests in 13 suites** on Xcode Swift 6.4.2; the documentation audit found no
missing comments in 12,256 declarations. These reruns do not increase the
earlier full-suite total or certify the successor commit.

### First pinned comparison (superseded)

The signed swift.org `swift-6.4.2-RELEASE` compiler built the reviewed
source and tests on macOS arm64 with the `MacOSX27.2.sdk` SDK. The test
input is the replayed working tree `3da74600a63332e0263d7f74c83b961c5ac44648`
over `7f1f6bf9`, before this release-line and documentation update. SwiftPM
used the committed dependency pins and the native build system. All 33
runtime modules targeted macOS 13; the 34 test modules and the external
fixture compilation targeted macOS 14. No system toolchain was replaced.

The first comparison retained the previous release `v2.0.0+8`, its exact
commit, tree, lockfile, source snapshot, graph and consumer digests, and
the same compiler policy. The old comparison reproduced from the retained
inputs. In this first proposal, the additions were confined to
`DiscordModels` and `DiscordCommandDSL`:

| Compared with | Added symbols | Added relationships | Changed or removed declarations |
| --- | ---: | ---: | ---: |
| Shipped 2.0.0 | 115 | 161 | 0 |
| Previous 2.1.0 candidate | 18 | 24 | 0 |

No modules or relationships were removed. This proposal added only Models
members, a partial application type, and its conformances over the previous
candidate. Its superseded comparison SHA-256 was
`205314897ea2809e0c7b615f9abe66012b064c80383ff66269e0bac5e7b13127`.
The pinned compiler's normalized snapshot and comparison matched the
development results byte for byte. The [migration guide](../../../Migration.md#210-embedded-applications)
describes the handling of invalid project IDs without a source-breaking
property change. All nine existing external fixtures behaved as expected;
the additional 48-case consumer, both exhaustive switches and the guide
example passed on the pinned build. The structured local run reconciled
3,178 passed tests with two opt-in exclusions among 3,180 discovered. This
was not a hosted run or the final release comparison.

### Same-day upstream correction

The [later review](../../../Parity/changes/2026-12-22-upstream-review.md#later-correction--322081)
checked both direct parents and all 32 pairs of source objects. Only two
documentation files and the two OpenAPI files changed. This is separate
from the hosted #18 evidence. The revised tests first reproduced rejection
of a null or opaque retired key on partial applications. The existing
full-application accessor control passed on that same pre-fix build.
The correction removes both unshipped accessors, not the shipped API.

On the revised source and test tree `4e208cdebc385612faca2ba99a1e34ec47f28f83`,
all 169 selected tests in 13 suites passed with the same signed Swift 6.4.2
toolchain. Both cases for the retired key and the old-accessor control passed.
An external consumer checked 144 combinations: six response paths, three
type values (known, future and null), Conjure present or absent, and four
states of the retired key (omitted, decimal string, null and opaque object).
The example, both exhaustive switches and all nine release fixture checks
passed on this source. These checks precede the final record updates.

The 37 fresh symbol graph files cover 33 public modules. The only delta
from the unshipped proposal is the removal of the two proposed properties
and their membership relationships. The shipped `Application` property
is unchanged. Versus `v2.0.0+8`, the revised snapshot adds 113 symbols and
159 relationships with no changed or removed declarations, modules or
relationships. Compared with the component-only candidate, the additions
are 16 symbols and 22 relationships, all in `DiscordModels`. The [release
line](../../../Release/release-line.json) now binds the canonical comparison
`e990f0cedbfc13f03251f6e8cca962b5a2dc5ba466fb513399eacd9be3754781`.
The required increment remains minor. The shipped pins and compiler policy
are unchanged. These results do not establish hosted certification.

### Corrected local test run

On that same corrected Swift input, SwiftPM discovered **3,182 tests** in
34 modules. The signed Swift 6.4.2 run passed all **3,180 eligible tests**
across 10,494 cases. The two opt-in MLS interop tests were the only declared
exclusions. Reconciling the event stream with discovery using
`Tools/ci/test_results.py` found no omissions or unexpected failures. The
targeted 169 tests above are a subset, not additional coverage. The event
stream SHA-256 is
`a35f2cda8cd3c1f5d8328808486b3e47f50bf75fecc4953e54f47155fdcf05c9`.
The Git-common handoff preserves the inventory, logs, events and reconciled
result under `dec22-pinned/late-root`. This is local macOS evidence, not
a Linux run, a live Discord test or a release approval.

All 33 root DocC catalogs converted with warnings as errors and merged.
The rendered navigator check covered 15 nodes and all six application links
from the resource guide. It found the full application's legacy accessor and
no retired accessor on either new partial view. Local DocC curation found
no drift. The documentation audit found comments on all
12,258 explicit callables. The 32 example listings and the dependency graph
for 33 products and 14 consumers passed their checks. The independent
DiscordKitTools package passed 106 tests (645 cases) with no exclusions.
Inventory and parity checks passed, and all five generated files were unchanged.

The maintenance gate uses the existing source rows to check both snapshots.
After a direct comparison identified four stale bindings, the two written
references and both OpenAPI URLs were bound to the later review. The other
28 rows still bind #18. Substituting one incorrect digest at a time in
memory caused all 32 checks to fail on the expected evidence file. The
unmodified record passed with the original December 29 deadline. These
are checks of the reviewed changes, not a claim of complete Discord parity.

## Invite application boundary correction

The [independently reviewed predecessor](../../../Reviews/LOCAL-3.md#december-22-sealed-source-review)
was `1607fb3b28848cec9ee8160f3d00633c43faf1f1`. Its sealed snapshot matched
the tested one. A clean local rebuild of `v2.0.0+8` reproduced the pinned
shipped graph and all nine consumer fixture outcomes. The local release
verifier rejected the stale decision and accepted the current minor line.
Offline verification of 42 guide pages at the commit found no link warnings.

[Certification 8768](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_Certification/8768)
failed for a separate reason. In [Linux release job 8770](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_ReleaseCompilation_virtual_LinuxBuildRelease_V__1/8770),
all three Swift builds completed but four Ubuntu package versions and their
library digests changed between the initial and final runtime checks. The
producer correctly withheld the archive. No CI acceptance rule changed.

The invite check used the same compiler against the reviewed code. Six
external cases failed at the exact byte limit: direct `name` and `description`
on the channel and Gateway invite application views, plus a full target
description in each parent. All six decoded at the default bound, and all
six rejected a budget one byte too small. The message and integration
controls passed at the exact limit. The new Swift tests reproduced three
`invalidResponse` failures before the correction.

On tree `e7c8dfed92c278d6643894dea81f5b3b7b4ee2eb` (only the two changed
decoders and the [test file](../../../../Tests/DiscordModelsTests/ChannelInviteTests.swift)
over `1607fb3b`), all six cases and both controls passed. The focused Swift
selection passed 111 tests in nine suites. The fix reads the exact parsed
text without duplicating the byte charge. It does not promote invite project
keys to typed fields or relax null, type, size or raw-data checks.

The complete pinned root run on that input discovered 3,184 tests across
34 modules. All 3,182 eligible tests passed (10,497 cases); only the two
declared opt-in MLS tests were excluded. The Swift Testing event stream
SHA-256 is `823be361bd75067339e17ef3c498ba7bf6bf69c98b82fc81b0093eb39ff185db`.
The two added methods account for three cases. The 111-test selection and
its logging recheck are not additional coverage. All 37 fresh graph files
normalized to a 33-module API snapshot byte-identical to the predecessor.
The pinned minor comparison and release line therefore remain unchanged.
This is local evidence only. No hosted result transfers to a new commit.

## Repository check repair

[Certification 8793](https://ci.aurum-studios.com/build/8793) on the
[reviewed invite correction](../../../Reviews/LOCAL-3.md#invite-projection-review--december-22)
had 12 successful prerequisite jobs: both platform checks, all nine builds
and the offline guide check. [Repository Checks 8802](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_RepositoryVerification_virtual_CheckSource_V__1/8802)
reported a setup error in `GeneratedTeamCityReleaseWiringTests`. Its Linux
Maven repository could not supply `configs-dsl-kotlin-parent:1.0-SNAPSHOT`
offline. No native test or export job completed. This was not a recurrence
of the earlier Linux release compilation failure.

On macOS with Java 21.0.11 and Maven 3.9.11, the unchanged wiring suite
reproduced the setup error with an empty Maven repository and passed with
a warm one. Generating the TeamCity 2026.2 DSL from the same POM populated
the empty repository and all four wiring tests passed offline. With only
the parent removed from that disposable cache, the failure recurred. The
revised `workflow` preflight restored a byte-identical parent and the same
four tests passed again. The real release-wiring test remains unchanged.

The pipeline regression failed before setup was added. A second negative
control showed that placing setup diagnostics under `preflight/` could
mask missing repository output. With separate output paths, the 21 focused
tests passed, including setup failure on retry, missing check artifacts,
receipt handling and non-repository jobs. On the same CI code, the full
six Python suites reported 1,183 tests: 1,175 passed and eight skipped.
All 42 browser checks passed on Node.js 24.22.1. Source inventory,
documentation examples and the 32-source maintenance check passed locally.
The focused tests are not additional full-suite coverage. No Swift source,
versioned settings, release line or agent assignment changed in this repair.

## WSL certification transfer

The review of the [release path](../../../CI.md#certification-chain) found
that both native Linux and Windows WSL can run certification. Both release
jobs select the receipt and two proof directories from the same chain.
On `4b1f4de2`, an isolated Bash run of the WSL staging logic returned just
`certification.json` from a complete 12-file gate fixture. The offline
promotion verifier rejected the transfer. This was not the cause of 8793:
that chain stopped before it could run certification.

With the bridge correction, the same probe transferred all 12 files
byte-for-byte and the promotion verifier accepted the test fixture. A
second copy test used the 11 retained macOS compiler proof files for
`3f0a29a3` and a marker instead of a hosted certificate. All 29,562,714
proof bytes matched and the local proof verifier passed. The regression
tests also cover unrelated output, a failed job and each missing directory.
All 40 focused checks passed. The full CI Python suite reported 785 tests:
777 passed and eight skipped. These checks ran on macOS, not Windows or
WSL. They do not establish a hosted result or promotion.

## Restored audit deadline

[Certification 8830](https://ci.aurum-studios.com/build/8830) on
`93518054255d076f5e6538732289d52715db85f1` passed both platform checks,
all nine builds, both repository checks and both core test jobs. The
[repository job](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_RepositoryVerification_virtual_CheckSource_V__1/8839)
ran on WSL, including real Maven setup. The macOS API decision reproduced
the pinned minor comparison. The aggregate did not run, so this result
does not test return of the certification bundles from WSL.

[Linux package tests 8825](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_LinuxTestTooling/8825)
passed the 216 load tests, both timing smokes and 106 tooling tests. The
first restored audit command, `documentation`, timed out at 120.015 seconds.
Its receipt records `timingSmoke`, `deadlineSource: operation` and
`timeoutCategory: execution`. The group had a separate 300-second deadline.
The macOS package job was interrupted by cancellation. Neither the exports
nor certification completed.

The old planner treated all four Swift audit commands as timing smokes.
A one-worker macOS restore of the original revision reproduced that
classification but finished the ordinary scan in 42.461 seconds. A larger
local control used the same restored executable and four copies of the
1,045 Swift files. The old limit stopped the scan at 120.011 seconds. With
the helper limit it finished in 166.351 seconds, auditing 49,040 callable
declarations with no missing comments. This is a deadline experiment, not
a prediction of Linux performance or an increase in project coverage.

The new planner tests failed on the original implementation and passed
after the correction. They check the command inventory, unchanged smoke
limits, one absolute audit deadline and rejection of insufficient reserves.
The 600-second group and 2,520 seconds of reserves fit the existing
3,600-second audit envelope. The local CI Python suite reported 788 tests:
780 passed and eight skipped. Hosted validation of the successor is separate.
