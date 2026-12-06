<!-- copyright:begin
File: Docs/Air-Workflow/state-transitions.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Tracker lifecycle and synchronization

Read `.air/project.json` for tracker intent. `tracker.mode` is `youtrack` or `local`; `tracker.project_key` identifies the chosen YouTrack project when enabled, and `tracker.state_mapping` starts empty until the actual schema is discovered. Local mode performs no tracker operations. Explicit instructions to skip all tracker operations also override configuration: use the supplied local task identity and perform no tracker reads or writes. Preserve normal plan, validation and integration boundaries; never invent an issue to satisfy a workflow. Configuration contains no credentials.

## Discover the project's actual model

For separately authorized fresh-project administration, the
[YouTrack project template kit](../YouTrack/README.md) provides recommended defaults,
native-template instructions and copyable issue/handoff text.
[Explicit automatic setup](../YouTrack/Automatic-Setup.md) applies supported schema
to an existing empty project and stores verified IDs. It does not enforce issue
evidence gates or qualify inherited workflows; populated projects retain their
actual model. Routine stage work never invokes administrative setup.

For YouTrack work, use the authenticated YouTrack MCP to discover the canonical
issue, project and field/value IDs. Read the complete issue, relevant comments
and existing run records. Verify access and the configured state mapping before
tracker-dependent stage writes. If the MCP is unavailable, pause tracker work
and follow the [service connection policy](../Service-Connections.md) to resolve
the connection. Keep pending synchronization visible while independent
authorized work continues.

This preferred development model guides mapping to the project's existing schema. It does not require a new board or twelve exact state names:

| Logical stage | Evidence required |
| --- | --- |
| Backlog | Actionable captured issue |
| Planning | Coordinator begins owned investigation |
| Awaiting Approval | Concrete plan committed and handed off |
| Implementation | Concrete plan approved or authorized in-scope repair |
| Testing | Completed slice enters required checks |
| Review | Complete candidate has required checks and AC coverage |
| Documentation | Independent exact-candidate review accepted |
| Ready to Integrate | Documentation verified and independent review accepted for the exact final documentation SHA |
| Integration | Requested integration begins with readiness and protection checks |
| Deployment | Merge/source inclusion verified; required delivery pending |
| Verification | Exact delivery artifact established, with acceptance or final cleanup underway |
| Done | Acceptance policy satisfied and [final cleanup verified](worktree-lifecycle.md#final-cleanup-before-done) |

Map these logical stages to existing project values and record the mapping with actual IDs. Multiple logical stages may share one actual value; record their precise distinction in durable task state rather than manufacturing tracker churn. If a required mapping is ambiguous, ask a consequential setup question. Routine issue work never creates or changes project fields, state values, boards, workflows or permissions. Such setup needs separate explicit authorization.

Follow the [worktree lifecycle](worktree-lifecycle.md) for Git phase names and
entry gates. Keep the canonical issue ID in tracker records and the stable
workspace key in the associated phase names. For runs using phase names,
planning and its approval wait refer to `plan/<key>`. Implementation and
testing share `impl/<key>`. The
workflow's review and documentation phases use `rev/<key>` and `docs/<key>` at
their verified entry commits. Integration uses `integrate/<key>` when a separate
issue workspace is needed. Native and delegated reviews inspect the exact
candidate without opening a phase workspace. Tracker stages describe progress
and can share a Git phase workspace.

## One coordinator and verified writes

An expressly invoked capture/plan/implement/review/docs/integrate/resume stage may perform the necessary lifecycle writes for the named task. Only its designated coordinator writes; delegated workers, native reviews, unsolicited reviews, status, capacity and split proposals do not. Acquire existing exclusive issue ownership when a real coordinator is configured; otherwise ensure there is one named coordinator and do not claim a distributed lock.

### Implementer assignment

Assign the issue to the human user responsible for implementation. Use the
YouTrack MCP to resolve the user's exact account and verify it is an eligible
value for the project's Assignee field. Use the connector's current user only
when that account is verified as the implementer's. Establish implementation
ownership independently of issue reporting, tracker coordination and delegated
work. Keep the project-wide default empty so work with no known owner can remain
in the backlog.

- On authorized issue creation, set Assignee when the implementer is known
  and verified. Use the project's supported field value on creation. If the
  connector sets Assignee separately and the project permits this, use the
  dedicated assignment operation with the returned issue ID and verified login.
  An existing duplicate keeps its current owner unless the user has authorized
  an ownership handoff.
- At an authorized implementation or repair handoff, confirm that the issue is
  assigned to the verified implementer. Claim an unassigned issue for that
  user. If another account is assigned, confirm the handoff before reassigning
  and preserve unexpected changes from a concurrent writer. Leave assignees
  alone during other stage updates.
- Read back the assignee after writing and record the verified login and
  result with the task's tracker receipt. For an uncertain result, read the
  existing issue before retrying. A matching login verifies the assignment.
  Continue a pending assignment against the existing issue after resolving its
  blocker. If the implementation owner, account, eligibility, assignment
  capability or handoff is unresolved, record the blocker and leave assignment
  pending. Capture work without a verified owner only where the project allows
  an empty Assignee field.

For every necessary transition:

1. Resolve the canonical issue and real target field/value IDs. Establish the authorized stage, run, active Git phase, applicable predecessor/successor refs and SHAs, current candidate and gate evidence.
2. Immediately before writing, reread actual issue state/revision and current
   Git refs and candidate. Preserve unexpected human or other-task changes
   while reconciling a moved issue, changed scope or newer candidate. Use
   versioned writes only if the real connector supports them. Before writing
   Done or any actual state that resolves the issue, verify acceptance and the
   surviving final cleanup receipt against current state. For interim stages,
   use only a verified unresolved value. If the custom mapping offers no
   truthful unresolved transition, record the logical stage locally and leave
   the tracker write pending for reconciliation.
3. If already at the mapped target with a matching current receipt and any
   applicable assignment verified, record a verified no-op. Preserve the issue's
   truthful lifecycle and avoid replaying completed stages or reopening completed work.
4. Write only necessary existing issue fields and a concise
   [gate handoff](../YouTrack/Stage-Handoff.md) identifying task/run,
   source/target, applicable phase refs and SHAs, candidate and evidence.
   Apply the implementer assignment rule where authorized. Preserve hierarchy,
   unrelated fields and notification settings, and consolidate updates in the
   gate handoff.
5. Read back the exact state and receipt. If the call times out or its result is uncertain, inspect authoritative current state before retrying. A matching target/receipt means success without repeating the write; an unexplained revision change requires reconciliation.
6. Record actual source/target IDs, issue revision when available, candidate, UTC time, evidence and read-back outcome. A pending/failed write remains pending. Do not claim tracker synchronization or cross its required next stage gate until reconciled; retain already completed local work safely.

Capture searches for duplicates before creating and uses actual returned identity. Planning moves toward approval only after the concrete plan commit exists. Implementation alternates logical Implementation/Testing by completed slice and enters Review only for the complete validated candidate. Accepted independent review permits Documentation; confirmed defects return to authorized repair and affected testing/review. [Final documentation review](worktree-lifecycle.md#final-documentation-review) binds the accepted receipt to the exact SHA before Ready to Integrate. Integration, exact delivery and acceptance each require their separate actual evidence and requested authorization.

The coordinator prepares the review workspace at the verified implementation
candidate. The independent reviewer keeps source, index and Git history read-only
and returns the candidate/base receipt to the coordinator. A specifically invoked
tracker-coordinating review may update the named issue only with exclusive
coordination and current evidence. If a writer is active, give that owner the
findings. A blocking review preserves the reviewed candidate and receipt and
returns to the existing implementation phase for authorized rework. Status,
capacity and split remain read-only for tracker state. Recovery resumes the
truthful authorized stage and reconciles uncertain effects before retrying.

For source-only delivery, the established policy may use the exact merged
commit/tree as the artifact. Record the reason for source-only delivery and
perform source acceptance. Preserve verified merge and delivery facts when later
operations fail.

Before resolving the task, complete [final cleanup](worktree-lifecycle.md#final-cleanup-before-done)
and link its surviving receipt from the handoff. Verify removal of eligible,
merged issue-owned worktrees and local branches. Necessary retention needs a
verified disposition with the resource identity and exact tip, owner, reason,
cleanup trigger and next action. Record the verified inventory even when it
contains no eligible resources. If eligible cleanup or any disposition is still
unverified, keep the task at its last truthful unresolved stage.
