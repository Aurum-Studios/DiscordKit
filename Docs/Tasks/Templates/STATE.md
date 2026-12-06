<!-- copyright:begin
File: Docs/Tasks/Templates/STATE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Task state

## Current identity

Record canonical task/run, repository, stable workspace key and confirmed
disambiguation if used, active workflow phase, current implementation milestone,
verified base, plan commit, approved scope, candidate SHA and actual HEAD.
Record the active phase ref and relative worktree path or its disposition.
For an active legacy run, use its recorded refs and paths.
Identify the next exact action and any blocker.
Link `Docs/Plans/<KEY>.md` for the current record layout and record the original
local identity if the file key is an alias. Use the exact approved plan commit for this run.

## Tracker synchronization

Record configured mode and canonical issue/project when enabled; otherwise record the explicit local identity/skip instruction. Preserve actual state field/value IDs, state mapping, last observed issue revision, verified transition receipt and pending transition. Never label a pending or uncertain write successful.

## Knowledge Base publication

When task publication is authorized, the coordinator adds a standalone line
`Knowledge Base plan approval: <full plan commit SHA> Docs/Plans/<KEY>.md`
after actual approval of the exact plan and commits this receipt. Preserve
the original approval line for an active legacy run. Record the project, issue and article
IDs and URLs, read-back of the issue backlink, the plan and candidate SHAs and
the exact stage/checkpoint. Record pending writes with the verified partial
outcome and next recovery action. Keep article publication results distinct
from issue lifecycle receipts.

## Ownership and resources

Identify coordinator and active workers, exact path ownership, permitted resources and stop conditions. Record reservation references only when a real coordinator exists; keep live tokens out of committed records. Distinguish configured limits from actual admitted workers.

Follow the cache budgets and cleanup section in repository-root
`Docs/Dependencies.md`.
Record each cache/build/scratch root, owner, shared or private use, compatible
variant, measured usage with observation time, expected additional peak demand,
retention and cleanup state. Include the shared host/filesystem budget, observed
free space, reserve and other active agents' demand or uncertainty. Keep exact
personal absolute paths in local records; commit portable path references and
bounded summaries. Identify retained resources and pending cleanup explicitly.

## Handoff and delivery

Link current run evidence and `Docs/Reviews/<KEY>.md` when available. Link
applicable [release validation](../../Release/README.md) and any in-scope
`Docs/Qualify/<KEY>.md` staging Worker receipts. Record Git integration, TeamCity qualification,
delivery artifact, acceptance and cleanup with exact identities and authorization
boundaries. Preserve already verified facts if a later operation fails.

Follow repository-root `Docs/Air-Workflow/worktree-lifecycle.md`. Record the
verified gate, predecessor and successor refs and their exact SHAs, expected
successor start SHA, worktree dispositions, active phase, coordinator and next
action. If no successor is authorized, record the unmet gate and the retained
ref. For an interrupted transition, link the surviving intent receipt, report
which steps Git and the owning workflow confirm and name the next missing step.
For rework, preserve the rejected candidate and receipt, and track the resumed
implementation ref and the next candidate requiring fresh review.

Record the standard-checkout baseline and observed concurrent changes, removed
checkouts/refs and each retained resource's exact tip, owner, reason and cleanup
trigger. Give the exact reuse or reattach action and the surviving location of
required records and post-removal receipts.

Follow **Final cleanup before Done** in repository-root
`Docs/Air-Workflow/worktree-lifecycle.md`. Record the status and surviving
receipt location before marking Done. Name the outstanding action or evidence
when cleanup is pending. For verified closure, link the post-cleanup inventory
showing eligible removals and any documented necessary retention.
