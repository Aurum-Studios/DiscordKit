<!-- copyright:begin
File: Docs/Tasks/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Durable task records

Keep a run's `STATE.md` and `EVIDENCE.md` in `Docs/Tasks/<KEY>/<RUN-ID>/`. The
run links to `Docs/Plans/<KEY>.md`, `Docs/Reviews/<KEY>.md` and
`Docs/Qualify/<KEY>.md` when in-scope deployed Worker qualification applies.
Link each canonical
record from its section index. Use the [plan](Templates/PLAN.md),
[state](Templates/STATE.md) and [evidence](Templates/EVIDENCE.md) templates.
Replace instructional text with actual observations. Point Air's short
`.air/plans/<KEY>-<RUN-ID>.plan.md` entry to the canonical plan.

## Task keys

Use the actual YouTrack issue key, exactly as issued, such as `DKIT-3`. Reuse
that key across all documentation sections and runs for the issue. When tracker
setup is pending and a key is unavailable, record setup status in the
[initialization record](../Repository-Initialization.md) and retain the pending
tracker work there until an issue is verified.

For explicitly tracker-free work, keep the supplied local identity. If it already
fits `SLUG-<number>`, use it as the record key. Otherwise allocate the next unused
number under a reserved local prefix such as `LOCAL`, distinct from the project's
tracker namespace. Record the mapping from the original local identity to the
file key in the plan index and run state. Preserve the original active refs and
worktree names. Finish active legacy runs on their recorded paths and follow the
[adoption procedure](../Documentation.md#adopt-the-layout-in-an-existing-project)
when moving completed records.

## Task runs

- [DKIT-13 · 20261206T142423Z](DKIT-13/20261206T142423Z/STATE.md)
- [DKIT-14 · 20261207T043708Z](DKIT-14/20261207T043708Z/STATE.md)
- [LOCAL-2 · 20261214T004410Z · DiscordKit 2.0.0 reliability and architecture](LOCAL-2/20261214T004410Z/STATE.md)
- [LOCAL-3 · 20261218T053011Z · DiscordKit 2.0.1 upstream review follow-up](LOCAL-3/20261218T053011Z/STATE.md)

## Review and qualification evidence

Keep each independent review in the issue's [review record](../Reviews/README.md).
Record platform and release qualification in the run evidence and link the
applicable [release validation](../Release/README.md) receipts. Identify the
artifact and digest, producer, revision, environment, checks, outcomes and
gaps. Keep private data and raw logs outside the authored documentation. Use
[staging Worker qualification](../Qualify/README.md) when the task actually
includes an authorized staging deployment.

## Handoff and lifecycle

Keep secrets, reservation tokens and private customer data out of records. Record exact revision identities and authoritative receipts. A plan cannot contain its own resulting commit hash; record that SHA in the subsequent handoff or state update after verifying the commit.

Use the committed [approval receipt](Templates/STATE.md#knowledge-base-publication)
and exact candidate when
[publishing an approved task](../YouTrack/Knowledge-Base.md#publish-an-approved-task).
Record the same article URL and issue backlink across progress checkpoints.

Follow [the worktree lifecycle](../Air-Workflow/worktree-lifecycle.md) at every
stage handoff. Keep one task/run and its recorded workspace key across phase
branches. Record the verified gate, predecessor and successor refs and SHAs,
active phase, ownership and next action. Keep the canonical issue ID in task
records and tracker references. Record relative worktree paths in Git and keep
personal absolute paths in local receipts.

Keep interrupted handoff intent, read-only review receipts and post-removal
observations in surviving coordinator or local receipt storage, or have the
authorized writer checkpoint them when appropriate. Verify committed records
remain readable from the surviving ref. Give each retained checkout/ref an
owner, exact tip, reason, cleanup trigger and exact next reuse action. Preserve
the standard checkout and its index while recording these facts.

Before marking the task Done, link its verified
[final cleanup receipt](../Air-Workflow/worktree-lifecycle.md#final-cleanup-before-done)
from the surviving handoff. Record the removal of all eligible merged issue
worktrees and local branches, and verify the disposition of each necessary
retention. Leave completion pending until that evidence is available.
