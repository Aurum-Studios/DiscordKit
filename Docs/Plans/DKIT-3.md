<!-- copyright:begin
File: Docs/Plans/DKIT-3.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-3 · Decode Discord audio link previews as typed message embeds

## Identity and approval

| Item | Value |
| --- | --- |
| Issue | [DKIT-3](https://issues.aurum-studios.com/issue/DKIT-3) |
| Run and workspace key | `20261206T055046Z` · `DKIT3` |
| Repository and base | DiscordKit `main` at `34ec5a62c236b25cc9eefed0fc4218f5928181bb`, verified against the remote |
| Planning ref and relative checkout | `plan/DKIT3` |
| Approval | Pending review of the committed plan |
| Run records | [State](../Tasks/DKIT-3/20261206T055046Z/STATE.md) · [Evidence](../Tasks/DKIT-3/20261206T055046Z/EVIDENCE.md) |

## Problem and intended behavior

Discord generates an audio embed when it expands a direct audio file link. The
embed has an `audio` discriminator and may include an `audio` object whose four
string members can each be omitted. The existing `MessageEmbed` response value
retains the raw object, yet callers can neither recognize the type through
`knownValue` nor read the metadata through named fields. [Discord changelog](https://docs.discord.com/developers/change-log#audio-link-previews) · [Message resource](https://docs.discord.com/developers/resources/message#embed-object-embed-audio-structure) · [Pinned documentation change](https://github.com/discord/discord-api-docs/commit/288cc894e2488b0af25242bfd92fe6fa9c2e855d) · [Current response model](../../Sources/DiscordModels/MessageValues.swift)

Add the projection to the shared response model used by REST message responses
and Gateway message creation and updates. It reads metadata already in the
payload as strings. Discord generates the preview and provides playback in its
clients. The existing rich-embed request allowlist remains the authoring
contract. [Request model](../../Sources/DiscordModels/MessageRequest.swift)

## Acceptance criteria

| ID | Observable outcome | Verification |
| --- | --- | --- |
| DKIT-3-AC1 | `MessageEmbed.type` recognizes `audio` as `.audio`. `MessageEmbed.audio` exposes `url`, `proxyURL`, `contentType` and `mediaDescription` with the original string values and independent presence. An omitted object is `.absent`. An empty object is present with four absent fields. | Model fixture matrix with complete, partial, empty and omitted objects. Exercise the existing invalid-response error for nulls and incompatible known field types. |
| DKIT-3-AC2 | The REST message endpoint, Gateway `MESSAGE_CREATE` and Gateway `MESSAGE_UPDATE` decode complete, partial and omitted audio metadata. A sparse Gateway update keeps an omitted `embeds` list distinct from a present empty list. Reading the metadata performs no media I/O. | Typed REST request against a scripted peer plus Gateway dispatch fixtures. Assert the expected REST request inventory and exact URL strings, and verify the Gateway update presence states. |
| DKIT-3-AC3 | Unknown embed discriminators, unknown sibling fields and unknown nested audio members survive in the raw JSON tree. Existing image, video and other embed projections continue to decode. Decoder bounds and diagnostic redaction continue to apply. | Compare raw subtrees and reserialized JSON values, exercise the existing lossless field and bounded-decoder matrix, and keep existing projection tests passing. |
| DKIT-3-AC4 | Existing rich embeds still validate and encode for message creation. A request containing an `audio` discriminator or an `audio` object is rejected by the existing rich-embed validation. | Request-validation fixtures exercise each prohibited key independently and assert a supported rich-embed body still encodes. |
| DKIT-3-AC5 | Response documentation shows how to read server-generated metadata and describes omission, malformed known fields and URL handling. The parity record distinguishes the reviewed inbound fields from the outgoing rich subset. Release notes explain the new case and the consumer switch impact. | Review source comments, reading guide, DocC navigation, parity provenance and changelog. Run the documentation, parity and source API checks below. |

## Ordered implementation phases

Begin from the approved plan commit on `impl/DKIT3`. Verify the latest
integration base and check related message-model edits for overlap before work
starts. Keep the existing SwiftPM pins, Swift 6 language mode, target layout and
platform minima. Use Swift Testing alongside the existing tests.
[Swift guidance](../Languages/swift.md) · [Package manifest](../../Package.swift)

### 1. Project the audio response value

- Own [MessageValues.swift](../../Sources/DiscordModels/MessageValues.swift), its
  model fixtures and the corresponding DocC reference. Add `MessageEmbedType.audio`,
  `MessageEmbed.audio: Field<MessageEmbedAudio>` and a public `MessageEmbedAudio`
  value beside `MessageEmbedVideo`. Follow the neighboring
  `MessageResponseValue`, `MessageTreeProjectable` and `Equatable` conventions,
  including bounded `init(data:limits:)` and an internal subtree initializer.
- Use the existing `PayloadObject.messageField` and `field` helpers to project
  by key from the bounded JSON tree. Read the object independently of the
  discriminator, as with sibling media. Keep the original `rawFields` at both
  levels and reuse the existing nonnull policy for documented optional members.
  Expose the wire `description` as `mediaDescription` so the inherited redacted
  diagnostic description retains its meaning.
- Extend [MessageTests](../../Tests/DiscordModelsTests/MessageTests.swift).
  Include audio type without an object, empty audio, an unknown type with valid
  audio and arbitrary future fields, literal URL strings, null, a non-object
  audio value and a non-string member. Verify raw preservation, configured
  bounds, diagnostic redaction and existing image/video projections. Add
  contract comments for new and revised symbols and test callables. Regenerate
  the affected DocC member pages with the existing curator.
- Exit when the focused model suite proves DKIT-3-AC1 and DKIT-3-AC3 and the
  first commit contains the model, its checks and its reference updates.

### 2. Verify the caller paths and rich-embed request boundary

- Extend the scripted
  [MessageCatalogIntegrationTests](../../Tests/DiscordHTTPTests/MessageCatalogIntegrationTests.swift)
  with `RESTClient.execute` and
  [MessageEndpoints.get](../../Sources/DiscordHTTP/Resources/MessageEndpoints.swift).
  Use synthetic complete, partial and omitted metadata, with the standard
  full-message envelope, and assert that the scripted peer receives only the
  expected message requests.
- Extend [GatewayDispatchTests](../../Tests/DiscordModelsTests/GatewayDispatchTests.swift)
  at `GatewayDispatch(name:data:)` for `MESSAGE_CREATE` and
  `MESSAGE_UPDATE`. Assert the same embed contract through
  `GatewayMessageCreate.message.embeds` and `GatewayMessageUpdate.embeds`,
  including a sparse update with no embed list and a separate explicit empty
  list. Include a conventional embed and an unknown type with raw fields in the
  REST and Gateway fixtures. The shared projection supplies both call paths.
  [Gateway payloads](../../Sources/DiscordModels/GatewayPayloads.swift)
- Extend [MessageRequestTests](../../Tests/DiscordModelsTests/MessageRequestTests.swift)
  to verify rejection of `type: "audio"` and a standalone `audio` key
  independently, plus successful rich-embed encoding. Exercise the existing
  validator through the public request initializer or encoder.
- Exit when the focused suites prove DKIT-3-AC2 and DKIT-3-AC4. Commit the
  caller and request checks together with their fixture and test documentation.

### 3. Reconcile documentation and seal validation

- In the [reading guide](../../Sources/DiscordModels/DiscordModels.docc/Guides/ReadingResources.md),
  show how to match `.audio` and read optional metadata. Verify the
  `MessageEmbed`, `MessageEmbedType` and `MessageEmbedAudio` reference links
  and clearly describe the rich-embed request boundary. Add the behavioral and
  source-compatibility entry to the [changelog draft](../Changelog-Draft.md)
  and check the [roadmap](../Roadmap.md) for a contradictory status.
- Update the [ambiguity register](../Parity/ambiguities.json) so its November 13
  entry points to a dated resolution of inbound audio. Preserve its historical
  evidence, other specification-only findings and outgoing audio exclusion.
  Update the finite reviewed field and enum records with the exact written
  source, symbol and fixture evidence. Record the new support in parity history
  and regenerate affected reports through the documented tool. Keep separately
  tracked specification variants on their existing evidence.
  [Parity maintenance procedure](../Parity/README.md#validation-and-updates)
- Exit when the documented checks pass, DKIT-3-AC1 through DKIT-3-AC5 each have
  candidate evidence and repeatable commands, and the implementation candidate
  is committed and ready for independent review.

## Validation

Run from the repository root. Where practical, run the new fixture inputs
against the pre-change decoder to record the missing typed response, then run
the same cases on the candidate. Record the exact candidate, environment,
commands, executed test counts, outcomes and any baseline failures in the run
evidence. Use the configured local gates for the sealed candidate.
[Testing guide](../Testing.md) · [Configured gates](../../.air/project.json)

```sh
swift test --force-resolved-versions --filter 'MessageTests|MessageRequestTests|GatewayDispatchTests|MessageEndpointTests|MessageCatalogIntegrationTests'
swift build --force-resolved-versions
swift test --force-resolved-versions
python3 -m unittest discover -s Tools/ci
node --test Browser/DiscordActivityBridge/*.test.mjs
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only
python3 Scripts/youtrack_knowledge_base.py verify --root .
swift run --package-path Tools/DiscordKitTools DiscordKitTools inventory validate --repository .
swift run --package-path Tools/DiscordKitTools DiscordKitTools generate --check --repository .
swift run --package-path Tools/DiscordKitTools DiscordKitTools parity check --repository .
python3 Scripts/sync_copyright.py
git diff --check
```

Emit fresh compiler symbol graphs and compare them with the preserved root API
baseline using the [source API procedure](../ReleaseTooling.md#source-api-baselines).
Confirm the additions and record the expected enum-case classification. Inspect
the generated model pages, guide navigation and links in the built archive, and
review the comments for internal callables and tests in source. Keep local
fixture results distinct from independently authorized TeamCity platform checks
and live Discord acceptance. These fixtures verify decoding and request
validation using offline inputs.

Before builds, measure applicable shared caches and candidate scratch, estimate
peak growth including symbol graphs and DocC output, and confirm admission
against the 20 GiB aggregate budget and 10 GiB free-space reserve. Use one
implementation owner for mutable SwiftPM, parity-tool and DocC output. Reuse
compatible dependency caches through supported locking, serialize shared
mutations and release owned temporary output after recording evidence.
[Cache policy](../Dependencies.md#cache-budgets-and-cleanup)

## Compatibility and rollout

Consumers with exhaustive `MessageEmbedType` switches may need an `.audio`
branch. The source API checker treats the new case as source-breaking and
requires at least a minor increment against the reviewed `0.19.0` baseline.
Use the applicable baseline when selecting a release version. A present audio
field with a malformed known shape now fails with the model's existing
`DiscordError.transport(.invalidResponse)` behavior.
Valid previous message payloads retain their raw representation, and the shared
request allowlist still governs outgoing rich embeds. There is no data migration
or service rollout. The implementation handoff is source and fixture evidence
for independent review. [Release policy](../ReleaseTooling.md#source-api-baselines)
