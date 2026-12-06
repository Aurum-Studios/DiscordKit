<!-- copyright:begin
File: Docs/Plans/DKIT-12.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-12 · Refresh the upstream review ledger and compatibility fixtures

## Identity and approval

| Record | Value |
| --- | --- |
| Issue | [DKIT-12](https://issues.aurum-studios.com/issue/DKIT-12), observed revision `2026-12-05 19:51:38` |
| Run | [20261206T070232Z](../Tasks/DKIT-12/20261206T070232Z/STATE.md) |
| Repository and base | [DiscordKit](https://github.com/Aurum-Studios/DiscordKit), default `origin/main` at `46320de66feebdedd0a65900f29ff8360ae8bae9` |
| Workspace | `DKIT12`, branch and relative worktree path `plan/DKIT12` |
| Approval | Pending explicit approval of the exact plan commit in the handoff |

## Baseline and scope

The [weekly release ledger](../Release/maintenance.json) has 29 maintained source
rows and one dated transition. Its November 21 review expired November 28. The
default [maintenance check](../ReleaseTooling.md#upstream-review-and-dated-transitions)
fails at this base on December 6 UTC. The same ledger passes on its inclusive
November 28 deadline. DKIT-2 is included in the base and already supplied the
Message actor and a [separate re-verification of 57 inherited parity sources](../Parity/changes/2026-12-06-reviewed-source-refresh.md).
That receipt preserves the original discovery pins and does not advance the weekly
release ledger. Use its exact per-file evidence where applicable and fill in the
maintained rows and changed paths it did not cover. The overlap is 18 of
the 29 maintained files by exact path. The 11 outside that receipt include
the written changelog, native Social SDK guides, privileged-intent guides
and the written API reference.

| Contract | Actual callers and existing behavior |
| --- | --- |
| Thread-starter reference | [Message](../../Sources/DiscordModels/Message.swift) is used by the [REST message descriptors](../../Sources/DiscordHTTP/Resources/MessageEndpoints.swift) and Gateway create. [Gateway update](../../Sources/DiscordModels/GatewayPayloads.swift) separately decodes a sparse reference. Both already distinguish absent, null and value. The Message property comment and REST guide still describe only replies and deletion. |
| Channel-category move | [GuildEndpoints.modifyChannelPositions](../../Sources/DiscordHTTP/Resources/GuildEndpoints.swift) serializes parent and position independently. [AuditLogEndpoints.get](../../Sources/DiscordHTTP/Resources/AuditLogEndpoints.swift) and Gateway audit-log create decode the supplied AuditLogEntry. [AuditLogEvent](../../Sources/DiscordModels/AuditLogValues.swift) already recognizes 11 and 16. Request construction does not predict service events. |
| OAuth token scope | [OAuthClient](../../Sources/DiscordOAuth/OAuthClient.swift) uses the same bounded response projection for code exchange and refresh. [oauthParseScopes](../../Sources/DiscordOAuth/AuthorizationFlow.swift) maps an empty string to an empty set and preserves valid server-provided scope tokens. Stored tokens copy that set. The enriched fixture currently presents `bot` alongside `webhook.incoming`. |

## Acceptance criteria

| ID | Observable outcome |
| --- | --- |
| AC-01 | A checked-in source snapshot links the exact written and dual OpenAPI revisions, hashes reviewed bytes, and classifies all 29 changed written-repository paths and the two spec files. The dated parity history preserves the distinction among announcement, effective, Git publication, capture, review and local support dates. Missing upstream dates stay `unknown`. |
| AC-02 | Affected discovery and reviewed parity entries point to accurate, immutable evidence. The OpenAPI rename and its two PATCH references are recorded without production generation or public API changes. Historical IDs and prior receipts remain valid. Current classifications reflect code in the candidate and explicitly carry forward the separate DKIT gaps. |
| AC-03 | Type 21 fixtures demonstrate omitted (`.absent`), present-null (`.null`) and present-object (`.value`) references and preserve the original JSON shape. Notes cover reference availability to the requester, with the existing reply/context-menu and sparse Gateway semantics preserved. |
| AC-04 | A supplied parent-category move entry decodes as `CHANNEL_UPDATE` (11). Supplied audit entries for a combined parent and position change also decode `CHANNEL_POSITION_UPDATE` (16). Documentation describes the upstream trigger as an actual position change and preserves the existing count and merged-entry caveats. |
| AC-05 | A guild-bearing advanced bot authorization-code exchange fixture with `scope: ""` decodes to an empty set. Scripted exchange and refresh expose the exact granted access-token scopes, excluding the bot installation scope in the documented responses. Existing open scope-token parsing, callbackless installs and redaction remain compatible. |
| AC-06 | The 29 maintained rows bind to reviewed evidence and its on-disk digest before the review date and due date advance. The current UTC ledger, current inventory, parity and generation, affected offline Swift fixtures and documentation checks pass with exact-candidate receipts. Hosted product and live Discord qualification retain separate evidence and status. |

## Ordered implementation phases

### 1. Complete the pinned source review and reconcile scope

Prerequisite is approval of this exact plan and a verified implementation checkout
at the approved SHA. Use the [November 21 snapshot](../Release/sources/2026-11-21-upstream-review.json)
as the maintainer baseline. Resolve the exact written comparison
`9b737ec51ee8d5076af0565d209a9adf8f590a27` → `bb6484953b729f0ce67e80caa5509e9ec25796ae`
and spec comparison `3a21a01249a763cd47f1dfec3da91c5ba71bb974` →
`654230017d4f5ee3e6a59a769ffc40cf61001e3f`. The first has 14 commits over
29 paths. The second changes `specs/openapi.json` and `specs/openapi_preview.json`.
Compare parsed spec values after normalizing the renamed
`ApplicationFormPartial` → `ApplicationUpdateFormPartial` component and its
two application PATCH references in each file. Record exact old and new blob
paths, sizes and SHA-256 values as applicable. Keep native SDK and tooling text
changes in the review with their actual scope.

Reconcile the official changelog capture from December 6 UTC (December 5 Central),
reported SHA-256 `eb6082c39fca464b8b8b5321af6517bfe0696381f0069ae356a9926eeaabd15c`,
with the immutable written changelog revision. Verify the original artifact if
available. For a new TLS-verified capture, record its own capture date and hash
and classify any drift separately. Use the pinned changelog for the historical
announcement record. Use Git metadata for documentation publication dates.
Keep the executable collector's original discovery comparison policy. A fresh
collection against moving HEAD is supplemental evidence.

Own the new `Docs/Release/sources/<review-date>-upstream-review.json`, the focused
`Docs/Parity/changes/<review-date>-upstream-review.md` review note and the run's
evidence. Build a path-by-path disposition, including the three clarifications,
the AVIF/WebP guidance and separate gaps. Check DKIT-2 through DKIT-11 against the
implementation base and record code evidence for claims of support. Source
comparison and gap reconciliation can run in parallel. Exit when each path/file
and maintained row has a verified source, scope and disposition. Leave the
weekly ledger at its prior review until phase 3. Covers AC-01 and prepares AC-02.

[Written comparison](https://github.com/discord/discord-api-docs/compare/9b737ec51ee8d5076af0565d209a9adf8f590a27...bb6484953b729f0ce67e80caa5509e9ec25796ae) ·
[OpenAPI comparison](https://github.com/discord/discord-api-spec/compare/3a21a01249a763cd47f1dfec3da91c5ba71bb974...654230017d4f5ee3e6a59a769ffc40cf61001e3f)

On the planning base, the Message actor is already implemented despite the
issue's Backlog state. DKIT-3's inline audio work exists on a separate lineage
and has no source inclusion on this base. Recheck inclusion at implementation
entry. The remaining gaps stay with their own issues.

| Issue | Scope used in the ledger |
| --- | --- |
| [DKIT-2](https://issues.aurum-studios.com/issue/DKIT-2) | Message actor already typed on the base. Preserve its November 30 announcement record. |
| [DKIT-3](https://issues.aurum-studios.com/issue/DKIT-3) | Typed inline audio embed handling remains open on the planning base. |
| [DKIT-4](https://issues.aurum-studios.com/issue/DKIT-4) | Shared 4,000-character Text Display limit. |
| [DKIT-5](https://issues.aurum-studios.com/issue/DKIT-5) | Desktop RPC AUTHORIZE parameters. |
| [DKIT-6](https://issues.aurum-studios.com/issue/DKIT-6) | OAuth token authentication and discovery. |
| [DKIT-7](https://issues.aurum-studios.com/issue/DKIT-7) | Application Identity required `user_id` and the legacy compatibility decision. |
| [DKIT-8](https://issues.aurum-studios.com/issue/DKIT-8) and [DKIT-9](https://issues.aurum-studios.com/issue/DKIT-9) | Voice Hello `v` and Media Sink Wants, carried forward from November 21. |
| [DKIT-10](https://issues.aurum-studios.com/issue/DKIT-10) | DAVE proposal handling from the separate libdave 1.3 comparison. |
| [DKIT-11](https://issues.aurum-studios.com/issue/DKIT-11) | Social relationship effects of deauthorization. |

### 2. Update contract notes, fixtures and parity

Use the reconciled source map from phase 1. The three fixture slices can be
developed independently with separate path ownership. One coordinator reconciles
the shared inventories, evidence anchors and generated artifacts.

- **AC-03.** Extend `MessageTests.messageValuesAndReferenceStates` with explicit
  type 21 fixtures for all three states and raw-field preservation. Keep
  `GatewayDispatchTests.presenceAndSparseUpdates` in focused validation. Update
  `Message.referencedMessage` documentation, the sparse Gateway property's
  documentation where applicable, and [REST Catalog](../RESTCatalog.md).
  Preserve the distinction between the fetched referenced message and forwarded
  message snapshots. [Official message clarification](https://github.com/discord/discord-api-docs/commit/91c13b2a0dcf8d2d53293551d4a3b5af99cfee29)
- **AC-04.** Extend `AuditLogValueTests` beside `positionUpdateCounts` with synthetic
  recorded audit entries. Assert action codes and supplied change data without
  assuming event order or silently synthesizing either entry. Use
  `GuildEndpointTests.positionArrayRules` to verify parent-only and combined request
  fields independently. Update the audit action and guild position method comments,
  [Guilds](../Guilds.md) and [Moderation](../Moderation.md).
  [Official audit clarification](https://github.com/discord/discord-api-docs/commit/e263d3821525d6dbf78091577238db53ba6c141d)
- **AC-05.** Extend `OAuthClientTests.tokenResponseVariants` and
  `facadeExecutesBoundedGrantSequence` with synthetic responses and the existing
  scripted HTTP peer. Keep client-credentials and open-token coverage. Correct
  the enriched webhook fixture and assert exact scope sets. Update
  `OAuthTokenResponse.scopes` and [OAuth](../OAuth.md), distinguishing advanced
  bot exchange and refresh from callbackless installation.
  [Official OAuth clarification](https://github.com/discord/discord-api-docs/commit/b0f2bab73c0be99cf9d6840a8e449ba4213cc787)

For AC-02, use the repository's supplemental source/membership model in
`Docs/Parity/sources-2026-10-15.json` and `inventory-v1.json`. Keep historical
pins and referenced IDs intact. Add immutable current provenance and affected
definitions only, including the renamed component and changed PATCH references
on both spec surfaces. In `reviewed-v1.json`, reconcile the Message field within
`manual.5a.model.Message`, `manual.5c.GuildEndpoints.modifyChannelPositions`,
`manual.api20261105.GuildChannelPosition.currentContract`,
`manual.api20261105.AuditLogEvent.positionUpdates` and `manual.9.TokenGrants`.
Keep partial aggregates partial and link concrete fixture anchors. Preserve
DKIT-2's verified actor coverage. Assess other reviewed rows against the actual
candidate. Add a reviewed source pin only when an actual reviewed definition
uses it. Each discovery entry must belong to exactly one source membership,
and any reviewed entry moved to a current pin must use IDs from that source.
Append to `history.json`, link the review from [Parity](../Parity/README.md)
and update coverage notes for the affected surfaces. Use the existing generator
for outputs derived from the changed inputs. Run `generate --write`, then
inspect every generated diff and run `generate --check`.

Exit when focused tests and current-date inventory, generation and parity
checks pass, the documentation agrees with the fixtures, and the Swift
changes consist of comments and test code. Review the exact source/fixture
diff for decoder, request and access-token compatibility.

### 3. Bind the ledger and validate the candidate

After AC-01 through AC-05 are evidenced, update `Docs/Release/maintenance.json`.
Carry forward all 29 maintained rows with current official source identities and
the exact SHA-256 of the committed snapshot. Retain the effective
`channel-obfuscation-http` transition and fixture digest. Advance `reviewedOn`
to the evidenced UTC review date and set a deadline no later than seven days
after it. A delayed implementation needs a fresh semantic review if the
evidenced review would already be overdue. Update the release review navigation
and run evidence. Complete the following validation in the implementation workspace.

```sh
TZ=UTC python3 Tools/DiscordKitTools/scripts/release_check.py maintenance --repository . --record Docs/Release/maintenance.json
python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_*.py'
python3 -m unittest discover -s Tools/ci -p test_ci_helpers.py -k upstream -v
swift test --package-path Tools/DiscordKitTools --force-resolved-versions
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools inventory validate --repository .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools generate --check --repository .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools parity check --repository .
swift test --force-resolved-versions --filter '^(MessageTests|GatewayDispatchTests|AuditLogValueTests|GuildEndpointTests|OAuthClientTests)[./]'
swift build --force-resolved-versions
swift test --force-resolved-versions
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools documentation audit --repository .
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only
python3 Scripts/youtrack_knowledge_base.py verify --root .
python3 Scripts/sync_copyright.py
git diff --check
```

Reproduce acceptance on the inclusive ledger deadline and expected rejection
one day later using `--as-of`; use the default clock for the release gate.
Inspect the ledger's required history prefix, source row coverage and snapshot
digest, then exercise the existing validation and generator against the candidate.
Use today's UTC date for inventory, generation and parity. December 5 UTC
predates the base's December 6 parity review. Check guide links and fragments and inspect the rendered Message, Guild, Audit
Log and OAuth DocC declarations. Check that generated public declarations and
the compatible public symbols have no API changes. Record toolchain, tested SHA,
any inherited failures, and native or external checks still outstanding in
[EVIDENCE](../Tasks/DKIT-12/20261206T070232Z/EVIDENCE.md). Exit AC-06 with an
exact candidate ready for independent review. Required hosted qualification,
integration and release retain their existing authorization and acceptance gates.

## Compatibility, resources and handoff

Reuse the established SwiftPM packages, standard-library review tooling, typed
models, fixtures and DocC paths. This is a source-only correction of evidence,
test coverage and documentation. It requires no consumer migration or data
conversion. An authorized rollback can revert the scoped commits together;
the weekly review would then return to the prior ledger and its actual expiry.

The planning filesystem showed 337 GiB free. Planning used lightweight Python
and read-only source checks. Before compiling or collecting, measure relevant
shared caches and account for the [20 GiB aggregate budget and 10 GiB free-space
reserve](../Dependencies.md#cache-budgets-and-cleanup). Use one coordinator,
serialize heavy steps if ownership or peak usage is uncertain, and keep mutable
SwiftPM and DocC output in the implementation workspace. Reuse compatible locked
caches; release owned temporary upstream inputs after evidence is captured.

Approve the exact plan SHA from the handoff before opening `impl/DKIT12`.
The implementing coordinator reconciles tracker state and the current base, then
opens that phase from the approved plan commit and records the approval and
actual toolchain before work starts.
