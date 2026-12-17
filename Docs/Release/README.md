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
the hosted same-toolchain Swift 6.4.1 producer and certification remain open.

The Phase 8 [local verification record](../Verification.md#local-200-work)
separates the completed 40,961-round finite run from the pending seven-day
Linux adoption run. The exact 71d root6 inventory, local Apple Swift 6.4.2
API comparison and two strict cold DocC exports have separate passing local
receipts. The [2.0.0 candidate checklist](release-2.0.0.md) and
[local API decision](api-decision-2.0.0.json) record those outcomes and keep
hosted Swift 6.4.1 open. The [draft schema-2 report](release-2.0.0-report.json)
and [77-row ledger](../Tasks/LOCAL-2/20261214T004410Z/coverage.json) remain
unsealed: the local all-16 source-proof audit passed (receipt SHA-256
`ec512984cc94dd97f2dc1a89742df327c05497b8e9a65c3cb40d99f60479e6c3`).
The official C1 77-row negative matrix passed with aggregate receipt SHA-256
`a766f2ec273979969c163e3778387cf9fcd22ea40574e87e5a1cf1f86472124f`.
A separate preliminary C01-C11 input audit passed on clean C1 with receipt
SHA-256 `9ed6c2bfda2e7458bf493ddc7618ba88e6c6bbe2a7a60c61148ca0a7dbffac89`;
its status is not a final correction pass. The strict C2 correction audit,
final documentation SHA and external local seal follow this commit.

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
The [December 16 UTC review](../Parity/changes/2026-12-16-upstream-review.md)
links the current 30-source snapshot, thread-permission correction and unchanged
dated transition fixture. The [December 6 review](../Parity/changes/2026-12-06-upstream-review.md)
remains historical evidence for its own pinned sources and offline checks.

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
