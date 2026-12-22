<!-- copyright:begin
File: Docs/Parity/changes/2026-12-22-upstream-review.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# December 22 upstream maintenance review

**Current 2.1.0 scope:** `conjure_project_id` is the only new project ID
on embedded applications. [Discord's later correction](#later-correction--322081)
supersedes the initial two-field result below.

[TeamCity Upstream Review Evidence #18](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_UpstreamReview/8752)
finished on `main` at `2b4e42ea298b0e5d847067af81d28a6e54e01e74`. All seven
artifact names and sizes matched in TeamCity and R2. The published `review.json`
and the completed log identify the same official revisions. The collector
compares original discovery pins; this review instead compares the
[December 18 evidence](2026-12-18-upstream-review.md) to those new heads.

The [source snapshot](../../Release/sources/2026-12-22-upstream-review.json)
binds the prior and current Git blobs, byte lengths and SHA-256 digests. All
32 prior rows matched. Nine of the 30 maintained written files and both
OpenAPI files changed. The other 21 maintained files are byte-identical.
The written delta also contains seven files outside the maintained set.

## Application project IDs at collection time

The [December 22 OpenAPI update](https://github.com/discord/discord-api-spec/commit/afdaeda7b93938bbdc00e76d51436a5747732b80)
adds `conjure_project_id` and `vibegrations_project_id` to both
`BasicApplicationResponseWithBot` and `IntegrationApplicationResponse`.
Each is an optional, nonnull snowflake string. Comparing the parsed
[stable](https://github.com/discord/discord-api-spec/blob/afdaeda7b93938bbdc00e76d51436a5747732b80/specs/openapi.json)
and [preview](https://github.com/discord/discord-api-spec/blob/afdaeda7b93938bbdc00e76d51436a5747732b80/specs/openapi_preview.json)
files against their prior versions found no other semantic differences.
`ApplicationResponse`, `InviteApplicationResponse` and `PrivateApplicationResponse`
only reorder properties. No endpoint, request, required list or permission changed.

The affected application objects occur in full, basic and search message
responses and in Discord guild integrations. Full `Application` already
projected both IDs. The [message](../../RESTCatalog.md#payloads-and-uploads)
and [guild](../../Guilds.md) projections do not require a full application
and do not change existing property types or add write parameters.

A separate decoder error surfaced while testing the new fields. Application
`type` was already nullable. Message and search decoding rejected a null type
with **or without** the IDs. The application-specific projection now accepts
it, including through Gateway message create/update and the application
embedded in an attachment. Other resources keep their previous validation;
for example, a thread still rejects a null `type`. See the
[offline model cases](../../../Tests/DiscordModelsTests/EmbeddedApplicationTests.swift).

The complete schemas require the nullable `type` key. As before, the partial
views also accept an omitted key. The [shared snowflake decoder](../../../Sources/DiscordCore/Snowflake.swift)
accepts leading zeroes on input, unlike the canonical spelling in the schema;
the unmodified string remains in `rawFields`. Application names and
descriptions use the byte limit of the original UTF-8 document. Escaping
slashes a second time during projection could otherwise reject valid text.

## Written changes

| Discord change | Disposition |
| --- | --- |
| [Social SDK hotfixes](https://github.com/discord/discord-api-docs/commit/df1a566df4d4e5ba0be6bb3189ab04d192ceafc2) | The changelog announces Windows startup and client destruction fixes for native SDK builds 1.11.25943, 1.10.25942 and 1.9.25944. DiscordKit does not bundle those binaries. |
| [Avatar decorations](https://github.com/discord/discord-api-docs/commit/a31a5da65da53897d29a2b370c96b7993c1555de) | The CDN table now lists JPEG, WebP and AVIF alongside PNG. The [asset client](../../HTTP.md) forwards the caller's URL, with no transcoding or upload format change. |
| [Trailing commas](https://github.com/discord/discord-api-docs/commit/bd4b5c131ccad772bfa473b0f1dfb4a4316e576a) | Application command, activity instance and channel examples only. |
| [JSON lint](https://github.com/discord/discord-api-docs/commit/fe380a03edb90d4ebb3eef592b194566ef17247d) | Documentation tooling and examples in Activities, the changelog, components, Gateway and webhook events, permissions, RPC, voice and the user-installable app tutorial. No payload change. |

The snapshot lists every affected path, including the lint tool and its two
package manifests. No new date-dependent transition was announced. The
November 16 channel-obfuscation fixture and the guild reference are unchanged.
Source collection and local decoding checks do not certify a release or
establish live Discord, native SDK or CDN behavior.

## Later correction · 322081

The direct pre-certification recheck found two commits published after
TeamCity #18. Neither was part of that build. The [follow-up snapshot](../../Release/sources/2026-12-22-upstream-follow-up.json)
records the old and new identities of all 32 maintained files. Two written
files and both specifications changed; all others were byte-identical.
The [maintenance check](../../Release/maintenance.json) binds those four
rows to the follow-up snapshot and the other 28 to the #18 snapshot. Both
files are hash-checked without extending the review deadline. The later
comparison does not claim another TeamCity collection.

At 19:40 UTC, [Discord's documentation change](https://github.com/discord/discord-api-docs/commit/5d4d5365b96f83c5b823072cf134e69d06429170)
aligned Radio Group, Checkbox Group and Checkbox headings and links in the
component and interaction response references. Only manual anchors, heading
levels, link destinations and table formatting changed. The wire values,
submission shapes and validation rules did not change.

At 19:43 UTC, [OpenAPI 322081](https://github.com/discord/discord-api-spec/commit/860a27080be053cf05dc1a7f810eec5e0631ef43)
removed `vibegrations_project_id` from `ApplicationResponse`,
`BasicApplicationResponseWithBot`, `IntegrationApplicationResponse`,
`InviteApplicationResponse` and `PrivateApplicationResponse`. Removing just
those five optional keys from a copy of each prior parsed specification
reproduced the corresponding current document. `conjure_project_id` remains
an optional, nonnull snowflake. No route, request or required list changed.

**Result for 2.1.0:** expose `conjureProjectID` on the message and
integration applications. Keep `vibegrations_project_id` as raw data on
partial responses, including invites. Do not reject a message because an
unknown key has an unfamiliar value. Keep the shipped full `Application`
accessor and its validation for historical responses. The retired field is
not a new write option. See [migration notes](../../Migration.md#210-embedded-applications).
