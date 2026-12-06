<!-- copyright:begin
File: Docs/Tasks/DKIT-2/20261206T020349Z/PLAN.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Expose the Discord message actor

## Identity and approval

- Task DKIT-2, run `20261206T020349Z`, branch `codex/DKIT-2-message-actor`.
- Base `a63def878341ac6df6a5daba33d483857649dabb`, verified against GitHub `main`.
- User review of the committed plan is the implementation gate. The
  [state](STATE.md) and [evidence](EVIDENCE.md) records track the handoff.
  [YouTrack DKIT-2](https://issues.aurum-studios.com/issue/DKIT-2)

## Current behavior and proposed API

Discord documents `actor` as an optional user object. In the announced
`USER_JOIN` case (wire type 7), the actor added the bot and the bot is the
message author. Discord may use the field in additional contexts.
[Discord changelog](https://docs.discord.com/developers/change-log#message-actor-field-for-bot-join-messages) ·
[Message structure](https://docs.discord.com/developers/resources/message#message-object-message-structure) ·
[Pinned documentation diff](https://github.com/discord/discord-api-docs/commit/0a2391b708a3fc52440c0410ef9b884aa1d9baf8)

Today the typed REST message endpoint and `GatewayMessageCreate.message`
project the same `Message` type. `GatewayMessageUpdate` projects sparse
dispatches separately. All three already retain the `actor` key in
`rawFields` when it appears. Add a public `actor: Field<User>` to the two
model projections. Keep the existing `author` types and use the bounded
`PayloadObject.messageField` path already used by optional typed objects.
The actor decoder takes its input from the field alone. The shared `User`
model already specifies the user identity fields and retains nested raw JSON.
[REST message endpoint](../../../../Sources/DiscordHTTP/Resources/MessageEndpoints.swift) ·
[Message](../../../../Sources/DiscordModels/Message.swift) ·
[Gateway payloads](../../../../Sources/DiscordModels/GatewayPayloads.swift) ·
[Gateway dispatch](../../../../Sources/DiscordModels/GatewayDispatch.swift) ·
[Payload helper](../../../../Sources/DiscordModels/MessageValues.swift) ·
[User](../../../../Sources/DiscordModels/User.swift)

## Acceptance criteria

| ID | Observable outcome | Required evidence |
| --- | --- | --- |
| AC-1 | A typed REST GET and a typed Gateway `MESSAGE_CREATE` expose the same `Field<User>.value` from identical bot-join message bytes. The actor's ID differs from the unchanged bot author's ID. Each projection retains the actor object, unknown siblings and exact raw data. | One scripted GET through `RESTClient.execute(MessageEndpoints.get(...))` and public `GatewayDispatch(name:data:)` for the same bytes. Assert both identities, the bot flag and the retained JSON, including an unknown key inside the actor. |
| AC-2 | A sparse `MESSAGE_UPDATE` containing only `id`, `channel_id` and `actor` returns the typed actor. Omitted author and type are still `.absent`, and the update retains the original object. | Public `GatewayDispatch` fixture checks the sparse payload, typed actor, omitted fields and raw JSON. |
| AC-3 | Earlier complete messages and sparse updates decode with `.absent` for omitted actor. A valid actor projects on an unknown message type. Explicit null, nonobject and malformed user objects follow the existing sanitized invalid-response policy for a known optional nonnullable field. | Complete REST/create and sparse update omission checks, an unknown-type fixture, and model-level negative cases for both projections. Use a fixture marker to confirm errors redact payload values. |
| AC-4 | Generated API reference and the REST, Gateway and parity guidance describe the field, its absence semantics and its relationship to author. Parity entries point to the written Discord contract and offline fixtures. | Symbol and curation checks, strict DocC conversion and rendered reference inspection, and the repository inventory, generation and parity checks. |

## Implementation phases

### 1. Add the model fields and offline regressions

Start from the reviewed plan and the verified base. In
`Message.swift` and `GatewayPayloads.swift`, project `actor` alongside
`author` with `object.messageField("actor", User.self)`. Reuse the same
bounded value tree and error path as other optional object fields. Document the
field at both declarations, including `.absent` for omission, its relation
to author and its availability regardless of message type.

Extend the existing fixture suites in
[MessageTests](../../../../Tests/DiscordModelsTests/MessageTests.swift),
[GatewayDispatchTests](../../../../Tests/DiscordModelsTests/GatewayDispatchTests.swift)
and [MessageEndpointTests](../../../../Tests/DiscordHTTPTests/MessageEndpointTests.swift).
Use the existing scripted HTTP transport and manual clock. Keep the paired
GET/create fixture in the HTTP test target, which already imports DiscordModels.
Use synthetic IDs and a complete `User` object with the required `id`,
`username`, `discriminator`, `global_name` and `avatar` keys. Include an
unmodeled field with an exact numeric lexeme to check raw retention. Document
new tests and any fixture helpers. The phase exits when AC-1 through AC-3 pass
through the targeted suites and the source diff is confined to the two
projections and their fixture coverage.

### 2. Update reference, parity and candidate evidence

After phase one passes, regenerate the affected DiscordModels reference pages
from public symbol graphs and verify that both actor properties are discoverable
from [Message](../../../../Sources/DiscordModels/DiscordModels.docc/Reference/Message.md)
and [GatewayMessageUpdate](../../../../Sources/DiscordModels/DiscordModels.docc/Reference/GatewayMessageUpdate.md). Update the
[REST payload guide](../../../RESTCatalog.md#payloads-and-uploads), the
[typed Gateway dispatch guide](../../../Gateway.md#typed-dispatch-and-command-contracts)
and the [changelog draft](../../../Changelog-Draft.md). Describe the documented
bot-join case and sparse decode behavior without inferring which updates the live
service emits. Existing examples and guides can refer to the two properties
without a new runnable example.

Follow the [parity inventory process](../../../Parity/README.md#validation-and-updates).
Use the pinned Message documentation revision to add the source hash,
parent-linked field membership and a reviewed actor field contract in the
existing supplemental inventory format. Preserve the original Message and Gateway
source pins. Add pointers to the contract, symbol and fixtures from the reviewed
Message and Gateway create/update entries under their existing source provenance.
The Gateway dispatches use the Message resource contract for this field. Keep
the existing event coverage classifications and append dated history recording
Discord's announcement and the local verification separately. Regenerate the
checked parity outputs through the existing tools.

The phase exits when AC-4 passes and the final candidate has fresh build,
test and documentation receipts. Record the exact tested commit, base, tools,
scope and outcomes in `EVIDENCE.md`. Prepare it for independent source review.

## Validation

Run from the issue checkout with the repository's pinned dependencies and a
compatible Swift 6.4 toolchain. Capture the exact Swift and DocC versions and
candidate revision. Run compiler-heavy checks serially with bounded jobs.

```sh
swift test --force-resolved-versions --jobs 5 --filter 'MessageTests|GatewayDispatchTests|MessageEndpointTests'
swift build --force-resolved-versions --jobs 5
swift test --force-resolved-versions --jobs 5
swift run --jobs 5 --package-path Tools/DiscordKitTools DiscordKitTools inventory validate --repository .
swift run --jobs 5 --package-path Tools/DiscordKitTools DiscordKitTools generate --check --repository .
swift run --jobs 5 --package-path Tools/DiscordKitTools DiscordKitTools parity check --repository .
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only --jobs 5
python3 Tools/ci/curate_docc.py --module DiscordModels --check
python3 Scripts/youtrack_knowledge_base.py verify --root .
python3 Scripts/sync_copyright.py
git diff --check
```

Reduce the five-job ceiling if the resource preflight requires it. Run the
DocC curation `--write` step during authoring against refreshed public graphs. Compare DiscordModels public declarations at the base and candidate for
the two additive properties and preserved existing signatures. Inspect the
rendered reference entries and local guide links. If a product check fails,
reproduce it on the exact base before classifying it as pre-existing. A prior
developer run recorded a macOS HTTP host-validation baseline failure on an
earlier source revision. [Prior validation evidence](../../DKIT-1/20261205T172741Z/EVIDENCE.md#documentation-checkpoint)

## Compatibility and qualification

This is an additive API change for documented payloads. A payload with a
malformed `actor` previously retained it as an unknown field and will now fail
the standard known-field validation. Caller adoption is optional and package
release versioning follows the repository's additive-API policy. The change
needs no data migration, deployment or runtime configuration. It uses SwiftPM,
Swift Testing and existing package pins. Runtime evidence for DKIT-2 consists of
the published protocol and local offline fixtures. Hosted qualification and
live Discord observations remain outside this plan.
[Release policy](../../../Release/README.md#required-checks) ·
[Swift guidance](../../../Languages/swift.md#preferred-tools-and-dependencies)

## Build resources

Planning used source and tracker reads and allocated no compiler or DocC
scratch. Implementation owns its checkout-local mutable SwiftPM and DocC output.
Before building, measure shared caches, active demand and free space, budget
compile and archive peaks together, and record the reserve and allocations.
Reuse compatible dependency caches with supported locking. Serialize competing
compiler and DocC work, keep compact receipts and release owned scratch after
verification. [Cache budgets and cleanup](../../../Dependencies.md#cache-budgets-and-cleanup)
