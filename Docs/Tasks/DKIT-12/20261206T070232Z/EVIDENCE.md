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

## Preservation

The DKIT-12 planning checkout and ref are retained for approval. The local
handoff records the exact tip and the verified standard-checkout status. The
read-only workers used no separate build or restore reservations.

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
