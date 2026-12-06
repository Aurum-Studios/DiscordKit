<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-reviewed-source-refresh.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Reviewed source refresh

The December 5 review in Central time, December 6 UTC, reverified the exact
bytes of all 57 inherited sources used by the reviewed inventory. It compared
55 written documents and both OpenAPI files against the current immutable
official revisions. Of the inherited sources, 24 were byte-identical and 33
had differences reviewed against the existing contracts.
[Per-source review ledger](../reviewed-source-refresh-2026-12-06.json) ·
[Current written documentation](https://github.com/discord/discord-api-docs/tree/bb6484953b729f0ce67e80caa5509e9ec25796ae) ·
[Current OpenAPI](https://github.com/discord/discord-api-spec/tree/654230017d4f5ee3e6a59a769ffc40cf61001e3f)

Source IDs, revisions, hashes, locators and discovery membership still identify
the historical bytes. The catalog keeps the original discovery date, while the
57 source records now carry the latest review date. The reviewed inventory
keeps its 30-day freshness policy and the earlier supplemental Message actor
receipt. The upstream collector selects discovery revisions by source identity,
so this check leaves its comparison base intact.
[Message actor review](2026-12-05-message-actor.md)

The changed written sources either clarify existing contracts or document
additional behavior. Current support includes the Gateway obfuscation rollout,
audit position-update values, Message content-scan flags and the Message
actor. Inline audio embeds, aggregate Text Display limits, newer RPC options,
and Voice version negotiation and subscriptions remain outside the affected
typed coverage. The ledger records the other per-source distinctions, including
updates to thread and account guidance. This review preserves the existing
coverage classifications and makes no claim about live Discord or a new
release. [November 21 review](2026-11-21-upstream-review.md) ·
[Upstream maintenance follow-up](https://issues.aurum-studios.com/issue/DKIT-12)
