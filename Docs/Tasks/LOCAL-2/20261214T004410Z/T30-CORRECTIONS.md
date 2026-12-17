<!-- copyright:begin
File: Docs/Tasks/LOCAL-2/20261214T004410Z/T30-CORRECTIONS.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-2 T30 local correction register

This subordinate AC-V03 register preserves the eleven local corrections found
during final-candidate qualification. Its `T30-C01`–`T30-C11` labels are stable
within run `20261214T004410Z`; they do not change the 77 pinned finding IDs.
The prior product `71d7ec20b6edc1a5a9d3a10866f996feafcb7de2` and
preliminary C01–C11 input audit at `cf66a4304bc3c8c6b48e4a8c0b20e9b7609cdd88`
remain historical for those revisions. The current clean tested product is
`f00e67126fe79b3b2c5f63435ad5119b76e22777` (tree
`a06078c44869e0c0b0bdbc0913e456ced8f3be2e`). Its root and downstream
job receipts contain the ten test-owned correction controls, and the four
local documentation CLI checks passed for T30-C08. A private source-bound
precheck verified the historical red logs and current green method mapping;
its SHA-256 is `92502049894a79e77c77afdeb0f3b729ae7ce44222b35e97c9c71885de176eed`.
That precheck does not replace the strict correction audit. Earlier failed
attempts remain failed even when a focused later control passed. The strict
C01–C11 audit and candidate seal still require exact final documentation,
all-16 source-proof and receipt-index inputs.

Local candidate disposition: complete; exact tested SHA/tree are bound by the external correction audit receipt.

| ID | Correction and owning test | Corrective commit(s) | Current guide and exclusion |
| --- | --- | --- | --- |
| T30-C01 | The Voice test waited for read admission before the separate ready/Speaking effect. `VoiceSessionTests.mediaSinkWantsReleasesOneWriteReservation` now waits for `.ready`. | `f6161cd1f05ffbbb4e1bfaa9b1f74bb7b198d0da` | `Docs/Verification.md`; fixture-only, no new Voice product claim. |
| T30-C02 | The candidate-seal unittest fixture treated its generated Python bytecode as source dirt. `test_release_check.test_complete_candidate_fixture_and_non_test_receipt` now excludes only that fixture bytecode. | `f64a6d2b8c68da85e2908b36bd7bdd4258cd87fa` | `Docs/Release/README.md`; no local check excluded. |
| T30-C03 | Voice timing measured a socket read before secure readiness. `VoiceLifecycleTimingTests.completePopulationsAndCleanup` observes the completed ready phase and media pipeline. | `c8622569add3720f4a2d765d0fb35fd835a2e9b7` | `Tools/DiscordKitLoadTests/README.md`; live Voice and device claims remain unverified. |
| T30-C04 | HTTP policy timing misclassified a pregranted operation revoked by a complete shared 429. `HTTPPolicyRunnerTests.mixedWorkloadAndCleanup` accounts for `reservationExpired` as a refusal. | `c8622569add3720f4a2d765d0fb35fd835a2e9b7` | `Tools/DiscordKitLoadTests/README.md`; a refusal still disqualifies the all-success baseline. |
| T30-C05 | Native local peer shutdown had an unbounded process wait and could omit physical metrics. `LocalPeerShutdownTests.termResistantChildIsStoppedButRejected` exercises bounded forced cleanup without qualifying it. | `c8622569add3720f4a2d765d0fb35fd835a2e9b7` | `Tools/DiscordKitLoadTests/README.md`; scripted adapters have no physical peer receipt. |
| T30-C06 | Generated TeamCity release settings needed exact same-chain/API/DocC/Prepare/version/token/approval checks. `test_teamcity_release_wiring.test_one_field_wiring_mutations_are_rejected` runs 29 independent local mutations. | `02861b2d8eb37770cd21c0ba2a56554565e2b755`, `059a117e744d01df078b0b045f199f4e95f2e1a2`, `a7e6d7939d6dafd6d0a9c3310c2c12665202654e` | `Docs/CI.md`; fake labels do not provide nonpersonal certification or named human approval. |
| T30-C07 | The two generated-wiring test methods were not mandatory in the candidate policy. `test_release_check.test_generated_release_wiring_methods_are_required` withholds each from both pinned partitions. | `a91ddbaf160c746b19d7b270e7c01e1702380812` | `Docs/Release/README.md`; no mandatory local test excluded. |
| T30-C08 | The T30 documentation audit found eleven missing callable/accessor comments, while inventory/generate/parity still named a test split on December 13. Four typed documentation gates at the exact source must bind in the strict correction audit. | `4aceb3d45dfd63db5adfd92010915feb6d291994`. | `Docs/Documentation.md`; no local gate excluded. |
| T30-C09 | Default SwiftPM test listing cannot use `--skip-build` after only the normal `swift build`, which does not build test modules. `test_release_check.test_default_list_producer_rejects_stale_skip_build` rejects the obsolete producer argv and command independently. | `bc39928d84ad274168e3ffae2f51ee300e1fd040`. | `Docs/Testing.md`; no local test-discovery gate excluded. |
| T30-C10 | The schema-2 inventory could not represent a complete selected suite with declared skips without counting skips as passed. `test_release_check.test_disjoint_job_inventory_rejects_duplicate_or_omitted_tests` requires the exact selected, passed and skipped partition, source-bound structured Swift cases, a complete Python terminal and strict browser TAP summary. The root receipt helper applies only the two MLS exclusions to root Swift events while retaining the eight CI Python skips in their separate job. | `9e948a45b68a8328f689a316b6d5af7af8c51753`, `4efd5818fcd611501e0de3b2a3c3182323624d8d`, `89e29f8b25a2f34969e912d56a819c96a08e0a51`, `173addb65ccf64db3de852e3580b1f076e1859f5`, `19ba758d1564dc55f565886015253449c00269e9`. | `Docs/Testing.md`; two required MLS opt-in skips and eight nonrequired CI Python skips remain explicit exclusions, never passed tests. |
| T30-C11 | The two-case Voice playback fixture waited for a resumed socket read before its second media authorization reached READY; the socket-loss case exceeded the 60-second limit in the complete default root run. `VoiceSessionTests.pcmPlaybackSurvivesMediaReauthorization` now observes a registered authorization hold, proves no third datagram before release, waits for READY, advances bounded pacing and joins failure cleanup. | `4eea1d79f6765979919c3d59771be0b8086ad461`. | `Docs/Testing.md`; fixture timing repair only, with no device, live Voice or hosted qualification. |

## Evidence and remaining qualification

The initial default root attempt at `0fb8db14` failed the T30-C01 Voice fixture;
the first complete LoadTests package run at clean `f6161cd1` failed the T30-C03
and T30-C04 expectations. The earlier Tools Python run failed the T30-C02
fixture. The pinned T30-C03/T30-C04 LoadTests run also timed out a separate
case and ended with SwiftPM’s `Note: Some test targets reported failures:`
footer, while recording both exact owning-test failures. The correction audit
accepts this footer only with that pinned raw hash, nonzero exit and each
failed method marker; the predecessor remains failed. T30-C05 has no clean
pre-fix red specific to the unbounded wait;
its term-resistant negative case is a characterization on the corrected
runner. T30-C06 and T30-C07 have separate behavioral red local validation
logs from their isolated child worktrees. These observations are historical
inputs, not a substituted final product-tested SHA.

T30-C10 has a synthetic behavioral red against committed `8e38bae5` source:
three selected tests with one pass and two declared skips were rejected as
`candidateTestInventory` by the old inventory schema. A separate unfiltered
CI Python run at that source passed 774 tests with eight declared skips under
the pinned Java and Maven tools; the earlier sandboxed attempt failed two
process-group visibility tests and remains failed. The core correction pins
the selected, passed and skipped partitions, rejects contradictory Python and
TAP terminal summaries, and compares structured Swift argument-case counts
against independently reviewed per-method populations. The root and ten
downstream Swift jobs have separate `f00e` event-stream read-back; the historical
negative observations still need binding in the final correction audit.

T30-C11 retains the failed complete default root command at clean `2a7306a9`:
the `socketLoss: true` argument recorded a 60-second timeout and the Voice
module failed, even though other modules reported passing summaries. Its
separate Git-common failure manifest has SHA-256
`f769284be3a4383faa611bfbd2f7b36e5cf1908045171e67099a475413569555`;
the uncompressed root stdout is pinned separately by the correction validator.
The committed `4eea1d79` focused two-case control passed, and twelve bounded
precommit replays passed. The complete default and native root runs at `f00e`
passed separately; the earlier failure remains a distinct red receipt.

For each test-owned ID, the final correction audit sidecar must record the owning
declared test's disjoint passed job. T30-C08 instead requires exact passed
documentation-audit, inventory, generation and parity check receipts, without
inventing a test method. Every ID also needs the included corrective commit(s), a hashed
negative or characterized raw receipt with its source identity, a hashed
current green receipt at the exact tested SHA/tree, the tracked guide above,
an explicit exclusion disposition and `pendingLocalDefect: false`. No row may
be marked resolved merely because this Markdown file exists. AC-V03's final
ledger entry must list this path and the typed sidecar receipt ID. Its separate
77-row aggregate-withheld negative control remains required. AC-V04 hosted
certification, nonpersonal promotion and the named human approval remain
unverified; the synthetic TeamCity fixture does not close them.
