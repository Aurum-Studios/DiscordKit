<!-- copyright:begin
File: Docs/Tasks/DKIT-1/20261205T172741Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-1 evidence

MiniCarson's offline trusted Gateway fixture reproduced a missed callback deadline for the fifth interaction behind four held handlers. The approved SDK change preserves existing retention and response ownership and verifies the new option with injected peers.

## Candidate

- Base `ee3b9694207c71db2bc7d9cc4bde75126198d3cd`
- Approved scope commit `66ef20e574998f1f28482153a2aa32f3470a87b8`
- Tested source `9389a83d0da6ff3a3c2ab4d9f998b1317df52269`
- Environment macOS 27.2.1 arm64, Apple Swift 6.4.2, and version-pinned SwiftPM dependencies

## Acceptance evidence

| Criterion | Result |
| --- | --- |
| AC-1 · Compatible scheduling | The offline Gateway tests held the normal local slots or the host's shared slots, delivered one busy reply, and discarded a second eligible overflow while the refusal was in flight. The dispatcher test verified shared FIFO and retained-event backpressure. Legacy construction queued and later ran the fifth interaction. |
| AC-2 · Trusted callback | The injected Gateway and HTTP peers verified a private callback with mentions disabled and the original three-second deadline. Expired receipts made zero HTTP attempts. A 429, an ambiguous send, cancellation after submission, and expiry after submission each made at most one attempt. Autocomplete retained its normal response. Wrong-application and malformed events made no busy callback. Stop joined the in-flight callback and released ownership. |
| AC-3 · Validation and handoff | The Swift filter for the eight affected suites passed 54 tests. Strict conversion of the affected DiscordBotDSL catalog and inspection of its rendered hosting guide, recovery guide, API index, adapter, and policy/outcome references passed. Curation reported zero changes, the 32 documentation examples passed, and the curated Knowledge Base matched 28 sources and 34 pages with zero link warnings. |

The focused check used `swift test --disable-sandbox --no-parallel --jobs 8 --force-resolved-versions --filter 'GatewayBusyResponseTests|EventHandlerOverloadTests|BridgeTests|MC29GatewayTimingTests|MC29DispatcherTimingTests|EventHandlerTests|RuntimeIntervalDispatcherTests|RESTClientTests'`. The fixture build first exposed a Swift Testing availability annotation error, which was corrected with the repository's per-test annotations. A later run caught expiry after submission being misclassified. The tested revision preserves uncertainty and clamps the callback transport to the original deadline.

## Full package check

`swift test --skip-build --disable-sandbox --no-parallel --jobs 8 --force-resolved-versions` ran 2,723 tests with one failure in `DiscordNIOTransportTests.HTTPAdapterTests.requestValidation`. The `hostNUL` case returned `.connectionFailed` where the fixture expects `.invalidRequest`. The exact base reproduced the same failure with `swift test --disable-sandbox --no-parallel --jobs 8 --force-resolved-versions --filter 'HTTPAdapterTests.requestValidation'`. The test, the host validator and its transitive dependencies are unchanged by DKIT-1. The repository-wide macOS run remains non-green.

## Independent-review repair

Independent review of `13f3791cebdce14c4e99ec54b5d3dac5bf7eab87` found two gaps in AC-2. The repaired code is tested at `b3265336207dce7b64e4b656e5eea8f9d9556353` using the same macOS arm64 toolchain and resolved dependencies.

| Finding | Regression check |
| --- | --- |
| Stop or expiry while waiting for REST could report uncertain delivery with no HTTP attempt | A matching mutation-order reservation parked the busy callback before submission. Stop and original-receipt expiry each produced the corresponding disposition, zero HTTP attempts and fully joined ownership. The existing after-submission timeout and Stop cases continued to report uncertainty, and the 429 case still made one attempt. |
| Malformed user and message context menus could receive a busy reply | Both families rejected absent and literal-null target IDs and unexpected options without a callback. Valid user and message commands each received one private busy reply. Busy admission and normal preparation share the shape and target projection checks. |

The new fixture was also run against the prior review candidate as a test-only diff. Its Stop and expiry dispositions failed and all four missing-target or unexpected-options cases entered HTTP. Literal-null targets were already rejected during decoding. Both valid menus passed on the prior candidate.

The repaired source passed 115 tests across 17 suites in the affected Gateway, REST, rate-admission, responder and command checks. The additional REST timing, response timing, cleanup, decode and command-family filters passed 63 tests across 10 suites. The three new parameterized regression tests passed all ten cases on each of three additional runs. The affected commands used version-pinned dependencies, eight build jobs and serialized Swift Testing.

Strict DiscordBotDSL DocC conversion, rendered hosting and overload reference inspection, curation, all 32 documentation examples, curated Knowledge Base verification, copyright and `git diff --check` passed. The full package result above belongs to the earlier source. The repair reran the affected checks.

Review is against the exact handoff commit. Its diff from the tested repair source contains Markdown receipts only. Hosted certification, Linux execution, live Discord, release and MiniCarson dependency adoption remain pending.
