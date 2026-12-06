<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-resume.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Recover an existing task

Input: interrupted task/run or existing Air branch/worktree. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

Use [the worktree lifecycle](../worktree-lifecycle.md) to resume the
already-authorized phase or its interrupted handoff within the same run.

1. Inspect current PLAN, STATE and EVIDENCE, commits, index and worktree changes,
   Git operations, worktree inventory, active writers and resources, YouTrack issue,
   TeamCity results and delivery receipts. Resolve the recorded phase refs, exact tips,
   worktree paths, ownership and any handoff intent.
2. Reconcile what actually completed and the last authorized stage. After verified
   source inclusion or an authorized no-source disposition, resume any pending
   [final cleanup](../worktree-lifecycle.md#final-cleanup-before-done) from a
   surviving workspace using the recorded run, phase refs and current inventory.
   Preserve any accepted integration and delivery receipts. For an interrupted
   phase handoff, if only the successor
   ref exists and matches the expected SHA and owner, attach its missing worktree. If the
   matching pair exists, reuse it and finish only the missing receipt or action. If neither
   exists, apply the normal entry checks before creating anything. Reconcile moved tips,
   divergent work and foreign ownership before mutation. Read authoritative state before
   retrying uncertain commits, tracker or Knowledge Base writes, TeamCity runs, merge or delivery.
3. Continue the authorized unfinished stage at its next exact action. A resume invocation does not approve a pending plan, reopen completed work, authorize new scope or add integration/delivery permission. If only a material decision remains, finish independent concrete preparation and ask only for that decision.
4. Update durable state with truthful evidence and synchronize only necessary mapped lifecycle changes when tracker coordination is authorized. Reconcile prior article and issue backlink intents using the [task publication recovery](../../YouTrack/Knowledge-Base.md#publish-an-approved-task) before refreshing an approved checkpoint. Honor local mode and explicit skips. Report pending transitions and article outcomes accurately.
5. Apply the recovered phase's handoff and lifecycle closure. Stop and join workers,
   release owned resources, and keep the required predecessor and records until the
   successor completes and verifies inclusion. Report the recovered issue/run, existing
   refs and SHAs, worktree disposition, verified progress and exact next action.
