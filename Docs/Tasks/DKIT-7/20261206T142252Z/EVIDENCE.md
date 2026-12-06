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

## Phase 2 · Candidate validation

The product and documentation input revision is
`6326ef78cf73cd1d1db12ae7d7b74faff406c5ea`. Its base is
`9abd9d2ee0aba8458e93eba67465ac93e869c185`. The full
package, compiler API and DocC checks ran on macOS 27.2.1 arm64 with Swift
6.4.2 and Xcode 27.2 (27B52). The final review checkpoint adds the verification
summary and task receipts. It leaves all tested product, DocC catalog, parity,
and build inputs identical. The review handoff records its exact SHA and
post-seal verification.

| Gate | Command and observed result |
| --- | --- |
| Root build and Swift tests | `swift build --jobs 4 --force-resolved-versions`, the focused Phase 1 command and `swift test --jobs 4 --force-resolved-versions --parallel --num-workers 3` passed. The focused run reported 35 tests in four suites. The full run reported 2,744 tests across 342 suites with one opt-in MLS++ interoperability test skipped. Existing compiler deprecation and unnecessary-effect warnings were visible on the baseline. |
| Parity and generation | `swift run --jobs 2 --package-path Tools/DiscordKitTools DiscordKitTools` with `inventory validate`, `generate --check` and `parity check`, each with `--repository .`, passed on the current UTC audit date. All five generated artifacts were byte-identical to their committed content. |
| CI helpers, browser and examples | `python3 -m unittest discover -s Tools/ci` completed 705 tests with eight skipped. `node --test Browser/DiscordActivityBridge/*.test.mjs` passed 38 tests. `python3 Tools/ci/documentation_examples.py` verified 32 listings. |
| DocC and Markdown | `python3 Tools/ci/build_documentation_site.py --archive-only --skip-symbol-graphs --jobs 3` merged all 36 public module archives with strict diagnostics. Verified nine rendered guide or symbol pages and their links in Models, HTTP and Social. Markdown verification checked 65 local links and fragments from 13 changed pages before this evidence checkpoint. Copyright verification and `git diff --check` passed. |
| Public source API | The 0.20.0 snapshot emitted from 35 compiler graphs for 33 public library modules is byte-identical to the exact approved base's snapshot under the same toolchain and architecture. Both snapshots have SHA-256 `b955f18bf4ee0c8c7f9b38341d85cac128a377bf290865a8e309216796b1c4b8`. `api_baseline.py check` against 0.19.0 passed with the same pre-1.0 comparison as the approved base. |
| Knowledge Base inputs | `python3 Scripts/youtrack_knowledge_base.py verify --root . --revision` passed at the tested revision, with zero link warnings. Remote task publication remains pending the managed Project History receipt and issue audience verification. |

The native graph exporter could not load the generated PackageTests wrapper
for each authoring package. For each package the only exporter error concerned
that wrapper. The established library-graph normalization validated the
compiler-produced graph for every public product and supplied those graphs
to the site builder. The root library graphs were extracted from the
candidate's completed Swift build. Strict curation, conversion and render
checks passed for all three packages.

## Acceptance at implementation handoff

| ID | Evidence |
| --- | --- |
| DKIT-7-AC1 | Model declaration comments and both HTTP and Social lookup guides explain required wire presence, optional provider disambiguation and legacy omission. Rendered navigation reached both HTTP lookups, both Social lookups, both deletion callables and `ApplicationIdentity.userID`. |
| DKIT-7-AC2 | `typedLookupResults` passed for both descriptors with ordered current and legacy records, a full-width Discord ID, omitted and present provider IDs, and empty versus malformed wrappers. |
| DKIT-7-AC3 | Model and both typed descriptor tests rejected null, numeric JSON, an empty or nondecimal string and overflow, including a malformed member after a valid row. The scripted REST path returned the sanitized error through both Social methods. |
| DKIT-7-AC4 | The model and both typed and scripted Social/HTTP routes preserved legacy `.absent`. The numeric-looking external key and by-user request ID remained distinct from the response ID. The fixtures verified GET-only lookup and an explicitly invoked separate deletion POST. |
| DKIT-7-AC5 | The four reviewed parity records link named tests and current upstream provenance. The dated history retains the historical discovery pins and field memberships. The source API had zero changes versus the approved base. [Parity history](../../../Parity/changes/2026-12-06-application-identity-user-id.md) |

The sealed candidate is subject to independent review. Hosted and live
Discord qualification remain separate from these local checks.

## Documentation checkpoint

The [accepted implementation review](../../../Reviews/DKIT-7.md) identifies
the two wording findings. The documentation checkpoint adds the owning
application's bot and the selected or matched user's
`application_identities.write` grant to the lookup guidance, public
reference and external parity entry. It names `provider_issued_user_id`
for a digit-only external account ID. The changelog and parity history
reflect the clarified contract.

The affected native catalogs are DiscordHTTP and DiscordSocial. DiscordModels
provides the identity reference used alongside them. The source changes in
Swift are declaration comments. Decoder behavior, callable signatures, fixtures
and runnable examples carry forward from the accepted implementation revision.
The documentation and parity checks and the independent exact-commit review
are recorded after sealing in the local handoff for this run. The managed
Project History receipt remains a separate task article publication prerequisite.
