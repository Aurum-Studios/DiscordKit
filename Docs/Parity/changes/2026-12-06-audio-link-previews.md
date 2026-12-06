<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-audio-link-previews.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Incoming Discord audio link previews

Discord documents audio previews generated for direct file links. DKIT-3 adds
typed response decoding for REST messages and Gateway message dispatches.
The library exposes the source and proxy URLs as payload strings without
making media requests. [Discord changelog](https://docs.discord.com/developers/change-log#audio-link-previews) · [Message resource](https://docs.discord.com/developers/resources/message#embed-object-embed-audio-structure)

## Reviewed scope

The [source catalog](../sources-2026-10-15.json) records the exact written
source and seven audio-related discovery entries for
`current/2026-11-23/developers/resources/message`. The
[reviewed inventory](../reviewed-v1.json) pins this supplemental source and
checks the audio discriminator, field mappings, declarations and fixture
references. The earlier MessageEmbed and MessageEmbedType records retain
their historical source memberships. [Pinned written source](https://github.com/discord/discord-api-docs/blob/288cc894e2488b0af25242bfd92fe6fa9c2e855d/developers/resources/message.mdx)

| Wire key or value | Swift projection |
| --- | --- |
| `type: "audio"` | `MessageEmbedType.audio` |
| `audio` | `MessageEmbed.audio: Field<MessageEmbedAudio>` |
| `audio.url` | `MessageEmbedAudio.url: Field<String>` |
| `audio.proxy_url` | `MessageEmbedAudio.proxyURL: Field<String>` |
| `audio.content_type` | `MessageEmbedAudio.contentType: Field<String>` |
| `audio.description` | `MessageEmbedAudio.mediaDescription: Field<String>` |

Omission leaves an absent field. An empty object is present with four absent
members. Explicit null and malformed known values fail existing response
validation. Unknown embed types and sibling or nested fields retain their raw
values. The existing rich-embed request validation rejects
`type: "audio"` and an `audio` object. Separate specification classifications
from the [November 13 review](2026-11-13-upstream-review.md) retain their own
evidence. [Ambiguity register](../ambiguities.json)

## Compatibility and evidence

Exhaustive `MessageEmbedType` switches may need an `.audio` branch. Callers can
inspect `Field` presence before using metadata, and server-generated preview
fields remain outside the outgoing rich-embed subset.

Model fixtures check exact payload preservation, omission, malformed values,
and existing embed projections. REST fixtures use a scripted message endpoint.
Gateway fixtures exercise message creation and sparse updates. Request fixtures
cover rejection of the discriminator and object independently. [Model tests](../../../Tests/DiscordModelsTests/MessageTests.swift) · [REST tests](../../../Tests/DiscordHTTPTests/MessageCatalogIntegrationTests.swift) · [Gateway tests](../../../Tests/DiscordModelsTests/GatewayDispatchTests.swift) · [Request tests](../../../Tests/DiscordModelsTests/MessageRequestTests.swift)

This scoped source review and offline fixture coverage establish the decoding
contract. Live Discord preview generation and playback remain separate
qualification. [Coverage guide](../coverage.md)
