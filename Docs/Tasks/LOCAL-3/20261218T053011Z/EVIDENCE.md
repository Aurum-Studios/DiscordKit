<!-- copyright:begin
File: Docs/Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-3 · Acceptance and evidence ledger

[State](STATE.md) · [Implementation plan](../../../Plans/LOCAL-3.md) ·
[Upstream change record](../../../Parity/changes/2026-12-17-upstream-review.md)

All checks ran locally on 2026-12-17 (America/Chicago) on macOS 27.2 arm64 with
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
