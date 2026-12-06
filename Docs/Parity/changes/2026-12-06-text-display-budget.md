<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-text-display-budget.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Shared Text Display limit

[DKIT-4](https://issues.aurum-studios.com/issue/DKIT-4) closes the local
validation gap recorded in the [December 6 upstream review](2026-12-06-upstream-review.md#carried-forward-gaps).
Discord specifies a 4,000-character ceiling for each Text Display and for all
displays in a message or modal. [Pinned component reference](https://github.com/discord/discord-api-docs/blob/bb6484953b729f0ce67e80caa5509e9ec25796ae/developers/components/reference.mdx#text-display)
· [Original documentation change](https://github.com/discord/discord-api-docs/commit/5a61ef8ebaf5e5702d3dc80e052d57001229ab1b)

DiscordKit uses Unicode scalars, consistent with its existing modal string
validation. In message requests the budget covers the root, Sections and
Containers, including Sections inside Containers. In modal requests it covers
root Text Displays. Text Inputs retain their independent bounds. Typed request
construction throws `DiscordError.validation(.invalidValue)` on overflow.
The DSL counts the resulting string after escaping and includes raw displays
in the same budget. Inbound messages and submitted components continue to
preserve response data within their parser limits.
[Request authoring guide](../../MessageBuilders.md)

## Verification

Offline model fixtures cover exact ASCII and Unicode boundaries, nested
layouts, modal siblings, independent Text Input bounds, edit field presence,
inbound tolerance and exact field preservation. Scripted HTTP cases cover
channel messages, forum starters, webhooks and interaction messages and
callbacks. Builder fixtures check that typed and raw displays in separate
component declarations share one budget in immediate and deferred responses.
[Model tests](../../../Tests/DiscordModelsTests/ComponentTests.swift)
· [Modal tests](../../../Tests/DiscordModelsTests/InteractionRequestTests.swift)
· [HTTP tests](../../../Tests/DiscordHTTPTests/TextDisplayEndpointTests.swift)
· [DSL tests](../../../Tests/DiscordCommandDSLTests/BuilderTests.swift)

Callers that exceed the limit can shorten the rendered content or split it
into separate payloads. Discord’s service-side Unicode counting convention
remains unverified. The [run evidence](../../Tasks/DKIT-4/20261206T142235Z/EVIDENCE.md)
records the tested revision and the scope of local qualification.
