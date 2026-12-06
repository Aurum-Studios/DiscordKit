<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-upstream-review.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# December 6 upstream maintenance review

The [review snapshot](../../Release/sources/2026-12-06-upstream-review.json) records
14 written-docs commits across 29 paths, the exact stable and preview OpenAPI
comparison, and hashes for all 29 maintained files. Fourteen maintained files
changed and 15 were byte-identical to the November 21 review. The
[earlier 57-source review](2026-12-06-reviewed-source-refresh.md) reverified historical
parity pins. This weekly review covers 11 additional maintained files and checks
the complete written-docs delta against the November maintainer revision.

The December 5 Central changelog collection, dated December 6 UTC, has the
digest reported in [DKIT-12](https://issues.aurum-studios.com/issue/DKIT-12).
The subsequent TLS-verified capture has its own digest. Its three most recent
announcement headings match the pinned written changelog. Historical dates
below come from the immutable written file and its publishing commits.

| Announcement | Changelog date | Git publication (UTC) | DiscordKit disposition |
| --- | --- | --- | --- |
| Game deauthorization removes game relationships | 2026-11-19 | 2026-11-23 22:29:03 | [DKIT-11](https://issues.aurum-studios.com/issue/DKIT-11) tracks the side effect. |
| Audio link previews | 2026-11-23 | 2026-11-23 23:38:40 | [DKIT-3](https://issues.aurum-studios.com/issue/DKIT-3) tracks typed embed support, outside this base. |
| Message actor field for bot join messages | 2026-11-30 | 2026-12-02 19:40:50 | [DKIT-2](https://issues.aurum-studios.com/issue/DKIT-2) is included in the base. [Message actor review](2026-12-05-message-actor.md) |

The three announcements have no separately established effective dates in this
review. The OpenAPI commit published November 24 at 23:01:47 UTC. In each
specification, renaming `ApplicationFormPartial` to `ApplicationUpdateFormPartial`
and updating the request-body references for `PATCH /applications/@me` and
`PATCH /applications/{application_id}` accounts for the entire parsed delta.
The rename changes discovery provenance. The local application update wire
contract and Swift names retain their existing meaning.
[Written comparison](https://github.com/discord/discord-api-docs/compare/9b737ec51ee8d5076af0565d209a9adf8f590a27...bb6484953b729f0ce67e80caa5509e9ec25796ae) ·
[OpenAPI comparison](https://github.com/discord/discord-api-spec/compare/3a21a01249a763cd47f1dfec3da91c5ba71bb974...654230017d4f5ee3e6a59a769ffc40cf61001e3f)

## Compatibility clarifications

- A reply, thread-starter or context-menu message can carry a referenced
  message. Omission means Discord left the reference unfetched. Null can mean
  deletion or, for a thread starter, unavailability to the requester.
  [Official message clarification](https://github.com/discord/discord-api-docs/commit/91c13b2a0dcf8d2d53293551d4a3b5af99cfee29)
- A request entry that changes a channel's parent category records
  `CHANNEL_UPDATE`. Discord records `CHANNEL_POSITION_UPDATE` only when the
  request also changes a position.
  [Official audit clarification](https://github.com/discord/discord-api-docs/commit/e263d3821525d6dbf78091577238db53ba6c141d)
- An advanced bot-only authorization-code exchange can return an empty token
  scope. Exchange and refresh list scopes granted to the access token and omit
  the bot installation scope.
  [Official OAuth clarification](https://github.com/discord/discord-api-docs/commit/b0f2bab73c0be99cf9d6840a8e449ba4213cc787)

## Carried-forward gaps

[DKIT-4](https://issues.aurum-studios.com/issue/DKIT-4) tracks the shared Text
Display limit, [DKIT-5](https://issues.aurum-studios.com/issue/DKIT-5) the Desktop RPC
AUTHORIZE argument changes, [DKIT-6](https://issues.aurum-studios.com/issue/DKIT-6)
OAuth token authentication and discovery, and
[DKIT-7](https://issues.aurum-studios.com/issue/DKIT-7) the Application Identity
`user_id` contract. Voice Hello version negotiation and Media Sink Wants carry
forward under [DKIT-8](https://issues.aurum-studios.com/issue/DKIT-8) and
[DKIT-9](https://issues.aurum-studios.com/issue/DKIT-9).

The proposal-batch follow-up to the separate libdave 1.3 review is recorded
under DKIT-10. DKIT-13 tracks retaining and selecting among applicable local
candidates within an epoch.
[DAVE proposal batch parity](2026-12-06-dave-proposal-batches.md) ·
[DKIT-10](https://issues.aurum-studios.com/issue/DKIT-10) ·
[DKIT-13](https://issues.aurum-studios.com/issue/DKIT-13)

The animated emoji format recommendation clarifies when to request WebP.
Other anchor, link and table changes and the documentation formatter update
require no Swift behavior change. Native SDK prose and account guidance are
classified in the snapshot. Upstream provenance does not establish current
hosted product or live Discord qualification.
