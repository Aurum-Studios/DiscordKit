<!-- copyright:begin
File: Docs/Parity/changes/2026-12-05-message-actor.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Message actor

Discord announced on November 30, 2026 that the `USER_JOIN` message for a bot
join can include the user who added the bot. The written Message Structure
lists `actor` as an optional user object, allowing other uses in future
payloads. The announcement and the recorded DiscordKit support date are
separate. [Discord changelog](https://docs.discord.com/developers/change-log#message-actor-field-for-bot-join-messages) ·
[Message Structure](https://docs.discord.com/developers/resources/message#message-object-message-structure)

DiscordKit exposes `Message.actor` for REST and `MESSAGE_CREATE`, and
`GatewayMessageUpdate.actor` for a sparse update. Both use `Field<User>`. A
missing actor stays `.absent`, and a supplied actor is decoded independently
of the author and message type. A supplied null or malformed user fails the
standard known-field validation. Exact raw fields remain available on valid
payloads. [Gateway event reference](https://docs.discord.com/developers/events/gateway-events#message-update)

The December 5 review covers this field and its message projections. Its
supplemental source pin identifies the exact written Message revision and
retains the prior Message and Gateway source pins. Synthetic offline fixtures
exercise both message paths and the sparse update. Live event delivery and
platform qualification remain outside this review.
[Pinned Message source](https://github.com/discord/discord-api-docs/blob/0a2391b708a3fc52440c0410ef9b884aa1d9baf8/developers/resources/message.mdx) ·
[REST and Gateway fixture](../../../Tests/DiscordHTTPTests/MessageEndpointTests.swift) ·
[Sparse Gateway fixture](../../../Tests/DiscordModelsTests/GatewayDispatchTests.swift) ·
[Model fixtures](../../../Tests/DiscordModelsTests/MessageTests.swift)
