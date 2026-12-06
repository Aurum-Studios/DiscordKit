<!-- copyright:begin
File: Docs/Tasks/DKIT-6/20261206T142235Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-6 evidence

## Acceptance coverage at the base

| ID | Verified baseline observation | Remaining evidence |
| --- | --- | --- |
| AC-01 | The façade calls the public form/no-secret factories. No Basic method can be selected through the public OAuth API. | Additive selector and existing signatures, exact legacy form requests. |
| AC-02 | The common form builder inserts ID and optional secret. Endpoint reserves Authorization and Proxy-Authorization and uses a fixed origin. | One method per request, Basic wire bytes and size limits, conflict and ambient credential tests. |
| AC-03 | A validated code carries client identity, exact redirect and S256. Existing no-secret refresh sends client ID while client credentials rejects that mode. Current guide language overstates the portal requirement for redirect code exchange. | Document the upstream distinction and exercise all three grants through the façade. |
| AC-04 | Both revocations use a shared form path and bounded acknowledgement. The revocation metadata and HTTP example independently support Basic. | Check both token hints, allowed acknowledgement variants and all retained wire modes. Live HTTP public-client eligibility remains unverified. |
| AC-05 | Endpoint diagnostics are redacted. The façade maps OAuth errors without the server description and calls the existing unsafe REST execution path. Baseline fixtures cover transport uncertainty, cancellation and bounded 429. | Prove Basic redaction, preserved retry behavior, admission accounting and no fallback. |
| AC-06 | Existing DocC and parity rows identify the pre-Basic contract. DKIT-12 preserved the granted-scope contract and has its own fixtures. | Updated docs and parity, API compatibility, exact-candidate test results and independent review. |

## Planning checks

Checks ran on December 6, 2026 UTC from the verified base or as indicated.

| Check | Observation |
| --- | --- |
| `git ls-remote --symref origin HEAD refs/heads/main` | Advertised default `main` and exact tip `9abd9d2ee0aba8458e93eba67465ac93e869c185` agreed with local references. |
| Git status, worktree registration, ref inventory, issue records and active workspace ownership | Clean standard checkout, no existing DKIT-6 run or prior phase ref, and one DKIT-6 planning writer. Other active DiscordKit chats use different keys. |
| Source, caller and fixture inspection | Read standard redirect, refresh, client-credentials and revocation paths, the shared HTTP request pipeline and independent Activity/device/partner call sites. Read the grant, error, rate/cancellation and redaction fixtures. |
| `git diff --stat 2ecbd4e HEAD -- Sources/DiscordOAuth Sources/DiscordHTTP Sources/DiscordCore Sources/DiscordTransport Tests/DiscordOAuthTests Package.swift Package.resolved` | Empty on the planning base. [DKIT-12 evidence](../../DKIT-12/20261206T070232Z/EVIDENCE.md) records 53 passing selected Swift cases on the earlier candidate and a 2,732-case full Swift Testing run with one opt-in skip. Those are prior results. |
| Discord OAuth reference, both discovery responses and the pinned upstream diff | Verified the grant-specific conditions, separate revocation advertisement, Basic example and S256. See [source links in the plan](../../../Plans/DKIT-6.md#problem-and-baseline). No authenticated endpoint requests were made. |
| `PYTHONDONTWRITEBYTECODE=1 python3 Scripts/youtrack_knowledge_base.py verify --root .` | Passed on the pinned base. Verified 30 guide sources and 36 pages with zero link warnings. |
| Toolchain and disk observation | Apple Swift 6.4.2, Xcode 27.2 (27B52), macOS arm64, Python 3.14.0. The filesystem had about 315 GiB free. An observed shared SwiftPM cache was about 213 MiB. No owned compiler, restore or DocC process started. |
| Exact-base product execution and rendered DocC | Pending implementation validation. Concurrent host compiler activity was visible and this planning pass used source inspection and prior receipts for product behavior. |

The final plan diff, link checks, copyright and tracker read-back are recorded
in the Git-common plan handoff after the resulting plan SHA is known. Independent
review and candidate validation are pending. The plan ref preserves all run records
while the approval gate is open.

## Phase 1 implementation checks

At the Phase 1 code and fixture checkpoint, the native root Swift build passed
and the focused run completed **89 tests in nine suites**. The compiler
identified a missing availability annotation in a new test helper on the first
attempt. The corrected fixture compiled, and the full focused selection passed.
The product sources were unchanged between these two fixture builds.

- The scripted façade matrix covers legacy form default, explicit form, Basic
  and no-secret execution with both ambient REST credential categories. It
  verifies exact wire methods, path, form and header placement, S256 and merge
  fields, both revocation hints and all supported acknowledgement variants.
- Focused validation covers pre-send conflicts and field limits, including the
  largest representable Basic value within the local header budget and the
  first value over it. The HTTP suite verifies the reserved header boundary and
  metadata accounting. Redaction, 429, cancellation, deadline and ambiguity
  fixtures passed with Basic using the existing REST pipeline.
- The Basic DocC example type-checked against the built modules.
  The OAuth catalog checks matched 39 type pages and 187 member links against
  an emitted Swift symbol graph. Copyright and scoped diff checks passed.

Commands used Apple Swift 6.4.2 on macOS arm64 with pinned dependencies,
native SwiftPM, disabled prebuilts and sandbox, and two compiler jobs. The
focused tests ran with the suites in the plan and `--no-parallel`. Raw logs
and the exact staged tree receipt are preserved in Git-common task storage.

## Candidate validation and review coverage

The approved base is `9abd9d2ee0aba8458e93eba67465ac93e869c185`. The
full Swift run reused test binaries compiled from the Phase 1 inputs at
`14257c7968d732298046fe5b8572306802d5e188`. The source-and-guide revision
`a3525d8bd711ed4dad975a165571dc7758ab1eb1` retained identical Swift sources,
tests, package manifests and pins. It passed a fresh root build and the
focused selection again. The review checkpoint adds evidence and verification
Markdown. The Git-common handoff identifies its exact SHA and verifies
the complete intervening diff.

| Acceptance | Checked behavior |
| --- | --- |
| AC-01 | Legacy form calls and explicit Basic/post variants passed the matrix. Fresh affected-module comparison against the approved base found nine added OAuth declarations and zero changed or removed declarations. The full base comparison agreed. |
| AC-02 | Exact header and body multiplicity, the RFC encoding fixture, 24 KiB encoded-header cap, fixed origin, absence of ambient bot/bearer authentication and rejected conflicts passed. |
| AC-03 | The redirect-bound code and verifier, no-secret refresh shape and forbidden no-secret client credentials passed. Adoption docs specify the portal requirement for refresh. |
| AC-04 | Both revocation hints passed Basic, legacy and explicit form, and client-ID-only requests. Fixtures retained the empty, empty-object and 204 acknowledgement variants. Public HTTP eligibility remains a live-provider question. |
| AC-05 | Redaction, known rejection, finite 429 retry with the same method, pre-send cancellation, deadline and submitted uncertainty passed through the normal REST pipeline. |
| AC-06 | Updated API, adoption and parity documentation passed inventory, generation, callable audit, example compilation, curated guide links and strict DocC conversion. The rendered guide and OAuth API topic links were inspected. |

| Validation | Result on macOS 27.2.1 arm64, Apple Swift 6.4.2, Xcode 27.2 (27B52) |
| --- | --- |
| Pinned root Swift build and focused tests | Passed with the native SwiftPM build system, disabled prebuilts and sandbox, and two compiler jobs. The focused filter reported 89 tests, nine suites and 77 logged parameterized cases. |
| Pinned full Swift Testing execution | Reported 2,745 tests across 342 suites. One opt-in MLS++ interoperability case skipped because its external executable was unavailable. |
| Adoption example and snippet | Pinned OAuthApp build passed. Both Basic examples and the typed legacy factory reference type-checked. |
| API and isolation | All six maintained root API comparisons passed at candidate version 0.20.0. Both authoring packages matched their 0.15.0 API baselines. Fresh DiscordHTTP and DiscordOAuth base graphs matched the full, exact-base snapshot retained from DKIT-3, with identical platform and Swift version. The package graph and isolation audit passed. |
| Generated parity and callable checks | Inventory validated 18,269 entries and 297 sources with zero unclassified discovery IDs. Generation verified five exact artifacts, parity verified 956 reviewed definitions and the callable audit found zero missing comments in 10,774 declarations. Maintenance verification accepted December 6 with a December 13 UTC next-review date. |
| Documentation | 32 copied example listings and 36 curated guide pages verified. Strict DocC merged all 36 product modules from validated current-candidate graphs. Inspected two client initializers, five descriptor overloads, two method choices, the authentication reference, the token guide and the umbrella guide. |
| Repository | Python CI retry passed all 705 reported tests with eight skips. The preceding attempt intermittently reported macOS `PermissionError` from `os.killpg` in the unchanged Linux runtime helper test. The earlier full attempt passed and the isolated test passed 12 attempts on the pinned base. Browser bridge passed all 38 tests. Scoped link checks verified 149 repository links and 14 heading fragments before the evidence checkpoint. |

The first complete DocC command waited on the root SwiftPM test lock and timed
out while obtaining the binary path. Direct extraction from the successful
root build produced all 33 root product graphs. Each authoring package emitted
all its product graphs before SwiftPM failed to load its synthesized test
wrapper. With the complete 36 product modules validated, the standard
`build_documentation_site.py --archive-only --skip-symbol-graphs --jobs 1`
path passed with strict diagnostics. The Git-common checks directory retains
compiler, graph, archive, navigation, API and retry receipts.

The local curated guide verifier reported no link warnings at the committed
source-and-guide revision. Task publishing is pending a verified managed
Project History receipt. Hosted platform certification and live Discord
eligibility remain outside this local review handoff.

## Repair after independent review

The rejected candidate `5487ecc6d8f56e801355dbfe16951812f32f6521` and
approved base `9abd9d2ee0aba8458e93eba67465ac93e869c185` remain in the
same lineage. Git-common storage retains the independent review receipt
`independent-review-5487ecc6d8f5.md` and the focused repair check logs in
`rework-5487ecc6d8f5/`. The receipt SHA-256 remains
`9a7274a1eab2012169c0f898841f434e3e66c8c44130231afa4fcccdda99f989`.

| Finding | Repair and validation |
| --- | --- |
| P2 · AC-01 source compatibility | Added the named `OAuthClient.confidential(rest:authentication:method:)` factory and distinctly named direct endpoint factories. A regular-import consumer regression infers the old refresh, client-credentials and initializer references, and executes the legacy form path. All five named descriptors passed their Basic wire fixture. The approved-base public API comparison reports nine additions and zero changed or removed declarations. |
| P3 · AC-02 Basic encoding | The Basic-specific form component escapes tilde as `%7E` and retains literal asterisk before Base64. Wire fixtures distinguish these from the legacy and explicit post body bytes `~` and `%2A` and retain raw, form and Base64 redaction checks. |
| P3 · AC-06 admission documentation | REST API and guide docs now describe egress-global selection for a globally limited descriptor using ambient `.none` with a configured outbound-IP identity, including descriptor-owned Basic. Existing egress-focused suites passed. |

The native Swift 6.4.2 macOS arm64 root build and affected selection passed.
The focus filter exercised **102 tests across 12 suites**, including the
consumer fixture, the direct endpoint factory fixture, the earlier grant and
revocation table, submission behavior and egress-global suites. The pinned
OAuthApp build and both Basic sample type-checks passed. The historical
full-package run above belongs to the rejected code checkpoint.

The repaired root symbol graphs passed all six maintained release API
comparisons. Strict DocC converted and merged all 33 root product modules.
Rendered navigation resolved the single original initializer, the new client
factory and all five named endpoint factories. The OAuth and egress-guide
pages were checked. Inventory, generation and parity passed with five exact
generated artifacts and 956 reviewed definitions. The documentation audit
found zero missing comments across 10,778 callable declarations. Example
listing, release-maintenance, link and copyright checks passed.

The exact commit, final focused rerun, tracker read-back and fresh review
request are recorded in the Git-common rework handoff. Independent review,
hosted qualification and live Discord qualification remain pending.

## Accepted implementation review

The independent receipt for `8171ebfe7ff87e9f274c0910ea948b56e8f12ab4`
records a pass against `9abd9d2ee0aba8458e93eba67465ac93e869c185` and closes
all three findings. Its SHA-256 is
`77002627fde1dd9570837ea0272d24297ad215efbe0d15ca368a2f9041e6bc94`.
The independent macOS arm64 Swift 6.4.2 serial run reported 2,747 tests
in 343 suites with one opt-in MLS++ interoperability skip. The earlier
concurrent attempt reported 62 issues, including deadline failures.
The same SHA passed 102 focused Swift tests in 12 suites, the root and
OAuthApp builds, strict root DocC, and the approved-base API comparison.
The Python CI helpers reported 705 tests with eight skips. All 38 browser
bridge tests passed. [Independent review](../../../Reviews/DKIT-6.md)

## Documentation validation

This checkpoint identifies the Basic and POST encoding rules separately,
clarifies when OAuth and REST errors apply, and aligns the declaration
contracts, example guidance, and release note. On macOS arm64 and Swift
6.4.2, the current OAuthApp built, both Basic snippets type-checked and
32 tutorial listings matched the executable examples. The local Markdown
check verified 45 relative links and six heading fragments. The source
audit found zero missing comments across 10,778 callable declarations.

SwiftPM emitted the public library graphs before reporting an error on the
synthesized `DiscordKitPackageTests` module. The 35 public graph files
were checked against all 33 declared root library modules before running
the strict DocC build. The build merged all 33 root modules. The rendered
OAuth client, authentication, method, endpoint and guide pages resolved the
affected symbol and cross-reference links.

The accepted product tests apply to the documentation descendant after
checking the complete intervening diff. The Swift changes are declaration
comments. Executable examples, tests and dependency inputs retain the
accepted content. The final review and readiness receipts bind the sealed
commit and recorded base to the documentation results under
`documentation-checks/` in the Git-common run storage.
