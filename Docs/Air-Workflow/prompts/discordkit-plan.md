<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-plan.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Commit a concrete plan

Input: canonical issue or existing local task identity and desired outcome. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

Follow [the worktree lifecycle](../worktree-lifecycle.md) for the planning
branch and worktree, normally `plan/<key>`. Record the stable workspace key
with the selected issue or explicit local task and its run.

Read the affected [language profiles](../../Languages/README.md), including
**Preferred tools and dependencies**, before proposing tool or dependency choices.
Record applicable preferences and resolve material conflicts with existing choices
in the plan; leave unrelated or unspecified choices open.

Use [the documentation standards](../../Documentation.md) to identify affected
guides, symbol contracts, examples and operational/reference material in each
phase, with concrete documentation acceptance and validation.

For CI or parallel-test changes, read [the TeamCity build chain guide](../../Continuous-Integration.md).
Plan explicit platform/build/test barriers and independent jobs within each
phase: all platforms pass before builds, all builds pass before tests. Include
execution contracts/preflight, complete inventory and disjoint assignments,
compatible build artifacts, nested CPU/memory budgets, receipt reconciliation,
required gates and candidate/reuse evidence. Define baseline and hosted
measurements before claiming capacity or performance improvements.

1. Inspect the complete issue/input, repository instructions, source, current plans,
   Git operations, base, refs, worktrees and active ownership. Reuse the same Air run
   and a verified planning workspace before allocating one. Preserve the
   standard checkout, including its existing work and staging. Establish one writer
   and verify tracker connectivity and mapping when enabled.
2. Investigate actual callers, invariants, baseline behavior and viable approaches. Delegate useful bounded read-only questions. Resolve routine engineering decisions; ask only questions affecting product behavior, material scope, compatibility or data handling.
3. Reuse `Docs/Plans/<KEY>.md` and the run's `STATE.md` and `EVIDENCE.md`
   for work under the current layout. Active legacy runs keep their recorded
   plan and run paths. Create missing records from the [task templates](../../Tasks/README.md) and
   add the plan key and title to the plan index. Record stable AC IDs, ordered
   phases, prerequisites, owned scope, dependencies, real validation,
   documentation, exit conditions, compatibility/rollout and uncertainties. Add
   or reuse a short Air plan-view entry linking the canonical plan. Keep this
   stage scoped to planning records and their navigation.
4. Commit only the owned plan/task changes with a scoped plan message. If the current concrete plan is already committed, verify and reuse that receipt without manufacturing another commit/run or replaying completed lifecycle writes. Inspect the actual parent and plan-only diff, verify the resulting SHA and record the handoff. In YouTrack mode, synchronize the mapped approval-waiting state with verified read-back; report pending synchronization accurately. Do not push without existing authorization.
5. Stop and join workers and release owned disposable resources. Retain the planning
   ref, exact plan commit and records for approval. The lifecycle permits closing a
   clean idle checkout if ownership, refs and records are preserved. Return the plan
   path, issue/run and stable key, planning ref and worktree disposition, exact base and
   plan SHA, consequential decisions and next `discordkit-implement` action.
   Stop before implementation or opening its workspace. Approval must cover the exact
   plan commit.

The implementing coordinator uses the verified handoff to publish the approved
plan at the [approval checkpoint](../../YouTrack/Knowledge-Base.md#publish-an-approved-task).
