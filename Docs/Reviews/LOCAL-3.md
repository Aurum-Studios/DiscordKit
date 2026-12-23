<!-- copyright:begin
File: Docs/Reviews/LOCAL-3.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-3 · DiscordKit 2.1.0 review

See the [plan](../Plans/LOCAL-3.md) and [run evidence](../Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md). This review is tracker-free.

## Implementation handoffs · December 18, 2026

Ada requested changes on `c2220d21b85d2514d5251babba5baf65f50e68e0`
against `411afc1fd9f2707b73f073df2b61726bb9cfbc54`. Nested webhook ownership
missed Collapsible and Overflow Menu descendants, and custom ID comparisons
used canonical Swift string equality instead of literal wire identity.
Ada also rejected the follow-up patch `941293be4b5b147057d0d67d5eed8ab7844c89b010ce00403658b85a39ec4abc`:
a correctly parsed ID could disappear when escaped JSON exceeded the input
byte limit during projection. Those exact handoffs remain in the local run
records; they did not certify the corrected product.

## Consolidated candidate · December 18, 2026

Independent LOCAL-3 source and release-tooling reviewers inspected
`d8026b92ec54b952dceb4e1e1067e900a02f2f31` against shipped
`fc3e9f58aa05ce74f8250e54e420390b8cc73bc7`. The source reviewer confirmed by
inspection that the earlier custom ID and nested ownership findings were
resolved, but **requested changes**: re-encoding could still drop Collapsible
item text, Overflow Menu group headers, and Menu Action Item fields. The
release-tooling reviewer confirmed the merged ancestry and isolated CI path,
but the checked line still described 2.0.0 against 1.1.69.

The correction reads bounded decoded strings directly and keeps strict request
validation. Seven exact-limit cases failed before the correction and passed
with it. The regenerated [release line](../Release/release-line.json) binds
2.1.0 against `v2.0.0+8` on the authenticated swift.org compiler. The final
review receipt and hosted results are recorded separately at their exact SHA;
this record does not accept the rejected candidate or certify the successor.

## Accepted predecessors and December 22 scope

The independent follow-up accepted `7c17356049454ddda4630f2f9c9d312d2d8de78d`
for pre-merge testing after the seven text regressions passed. A separate
review accepted the five-file CI correction in
`264fcfe66605ee29655244e2a1ac438606235645` against that predecessor. Neither
receipt establishes a successful certification. The [second chain](https://ci.aurum-studios.com/build/8091)
was canceled. The [December 22 follow-up](../Parity/changes/2026-12-22-upstream-review.md)
requires its own exact-candidate review, including the partial application
fields, compatibility decision, release documentation and preservation of
`main`'s artifact storage settings.

## December 22 working source review

The independent read-only review found **no blocking implementation defect**
in the 36-file working overlay on `7f1f6bf9d904dfb0399eb502e82242cc60bbb152`
(local manifest SHA-256 `1901df8365fab0428b9aabf5f8f174244b4c3bf480a614daba6bcf6183101db0`).
It checked the two OpenAPI variants, all written changes, model and caller
coverage, existing public property types, the bounded text helper and the
maintenance records. That verdict supports further testing only. It does not
cover subsequent edits, a final commit, hosted results or publication.

The reviewer confirmed that strict project-ID parsing matches the full
application model. The message application's own `id` remains a partial
string, and older invite projections are outside this upstream change.
The follow-up [tests](../../Tests/DiscordModelsTests/EmbeddedApplicationTests.swift)
and [documentation](../ApplicationsUsers.md#embedded-application-projects)
cover the leading-zero policy, nullable type versus a null outer object,
and invalid IDs on attachments and Gateway updates. The `Application`
comments no longer describe stable response fields as preview-only.
See the [follow-up results](../Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#independent-review-follow-up).
At this checkpoint both the release comparison and exact-commit review were open.

The independent reviewer also accepted the eight-file follow-up for further
testing (ordered file manifest SHA-256
`8b7b4af627487cd5fe54a2e50880ae6fe9df2d24eb8544e9f3e1e478251c4582`
over the working snapshot above). The reviewer verified the new regression
cases, test receipts, documentation and absence of production behavior
changes. Two subsequent wording corrections distinguish the application's
string ID from typed project IDs and the earlier full suite from the focused
rerun. Neither working review replaces review of the final release commit.

Both working snapshots preceded Discord's [later schema correction](../Parity/changes/2026-12-22-upstream-review.md#later-correction--322081).
They do not accept the revised Conjure-only partial projections, their tests
or the refreshed release comparison. The follow-up requires independent
review against the final commit.

## December 22 sealed source review

The independent reviewer accepted `1607fb3b28848cec9ee8160f3d00633c43faf1f1`
(tree `ef9ac95b6c683c560fd0b49a2ecd565fc9504dbd`) for pre-merge testing.
The review covered the 40 paths since `7f1f6bf9d904dfb0399eb502e82242cc60bbb152`,
including both source snapshots, the release comparison, tests and guides.
It confirmed the stable and preview schema correction and unchanged TeamCity
settings relative to `main`. The review did not qualify a hosted build.

The reviewer noted that earlier invite projections still re-encoded text.
An external Swift client reproduced this in standalone and nested invite
applications. The [follow-up](../Plans/LOCAL-3.md#invite-application-follow-up)
uses the same bounded text projection as the other applications. It keeps
the strict Conjure contract where modeled, the existing partial invite types
and the [REST default argument](../Migration.md#210-embedded-applications).
This verdict covers the predecessor only; the successor needs a fresh review.

## Invite projection review · December 22

The independent reviewer accepted `3f0a29a3ad3b8899babe57da95d2dda2f3921efe`
against `1607fb3b28848cec9ee8160f3d00633c43faf1f1` for pre-merge testing.
The review covered the 12 changed paths, including the four text projections,
regressions, guides and [local evidence](../Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#invite-application-boundary-correction).
There were no required changes. The review did not run CI or cover the
subsequent [Maven setup repair](../Plans/LOCAL-3.md#repository-check-on-a-fresh-agent).

## Repository checks and transfer reviews · December 22

Independent read-only review accepted the 11-file Maven setup change
`4b1f4de25d4416ef71d573fe194a07f549511293` over `3f0a29a3` for pre-merge
testing, including the guides. Setup is bounded and its diagnostics cannot
stand in for the required checks. The real release fixture stays offline.

A separate independent review accepted the seven-file WSL transfer change
`93518054255d076f5e6538732289d52715db85f1` over `4b1f4de2` for pre-merge
testing, including the guides. Both proof directories must be staged before
the receipt. This ordering describes Bash staging, not the Windows file copy
order. The reviewers inspected the code and local receipts; neither ran
hosted jobs. No required changes were reported. The [later timeout](../Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#restored-audit-deadline)
needs a separate correction and review.
