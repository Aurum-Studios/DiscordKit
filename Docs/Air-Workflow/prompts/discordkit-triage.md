<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-triage.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Diagnose failed checks or delivery

Input: exact failure/run, candidate and diagnosis-only or repair scope. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

Follow [the worktree lifecycle](../worktree-lifecycle.md). Diagnosis uses
the existing evidence without a phase workspace. Authorized repair follows
the lifecycle's implementation phase.

1. Read actual logs/status, candidate/base, environment, recent changes, CI triggers and task/delivery receipts. Separate source defects, baseline failures, tooling/transport failures, unavailable capabilities and stale evidence. Do not assume a queued or interrupted operation failed.
2. Reproduce safely using focused offline checks where possible. Delegate bounded independent hypotheses. Revisit the hypothesis after repeated failed approaches; a green unrelated check or repeated retry does not explain the failure.
3. Diagnosis-only remains read-only for source, Git, tracker state and external mutations. Return the confirmed cause/evidence or remaining uncertainty and a concrete scoped remedy.
4. When repair is authorized, resume or reopen the implementation workspace from
   the latest verified candidate in that lineage. If returning from review,
   retain the prior receipt and follow the rework handoff. Verify the
   [implementer assignment](../state-transitions.md#implementer-assignment) in
   YouTrack mode when tracker coordination is authorized. Run affected checks
   and obtain independent review on the new candidate. Update documentation and
   evidence and commit coherent owned changes under the normal gates.
5. Preserve actual merge/delivery facts. A post-delivery repair needs the appropriate authorized repair scope/run; do not rewrite shared history, reopen done work, restart production or replay uncertain effects automatically. Report cause, exact fix/candidate, checks and remaining delivery/acceptance boundary.
6. Stop and join owned workers and release owned temporary resources. Diagnosis
   preserves preexisting refs and worktrees and reports leftovers. Authorized repair
   follows implementation closure and the applicable successor gate. Record the
   exact candidate, continuing action and any retained workspace, owner, reason and
   cleanup trigger.
