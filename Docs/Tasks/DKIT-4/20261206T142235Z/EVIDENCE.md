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
probe. Read-only workers finished. At the planning handoff, the
`plan/DKIT4` checkout and ref both held the approval commit. The implementation
handoff later released that checkout and preserved the ref.
[Run state](STATE.md) records the current disposition.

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

## Phase 3 · Local qualification

The code and documentation candidate `687b38c77dfa802edc08ece211b99e4c4474e373` was tested against
`9abd9d2ee0aba8458e93eba67465ac93e869c185` on arm64 macOS 27.2.1 with Apple Swift 6.4.2 and Xcode
27.2 (27B52). The review seal adds these two run records to that candidate.
The final handoff verifies the evidence-only diff and records the exact
review SHA.

| Check | Result |
| --- | --- |
| Swift build and tests | `swift build --force-resolved-versions -j 2` and `swift test --force-resolved-versions -j 2` passed. Swift Testing reported 2,749 tests in 343 suites across 34 test products. The optional MLS++ interoperability case was skipped. |
| Python and browser | `python3 -m unittest discover -s Tools/ci` completed 705 tests with eight skips. `node --test Browser/DiscordActivityBridge/*.test.mjs` passed all 38 tests. |
| Documentation examples and links | `python3 Tools/ci/documentation_examples.py` verified 32 listings. Copyright, Git whitespace and 11 added repository Markdown links passed, including the heading fragment used by the parity record. |
| Curated guides | `python3 Scripts/youtrack_knowledge_base.py verify --root . --revision <tested-sha>` passed with 30 sources, 36 pages and zero link warnings. |
| Native DocC | The configured archive command encountered SwiftPM's missing synthesized test module after the compiler emitted its graphs. Verified all 38 public graph shards for 36 modules across the root and both authoring packages and reran archive conversion with `--skip-symbol-graphs`. Strict conversion and merge passed. |
| Rendered references | Verified the rendered message validator, modal initializer, DSL Text Display declaration and both authoring guides. All five pages show the shared budget and resolve through their parent topic links. |

AC-01 and AC-02 pass the inclusive message and modal boundaries. AC-03
passes all 12 scripted routes and immediate/deferred builder coverage. AC-04
passes scalar counting, unchanged wire text, parser and inbound behavior, and
independent Text Input and Component Embed checks. AC-05 is covered by the
updated declarations and guides, changelog, linked [parity evidence](../../../Parity/changes/2026-12-06-text-display-budget.md)
and rendered references. Live Discord Unicode counting and hosted qualification
remain separate.

The logs and rendered-content hashes are under
`dkit-receipts/DKIT-4/20261206T142235Z/checks/` in Git-common storage. The
coordinator used one two-job lane for root build/test and DocC. The bounded
Models comparison used a separate temporary package and one compiler job.
Shared SwiftPM and identified DiscordKit scratch measured about 13.9 GiB
before DocC admission. The coordinator reclaimed the Swift Build products
before the native archive build, then removed the owned root and two nested
build directories after collecting evidence. The read-only workers completed.

The advertised default ref stayed at the approved base. During this run the
standard checkout's local `main` advanced to
`d1b1b67bd1d5233a80607a893f23424feeb5c36f` with separate CI changes.
The implementation remained on the approved lineage and was tested there.

## Documentation checkpoint

The [independent implementation review](../../../Reviews/DKIT-4.md)
accepted the tested candidate and its base. Documentation started at the
exact accepted commit and carried forward the two run records from the
coordinator's review pin. The documentation diff clarifies the inclusive
budget in the Models reference and guides and uses the existing DSL escaping
fixture as a worked example. Existing runnable tutorial listings are still
applicable.

The documentation coordinator checks the full diff from the tested revision
before carrying forward the package and route test results. The affected
Models API comments and catalog receive a fresh strict DocC conversion and
rendered-page inspection. Exact check outcomes, the final independent review
receipt and the readiness handoff live in Git-common
`dkit-receipts/DKIT-4/20261206T142235Z/documentation/` to preserve the
sealed candidate's identity.
