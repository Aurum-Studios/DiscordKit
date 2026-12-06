---
name: discordkit-plan
description: "For discordkit: Investigate a repository task and commit a concrete phased plan, stopping before application changes."
---
<!-- copyright:begin
File: .agents/skills/discordkit-plan/SKILL.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->


# discordkit Plan

Confirm `.air/project.json` identifies project slug `discordkit` at the
repository's Git root. Resolve the canonical issue or explicit local task in
this repository and reuse its Air run when present.

Read [the operating contract](../../../Docs/Air-Workflow/contract.md), [tracker lifecycle](../../../Docs/Air-Workflow/state-transitions.md) and [this stage prompt](../../../Docs/Air-Workflow/prompts/discordkit-plan.md). Resolve configuration and task records from that Git root, not the skill directory.

Follow [the worktree lifecycle](../../../Docs/Air-Workflow/worktree-lifecycle.md)
for the plan-only handoff, normally on `plan/<key>`.
Retain the exact plan ref for approval.

Follow the selected stage's authorization and stopping point. Existing user scope and authorization govern writes; implicit skill selection alone grants no tracker, commit or external publication permission. Local tracker mode or an explicit instruction to skip all tracker operations means no tracker calls. Use actual available tools and report missing capability without inventing a connector or successful result. If required repository references are missing, identify them and preserve the task rather than substituting an unrelated workflow.
