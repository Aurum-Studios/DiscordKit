<!-- copyright:begin
File: Docs/Tasks/DKIT-12/20261206T070232Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-12 evidence

## Acceptance coverage at planning

| ID | Observed evidence | Pending at the approval gate |
| --- | --- | --- |
| AC-01 | The issue reports a TLS-verified December 6 UTC capture. GitHub comparisons verified 14 written-docs commits on 29 paths and one spec commit changing the two OpenAPI files. | Reconcile the original capture or record a new capture's digest. Complete the semantic disposition of the pinned delta and commit the reviewed snapshot and history. |
| AC-02 | The base includes DKIT-2's 57-source re-verification. Exact path comparison found 18 of 29 maintained files in that receipt, including both spec files. The ledger still links the November 21 snapshot. | Evidence for all maintained rows, affected discovery and reviewed records, and scope reconciliation before regenerating. |
| AC-03 | Source inspection verified tri-state reference decoding in the complete and sparse message projections. | Type 21 fixtures and corrected declaration and guide text. |
| AC-04 | Source inspection verified distinct request fields and preexisting action codes 11/16. | Synthetic entries and request shapes, plus the changed trigger documented in the guide and DocC. |
| AC-05 | Source inspection verified the shared bounded response projection and empty-scope handling. The enriched fixture currently includes the install scope. | Corrected synthetic grant fixtures and OAuth scope guidance. |
| AC-06 | The dated baseline ledger passes on the inclusive deadline and fails current-day validation as overdue. | Advance the ledger only after evidence binding. Run candidate checks and record all applicable qualification separately. |

## Exact-base checks

On December 6 UTC, executed the local checks from the planning checkout at
`46320de66feebdedd0a65900f29ff8360ae8bae9` on macOS 27.2.1 arm64 with Python
3.14.0. The installed Swift is Apple Swift 6.4.2 (Xcode 27.2). Swift execution
is scheduled for implementation. The merged
[DKIT-2 evidence](../../DKIT-2/20261206T020349Z/EVIDENCE.md) describes its
independently verified revision and the inputs it tested.

| Check | Result |
| --- | --- |
| `git ls-remote --symref origin HEAD` and local Git refs | Advertised default `refs/heads/main`, local `main` and `origin/main` agreed at the specified base. |
| `python3 Tools/DiscordKitTools/scripts/release_check.py maintenance --repository . --record Docs/Release/maintenance.json` | Baseline failure on December 6 UTC. The ledger was overdue after November 28. |
| Same maintenance command with `--as-of 2026-11-28` | Passed. Reported 29 sources, one dated transition and the inclusive due date. |
| `python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_release_check.py'` | 34 tests passed. |
| `python3 -m unittest discover -s Tools/ci -p test_ci_helpers.py -k upstream -v` | Both collector tests passed, including original comparison base retention with supplemental pins. |
| `python3 Scripts/youtrack_knowledge_base.py verify --root .` | Curated renderer verified 30 source documents and 36 planned pages with zero link warnings. |

Opened the three pinned official contract diffs and matched them to existing local
behavior. GitHub comparison metadata verified the endpoints and counts. The
original changelog digest and the parsed OpenAPI equality claim come from the
capture issue. Fresh acquisition and full semantic re-verification belong to
phase 1. [Exact-source references and phase checks](../../../Plans/DKIT-12.md#ordered-implementation-phases)

## Documentation, review and external receipts

Planning checks cover the canonical plan, Air entry, index and run records.
The local handoff records the committed parent, scoped diff, links and
copyright checks. The updated product guides, test comments, DocC output and
generated parity reports will be checked in the planned implementation phases.

The YouTrack issue and schema were read via authenticated MCP. Lifecycle
synchronization is pending as described in [STATE](STATE.md#tracker-synchronization).
Independent candidate review, hosted platform qualification, merge, release
and live Discord acceptance await their applicable stages and evidence.

## Planning preservation

The coordinator retained the planning checkout and ref while approval was
pending. The implementation handoff released the clean checkout and preserved
the approval ref. The [current run state](STATE.md#ownership-and-handoff)
points to the surviving handoff. The planning workers used no separate build
or restore reservations.

## Phase 1 · Pinned source review

On December 6 UTC, compared the immutable official revisions in the
[weekly source snapshot](../../../Release/sources/2026-12-06-upstream-review.json).
The written comparison covers 14 commits and 29 changed paths. Verified GitHub
metadata, TLS-acquired comparison bytes and old/new changed blobs. Acquired and
hashed all 29 maintained current files. Fourteen maintained files changed
compared with the November snapshot and 15 were byte-identical. The fresh TLS
changelog capture has digest
`42546ece7300a2f5f4204370abd92451fb3ff9e29adf3d8110592fa08e7024f3`;
the original issue capture's digest remains a separately reported receipt.
The latest three announcement headings match the immutable changelog.

For both OpenAPI files, checked the old and new source hashes and exact JSON
pointer changes and compared the full parsed values after normalizing the one
renamed component and two changed references. Both sets matched. The written
review records outcomes and gaps against the approved base. The two Python
upstream collector tests passed. The November ledger continues to pass its
historical deadline check while the current weekly ledger awaits phase 3.

## Phase 2 · Compatibility fixtures and parity

- AC-02 added five supplemental pins, 14 discovery entries and three narrowly
  scoped reviewed records. All historical discovery and history records compare
  equal to the approved base. Inventory and parity passed with 18,262 discovery
  entries, 296 sources, 955 reviewed definitions and zero unclassified discovery
  IDs. The generator wrote two Markdown outputs and then matched all five
  expected artifacts byte for byte. Both generated Swift files are unchanged.
- AC-03 passed `MessageTests.messageValuesAndReferenceStates` and
  `GatewayDispatchTests.presenceAndSparseUpdates`. Type 21 fixtures verify
  absent, null and fetched-object references with exact raw-field preservation.
- AC-04 passed both cases in `AuditLogValueTests.channelCategoryMoveAuditEntries`,
  the position-update count cases, and `GuildEndpointTests.positionArrayRules`.
  These test exact request fields and decoding supplied action 11 and 16
  entries. The fixtures make no claim about live event emission.
- AC-05 passed `OAuthClientTests.tokenResponseVariants` and
  `facadeExecutesBoundedGrantSequence`. The scripted exchange and refresh
  fixtures preserve each exact returned grant, including an empty bot-only
  scope and open token names in authorized responses.
- The initial Swift command built successfully, but the anchored selector in
  the plan matched no tests on this SwiftPM toolchain. The rerun reused that
  exact build with `--skip-build --filter 'MessageTests|GatewayDispatchTests|AuditLogValueTests|GuildEndpointTests|OAuthClientTests'`.
  All 53 tests in five suites passed. The native flags were
  `--build-system native --disable-experimental-prebuilts --disable-sandbox --force-resolved-versions --jobs 1 --no-parallel`.
- All 236 Python release tooling tests and two focused upstream collector tests
  passed. Configured CI Python validation reported 705 tests with eight skips.
  All 38 browser bridge tests passed. The callable documentation audit
  found zero missing comments across 10,740 explicit callables, all 32
  documentation examples matched, and the curated guide renderer reported zero
  link warnings. The five production Swift diffs contain declaration comment
  changes only.

## Phase 3 · Ledger and candidate verification

The full native build, tests and rendered documentation were checked at
`f59ab667bba34211793b05ad73b5f2fc0afdffb7` against
`46320de66feebdedd0a65900f29ff8360ae8bae9` on macOS 27.2.1 arm64,
Apple Swift 6.4.2, Xcode 27.2 and Python 3.14.0. The exact review handoff
receipt records the later evidence-only checkpoint and that checkpoint's
read-back checks. Logs are under
`dkit-receipts/DKIT-12/20261206T070232Z/checks/` in Git common storage.

| Check | Outcome |
| --- | --- |
| AC-01 · Weekly snapshot and history | Committed the 14-commit, 29-path written disposition, distinct announcement and Git publication dates, exact stable and preview comparison, and append-only history. |
| AC-02 · Discovery and reviewed contracts | Current UTC inventory, parity and generated output passed. Historical IDs and pins compare equal to the base. The new OpenAPI rows identify the renamed component and both request-body references in both specifications. The three supplemental reviewed contracts retain their bounded scope. |
| AC-03 to AC-05 · Compatibility | All 53 selected Swift tests passed using the corrected suite-name filter. The full package run exercised the same fixtures. No production Swift declaration or implementation changed beyond documentation comments. Both generated Swift files compare byte-for-byte to the base. |
| AC-06 · Maintenance gate | All 29 maintained rows point to committed snapshot digest `bf087f1c7c79dab809dc7d9a874c46d8121babd95698d22db7a827e4f97f94aa`. The current UTC check and the inclusive December 13 deadline passed. December 14 returned the expected overdue error. The existing transition and fixture digest are preserved. |
| Native Swift package and tooling | Pinned root build passed. The full Swift Testing run reported 2,732 tests in 342 suites and skipped one opt-in MLS++ interoperability case because its external executable was unavailable. All 106 tooling tests passed. |
| Python and browser checks | 236 Python release tooling tests and two targeted collector tests passed. The configured CI Python suite completed 705 tests with eight skips. All 38 browser bridge tests passed. |
| DocC and guides | The callable audit found zero missing comments across 10,740 declarations. Verified 32 example listings and 36 curated guide pages with zero link warnings. Strict DocC converted and merged all 36 public modules. Verified the rendered complete and sparse message references, both audit actions, the guild position method and OAuth token scopes, including all six parent topic links. |

SwiftPM's archive shortcut reported a missing synthesized test module for
each nested DocC package after emitting its public graphs. Checked the only
compiler errors, verified that all required public graph shards were present,
then ran the archive helper with `--skip-symbol-graphs`. Curation and strict
conversion ran for the root and both nested packages. The archive and graph
build trees are disposable. The six render hashes and topic-link receipts are
retained with the local validation logs.

Hosted TeamCity certification, execution on other native platforms and live
Discord qualification remain separate from the local results. The tracker
assignment is verified. Tracker State and Knowledge Base publication remain
pending as described in [STATE](STATE.md#tracker-synchronization).

## Documentation checkpoint

The checkpoint closes the historical wording finding, records the accepted
[implementation review](../../../Reviews/DKIT-12.md), and links sparse Gateway
reference states to the REST contract. The verification record and changelog
draft summarize the maintenance and fixture coverage.

The Swift declarations, native catalogs, tutorial resources, examples,
manifests, locks and documentation tools compare byte-identical to the
full-validation revision `f59ab667bba34211793b05ad73b5f2fc0afdffb7`. The
coordinator checked the original strict DocC conversion and the receipt for
six rendered declarations and their parent topics against the independent
review's recorded hashes. Those local native results retain their original
revision. The checkpoint needs the exact-seal Markdown, examples, ledger and
curated guide checks recorded in the surviving documentation handoff.

The documentation preview checked all 32 example listings and rendered
36 curated guide pages from 30 inputs without link warnings. The current
UTC release maintenance audit passed with 29 maintained rows and a
December 13 deadline. The independent final review and readiness receipts
live outside the sealed commit in the Git-common `docs/` handoff directory
for this run.
