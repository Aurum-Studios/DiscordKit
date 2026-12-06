<!-- copyright:begin
File: Docs/Plans/DKIT-11.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-11 · Document the effect of game deauthorization on relationships

## Identity and approval

- [YouTrack issue DKIT-11](https://issues.aurum-studios.com/issue/DKIT-11), run `20261206T142421Z`, workspace key `DKIT11`.
- Base `main` at `9abd9d2ee0aba8458e93eba67465ac93e869c185`. The configured default, local and tracking refs, advertised origin HEAD and GitHub's `main` commit agreed.
- Planning ref and relative worktree path `plan/DKIT11`. [Run state](../Tasks/DKIT-11/20261206T142421Z/STATE.md) · [Evidence](../Tasks/DKIT-11/20261206T142421Z/EVIDENCE.md)
- Approval is pending for the exact plan commit identified by the planning handoff. Implementation begins from that commit after approval.

## Problem and baseline

The backend account-linking guide already distinguishes the unmerge acknowledgement from migration completion. The Social consent guide already describes the local effects of disconnect. Neither tells integrators what happens to their game's friends and pending requests after permanent deauthorization, which can lead to relink flows that assume those relationships will return. The current parity coverage names the gap. The December source review already classifies backend unmerge as a partial, bounded acknowledgement. [Backend guide](../../Sources/DiscordGameServices/DiscordGameServices.docc/Guides/BackendAccountLinking.md#link-and-unmerge-deliberately) · [Social guide](../../Sources/DiscordSocial/DiscordSocial.docc/Guides/ConsentAndProviders.md#bound-structured-work-and-revoke-correctly) · [Coverage](../Parity/coverage.md) · [Source review](../Parity/changes/2026-12-06-reviewed-source-refresh.md)

| Boundary | Verified source baseline and callers |
| --- | --- |
| Social session | `SocialClient.disconnect()` clears consent, provider admission and private relationship observations and fences late replies. `close()` disables admission and invokes disconnect. The offline Social example calls `close()`. The app owns cancellation, shared providers and credentials. [Social client](../../Sources/DiscordSocial/SocialClient.swift) · [Offline caller](../../Examples/SocialApp/Sources/SocialApp/SocialApp.swift) · [State and fencing tests](../../Tests/DiscordSocialTests/SocialClientTests.swift) |
| Stored grants and explicit OAuth revoke | `OAuthTokenCoordinator.invalidateToken(for:)` durably invalidates local grants, fences refresh and removes dependent children for a root. `revokeToken(for:)` removes the local grant before its injected remote attempt and returns without an exchange for a missing local record. A failed exchange can leave the remote outcome unknown. The OAuth client sends a separate token revocation request with an empty acknowledgement. [Coordinator](../../Sources/DiscordOAuth/TokenCoordinator.swift) · [OAuth client](../../Sources/DiscordOAuth/OAuthClient.swift) · [Coordinator tests](../../Tests/DiscordOAuthTests/TokenCoordinatorTests.swift) |
| Published backend unmerge | `unmergeBot` and `unmergeExternal` construct explicit REST descriptors. The response accepts a successful 2xx with optional bounded JSON. The in-repository execution callers are scripted tests. The acknowledgement has no typed replacement account or migration status. [Endpoints and acknowledgement](../../Sources/DiscordGameServices/PartnerAccounts.swift) · [Descriptor and decoder tests](../../Tests/DiscordGameServicesTests/PartnerAccountTests.swift) · [Scripted REST callers](../../Tests/DiscordGameServicesTests/PartnerIntegrationTests.swift) |

## Acceptance criteria

| ID | Observable acceptance and evidence |
| --- | --- |
| DKIT-11-AC-1 | The backend guide explains that permanent deauthorization clears this game's relationships from the original Discord account. When Discord unmerges an already merged account, game friends and incoming and outgoing game friend requests can move asynchronously to its new provisional account. The counterpart must still authorize that game with `sdk.social_layer` or `sdk.social_layer_presence`, and blocks or relationship limits can prevent transfer. Nontransferred game relationships are deleted after permanent deauthorization. Ordinary Discord friendships on the original account are unaffected. During a temporary-ban unmerge, nontransferable game relationships stay on the original account. The guide gives integrators no relink recovery guarantee. A reviewer checks each case against current official Discord guidance. |
| DKIT-11-AC-2 | Both guides distinguish app-owned disconnect and local grant invalidation, an explicit upstream token-revoke or backend unmerge acknowledgement, and Discord-owned asynchronous migration. Standard OAuth unlink and provisional unmerge have distinct entry conditions. An auth signal such as `APPLICATION_DEAUTHORIZED` or `invalid_grant` can justify local invalidation when applicable and supplies no graph result or ban classification. The text describes ambiguous remote outcomes consistently with the repository's existing callers. A reviewer traces the documented transitions to the baseline symbols and tests. |
| DKIT-11-AC-3 | The Social guide directs integrators to the relationship consequences, and current parity coverage points readers to both guides and the dated review. The changelog identifies the clarification. The reviewed partial status, source pins, generated records, native SDK gaps and live qualification boundaries retain their existing evidentiary meaning. Inspect the scoped diff, links and references. |
| DKIT-11-AC-4 | The exact candidate passes strict DocC archive conversion, rendered navigation and changed link checks, existing listing verification, exact-revision local Knowledge Base verification and `git diff --check`. The diff is limited to documentation and the workflow's records. Evidence lists the revision, environment, outcomes and exclusions separately. |

## Ordered phases

### 1. Document the integrator contract

Prerequisites are approval of the exact plan SHA, confirmation of the chosen base and rechecking the cited Discord pages for drift. Open `impl/DKIT11` from the approved plan.

Update the existing backend linkage and Social consent DocC guides. Use the backend guide for the full relationship rules and give Social readers a concise consequence and a verified path to the detailed guidance or upstream reference. Set expectations for standard OAuth unlink and for an already merged provisional identity. Explain what local cleanup, a revoke response and an unmerge response each establish. For example, a remote failure may leave the server result unknown after local invalidation, and successful acknowledgement supplies no graph snapshot or completion time. Current public/native coverage and credentials constraints govern the supported call paths.

Check each case in DKIT-11-AC-1 and DKIT-11-AC-2 against current upstream and the source trace. Use focused review of the two edits and resolve the exact official headings and links. Exit when both readers can distinguish the three lifecycle boundaries, both scopes and all requested relationship cases are covered, and the two-guide changes are committed.

### 2. Reconcile parity and verify documentation

After phase 1, update the reader-facing summary in `Docs/Parity/coverage.md` and add an Unreleased item to `Docs/Changelog-Draft.md`. Reference the dated review and guide locations. Use the structured parity files as evidence for the upstream note and the partial backend contract. Commit the prose and changelog slice, then record its exact revision and checks in the run receipt.

From the implementation worktree, run the following checks. Use a fresh owned output path and an admitted compiler-job limit for the native archive.

- Run `python3 Tools/ci/documentation_examples.py` to verify existing listings. This check verifies listing provenance and content.
- Run `python3 Tools/ci/build_documentation_site.py --repository . --archive-only --output "$DKIT11_DOCC_ARCHIVE" --jobs "$DKIT11_DOCC_JOBS"` using the repository's strict native converter. Inspect the two rendered module-to-guide paths in Xcode's archive viewer or a local DocC preview. Check headings, symbol and article references, altered relative paths and case, and external destination fragments separately. Cross-catalog links require a link form confirmed in the actual rendered archive.
- Run `python3 Scripts/youtrack_knowledge_base.py verify --root . --revision "$(git rev-parse HEAD)"` on the clean committed candidate for the curated source mapping and renderer warnings. Check changed plan, parity and DocC links separately because the curated inventory does not cover every candidate link.
- Run `git diff --check <verified-base> HEAD` and inspect the exact-base diff for path scope. Issue-specific runtime suites and parity regeneration have no changed inputs in this documentation slice. Record any applicable hosted check separately.

Exit when DKIT-11-AC-1 through DKIT-11-AC-4 are mapped to the committed candidate and its evidence, and the candidate is ready for independent review. The review checks the same relationship matrix, verified links and exact diff. At documentation readiness, link the material results from [Verification](../Verification.md). Bind the final documentation review to the sealed exact tip and reconcile any validation evidence affected by its diff.

## Compatibility and operations

This is a documentation correction about upstream behavior. The existing Swift API, transport, grant storage, relationship store and provider contracts define the baseline. Local relationship migration, native SDK emulation and live destructive qualification are outside the issue. Integration requires later authorization. A source rollback would revert the wording only. Discord's relationship deletion cannot be reversed through a documentation rollback.

## Disk and cache budget

Planning used text inspection and lightweight Python checks only. The observed filesystem had 313 GiB available at 14:23 UTC. The repository's 20 GiB aggregate agent-managed footprint and 10 GiB minimum free reserve also apply to implementation. The planning run created no compiler output and used less than 10 MiB of incremental scratch.

Before phase 2's native build, measure shared and owned usage and the remaining concurrent allocation. The compiler work includes root, macros and extensions symbol graphs and the staged archives. Estimate peak usage from compatible existing outputs or the same toolchain's prior receipt, run one owned documentation build with bounded compiler jobs, and isolate its mutable outputs. Use compatible verified inputs only. If the allocation cannot fit, record the gate as pending and reconcile capacity before claiming a pass. Preserve compact receipts and release only owned disposable build and preview output. [Cache policy](../Dependencies.md#cache-budgets-and-cleanup)

## Source decisions

- Verify permanent deauthorization and the temporary-ban exception against Discord's November 19 announcement and pinned documentation change. [Discord changelog](https://docs.discord.com/developers/change-log#game-deauthorization-removes-game-relationships) · [Pinned change](https://github.com/discord/discord-api-docs/commit/8111490652c96398ce40e565bca255bc8d0bc72b)
- Keep ordinary OAuth unlink distinct from provisional unmerge. Discord describes a new provisional user ID in the unmerge flow and asynchronous relationship transfer. An ordinary OAuth revocation alone is insufficient to infer a new provisional identity. [OAuth unlink guidance](https://docs.discord.com/developers/discord-social-sdk/development-guides/unlinking-accounts#always-revoke-tokens-when-unlinking) · [Unmerge data migration](https://docs.discord.com/developers/discord-social-sdk/development-guides/provisional-accounts/unmerging-accounts#data-migration-during-unmerging)
- An auth acknowledgement is scoped to its endpoint. Discord's references do not specify a relationship migration completion signal or timing guarantee. The temporary-ban exception describes the graph outcome and does not add a method to identify bans. [Out-of-band unmerge](https://docs.discord.com/developers/discord-social-sdk/development-guides/provisional-accounts/unmerging-accounts#out-of-band-unmerge) · [Revocation response semantics](https://datatracker.ietf.org/doc/html/rfc7009#section-2.2)
