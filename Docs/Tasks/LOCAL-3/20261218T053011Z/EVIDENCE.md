<!-- copyright:begin
File: Docs/Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-3 · Acceptance and evidence ledger

[State](STATE.md) · [Implementation plan](../../../Plans/LOCAL-3.md) ·
[Upstream change record](../../../Parity/changes/2026-12-17-upstream-review.md)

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
