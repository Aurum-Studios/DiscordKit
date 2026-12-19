<!-- copyright:begin
File: Docs/Parity/changes/2026-12-18-upstream-review.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# December 18 upstream maintenance review

TeamCity [Upstream Review Evidence #15](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_UpstreamReview/8050)
finished successfully on `main` at `fc3e9f58aa05ce74f8250e54e420390b8cc73bc7`,
the source for shipped `v2.0.0+8`. Its collector log recorded the written
documentation at [`f97af6638fef6c6a9bf372c22ac8a1bde754b37b`](https://github.com/discord/discord-api-docs/commit/f97af6638fef6c6a9bf372c22ac8a1bde754b37b)
and both OpenAPI files at [`1d9e9cc2ed937baa4d584a1d0fdc885979ea78cf`](https://github.com/discord/discord-api-spec/commit/1d9e9cc2ed937baa4d584a1d0fdc885979ea78cf).
This is source collection, not Offline certification for DiscordKit 2.1.0.

The [exact snapshot](../../Release/sources/2026-12-18-upstream-review.json)
compares those Git objects against the [December 17 review](2026-12-17-upstream-review.md),
not the collector's original pins. All 32 previous rows matched their recorded
Git blob IDs, lengths and SHA-256 digests. The complete delta is one written
commit in `developers/components/reference.mdx`: **one changed written file,
29 unchanged written files, and both OpenAPI files unchanged**. The
channel-obfuscation transition fixture is also unchanged.

| Clarification | DiscordKit 2.1.0 disposition |
| --- | --- |
| A message Thumbnail is only usable as a Section accessory. | Already enforced by [`MessageComponent`](../../../Sources/DiscordModels/Component.swift) parent and Section validation. This does not change the separately documented display-only component embed. |
| An Overflow Menu is layout. Non-link Menu Action Item clicks send interactions; link items do not. | The existing V2 row and Section layout rules and [typed menu action handling](../../CommandFamilies.md#components-and-modal-submissions) already match this. Opening the menu does not send an interaction. |

Both findings are reflected in the [message builder guide](../../MessageBuilders.md#preserve-component-grammar).
No Swift runtime change or new protocol transition is needed. The hosted log
establishes the source revisions; the bytes recorded in the snapshot were
fetched directly from the official Git repositories. The artifact listing
showed the collector's outputs, but the connector did not return the
`review.json` bytes. No live Discord or platform qualification follows from
this review.
