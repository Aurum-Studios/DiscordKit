<!--
File: Docs/Release/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Release validation

DiscordKit 2.0.0 shipped as [`v2.0.0+8`](https://github.com/Aurum-Studios/DiscordKit/releases/tag/v2.0.0%2B8)
at `fc3e9f58aa05ce74f8250e54e420390b8cc73bc7` after [TeamCity certification 8002](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_Certification/8002).
The [next candidate](../Plans/LOCAL-3.md#december-22-resumption--210)
targets **2.1.0** and incorporates the [December 22 upstream review](../Parity/changes/2026-12-22-upstream-review.md).
The [release line](release-line.json) pins the shipped `v2.0.0+8` baseline
and TeamCity's swift.org Swift 6.4.2 toolchain. The [same-day correction](../Parity/changes/2026-12-22-upstream-review.md#later-correction--322081)
removed a proposed pair of accessors before publication. The [pinned comparison](../Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#same-day-upstream-correction)
includes the corrected application views and component additions. The macOS
snapshot adds 113 public symbols and 159 relationships without changing or
removing any shipped declaration. This requires a minor release. The
[1.1.69 graph](api-baseline-1.1.69.json) and
[consumer receipt](consumer-1.1.69.json) remain historical inputs for 2.0.0.

The prior **0.19.0** candidate remains historical, with
[publication validation](publication-validation.json), a
[machine report](publication-report.json), the
[root API baseline](api-baseline-0.19.0.json) and its
[compatibility comparison](publication-api-comparison.json). It includes creator and
copyright attribution, publication documentation, updated library identification
and explicit Gateway scheduling construction. That earlier candidate was unpublished and
untagged. The report records its local checks and qualification limits.
Historical results cannot certify a newer candidate.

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

The shipped 2.0.0 line was later repinned to the swift.org Swift 6.4.2
toolchain that TeamCity provisions. A local rebuild of `v1.1.69` and 2.0.0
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
independent review for 2.0.0; this historical waiver is not an acceptance
verdict and does not apply to 2.1.0.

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
The [December 22 review](../Parity/changes/2026-12-22-upstream-review.md) links
the [32-source snapshot](sources/2026-12-22-upstream-review.json) for
[TeamCity #18](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_UpstreamReview/8752).
The [direct follow-up](sources/2026-12-22-upstream-follow-up.json) records
the two later revisions separately. The maintenance check verifies both
snapshot hashes: the four changed sources point to the follow-up, while
the other 28 remain bound to the hosted review. Both OpenAPI variants include
`conjure_project_id` on message and guild integration applications but no
longer declare `vibegrations_project_id`. Written changes cover native SDK
fixes, avatar decoration formats, examples and component anchors. The dated
transition fixture is unchanged.
The [December 18](../Parity/changes/2026-12-18-upstream-review.md),
[December 17](../Parity/changes/2026-12-17-upstream-review.md),
[December 16](../Parity/changes/2026-12-16-upstream-review.md) and
[December 6](../Parity/changes/2026-12-06-upstream-review.md) reviews retain evidence
for their own pinned sources and offline checks.

The [LOCAL-3 typed follow-up](../Plans/LOCAL-3.md#typed-support-amendment--2026-12-18)
retains the existing enum cases and adds typed APIs. Certification must
reproduce the reviewed digests on the exact candidate against shipped 2.0.0.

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
