<!-- copyright:begin
File: Docs/Plans/LOCAL-3.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-3 · December 17 upstream review follow-up

## Identity and approval

| Record | Value |
| --- | --- |
| Task | `LOCAL-3`, the explicitly tracker-free local task "DiscordKit 2.0.1". No YouTrack issue exists or is created. |
| Run | [20261218T053011Z](../Tasks/LOCAL-3/20261218T053011Z/STATE.md) |
| Repository and base | [DiscordKit](https://github.com/Aurum-Studios/DiscordKit), local `main` at `411afc1fd9f2707b73f073df2b61726bb9cfbc54` (the 2.0.0 certification candidate) |
| Workspace | `LOCAL3`; planning on `plan/LOCAL3`, implementation on `impl/LOCAL3`, each at the same relative path under the DiscordKit worktree root |
| Trigger | TeamCity **Qualification — Upstream Review Evidence** build 7861 (number 13), started by the user at 2026-12-18 05:21 UTC on `411afc1f` |
| Approval | The user asked for 2.0.1 implementation from that evidence. Their request authorizes this plan and every phase below. Push, merge, tags and TeamCity runs need separate approval. |

The standard checkout stays on `main` at the base, untouched. Certification of
that commit was running when this plan was written. This run keeps Git,
TeamCity and release state for 2.0.0 unchanged.

## Typed support amendment · 2026-12-18

The raw-only work below is the completed first checkpoint, ending at
`7266a8aabe2848ae109e478145f3f83c81e39f3b`. The user asked for full support
without routine major-version increments, then authorized the new coordinator
to resume the stopped implementation in the same `impl/LOCAL3` workspace.
This amendment supersedes the raw-only scope and its no-additions acceptance
criterion for the new candidate. The original plan and evidence remain bound
to their original commits.

| ID | Acceptance for the resumed implementation |
| --- | --- |
| AC-T1 | Expose the documented wire kinds and nested Collapsible items, Overflow Menu groups, Menu Action Item styles, Thumbnail sizes and Color Picker values. Preserve exact raw data and forward-compatible decoding. |
| AC-T2 | Compose the new shapes without hand-writing JSON. Automatic message mode recognizes an Overflow Menu in a row; explicit legacy mode still rejects it. Models remain authoritative for placement, lengths, IDs, counts, text and request validation. |
| AC-T3 | Admit Menu Action Item clicks by exact ID and kind through the existing response lifecycle. Admit selected and optional empty Color Picker values through the existing modal schema, before codecs and user work. |
| AC-T4 | Keep existing `ComponentType` and `ModalInput` cases and public signatures. Check an exhaustive-switch consumer as well as the scoped public API diff. Document the version requirement separately from the implementation. |
| AC-T5 | Re-run affected local suites and documentation checks; bind the outcomes to the candidate and distinguish the missing hosted and live gates. |

Use an extensible `ComponentKind` projection for the new wire codes rather
than widening the original `ComponentType` enum. Use the same value-type
approach for Thumbnail sizes and Menu Action Item styles: even new enum cases
are classified as breaking by the checked API policy. Keep `ModalInput` intact and
admit Color Pickers through a separate typed field in the same schema. Route
menu clicks through the same exact-ID preparation as buttons and selects.
This retains the typed follow-up without breaking consumers' exhaustive
switches or adding requirements to their handler and codec conformances.

The new APIs are additive, not a patch under the current release policy.
Keep `LOCAL-3` and its historical 2.0.1 task identity; do not change the policy,
release line, REST identification, tag, or publish a version in this work.
Release selection and comparison to the eventual shipped 2.0.0 are separate.

Finish models, builders and routing with focused regression coverage, then
reconcile the guides and validation receipts. Use one bounded SwiftPM build
root and one product writer. Do not start or interfere with TeamCity runs.

## Release preparation decision · 2026-12-18

Carson selected **2.1.0** to retain the typed APIs and the existing minor-version
requirement. `LOCAL-3` keeps its original local identity. Compare against the
literal shipped tag [`v2.0.0+8`](https://github.com/Aurum-Studios/DiscordKit/releases/tag/v2.0.0%2B8)
at `fc3e9f58aa05ce74f8250e54e420390b8cc73bc7`. Review the combined candidate and
recompute the release line on the pinned compiler before adding a new release
decision. The independent [upstream collection](../CI.md#maintenance-and-timing),
exact candidate certification, and separately approved publication are distinct
gates. Do not advance the maintenance record based on a failed or missing hosted run.

## December 22 resumption · 2.1.0

Resume the same tracker-free run on `integrate/2.1.0`. The previous candidate
was `264fcfe6`; its certification was canceled. The only intervening change on
`main` was the TeamCity artifact storage rotation. Keep that change in the
candidate, but retain **`v2.0.0+8`** as the shipped Swift API baseline.

1. Reconcile [upstream evidence #18](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_UpstreamReview/8752)
   with the [December 18 snapshot](../Release/sources/2026-12-18-upstream-review.json).
   Check every maintained blob, both OpenAPI variants, all other changed
   paths and the dated transition. Separate SDK announcements and example
   corrections from changes to the library's wire contracts.
2. Support the two optional project IDs on embedded message and integration
   applications. Keep the shipped `application` property types intact. Scope
   nullable application `type` to application objects, including message
   search, Gateway and attachment paths. Do not change unrelated resources or
   accept malformed IDs. Preserve the original bounded JSON and redaction.
3. Test the nullable-type failure before the correction, then cover omission,
   explicit null, future integer types, mixed project ID presence, exact
   unsigned bounds and invalid inputs. Include the full messages that carry
   these objects. Keep ordinary tests offline.
4. Update reference pages, migration, change records and the maintenance
   inputs. Verify the candidate's complete Swift API comparison and consumers
   on the pinned release compiler. Require independent review, then one
   regular TeamCity certification on the reviewed branch revision. Recheck
   both official heads before integration. Main certification and operator
   promotion are distinct later gates.

### Same-day API correction

After evidence #18 and before certification, Discord revised both OpenAPI
files again in [322081](https://github.com/discord/discord-api-spec/commit/860a27080be053cf05dc1a7f810eec5e0631ef43).
This supersedes the two-field assumption in steps 2–3. Only `conjure_project_id`
remains in the current schemas. Do not ship new `vibegrationsProjectID`
accessors on the partial applications. Preserve an old value there as raw
data, and preserve the already shipped `Application.vibegrationsProjectID`
and its decoding rules for source and payload compatibility. Exercise
absence, both historical and current responses, invalid Conjure IDs and
opaque values on the retired key. Rebuild the comparison and repeat the
affected checks and review. Keep hosted collection and later direct-source
observations distinct.

### Invite application follow-up

Apply the same input-byte rule to the `InviteApplicationResponse` projections
used by channel invites and Gateway `INVITE_CREATE`. Test direct and nested
decoding at the exact document size and one byte below, as well as omitted,
null and malformed text. Preserve the existing partial types and raw project
fields. This correction changes no request, release policy or CI setting.

### Repository check on a fresh agent

After [certification 8793](https://ci.aurum-studios.com/build/8793), reproduce
the missing Maven parent with an empty repository. Have `CheckSource` run
the existing workflow preflight before its offline release-wiring tests on
both native Linux and WSL. Keep dependency setup supervised, outside ordinary
tests and within the job deadline. Verify failure prevents the checks and
success receipt, a retry cannot reuse stale evidence, and other jobs do not
need Maven. Keep the agent pool, versioned settings and release rules intact.
Require fresh independent review and exact-head qualification.

### Certification transfer on WSL

Exercise the Windows agent's Bash staging step with the actual certification
gate and offline promotion verifier. A successful transfer must return
`certification.json`, `api-compatibility/` and `previous-release/` intact.
A failed job or missing proof directory must not return a success receipt.
Keep the publication checks, agent selection and approved release line
unchanged. Distinguish a local staging test from a hosted WSL run.

### Restored tooling audit deadlines

Reproduce the operation classification from [Linux package job 8825](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_LinuxTestTooling/8825).
Use the existing helper deadline for each restored audit, not the timing
smoke deadline. Budget for the full source scan and the remaining checks
under one elapsed limit. Preserve every command, pinned build input,
identity check, reserve, smoke limit and enclosing job timeout. Test the
planner, shared deadline and refusal when reserves no longer fit. Run the
actual restored audits, then verify a newly reviewed candidate in TeamCity.

## Problem and intended behavior

This and the sections below record the original raw-only checkpoint plan.

Build 7861 compared the original October pins with Discord's written
documentation at
[`564757924c5d6972dace5cbffe7f7dd57cf24534`](https://github.com/discord/discord-api-docs/commit/564757924c5d6972dace5cbffe7f7dd57cf24534)
and both OpenAPI specifications at
[`1d9e9cc2ed937baa4d584a1d0fdc885979ea78cf`](https://github.com/discord/discord-api-spec/commit/1d9e9cc2ed937baa4d584a1d0fdc885979ea78cf).
The [December 16 review](../Parity/changes/2026-12-16-upstream-review.md)
already covers written `b8ab462b` and specification `215cac9b`. The new delta
consists of four written commits and one specification commit.

| Upstream change | Current DiscordKit behavior | 2.0.1 response |
| --- | --- | --- |
| [Collapsible, Overflow Menu, Menu Action Item, Color Picker and Thumbnail `size`](https://github.com/discord/discord-api-docs/commit/564757924c5d6972dace5cbffe7f7dd57cf24534), mirrored by spec `1d9e9cc2` | Incoming types 24, 25, 26 and 28 already survive as unknown components with exact raw fields. `MessageComponent.validateMessage` and `InteractionModal` reject them and also reject Thumbnail `size`. | Validate and accept the documented shapes through existing raw `MessageComponent` composition. Keep incoming projection unchanged. |
| [Thread membership on archived threads](https://github.com/discord/discord-api-docs/commit/23583094432999e81517bf63db918eb9ce1050c6) | Join, leave, add and remove descriptors say the thread must be unarchived. Nothing enforces it. | Correct the comments and the channel guide. Record that the endpoint reference still says otherwise, and that Discord decides. |
| [Proxy authentication and `requestProxyTicketRefresh`](https://github.com/discord/discord-api-docs/commit/7cb2110e5f5ff5346f19c59afb7188e95c3bbaba) | The command codec exists. Its host availability is `sourceOnly` and its scopes are undocumented. No proxy-header verifier exists. | Classify the command as documented on Web, iOS and Android with no scopes. Document the `authenticate` precondition. Record the beta proxy-header verification as not implemented. |
| [Age-restricted labels guide](https://github.com/discord/discord-api-docs/commit/e45ee28396927299f312f144bfd6762bfa00ef62) | No DiscordKit surface. | Record as Developer Portal policy with no local contract. |

### Version boundary

The [release policy](../Release/README.md#required-checks) forbids added or
changed public API in a patch. The [API comparison](../../Tools/DiscordKitTools/scripts/api_baseline.py)
treats a new enum case as breaking. Typed `ComponentType` cases, models and
command DSL handlers for the new components therefore require a major release.
They are excluded here and recorded on the roadmap. This run adds no public,
open or package declaration. It also leaves existing public signatures unchanged.

## Acceptance criteria

| ID | Observable outcome | Verification |
| --- | --- | --- |
| AC-1 | A new snapshot binds written `56475792` and specifications `1d9e9cc2` by revision, byte size, Git blob and SHA-256. It covers 30 maintained written sources: the previous 28, plus the Embedded App SDK reference and the multiplayer guide. It also covers both specifications. The maintenance record shows December 17 with a December 24 deadline. December 17 is the local review date that `release_check.py` measures, though UTC had already reached December 18. | `release_check.py maintenance` and the tooling tests pass. Spot-check that hashes match the exact Git objects. |
| AC-2 | A dated change record classifies every upstream path in the delta. History gains an entry for the component validation update. | The change record and history JSON validate. |
| AC-3 | Thread membership descriptors and the channel guide no longer state an unarchived precondition DiscordKit does not enforce. They also describe the conflicting upstream sources. | Diff review. No runtime change. |
| AC-4 | `requestProxyTicketRefresh` reports `documentedSupported` on all three hosts and `scopesAreDocumented == true`. It keeps an empty `requiredScopes`. Other commands are unchanged. | Updated Activities catalog tests, catalog JSON and guide. |
| AC-5 | `validateMessage` accepts Thumbnail `size` values 0 through 4. It rejects null, other values and non-thumbnail use. | New component tests. |
| AC-6 | `validateMessage` accepts documented V2 Collapsibles at the root or inside a Container. It rejects legacy messages, nesting, wrong parents, item and count violations, bad children and unknown keys. Text budget, 40-node counting and ID uniqueness include collapsible children but not the items. | New component tests for success, boundary and failure cases. |
| AC-7 | `validateMessage` accepts documented V2 Overflow Menus in Action Rows with Buttons, up to five combined, and as Section accessories. Menu Action Items are accepted only inside groups. It enforces group and item limits, per-style `custom_id` and `url` rules, emoji keys and unique custom IDs. | New component tests. |
| AC-8 | `InteractionModal` accepts a Color Picker only as a Label child, with `custom_id`, optional `required` and a `default` of 0 through 16777215. | New interaction request tests. |
| AC-9 | Incoming messages with the new components parse with exact raw fields. So do modal submissions with integer or null color values, and component interactions with `component_type` 26. | New projection tests. |
| AC-10 | No public API declaration is added, removed or changed. | The diff contains no public, open or package declaration change. Run a symbol-graph comparison when the host allows it. |
| AC-11 | The changelog, draft, migration notes, message builder guide, roadmap and run evidence describe the implemented behavior and limits. | The documentation checks and `git diff --check` pass. |

## Ordered phases

### Phase 1 · Upstream review record

Paths: `Docs/Release/sources/2026-12-17-upstream-review.json`,
`Docs/Release/maintenance.json`, `Docs/Release/README.md`,
`Docs/Parity/changes/2026-12-17-upstream-review.md` and `Docs/Parity/history.json`.
Compute exact bytes from local Git objects fetched from Discord's public
repositories. Recheck both heads before committing.

### Phase 2 · Thread and Activities corrections

Paths: `Sources/DiscordHTTP/Resources/ChannelEndpoints.swift`, `Docs/Channels.md`,
`Sources/DiscordActivities/ActivityCatalog.swift`,
`Sources/DiscordActivities/ActivityPayloadModels.swift`,
`Sources/DiscordActivities/ActivityRequests.swift`, `Docs/Activities.md`,
`Docs/Parity/activity-catalog.json` and
`Tests/DiscordActivitiesTests/ActivityCatalogTests.swift`.

### Phase 3 · Component validation

Paths: `Sources/DiscordModels/Component.swift`,
`Sources/DiscordModels/InteractionRequest.swift`, and the component, interaction
request and message tests under `Tests/DiscordModelsTests`. New types stay
unknown to `ComponentType`. Validation reads their raw fields through internal
helpers. Recursive children reuse the existing traversal, so global counts and
identities stay in one place.

### Phase 4 · Documentation and evidence

Paths: `CHANGELOG.md`, `Docs/Changelog-Draft.md`, `Docs/Migration.md`,
`Docs/MessageBuilders.md`, `Docs/Roadmap.md`, DocC references touched by
changed comments, and the run's `STATE.md` and `EVIDENCE.md`.

Each phase ends in its own commit on `impl/LOCAL3`. The commits carry no
co-author or tool attribution trailers.

## Validation

The TeamCity macOS agent shares this host and was running the 2.0.0
certification chain when this plan was written. Python, Node and documentation
checks run immediately. Swift builds and tests of the affected modules run
under reduced priority and bounded jobs, or wait until the macOS agent is idle.
The evidence records which applies.

- `swift build` and focused `swift test` filters for `DiscordModelsTests`,
  `DiscordActivitiesTests`, `DiscordHTTPTests` and `DiscordCommandDSLTests`
- `python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_*.py'`
- `python3 Tools/DiscordKitTools/scripts/release_check.py maintenance --repository . --record Docs/Release/maintenance.json`
- `python3 -m unittest discover -s Tools/ci`
- `python3 Tools/ci/documentation_examples.py`
- `python3 Scripts/sync_copyright.py` check mode, and `git diff --check`

The complete configured suite, both native platforms, the symbol-graph
comparison and hosted certification remain separate gates. They are reported as
run or not run, never inferred.

## Disk and cache budget

The host had 211 GiB free at planning. A new worktree's SwiftPM build directory
is private to this run and is removed at handoff. Shared caches are reused
read-only through SwiftPM's own locking. The upstream Git objects live in this
session's scratch directory. Neither touches the standard checkout's `.build`.

## Compatibility and operations

There are no data migrations and no public API changes. Callers that sent a
component DiscordKit rejected before may now pass validation, but only for
documented shapes. Incoming parsing is unchanged. Release identity work waits
until 2.0.0 is published, because it depends on the shipped `v2.0.0` tag. That
work covers the release line, the API decision and the default REST
identification string.

## Decisions and uncertainties

- Component embeds link to the general Thumbnail structure, so their validator
  inherits Thumbnail `size`. No live Discord request qualifies that behavior.
- The written channel reference and thread topic disagree about archived
  membership. DiscordKit enforces neither and reports Discord's response.
- If the user instead wants typed component APIs now, that work is a 3.0.0
  candidate. It would be planned separately.
