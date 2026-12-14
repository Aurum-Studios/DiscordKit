<!-- copyright:begin
File: Docs/Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-2 · Acceptance and evidence ledger

[State](STATE.md) · [Implementation plan](../../../Plans/LOCAL-2.md) · [Independent review](../../../Reviews/LOCAL-2.md)

## Review coverage

The table preserves the **planning** map. See [local execution](#phase-0--ac-r22-part-1) below for tested scope. Each finding ID opens the original observation. Each
task opens its test, correction and exit criteria. Lettered substeps share the parent acceptance ID. The
planning record establishes coverage of the review only.

| ID | Priority | Plan | Original finding |
| --- | --- | --- | --- |
| [AC-R01](../../../Reviews/LOCAL-2.md#r01-rate-records-outlive-their-useful-scopes) | P1 | [T01](../../../Plans/LOCAL-2.md#t01-reserve-the-completion-before-the-send), [T02](../../../Plans/LOCAL-2.md#t02-retire-learned-groups-without-reopening-live-quota) | Rate records outlive their useful scopes |
| [AC-R02](../../../Reviews/LOCAL-2.md#r02-acknowledgements-wait-for-unrelated-work) | P1 | [T04](../../../Plans/LOCAL-2.md#t04-separate-ordered-work-and-reserve-callback-capacity), [T07](../../../Plans/LOCAL-2.md#t07-decouple-trusted-intake-from-projection), [T08](../../../Plans/LOCAL-2.md#t08-admit-only-live-ordered-work) | Acknowledgements wait for unrelated work |
| [AC-R03](../../../Reviews/LOCAL-2.md#r03-cancellation-can-target-the-losing-socket) | P1 | [T10](../../../Plans/LOCAL-2.md#t10-bind-cancellation-to-the-selected-channel) | Cancellation can target the losing socket |
| [AC-R04](../../../Reviews/LOCAL-2.md#r04-a-retiring-shard-still-advertises-readiness) | P1 | [T11](../../../Plans/LOCAL-2.md#t11-retire-readiness-on-the-first-terminal-signal) | A retiring shard still advertises readiness |
| [AC-R05](../../../Reviews/LOCAL-2.md#r05-a-successful-renewal-can-look-like-ownership-loss) | P1 | [T12](../../../Plans/LOCAL-2.md#t12-serialize-lease-publication) | A successful renewal can look like ownership loss |
| [AC-R06](../../../Reviews/LOCAL-2.md#r06-a-failed-dial-discards-a-valid-resume-opportunity) | P2 | [T13](../../../Plans/LOCAL-2.md#t13-preserve-valid-resume-state-and-measure-readiness) | A failed dial discards a valid Resume opportunity |
| [AC-R07](../../../Reviews/LOCAL-2.md#r07-a-routine-shared-read-cancellation-can-stop-the-whole-bot) | P1 | [T15](../../../Plans/LOCAL-2.md#t15-keep-supersession-local-to-the-invocation) | A routine shared-read cancellation can stop the whole bot |
| [AC-R08](../../../Reviews/LOCAL-2.md#r08-a-rate-reservation-can-expire-before-submission) | P2 | [T03](../../../Plans/LOCAL-2.md#t03-fence-the-first-wire-write) | A rate reservation can expire before submission |
| [AC-R09](../../../Reviews/LOCAL-2.md#r09-backoff-holds-capacity-needed-by-unrelated-writes) | P2 | [T04](../../../Plans/LOCAL-2.md#t04-separate-ordered-work-and-reserve-callback-capacity) | Backoff holds capacity needed by unrelated writes |
| [AC-R10](../../../Reviews/LOCAL-2.md#r10-normal-callbacks-can-misreport-a-definite-local-refusal) | P2 | [T05](../../../Plans/LOCAL-2.md#t05-carry-delivery-evidence-through-normal-callbacks) | Normal callbacks can misreport a definite local refusal |
| [AC-R11](../../../Reviews/LOCAL-2.md#r11-a-completed-handler-can-cancel-a-claimed-automatic-deferral) | P2 | [T06](../../../Plans/LOCAL-2.md#t06-join-claimed-automatic-deferrals) | A completed handler can cancel a claimed automatic deferral |
| [AC-R12](../../../Reviews/LOCAL-2.md#r12-unsent-requests-consume-socket-lifetime-correlation-keys) | P2 | [T14](../../../Plans/LOCAL-2.md#t14-release-only-proven-unsent-correlation-keys) | Unsent requests consume socket-lifetime correlation keys |
| [AC-R13](../../../Reviews/LOCAL-2.md#r13-sparse-updates-keep-old-fields-fresh-indefinitely) | P2 | [T16](../../../Plans/LOCAL-2.md#t16-bound-sparse-snapshot-freshness) | Sparse updates keep old fields fresh indefinitely |
| [AC-R14](../../../Reviews/LOCAL-2.md#r14-a-confirmed-integration-deletion-leaves-cached-webhooks-visible) | P2 | [T17](../../../Plans/LOCAL-2.md#t17-invalidate-the-webhook-cascade) | A confirmed integration deletion leaves cached webhooks visible |
| [AC-R15](../../../Reviews/LOCAL-2.md#r15-a-failed-voice-session-keeps-its-guild-slot) | P1 | [T18](../../../Plans/LOCAL-2.md#t18-release-the-failed-guild-owner) | A failed voice session keeps its guild slot |
| [AC-R16](../../../Reviews/LOCAL-2.md#r16-voice-readiness-precedes-usable-media-and-can-override-speaking-intent) | P1 | [T19](../../../Plans/LOCAL-2.md#t19-publish-usable-media-and-preserve-intent) | Voice readiness precedes usable media and can override speaking intent |
| [AC-R17](../../../Reviews/LOCAL-2.md#r17-slow-udp-setup-prevents-timely-control-reads-and-breaks-retry) | P2 | [T20](../../../Plans/LOCAL-2.md#t20-keep-control-reads-moving-during-discovery) | Slow UDP setup prevents timely control reads and breaks retry |
| [AC-R18](../../../Reviews/LOCAL-2.md#r18-audio-can-stay-silent-after-an-idle-interval) | P1 | [T21](../../../Plans/LOCAL-2.md#t21-preserve-media-time-across-silence) | Audio can stay silent after an idle interval |
| [AC-R19](../../../Reviews/LOCAL-2.md#r19-speaker-turnover-exhausts-a-different-limit-than-active-speakers) | P2 | [T22](../../../Plans/LOCAL-2.md#t22-separate-decoder-capacity-from-packet-history) | Speaker turnover exhausts a different limit than active speakers |
| [AC-R20](../../../Reviews/LOCAL-2.md#r20-activity-start-reports-success-after-rejecting-ready) | P2 | [T23](../../../Plans/LOCAL-2.md#t23-retain-ready-before-reporting-success) | Activity start reports success after rejecting READY |
| [AC-R21](../../../Reviews/LOCAL-2.md#r21-the-browser-bridge-accumulates-uncounted-release-promises) | P2 | [T24](../../../Plans/LOCAL-2.md#t24-bound-browser-release-obligations) | The browser bridge accumulates uncounted release promises |
| [AC-R22](../../../Reviews/LOCAL-2.md#r22-certification-is-comparing-a-different-version-line-from-the-consumer) | P1 | [T00](../../../Plans/LOCAL-2.md#t00-freeze-the-shipped-consumer-contract), [T26](../../../Plans/LOCAL-2.md#t26-seal-the-source-api-decision), [T26b](../../../Plans/LOCAL-2.md#t26b-enforce-the-decision-before-preparation-and-publication) | Certification is comparing a different version line from the consumer |
| [AC-R23](../../../Reviews/LOCAL-2.md#r23-the-architecture-guide-and-clean-build-instructions-drift-from-the-implementation) | P3 | [T27](../../../Plans/LOCAL-2.md#t27-verify-the-architecture-against-the-manifest), [T27b](../../../Plans/LOCAL-2.md#t27b-make-the-documented-cold-docc-build-reproducible) | The architecture guide and clean-build instructions drift from the implementation |

## Open questions and cross-product evidence

| ID | Plan | Required disposition |
| --- | --- | --- |
| AC-Q01 | [T13](../../../Plans/LOCAL-2.md#t13-preserve-valid-resume-state-and-measure-readiness) | Observe Identify/Resume age with ACK-only traffic and no forced retry. |
| AC-Q02 | [T09](../../../Plans/LOCAL-2.md#t09-distinguish-queue-continuity-failures) | Attribute overflow or projection loss to the right queue and stage. |
| AC-Q03 | [T10b](../../../Plans/LOCAL-2.md#t10b-prove-http-ingress-transfer) | Prove cancellation ends with caller ownership or closed ingress. |
| AC-Q04 | [T19b](../../../Plans/LOCAL-2.md#t19b-bound-later-authorization-waits) | Test post-ready backend failure, bounded pending and recovery. |
| AC-Q05 | [T25](../../../Plans/LOCAL-2.md#t25-bound-writer-stalls-and-reconcile-ipc-framing) | Distinguish caller timeout from writer progress and include IPC framing. |
| AC-Q06 | [T28](../../../Plans/LOCAL-2.md#t28-observe-progress-and-join-every-owner) | Show joined cleanup, cooperative dependency behavior and remaining owner age. |
| AC-V01 | [T28](../../../Plans/LOCAL-2.md#t28-observe-progress-and-join-every-owner) | Trace the first missing command stage with safe bounded counters. |
| AC-V02 | [T29](../../../Plans/LOCAL-2.md#t29-prove-sustained-progress) | Reconcile virtual and real-duration progress, cleanup and pressure receipts separately. |
| AC-V03 | [T30](../../../Plans/LOCAL-2.md#t30-audit-the-complete-local-candidate) | Reconcile the exact local candidate, docs, examples, migration and audits. |
| AC-V04 | [Gates](../../../Plans/LOCAL-2.md#ci-and-release-handoff) | Verify review, integrated candidate, certification, exact release, adoption and cleanup independently. |

The [six questions](../../../Reviews/LOCAL-2.md#open-questions-and-deliberate-tradeoffs) require a disposition
even when a targeted test supports the current contract. A conditional repair needs the failing interleaving
and corrected result. For each implementation checkpoint append the acceptance ID, exact pre-fix and tested
revisions, fixture and command, platform and compiler, expected and observed result, control, resource release
and remaining exclusions. A provider receipt belongs to its own gate.

## Planning checks

On 2026-12-14 UTC, local macOS arm64, Python 3.14.0, planning base `e90d35b9aabad44a6d8f4a8819e379dbfaaf0a41`.

- `git show --stat HEAD` and `git show --check HEAD` established a clean separate review commit over
  `cbc1940dd0b5371774d484d37a8ebe67a239bf26`. Compared `git show HEAD:Docs/Reviews/LOCAL-2.md` to the supplied
  Markdown. The only prefix is the 153-byte repository notice. All 100,337 input bytes match, SHA-256
  `a5978d8a04a849ddf3dfbcd4b1461c8caed2ab472ae2db689d00eb0933f32974`.
- Read the companion archive locally without executing probes. Its SHA-256 matches the
  [recorded kit](../../../Plans/LOCAL-2.md#t00-freeze-the-shipped-consumer-contract). All 67 entries in its
  `SHA256SUMS` matched. Read the
  [original check results and limits](../../../Reviews/LOCAL-2.md#review-receipt) as historical evidence only.
- `git rev-parse 'v1.1.69^{commit}'` resolved to `8bfc38b5d6956340442cb7e92e66678f25176846` locally.
  `shasum -a 256 Package.resolved` matched the review. Inspected the manifest, tests, product owners, local CI
  drivers, release gates, selected language guidance and run templates. Remote freshness and current shipping
  status were outside this local task.
- At the review parent of the plan, `python3 Scripts/sync_copyright.py` passed with 188 inline notices and
  4,456 central or independent files.
  `python3 Scripts/youtrack_knowledge_base.py verify --root . --revision e90d35b9aabad44a6d8f4a8819e379dbfaaf0a41`
  rendered 30 configured sources into 36 pages with zero link warnings. This offline check covers the curated
  guide inventory. Check task Markdown navigation separately.
- The post-commit receipt at Git-common `air-workflow/handoffs/LOCAL-2/20261214T004410Z-plan.md` records exact
  plan-only paths, SHA and parent, Markdown render and fragment checks, scope, hygiene, ownership and cleanup.
  This record cannot embed its own resulting SHA.

## Boundaries and preservation

No product source, executable example, DocC catalog, test, configuration or dependency change belongs to
planning. Product builds and tests, native execution, cold DocC conversion, timings, long-duration soak, fresh
upstream review and live service acceptance remain future work. The original request-changes review does not
approve an implementation. Preserve it when adding independent review attempts for later candidates.

The standard checkout stays on `main`. Keep the earlier review and downloader commit, existing caches,
original review materials and evidence outside the repository intact. No implementation worktree, hosted job,
integration, delivered artifact, tracker change or final-cleanup receipt is claimed here. Use
[release validation](../../../Release/README.md) and the
[lifecycle](../../../Air-Workflow/worktree-lifecycle.md) for later receipts.

## Phase 0 · AC-R22 part 1

Implementation base `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. Verified parent, six plan-only paths,
plan digest, tag, reviewed tree, lock digest and all 67 companion hashes against the plan and review.
The local tag is a reproducible anchor. Provider release identity, public API decision and promotion
remain open for T26 and T26b. Historical graphs, versions and tests are unchanged.

Local macOS 27.2.1 arm64, Xcode 27.2 (27B52), macOS SDK 27.2, Apple Swift 6.4.2, Swift 6,
Python 3.14.0, Node 24.22.3. Host 36 GiB RAM, 14 logical CPUs. One native graph and serialized tests
with at most two Swift build jobs. Nearby roots rounded to 13 GiB including 8.6 GiB DerivedData,
3.7 GiB unrelated review scratch and 242 MiB shared SwiftPM. Prior comparable graph 1.7 GiB, 3 GiB
incremental allocation with review at 16 GiB aggregate, ceiling 20 GiB, 305 GiB initially available.
No eviction of unrelated output. Private logs and lists in Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-receipts`.

Ran the [three native commands](../../../Reviews/LOCAL-2.md#reproducing-the-results) in order. Use a fresh
`git archive 8bfc38b5d6956340442cb7e92e66678f25176846` export named `DiscordKit` at `previous`,
then the clean plan checkout at the same package name. Run each matrix line from the implementation
root, with `evidence` a new shared output directory. Release the first export after saving its receipt.
The driver uses the export's SwiftPM target, SDK, module directory and dependency flags without package
access. Keep the expected negative diagnostic distinct from an import or setup failure.

```bash
python3 -m unittest discover -s Tools/ci -p 'test_release_compatibility.py'
python3 Tools/ci/test_release_compatibility.py --matrix --side shipped --package "$previous" --output "$evidence"
python3 Tools/ci/test_release_compatibility.py --matrix --side candidate --package . --output "$evidence"
```

A first link warned about a spurious search path. An offline regression counted two framework flags
instead of one when forwarding a Clang argument. After consuming each argument pair once, repeated
both matrix commands with fresh output, rebuilding the tag with
`swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --target DiscordBotDSL`.
The two JSON receipts matched the earlier pair byte-for-byte. The extra export was released.

Two offline Python tests passed. Swift consumer target `arm64-apple-macosx14.0`. Both legacy consumers compiled on the tag.
On the approved base the previous initializer compiled. The original switch exited 1 with only
`switch must be exhaustive` and the missing `.audio` case. The migrated executable printed `true false`
for audio and article. SHA-256 values follow.

- EmbedSwitch `fc6de9e9d858baff685c39a401b104c78d533f0e5a0d25f339f95b9ed9955b79`
- EmbedSwitchMigrated `a17339b6be86ee148d605991703078dae1c79329cd4f8b2290fc17c413f828b5`
- GatewayInitializer `fcd0e9a35ca652c81cd567283e78c48c2c83976a8a0af9d8c01e3efea29bec39`
- Candidate diagnostic `76c6c6d0cb522f463b9d1591489b641e4a6c4597f7ef97bc30b320168e7280c5`
- tag native inventory `6983218fb0abb16df3fca3f16c4a97a103f3d337f80d90e67fa2ad665faabb92`
- base native inventory `ad2b666bc83737fd10cdd3a37d34786b49a9bb588242ac9c0a74a5169093e74b`

The tag executed 2,713 tests in 340 suites with one issue. At HTTPAdapterTests.swift:647,
`requestValidation` received `connectionFailed` instead of `invalidRequest` for hostNUL. The clean
approved base passed 2,800 in 348 suites including this assertion, matching the reviewed inventory.
Both had 34 modules. The 87 additional leaves since the tag include newer Gateway, HTTP, voice and
model coverage. Build output includes existing deprecation and unnecessary try warnings and the
native driver deprecation. Removed the 1.8 GiB tag export after the run. Keep the compatible
implementation build only through local validation.

## Phase 1 · local execution

Each selector below runs on the named parent with the new behavioral tests first, then on the
implementation including those tests. The next entry names the resulting commit. The final
post-commit receipt identifies the sealed revision. Build flags and exclusions apply throughout.
Run each `check_swift` using the [approved Bash helper](../../../Plans/LOCAL-2.md#execution-contract).

### T01 · AC-R01a

Parent `d31d7df6a4fc5755edd8d01a9bb8757231955ecd`. In the run evidence directory, retain
`t01-red.patch`, `t01-confirm.log` and `t01-green.log` for the following command.

```bash
check_swift 'EgressGlobalTests|EgressGlobalIntegrationTests|RateLimitTests|RateLimitStoreContractTests|MC29RateAccountingTests'
```

Before repair, 45 tests in five suites produced 63 issues. At fixed time
`EgressGlobalIntegrationTests.completionFitsOrNothingIsSent` recorded two POSTs, one uncertain effect,
a disabled authority and no preflight refusal. Both contract paths admitted below the required capacity.
A forged expiry also removed the real coordinator owner. After repair all 49 tests in five suites passed.
The callback case recorded one POST, one refusal, zero uncertain effects and an available authority.
The one-minute pair with and without a receipt expiry belongs to T02's new overload.

Checked direct and wrapped thresholds (one below, equal, one above), two coordinators with collocated
major and IP claims, reversed completions, alias migration, a conflicting shared 429 before publication,
four cancellation edges, forged and duplicate tokens, no-refund and injected lost observation.
A lost observation still disables the store after a day. Predictable preflight pressure leaves the
store available. The depleted-budget test now gives the first bot request its three legal slots.
The two-entry learned alias control remains intact. No external store is qualified.

### T02 · AC-R01b

Parent `2c3cc09e56a9ef5ee2006b38f05163b9822e8705`. The [original observations](../../../Reviews/LOCAL-2.md#what-actually-accumulates)
predate T01. With `t02-red.patch` the first command produced 13 issues across four tests
(`t02-witness.log`). A preceding Swift Testing suite-availability compilation error was a fixture setup
failure and supplied no behavioral evidence.

```bash
check_swift 'RateTurnoverTests|GatewayTurnoverTests'
check_swift 'unresolvedAcrossReset|crossShardPressure|receiptBoundServicesInvalidateTwice'
check_swift 'EgressGlobalTests|EgressGlobalIntegrationTests|RateLimitTests|RateLimitStoreContractTests|MC29RateAccountingTests'
```

| Eligible workload | T01 confirmed | T02 confirmed |
| --- | ---: | ---: |
| Both headers, bucket only, remaining only, neither (6,144 each) | 2,048 / 2,048 / 4,088 / 6,144 | 6,144 in each |
| Stable credential, repeated / distinct channel (300 each) | 300 / 255 | 300 / 300 |
| Week with / without headers (5,040 each) | 2,048 / 5,040 | 5,040 / 5,040 |

The remaining-only T01 difference from the original 4,096 is one alias credit per partition.
The 256th distinct channel was refused locally before T02. Both stable arms now admit an unrelated
identity after one day. Each week exercised a real shard, lease, trusted runtime and typed deferred
response with one shared authority. Both processed 20,160 scheduled heartbeat ACKs, daily progress on
generation 1, no duplicate, no other failure and no leaked lease, handler, reservation, queue or sleeper.
Frozen 3,072-command pressure reconciled every confirmation or local denial, then a final probe
succeeded after 31 heartbeat ticks. Every aged cohort succeeded including the extra probe.
Four header modes and both rapid arms use the original limits. The three-entry minute cadence
reclaimed idle unknown lifetimes for all 20. Known tokens held their original deadlines, admitting at
0 and 900 seconds and refusing 18 locally without uncertainty. No higher cap or new quota authority.

The edge selector caught a late uncertain release restoring a debit and pressure masking a global
retry. Rolling the open debit before release and prioritizing known blocks restored all three tests.
The earlier T01 selector then caught an absent new route pinning the entire old major. Only actual
rows now exclude that group. Repeated the 49 controls and 11 turnover tests. The two shard schedulers
share one store. This local run does not qualify external backends, live provider timing, multiple
real Gateway connections, T29's 40,961-operation arms or a physical week.

In `t02-final.log` sampled metadata peaked at 3,925 with headers and 3,937 without. The rapid
frozen arm confirmed 2,047 and refused 1,025 locally before the successful extra probe, peaking at
4,096. The aged arm confirmed 3,072 plus the probe and peaked at 3,926. These are observed samples,
not fixed refusal indices. Builds and all graph emission stayed serialized. Local root output including
graphs measured about 2 GiB.

### T03 · AC-R08

Parent `7d21d2f6d5e8d01c7bed5a0659ec00222d6c9c18`. Applied the regression inputs in
`t03-red.patch` before adding the gate overload.

```bash
check_swift 'AdmissionAuthorityRaceTests|RESTClientTests|MC29RateAccountingTests|HTTPAdapterTests|SharedHTTPConformanceTests|FoundationTransportTests'
```

Before repair 76 tests in seven suites reported 24 issues. A delayed grant escaped at 1,000
and 1,001 ms. Construction and body factory delays at those offsets still produced a POST, uncertain
evidence and coordinator loss. The complete shared 429 at 1,001 ms after a 999 ms send was lost.
After repair 81 tests in seven suites passed, including 999 / 1,000 / 1,001 ms admission, observer,
factory and post-connect upload boundaries on fresh and reused NIO channels and the Darwin Foundation
loopback. Only the 999 ms send entered each peer. The second coordinator honored the five-second block
and independent admission remained usable. The test checks expiry from receipt, no retry, no active
claims or sleepers, cancellation on both sides of transfer and the conservative legacy overload.
The T01 selector also passed 50 tests, including late duplicate delays, IP-global and stale 200 controls.

The expired egress test previously required discarding a definitive global 429. It now requires the
100-second delay through its final nanosecond and recovery at equality. Expired 200 learning and
expired uncertain release still report expiry. Unsent cleanup cannot refund quota. Foundation proves
transfer to URLSession only. Linux excludes the Darwin suite and has no native receipt in this run.
The separate multi-candidate connector race is still T10 work.
