<!-- copyright:begin
File: Docs/Tasks/DKIT-5/20261206T142257Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-5 planning evidence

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
