<!-- copyright:begin
File: Docs/Tasks/DKIT-5/20261206T142257Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-5 evidence

## Acceptance coverage at entry

| ID | Current evidence and remaining check |
| --- | --- |
| AC-01 | Source inspection confirmed the old validator's plural-array requirement. The base catalog fixture establishes the legacy output and rejection behavior. The new shape and legacy compile fixtures are pending. |
| AC-02 | The pinned Desktop contract identifies nullable OAuth arguments. Inspection found no validation of these keys at the base. Shared typed/raw validation and precedence fixtures are pending. |
| AC-03 | Base catalog fixtures verify credential and payload reflection redaction. Existing code bounds the entire JSON object and the outgoing frame. Expanded options and transport-sentinel redaction fixtures are pending. |
| AC-04 | Base RPCClient source and the scripted peer show the runtime envelope and response path. Capturing AUTHORIZE frames and exercising out-of-order replies remain pending. |
| AC-05 | Desktop guide, reference, changelog and maintained parity row were identified. New examples, DocC inspection, parity regeneration and API comparison remain pending. |

## Baseline and planning checks

- On December 6, 2026, `git ls-remote --symref origin HEAD refs/heads/main`
  reported remote HEAD targeting `main` at
  `9abd9d2ee0aba8458e93eba67465ac93e869c185`. The local branch and tracked
  remote tip matched. `git status --porcelain=v2 --branch`,
  `git worktree list --porcelain`, ref and history searches, Git-common
  receipt inspection, and the active chat list established the entry
  inventory.
- The YouTrack MCP returned the full DKIT-5 description and acceptance
  criteria. It reported zero comments and attachments, the DKIT project,
  and unresolved Backlog at revision `2026-12-06 02:04:06` as displayed
  by the connector. Project and schema reads confirmed the project name and
  configured state names.
- `git grep` and source inspection traced the raw initializer, legacy
  factory, response projection, frame encoder, existing RPC fixtures and
  the separate Activity callers. The
  [pinned specification](https://github.com/discord/discord-api-docs/blob/bb6484953b729f0ce67e80caa5509e9ec25796ae/developers/topics/rpc.mdx#authorize-authorize-argument-structure)
  and the [Discord clarification](https://github.com/discord/discord-api-docs/commit/a929d79cdfbaef7bf6fad7e396e638f60c2d2ac0)
  establish the intended Desktop arguments.
- Existing exact-base receipts in Git-common
  `dkit-receipts/DKIT-3/20261206T055046Z/integration/` identify Apple Swift
  6.4.2 on Xcode 27.2 (27B52), arm64 macOS, and passing
  `swift build --force-resolved-versions --jobs 6` and
  `swift test --force-resolved-versions --jobs 6 --parallel --num-workers 3`
  on the base. The full-run log includes a passing `RPCCatalogTests` suite
  among the 2,740 Swift tests. The same run's
  `certification/verified-certification.json` binds hosted
  [Offline certification 6906](https://ci.aurum-studios.com/build/6906) to
  the base. Reused baseline evidence covers only the behavior at that SHA.
  No fresh product build or Discord connection was needed for this plan.

## Planning gate and external evidence

The planning commit contains the [plan](../../../Plans/DKIT-5.md), its
navigation, and this run's state and evidence. The plan-only diff, exact
parent and tip, tracker read-back, link and copyright checks, and
worktree dispositions are captured after commit in the Git-common
handoff at `dkit-receipts/DKIT-5/20261206T142257Z/`. Independent product
review, candidate checks, integration and delivery await their stages.

## Phase 1 · Shared authorization arguments

The macOS arm64 Swift 6.4.2 target build and all 14 catalog tests passed
on the staged Phase 1 product and test sources. The recorded tested tree in
the Git-common `implementation/` receipt precedes this evidence-only
append. The commands were
`swift build --target DiscordRPC --force-resolved-versions --jobs 2` and
`swift test --force-resolved-versions --jobs 2 --filter RPCCatalogTests`.
The host was running other isolated Swift workloads, so this run used two
compiler jobs and an owned build directory.

AC-01 is covered by the legacy bare function reference, exact frame arguments,
valid and invalid scope and identity matrices, and effective alias tests.
AC-02 covers nullable OAuth options, the explicit S256 pair, code-only
responses, consent choices and effective-token restrictions. AC-03 has
catalog evidence for JSON bounds, unknown keys and descriptor/options
diagnostics. The peer logs and frame correlation, rendered documentation,
parity, and public API comparison remain Phase 2 checks.

## Phase 2 · Client execution and adoption

The tested product and documentation candidate is
`34428fa8b4a8c2b364b6e59036fd33c2b232303a` against approved base
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The implementation coordinator
compared the complete staged Swift diff with the recorded test inputs.
The review tip adds only run state and evidence. The exact tip and the
intervening diff verification are in the Git-common handoff.

| ID | Evidence |
| --- | --- |
| AC-01 | Catalog fixtures cover four nonnull wire forms, omitted and null aliases, malformed IDs and scopes, legacy precedence and the unqualified legacy method reference. |
| AC-02 | Catalog fixtures cover nullable OAuth options, both consent prompts, explicit S256, code-only responses, and the effective-scope token rules. |
| AC-03 | Catalog fixtures cover default and explicit JSON bounds, unknown key preservation, reflection and sanitized errors. The scripted client verified sentinel-free request and response logs. |
| AC-04 | The scripted peer observed legacy, canonical and raw alias frames. Reversed replies with the same OAuth argument nonce returned the correct distinct codes using the independent frame nonces. An invalid descriptor failed before request admission. |
| AC-05 | The guide example type-checked as a public consumer. Source, guide, generated DocC and parity references agree. Exact-base API fingerprints preserve the legacy symbol and all other public declarations. |

### Checks

- On arm64 macOS with Apple Swift 6.4.2 and Xcode 27.2, the pinned root
  build passed with two compiler jobs. The focused
  `RPCCatalogTests|RPCClientTests` run passed 29 tests. The full
  `swift test --skip-build --force-resolved-versions --jobs 2` run passed
  2,746 tests across 342 suite executions on the same freshly built graph.
- Parity inventory validation passed, all five generated artifacts matched,
  and the parity check passed. Two generated views changed for
  `manual.10.LocalAuthorization`. The separate source review dated
  December 6 and the partial classification were preserved.
- MacOS product symbol graphs cover 33 root modules. The 0.20.0 candidate
  passed the repository version rule against the sealed 0.19.0 baseline.
  The exact-base comparison confirmed 17 additions in DiscordRPC with
  zero removed or changed declarations or removed relationships. It also
  matched the unchanged legacy factory's precise identifier and signature.
- Strict DocC converted and merged 36 public modules. SwiftPM reported
  the known synthetic test-wrapper symbol errors for the two authoring
  packages. The run checked each isolated error and used the validated
  compiler-generated graphs for all three authoring library modules.
  Render inspection verified Desktop Sessions, its Swift example,
  both factory links and the scope/options reference pages.
- DocC's example checker passed 32 listings. A separate Swift type-check
  passed for the Desktop Sessions example. Markdown verification resolved
  38 links and fragments. Copyright and `git diff --check` passed.
  Knowledge Base rendering at the tested commit verified 30 sources and
  36 planned pages with zero link warnings.
- The Python CI suite completed 705 tests with eight skips and no failures.
  All 38 browser-bridge unit tests passed. Native platforms outside this
  macOS run, hosted candidate certification and live Discord acceptance
  remain separate qualification.

### Handoff

The Git-common `dkit-receipts/DKIT-5/20261206T142257Z/implementation/`
directory holds the commands, exit statuses, API comparison, hashes of
the inspected render nodes, and cleanup measurements. The review handoff
records the exact successor and tracker read-back. Independent review of
that candidate remains pending.

## Rework after the blocked review

The rejected candidate is `09f30e57d8b7594d2121404e3335ba3c287e4c82` against
base `9abd9d2ee0aba8458e93eba67465ac93e869c185`. The rework is its direct
descendant. The independent rejection receipt and SHA remain available in
the same run's Git-common storage. The original receipt checksum was
verified at rework entry and handoff.

| Finding | Repair and affected evidence |
| --- | --- |
| P2 · Noncanonical S256 challenge | The validator rejects a final base64url sextet with nonzero unused bits. Both factories reject the RFC-vector last-character mutation and preserve the original canonical vector. AC-02. |
| P2 · Scripted test can hang or trap | The AUTHORIZE fixture bounds frame observation and replies with a shared deadline. The observer releases its own continuation on cancellation, expiry or peer close. The fixture validates the envelope before replying and the peer rejects missing or mistyped correlation fields as a fixture error. Regression cases cover the three observation endings, a subsequent frame after cancellation or expiry, and four malformed envelopes. AC-03 and AC-04. |
| P3 · Whitespace inside one scope grapheme | Both scope-string aliases and the typed string form reject a nonbreaking space paired with a grapheme prefix. The legacy array regression preserves the previous character-based check. AC-01. |

### Checks on the rework

- The exact rejected Swift guard accepted both malformed inputs in an isolated
  reproduction. The repaired root SwiftPM `DiscordRPC` target built on arm64
  macOS using Apple Swift 6.4.2 and Xcode 27.2. The final
  `swift test --build-system swiftbuild --force-resolved-versions --jobs 2 --test-product DiscordRPCTests`
  run passed 48 tests across five suites, including the new fixture failure
  paths and the exact legacy/canonical frame exchange.
- Fresh DiscordRPC public symbol fingerprints and relationships match the
  pre-rework snapshot. The affected strict DiscordRPC DocC conversion,
  rendered guide and symbol links, public example type-check, and 32-listing
  repository documentation-example check passed. AC-05.
- Parity inventory, generated-artifact comparison, and parity checks passed.
  Copyright verification and Git whitespace checks passed. The full-package
  Swift and 36-module DocC receipts above identify the earlier product
  revision. The rework checks are scoped to the affected RPC product,
  documentation and repository parity inputs.
- The Git-common `rework-09f30e57d8b7/` receipt directory holds the commands,
  tested input tree, outcomes, rendered checksums, and exact review SHA.
  Hosted and live-provider qualification await their own gates.

## Sealed documentation checkpoint

Documentation starts from the independent pass for
`3fe22cb93c6dfa2018cb6aa9a0714af10e4776e8` against the approved base
`9abd9d2ee0aba8458e93eba67465ac93e869c185`.
The [review history](../../../Reviews/DKIT-5.md) records both the original
findings and the accepted rework.

- The Desktop Sessions guide constructs and sends AUTHORIZE, projects the
  correlated response, and identifies the caller's code exchange and
  credential boundaries. The RPCApp README links to it. The Swift contracts
  distinguish argument validation from JSON bounds errors, document the
  legacy array and canonical builder, and identify direct access to
  authorization data as sensitive. The unreleased changelog describes the
  canonical S256 input requirement.
- The complete diff from the accepted candidate contains Markdown and
  Swift documentation comments. The comparison verified identical
  non-comment Swift lines in every affected source file. The existing
  48-test RPC run therefore supplies behavior evidence for this seal.
- A fresh macOS arm64 DiscordRPC target build, symbol extraction, curation,
  and strict DiscordRPC DocC conversion passed. The scoped API comparison
  matched all 741 public symbol fingerprints and their relationships.
  The rendered guide and symbol pages showed the submitted request,
  correlated response, legacy navigation, typed errors and code sensitivity.
  The public Swift snippet type-checked, all 32 DocC example listings
  verified, and RPCApp built and printed redacted construction output.
- Local Markdown links and fragments, copyright, and Git whitespace checks
  passed. Exact checks and the sealed revision's local Knowledge Base render
  are in `documentation-3fe22cb93c6d/` in the Git-common run directory.
  Final independent review and the readiness receipt are held there
  separately so they can identify the exact seal. Hosted certification
  and live Discord qualification remain later gates.
