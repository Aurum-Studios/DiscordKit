<!-- copyright:begin
File: Docs/Reviews/DKIT-7.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-7 · Application Identity lookup compatibility

## December 6, 2026 · Independent implementation review

The independent candidate reviewer accepted
`26a90efbda2fb4a37bfaebbd7d647bc1122b79fb` against
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The reviewer examined the
approved plan, the production declaration diff, both typed and scripted
lookup paths, the release API comparison, and the test and DocC evidence.
Separate Swift and documentation reviewers checked the affected scope.
All five acceptance criteria passed. [Plan](../Plans/DKIT-7.md) ·
[Implementation evidence](../Tasks/DKIT-7/20261206T142252Z/EVIDENCE.md) ·
[Issue handoff](https://issues.aurum-studios.com/issue/DKIT-7#focus=Comments-7-205.0-0)

The recorded full-validation input was
`6326ef78cf73cd1d1db12ae7d7b74faff406c5ea`. The reviewer verified that
its descendant changed only verification and task records. The sealed
candidate passed 35 focused tests. The full Swift and strict DocC results
were audited from retained receipts. The local Knowledge Base input and
release API policy checks passed. The implementation review receipt is
`independent-review-26a90efbda2f.md` in the run's local handoff storage,
with SHA-256
`3809e58b30873078c568aa4a0b8b1c0d1ba81ac5d62113b9905ef207bebdb6e0`.

| Finding | Documentation disposition |
| --- | --- |
| Low · The lookup guides and external parity entry omit the owning-bot or matched-user consent requirement for the GET routes. | Both GETs now identify the owning bot and the selected or matched user's OAuth2 grant of `application_identities.write` in the lookup guides. The external lookup declarations and parity entry state the same requirement. [HTTP guide](../../Sources/DiscordHTTP/DiscordHTTP.docc/Guides/WebhooksCommerceAndLobbies.md#lobbies-and-application-identity-profiles) · [Social guide](../../Sources/DiscordSocial/DiscordSocial.docc/Guides/ConsentAndProviders.md#look-up-application-identities) |
| Low · “Provider ID” in the numeric example can mean the optional disambiguator. | The guide now names `provider_issued_user_id` for the digit-only external account ID. [Lookup guide](../SocialGame.md#identity-keys-and-complete-statistics-replacement) |

The documentation checkpoint's own exact-candidate review is recorded in
the run's surviving handoff storage so the accepted commit remains stable.
