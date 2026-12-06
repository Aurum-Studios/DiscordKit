<!-- copyright:begin
File: Docs/Tasks/DKIT-11/20261206T142421Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-11 evidence

## Planning acceptance coverage

| Acceptance ID | Evidence at the planning gate | Candidate work |
| --- | --- | --- |
| DKIT-11-AC-1 | Reviewed current Discord unlinking, unmerging and changelog against the pinned November documentation change. The official sources confirm relationship types, transfer eligibility and failures, deletion, preservation of ordinary friendships, and the temporary-ban exception. [Source decisions](../../../Plans/DKIT-11.md#source-decisions) | Update and review both guides. |
| DKIT-11-AC-2 | Traced the actual Swift caller and test paths at the exact base. Existing authority boundaries cover local consent and grant invalidation, remote auth requests and bounded backend acknowledgement. [Source baseline](../../../Plans/DKIT-11.md#problem-and-baseline) | Review the documentation of local and upstream effects against the same source. |
| DKIT-11-AC-3 | Found the deauthorization gap in the current coverage summary and the existing source-ledger entry for partial backend unmerge support. Both DocC guides already have module navigation. [Coverage](../../../Parity/coverage.md) · [Dated upstream review](../../../Parity/changes/2026-12-06-upstream-review.md) | Update current prose and the draft changelog. |
| DKIT-11-AC-4 | Exact-base lightweight documentation checks passed. The applicable native archive and rendered navigation checks are defined in phase 2. | Validate and review the exact implementation candidate. |

## Checks

These checks ran on 2026-12-06 UTC at `9abd9d2ee0aba8458e93eba67465ac93e869c185` in the clean planning worktree on macOS 27.2.1 arm64 using Python 3.14.0. Apple Swift 6.4.2 and Xcode DocC were available.

| Check | Result |
| --- | --- |
| `git ls-remote --symref origin HEAD`, GitHub MCP read of `main`, local refs and worktree inventory | Verified default `main`, exact base, clean standard checkout and available DKIT-11 phase key. |
| `PYTHONDONTWRITEBYTECODE=1 python3 Tools/ci/documentation_examples.py` | Passed. Verified 32 existing DocC example listings. |
| `PYTHONDONTWRITEBYTECODE=1 python3 Scripts/youtrack_knowledge_base.py verify --root . --revision 9abd9d2ee0aba8458e93eba67465ac93e869c185` | Passed. Verified 30 curated source documents and 36 planned pages with zero link warnings and no working-copy sources or configuration. |
| Official source and Swift caller inspection | Verified the official sections in the plan and traced source, its offline example caller and the existing scripted tests. This inspection establishes what the code and fixtures describe. |

Plan-link, copyright, explicit scoped-diff and whitespace results are recorded against the actual plan commit in the Git-common handoff. Strict native DocC generation, rendered documentation inspection, runtime execution and hosted qualification are pending their applicable gates. No live Discord revoke or unmerge was performed.

## Tracker and preservation

[Run state](STATE.md#tracker-synchronization) records the issue and Planning read-back. The exact plan SHA, approval-waiting tracker receipt, post-commit inventory and worktree disposition are in the Git-common receipt for this run. The planning ref preserves this evidence for the approval gate. No independent candidate review, integration or delivery evidence exists at this stage.

## Phase 1 guide verification

On 2026-12-06 UTC the coordinator rechecked the [current Discord sources](../../../Plans/DKIT-11.md#source-decisions), the official refresh failure guidance and the baseline caller contracts. The updated backend guide covers both pending-request directions, both scopes, transfer failures, deletion, ordinary Discord friendships and the temporary-ban exception. The Social guide covers the local session boundary, authorization signals, request acknowledgement and Discord-owned migration. [Backend relationship section](../../../../Sources/DiscordGameServices/DiscordGameServices.docc/Guides/BackendAccountLinking.md#relationship-effects-of-deauthorization) · [Social consent section](../../../../Sources/DiscordSocial/DiscordSocial.docc/Guides/ConsentAndProviders.md#bound-structured-work-and-revoke-correctly)

The phase 1 checkpoint passed a focused diff and content review for
DKIT-11-AC-1 and DKIT-11-AC-2, including the delayed migration and
ambiguous remote outcome distinctions. `git diff --check` passed and
`python3 Tools/ci/documentation_examples.py` verified all 32 existing listings.
The guide check compared both code listing sets with the pre-change product guides and found no differences. Git identifies the exact
checkpoint that seals these edits and this record.

## Implementation acceptance coverage

| ID | Verified implementation evidence |
| --- | --- |
| DKIT-11-AC-1 | The backend guide covers the transfer prerequisites, pending-request directions, blocks and limits, deletion, ordinary Discord friendships and the temporary-ban exception. The coordinator checked the prose against the current [Discord changelog](https://docs.discord.com/developers/change-log#game-deauthorization-removes-game-relationships) and [unmerge migration guidance](https://docs.discord.com/developers/discord-social-sdk/development-guides/provisional-accounts/unmerging-accounts#data-migration-during-unmerging). |
| DKIT-11-AC-2 | Both guides describe local invalidation, successful request acknowledgement, auth-side signals and Discord's asynchronous migration. The backend guide covers the unknown server outcome after ambiguous submission. The rendered backend reference resolves to `PartnerAccountAcknowledgement`. [Caller baseline](../../../Plans/DKIT-11.md#problem-and-baseline) |
| DKIT-11-AC-3 | [Current parity coverage](../../../Parity/coverage.md#social-game-deauthorization) connects both guides and the dated review. [Unreleased changelog](../../../Changelog-Draft.md#unreleased) summarizes the clarification. The scoped diff contains the two guides, those two prose updates, and task records and navigation. |
| DKIT-11-AC-4 | At product documentation checkpoint `58cd0bf4b97abbf1c6649cabef20d825badc90be`, 36 native DocC archives passed strict conversion. Chromium rendered both module-to-guide links, the relevant headings, the backend symbol link and the official links. The existing 32 listings, exact-revision Knowledge Base mapping, scoped Markdown links and fragments, copyright and whitespace checks passed. The Git-common handoff binds the repeated checks to the exact sealed review SHA. |

### Strict DocC and rendered inspection

The local environment was macOS 27.2.1 arm64, Apple Swift 6.4.2 and Xcode
27.2. SwiftPM compiled the root, macros and extensions packages from the
pinned inputs in the implementation checkout. Each default export reported a
symbol graph error for its generated PackageTests wrapper. The coordinator
verified and retained all public library graphs for those packages, covering
33 root modules, one macros module and two extensions modules. The exact
compiler graph checksums survived cleanup of the disposable package outputs.

The repository site builder ran strict conversion with
`--archive-only --skip-symbol-graphs` against those verified native graphs.
The converter applies `--warnings-as-errors`. The archive was transformed for
a loopback-only Chromium preview. Both module landing pages exposed working
guide links, and the target articles rendered the expected headings and
destinations. The preview initially blocked its own loopback route with the
browser host filter. The successful retry admitted that explicit loopback
address.

The candidate scope and validation receipts are under
`dkit-receipts/DKIT-11/20261206T142421Z/implementation/` in the Git common
directory. Strict conversion and rendered inspection use the exact candidate
source; the only product change across the phase checkpoints is Markdown.
Runtime suites, hosted certification and live Discord behavior have separate
evidence boundaries. Independent review begins at the prepared review tip.

## Documentation checkpoint

The [independent review](../../../Reviews/DKIT-11.md) accepted
`5fa8b2c301005e4214b2cc643178682f5e1b4c2b` against
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The two DocC articles, current
parity coverage and Unreleased note cover the reader guidance. The
Documentation checkpoint corrects the private
`partnerUnmerge` comment to describe the bounded acknowledgement and
asynchronous migration. The public symbol signatures and comments, DocC
articles and example sources match the accepted implementation.

The checkpoint compares the complete delta with the accepted candidate and
checks the Swift parse and private comment change. Markdown links and heading
fragments, the existing DocC listings, copyright, whitespace and local
Knowledge Base rendering are checked on the sealed commit. The 36-module
native conversion and browser results identify the accepted implementation
SHA, where both guide routes and their changed destinations were verified.
The private helper is outside the public symbol graph inventory, and the
checkpoint retains that output as evidence for the same public content.

The exact sealed revision, check outcomes, final independent review and
readiness disposition are stored under `docs/` in this run's Git-common
receipt directory. [Verification record](../../../Verification.md#game-deauthorization-and-relationships)
