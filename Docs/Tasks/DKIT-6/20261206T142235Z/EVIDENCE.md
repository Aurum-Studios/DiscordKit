<!-- copyright:begin
File: Docs/Tasks/DKIT-6/20261206T142235Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-6 planning evidence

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
