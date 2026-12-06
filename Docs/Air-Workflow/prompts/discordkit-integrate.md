<!-- copyright:begin
File: Docs/Air-Workflow/prompts/discordkit-integrate.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Integrate the verified candidate

Input: task and requested integration/delivery scope, with an exact ready
candidate or an authorized no-source disposition. Follow [the contract](../contract.md)
and [tracker lifecycle](../state-transitions.md).

When the acceptance policy authorizes closure without source changes, verify
that disposition and its acceptance requirements. Record it and proceed to
closure and final cleanup in steps 5 and 6.

For source integration, verify [documentation readiness](../worktree-lifecycle.md#final-documentation-review)
and its accepted independent review receipt against the exact candidate SHA.
Use the verified target or protected remote integration path. If a separate issue workspace is needed,
create or reuse the workspace prescribed by
[the worktree lifecycle](../worktree-lifecycle.md), normally `integrate/<key>`,
at the exact verified predecessor.

For remote integration, reconcile required gates and artifact reuse using
[the TeamCity build chain guide](../../Continuous-Integration.md). Require complete
evidence for the actual head/combined candidate or an explicitly verified exact
tree adoption; preserve producer provenance. Draft deferral, queued jobs and
incomplete receipts cannot qualify merge or delivery.

For applicable DiscordKit package or documentation delivery, follow [release
validation](../../Release/README.md) and [release tooling](../../ReleaseTooling.md).
Record the TeamCity job, exact artifact and release or platform qualification
in the run evidence. When authorized scope includes a separately owned staging
Worker, record deployment acceptance in [`Docs/Qualify/<KEY>.md`](../../Qualify/README.md).
Record any separately authorized production promotion and acceptance against the
actual production artifact.

For explicitly requested local-only source integration, use a clean checkout of
the named local target after the same candidate, review, documentation and
ownership checks. Pin its expected base and the verified candidate. Prefer a
fast-forward guarded against that expected base. If a merge is needed, prepare
and validate the combined candidate in an isolated coordinator checkout before
advancing the target; reconcile any target movement. Preserve applicable
protections and shared history. Verify final ancestry/source inclusion and the
exact resulting commit/tree. Record local inclusion, local validation and any
pending TeamCity qualification, remote delivery or live acceptance. Keep cleanup
within the requested scope and apply the preservation checks below.

1. Reconcile current candidate, AC coverage, independent review and documentation readiness. Inspect Git operations, worktrees, owners, current base and applicable remote state, branch protections, YouTrack review, TeamCity gates and publication triggers. Preserve the user's dirty checkout and other tasks. Use one integration coordinator.
2. Establish the actual requested boundary before irreversible external actions. Existing explicit authorization persists; a stage name does not add deployment, service startup or production writes beyond the requested scope. Prepare a concrete verified candidate and identify exact delivery effects before asking any necessary missing permission.
3. For remote integration, use the existing protected merge path, merge queue or equivalent verified base guard. Revalidate affected combined behavior if the base advances. Never bypass protection, force-push shared history, invent review approval or merge a different head. If a required capability/authorization is absent, return a concrete local handoff at that boundary.
4. Verify actual source inclusion/merge, exact delivery artifact and required acceptance independently. Apply authorized intermediate tracker transitions with current receipts and read-back. Refresh the [task article](../../YouTrack/Knowledge-Base.md#publish-an-approved-task) from committed integration and delivery checkpoints within the authorized scope before retiring the task checkout. Use results tied to the accepted candidate and delivered artifact. For source-only policy, identify the merged tree as artifact and perform source acceptance without inventing runtime deployment.
5. Apply lifecycle closure even when integration or delivery is blocked. Stop and join
   owned workers, release disposable resources and preserve required phase refs and task
   records. Reconcile uncertain external results against authoritative IDs and state.
   After verified source inclusion or an authorized no-source disposition, complete
   [final cleanup](../worktree-lifecycle.md#final-cleanup-before-done). Reconcile all
   issue phases and retained predecessors using the recorded run and workspace
   key or legacy refs. Remove eligible merged issue worktrees and local branches
   and verify their absence.
   For each resource that must stay, record its owner, reason, cleanup trigger, exact tip
   and next action in the surviving receipt. Apply existing authorization and protection
   rules to remote deletion.
6. Report completion and apply the authorized mapped `Done` transition only after
   verifying both acceptance and the final cleanup receipt. Read back any tracker
   transition. Keep completion pending if an eligible removal or resource disposition
   is unresolved. Report the exact merge/source artifact, actual delivery, acceptance,
   tracker synchronization, task article outcome and cleanup receipt with any pending
   action.
