<!-- copyright:begin
File: Docs/Parity/changes/2026-12-17-upstream-review.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# December 17 upstream maintenance review

TeamCity **Qualification — Upstream Review Evidence** build 7861 collected
Discord's written documentation at
[`564757924c5d6972dace5cbffe7f7dd57cf24534`](https://github.com/discord/discord-api-docs/commit/564757924c5d6972dace5cbffe7f7dd57cf24534)
and both OpenAPI specifications at
[`1d9e9cc2ed937baa4d584a1d0fdc885979ea78cf`](https://github.com/discord/discord-api-spec/commit/1d9e9cc2ed937baa4d584a1d0fdc885979ea78cf).
The build checked out DiscordKit at `411afc1f`. The
[exact source snapshot](../../Release/sources/2026-12-17-upstream-review.json)
compares those heads with the [December 16 review](2026-12-16-upstream-review.md).
Hashes cover the exact Git objects at each revision. Both heads were checked
again before this review was committed. This is a semantic source review, not a
live Discord or Activity host test.

The written delta has four commits and the specification delta has one. The
December 16 review already covered the transient December 11 and December 15
specification commits. The previous 28 maintained written files have four changes and 24
unchanged files. Two Activities sources become maintained, because DiscordKit
now classifies them: the Embedded App SDK reference and the multiplayer guide.
The review therefore carries **30 written files and two specifications**. All
28 previous hashes, sizes and blobs match the December 16 snapshot.

| Changed source | Current SHA-256 | Semantic disposition |
| --- | --- | --- |
| `developers/components/reference.mdx` | `706946be01fe…` | Adds Collapsible (24), Overflow Menu (25), Menu Action Item (26), Color Picker (28) and Thumbnail `size`. |
| `developers/change-log.mdx` | `dfe9df5dc42f…` | December 17 component announcement. The December 10 age-label entry moves to past tense and links the new guide. |
| `developers/interactions/receiving-and-responding.mdx` | `53a268d0ed84…` | Indexes the Color Picker modal response structure. |
| `developers/topics/threads.mdx` | `1c2acdb1747e…` | Join, Add Member, Leave and Remove Member work on archived threads, which stay archived. |
| `developers/developer-tools/embedded-app-sdk.mdx` (newly maintained) | `07bedaac0ada…` | Documents `requestProxyTicketRefresh` and rewrites the `captureLog` description. |
| `developers/activities/development-guides/multiplayer-experience.mdx` (newly maintained) | `ba96ea1a7b50…` | Proxy authentication is a beta. Signatures are base64. Payload fields and ticket refresh are documented. |

The snapshot holds complete digests. Unmaintained changes cover the
age-restricted label guide, claimed-game and Activity metadata Portal guidance,
overview prose and four example images. None defines a DiscordKit contract.

## Components

[Message components](https://github.com/discord/discord-api-docs/commit/564757924c5d6972dace5cbffe7f7dd57cf24534)
add three message types and one modal type. Collapsibles and Overflow Menus
require `IS_COMPONENTS_V2`. A Collapsible sits at the root or inside a
Container and never inside another Collapsible. It holds one to ten items. Each
item has a 1–100 scalar label, an optional description, an optional `expanded`
flag, and at least one Action Row, Section, Text Display, Media Gallery, File
or Separator. The Collapsible and its children count toward the 40-component
limit; its items do not.

An Overflow Menu appears in an Action Row with Buttons, up to five combined, or
as a Section accessory. It holds one to eight groups and at most eight Menu
Action Items in total. Default and Danger items need a `custom_id` and no
`url`. Link items need a `url` and no `custom_id`, and send no interaction. A
Color Picker is a modal-only Label child. It returns an RGB integer, or null
when it is optional and left empty. Thumbnail `size` 0–4 selects Large
Responsive, Large, Medium Responsive, Medium or Small.

At the raw-validation checkpoint `c23f5b41`, `MessageComponent.validateMessage` and `InteractionModal` accepted these
documented shapes and reject the rest. Rejected cases include wrong parents,
nesting, counts, lengths, style and field combinations, unknown keys, explicit
null where the written reference documents a string, and out-of-range sizes
and colors. Collapsible children share the message's Text Display budget,
40-node count and ID uniqueness. Incoming messages and interactions keep the
new types as unknown `ComponentType` values with exact raw fields. A Color
Picker value and `component_type` 26 interactions are therefore available
through raw fields. `ModalSchema` and typed component handlers reject both, while
`CommandRouter` routes them by custom ID. [Component embeds](https://docs.discord.com/developers/link-previews/component-embeds)
reference the general Thumbnail structure and inherit `size`. They still reject
the new component types.

The [typed follow-up](../../Plans/LOCAL-3.md#typed-support-amendment--2026-12-18)
preserves the original `ComponentType` cases while adding an extensible kind,
typed authoring and input admission. See the current
[migration guidance](../../Migration.md#upstream-components); this review
record continues to bind the same upstream source snapshot.

The specification models nullable request strings and Thumbnail `size`. It
also allows 40 components per Collapsible item and has no Color Picker response
schema. DiscordKit follows the written reference's non-null request shapes and
nullable response value.

## Threads and Activities

The [thread topic](https://github.com/discord/discord-api-docs/commit/23583094432999e81517bf63db918eb9ce1050c6)
now allows membership changes on archived threads. The endpoint reference at
the same revision still says these endpoints require an unarchived thread.
DiscordKit's descriptors never checked archive state. Their comments and the
[channel guide](../../Channels.md) now describe both sources and leave the
outcome to Discord.

The [Activities update](https://github.com/discord/discord-api-docs/commit/7cb2110e5f5ff5346f19c59afb7188e95c3bbaba)
documents `requestProxyTicketRefresh` on Web, iOS and Android with no required
scopes. Using it requires an earlier `authenticate`. `ActivityCommand` now
reports documented support and documented scopes for it. The codec and wire
format are unchanged. DiscordKit does not implement proxy-header verification
for Activity backends, which is in beta. The
[Activities guide](../../Activities.md) records that gap.

## Dated transition and limits

The `channel-obfuscation-http` fixture is unchanged, SHA-256
`450b6ea902dcf584f232c35cf65ad28af41a77552cad777b5e82388a5fa93e13`, and no
guild source changed in this delta. Offline tests establish the local
validation and projection contracts only. No live Discord request, Activity
host, other platform, hosted build, consumer rollout or symbol-graph comparison
is qualified by this record.
