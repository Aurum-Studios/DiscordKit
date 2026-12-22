[//]: # "File: Sources/DiscordModels/DiscordModels.docc/DiscordModels.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# ``DiscordModels``

Decode presence-aware Discord resources and construct operation-specific validated payloads.

## Overview

DiscordModels contains resource snapshots, unknown-preserving discriminators, Gateway payloads and request values. It owns no HTTP client, socket, cache or credential lifetime. Response projections retain original fields without treating partial child resources as complete state; request types validate the subset legal for a particular operation.

Follow <doc:ReadingResources> for decoding and <doc:ConstructingPayloads> for messages, components and other writes. Browse <doc:APIReference> for each type's declaration and members.

Use ``ComponentKind`` to recognize Collapsibles, Overflow Menus, Menu Action
Items and Color Pickers without changing exhaustive ``ComponentType`` switches.
``MessageComponent`` retains the complete raw data alongside typed projections,
and validates outgoing messages separately. An ``InteractionModal`` can build
a labeled Color Picker; submitted RGB values preserve absent and null states.

``MessageApplication`` and ``GuildIntegrationApplication`` expose an optional
Conjure project ID while keeping the original application object. See
<doc:ReadingResources> for a sparse Gateway example.

## Topics

### Working with resources

- <doc:ReadingResources>
- <doc:ConstructingPayloads>

### API reference

- <doc:APIReference>
