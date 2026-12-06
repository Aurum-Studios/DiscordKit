<!-- copyright:begin
File: Docs/Tasks/Templates/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Evidence

## Acceptance coverage

Map every AC identifier to current implementation and verification evidence. Identify gaps explicitly.

## Checks

Record exact command/procedure, UTC date, environment/toolchain, checkout and tested revision, outcome, relevant output location and limitations. Use passed, failed, skipped, blocked, baseline failure and unconfigured accurately. Do not commit credentials or private data from logs.

## Documentation checks

Record affected guides/examples and source-symbol coverage, including helpers,
private members and tests. Identify file-link versus fragment checks, documentation
build diagnostics, rendered navigation and runnable-example results separately.
State the exact tested revision, exclusions and blocked/skipped/unconfigured work.

## Independent review

Link `Docs/Reviews/<KEY>.md` for the independent review receipts. Keep the
review workspace's source, index and commit history read-only during review.
Preserve earlier receipts on rework and reconcile affected review and test
evidence against the new candidate.

For documentation readiness, record the exact final documentation SHA, its
base, the accepted independent receipt and the current verified tip in
surviving handoff records. Keep this receipt outside the sealed candidate
history so recording it preserves the reviewed SHA.

## External receipts

Record the authoritative YouTrack read-back, TeamCity build ID and candidate revision, Git integration result, exact delivered artifact and acceptance checks for the work performed. Reconcile uncertain durable effects before retrying.
Link [release validation](../../Release/README.md) for DiscordKit platform and
release evidence. If the task qualifies a deployed staging Worker, link
`Docs/Qualify/<KEY>.md` and applicable native simulator or emulator results.
Record any required production acceptance with the actual production artifact
and its promotion and rollback receipts.

## Preservation and cleanup

Record owned resources released, work preserved and any cleanup still pending. A cleanup failure does not erase a verified merge or delivery.

Follow repository-root `Docs/Air-Workflow/worktree-lifecycle.md`. Bind each
transition or closure receipt to the task/run, phase refs and exact SHAs,
worktree dispositions, gate and next action. Record successor completion before
predecessor retirement, and verified source inclusion before final issue-ref
retirement. Record ownership and commit-inclusion checks, tracked, staged,
untracked and ignored inventory, preserved commits and readable records, and
verified postconditions for refs, checkouts and processes. Identify retained
resources with exact tips, owners, reasons and cleanup triggers. Record the
standard checkout's branch, HEAD, staged and working-tree preservation and any
concurrent differences. Keep the receipt readable outside removed checkouts
without staging unrelated work or writing into the standard checkout.

For **Final cleanup before Done**, record the verified integration target and
exact commit or the applicable no-source disposition. Tie the inventory to the
recorded workspace key where applicable, all remaining issue-owned phase or
legacy refs and their paths and exact tips. Include branches whose worktrees
were already released. Verify removal of every eligible merged issue resource
and confirm that task records survive. For each retained resource, record its
identity and exact tip, owner, reason, cleanup trigger and next action. Record
the verified inventory when there were no eligible removals. Keep Done pending
for outstanding eligible removals or unverified dispositions.

Follow the cache budgets and cleanup section in repository-root
`Docs/Dependencies.md`.
Record named targets and ownership, stopped/joined owned processes, verified
removal or release, retained compatible caches and their retention, and preserved
work. Measure usage and free space before and after; report observed reclaimed
space separately from logical bytes removed, including uncertainty from concurrent
activity. List pending targets and reasons. Keep personal absolute paths local.
