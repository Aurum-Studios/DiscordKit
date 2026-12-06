<!-- copyright:begin
File: Docs/Tasks/DKIT-2/20261206T020349Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-2 evidence

## Planning evidence

- The written Discord changelog and resource reference establish the bot-join
  use case, the optional nonnullable User shape and possible future uses.
  Gateway create and update refer to the Message resource.
  [Changelog](https://docs.discord.com/developers/change-log#message-actor-field-for-bot-join-messages) ·
  [Message structure](https://docs.discord.com/developers/resources/message#message-object-message-structure) ·
  [Gateway update](https://docs.discord.com/developers/events/gateway-events#message-update) ·
  [Pinned reference diff](https://github.com/discord/discord-api-docs/commit/0a2391b708a3fc52440c0410ef9b884aa1d9baf8)
- Read-only source and test inspection at
  `a63def878341ac6df6a5daba33d483857649dabb` confirmed the shared REST/create
  projection, independent sparse update, existing User model and fixture
  harnesses. `git ls-remote --heads origin refs/heads/main` returned the base.
- The planning host reported arm64 Apple Swift 6.4.2. The product build, test
  and DocC commands are scheduled for implementation. Planning checks cover
  the task records, their links, Git scope and copyright notices.

## Implementation commits

- Base `a63def878341ac6df6a5daba33d483857649dabb`.
- Approved plan `5967133077440404b8d96a49b9312557ffc1a773`.
- Phase 1 `ecd815e7e20fbe2405bddf993240bc7ec9852d88` adds both projections and their offline fixtures.
- Phase 2 `e4c1d06abedf62142b5fe7c994eebdd796e60f75` updates the API reference, guides and parity records.
- Review follow-up `c08b62d03b3218b487fc6dac30e82c76d05a81f6` adds direct assertions that formatted errors conceal the fixture marker. This is the tested source for the handoff. The subsequent checkpoint records evidence.

## Acceptance evidence

| Criterion | Result |
| --- | --- |
| AC-1 | The same bytes passed through the scripted REST GET and public Gateway Message Create decoder. Both resolved the same typed installer, kept the distinct bot author and bot flag, and preserved the original object and exact unknown numbers. The actor-omitted variant passed on both paths. |
| AC-2 | The public Message Update dispatcher projected the typed actor from the payload containing only message ID, channel ID and actor. Author and type remained absent. The raw actor and update retained exact values. |
| AC-3 | Earlier complete and sparse payloads remained valid with an absent actor. An unknown message type projected a valid actor. Both model paths returned the existing invalid-response error for null, nonobject or incomplete user inputs. Normal and debug formatting concealed the private fixture marker. |
| AC-4 | Both public symbol pages and parent curation entries expose `Field<User>`. The REST and Gateway guides, dated parity notes and changelog describe the contract. The Message source pin matches the upstream revision and hash, and all 290 earlier source records were preserved. The new reviewed contract resolves its source, symbols and four test references. |

## Validation

Local validation ran on macOS 27.2.1 arm64 with Apple Swift 6.4.2 and
Xcode 27.2 (27B52). Swift commands used the resolved versions. Root build
and tests used at most five build jobs, with serial test execution. The
parity tools used three jobs.

- `swift build --disable-sandbox --force-resolved-versions --jobs 5` passed at
  the phase 2 commit. The full `swift test --disable-sandbox --no-parallel
  --force-resolved-versions --jobs 5` ran 2,730 tests and reported one issue.
  `HTTPAdapterTests.requestValidation("hostNUL")` returned
  `.connectionFailed` where the fixture expected `.invalidRequest`.
  The exact base reproduced that same failure with the same flags and
  `--filter 'HTTPAdapterTests.requestValidation'`.
- The focused `swift test` with those flags and
  `--filter 'MessageTests|GatewayDispatchTests|MessageEndpointTests'` passed
  35 tests across three suites after the review follow-up.
- The base and tested source used the same macOS target, SDK, extraction flags
  and existing API comparison tool. The only public additions were the two actor properties.
  The result found zero removed or changed declarations and indicates a minor
  release increment when the package is released.
- The strict DocC command was
  `python3 Tools/ci/build_documentation_site.py --archive-only --jobs 5`.
  SwiftPM emitted the library graphs but returned an error loading its
  synthesized test module. Validated the complete set of library graphs
  and reran with `--skip-symbol-graphs`. All 36 public modules converted
  and merged under strict diagnostics. Both rendered actor pages show
  `Field<User>` and resolve from their parent topic lists.
  DiscordModels curation reported zero changes, all 32 DocC examples passed,
  added local links resolved, and the curated Knowledge Base render covered
  30 sources and 36 pages with zero link warnings.
- The default `DiscordKitTools inventory validate`, `generate --check`,
  and `parity check` commands stopped at the pre-existing Gateway source pin
  under the 30-day freshness policy. The exact base also failed current-date
  parity at its older top-level review date, and passed its historical
  `--as-of 2026-11-05` comparison.
- A separate structural diagnostic used the stock generator and validators at
  the checked candidate. It temporarily used a 60-day budget in memory for
  inherited source dates. It verified the new pin, source membership,
  contract cross-references, 952 reviewed definitions, and all five
  byte-identical generated artifacts. It rendered from the committed records,
  with their original dates and 30-day policy. The current-date freshness
  gates remained open at this checkpoint.
- CI helpers ran 701 Python tests with eight skips. The browser bridge's 38
  Node tests passed. Copyright synchronization and Git whitespace checks passed.

## Independent review and handoff

An independent source review of the phase 2 commit verified the actor behavior
and source provenance. The direct formatted-error assertions address its
test feedback. Retain the exact handoff review receipt with the validation
logs under the Git common directory at
`dkit-receipts/DKIT-2/20261206T020349Z/implementation/`. Current-date parity
and offline macOS suite notices remain visible in that receipt. Hosted
certification, live Discord qualification and delivery are outside this handoff.

## Authorized baseline repairs

Carson authorized two local baseline repairs after the independent review of
`ef762f28785d34eb89f3fa4312aca2e02b689d00`. The
[approved actor plan](PLAN.md) and its base
`a63def878341ac6df6a5daba33d483857649dabb` remain the lineage for the run.

- `790c6c6aa2181b034dd07b6c9cd9e9eed8e11e59` fixes NIO HTTP and WebSocket
  hostname validation. Foundation can preserve a percent-encoded control byte
  in its host projection. The shared request validator also checks the bytes
  after one percent-decoding pass and rejects malformed hosts before reserving
  a connection or resolving DNS. Valid host formatting, TLS and request-target
  construction continue to use their existing representation. The original
  HTTP `hostNUL` fixture and direct HTTP and WebSocket validator cases pass.
- `91a2269362e0f9e5db3e7cec5cce8b1e8822a7f5` records re-verification of all 57
  inherited source pins. The original hashes, revisions, discovery membership
  and 30-day policy stay intact. The collector now keeps its exact original
  comparison refs independently of the per-source verification date. The
  [source review](../../../Parity/changes/2026-12-06-reviewed-source-refresh.md)
  and [per-source ledger](../../../Parity/reviewed-source-refresh-2026-12-06.json)
  bind each renewed date to the historical and current official inputs.

## Repair validation

The repaired source was tested at `91a2269362e0f9e5db3e7cec5cce8b1e8822a7f5`
on macOS 27.2.1 arm64 with Apple Swift 6.4.2 and Xcode 27.2 (27B52).
The review handoff after that source commit contains evidence Markdown.

| Check | Result |
| --- | --- |
| Focused Swift validation | 71 tests passed across six suites, including the original hostNUL case, both direct validator cases, and the actor REST and Gateway fixtures. |
| Full Swift package | The pinned build and full package run passed, reporting 2,731 tests across 342 suites. The opt-in native MLS++ interoperability test was skipped because `DISCORDKIT_DAVE_INTEROP_EXECUTABLE` was unset. |
| Current inventory and parity | The stock inventory validator, generator write and check, and parity check passed at the standard UTC date. 952 reviewed definitions and five byte-identical generated artifacts. Three generated reports/fixtures carry the new review date. |
| Public API | Fresh symbol extraction against the exact base found only the two additive actor properties, with zero changed or removed declarations. |
| Native reference | Strict conversion and merge passed for all 36 public modules. Both actor references and the NIO hostname guide rendered. The first SwiftBuild graph set differed from committed Logging navigation; a native rebuild of that module's graph restored the expected curation. The archive used the validated library graphs. |
| Documentation and workspace | DiscordModels curation, all 32 DocC examples, the curated Knowledge Base renderer, copyright, local links and git diff checks passed. |
| Helper checks | Python ran 701 tests with eight skips. The Node bridge passed all 38 tests. The updated collector also selected the same two original revisions against the actual refreshed catalog. |

The pinned Swift checks used `--disable-sandbox --force-resolved-versions
--jobs 4`. The focused and full test runs also used `--no-parallel`. The
focused filter included `HTTPAdapterTests`, `WebSocketAdapterTests`,
`MessageTests`, `GatewayDispatchTests` and `MessageEndpointTests`.
The parity commands used the current-date checks with `--force-resolved-versions
--jobs 3` from `Tools/DiscordKitTools`. They used the unmodified 30-day policy.

This receipt covers local execution and read-only public provenance. Hosted
platform, live Discord and delivery qualification remain separate. The
independent exact-candidate review and full command logs are retained in the
Git common directory at `dkit-receipts/DKIT-2/20261206T020349Z/baseline-repair/`.

## Documentation checkpoint

The independent review accepted `129cbdba7037299771c7504af38efcf1d7eb00fc`
against base `a63def878341ac6df6a5daba33d483857649dabb`. Its evidence finding
was the omitted MLS++ skip, which is recorded above. The actor contract is
documented in the [REST catalog](../../../RESTCatalog.md), the
[Gateway guide](../../../Gateway.md), the
[parity note](../../../Parity/changes/2026-12-05-message-actor.md), and the
[unreleased changelog](../../../Changelog-Draft.md).

The checkpoint changes only verification prose and task records. The Swift
build, fixture, and strict DocC receipts still apply because their source,
catalogs, examples, tooling, and configuration match the tested commit.
The final documentation checks and independent receipt are stored outside the
candidate history. See [the task state](STATE.md#ownership-and-resources).
