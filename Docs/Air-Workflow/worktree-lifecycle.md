<!-- copyright:begin
File: Docs/Air-Workflow/worktree-lifecycle.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Branches, worktrees and stage handoffs

Keep one canonical issue, one Air run and one continuous commit lineage across
the named phases. The exclusive coordinator owns transitions. Follow
[the operating contract](contract.md) for the gates and authorization each
phase requires.

## Workspace names

The branch name and relative path under the configured worktree root are both
`<phase>/<workspace-key>`. Resolve the root from the active Air or Git workflow
and verify that each destination is under it and outside the standard checkout.
For example, `DKIT-3` stays `DKIT-3` in task records and tracker references
and uses `DKIT3` in its phase refs and folders.

| Phase | Branch and relative path | Entry gate |
| --- | --- | --- |
| Plan | `plan/DKIT3` | A named issue or explicit local task is selected for planning. |
| Implement and test | `impl/DKIT3` | The exact plan commit is approved. |
| Review | `rev/DKIT3` | The implementation candidate, base and required validation are verified. |
| Documentation | `docs/DKIT3` | Required independent review accepts the exact candidate. |
| Integration | `integrate/DKIT3` | Integration is authorized and ready, and needs a separate issue workspace. |

These prefixes describe Git workflow phases. Multiple approved implementation
milestones and their tests share `impl/<key>`. An approval wait, retry, or
completion cleanup has no phase branch of its own.

Use the same name for a phase branch on the verified remote when scope authorizes
publication and a remote branch is needed. Apply existing branch protections,
expected revision and authorization checks there. Integration may use the clean
named target or protected remote path directly when a separate issue workspace
is unnecessary.

### Active runs during adoption

Apply the phase names to subsequent runs after a reviewed adoption. An active
run opened under the previous single-branch policy finishes on its recorded
refs and workspaces under its existing ownership and recovery rules. Preserve the run's recorded plan
path and approval format. Stage entrypoints honor that arrangement and the same
approval, review and integration gates.

### Assign and verify the workspace key

1. Read the canonical task ID and run ID. Explicitly local work uses its
   recorded local task ID. Keep only ASCII letters and digits from the task ID
   and uppercase the letters. Check the task records and actual refs and paths
   for every phase. Compare names case-insensitively for portability.
2. For an empty or reserved key, or a confirmed normalized collision such as
   `AB-12` and `AB1-2` both producing `AB12`, try `ISSUE-` followed by the
   first 12 uppercase hexadecimal digits of SHA-256 over the UTF-8 bytes of
   the exact task ID, one LF, and the exact run ID. For example, `COM-1` yields
   a reserved Windows directory name and needs the fallback. Verify that the
   fallback is available across all phase names. Resolve a fallback conflict
   with the coordinator before proceeding.
3. Record one verified key for the issue/run and reuse it on resume and across
   phases. Validate each full name with `git check-ref-format --branch`, check
   filesystem name and length limits, and inspect Git prefix conflicts such as
   an existing branch named `plan`. Resolve aliases, symlinks or junctions,
   unrelated paths, conflicting ownership and occupied ref prefixes before
   creating anything. A matching name or SHA alone cannot establish ownership.

## Protect the standard checkout

Record the standard checkout's branch, HEAD, index, tracked and untracked state
before opening a phase. Preserve its baseline and report concurrent unrelated
changes without undoing them. Use the named, properly isolated phase workspace
for work. Only explicitly authorized target integration may advance the named
standard branch, and local target integration needs a clean target checkout.

Inspect task records, refs, `git worktree list --porcelain`, active sessions and
ongoing Git operations before opening or reusing a workspace. A new session
under one task shares its worktree. Coordinate with the active writer before
opening the successor. Use Air-supported operations for Air-managed workspaces.
When the owning workflow cannot create or attach the required workspace, retain
the verified predecessor and identify the pending owner action.

## Open and complete a successor

1. Finish the predecessor's authorized work and verify its exact committed
   plan or candidate, base, ownership and next gate. Record handoff intent
   with the source ref/SHA, destination ref/path and expected starting SHA in
   surviving coordinator/task storage.
2. After the gate is satisfied, create or reattach the successor at that exact
   predecessor commit. Verify the actual ref, worktree registration, path and
   HEAD before handing over. Record the predecessor and successor refs and SHAs,
   active phase, owner and next action in the handoff. A phase transition itself
   carries the existing history forward. Subsequent commits belong to the
   authorized phase work.
3. Keep the predecessor ref and any existing workspace through successor
   completion. At a wait with no open successor, a clean idle checkout can be
   released after verifying that the branch and records survive. When a
   successor completes, verify the predecessor commits are included and its
   task records can be read from the survivor before retiring eligible targets.
   Verify ancestry on the exact tips (for example with
   `git merge-base --is-ancestor`) and read records with
   `git show <surviving-ref>:<record-path>`. Retire the last issue ref only
   after verifying source inclusion on the authorized integration target and
   preservation of task and recovery records.

The coordinator prepares `rev/<key>` at the sealed implementation candidate.
The independent reviewer inspects that exact candidate/base with source, index
and commit history read-only. Record the receipt in surviving handoff storage,
or have a later authorized writer commit it. Keep the review ref pinned during
review. A changed candidate, including a documentation change that affects
qualified inputs, requires reconciliation of the affected review and validation.

### Final documentation review

Seal authorized documentation and candidate records in a commit before
checking readiness. Reuse an accepted independent review receipt if it
already identifies that exact commit and base. For a changed SHA, ask an
independent reviewer to inspect the sealed documentation commit and the
complete diff from the previously accepted candidate. The reviewer can
limit the follow-up to documentation if the diff supports that scope.
Follow the implementation repair and qualification gates for changes to
behavior or build inputs.

Keep this follow-up in the Documentation phase. The reviewer inspects
the pinned commit read-only and returns a receipt with its verdict
to the Docs coordinator. An observational review can read that commit
directly or use an owned detached checkout if checks need isolation.

Store the receipt and its location in durable coordinator or local
handoff records outside the candidate history and any retiring checkout.
This lets the receipt identify the sealed commit while preserving its SHA.
Verify the applicable documentation checks and recheck the actual phase tip
against the accepted receipt before declaring readiness, publishing the
readiness checkpoint, retiring the predecessor review ref or handing off to
integration. A missing, mismatched, pending or rejected receipt leaves
readiness pending and the predecessor retained. If the tip changes,
reconcile the new exact SHA and review before proceeding.

### Resume or return to implementation

On resume, reconcile the original issue/run, recorded handoff intent and actual
refs, worktrees, ownership and SHAs before acting. If the expected successor ref
exists but attachment or its receipt is missing, verify its identity and tip,
then finish the missing step. If the pair already matches, reuse it and record
the observation. If a tip moved, ownership differs or work is already checked
out elsewhere, retain the evidence and resolve the discrepancy with the owner.
Reattaching a released checkout uses the existing phase ref and verified tip.
Reuse the committed plan and candidate instead of replaying their commits.

A blocking review keeps the implementation ref available. After independent
review closes, the coordinator records the rejected SHA/base and receipt, then
reactivates the existing implementation workspace at its verified candidate.
If a stopped or competing writer moved either tip, reconcile the history before
continuing. Append fixes on the implementation lineage, validate the new SHA
and request fresh review. After the previous review closes, an authorized
coordinator may advance or reattach the existing review ref to the new candidate
when the old tip is its ancestor and the existing workspace is idle, owned and
clean. For ordinary Git, release the eligible review checkout before updating
its unattached ref with the verified old tip as a guard, then reattach and
verify the new HEAD. Use the owning Air workflow for Air-managed workspaces.
Preserve the old review receipt and commit. Retain divergent or uncertain
work for reconciliation.

If an authorized repair is needed after later stages have already retired the
implementation ref, reopen its recorded phase name from the latest verified
candidate in the same lineage. Check any surviving implementation ref for
ownership and ancestry before reusing or advancing it. Preserve later stage
commits and qualify the repaired candidate through testing and fresh review.

## Close owned resources

At every boundary, including failure or cancellation, stop and join owned
workers, commands and watchers. Verify exact process identities and release
owned child reservations before parent reservations. Observe active resources
without treating age as consent to remove them.

1. Checkpoint authorized owned changes and compact evidence. Inventory exact
   branch tips, unique commits, registrations, index, tracked changes, untracked
   and ignored files, active sessions and recovery material. Preserve active,
   dirty or uncertain resources. Preserve and verify recovery material outside
   the removal target. Keep private content and paths out of committed records
   and follow [cache cleanup](../Dependencies.md#cache-budgets-and-cleanup).
2. Use Air to close an eligible Air-managed worktree. Inspect whether that
   action affects the branch, run identity or task records. If the task still
   uses the worktree as its primary checkout, use the supported workspace
   handoff and read back the task's active checkout before attempting closure.
   Verify the standard checkout's branch and working state after the handoff.
   Keep the worktree and branch while Air reports it as primary. If an active
   session or preservation requirement still blocks closure, record the exact
   pending Air action for the owner. For ordinary Git worktrees, run supported
   non-forced removal from a surviving checkout.
   Delete an eligible local branch only after no worktree uses it and the
   surviving history and records are verified. Use ordinary non-forced branch
   deletion from an appropriate surviving checkout, such as the integrated
   target's checkout. Preserve the standard checkout's branch and staging. If
   Git refuses or inclusion is uncertain, retain and reconcile. Scope removal
   to the named owned resources. Preserve protected and release refs. Remote
   deletion follows existing authorization and protection rules.
3. Verify remaining refs, worktree registrations, paths and readable task and
   recovery records. Record what was removed or retained, the exact tips,
   owners, reasons, cleanup triggers and next actions in surviving records.
   Distinguish a released checkout from a deleted branch. Use
   [STATE and EVIDENCE](../Tasks/README.md) for portable summaries. Keep
   post-removal observations in discoverable coordinator/local receipt storage
   outside the removed checkout. After final retirement, verify that the
   integration target or recovery storage still holds the required records.

## Final cleanup before Done

The coordinator completes final cleanup before reporting the issue as done or
moving it to the mapped `Done` state. Verify the continued readability of
required task and recovery records. For integrated source, verify inclusion
in the authorized target. If the acceptance policy calls for closure without
source changes, record that disposition and still verify the resource inventory.
Use the recorded task/run, workspace key, phase handoffs and current Air and
Git inventories to reconcile remaining worktrees and local branches. Include
refs whose worktrees were already released, resources retained from earlier
phases, and recorded legacy refs for runs in progress during adoption. Use the
phase names to locate candidates, then verify each resource's ownership, actual
tip and disposition. A name match alone supplies no deletion authority. Direct
integration can leave no `integrate/<key>` workspace, and cleanup uses a
surviving checkout without creating one to fill that gap.

Apply the ownership and preservation checks above to every target. Remove all
eligible merged issue worktrees through their owning workflow, then delete
eligible merged local branches once no worktree uses them. Preserve the standard
checkout and unrelated workspaces. Verify that removed worktrees are absent
from their paths and registrations, deleted refs are gone, and required records
still survive.

Record a final cleanup receipt for the issue and run in surviving coordination
records outside the retired resources and sealed candidate history. Identify
the verified integration target and tip or the applicable no-source disposition,
the workspace key where applicable, the exact refs, relative paths and tips
removed, and each resource that must remain. For each retained resource,
record its path or ref, exact tip, owner, verified reason, cleanup trigger and
next action. Active work, unique data, required recovery material or a
limitation in the owning workflow can require retention. If the inventory is
empty, record that result and how it was verified.

Keep completion pending while an eligible removal, inventory item or receipt
is unresolved. A known retention condition with a verified handoff satisfies
the cleanup gate for that resource. Preserve any unresolved resource and
report the pending action while keeping verified integration and delivery
results in their own receipts.

## Workspace reuse by stage

| Stage | Workspace and closure |
| --- | --- |
| Capture, status, capacity, split | Observe existing resources. Release only disposable resources created by this invocation. |
| Plan and approval wait | Checkpoint the plan-only commit on `plan/<key>`, keep that ref through the gate and record the exact plan SHA. Use no successor workspace during the wait. |
| Implement and test | Develop and test in `impl/<key>`. Retire included child work after verification, and seal and record the candidate for review. |
| Coordinating review | Hand off `rev/<key>` pinned to the verified candidate. The independent reviewer returns a read-only receipt; the coordinator applies phase retention and cleanup. |
| Observational review and verification | Use the applicable verified phase or inspect the candidate directly. If a check needs an isolated checkout, use an owned temporary detached worktree pinned to the candidate. |
| Docs | Continue in `docs/<key>` after accepted review. Checkpoint authorized documentation and verify the [final documentation review](#final-documentation-review) before readiness and predecessor retirement. |
| Integrate | Retain the current issue ref while a gate is outstanding. Use `integrate/<key>` only for separately needed issue isolation. After verified source inclusion or an authorized no-source disposition, complete [final cleanup](#final-cleanup-before-done) before Done. |
| Resume | Reconcile and reuse the applicable phase and existing run. |
| Triage | Diagnose observationally. An authorized repair follows implementation. A separately authorized post-delivery repair may start a new run. |
| KB sync | Release owned scratch and locks after workers stop. Preserve stable and pending receipts in Git-common state. |

Capture, native or delegated review and other observational workflows have no
routine issue branch or worktree. The stage coordinator owns removal of its
resources. An independently writable child may use an owned branch when it
needs commits. Name the receiving phase and owner before dispatch, integrate
the returned work serially, and retire the child after verifying preservation.
