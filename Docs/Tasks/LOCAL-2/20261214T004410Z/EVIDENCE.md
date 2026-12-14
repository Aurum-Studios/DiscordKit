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

The tag inventory had 2,713 tests in 340 suites. Of those, 2,711 passed, one skipped and one failed.
At HTTPAdapterTests.swift:647, `requestValidation` received `connectionFailed` instead of `invalidRequest`
for hostNUL. The clean approved base had 2,800 tests in 348 suites, matching the reviewed inventory.
Of these, 2,798 passed including this assertion and two skipped. Both had 34 modules. The 87 additional
leaves since the tag include newer Gateway, HTTP, voice and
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

### T04 · AC-R09 and AC-R02 prerequisite

Parent `c045bc6bdc9f3b510ccd6b562ef65ef4ae6272bc`. The pre-fix input is `t04-red.patch`.
The FIFO selector is followed by the checkpoint self-review selectors.

```bash
check_swift 'RateLimitTests|AdmissionNotificationTests|RESTClientTests|HTTPAdapterTests|FoundationTransportTests'
check_swift 'independentCompletionDoesNotParkForeignRead|hashChangeAfterRetirementFencesSibling|interruptionBeforeSubmissionReportsNoDelivery'
check_swift 'readsCoalesceWithinIdentity|GatewayBusyResponseTests|observationInvalidatesUnpublishedGrant|parkedMutationDoesNotOwnWire|parkedOwnersJoin|lateRejectionRestrictsBothCoordinators'
```

The first command initially failed with 12 issues in 92 tests. B missed three seconds with one slot
and also with two slots under the same credential's one-slot ceiling. A different identity at two
slots passed. After repair all four interleavings gave A429, B, A, A2 with no retry before five
seconds. The original fairness test now holds actual wire admission so its per-identity and cross-class
ordering assertion remains meaningful. An initial test sampled queue entry too early. It now waits
for the registered retry via `parkedAttemptCount`. Four parked owners, timeout, cancellation, Close,
count and byte rejection, one timer and zero joined gauges are covered. The T04 selector passed
97 tests in seven suites. The first T01–T03 repeats passed 51, 11 and 85 tests. Eight repetitions of
the six race controls ran with the native flags and `--skip-build` using the following filter.

```text
parkedOwnersJoin|parkedMutationDoesNotOwnWire|initialCapacityUnderOrdinaryLoad|cancellationAndHandoff|lateRejectionRestrictsBothCoordinators|observationInvalidatesUnpublishedGrant
```

At 64 active slots, ordinary requests used 62 and only typed callbacks could use the two reserved
slots. At aggregate one the opt-in split is rejected. A separate typed callback and continuation
test held ordinary work and proved progress and isolation. NIO split 32 connections as 2 + 30
and eight per origin as 1 + 7. The loopback saw exactly 25 exchanges including 16 actual typed
initial descriptors and an ordinary read between them. Held bodies exhausted both shares, returned
capacity was reusable and both pools closed with zero active and idle channels. Two one-operation
Foundation owners refused excess work and completed seven local exchanges. This covers the HTTP
prerequisite only. T07 and T08 remain open for trusted ingress and handler admission.

The NIO test target requires existing Core and HTTP products to use real callbacks on loopback.
The first source preflight rejected the changed manifest digest. Reviewed the test-only delta,
updated the scheduling inventory digest and compared `swift package dump-package` to all 34 declared
test targets. No runtime edge, dependency pin, suite assignment or external provider changed.
The graph audit still reported 33 root products.

### Checkpoint self-review

The first full native run exposed two failures in
`GatewayBusyResponseTests.interruptionBeforeSubmissionReportsNoDelivery`. Typed control scheduling
had bypassed an existing ordinary FIFO hold. Preserving the outer ordering class while carrying
typed control provenance on the nested attempt restored both Stop and expiry assertions unchanged.
The same run exceeded 60 seconds in `ApplicationCommandIntegrationTests.readsCoalesceWithinIdentity`
and was stopped after verifying the exact test helper. A barrier reproduced a private 200 invalidating
a foreign credential's in-progress grant on the same major. Finalization now fences cross-credential
claims for actual shared or IP effects. The shared 429 negative control still blocks.

A separate forced-retirement test demonstrated a stale template hint could bypass a newly changed
depleted hash. The partition now switches to conservative rediscovery when a learned hash contradicts
a hint. Both targeted regressions failed before these repairs. Afterward the second and third
selectors above passed three and 28 tests respectively. The original architecture review remains
unchanged. An independent verdict on this checkpoint is still required.

The next full native run (`final-native`) had 2,832 passes and two skips in 350 suites. A further equality check
then caught the old receipt expiring during a three-row pressure sweep. The larger control already
passed. Checking retained token expiry **before** the sweep prevents a follow-up with a later hint
from crossing that boundary. `check_swift 'earlierReceiptWins'` failed on the three-row variant before
the correction and passed both variants afterward. No tombstones are retained once the entire group
is gone. The caller must still preserve the actual original expiry on every continuation.

### Local gate and reproduction

All commands are local, from the implementation root. Run the [native build, list and suite](../../../Reviews/LOCAL-2.md#reproducing-the-results)
with the exact flags above. Distinguish a full native result from default Swift Build, isolated using
`scratch` under a fresh temporary root. The final receipt at Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase1.md` records the resulting SHA, tree, checks
on the sealed candidate, exclusions, resource release and any corrections. The selector logs are
stored alongside the receipt under `20261214T004410Z-receipts`. Use the temporary outputs only for
the current run. Keep all published and unverified evidence separate.

```bash
swift build --force-resolved-versions --jobs 2 --scratch-path "$scratch/default"
swift test --force-resolved-versions --jobs 2 --no-parallel --scratch-path "$scratch/default"
npm ci --offline --ignore-scripts --no-audit --no-fund --prefix Tools/ci/artifact-sdk
python3 Tools/ci/preflight.py source --output "$evidence/verified-preflight"
python3 -m unittest discover -s Tools/ci -v
node --test Browser/DiscordActivityBridge/*.test.mjs
python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_*.py'
python3 -m unittest discover -s Tools/DiscordKitLoadTests/scripts -p 'test_*.py'
python3 Tools/DiscordKitTools/scripts/release_check.py graph --repository .
python3 Tools/ci/documentation_examples.py
python3 Scripts/sync_copyright.py
git diff --check
git diff --cached --check
```

With the offline cached Node 24.22.1 artifact fixture installation, source preflight passed, all
38 browser tests passed, CI tooling ran 749 tests with 743 passed and six Linux-only skips,
and release and load tooling passed 236 and 56 Python tests. The graph and 32 example listings
passed. No actual preparation, publication or remote service work ran. Use the same compatibility
driver as T00 in a fresh output directory. No version, historical comparison or lockfile changed.

Generate native graphs for curation and the strict archive using the known R23 test-module
prerequisite. The following is the checkpoint procedure. It does not implement T27b. Serialize builds
and release each owned package build after retaining its normalized graphs under `.build/out`.
The callable audit is a separate developer package. Verify the guide inventory offline at the sealed
revision. Keep release compatibility enforcement, full release maintenance, hosted CI and external
acceptance open for their authorized phases.

```bash
python3 Tools/ci/emit_symbol_graphs.py --repository . --jobs 2
python3 Tools/ci/curate_docc.py --check
for package in Packages/DiscordDSLMacros Packages/DiscordDSLExtensions
do
  swift test --package-path "$package" --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel
  python3 Tools/ci/emit_symbol_graphs.py --repository "$package" --jobs 2
done
python3 Tools/ci/build_documentation_site.py --archive-only --skip-symbol-graphs --jobs 2 --output "$scratch/DiscordKitLibrary.doccarchive"
swift test --package-path Tools/DiscordKitTools --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel
Tools/DiscordKitTools/.build/debug/DiscordKitTools documentation audit --repository .
python3 Scripts/youtrack_knowledge_base.py verify --root . --revision "$(git rev-parse HEAD)"
```

After the final deadline correction, T01–T04 selectors passed 52, 12, 85 and 97 tests respectively.
These overlap and must not be summed as distinct coverage. Native discovery includes 35 additions
and the replacement of the combined metadata-failure test with separate preflight and authority
failure witnesses. All 34 original modules remain. The Phase 1 handoff records full regression and
documentation checks against the exact current tip, outside the commit under test.

### Tested source and verified totals

T04 test revision `e307c4d1c19a4a38cfaf06ba6b34f3f80f54b510`, tree `823a7dc0e5f527a9bb10e48be0d10da1a7490e31`.
The final evidence correction affects only this run's records and the verification overview. Compare
the intervening diff in the local handoff before reusing these results. The tested revision and final
candidate have the same product, test, catalog, manifest, driver and pin inputs.

| Local Swift variant | Discovered | Passed | Skipped | Failed |
| --- | ---: | ---: | ---: | ---: |
| Native, including final pressure correction | 2,834 | 2,832 | 2 | 0 |
| Default Swift Build, 34 module results | 2,834 | 2,832 | 2 | 0 |

Both covered 350 suites. Swift's summary includes skipped declarations. Counted individual pass,
skip and failure events independently, excluding the summary lines. Native inventory SHA-256
`5f3ad85454925115a4f58a8b4627f30e031e09a8336042bb9b83e53ecb3ea847`.
The opt-in [native test exclusions](../../../../Tools/ci/native_jobs.py) are
`MLSNativeDAVEInteropTests.initialCandidateAcceptedByMLSpp` (also skipped on the tag) and
`MLSLibDAVESelectionTests.selectsEitherApplicableCandidate` (base and candidate only).
Neither native oracle was configured or found in the local development and task roots.
No skips affected the Phase 1 scenarios. The candidate consumer JSON matched T00 byte-for-byte.
The split-pool Swift example type-checked against the native modules. The developer-tool suite
passed 106 tests. Its audit examined 11,030 callable declarations in 1,012 Swift files with
zero missing comments. This is a syntax check. The implementation self-review is distinct from
the requested independent review.

The macro package passed 34 tests and the extension package passed six, with no observed skips.
Strict conversion merged 33 root, one macro and two extension modules. Inspected the 36-child
landing page, the umbrella and HTTP sections, all changed guides, the scheduling, request and
submission references and their topic destinations. No DocC diagnostic blocked conversion.

The five implementation commits retain their planned boundaries. A verified 24 KiB local bundle
`t04-tested.bundle` in the receipt directory preserves the pre-correction T04 revision over
`c045bc6bdc9f3b510ccd6b562ef65ef4ae6272bc`. Only the evidence record and verification overview
changed to reconcile totals and qualification after the runs. No separate implementation approval
or acceptance is implied. See the post-commit receipt for verification of that diff.

Measured serialized outputs included a 2.0 GiB native root build with graphs, a separate 2.5 GiB
default build, 423 MiB of tool products, a 1.0 GiB macro build, 629 MiB of extension products and
a 253 MiB merged archive. The temporary offline package installation used 101 MiB and the existing
npm cache measured 443 MiB. Released each obsolete variant before the next large allocation.
Sampled free space stayed above 300 GiB. Retain compact logs, lists and receipts in Git-common
storage for checkpoint review. Keep previously existing caches and unrelated review material intact.

## Phase 0–1 review rework

The independent review returned **CHANGES REQUIRED** for
`97284b8c5003f0fe5a58baa67659772cb1e08906` (tree `e779593007b0cc73294b9dc20c7cfed4c4cc40d2`). The approved base, original architecture review, plan and earlier run
receipts remain the comparison inputs. The rework uses the same `impl/LOCAL2` lineage and T00–T04 scope.

| Finding | Reproduction on the rejected source | Corrected behavior |
| --- | --- | --- |
| F01 · AC-R01b | Six retired-alias combinations admitted the learned sibling at second 3 after absent, malformed or uncertain probe completion. A late hash merge also lost the earlier horizon. | A probe inherits the latest plausible sibling reset on its existing row. Timely hash confirmation retains normal merging. A late migration retains the inherited restriction. Both clean controls, unrelated-major progress and safe recovery passed. |
| F02 · AC-R01a/b | Bot and outbound-IP POSTs both sent twice at 1,000 and 1,100 ms without an intervening reservation. The 999 ms and intervening-refresh controls held their debit. | Completion rolls the applicable global window while the reservation remains live. Concurrent refresh observes the same debit. Both authorities recover after the next window. |
| F03 · AC-R08 | The 86,400-second 429 body control held. 86,401, 172,800 and 2,592,000 seconds were rejected by the REST parser and lost their long restriction. | Header and body delays share the same supported range through 30 days. A complete late rejection blocks through the parsed horizon and ends the original POST. An incomplete body leaves the POST uncertain while its valid headers still restrict the next send. |
| F04 · AC-R08 | Late 401, 403 and 429 shortened a ten-second recurring window. The migration arm also exercised a separately learned two-second destination. | Both absolute and recurring limits survive late observation and migration. Applicable invalid-response accounting stays active. A stale 200 ignores rate headers. |
| F05 · AC-R01/08 | At 999 ms, reset-only 429s released shared, bot-global and IP-global scopes after one second. The 1,001 ms cases retained five seconds. | The store uses the longest supported relative delay for a restriction on the declared scope. This is a conservative client policy based on available response metadata. No provider interpretation was independently verified. |
| F06 · Diagnostics | Cancelled and expired transports each emitted a submitted event without gate permission. | The event follows the permitted URLSession call. The gate stays adjacent to transfer. The accepted case reads a body after grant expiry and respects its independent response deadline. |

The three rate regression suites selected eight functions and 50 parameterized cases in the rejected
run, with 49 assertion or error records, including two test-only F04 assertions inside the scheduler's
minimum retry interval. Moving that extra probe to 100 ms before reset preserved the failing t=11
witness and removed the fixture assumptions. F06 independently selected three cases with two failing
assertions. An earlier run had a fixture compilation error for a three-argument Swift Testing matrix,
then a fixture stalled by advancing less than the ten-millisecond minimum retry interval. Logs
explicitly label these attempts. The green selector included all of the above, the incomplete late
response control and the joined ordering fixture. It passed **11 functions and 57 cases**.

Split-partition controls covered one below, exact and one above capacity and cancellation after each
of three partial claims. The ordering fixture now waits at most five real seconds for observation of
the virtual-clock retry and joins all test-owned tasks on setup failure. The matched expired release,
rejected token and authority-loss paths are distinguished in the coordinator API comment.
The original snapshot initializer remains callable. The additive initializer lets external stores
supply `reservedMetadataCount` without exposing a setter.

For future T26 source compatibility inventory, compare the convenience fingerprint of
`InProcessRateLimitStore.init(policy:)` and the defaulted protocol requirements
`RateLimitStore.reserve(_:now:interactionExpiresAt:)` and `HTTPTransport.execute(_:context:submission:)`.
Include the additive snapshot initializer in that inventory and retain old external conformer controls.

The prior audit's 1,012-file total included the disposable `.superpowers/sdd/LOCAL-2/budget.swift`
example. A rejected-tree archive audited 1,011 Swift files, 11,030 callable declarations, and zero
missing comments. Adding the preserved example reproduced 1,012 files and the same callable count.
The new product and test inputs audited 1,014 files and 11,048 declarations with zero missing comments.

### Local validation

Product and test inputs were validated at `5c80d855969cfe3f4569eb39b06991c0a6fad65c`, tree
`e31352d7cda6c9f5fa4bfe6d82995d6a20514ea5`. The evidence commit changes the run record and verification overview only.
The final receipt verifies the diff and commit IDs before reusing those results.
Both full local build systems used Apple Swift 6.4.2 on macOS arm64 with the locked dependencies.

| Check | Result |
| --- | --- |
| Native root suite | 2,842 passed, two opt-in MLS skips, zero failures. Structured events reconcile 9,651 executed cases across 353 suites and 34 modules. |
| Default Swift Build root suite | 2,842 passed, two opt-in MLS skips, zero failures across 353 suites and 34 module runs. |
| Focused T01, T02, T03, T04 selectors | 55, 14, 90 and 110 tests with 109, 36, 184 and 195 cases. These selectors overlap. |
| New and affected review regressions | 11 tests and 57 cases including the bounded wait fixture, with zero failures or skips. |
| Both virtual weeks | 5,040 of 5,040 commands and 20,160 scheduled ACKs per arm. Daily sample and final cleanup assertions passed. |
| Single store turnover | Four header shapes each confirmed 6,144. Repeated and distinct channel cases each confirmed 300. Frozen burst confirmed 2,047 with 1,025 local refusals, then one successful recovery probe. Aged burst confirmed 3,072 plus recovery. |
| Consumer matrix | Shipped and candidate receipts matched the preserved T00 matrix. Exact missing-audio diagnostic and migrated classification preserved. The tag's historical hostNUL failure remains in T00 evidence, and all nine candidate request-validation cases ran and passed. |
| Repository helpers | 743 CI Python passes and six Linux session/process skips. Release and load helpers passed 236 and 56. Browser passed 38. |
| Documentation | 106 developer tool, 34 macro and six extension tests passed. Strict DocC merged 36 modules. Verified changed reference and guide routes in the rendered navigator. |
| Source hygiene | 34 scheduled root test targets, 33 graph products, 32 DocC example listings, copyright, whitespace and final offline guide checks. |

### Reproduction commands

Use the prior [Phase 1 native commands](#local-gate-and-reproduction) from this run. Native checks added
`--event-stream-version 6.4 --event-stream-output-path "$receipt/native.jsonl"` to the serial test run.
Reconcile newline-delimited records using `Tools/ci/test_results.py` and the discovered inventory. Save
focused runs the same way under fresh output names, adding the appropriate `--filter`. The exact
focused selectors used after rework follow in order.

```text
EgressGlobalTests|EgressGlobalIntegrationTests|RateLimitTests|RateLimitStoreContractTests|MC29RateAccountingTests|RateGlobalCompletionRegressionTests
RateTurnoverTests|GatewayTurnoverTests|RateRetiredAliasRegressionTests
AdmissionAuthorityRaceTests|RESTClientTests|MC29RateAccountingTests|HTTPAdapterTests|SharedHTTPConformanceTests|FoundationTransportTests|FoundationLoggingTests|RateResponseHorizonRegressionTests
RateLimitTests|AdmissionNotificationTests|RESTClientTests|HTTPAdapterTests|FoundationTransportTests|GatewayBusyResponseTests
```

```bash
swift build --force-resolved-versions --jobs 2 --scratch-path "$scratch/default"
swift test --force-resolved-versions --jobs 2 --scratch-path "$scratch/default" --no-parallel
npm ci --offline --ignore-scripts --no-audit --no-fund --prefix Tools/ci/artifact-sdk
python3 -B -m unittest discover -s Tools/ci -v
node --test Browser/DiscordActivityBridge/*.test.mjs
python3 -B -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_*.py'
python3 -B -m unittest discover -s Tools/DiscordKitLoadTests/scripts -p 'test_*.py'
python3 -B Tools/ci/preflight.py source --output "$receipt/preflight"
python3 -B Tools/DiscordKitTools/scripts/release_check.py graph --repository .
python3 -B Scripts/youtrack_knowledge_base.py verify --root . --revision "$(git rev-parse HEAD)"
```

The consumer matrix used a fresh export of v1.1.69 named `DiscordKit` and
`swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --target DiscordBotDSL`
before running the shipped side. The candidate used the verified native root modules. The two
`test_release_compatibility.py --matrix` commands and the serialized DocC procedure with the authoring
test prerequisite are in the Phase 1 reproduction section. The callable audit used owned clean source
exports. The two native oracles require separate provisioning. Linux execution, hosted/toolchain
qualification, MiniCarson, release, live provider acceptance and T29 duration and load profiles
remain outside this checkpoint.

Commit, tree, exact ordered Git history, both complete diffs, commands, logs and cleanup are retained
under the Git-common rework handoff and its sibling `20261214T004410Z-rework-receipts`. Standard main,
the original review, the approved plan and dependency pins were preserved.

## Second Phase 1 correction

The independent verdict on `37584e3093757fdb9b7a094731e4584f323d7f44` was **CHANGES REQUIRED**.
The coordinator verified tree `d2435848c5df239bdf27754fc0d7456bcb08144e`, the approved plan,
review parent, shipped tag, previous rejected checkpoint and all three intervening saved patches.
The implementation stayed on `impl/LOCAL2`. User authorization covers corrections through T04 only.
[Run state](STATE.md#second-phase-1-correction) records the next gate.

### Reproduction and changes

Incoming review SHA-256 `50030fb743176980d292ce1be1006b87a0ec60594fb16bde5ab440fbc6bcc336`.
The independent replay ran in a disposable export after all 4,659 rejected Git blobs and the
review kit checksums matched. The initial selection of 13 permanent tests against that product ran
to completion with 98 issues across 12 failing functions. The intentional failed-registration
cleanup test passed. Some early grants caused multiple assertions. A compiler setup failure
and an earlier Foundation fixture that timed
out before transferring a response head are excluded. The corrected fixture requires a real
handoff and stalls after a 65,536-byte prefix on Foundation.

| Finding and acceptance | Observed on the rejected product | Correction and permanent controls |
| --- | --- | --- |
| 1 · AC-R08 | Closing a pending pull produced `rateRejected` and allowed a second unsafe POST. Shutdown before or during a pull produced false EOF on both native adapters. | The stream records natural EOF independently of terminal iteration. REST checks applicable framing, including missing, inconsistent and conflicting lengths. Only the complete live rejection can retry. The partial reply retains `possiblySubmitted`, a single send and the known block. See `ResponseCompletionRegressionTests` and `ResponseAdapterRegressionTests`. |
| 2 · AC-R01b, AC-R08 | Late 401, 403 and 429 migrations admitted at 3 instead of 30 seconds or 13 instead of 20 with one missing count. A 2-to-10 migration gave a third grant at 11. | A late merge compares both absolute horizons, intervals, limits and unrepresented debits independently. `RateWindowRegressionTests` exercises both directions, two grants at 10, denial at 11 and recovery at 20. |
| 3 · AC-R01b | After four cold claims in eight rows, the peer saw B at 11.5 and two C sends at 12. Both missing headers and joined uncertainty failed. This regressed from `97284b8`. | Revisit the pinned siblings on completion and uncertain release. Extend only windows that may already have rolled. Unresolved B holds both C attempts, timely J permits one and a send before both resets permits two. The tests cover equality at 11 and 12, independent majors and same-store recovery. |
| 4 · AC-R01a, AC-R08 | Refusing two declared bytes under a one-byte adapter cap lost 12 shared or global restrictions. | The gate retains one native response head for REST before size and transfer checks. After failure the original owner applies that evidence through the normal fail-closed authority path. Payload limits and uncertainty remain in effect. |
| 5 · AC-R01a, AC-R08 | Coalesced Foundation fields lost six restrictions in the matrix. The separate retry field and malformed-neighbor probes also failed. | Parse only the two relative fields as repeated numeric values, validate each through 30 days and retain the longest valid header or body delay. Check reversed order, malformed values, HTTP dates and both adapters. |
| 6 · AC-R01b, AC-R08 | Zero remaining on 401 and 403 at 1,000 and 1,001 ms allowed a grant at 2 seconds. | Accept the restrictive zero without acknowledging a debit or raising quota. Preserve expiry reporting, invalid accounting and stale-200 behavior. |
| 7 · AC-R09, AC-R02 prerequisite | Both occupied pools surfaced as a failed connection through typed REST. A safe read also retried. | A package-only classification preserves `NIOAdapterFailure.capacityExceeded` and `FoundationTransportFailure.admissionRejected` before transfer. The typed callback and safe read each make one refused attempt. Only the original held operation reaches the peer. |

A first implementation held an unaffected long sibling to second 33. The original F01
`rediscoveredHashRequiresTimelyConfirmation` recovery at second 32 failed. The bounded scan
above restored that assertion without weakening the 11/12-second case. Two additional cross-checks
failed on the intermediate product before repair. A late zero naming J failed to fence a plausible
H through the new reset, and an interruption between native receipt and transfer to REST lost
the head. `lateZeroOutlastsSiblingResets` and `interruptedHeaderTransfer` cover those paths.
The combined rerun passed all 182 selected functions.

Whitespace-only bucket names no longer confirm rediscovery. The REST fixtures bound registration
waits, join cancelled children and exercise setup failure. Fair FIFO at one active slot requires a
common coordinator. Two queues sharing a store arbitrate independently. The ownership actor
invalidates an overlapping acquisition before publication. Partition claims keep pins and credits
until finalization. No global FIFO, larger limit or extra per-retired-route registry was introduced.

### Candidate checks

Product and test commit `44c330d7814128502754c2d53614ec4d65d7dbf2`, tree
`5905129d36a36e5f3171d0df5d3f7b2ce579cf65`, directly follows the second rejection. All 4,662
tracked blobs matched before qualification. The native build reused its compatible private graph
after removing the independent fixtures. The default build used separate scratch. Runs used
Apple Swift 6.4.2, Xcode 27.2 (27B52), SDK 27.2, macOS arm64, Swift 6, debug builds, the unchanged
root lock and at most two Swift jobs. Tests ran serially with local fixtures and loopback peers.

| Local selection | Passed functions | Skipped | Executed cases |
| --- | ---: | ---: | ---: |
| T01 | 55 | 0 | 109 |
| T02 | 14 | 0 | 42 |
| T03 | 93 | 0 | 191 |
| T04 | 112 | 0 | 198 |
| Original review selector | 12 | 0 | 67 |
| New correction selector | 15 | 0 | 103 |
| Race group, each of eight runs | 6 | 0 | 12 |
| Native | 2,856 | 2 | 9,742 |
| Default Swift Build | 2,856 | 2 | 9,742 |

The selections overlap. Both inventories cover 2,858 unique functions in 356 suites and 34 modules.
The native event stream paired 7,759 parameter invocations from 873 functions and 1,983 ordinary
executions. The skipped native MLS oracles had no cases. Every original ID survived, including
the legacy F01–F06 controls. Fourteen added functions contribute 85 cases. Empty and blank bucket
observations add six more cases to the previous 9,651. The default per-module function, case,
suite and skip records agree with the native inventory. The native list SHA-256 is
`e6ab862967cffd4d9c1eb5841b20472d9e9395c7a2efd96ed7268ff550bdf96f`.

Both virtual weeks confirmed 5,040 eligible commands and 20,160 heartbeat acknowledgements each.
Each header shape confirmed 6,144 and both stable-major arms reached 300. The frozen cohort
confirmed 2,047 with 1,025 local refusals, the aged cohort all 3,072 and both recovery probes
succeeded. No Gateway scheduling code changed. Independent one- and two-slot probes preserved
A429, B, A, A2 for an unrelated eligible B. Genuine shared or global blocks kept B off the wire.
The 90 partition cases produced 30 preflight denials, 60 owned completions and 90 recoveries.

The independent matrix was added only to disposable exports, outside both full inventories.
The rejected product granted 18 early permissions. The new native and default replays each held
**48 of 48**, with zero early grants. These cover two adapters, three scopes, receipts at 999
and 1,001 ms and four response shapes. The other five outer controls checked Foundation traces
and distinct read deadlines. Forced registration failure joined both parked tasks with zero
retained owners, bytes, reservations, waiters or sleepers.

The standalone Foundation one-byte truncated-peer probe returned uncertainty with no headers
exposed to REST. The different route could proceed at +2 seconds in that control. The test that
actually receives a native head before shutdown verified the known restriction on both adapters.
The SDK cannot recover metadata withheld by URLSession. No exact bound on native Foundation
buffering or physical packet timing is inferred.

### Consumer, documentation and local tooling

- The earlier Gateway initializer compiled for the shipped and candidate sides. Both consumer
  receipts matched their T00 controls. The old exhaustive switch compiles on the tag and fails on
  the candidate only for the missing `.audio` case. The migrated executable returned `true false`.
  The legacy conformers, default witnesses and external snapshot initializer passed, including
  five committed and three reserved rows. The historical tag's `hostNUL` failure was not rerun
  or exempted on current code.
- The [T26 inventory](../../../Migration.md#200-work-in-progress) records that bare `store.reserve`
  and `rates.acquire` references need contextual types. Both untyped references compiled on the tag,
  both were ambiguous on the candidate and the typed alternatives compiled. Bare policy and
  snapshot initializers compiled. The public macOS snapshot has 14,946 symbols in 33 modules.
  Its SHA-256 `0b4c0c0caf6889b215b97cd8f009a093bd3b71adc01d637d09b79afa50738f52` matches
  the second rejected checkpoint, so its approved-base comparison still applies. Relative to
  that base there are 25 added IDs, one changed fingerprint and no removals. Against the local
  tag the comparison finds 87 additions, two changed fingerprints and no removals. The local
  policy requires a major increment. T26 must still decide the complete consumer migration.
- Source preflight, the 12-component inventory, disjoint assignment across 34 test targets and
  product isolation passed. The graph reported 33 products, 33 source targets, eight pinned
  packages and 845 imports. The split-pool example typechecked, 32 DocC listings matched, and
  RESTOnly, GatewayBot and DSLBot built independently. All three DSLBot tests passed. Its
  offline run produced one callback, zero registration requests and zero retained resources.
- Browser tests passed 38. CI helpers passed 743 of 749 with six Linux-only process tests skipped.
  This includes both consumer-driver tests. Release helpers passed 236, load helpers 56 and
  developer tools 106 with 645 invocations. The locked artifact SDK was installed offline.
  Existing compiler deprecation and redundant `try` warnings and the pinned npm glob deprecation
  remain separate from strict DocC diagnostics.
- The first callable audit found two missing getter comments. Commit
  `699720f9ebc4af0cae4df563ee858fd90c2a4b9d` changed just those comments and formatting in
  `BodyStream.swift` and `HTTPTransport.swift`. The complete diff, parse and unchanged code
  tokens were checked. The audit then covered 11,084 callables in 1,017 Swift files with zero
  missing comments. A clean graph attempt required the root test module. After building tests
  the affected 182 functions and 436 cases passed again and regenerated public graphs gave
  the identical normalized snapshot.
- Both authoring test runs preceded graph emission. Macros passed 34 functions and 124 cases,
  extensions six functions and six cases. Strict DocC built 36 modules with zero warnings.
  All 16,986 navigator routes matched render data, including 15 tutorial paths. All 19 changed
  pages and 124 direct topic destinations resolved. The checks included both snapshot initializers,
  default and required overloads, the submission gate, six guide texts and 33 embedded files.
  The cold authoring prerequisite remains open for the planned tooling work.

### Replaying this correction

The Git-common `20261214T004410Z-rework2-receipts` directory retains the exact scripts, filters,
red and green logs, comparisons, event streams and leaf ledger. See `replay/commands.md`,
`replay/gate.sh`, `replay/verify.sh` and `checks/selectors.txt`. Run in disposable exports
with pinned caches, remote Git disabled and no credentials. The native runs used
`swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests`
and `swift test` with the same variant, `--skip-build --no-parallel --event-stream-version 6.4`
and a distinct event file per selector. The default runner used
`swift build --force-resolved-versions --jobs 2` and `swift test --force-resolved-versions --jobs 2 --no-parallel`
with its own scratch path. Both event reconciliation and per-module comparison are required.
The incoming independent review and commands remain separate from implementation evidence.

Known shared cache and scratch usage began around 13 GiB. One graph ran at a time. The coordinator
reviewed aggregate usage around 16 GiB with 295 GiB free and released completed products between
variants. The Git-common handoff records final cleanup and the exact review candidate.
No independent acceptance, hosted or Linux qualification, native MLS oracle, device check, live
provider test, adoption, binary compatibility, T29 endurance, publication or release is claimed.
