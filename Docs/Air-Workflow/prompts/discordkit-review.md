<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-review.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Independently review a candidate

Input: task, exact candidate/base and review scope. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

For the named Review phase, verify that the coordinator prepared the workspace
prescribed by [the worktree lifecycle](../worktree-lifecycle.md), normally
`rev/<key>`, at the exact candidate and recorded its base. Native and delegated
reviews work from existing candidate evidence with no routine phase workspace.

For the [final documentation review](../worktree-lifecycle.md#final-documentation-review),
read the sealed documentation commit, its recorded base and the complete diff
from the prior accepted candidate. Return an independent receipt identifying
the exact final SHA, base, reviewed scope and verdict to the Docs coordinator.
The Docs coordinator owns readiness, tracker and publication decisions.
This follow-up leaves the current Documentation phase and its refs intact.

Compare new tool/dependency choices with applicable **Preferred tools and
dependencies** in the affected [language profiles](../../Languages/README.md), the
approved plan and established project constraints. Check documented reasons for
deviations; do not request unrelated migrations just to match a preference.

Review affected documentation against [the documentation standards](../../Documentation.md):
behavioral contracts at every visibility, Markdown/navigation, examples,
configuration and compatibility/operations notes. Check completeness against
source and evidence; generated reference success alone is insufficient.

For CI or parallel-test changes, check [the TeamCity build chain guide](../../Continuous-Integration.md):
all-platform and all-build barriers, independent sibling builds/tests,
distinct-contract qualification, complete unique assignments, bounded nested
workers, compatible artifacts, required receipt reconciliation and current
candidate/reuse provenance. Treat hosted capacity and speedup as unverified
unless actual admitted execution and representative measurements establish them.

1. Read the original issue/ACs, repository instructions and actual candidate diff before relying on the author's rationale. Verify candidate/base identity and examine affected callers, invariants, test evidence and compatibility.
2. Keep source, index and Git history read-only. Delegate bounded independent questions
   when useful and isolate test caches and output. Use an owned detached checkout pinned
   to the candidate if a check needs separate writable space. Focus on reproducible
   defects, missing evidence and deviations from approved behavior. Resolve conflicting
   claims using source or reproduction.
3. Report concrete findings with severity, trigger, consequence, source location and suggested remedy. Separate confirmed blockers, uncertain concerns and external qualification gaps. Self-review does not replace this independent receipt.
4. Native and delegated reviews remain observational. An express `discordkit-review`
   invocation may coordinate the named issue's necessary tracker transition only when it
   owns exclusive coordination. If a writer is active, send findings to that owner.
   Accepted initial candidate review maps toward Documentation. For a blocking
   implementation defect, give the coordinator the exact reviewed SHA and receipt and
   retain the implementation workspace for authorized rework. After rework, the
   coordinator safely advances the review phase for fresh review of the updated candidate.
   Missing evidence leaves review pending.
   Verify authorized tracker writes by read-back.
5. Pass verified findings to the exclusive task coordinator for the [task article checkpoint](../../YouTrack/Knowledge-Base.md#publish-an-approved-task). An explicitly authorized coordinating reviewer who owns that handoff can publish when an authorized writer has committed the review evidence. Otherwise, pass the exact reviewed SHA and evidence to the writer with the publication checkpoint pending. Native and delegated reviewers remain observational.
6. Stop and join review workers and release only resources created for this review,
   including isolated test output. Return the exact candidate/base receipt, checks,
   limitations and finding dispositions. Preserve it in surviving handoff storage
   or pass it to an authorized writer to checkpoint in
   [`Docs/Reviews/<KEY>.md`](../../Reviews/README.md) and link from the run.
   Keep each reviewed candidate's receipt distinct. After completion the coordinator
   applies the lifecycle's predecessor checks. The reviewer preserves preexisting
   refs and worktrees and reports any pending disposition.
