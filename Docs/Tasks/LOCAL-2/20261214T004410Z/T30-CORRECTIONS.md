<!-- copyright:begin
File: Docs/Tasks/LOCAL-2/20261214T004410Z/T30-CORRECTIONS.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-2 T30 local correction register

This subordinate AC-V03 register preserves the nine local corrections found
during final-candidate qualification. Its `T30-C01`–`T30-C09` labels are stable
within run `20261214T004410Z`; they do not change the 77 pinned finding IDs.
The final tested product SHA, tree, complete job receipts and correction audit
sidecar are **pending**. Earlier failed attempts remain failed even when a
focused later control passed. The machine sidecar must bind each row to the
actual final tested product and preserve its separate negative provenance.

Local candidate disposition: pending. Replace this line with the exact
validator-required complete disposition only after all nine final-source
receipts and independent review are available.

| ID | Correction and owning test | Corrective commit(s) | Current guide and exclusion |
| --- | --- | --- | --- |
| T30-C01 | The Voice test waited for read admission before the separate ready/Speaking effect. `VoiceSessionTests.mediaSinkWantsReleasesOneWriteReservation` now waits for `.ready`. | `f6161cd1f05ffbbb4e1bfaa9b1f74bb7b198d0da` | `Docs/Verification.md`; fixture-only, no new Voice product claim. |
| T30-C02 | The candidate-seal unittest fixture treated its generated Python bytecode as source dirt. `test_release_check.test_complete_candidate_fixture_and_non_test_receipt` now excludes only that fixture bytecode. | `f64a6d2b8c68da85e2908b36bd7bdd4258cd87fa` | `Docs/Release/README.md`; no local check excluded. |
| T30-C03 | Voice timing measured a socket read before secure readiness. `VoiceLifecycleTimingTests.completePopulationsAndCleanup` observes the completed ready phase and media pipeline. | `c8622569add3720f4a2d765d0fb35fd835a2e9b7` | `Tools/DiscordKitLoadTests/README.md`; live Voice and device claims remain unverified. |
| T30-C04 | HTTP policy timing misclassified a pregranted operation revoked by a complete shared 429. `HTTPPolicyRunnerTests.mixedWorkloadAndCleanup` accounts for `reservationExpired` as a refusal. | `c8622569add3720f4a2d765d0fb35fd835a2e9b7` | `Tools/DiscordKitLoadTests/README.md`; a refusal still disqualifies the all-success baseline. |
| T30-C05 | Native local peer shutdown had an unbounded process wait and could omit physical metrics. `LocalPeerShutdownTests.termResistantChildIsStoppedButRejected` exercises bounded forced cleanup without qualifying it. | `c8622569add3720f4a2d765d0fb35fd835a2e9b7` | `Tools/DiscordKitLoadTests/README.md`; scripted adapters have no physical peer receipt. |
| T30-C06 | Generated TeamCity release settings needed exact same-chain/API/DocC/Prepare/version/token/approval checks. `test_teamcity_release_wiring.test_one_field_wiring_mutations_are_rejected` runs 29 independent local mutations. | `02861b2d8eb37770cd21c0ba2a56554565e2b755`, `059a117e744d01df078b0b045f199f4e95f2e1a2`, `a7e6d7939d6dafd6d0a9c3310c2c12665202654e` | `Docs/CI.md`; fake labels do not provide nonpersonal certification or named human approval. |
| T30-C07 | The two generated-wiring test methods were not mandatory in the candidate policy. `test_release_check.test_generated_release_wiring_methods_are_required` withholds each from both pinned partitions. | `a91ddbaf160c746b19d7b270e7c01e1702380812` | `Docs/Release/README.md`; no mandatory local test excluded. |
| T30-C08 | The T30 documentation audit found eleven missing callable/accessor comments, while inventory/generate/parity still named a test split on December 13. Four typed documentation gates must pass after the source and evidence repair. | `4aceb3d45dfd63db5adfd92010915feb6d291994`. | `Docs/Documentation.md`; no local gate excluded. |
| T30-C09 | Default SwiftPM test listing cannot use `--skip-build` after only the normal `swift build`, which does not build test modules. `test_release_check.test_default_list_producer_rejects_stale_skip_build` rejects the obsolete producer argv and command independently. | `bc39928d84ad274168e3ffae2f51ee300e1fd040`. | `Docs/Testing.md`; no local test-discovery gate excluded. |

## Evidence and remaining qualification

The initial default root attempt at `0fb8db14` failed the T30-C01 Voice fixture;
the first complete LoadTests package run at clean `f6161cd1` failed the T30-C03
and T30-C04 expectations. The earlier Tools Python run failed the T30-C02
fixture. T30-C05 has no clean pre-fix red specific to the unbounded wait;
its term-resistant negative case is a characterization on the corrected
runner. T30-C06 and T30-C07 have separate behavioral red local validation
logs from their isolated child worktrees. These observations are historical
inputs, not a substituted final product-tested SHA.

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
