[//]: # "File: Sources/DiscordModels/DiscordModels.docc/Guides/ReadingResources.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Reading resources without losing future data

Decode immutable snapshots while preserving optionality, unknown fields and future discriminators.

## Overview

### Start from a complete bounded object

Resource types such as ``User`` expose a `data:limits:` initializer. They parse through DiscordCore's lossless JSON path rather than a floating-point intermediate.

```swift
import DiscordModels
import Foundation

let bytes = Data(#"{"id":"18446744073709551615","username":"reader","discriminator":"0","global_name":null,"avatar":null,"future_flag":9007199254740993}"#.utf8)
let user = try User(data: bytes)
assert(user.id.rawValue == UInt64.max)
assert(user.rawFields["future_flag"] != nil)
```

Required nullable keys still have to exist. In this example, `global_name` and `avatar` may be null, while deleting either key is invalid. Optional response properties use `Field` to retain absent, null and value as the contract permits. Reading an omitted OAuth property does not establish that its scope was granted or that the user lacks that feature.

### Inspect known values and retain unknown values

Many enums use the open `RawValue` wrapper from DiscordCore. Switch on a known value where available, and provide a deliberate fallback for future values. Unknown numeric types and unknown object keys survive decoding. Do not coerce an unknown channel, interaction, entitlement or component type into a familiar default.

`rawFields` is useful for forwarding or investigating newly documented fields, but it can contain personal information, tokens and user-controlled text. The models' ordinary descriptions are redacted; directly printing `rawFields` bypasses that protection. Bound any explicit evidence you retain and authorize access to it separately.

### Read a Conjure project on a message

``Message/applicationDetails`` and ``GatewayMessageUpdate/applicationDetails``
describe a partial application. The existing ``Message/application`` property
still exposes its related-resource view. A null application `type` does not
mean the entire application is missing. For example, a sparse update can
include a project without naming an application category:

```swift
import DiscordModels
import Foundation

let data = Data(#"""
{
    "id": "7", "channel_id": "9",
    "application": {"type": null, "conjure_project_id": "9007199254740993"}
}
"""#.utf8)
let update = try GatewayMessageUpdate(data: data)
if case .value(let application) = update.applicationDetails,
   case .value(let project) = application.conjureProjectID {
    assert(project.rawValue == 9_007_199_254_740_993)
    assert(application.type == .null)
    assert(application.id == .absent)
} else {
    assertionFailure("Expected an application with a Conjure project")
}
```

An omitted `application` leaves both properties `.absent`. An attachment's
``MessageAttachment/applicationDetails`` may also be `.null`. On a guild
integration, read ``GuildIntegrationApplication/conjureProjectID`` directly.
The project ID does not grant access or start a request.

Discord removed `vibegrations_project_id` from its application schemas.
The partial views retain the key only as raw data. On a full application,
``Application/vibegrationsProjectID`` remains available for older responses.

### Read an audio link preview

Discord can generate a preview for a direct audio link. Read
``Message/embeds`` on a REST message or on the message delivered through
``GatewayMessageCreate/message``. The preview uses the
``MessageEmbedType/audio`` discriminator. ``MessageEmbed/audio`` carries its
metadata when Discord includes the object.

```swift
import DiscordModels
import Foundation

let preview = Data(#"""
{
    "type": "audio",
    "audio": {
        "url": "https://media.example.invalid/sample.ogg",
        "content_type": "audio/ogg"
    }
}
"""#.utf8)
let embed = try MessageEmbed(data: preview)
if case let .value(type) = embed.type,
   type.knownValue == .audio,
   case let .value(audio) = embed.audio,
   case let .value(url) = audio.url {
    assert(url == "https://media.example.invalid/sample.ogg")
    assert(audio.contentType == .value("audio/ogg"))
    assert(audio.proxyURL == .absent)
    assert(audio.mediaDescription == .absent)
} else {
    assertionFailure("Expected an audio preview with a source URL")
}

let withoutMetadata = try MessageEmbed(data: Data(#"{"type":"audio"}"#.utf8))
if case let .value(type) = withoutMetadata.type {
    assert(type.knownValue == .audio)
    assert(withoutMetadata.audio == .absent)
} else {
    assertionFailure("Expected the audio discriminator")
}
```

``MessageEmbedAudio`` exposes the source URL, proxy URL, content type and
``MessageEmbedAudio/mediaDescription`` as separate optional strings. Use
`mediaDescription` for the preview text. The ordinary `description` follows the
response model's diagnostic redaction contract. An omitted object or member is
`.absent`. A present empty object has four absent members. An explicit
`null`, a non-object `audio`, or a non-string value for a known audio member
throws `DiscordError.transport(.invalidResponse)`. The raw JSON retains
unknown fields and discriminators.

Decoding returns the URL strings exactly as Discord sent them and performs no
media requests. ``MessageCreate`` and ``MessageEdit`` validate rich embeds and reject
audio preview fields in requests.

### Separate full snapshots from sparse events

REST resources and Gateway updates serve different purposes. A partial update can omit fields that must remain untouched in a cache. A guild's embedded child arrays need not describe every member, channel or role. Preserve provenance, field completeness, nullability and ordering when deriving state; the DiscordCache product supplies those policies.

When applying a message update, ``GatewayMessageUpdate/embeds`` preserves the
wire distinction. Keep the cached embed list for `.absent`. Replace the list
when the field carries a value, including `.value([])` to clear it.

``GatewayDispatch`` lets you decode known dispatch names while retaining unknown dispatch data. Decode only the payload needed by the consumer, handle malformed known payloads explicitly and retain the bounded original event when recovery needs it. Parsing a payload does not establish current permissions, membership, authenticated provenance or durable delivery.

### Build useful fixtures

Use realistic required fields and synthetic identifiers. Test missing required keys, wrong types, allowed nulls, future discriminators, unknown nested fields and exact large numeric values. Test response redaction separately from intentional direct property access. A local decoding fixture validates the model contract; it does not verify a live application's scopes or Discord's current response policy.
