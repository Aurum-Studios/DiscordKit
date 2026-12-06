<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-implement.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Complete the approved implementation

Input: task and approved plan/plan commit. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

Use the implementation workspace from
[the worktree lifecycle](../worktree-lifecycle.md), normally `impl/<key>`.
Enter at the approved plan commit or resume verified work in the same lineage.

Use applicable **Preferred tools and dependencies** in the affected
[language profiles](../../Languages/README.md) for new choices within the approved
scope. Preserve established project choices and reconcile material conflicts
before dependency changes; record adopted choices in project guidance.

Apply [the documentation standards](../../Documentation.md) within every affected
phase. Keep Markdown, all-visibility symbol contracts, guides, examples and
configuration/operations reference current with the implementation.

For CI or parallel-test changes, apply [the TeamCity build chain guide](../../Continuous-Integration.md).
Complete platform jobs first, fan out independent build sections next, then fan
out independent test jobs after every required build passes. Preserve complete
platform/test coverage, resource admission and artifact identity;
exercise failure, cancellation and missing/duplicate receipt paths. Record local
validation separately from actual hosted overlap and current-candidate gates.

Follow [cache budgets and cleanup](../../Dependencies.md#cache-budgets-and-cleanup)
before heavy work and worker fan-out. Record aggregate usage, available disk,
additional peak demand and owned cache/build/scratch roots. On phase success,
failure, cancellation and handoff, stop and join owned processes, remove owned
temporary output that is no longer needed, and retain only bounded compatible
reuse with an owner and retention recorded. Preserve source and evidence, leave
other agents' resources intact and record verified cleanup or pending targets.

1. Read the current issue and durable records. Verify the exact plan commit,
   approved scope and predecessor ref before creating or reusing the implementation
   workspace. A request to implement that concrete plan supplies approval. On resume or
   review rework, reconcile existing work and follow the recorded implementation
   candidate. Establish exclusive writing and coordination before changes.
   In YouTrack mode, verify the [implementer assignment](../state-transitions.md#implementer-assignment)
   as part of the implementation handoff.
2. Work through all unfinished phases in dependency order. Use independent workers inside a ready phase with explicit ownership and stop conditions. Keep one writer per shared checkout; integrate independent child changes serially after review. Actual runtime admission governs capacity.
3. For each phase, establish baseline, implement the complete slice, add meaningful regression evidence and affected documentation, then run real configured/appropriate checks. Record outcomes and AC coverage, inspect the diff, commit coherent owned changes and update the exact next action. Continue automatically through every approved phase. Reconsider repeated failed approaches; ask only for newly material scope or behavior decisions.
4. Keep tracker lifecycle truthful around implementation/testing. Missing or failed
   required checks block the candidate handoff. Separate local, hosted, native and live
   qualification. Close eligible planning resources only after implementation completes
   and the lifecycle's inclusion and ownership checks pass.
5. Record every acceptance criterion, verified predecessor, exact candidate/base, tested
   SHA and current head in the review handoff. Synchronize the issue when authorized. The
   coordinator prepares the review workspace at that candidate for independent review.
   Confirmed defects return to implementation for fixes, affected testing and fresh review. Accepted
   review of the exact candidate leads to documentation. Push a phase ref only within
   existing remote authorization after inspecting TeamCity triggers.
6. Stop and join workers and release owned disposable resources. Preserve the implementation
   predecessor through completion of review, with the candidate and shared records available
   for rework. Record the surviving refs and worktrees, any retained resource and why it
   remains, and the exact `discordkit-review` handoff or next action. Integration,
   deployment and live production writes require their corresponding authorization.

In step 1, when the configured project and article audience are authorized,
commit the single-line approval receipt in the
[task publication guide](../../YouTrack/Knowledge-Base.md#publish-an-approved-task).
Attempt publication of the approved plan before the first implementation phase
and verify its issue backlink. At steps 3 and 5, refresh the same article from
the committed phase or candidate handoff. Record the verified article link or
the pending result and its next recovery action. Continue independent authorized
work while a publication result is pending.
