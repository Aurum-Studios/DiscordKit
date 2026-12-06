<!-- copyright:begin
File: Docs/Tasks/DKIT-7/20261206T142252Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-7 · Planning evidence

## Baseline checks

| Check | Result |
| --- | --- |
| Scope and revision | YouTrack MCP returned DKIT-7 in project DKIT with no comments and one related issue, DKIT-12. DKIT-12 is Done. The Discord resource and upstream documentation change confirm the required response field and optional provider disambiguator. |
| Git and ownership | `git ls-remote --symref origin HEAD refs/heads/main` returned default main at `9abd9d2ee0aba8458e93eba67465ac93e869c185`. The standard checkout and tracking ref matched. The local ref, worktree, history, receipt and active-chat inventory found no existing DKIT-7 run. |
| Caller trace | Read the model, shared field decoder, typed endpoint descriptors, REST client, Social provider and corresponding fixture suites at the base. `git diff --stat a63def8..HEAD` scoped to the model, endpoints, Social provider and model tests was empty. See [the plan](../../../Plans/DKIT-7.md#upstream-contract-and-current-callers) for paths and gaps. |
| Snowflake probe | Passed December 6, 2026 UTC on macOS 27.2.1 arm64, Apple Swift 6.4.2, Xcode 27.2 (27B52). Piped `git show HEAD:Sources/DiscordCore/Snowflake.swift` and a short `JSONDecoder` assertion program to `swift -`. Three supplied strings were accepted (`UInt64.max`, `"00042"`, `"0"`), and ten invalid values were rejected (null, number, Boolean, array, empty, nondecimal, plus-prefixed, space-prefixed, non-ASCII digits and overflow). This probe covers the checked-in `UserID` decoder. |
| Plan artifacts | Staged review checked 44 local Markdown targets and fragments, the five matched acceptance rows, copyright coverage, the five owned paths and whitespace. The local Knowledge Base configuration and curated guide inputs also verified at the base. |
| Product and documentation suites | Deferred to the approved implementation. End-to-end baseline behaviors were traced in source and existing fixtures. Package test execution, rendered DocC, generated parity and hosted or live qualification remain pending. |

## Acceptance coverage at planning

| Acceptance | Evidence and remaining work |
| --- | --- |
| DKIT-7-AC1 | Verified written source and inspected declaration/guide gaps. Amend and inspect built documentation in the approved phases. |
| DKIT-7-AC2 | The model suite already exercises a full-width ID and empty list. Both typed HTTP projections need assertions on the returned values. |
| DKIT-7-AC3 | The primitive probe verifies invalid present ID categories and source inspection establishes whole-list projection. Add typed model and endpoint fixture assertions. |
| DKIT-7-AC4 | Source trace shows legacy omission and lookup/deletion separation. Add cases with distinct route and provider IDs and verify both Social GETs against scripted transport. |
| DKIT-7-AC5 | Identified the reviewed rows and pinned provenance. Parity generation and compiler API comparison follow implementation. |

## Gate receipts and preservation

The committed plan and task records are the approval inputs. The coordinator
records the exact SHA, tracker read-back, clean-scope checks and workspace
disposition in the surviving local handoff after the commit. Independent
review, delivery evidence and placement in the project Knowledge Base follow
their later approval gates.

## Phase 1 · Lookup contract and fixtures

The focused baseline at the approved plan SHA passed 31 tests in four
suites on macOS 27.2.1 arm64, Swift 6.4.2 and Xcode 27.2 (27B52).
The same command passed 35 tests in four suites with the Phase 1 source
and fixtures. Both runs used:

```sh
swift test --jobs 4 --force-resolved-versions --filter 'ApplicationIdentity(Profile|Endpoint|Integration)Tests|SocialHTTPProviderTests'
```

`typedLookupResults` checks ordered results with full-width Discord IDs,
optional provider IDs, legacy omission and empty lists (DKIT-7-AC2 and
AC4). `malformedLookupUserIDs` and `malformedTypedLookupUserIDs` cover
five invalid values each and reject a malformed member following a valid
row (AC3). `applicationIdentityLookups` passes both paths through the
scripted REST client and checks typed current and legacy results,
sanitized response errors, exact bot-authenticated GETs and finished
coordinator work. `applicationIdentityOperations` verifies the request
count before invoking the isolated deletion POST (AC4).

The production diff in the three Swift files consists of declaration
comments. Its comparison after removing Swift documentation comment
lines was identical to the base. Documentation rendering and the API
comparison are Phase 2 gates (AC1 and AC5). Local focused logs are
retained with the handoff.
