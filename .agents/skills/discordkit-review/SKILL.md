---
name: discordkit-review
description: "For discordkit: Independently review an exact repository candidate and report evidence-based findings without source edits."
---
<!-- copyright:begin
File: .agents/skills/discordkit-review/SKILL.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->


# discordkit Review

Use the `discordkit` repository's existing Air task and Git root. Confirm `.air/project.json` identifies project slug `discordkit` before acting; this repository-local skill does not select another product or worktree.

Read [the operating contract](../../../Docs/Air-Workflow/contract.md), [tracker lifecycle](../../../Docs/Air-Workflow/state-transitions.md) and [this stage prompt](../../../Docs/Air-Workflow/prompts/discordkit-review.md). Resolve configuration and task records from that Git root, not the skill directory.

For the named Review phase, use the workspace prepared by the coordinator at
the exact candidate under
[the worktree lifecycle](../../../Docs/Air-Workflow/worktree-lifecycle.md),
normally `rev/<key>`.
Keep source, index and history read-only. Native and delegated review use the
existing candidate and need no phase workspace.

For final documentation review, inspect the sealed documentation commit as
an observational follow-up and return the exact candidate/base receipt to
the Docs coordinator.

Follow the selected stage's authorization and stopping point. Existing user scope and authorization govern writes; implicit skill selection alone grants no tracker, commit or external publication permission. Local tracker mode or an explicit instruction to skip all tracker operations means no tracker calls. Use actual available tools and report missing capability without inventing a connector or successful result. If required repository references are missing, identify them and preserve the task rather than substituting an unrelated workflow.
