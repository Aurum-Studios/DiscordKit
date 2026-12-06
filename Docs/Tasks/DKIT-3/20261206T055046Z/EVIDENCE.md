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

## Acceptance coverage

The remaining documentation and regression checks run in phase 3. The
[validation plan](../../../Plans/DKIT-3.md#validation) gives the commands and
evidence expected at that handoff.
