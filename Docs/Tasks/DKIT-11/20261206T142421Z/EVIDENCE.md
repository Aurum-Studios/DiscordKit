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
The guide check compared both code listing sets with the approved plan
parent's product guides and found no differences. Git identifies the exact
checkpoint that seals these edits and this record.
