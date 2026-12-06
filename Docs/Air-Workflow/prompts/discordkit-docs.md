<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-docs.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Prepare documentation readiness

Input: completed task/candidate and its review evidence; issue optional in local mode or an explicit tracker skip. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

On entry after accepted review, use the workspace prescribed by
[the worktree lifecycle](../worktree-lifecycle.md), normally `docs/<key>`,
at the exact reviewed candidate. Keep the same issue, run and commit lineage.

Apply [the documentation standards](../../Documentation.md) to the affected
Markdown, all-visibility symbol contracts, architecture, tutorials, configuration,
tooling, examples and operations. Documentation updates belong in each affected
implementation phase; this checkpoint verifies their completeness and readiness.
Read [the publication guide](../../Publishing-Documentation.md) for YouTrack
articles and versioned evidence. Confirm the intended article and audience
for authorized publication.

1. Inspect current code/history, approved scope, candidate identity, independent
   review receipt and existing documentation. Reconcile historical plans with
   implemented behavior and preserve unrelated edits and staging. Require accepted
   review of the predecessor candidate before opening Documentation. On resume,
   reuse the existing workspace and resume from the recorded documentation
   candidate and pending gate.
2. Update affected API/method documentation, guides, setup/examples, architecture/operations notes, roadmap, verification and changelog. Document every callable at every access level. For Swift libraries, maintain curated DocC articles, tutorials and symbol/member navigation. Distinguish implemented, planned and unverified behavior and preserve historical evidence.
3. Run relevant source-coverage, file-link/fragment and sample checks. Inspect Markdown structure and navigation. Build affected native reference when applicable and resolve new diagnostics. Record baseline and unavailable checks explicitly. Public reference output cannot verify private/helper/test coverage. Avoid unrelated product builds for prose-only changes. Inspect the complete diff before reusing earlier code evidence for a documentation-only descendant. Behavior or build-input changes require authorized implementation repair and affected tests and review again.
4. Commit authorized documentation and task records, respecting narrower
   review-only, no-write or no-commit scope. Record the exact resulting commit
   and applicable checks as the documentation candidate before requesting review.
5. Apply the [final documentation review](../worktree-lifecycle.md#final-documentation-review).
   Wait for an accepted independent receipt for the exact current documentation
   commit and recorded base. Keep the receipt and readiness handoff in surviving
   records outside the candidate history. Link or checkpoint the receipt in
   [`Docs/Reviews/<KEY>.md`](../../Reviews/README.md) when an authorized writer
   can preserve the sealed candidate. Record readiness, tested revision and
   remaining qualification. Synchronize readiness in YouTrack when authorized
   and verify read-back.
6. After the readiness gate, use the sealed documentation commit for the
   [task publication checkpoint](../../YouTrack/Knowledge-Base.md#publish-an-approved-task)
   within the approved scope. When new progress would change an existing
   publication at the same SHA, report it pending the next authorized committed
   checkpoint. For an explicitly authorized guide or library refresh, review
   scope and audience before editing the guide or invoking `kb-sync`. Verify
   task publication separately from issue readiness.
7. Stop and join owned workers and release disposable resources. While the
   review gate is pending, record the candidate and next review action, and
   keep the predecessor review ref, any existing checkout and handoff records.
   After readiness, record the exact ref/SHA and receipt for integration.
   Apply the lifecycle's inclusion and ownership checks before retiring an
   eligible predecessor. Preserve the documentation candidate and records for
   integration. Merge and deployment require their existing authorization.
