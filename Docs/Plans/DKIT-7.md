<!-- copyright:begin
File: Docs/Plans/DKIT-7.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-7 · Align Application Identity user IDs with the documented lookup contract

## Identity and approval

| Item | Verified value |
| --- | --- |
| Issue | [DKIT-7](https://issues.aurum-studios.com/issue/DKIT-7), DiscordKit project. Scope read from the issue revision updated at 02:04:06 CST on December 6, 2026. The issue relates to [DKIT-12](https://issues.aurum-studios.com/issue/DKIT-12). |
| Run and records | `20261206T142252Z` · [State](../Tasks/DKIT-7/20261206T142252Z/STATE.md) · [Evidence](../Tasks/DKIT-7/20261206T142252Z/EVIDENCE.md) |
| Base | `main` at `9abd9d2ee0aba8458e93eba67465ac93e869c185`, verified against the origin default and the local and tracking refs |
| Planning workspace | `plan/DKIT7` on relative path `plan/DKIT7` under the Git worktree root for this run. Workspace key `DKIT7`. |
| Approval | Pending explicit approval of the exact plan commit. Implementation starts from that commit on `impl/DKIT7` after the gate. |

## Upstream contract and current callers

Discord's Application Identity object requires a Discord snowflake `user_id`.
Both GET routes return an `identities` wrapper. Discord can omit `provider_id`
when absent or empty, and the provider-issued account ID is an opaque string.
The external-key lookup can resolve a Discord user ID from an explicit response
field. The upstream change adds the field to the object table and does not
establish when the service began emitting it. [Discord resource](https://docs.discord.com/developers/resources/application-identity-profile#application-identity-object) · [Upstream change](https://github.com/discord/discord-api-docs/commit/6b99f0fe91fb1f4fa83e78b7d81bc0e42120730a) · [Reviewed source refresh](../Parity/reviewed-source-refresh-2026-12-06.json)

- [ApplicationIdentity and ApplicationIdentityList](../../Sources/DiscordModels/ApplicationIdentityProfile.swift) already project
  the same finite JSON tree. A present valid string becomes `.value(UserID)`.
  An omitted `user_id` or `provider_id` becomes `.absent`. Explicit null,
  the wrong JSON type, and malformed supplied snowflakes fail with
  `DiscordError.transport(.invalidResponse)`. An empty array succeeds,
  entries preserve order, and a malformed member fails the entire result.
  A supplied empty `provider_id` string is currently preserved as a value.
  [Resource field projection](../../Sources/DiscordModels/HTTPResources.swift) · [Snowflake parser](../../Sources/DiscordCore/Snowflake.swift)
- [Both HTTP descriptors](../../Sources/DiscordHTTP/Resources/ApplicationIdentityEndpoints.swift)
  pass the response body to `ApplicationIdentityList`. `byUser` uses its
  target ID only to construct the request. `byExternal` uses the external
  tuple and optional provider query. Both are bot-authenticated GETs.
  [REST execution](../../Sources/DiscordHTTP/RESTClient.swift) uses that
  decoder and normalizes decoder failures to the existing invalid-response error.
- [SocialHTTPApplicationProvider](../../Sources/DiscordSocial/SocialHTTPProvider.swift)
  executes those same descriptors and returns the list directly. In-tree
  consumers use lookup results as response data. The separately invoked
  `deleteIdentity` requires a caller-selected Discord user ID and exact
  external identity key. Discord applies the bot/application and user
  authorization checks on the write.
- The [model tests](../../Tests/DiscordModelsTests/ApplicationIdentityProfileTests.swift)
  cover the full-width snowflake, omission, overflow and empty list.
  [HTTP descriptor](../../Tests/DiscordHTTPTests/ApplicationIdentityEndpointTests.swift)
  and [scripted HTTP](../../Tests/DiscordHTTPTests/ApplicationIdentityIntegrationTests.swift)
  tests exercise decoding through a byte-returning wrapper and leave the
  typed lookup projection unasserted. The
  [Social provider test](../../Tests/DiscordSocialTests/SocialHTTPProviderTests.swift)
  currently returns empty lists in both lookups before a separate explicit delete.
  The model, endpoint, Social provider and model-test files match the
  issue-cited `a63def8` at the verified base.

## Acceptance criteria

| ID | Observable outcome and evidence |
| --- | --- |
| DKIT-7-AC1 | The model, HTTP and Social declaration comments and lookup guides state that Discord requires a Discord snowflake in `user_id` for each lookup result and may omit `provider_id`. They describe decoding legacy omission as `.absent` and distinguish the provider-issued string from the Discord ID. Render and inspect all three affected DocC modules. |
| DKIT-7-AC2 | Typed fixtures exercise `byUser` and `byExternal` with a valid full-width snowflake, an absent optional `provider_id`, and an empty result. A present provider ID and an opaque provider-issued ID are preserved verbatim. Verify the returned list order and the distinction between an empty array and a malformed wrapper. |
| DKIT-7-AC3 | The model and both HTTP lookup variants reject an explicit null, a JSON number, an empty or nondecimal string, and an overflowing decimal string as invalid responses. A fixture with a valid member followed by a malformed member fails the whole response. |
| DKIT-7-AC4 | Older records missing `user_id` decode to `.absent` through the model and both typed lookups, including a decimal-looking provider-issued ID. The by-user request's selected `UserID` is never used to fill the omission. Scripted Social fixtures through both public lookup methods verify projection and GET-only execution before the explicit deletion regression. Deletion continues to require explicit inputs and Discord authorization. |
| DKIT-7-AC5 | Reviewed parity entries and dated history cite the current written contract and actual named tests, retaining historical source identities. Public signatures, decoder semantics and request authorization stay source-compatible. Verify the candidate's compiler API inventory against the base and retain the standard release-baseline result. |

## Ordered phases

### Phase 1 · Lock the compatibility behavior at the lookup entry points

Prerequisite: approve the exact plan SHA and start `impl/DKIT7` from it.
Confirm the pinned base and run the focused baseline on that lineage before
changing the fixtures. Preserve the [Swift profile](../Languages/swift.md)
and existing SwiftPM 6.4 pins, Swift Testing, and injected test support.
Use one writable build root for the phase and keep the cases offline.

- Update the type, property and initializer documentation in
  [the model](../../Sources/DiscordModels/ApplicationIdentityProfile.swift).
  Document required modern wire presence, legacy omission, and invalid-present
  failure. Update the two lookup callables in [HTTP](../../Sources/DiscordHTTP/Resources/ApplicationIdentityEndpoints.swift)
  and the two lookup methods in [Social](../../Sources/DiscordSocial/SocialHTTPProvider.swift).
  Preserve the shared decoder, REST policies and the deletion API.
- Expand the existing model and typed HTTP suites for AC2–AC4 with the fixture
  matrix above. Use distinct sentinel request, wire and provider values, with
  leading zeroes in at least one provider-issued ID. Use the typed descriptors
  directly so the fixtures assert the projected value. Keep the separate route,
  query, auth and body coverage in the existing catalog tests.
- Exercise both Social lookup methods using the existing scripted transport,
  clock and REST client. Use a current and a legacy row, assert the returned
  fields and request execution count, and verify exact GET request shape and
  zero write requests before the explicit deletion call. Cover malformed
  response normalization in the scripted layer and keep coordinator cleanup
  deterministic. Document every new test and helper.
- Validate with `swift test --force-resolved-versions --filter 'ApplicationIdentity(Profile|Endpoint|Integration)Tests|SocialHTTPProviderTests'`
  and `git diff --check`. Confirm AC2–AC4 on the actual fixtures and source
  comment coverage for AC1. Exit when the focused suites pass and the scoped
  model, HTTP and Social declaration comments and fixtures form one coherent commit.

### Phase 2 · Document lookup use and seal the evidence

Prerequisite: Phase 1 is committed and all its named tests are available for
parity evidence references.

- Update [SocialGame.md](../SocialGame.md), the application-provider section
  of [Social.md](../Social.md), the hand-authored [HTTP guide](../../Sources/DiscordHTTP/DiscordHTTP.docc/Guides/WebhooksCommerceAndLobbies.md)
  and [Social provider guide](../../Sources/DiscordSocial/DiscordSocial.docc/Guides/ConsentAndProviders.md).
  Show how the external lookup reads a present Discord ID and how callers
  handle `.absent`. Explain the separate explicit deletion and consent
  contract. The Model, HTTP and Social symbol-topic indexes are generated.
  Verify the updated declaration prose renders on their linked reference pages.
- Update the affected `ApplicationIdentity`, `ApplicationIdentityList`,
  `byUser` and `byExternal` entries in [reviewed-v1.json](../Parity/reviewed-v1.json)
  with behavior, limitations and named executable evidence. Reference the
  current [upstream review record](../Release/sources/2026-12-06-upstream-review.json)
  and reviewed-source refresh. The historical discovery table lacks the
  response field. Keep its pins and memberships, and keep unrelated
  `user_id` path-parameter entries separate. Add a dated change note and
  [history](../Parity/history.json) entry. Regenerate only affected tracked
  reports with `swift run --package-path Tools/DiscordKitTools DiscordKitTools generate --write --repository .`.
  Update [Changelog-Draft.md](../Changelog-Draft.md), [Verification.md](../Verification.md)
  and run evidence with the observed scope.
- Rerun the focused suites, then run `swift build --force-resolved-versions`
  and `swift test --force-resolved-versions`. Run `inventory validate`,
  `generate --check` and `parity check` using
  `swift run --package-path Tools/DiscordKitTools DiscordKitTools <command> --repository .`.
  Run `python3 -m unittest discover -s Tools/ci`,
  `node --test Browser/DiscordActivityBridge/*.test.mjs`,
  `python3 Tools/ci/documentation_examples.py`,
  `python3 Tools/ci/build_documentation_site.py --archive-only`,
  `python3 Scripts/youtrack_knowledge_base.py verify --root .` and
  `git diff --check`. Check touched local links and anchors, including
  rendered symbol links, and inspect the archive's Model, HTTP and Social
  navigation and lookup guidance. Record any baseline failures separately.
- Follow [release API validation](../ReleaseTooling.md#source-api-baselines).
  Reuse compatible compiler symbol graphs to compare the affected modules'
  API signatures on base and candidate with the same toolchain and target.
  Run the standard root compatibility check for the 0.20.0 candidate against
  its reviewed 0.19.0 baseline. Preserve published baselines and distinguish
  pre-existing release drift from DKIT-7 changes.
- Exit after AC1–AC5 are traced to exact-candidate checks, the documentation
  and evidence commit is sealed, and the candidate is ready for independent
  review. Record hosted qualification separately if later authorized.

## Compatibility and operations

Retain `ApplicationIdentity.userID: Field<UserID>` and the established
`UserID` string decoder. Modern payloads project the supplied value, malformed
supplied values fail, and legacy omission stays `.absent`. Keep zero and
leading-zero handling under the existing shared parser rules. A strict
required-field decoder or non-optional Swift property would reject older
payloads or disrupt callers, so this plan limits production changes to contract
documentation. Exact external strings and raw-field retention remain available.

A lookup result can supply tuple data for a caller's separately authorized
delete operation. The implementation scope is lookup declaration comments,
fixtures, guides and parity evidence. This update requires no data migration.
A source rollback reverts the scoped test and documentation commits. The planned fixtures establish offline behavior.
Live Discord, device/platform qualification, publishing and integration
have their own authorization and evidence gates.

## Disk and cache budget

Planning used a single record checkout and a short Swift interpreter probe
with no SwiftPM build tree. The host reported 315 GiB available on the worktree
volume. Before implementation, the coordinator must measure known shared
caches and active workloads against the repository's 20 GiB aggregate budget,
16 GiB review threshold and 10 GiB free-space reserve. Estimate the peak for
one reused package build/output root, parity tooling and the DocC archive
before allocating them. The combined usage was not measured during planning.
Use compatible shared dependency caches with normal locking, keep mutable
output phase-owned and serialize heavy checks when capacity is uncertain.
Suspend a job if it cannot fit and record the command and constraint. Retain
compact evidence and release owned disposable outputs at handoff.
[Cache policy](../Dependencies.md#cache-budgets-and-cleanup)
