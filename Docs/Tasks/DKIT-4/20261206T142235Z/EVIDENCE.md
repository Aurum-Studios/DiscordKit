<!-- copyright:begin
File: Docs/Tasks/DKIT-4/20261206T142235Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-4 evidence

## Baseline and acceptance coverage

The December 6, 2026 planning probe exercised unmodified
`9abd9d2ee0aba8458e93eba67465ac93e869c185` on arm64 macOS with Apple Swift
6.4.2 (`swiftlang-6.4.2.1.9`). A disposable offline SwiftPM package compiled
copies of the base's `DiscordBits`, `DiscordCore` and `DiscordModels`. The
probe parsed ASCII type-10 components, called `MessageComponent.validateMessage`
with V2 enabled and constructed `InteractionModal` with the same roots.
`swift run --package-path <owned-scratch> -j 2 Probe` exited zero. The probe
recorded observed behavior and used no Discord connection.

| Display lengths in one payload | Message validator | Modal initializer |
| --- | --- | --- |
| 4,000 | Accepted | Accepted |
| 4,001 | Accepted | Rejected with `invalidValue` |
| 2,000 + 2,000 | Accepted | Accepted |
| 2,000 + 2,001 | Accepted | Accepted |

| ID | Planning evidence and remaining check |
| --- | --- |
| AC-01 | Probe reproduced the single and aggregate message gaps. The source traversal includes the sanctioned Section and Container nesting. Candidate nested boundaries and wire assertions remain pending. |
| AC-02 | Probe reproduced the modal aggregate gap and confirmed the existing per-display cap. Candidate Text Input isolation and modal boundary tests remain pending. |
| AC-03 | Source trace reached the actual message, forum, webhook, callback, follow-up and DSL callers through the shared model paths. Candidate typed endpoint and DSL regressions remain pending. |
| AC-04 | Modal and adjacent text validation use `unicodeScalars.count`. The upstream text specifies a limit without defining a Unicode unit. Candidate Unicode, inbound tolerance and edit/byte-cap regressions remain pending. |
| AC-05 | The [plan](../../../Plans/DKIT-4.md) identifies the affected symbol contracts, authored guides and parity evidence. Implementation documentation, DocC rendering and qualification remain pending. |

## Planning checks

The checkout, local tracking ref and advertised GitHub default branch agreed
at the exact base. The planner checked phase ref names and worktree roots,
tracked and local run records, and active chats before creating the worktree.
The Git-common `dkit-receipts/DKIT-4/20261206T142235Z/plan-handoff.json`
records the verified parent, scoped committed diff, copyright and link checks,
exact plan SHA, and issue read-back after the commit is sealed. Full package,
DocC and hosted checks belong to the candidate validation in the plan.

## Resources and handoff

The isolated probe occupied 143,288 KiB before its owned temporary package
was removed. The planning volume showed about 315 GiB available before the
probe. Read-only workers finished. Keep the attached `plan/DKIT4` checkout
and its ref at the sealed planning tip for the approval gate.
[Run state](STATE.md) records the next action.

## Phase 1 · Models validation

New tests against the approved base reproduced five failed assertions across
four tests. The message validator accepted a single or combined display over
the limit, including nested and Unicode fixtures, and the modal initializer
accepted oversized sibling totals. The same tests then passed with the
implementation. The isolated four-suite run passed all 52 tests in
`ComponentTests`, `InteractionRequestTests`, `ComponentEmbedTests` and
`MessageTests`. The offline SwiftPM probe used unmodified local sources from
the approved base for the red run and overlaid the two implementation files
for the green run. Logs are in the Git-common `dkit-receipts/DKIT-4/20261206T142235Z/checks/`.

AC-01, AC-02 and AC-04 have focused coverage. The tests assert the inclusive
boundary, nested traversal, exact JSON and Unicode text, independence from
Text Input limits, fresh budgets, edit field presence, permissive inbound
projections and the existing Component Embed cap.

## Phase 2 · Typed requests and builder coverage

The pinned root package built successfully. The focused Swift run passed all
12 route cases in `TextDisplayEndpointTests` and all 10 tests in `BuilderTests`.
The initial focused run selected only the builder suite because SwiftPM took
its test inventory before the HTTP suite was added. A fresh test invocation
selected and passed both suites.

AC-03 is covered by the channel create/edit, forum starter, webhook
execute/edit, interaction original/follow-up, and typed callback cases, with
HTTP 204 and returned callback results. Every route rejected 4,001 before
the scripted transport ran, then sent the exact 4,000-scalar payload through
its ordinary serializer. The immediate and deferred DSL tests compare
model JSON after escaping in a typed display and combining a raw display from a
separate declaration. No new caller-side validation was needed.
