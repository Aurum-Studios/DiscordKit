<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-status.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Inspect current status

Input: task or repository. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

Use the existing checkout and records. Follow
[the worktree lifecycle](../worktree-lifecycle.md) for owned resource closure.
This stage creates no issue ref or worktree and preserves existing resources.

Read current Git/worktree state, durable records, active ownership, candidate/review/test evidence and available YouTrack, TeamCity and delivery receipts. Use tracker reads only when configured and not explicitly skipped. Check current observations instead of relying on historical SHAs or prior inventory.

Report the active phase and its recorded predecessor and successor refs and SHAs,
workspace disposition, candidate and tested revision, completed evidence, blockers,
pending synchronization, ownership conflicts and next exact action. Distinguish
unverified claims from authoritative results and local readiness from delivered
acceptance.

For an issue awaiting or reporting closure, report the
[final cleanup](../worktree-lifecycle.md#final-cleanup-before-done) receipt
and any remaining Done gate. Use the surviving run records to identify phase
refs or legacy refs, eligible removals still pending, and each retained
resource's owner, reason and cleanup trigger.

Remain read-only. Do not repair files, write tracker state, refresh ownership, alter schema, commit, fetch/push, start services or clean preexisting resources as part of status. Stop and join any owned read-only workers and release only temporary resources created by this invocation. Report observed branch/worktree leftovers and their known owners or uncertainty without removing them. Missing access produces a precise limitation, not fabricated success.
