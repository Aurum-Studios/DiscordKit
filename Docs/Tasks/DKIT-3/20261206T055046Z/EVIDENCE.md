<!-- copyright:begin
File: Docs/Tasks/DKIT-3/20261206T055046Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-3 evidence

## Planning checkpoint

- YouTrack MCP returned the canonical issue, its acceptance criteria and the
  DiscordKit project state names. The field and value ID gap is recorded in
  [state](STATE.md#tracker-synchronization).
- Local `main`, the remote tracking ref and the live `origin` main head
  agreed at `34ec5a62c236b25cc9eefed0fc4218f5928181bb`. Git and the Codex
  chat inventory identified this planning chat and separate DKIT-1 and DKIT-2
  work. There was no earlier DKIT-3 record or phase ref.
- The official announcement and pinned change establish the audio discriminator
  and four optional members. Source inspection verified shared REST and Gateway
  projections and the request allowlist. [Plan and source links](../../../Plans/DKIT-3.md#problem-and-intended-behavior)
- The planning host reported Apple Swift 6.4.2 on arm64 macOS. This checkpoint
  concerns the plan Markdown and Git handoff. Product build, test, DocC and
  parity results are pending implementation.
- The plan SHA, plan-only diff checks, worktree disposition and tracker
  observation are recorded after commit in the local Git-common receipt named
  in [state](STATE.md#current-identity).

## Phase 1 · Typed audio metadata

- The baseline decoder and the added discriminator-only fixture ran against
  approved source at `efa5b431466319eacdbe83f7a43433255a65132f`. The fixture
  retained the raw discriminator `"audio"` and failed on the expected missing
  known value.
- `swift build --force-resolved-versions --jobs 5 --target DiscordModels`
  passed. Apple Swift 6.4.2 emitted the model graph from that build. Comparison
  to the approved base's model graph found the audio declarations and no
  removed symbol paths. The DiscordModels DocC curator check passed after
  regenerating the reference.
- `swift test --force-resolved-versions --jobs 5 --filter 'MessageTests'`
  passed 15 tests. Complete, partial, empty and omitted audio metadata, malformed
  nested values, raw fields, decoder bounds, redacted diagnostics and the
  existing image and video projections cover DKIT-3-AC1 and DKIT-3-AC3.

## Phase 2 · REST, Gateway and request validation

- `swift test --force-resolved-versions --jobs 5 --filter 'MessageTests|MessageRequestTests|GatewayDispatchTests|MessageEndpointTests|MessageCatalogIntegrationTests'`
  passed 52 tests across five suites. The scripted REST peer observed exactly
  one bot-authenticated message GET. Both Gateway dispatches retained complete,
  partial and omitted audio previews, conventional embeds and future fields. The
  update fixture distinguished an omitted embed list from an empty list.
- The message-create fixture rejected each response-only key independently
  and encoded the same expected JSON for an authorable rich embed. The fixtures
  cover DKIT-3-AC2 and DKIT-3-AC4 through the public caller paths.

## Phase 3 · Documentation, parity and package validation

The product and reference checks ran at
`a845e9ba3545933e4a46f5b2072e428078626b12` on arm64 macOS with Apple Swift
6.4.2 and Xcode 27.2. The handoff commit records evidence only.

| Check | Result |
| --- | --- |
| `swift build --force-resolved-versions --jobs 3` | Passed. |
| `swift test --force-resolved-versions --jobs 3 --no-parallel` | The run reported 2,734 tests across 342 suites. One existing NIO malformed-host assertion failed. Every DKIT-3 test passed. |
| Exact approved-base NIO check | The same failure reproduced under `HTTPAdapterTests/requestValidation` at `efa5b431466319eacdbe83f7a43433255a65132f` with the pinned dependencies, the same compiler and an isolated build root. |
| `python3 -m unittest discover -s Tools/ci` and `node --test Browser/DiscordActivityBridge/*.test.mjs` | Passed 705 Python tests and 38 browser tests. |
| Documentation examples and local YouTrack verification | Both configured checks passed. The Swift example extracted from the reading guide also compiled and ran its assertions using the candidate libraries. |
| Native DocC archive | Strict conversion and merge passed for 36 library modules. The rendered guide section and its links to the audio case, property, type and request models resolved. |
| Source API | The release comparison to the preserved `0.19.0` reference accepted a hypothetical `0.20.0` version. The like-for-like compiler comparison against the exact approved base isolated 14 added symbols and 20 added relationships in DiscordModels, with zero changed or removed symbols. The new enum case requires the pre-1.0 minor increase under the project's policy. |
| Parity discovery, generation and validation | All three checks passed under the repository's recorded audit date `2026-11-05`, as used by the Linux CI audit. Each current-date command failed with the same reviewed-evidence freshness error on the approved base and candidate. |
| Source and handoff hygiene | Copyright, relative links, staged and committed diff checks passed. |

The DocC archive used `python3 Tools/ci/build_documentation_site.py --archive-only --skip-symbol-graphs --jobs 3`
after generating and verifying fresh public-library graphs for the exact
candidate. SwiftPM's package-wide export returned a missing generated test
wrapper module for each authoring package. Their owned library graphs were
validated against the manifests before strict conversion. The root graphs
were emitted from the validated package build using the matching SDK and
its Clang module maps.

The source and reference evidence is under the Git-common run directory in
[state](STATE.md#current-identity). The coordinator removed the implementation
build roots, compiled baseline, DocC archives, tool build output and local
bytecode caches after verifying the receipts. The plan and implementation
checkouts are retained at their recorded tips. The shared SwiftPM cache
remains available to its host owner.

## Acceptance and review handoff

| Criterion | Evidence |
| --- | --- |
| DKIT-3-AC1 | Audio discriminator, all four typed strings, partial and empty objects, omission and malformed input are covered in the model suite. |
| DKIT-3-AC2 | Scripted REST GET and Gateway create and update fixtures expose the same audio metadata, preserve sparse updates and leave URLs as strings. |
| DKIT-3-AC3 | Original raw trees, exact numeric lexemes, future discriminators, existing projections and bounded redacted decoding passed. |
| DKIT-3-AC4 | Both response-only keys were rejected independently. The rich-embed control encoded its expected body. |
| DKIT-3-AC5 | Strict native reference, the executable reading guide example, the scoped parity resolution and source compatibility checks passed. |

The initial review examined the shared response projection, the REST and
Gateway caller paths, the rich-embed regressions and the scoped parity evidence
against the [approved plan](../../../Plans/DKIT-3.md). The inherited full-test
and current-date parity failures blocked that handoff. The
[triage checkpoint](#triage-checkpoint) records their resolution.

## Triage checkpoint

The repaired product tree at `a45362b4170f03f265a16d2d9f17c461fd8beb9d` passed
the local validation gates on arm64 macOS with Apple Swift 6.4.2 and Xcode
27.2. This record supersedes the inherited check failures on the predecessor
`8b112029cf60b5b4dcb1609949a232547db4dc33`. The approved DKIT-3 baseline is
`34ec5a62c236b25cc9eefed0fc4218f5928181bb`.

- Foundation can retain an encoded spelling in the host view. The shared NIO
  request-target guard checks the decoded host for forbidden bytes before
  connection admission. The HTTP and WebSocket validation fixtures and the
  previously failing public HTTP case passed. The repair reuses the exact
  transport change from `790c6c6aa2181b034dd07b6c9cd9e9eed8e11e59`.
- The stale parity failures came from the inherited evidence dates. The
  [source refresh ledger](../../../Parity/reviewed-source-refresh-2026-12-06.json)
  matches all 57 inherited pins, and the audio preview now has its own reviewed
  pin and response field mappings. The collector preserves the immutable
  discovery bases when verification dates advance. The current-date and
  recorded-date inventory, generation and parity commands passed under the
  original 30-day policy. The shared refresh evidence comes from
  `91a2269362e0f9e5db3e7cec5cce8b1e8822a7f5`.

| Check | Result |
| --- | --- |
| Pinned root Swift build | Passed. |
| Focused Swift tests | 88 tests across eight suites passed, including the repaired NIO path and existing DKIT-3 fixtures. |
| Full Swift suite | 2,735 tests reported across 342 suites with no failures. The opt-in external MLS++ fixture was skipped. |
| Helpers and bridge | Python reported 705 tests with eight skips and no failures. All 38 browser tests passed. |
| Documentation | All 32 example listings, the executed audio snippet and exact-revision local Knowledge Base verification passed. Strict DocC conversion and merge succeeded for 36 public modules using fresh verified library graphs. The rendered audio and NIO guides were inspected. |
| Source API | The compatibility check passed and its public API delta matched the previously reviewed DKIT-3 product. |
| Repository hygiene | Copyright, relative links and Git diff checks passed. |

Independent read-only checks covered both repair diffs, source-pin provenance,
collector baseline selection and the unchanged audio behavior. The approved
plan remains readable after retirement of its checkout. The run's Git-common
`triage/` directory holds the exact candidate, validation logs, worktree
disposition and independent review handoff. All commits stay local.

## Documentation checkpoint

The checkpoint continues from the independently accepted candidate
`e20b34a828caf5ae41e72837069175afa8f6f66b` against recorded base
`34ec5a62c236b25cc9eefed0fc4218f5928181bb`.

The reading guide identifies the REST and Gateway access paths, shows an audio
discriminator with omitted metadata, and explains absent versus empty embeds in
a sparse Gateway update. It names the preview description property and its
diagnostic redaction boundary. The changelog links to scoped compatibility
guidance. Source inspection confirmed that the existing public and internal
audio contracts and the NIO adapter guidance match the implementation.

The pinned `DiscordModels` target built on arm64 macOS with Apple Swift 6.4.2
and Xcode 27.2. The model-only DocC curator reported zero generated changes.
Strict conversion rebuilt the affected archive and inspection resolved nine
guide and symbol links. The revised Swift guide example compiled and ran
with assertions, and all 32 maintained DocC example listings passed. The
accepted triage receipts cover the full 36-module archive and product checks.
The Documentation diff changes only Markdown and run records.

The [review record](../../../Reviews/DKIT-3.md) preserves both earlier verdicts.
The exact sealed candidate, its check receipts, final independent review and
readiness record are stored under `docs/` in the same Git-common run directory.
