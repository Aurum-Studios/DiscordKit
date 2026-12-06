<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-capture.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Capture actionable work

Input: observations, intended improvement and the target project. Follow [the contract](../contract.md) and [tracker lifecycle](../state-transitions.md).

Use the existing checkout and records. Follow
[the worktree lifecycle](../worktree-lifecycle.md) for owned resource closure.
This stage creates no issue ref or worktree and preserves existing resources.

1. Confirm the current repository and configured tracker mode. Read relevant source, documentation and existing task records. Search actual tracker/local backlog for duplicates before creating work. Distinguish reported observations from safely reproduced behavior.
2. Describe the trigger, current result, expected result, impact and observable acceptance criteria. Separate independent changes; preserve existing issue lifecycle when adding to a duplicate. Ask only consequential scope/behavior questions.
3. In YouTrack mode, an express capture invocation authorizes necessary
   search, creation and updates for the supplied observations and chosen project.
   Discover the actual schema, follow the [implementer assignment rule](../state-transitions.md#implementer-assignment)
   for new issues, and verify writes against the returned issue identity.
   Schema changes and separate notifications require their own authorization.
   In local mode or an explicit skip instruction, prepare a local capture using
   the current task identity.
4. Return canonical issue links or local records, duplicate decisions, evidence quality and next planning action. Capture does not start implementation, create Air tasks or grant commit/publication permission for unrelated files.
5. Stop and join owned investigation workers, release owned temporary resources and report any retained resources. Preserve existing local records, branches and checkouts; capture creates no issue checkout to leave behind.
