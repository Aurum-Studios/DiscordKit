<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-desktop-rpc-authorize.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Desktop RPC AUTHORIZE arguments

## Reviewed source

On December 6, 2026, DKIT-5 followed up on the Desktop RPC v1 argument
gap recorded in the [December source review](2026-12-06-reviewed-source-refresh.md).
The reviewed `developers/topics/rpc.mdx` is pinned at
`bb6484953b729f0ce67e80caa5509e9ec25796ae` with SHA-256
`bb23690a6d58f75fde8137fbd3d3633da12e677b3f9c1b593726416879aacbf0`.
The [weekly source ledger](../../Release/sources/2026-12-06-upstream-review.json)
records the file fingerprint and classification.
[Pinned argument reference](https://github.com/discord/discord-api-docs/blob/bb6484953b729f0ce67e80caa5509e9ec25796ae/developers/topics/rpc.mdx#authorize-authorize-argument-structure)
· [Discord clarification](https://github.com/discord/discord-api-docs/commit/a929d79cdfbaef7bf6fad7e396e638f60c2d2ac0)

## Portable behavior

The canonical factory adds `scope` string and array encodings with omission
and explicit null. The raw initializer supports the legacy alias and preserves
both keys when supplied. Nonnull `scopes` takes precedence for validation of
effective scopes. A null legacy alias falls back to `scope`. Explicitly empty
scope forms remain invalid. Scope strings use ASCII-space separators and
reject Unicode whitespace scalars inside tokens. The previous factory
continues to send its `scopes` array. Nullable OAuth options preserve their
requested wire form. PKCE requires a canonical unpadded base64url SHA-256
challenge and the explicit `S256` method.
The registered application ID remains required.
[Desktop Sessions](../../../Sources/DiscordRPC/DiscordRPC.docc/Guides/DesktopSessions.md#request-an-authorization-code)

The [LocalAuthorization parity row](../reviewed-v1.json) links the catalog
and scripted-session tests. They cover exact argument shapes, precedence,
nullable options, bounds, rejection before transport and diagnostic redaction.
Reversed peer replies exercise separate frame correlation for requests with
the same OAuth nonce. Overall authorization coverage remains partial.
Real desktop admission, grants, expiry and tester access require provider
qualification. Token exchange and verifier ownership remain with the caller.
[Run evidence](../../Tasks/DKIT-5/20261206T142257Z/EVIDENCE.md)
