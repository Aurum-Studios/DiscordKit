<!-- copyright:begin
File: Docs/Parity/changes/2026-12-16-upstream-review.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# December 16 upstream maintenance review

The [exact source snapshot](../../Release/sources/2026-12-16-upstream-review.json)
compares Discord's written documentation at
[`b8ab462b1d445a80e7a6235f0ad1a783dc276d25`](https://github.com/discord/discord-api-docs/commit/b8ab462b1d445a80e7a6235f0ad1a783dc276d25)
and stable/preview specifications at
[`215cac9bcc01daa6e48f99cd1b1773c0275c74af`](https://github.com/discord/discord-api-spec/commit/215cac9bcc01daa6e48f99cd1b1773c0275c74af)
with the [December 6 review](2026-12-06-upstream-review.md). The Aurum MCP
portal returned UTF-8 content and Git blob identities for the written sources;
SHA-256 values below are over those bytes. The current heads were checked again
before this review was committed. This is a semantic source review, not a live
Discord or native Social SDK test.

The previous 29 maintained sources have four changed written files and 25
unchanged files. `developers/topics/threads.mdx` also changed and was absent
from that maintained set, so this review carries **28 written files and two
specifications**. All 29 prior baseline hashes, byte sizes and Git blobs match
the December 6 snapshot. The two final specification blobs and sizes match
their December 6 versions; an automated removal and restoration of three
`ConnectedAccountProviders` values leaves no current stable/preview API delta.

| Changed written source | Current SHA-256 | Semantic disposition |
| --- | --- | --- |
| `developers/change-log.mdx` | `486520833c506e10b961f3164b776ea1ed6e9f911bd8b82cb65ad3fe051d625e` | December 4 CDN AVIF output, December 10 app age-restricted labels and Activity age-gate toggle retirement, and December 14 native Social SDK hotfix announcements. |
| `developers/reference.mdx` | `48f6a5fc5c7a3cec8057ba997b463a5281b9cf8ad06d80039de50a6884ea4b6c` | Adds AVIF as an output extension and to applicable CDN rows; animated AVIF uses `animated=true`. Existing AVIF upload acceptance is a different contract. |
| `developers/resources/channel.mdx` | `534e1a7b067e3c018ff859dde7e536c0e4165560cbc2f249608e73f7ba7cf2f0` | Corrects unlocked thread unarchive permission to `SEND_MESSAGES_IN_THREADS`. |
| `developers/resources/message.mdx` | `3a82f456ab194cacd4f8018af4f0893edfe077a4d46c939aae51100aea8a5eda` | A `POLL_RESULT` message reference includes `guild_id` when the poll is in a guild. |
| `developers/topics/threads.mdx` (newly maintained) | `c6c2913f2f2c677727f2c652eaa38a8207c637d23da67f14939a8d9d5773e571` | Clarifies `SEND_MESSAGES_IN_THREADS` plus creator/`MANAGE_THREADS` eligibility for name/archive/auto-archive edits; locked, slowmode and lock-state changes retain `MANAGE_THREADS`. |

The [channel correction](https://github.com/discord/discord-api-docs/commit/38e22fabbdb2e72ef4274f80db6ab8d6a1fdfd02)
and [thread creator clarification](https://github.com/discord/discord-api-docs/commit/6f72f0333fc723a1c2951a1c21df3d64532897de)
supersede two stale local `SEND_MESSAGES` comments. The channel resource states
a conservative `MANAGE_THREADS` rule for other edits, while the thread guide
spells out the creator case. [Channel request guidance](../../Channels.md)
records both scopes. `ChannelModify` validates outgoing field shape and leaves
current permissions, archived state and creatorship to Discord; no local
authorization decision or runtime behavior changed in this review.

The [poll result clarification](https://github.com/discord/discord-api-docs/commit/0d7ff7453dc07665074a422a252085f05ca97a5d)
is already compatible with optional `MessageReference.guildID`. A focused
fixture now checks a guild poll's value, a nonguild omission and rejection of
an explicit null. The [CDN AVIF change](https://github.com/discord/discord-api-docs/commit/73332395c38e7aa0de62170c8460f419785dc2e1)
does not imply that every CDN path accepts AVIF: the reference lists applicable
rows and excludes blanket default-avatar or sticker claims. The generic
credential-free `AssetClient` fetches an approved URL without choosing or
transcoding a media format. The [app labels](https://github.com/discord/discord-api-docs/commit/b7cd95fcccc377a66cfb739adf5df13c6f5fda08)
are Developer Portal policy, and the [Social SDK hotfixes](https://github.com/discord/discord-api-docs/commit/b8ab462b1d445a80e7a6235f0ad1a783dc276d25)
are native SDK binaries; neither establishes DiscordKit host or binary parity.
The written repository's `package-lock.json` cross-spawn bump changes tooling,
not the Discord API contract.

## Dated transition and limits

The existing `channel-obfuscation-http` fixture is unchanged, SHA-256
`450b6ea902dcf584f232c35cf65ad28af41a77552cad777b5e82388a5fa93e13`.
It retains November 15 before, November 16 on, and November 17–18 after the
effective HTTP boundary. The current guild-resource source is byte-identical
to December 6. Omitted channels still give no deletion proof; the fixture is
deterministic local evidence, not a live request. The announcement date remains
August 12 and the effective date November 16.

The written/specification heads and source hashes establish only their recorded
revision and semantic comparison. No live Discord response, other platform,
hosted build, native Social SDK binary, consumer rollout or MiniCarson adoption
was qualified. Recheck upstream heads before a later seven-day consumer gate;
its new review is separate from this source-release maintenance record.
