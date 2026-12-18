<!--
File: Docs/Release/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Release validation

The current root API candidate is **2.0.0 work in progress**. Its
[local release line](release-line.json), [shipped 1.1.69 graph](api-baseline-1.1.69.json)
and [shipped consumer receipt](consumer-1.1.69.json) bind a local same-toolchain
source comparison. The prior **0.19.0** candidate remains historical, with
[publication validation](publication-validation.json), a
[machine report](publication-report.json), the
[root API baseline](api-baseline-0.19.0.json) and its
[compatibility comparison](publication-api-comparison.json). It includes creator and
copyright attribution, publication documentation, updated library identification
and explicit Gateway scheduling construction. That earlier candidate was unpublished and
untagged. Its local checks and scopes are recorded in the report; unrun
qualification gates remain unverified. Historical results cannot certify the
current revision. The Aurum GitHub connection verified `v1.1.69` as the latest
published stable release on 2026-12-16. Promotion must recheck that status;
the hosted Swift 6.4.2 producer and certification remain open.

The Phase 8 [local verification record](../Verification.md#local-200-work)
separates the completed 40,961-round finite run from MiniCarson's separate
uninterrupted seven-day Linux adoption run. At clean product
`f00e67126fe79b3b2c5f63435ad5119b76e22777`, the finite run,
reconciled downstream matrix, default/native root gates and 4,641-method
inventory have source-bound local receipts. The Apple Swift 6.4.2 T26
comparison requires a major version, and two strict cold DocC exports passed
semantic comparison while their raw archive bytes differed. The local
TeamCity DSL, noncompiler, documentation tool, CLI and release graph stages
also passed with observed outer exits. The standalone documentation site
passed with a 34,600-file inventory (terminal SHA-256 `4ac1c51ee9764b7a2c77f1517832371629ae7f2e482fa54f644340fde175dcb0`).
These local results do not establish the hosted decision or certification.

The [release line](release-line.json) was later repinned to the swift.org Swift
6.4.2 toolchain that TeamCity provisions. A local rebuild of `v1.1.69` and 2.0.0
reproduced the same shipped snapshot, graph and reviewed comparison digests. Only
the compiler identity and the consumer receipt digest derived from it changed.
The local API decision and draft report below describe the earlier Xcode
toolchain line at `d65b8edd` and validate only at that revision.

The linked [2.0.0 checklist](release-2.0.0.md),
[local API decision](api-decision-2.0.0.json),
[draft schema-2 report](release-2.0.0-report.json) and
[77-row ledger](../Tasks/LOCAL-2/20261214T004410Z/coverage.json) bind the current `f00e6712` tested product. The historical `71d7ec20`
receipts remain limited to their own source. The current all-16 source-proof
audit passed locally (receipt SHA-256 `443f312baf914f54f3653194e5af863fbb562d3bbf38ac65f1eed75f5ce137ec`). The official 77-row negative matrix, strict correction audit, exact
final documentation SHA and external seal are bound by separate
postcommit receipts. The first independent review
required changes and the second stopped early. The user waived further
independent review for 2.0.0; this waiver is not an acceptance verdict. The
release remains unpublished and requires separate hosted certification and
named human TeamCity approval.

The [0.18.0 semantic logging record](semantic-logging-report.json) and its
[baseline](api-baseline-0.18.0.json) retain their historical scope. See
[the migration notes](../Migration.md) for the updated REST identification default
and Gateway construction options.

## Required checks

Use [release tooling](../ReleaseTooling.md) and [CI](../CI.md) for exact commands.
Run the root build/tests, affected independent packages and examples, callable-documentation
audit, manifest/import/product isolation audit, public API comparison, strict DocC
conversion, inventory/generation/parity validation, and applicable browser/Python checks.
Validate machine release and maintenance records with `release_check.py`.

Review affected official sources, refresh their exact hashes and semantic classifications,
update dated protocol-transition fixtures, and check [migration notes](../Migration.md).
The [maintenance record](maintenance.json) expires seven days after review. Scheduled
collection gathers upstream differences for review; unchanged hashes alone do not prove
semantic coverage of unrelated documentation.
The [December 17 review](../Parity/changes/2026-12-17-upstream-review.md)
links the current 32-source snapshot, the component validation and Activity
classification updates, and the unchanged dated transition fixture. TeamCity
Upstream Review Evidence build 7861 supplied that review's heads. The
[December 16](../Parity/changes/2026-12-16-upstream-review.md) and
[December 6](../Parity/changes/2026-12-06-upstream-review.md) reviews remain
historical evidence for their own pinned sources and offline checks.

The [LOCAL-3 typed follow-up](../Plans/LOCAL-3.md#typed-support-amendment--2026-12-18)
does not change this release line. Compare its additive APIs to the exact
shipped 2.0.0 before choosing and qualifying the next release.

Release candidates use semantic versions. Additive public API requires a minor increment;
removed or changed declarations require a major increment, or an explicit pre-1.0 minor
increment under the checked policy. Patch versions cannot add or break API. Discord's
announcement and effective dates remain independent of the local package version.
Symbol graphs compare declarations and relationships on their captured platform; they
do not prove binary ABI or conditional APIs on other platforms.

The root baseline is separate from the
[macro](api-baseline-macros-0.15.0.json) and
[extension](api-baseline-extensions-0.15.0.json) baselines. Earlier
[0.14.0](2026-10-18.md) and [0.15.0](release-0.15.0.md) reports retain dated evidence and
exclusions. Review the applicable baseline and actual source identity for each comparison.

## Measurements

Record workload, hardware, toolchain, executable/source identity, throughput,
p50/p95/p99, CPU/RSS, accounted bytes, request savings, overload/recovery and cleanup.
[Finite load reports](Measurements/environment.json), the fixed-working-set 30-minute
cache/broadcast soak and the separate [direct/DSL measurements](../DSLBenchmarks.md)
cover different workloads and durations. A baseline self-comparison does not establish
a controlled performance comparison against an earlier implementation.

Reproduce regressions greater than 10% three times on matching hardware and workloads
before attribution. Concurrent build/test activity does not provide a controlled
comparison. See [scalability](../Scalability.md). Finite local results do not establish
production or fleet capacity.

## Qualification limits

Passing local checks cannot close missing native implementations, unavailable host or
device execution, live Discord, independent cryptographic review, complete codec/MLS/DAVE
interoperability, semantic documentation completeness or entire-platform parity. Keep
these checks explicitly unverified or excluded in release records. Configured workflows,
synthetic signed HTTP, local UDP peers and selected SDK module emissions establish only
their recorded scope. Publication requires a fresh review of those claims and their
actual supporting evidence.
