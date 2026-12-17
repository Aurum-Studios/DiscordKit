<!-- copyright:begin
File: Docs/Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-2 · Acceptance and evidence ledger

[State](STATE.md) · [Implementation plan](../../../Plans/LOCAL-2.md) · [Independent review](../../../Reviews/LOCAL-2.md) · [T28 local evidence](#phase-8-t28--bounded-progress-and-joined-shutdown)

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

## Third Phase 1 correction

User authorization covers one local T00–T04 correction on the same run and branch. The
independent verdict on `dd913aebfd277e77d250480d86aee8c4d664327d`, tree
`fecb8c2767ba1a3b225d342d66477b2749cfa42f`, was **CHANGES REQUIRED**.
The incoming review document’s SHA-256 is
`035a22f66c90ddcc7ac116e0a3de3d524bac4d0e6aa26ca2d8d1343202f98d62`.
The approved plan, original architecture review, four earlier handoffs, their receipts
and both independent review bundles remain intact. C1–C9 refer to this latest verdict.

### What failed and what changed

Before editing the product or its tests, the coordinator verified all 4,662 blobs in
a private export of the rejected commit. All eight programs reproduced the incoming
633 scenarios and 1,631 observations. Seven output sets matched byte for byte.
Only elapsed time differed in the direct URLSession observations. The original
`observations.py` checks the rejected behavior. A separate checker requires the same
distinct inputs and corrected outcomes. It fails on the preserved early grant at second 13.

| Finding | Original observation | Regression and disposition |
| --- | --- | --- |
| C1 · AC-R08 | Four short Foundation 429s allowed a second POST. Positive lengths without a body could also become definite rejection. | `peerFINRequiresCompleteRejection` and `codingDoesNotProveCompletion` require a complete transfer. One of two bytes, repeated identity, blank, unknown, gzip, missing streams and an incomplete gzip trailer keep uncertainty. A complete raw or verified decoded rejection may retry while live. |
| C2 · AC-R01a/b | A cold hash-only 429 lost a reset at 30. Two possible sends could leave a third grant in a two-unit window. | `coldRejectionPreservesReset`, `migrationKeepsEitherReset` and `mergedDebitsStayCharged` cover both directions. Absolute timing survives missing counts. Each allowance includes its own sends and accounts for unrepresented sends on the other row. |
| C3 · AC-R01b and AC-R08 | An older success could reopen admission at 13 instead of 30 or at 11 instead of 20. | `priorReplyCannotShortenMigration` and `priorReplyCannotRaiseRefill` reverse receipt order, counts, tighter side and partial fields. Already admitted owners cannot relax a merged limit or interval, even when repeating the prior hash. |
| C4 · AC-R01b | With 13 rows, an indirectly moved alias retained a contradictory hint and granted at 3. | `movingAliasesReconcilesHints` covers 12 and 13 rows and both reporters. The store checks retirement and every moved alias. Hints cannot supersede pending observations or unconfirmed sends. Another major progresses. Recovery at 32 uses the original store. |
| C5 · AC-R01a/b and AC-R08 | Combined duplicate fields produced 39 early grants per 220-row run. | `repeatedRateFacts` and the separate matrix exercise both adapters. Scope restrictions combine, zero wins and ambiguous counts cannot grant credit. Disputed hashes hold possible spend across the affected identity and major. Only an unambiguously shared 429 avoids invalid counting. |
| C6 · AC-R08 | Both destinations accepted a prematurely closed source as an empty or one-byte POST. | `UploadCompletionTests` and `interruptedMultipartFile` check the original producer, each wrapper and both submission boundaries. Pre-closed sources, owner shutdown, mid-pull closure, errors and cancellation leave the gate unspent. Natural empty and full echoes succeed. |
| C7 · AC-R01b and AC-R08 | An outstanding operation could recreate H after a late 401/403 zero moved H to J. | `recreatedFormerHashKeepsZero` checks both orders, the 429, positive counts, expired 200, unrelated progress and recovery at 31.001 seconds. The restriction covers plausible aliases even after H reappears. |
| C8 · AC-R01b and AC-R09 | A waiter missed second 4 despite confirmation of eight spare units at second 1. | `siblingConfirmationWakesParkedOwner` rechecks transient in-flight conflicts at the fairness interval. Only the store grants. The eligible caller progresses by 1.02 while uncertain and depleted controls remain restricted through 61. |
| C9 · AC-R01b and AC-R08 | A late cold alias made a ten-unit bucket behave like a one-unit bucket. | `startupIsNotMeasuredQuota` and `priorCountDoesNotTurnStartupIntoQuota` require eight current grants and ten on refill. A measured one-unit ceiling remains binding. `reportedLimitOnlyTightensLateMigration` distinguishes a tighter server ceiling from an unsupported increase. |

The partition retains the logical keys and their credits until the last owning claim
finishes. The reserve loop consumed only the retry instant, so preparation now computes
one key union and returns that instant directly. The ownership actor still verifies
the complete token and the acquiring version. One revocable flag per partition guards
grants that used hints. There is no new per-retired-route registry. The outer Gateway
FIFO key, callback provenance, public snapshot constructors and legacy witnesses are unchanged.

### Additional controls and interpretation

- The initial overlay on the rejected product ran 20 failing functions, 163 invocations
  and 326 issue records. Two records were a fixture comparison. Parsing 8.8 seconds
  and adding 1,200 ms landed 768 attoseconds above 10 seconds. The corrected stale-200
  assertion forbids an early reset and permits less than a nanosecond of conversion
  rounding. A second rate overlay against unchanged rate code in `4b2454a` ran 15
  failing functions, 111 invocations and 158 issues, including a publication race.
- In the one-byte stall on this Mac, the direct bytes call threw `-1001` without a
  returned head. A separate task metrics observer saw 429 and the retry field.
  The second route could proceed at +2 seconds in that one Foundation arm.
  A timeout never authorizes replay. An adapter that already received a head passes
  it to the store once even if delivery fails. The metrics callback supplies no
  additional rate observation. Its availability and timing are platform-specific.
- A complete gzip transfer delivered two bytes from 22 wire bytes. A truncated
  23-byte transfer expanded to the falsely advertised 25 bytes. The task's decoded
  count alone cannot distinguish these. Foundation requests identity encoding by
  default and honors an explicit preference. See
  [transport completion](../../../Transport.md#http-submission-and-completion)
  for the verification rule, transfer-size trade-off and custom adapter obligations.
- The standalone framing program's `decoded` label supplies two bytes, a length of
  seven and a coding name without actual wire evidence. It must stay uncertain.
  The permanent scripted positive case supplies a measurement, and the loopback
  fixture delivers actual compressed data. Both controls require natural EOF.
- The original C8 program observes the waiter and immediately jumps to its deadline.
  `ManualClock.advance` wakes due sleepers without running their tasks. The original
  results remain available. A separate program holds time at 1.02 until the child
  completes or registers another wait, with a four-second wall watchdog. The owning
  test uses the same synchronization and joins all children. A successful C consumes
  its provisional unit, so a fresh C at 4 then waits until 61 under pressure.
- Additional focused failures exposed unconfirmed refill learning, shortened late
  startup intervals and stale count-only floors. The corrected product preserves a
  real deadline without importing an assumed recurring capacity. The receipt separates
  intermediate failures from the corrected runs.
- Internal implementation QA reviewed `00d696f`. A short GET with status 200 failed before
  returning a stream on this host, so that setup supplied no forwarding evidence.
  Using the actual POST/429 FIN source reproduced all five QA cases with 51 issues
  in 28 invocations. Rebuilding the response, forwarding the stream into another
  upload, publishing during a pending move, withdrawing a hint after a debit and
  receiving a late lower limit now have permanent tests. An additional two assertions
  caught a distinct confirmed bucket inheriting its sibling's wait. Both directions
  recover independently after confirmation. This internal check grants no independent
  acceptance.

### Qualification of the corrected product

Product `c7187addfe74a1527b8ff07d47321bee6645c77e`, tree
`5bfc188406d65a3686169584f1a5607a905defa0`. All 4,662 blobs matched before the clean
build and after the temporary fixture overlays. Consumer documentation
`3795b29d31a0a13904a6f23a4e26a8630e35b49a` changes only `Docs/HTTP.md`, `Docs/Transport.md`,
`Docs/Migration.md` and `Docs/Changelog-Draft.md`. The handoff receipt verifies those
four files and the final records-only diff separately.

Local macOS 27.2.1 arm64, Xcode 27.2 (27B52), macOS SDK 27.2, Apple Swift 6.4.2,
Swift 6 debug, SwiftPM tools 6.4, Python 3.14.0. Git used pinned local objects with
remote protocols disabled. The root lock SHA-256 remains
`dd6c86faf979e3b991553d84ae0b378105629a3a010d71f842ed84dda9bf263c`.
Builds ran serially with two Swift jobs and tests ran without parallel execution.

| Selection | Passed functions | Skipped | Failed | Executed cases |
| --- | ---: | ---: | ---: | ---: |
| Native root | 2,887 | 2 | 0 | 9,955 |
| Default Swift Build | 2,887 | 2 | 0 | 9,955 |
| T01 | 55 | 0 | 0 | 109 |
| T02 | 14 | 0 | 0 | 42 |
| T03 | 97 | 0 | 0 | 215 |
| T04 | 116 | 0 | 0 | 222 |
| Original review selector | 12 | 0 | 0 | 67 |
| Second correction selector, expanded coverage | 41 | 0 | 0 | 290 |
| New functions | 31 | 0 | 0 | 213 |
| Affected union | 213 | 0 | 0 | 649 |
| Original races, each of eight runs | 6 | 0 | 0 | 12 |
| Additional races, each of eight runs | 13 | 0 | 0 | 101 |

The filters overlap. The union also includes all members of the original review and
both race filters. Each selection is reconciled to its own run, including the source
suffix used by Swift Testing. The full inventory contains 2,889 functions in 357 suites
and 34 modules. The two unprovisioned native MLS oracle tests,
`MLSNativeDAVEInteropTests.initialCandidateAcceptedByMLSpp` and
`MLSLibDAVESelectionTests.selectsEitherApplicableCandidate`, executed no cases.
The 901 parameterized functions contributed 7,969 invocations. The remaining 1,986
executions were ordinary functions. Both runners produced the same ID set in different orders.
The native inventory SHA-256 is
`cc2479ab29ca80b44bfbcfc1482acdfc22964344cdca7412865df25e6ffe3902`.
The default inventory SHA-256 is
`627a34ae69a4791ec31ea4183c121cdfe7b4a173bafd8c2cdded4c9fcbc17ab7`.

The 2,858 incoming IDs retain their original outcomes and 9,742 invocations. The
additions comprise 24 HTTP functions with 149 cases, six NIO-target functions with
62 cases and one Foundation function with two cases. Thirty additions have captured
failures before repair. The other characterizes the new measurement hook when no
comparable count is available. Supplemental programs and test-only overlays never
enter the root totals.

The historical ledger separates fresh executions from the three archived rejections.
The first sealed log and inventory preserve 2,834 IDs and 9,597 cases, including both
capacities in `earlierReceiptWins`. The earlier `final-native` directory predates
that expansion. The second checkpoint retained all first-checkpoint results and added
ten functions with 54 cases. The third added 14 functions with 85 cases and six more
cases to `missingSiblingObservationCannotRefundLearnedQuota`. The current runners
retain every third-checkpoint ID, outcome and invocation count.

For native execution the package parser and a second event reader checked unique
registration, completion or skip, suite membership and actual invocations. For the
default runner the module logs supply the suite paths, argument starts, final case
counts, passes and skips. All 34 modules and all 2,889 outcomes mapped uniquely to
the native identifiers. There were no extra, missing, duplicate or failing functions.

With and without rate headers the accelerated weeks each confirmed 5,040 callbacks
and 20,160 heartbeats per runner. All four header shapes confirmed 6,144 each.
Repeated and distinct channel operations both reached 300. Including a successful
recovery probe, the frozen cohort confirmed 2,048 with 1,025 local refusals and the
aged cohort confirmed 3,073 with zero refusals. Under contention the single held POST
and one local refusal left no uncertainty or authority failure. With one or two
wire slots an unrelated B followed the first A rejection before A retried and A2
started. Shared and global blocks kept B off the wire. Only one coordinator provides
this ordering. Shared store authority does not imply FIFO across coordinators.

### Earlier findings and independent programs

The old selectors were retained verbatim. The separate programs matched the complete
previous outputs for all 24 pool, 25 scheduling, 33 timing, 85 rate and one split-threshold
record. The last record covers 90 scopes with 30 preflight refusals, 60 completions and
90 recoveries. Tests on the current revision also exercise cancellation, altered or
duplicate reservations, independent rows and authority loss.

| First review | Retained control |
| --- | --- |
| F01 | After retirement, missing or malformed counts, blank hashes and uncertain releases cannot refund a possible debit. A timely distinct hash permits progress. Depleted arms recover at 32. |
| F02 | One outstanding send carries across a credential or outbound-IP global refill even when completion first observes it. |
| F03 | Relative delays of 86,400, 86,401, 172,800 and 2,592,000 seconds still bind. Invalid and out-of-range competitors cannot shorten them. |
| F04 | Late restrictions retain the longer interval and smaller capacity. Stale successes cannot teach a positive allowance. |
| F05 | Reset-only shared, credential and egress restrictions hold through the relative deadline on timely and late observations. |
| F06 | At 999, 1,000 and 1,001 ms REST dispatched once in each arm. Foundation issued 1, 0 and 0 permitted submissions. Peer counts were identical to submissions. |

All seven second-review controls were exercised again.

1. Forced close and incomplete 429 responses keep possible submission. Natural completion
   permits retry only while live. Repeated close joins cleanup.
2. Partial counts and tighter limits survive late migration in both directions.
3. Two concurrent C attempts at second 12 transmitted twice with B just before second 11.
   At 11, 11.001, 11.5, 11.999 and 12 the counts were zero for missing or uncertain
   evidence and one for confirmed J on a live B grant. With a nine-second lifetime B
   expired before transmission at 11 and 11.001, and both C attempts reached the peer.
   All families allow independent progress and recover at 22.
4. Both adapters retain a known restrictive head across declared and streamed limits,
   caller overflow, later closure and transfer loss. A thrown call that never supplied a
   head is recorded separately above.
5. Combined delays work in either order against malformed and oversize neighbors, HTTP
   dates, competing fields and a longer body delay.
6. Late 401 and 403 zeroes survive both receipt orders and repeated fields. Positive
   counts and expired successes have distinct controls.
7. The only pool request was the held exchange. NIO `capacityExceeded` and Foundation
   `admissionRejected` survived typed preflight with no new submission.

The original 48-case matrix had 18 early grants on the earlier rejection. Both
current runners held all 48 restrictions across two adapters, three scopes, 999 and
1,001 ms receipts and four response shapes. The additional 220 cases per run
distinguish Foundation's combined fields from NIO's separate fields.
The incoming 39 early grants fell to zero.
The two native replays and the separate default replay matched row for row.
Each run retained 204 restrictions, 16 legitimate stale-success grants, 220 single
requests and 220 recoveries.
The independent invalid counter held for 600 seconds. Conflicting fields have separate
owning tests. The policy can impose a longer wait when contradictory fields prevent
safe separation.

The corrected expectations check all 633 distinct inputs. The window, turnover, sibling
and framing groups ran three times each. Heads, wire bodies, uploads and metadata ran
twice each, giving 1,631 observations with the synchronized C8 variant. The original
immediate jump still produced three deadline results on the corrected tip, with no
parked owner at 1.02. With the barrier the same three trials granted by 1.02.
With the identical barrier on the rejected product, the owner remained parked at
1.02 and missed the deadline in all three runs. The exact barrier diff and both
outcomes are retained for review.

The separate forced setup failure joined both tasks with no remaining lease, byte,
reservation, waiter or sleeper.

### Package and local tooling

Source preflight covered 12 components and the 34 declared root test targets. Actual
SwiftPM discovery separately confirmed the inventory. The evaluated graph has 33
products, 33 source targets, 366 source files, 846 imports and eight resolved packages.
The correction changed no manifest, policy, lock, Gateway implementation or release
baseline. The original two NIO test dependencies and corresponding manifest digest
remain the only manifest and policy differences against the approved plan.

| Offline check | Passed | Skipped | Detail |
| --- | ---: | ---: | --- |
| Browser bridge | 38 | 0 | Node 24.22.3 |
| CI helpers | 743 | 6 | macOS excludes Linux process-group and session cleanup cases. Both consumer-driver tests passed separately and are included here. |
| Release helpers | 236 | 0 | Local fixtures only |
| Load helpers | 56 | 0 | Local fixtures only |
| DiscordKitTools | 106 | 0 | Eight suites, 645 invocations |

Node 24.22.1 and npm 11.19.1 installed 250 pinned artifact SDK packages from cache
with lifecycle scripts, audits and funding prompts disabled. The existing `glob@10.5.0`
deprecation was reported. The callable audit found zero missing comments across
11,143 explicit declarations in 1,017 Swift files. This checks presence. The rendered
guides and contract changes were also inspected.

The macro suite passed 34 functions and 124 invocations. The extensions passed six
functions and six invocations. Each test run preceded its symbol graphs. Both 0.15.0
authoring baselines matched, with five and 86 symbols respectively. Strict DocC used
the regenerated root and authoring graphs and merged 36 public modules with zero
warnings. All 16,986 navigator paths matched render data, including 15 tutorial paths,
33 embedded files and two tutorial images. The separate traversal from the library
reached 16,485 nodes with zero unresolved local topic routes. On the 19 DocC pages
changed since the approved base, 124 direct topic destinations and 34 distinct
inline topic links resolved. The rate, Foundation, NIO and adapter guides
were checked in rendered form, including the link to `fairnessInterval`. The public
snapshot initializers, default protocol witnesses and submission gate remained
reachable. All 32 DocC example listings matched their sources.

RESTOnly, GatewayBot and DSLBot built as separate packages. DSLBot passed three
tests and the offline run reported one HTTP callback, zero registration requests
and zero owned resources at shutdown. RESTOnly and GatewayBot were built only.

### Fresh T00 comparisons

Three independent Git exports used the same Apple Swift compiler, macOS 14 consumer
target, SDK and lock. The saved receipts match the original T00 consumer controls.
Only the old tag's full test suite required an outer localhost-only network profile.

| Native root | Functions | Passed | Skipped | Failed | Executed cases |
| --- | ---: | ---: | ---: | ---: | ---: |
| Local `v1.1.69` at `8bfc38b` | 2,713 | 2,711 | 1 | 1 | 9,332 |
| Approved `ba8fbca` | 2,800 | 2,798 | 2 | 0 | 9,529 |
| Corrected `c7187ad` | 2,889 | 2,887 | 2 | 0 | 9,955 |

The tag reproduced one `requestValidation` issue on `hostNUL`. NIO returned
`connectionFailed` where the test expected `invalidRequest`. This is a historical
failure. No exemption applies to the product. Its two runners each passed all nine
request-validation cases. The tag skipped the native MLS++ oracle. The approved
base and product skipped both unprovisioned MLS oracles.

The legacy Gateway initializer compiled on all three exports. The old exhaustive
switch compiles on the tag. On the approved and corrected revisions its diagnostic
identifies the missing `.audio` case. The migrated classifier returned `true false`.
Missing modules, invalid setup flags and a second type error fail the diagnostic
control. Earlier conformers, default witnesses, old policy and snapshot constructors,
the additive snapshot with five committed and three reserved entries and the split
example passed. Bare `reserve` and `acquire` references compile on the tag. The
current overloads require a contextual type. Typed references passed. The existing
[migration inventory](../../../Migration.md#200-work-in-progress) remains open for T26.

The normalized public graph contains 14,946 symbols and 20,447 relationships in 33
modules. SHA-256 `0b4c0c0caf6889b215b97cd8f009a093bd3b71adc01d637d09b79afa50738f52`
matches the prior product and accessor snapshots. Against the tag there were 87
additions, two changed symbol fingerprints, 106 added relationships and no removals.
The local compatibility check requires a major increment. Against the approved base,
25 symbols and 26 relationships were added. One initializer fingerprint changed.
No symbol or relationship was removed.

Both current root builds emitted the same 19 distinct Swift source warnings as
the approved base. These concern deprecations and unnecessary
`try` expressions. The SwiftPM notice for the requested native build system and
the npm deprecation are separate from strict DocC diagnostics. No release baseline
or version was changed.

### Execution notes and handoff

The coordinator used `git archive`, `--force-resolved-versions` and `--jobs 2`.
Native added `--build-system native --disable-experimental-prebuilts`, built tests
and ran serially with version 6.4 event streams. Default Swift Build used its own
empty scratch directory. Both ran `swift test --no-parallel`. Exact flags, filters,
repetitions, historical failures and per-ID receipts are under Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-rework3-receipts`. Start with
`replay/commands.md`. The read-only receipt checker can recount both runners
without a compiler or checkout.

The initial export guard stopped on SwiftPM's generated nested build markers.
After verifying the marker names and package ownership, the coordinator replaced
the disposable export and rechecked all blobs. Later, editing the private driver
to add the default metadata replay while the native loop was running caused a
trailing shell parse error after release. The phase log records the failed process.
A fresh syntax check and a separate readback confirmed every native phase’s results,
all 24 filtered runs, setup cleanup, overlays, graph and consumer controls. Subsequent
stages ran with a stable driver. The original records remain available.

Before the build the measured roots already exceeded the 20 GiB starting budget.
The coordinator recorded a temporary 33 GiB aggregate ceiling, counting unrelated
work and prior evidence too. At the later measured footprint this allowed
3,249,428 KiB for the pass. The largest sampled private use was about 3.06 GiB
during default overlay verification. Free space stayed above the 10 GiB reserve
at every sample. Builds ran one at a time and released owned products between
variants. No unrelated output or shared cache was evicted.

The final commit updates this ledger, `STATE.md` and `Docs/Verification.md` only.
The sibling Git-common handoff records the final SHA and tree, verifies predecessor
evidence and names the two worktrees retained for fresh independent review.
Local macOS evidence does not qualify Linux, devices, a hosted build, live service
behavior, wall-clock endurance, binary compatibility, production adoption or release.
This pass stops at T04. Phase 2 requires independent acceptance of the exact candidate
and separate authorization.

## Corrective plan amendment

The starting implementation tip for this plan-only update is
`9d921611dc142f822ac68f902993842d2b6eebf0`. Its interrupted independent
review did not issue an acceptance receipt. Reproduced counterexamples D1–D6
are now self-contained in the [Phase 1 corrective acceptance](../../../Plans/LOCAL-2.md#corrective-acceptance-for-the-current-checkpoint):
incomplete original response transfer and forwarded upload (D1), unresolved
sibling debit across overlapping resets (D2), late former-hash recreation (D3),
parked eligible work after distinct confirmation (D4), unmeasured count becoming
a measured zero (D5), and loss of a complete body's 429 restriction at cancellation
or the JSON parse bound (D6). The observational probe counts and exact replay
inputs belong to the independent reviewer; their interrupted state is not a
passing gate. The implementer must create permanent failing controls on this
candidate and show corrected results with peer effects, recovery and both runners.

The plan amendment also requires T30 to reconcile every earlier F, second-review
and C finding alongside original R/Q and D1–D6, with exact tested revisions.
For T26, the current external compile inventory showed bare `store.reserve` and
`rates.acquire` references becoming ambiguous, while typed references compiled;
the plan now requires these consumer fixtures and a separate same-toolchain
shipped-tag CI producer. The release maintenance record was due 2026-12-13;
the 2026-12-14 local check failed. The plan requires a genuine post-soak
freshness check and exact candidate reconciliation. These are requirements,
not completed product or hosted qualifications.

No Swift, build, external provider or tracker command ran for this amendment.
Documentation and Git hygiene checks, the explicit staged diff and the final
plan-only commit identity are recorded in the surviving post-commit handoff.

## Fourth Phase 1 correction

The corrected product is commit `6002137270dc0ae609376f1abb66cbd153fddecd`
on `impl/LOCAL2`, parented by the plan amendment `9bdde31800a6ffa8a9e47046614c0691f42f4e62`.
Its tree is `21f912faf826fbe9088b44a5874fa6b40600013c`. The 26-file
implementation commit changes the T01–T04 HTTP authority, response completion,
Foundation adapter, behavioral tests and affected guides. The standard `main`
checkout stayed clean at approved `ba8fbca7a5ce75215bca20a478b6f4aba99275de`.
The interrupted review of `9d921611` remains observational evidence, not an
acceptance receipt.

### D1–D6 corrective controls

The rejected product was exported from `9d921611dc142f822ac68f902993842d2b6eebf0`
to an isolated temporary directory. Permanent test sources were overlaid there;
the exact overlay and compressed logs are retained under Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-rework4-receipts`.
Each red selector exited nonzero for the named behavior while its relevant
positive controls remained in the test. The same inputs pass on the corrected
product in the focused and full suites.

| Finding | Permanent red selector and observed old behavior | Corrected behavior |
| --- | --- | --- |
| D1 | `peerFINRequiresCompleteRejection` and `responseAsUploadKeepsFraming`: incomplete chunked 429 and forwarded upload produced 22 failed assertions across Foundation/NIO cases. | Foundation requires original end proof, keeps the unsafe mutation uncertain and refuses the forwarded upload; NIO's complete-chunk control remains usable. |
| D2 | `disputedDebitFollowsLaterSiblingWindows`: two failures when contradictory H/J evidence preceded sibling learning; `conflictingBucketFieldsRetainBothSiblingWindows`: eight failures through both native adapters and field orders. | A possible send stays charged through each plausible sibling's actual window, including later extensions, elapsed windows and hint withdrawal, with unrelated-major progress. |
| D3 | `overlappingLateRepliesKeepFormerHashZero`: two failures in late invalid-response orders. | Each live claim retains its admission-time bucket association; the former hash and moved hash remain restricted through the applicable zero, then recover. |
| D4 | `distinctSiblingConfirmationRechecksParkedPeer`: one failure because the parked REST request never reached its scripted peer before the deadline; zero and uncertain controls passed. | Related local completion rechecks the shared store and the peer sees the eligible request by virtual second 1.02, while actual zero and uncertainty still block. |
| D5 | `countOnlyOwnerDoesNotBecomeMeasuredZero`: five failures at the 0.999-second admission boundary. | Unmeasured counts expire independently of an open owner; the possible debit is charged once on merge. Timely, late, stale and measured-limit controls preserve exact grant counts. |
| D6 | `cancellationAfterEOFStillCommitsBodyRestriction` and `bodyDelayWithinResponseBudget`: one failure each, losing the complete body's global delay after cancellation or at 1,048,577 bytes. | Complete body evidence is finalized before propagating cancellation. Rate fields parse within the configured response cap; a parser or receive bound latches shared built-in authority unavailable after a conservative 30-day global observation, without replaying an unsafe mutation. |

The complete focused default command used `swift test --force-resolved-versions
--scratch-path /private/tmp/local2-current-default-build --jobs 2 --no-parallel`
with a filter covering `RateLimitStoreContractTests`, `RateTurnoverTests`,
`RateWindowRegressionTests`, `RateRetiredAliasRegressionTests`,
`AdmissionNotificationTests`, `RateResponseHorizonRegressionTests`,
`ResponseCompletionRegressionTests`, `ResponseAdapterRegressionTests`,
`UploadCompletionTests`, `EgressGlobalTests`, `MC29RateAccountingTests` and
`RateLimitTests`. It passed 11 selected native-adapter tests in two suites and
117 selected HTTP/rate tests in ten suites. This includes the reusable direct
and forwarding store contract, native loopback submission counts, exact-window
recovery, one-partition metadata pressure and the prior Phase 1 controls.

### Local qualification and limits

The host was macOS 27.2.1 arm64 with Xcode 27.2 (27B52) and Apple Swift 6.4.2.
The default full run used the compiled default scratch root and
`swift test --force-resolved-versions --skip-build --no-parallel`; it succeeded
across 32 test runs, 2,891 selected tests and 355 suites, with two opt-in MLS
tests skipped. The separate native run built tests with
`--build-system native --disable-experimental-prebuilts --jobs 2 --build-tests`,
listed test discovery from that build, and ran `swift test --skip-build
--no-parallel` with the same native flags. Native succeeded with 2,902 selected
tests in 357 suites, the same two MLS skips and no failures. Native discovery
included all newly named D1–D6 selectors. Both build roots were isolated and
the logged source/test contents match the clean product commit tree; the later
record update changes only documentation.

The DocC archive build emitted current symbol graphs, checked 32 example
listings, converted public modules with strict diagnostics and merged 36
public-module archives. The rendered index includes the changed HTTP,
Foundation, NIO and transport guides. Its first attempt used an invalid output
suffix; a second attempt found SwiftPM's generated package-test modules absent
from the documentation build roots. After building those root, macro and
extension test modules locally, the exact archive command passed. No generated
output was committed.

Source preflight, `Scripts/sync_copyright.py`, the 32 DocC example snapshots,
offline Knowledge Base link verification and `git diff --check` passed.
`node --test Browser/DiscordActivityBridge/*.test.mjs` passed 38 tests.
The first Python CI unit run had two `groupState: unknown` failures because
the sandbox denied process inspection. The process-supervisor module passed
with that inspection available, then the entire configured Python CI suite
passed 749 tests with eight skips. These are local mocked/offline checks;
no hosted provider write or publication occurred. The Git-common receipt
manifest gives SHA-256 digests for each compressed log and the red overlay.

This is a corrected local T00–T04 candidate, not independent acceptance.
Linux, hosted CI, Apple device, external rate-store deployment, wall-clock
soak, MiniCarson consumption and release remain unverified. The next gate is
one fresh read-only independent review of the exact corrected handoff tip
against approved `ba8fbca` and rejected `97284b8`, `37584e3`, `dd913ae`
and `9d92161`. Phase 2 still requires that review's acceptance and separate
authorization.

## Fifth Phase 1 review repair

The independent checkpoint review rejected `71fba1afe71a5099d0a52c643aa0b04b5305fb77`
against approved `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. Its
[CR1–CR5 findings](../../../Reviews/LOCAL-2.md#phase-1-checkpoint-review--14-december-2026)
belong to the existing T00–T04 scope. Product repair
`6db3c3833437d113e773e3daa0421755418eb4a9`, tree
`05788fb98bfde68a1412ad3c3d0770da6bea9d6d`, has parent `71fba1a`.
The source, test and same-phase guide changes are together in that 34-file commit.
No dependency or manifest changed. The standard checkout stayed on clean `main`
at `ba8fbca`.

### Failing controls and repair

| Finding | Independent red observation | Corrected outcome |
| --- | --- | --- |
| CR1 | `nativeCapClosesBodyOnlyGlobalEvidence` failed for declared and streamed 429 bodies on NIO and Foundation; each native receive cap left an unrelated shared-store reservation possible. | Both adapters identify response-limit errors. A 429 with unreadable body-only global fields records the maximum supported global hold and closes shared built-in admission before another coordinator can grant. |
| CR2 | `submittedCallbackCompletesAfterTokenCutoff` reported `deadlineAfterSubmission` for a timely callback whose response arrived at token equality. | Admission and first write use the token cutoff; the caller response deadline and original store observation lease allow joined completion. `tokenCutoffKeepsTimelyObservation` also prevents a new token send at equality. |
| CR3 | `bodylessResponseRejectsPayload` accepted or misclassified payload bytes for HEAD, 204 and 304. | The shared framing rule requires zero delivered bytes after natural EOF, preserving representation length metadata. Unsafe 204 protocol violations remain uncertain and are never retried. |
| CR4 | `oversized429ResponseChunkClosesAuthority` left the shared authority available after `TransportFailure.chunkTooLarge`. | The explicit per-chunk receive bound enters the same fail-closed 429 path. |
| CR5 | The added 205 case in `bodylessResponseRejectsPayload` accepted a payload from a custom adapter. | 205 also requires zero delivered bytes; catalog unlisted-status fixtures use an empty 205 body so they continue checking status classification. |

The first accepted red selector, with the three CR1–CR3 test names, failed with
13 behavioral issues in three suites on the rejected product. A first compiler
attempt could not access the sandboxed module cache; a fixture revision also
removed an unbounded wait before the accepted red run. Neither setup result is
counted as behavioral evidence. CR4–CR5 were then tested against the intermediate
repair, failing with two expected issues in one suite. The final five-selector
native run passed in three suites after the last source-comment edits. The
broader affected HTTP, adapter and catalog gate passed **223 tests in 17 suites**.
The catalog fixtures preserve their malformed schema checks on bodyful statuses;
the submitted unsafe 204 cases now assert uncertainty and 205 status fixtures
send a protocol-valid empty body.

### Qualification and limits

Both complete Swift runners used macOS arm64 and Apple Swift 6.4.2 with the
committed dependency pins. Native
`swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --skip-build --scratch-path /private/tmp/local2-review-build`
passed **2,907 selected tests in 357 suites**. The default runner used
`swift test --force-resolved-versions --jobs 2 --no-parallel --scratch-path /private/tmp/local2-review-default-build`
and its 34 test runs also totaled **2,907 selected tests in 357 suites**.
Each runner skipped the same two opt-in MLS interoperability tests and reported
zero failures. The final source comment changes had no behavior effect; the
five focused selectors were rebuilt and passed afterward on the committed tree.

The configured offline Python CI helper suite passed **749 tests with eight
skips**, and Node's browser bridge passed **38/38**. Source preflight validated
12 components and 34 root targets without claiming discovered leaves; it also
verified all 32 DocC example listings. Copyright coverage and `git diff --check`
passed. Offline Knowledge Base source verification reported zero link warnings;
it did not publish an article. Strict DocC conversion merged **36 public-module
archives**. Its first pass stopped at SwiftPM's unbuilt generated root package-test
module; `swift build --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --build-tests` in the documentation
build root resolved that setup dependency. The final archive was refreshed after
the last source-comment edits, and its rendered REST, Foundation, NIO and
transport guide routes were inspected. Its navigator index SHA-256 is
`f2e69199e2fc677ae887f41631649a7c696fc0e9f50ec680b6c1a52302868bcd`.

The Git-common receipt directory
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-review-final-receipts`
holds 13 compressed red, failed-gate and green logs plus source preflight
receipts. Its checked `manifest.json` SHA-256 is
`3e63a543922765b230f1f42c60f6f90093a08b8cecd250f66b5cf8fdf9a970e8`.
The final DocC archive is retained outside Git for the independent review;
generated output is not staged. These are local mocked and loopback checks.
Linux, hosted CI, Apple devices, external rate-store deployment, seven-day
wall-clock soak, MiniCarson consumption and release remain unverified.
The next gate is fresh independent review of the exact record-only descendant
of this product before Phase 2 entry.

## Sixth Phase 1 review repair

The read-only re-review rejected `796ff83b325c704f1892c86b8088b69e1ec33ae5`
against approved `ba8fbca7a5ce75215bca20a478b6f4aba99275de` for
[CR6](../../../Reviews/LOCAL-2.md#independent-re-review-of-the-sealed-checkpoint):
a known final 429 head with an unreadable body could hide body-only global
fields. Product repair `9811f9b1836da0829b070c24fd23be41c01d3bc3`, tree
`a12b6aeae7d708ce02b96acc20ab6e5262ba3431`, follows that rejected tip.
No manifest, pin, runtime dependency or public `RateLimitStore` requirement
changed. The standard `main` checkout stayed clean at `ba8fbca`.

### Red controls and corrected contract

| Control | Rejected or intermediate behavior | Corrected observation |
| --- | --- | --- |
| `incompleteBodyOnlyGlobalClosesAuthority` and `cancelledIncomplete429ClosesAuthority` | Four real NIO/Foundation missing-end or failed-head-handoff cases and one pre-EOF cancellation left shared admission available at virtual second 2. The red selector had nine issues in two suites. | The unsafe POST stays uncertain, executes once and cannot retry. A known unreadable 429 head adds a conservative 30-day global hold and latches the shared built-in authority unavailable before a sibling grant. |
| `pending429HeadBlocksSiblingBeforeBodyEOF` | Both complete and incomplete held-body arms granted another route while the first 429 body was still unresolved. The red selector had two issues. | A synchronous final-head marker blocks shared reserve and grant publication until actual completion or the failure latch. A complete body applies its 30-second global field and recovers at equality; the incomplete arm remains unavailable. |
| `unavailableAuthorityKeepsPregrantedWireClosed` | After the last temporary marker cleared, an already granted second gate could begin despite permanent authority loss. The red selector had two issues. | The shared fence retains an irreversible unavailable bit across marker removal and rejects a later first-write claim. |
| `completedResponseInvalidatesPregrantedWrite` | After a complete restrictive 429, a previously granted, unspent second gate could begin inside the committed global delay. The red selector had two issues. | The completed 429 revokes affected active reservation IDs before clearing its head hold; an unrelated identity's pregranted gate remains usable. Revocations retire with their exact owners. |
| `submissionAuthorityRechecksDeadlineAtClaim` | The gate checked time before a synchronous shared-authority operation, then began at the inclusive cutoff. The red selector had two issues. | The shared claim checks cancellation and time again immediately before beginning the first write; a proven local refusal retains caller cancellation when it wins. |

The final NIO and Foundation head test
holds a real loopback 429 body while probing the shared store. NIO installs
its marker at the event-loop final head. Foundation installs it at the first
response tuple returned by `URLSession.bytes(for:delegate:)`; the platform API
does not expose a synchronous pre-return head callback in this adapter. The
pre-return interval is an explicit unqualified limit, not a proven exclusion.
An injected external `RateLimitStore` has no pre-completion head hook in the
current compatible protocol; it needs a separate shared fence or out-of-band
integration and a racing-sibling qualification before claiming parity.
Already begun writes cannot be recalled. A complete body beyond bounded JSON
parser resources still proves rejection; post-EOF cancellation commits actual
rate fields before returning. Existing complete-response, header, D1–D6 and
CR1–CR5 controls remain in the final suites.

### Exact local qualification

The widened native affected gate passed **117 tests in ten suites**, covering
the response, authority, adapter, turnover and prior corrective controls.
On macOS 27.2.1 arm64 with Xcode 27.2 (27B52), Apple Swift 6.4.2 and committed
pins, the complete native runner passed **2,917 tests in 357 suites** using
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel --skip-build
--scratch-path /private/tmp/local2-review-build`. The separate default
runner's 34 test runs totaled **2,917 tests in 357 suites** using
`swift test --force-resolved-versions --jobs 2 --no-parallel --skip-build
--scratch-path /private/tmp/local2-review-default-build` after building its
own test products. Both runners reported zero failures and the same two opt-in
MLS interoperability skips. Nonfinal full runs interrupted during patch review
were not counted as qualification.

The configured offline Python CI helper suite passed **749 tests with eight
skips**, and Node's browser bridge passed **38/38**. Source preflight validated
12 components and 34 root targets without claiming discovered test leaves;
32 DocC example snapshots, copyright coverage, offline Knowledge Base source
and link verification (zero warnings), and `git diff --check` passed. Strict
DocC conversion merged **36 public-module archives**. The rendered REST,
Foundation, NIO and transport guide routes were inspected. The final navigator
index SHA-256 is
`141c8bf9fb0013201a1b4847d3536ae5878f660d265899a37b3a6665ecb87c6c`.

Git-common `air-workflow/handoffs/LOCAL-2/20261214T004410Z-review-cr6-receipts`
holds 21 compressed red, intermediate and green logs plus seven source
preflight receipts. Each compressed/raw digest was read back; the checked
`manifest.json` SHA-256 is
`92cec8ae443473fa7acd011515e00517aec4cf8f373f6d53705375db3dd2985a`.
The final DocC archive is retained outside Git through independent review;
generated output is not staged. These are local mocked and loopback checks.
Linux, hosted CI, Apple devices, strict Foundation pre-return head exclusion,
external rate-store deployment, seven-day wall-clock soak, MiniCarson
consumption and release remain unverified. The next gate is an independent
exact-SHA review of the record-only descendant before Phase 2 entry.

## Accepted Phase 0–1 checkpoint

The fresh independent rate-store/coordinator and REST/transport reviews
accepted source product `9811f9b1836da0829b070c24fd23be41c01d3bc3`
against approved `ba8fbca7a5ce75215bca20a478b6f4aba99275de`.
The records review initially required two navigation fixes on `1e1b84d`,
then accepted exact clean descendant
`c4431ad8dd796711a3ee8e72ff92701ccda6e9af`. Its parent-to-tip diff
changes only the top links in this ledger and `STATE.md`; product inputs
remain those qualified above. The [accepted review receipt](../../../Reviews/LOCAL-2.md#accepted-phase-01-checkpoint-receipt)
and Git-common `air-workflow/handoffs/LOCAL-2/20261214T004410Z-review-accepted.md`
record the independent scope, exact trees and open limits. The local Phase 2
entry gate is satisfied. T05 implementation and all later qualification remain
open. The final documentation-only receipt has a separate exact-SHA read-only
verdict in Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-final-doc-review.md`.

## Phase 2 T05 — callback delivery certainty

**AC-R10** was implemented on `impl/LOCAL2` from clean checkpoint tip
`4fe07a135619fd6127e330145fff8ada6a54d058`. This is a local, offline
macOS arm64 test receipt. Apple Swift 6.4.2 from Xcode 27.2 on macOS 27.2.1
used the committed SwiftPM pins. No provider, tracker or network acceptance is
claimed. The implementation writer owns only the existing checkout's `.build`
reuse (1.7 GiB after the focused run); 285 GiB was available before its cold
build. Other cache roots and their ownership were not changed.

The pre-fix control `localRefusalLeavesPending` used a valid application-command
interaction, a zero-byte initial rate queue and the public REST response sink.
The original `RateLimitFailure.queueFull` and zero transport posts were
observed. The required selector below ran **39 tests in five suites** and failed
with exactly two expected assertions at
`Tests/DiscordInteractionsTests/InteractionRESTSinkTests.swift`: pending before
expiry and expired at exactly three seconds. A separate first sandbox attempt
failed manifest compilation because SwiftPM and Clang caches were unwritable;
that setup failure was not counted as red. The same command then ran with
authorized cache access and established the behavioral red.

```sh
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'InteractionRESTSinkTests|InteractionEncodingReuseTests|InteractionOperationFailureTests|BridgeTests|GatewayBusyResponseTests'
```

The fixed source routes one responder serialization through the validated
callback endpoint. Every normal claim has fresh joined submission evidence;
the trusted bridge binds initial and token deadlines to one socket-age sample.
An unknown legacy token horizon stays unknown to the rate authority. A complete
429 remains a rejection through cancellation, while a second handoff replaces
that evidence with possible submission. Busy refusal still permits one attempt.

The identical selector after the final source and test edits passed **42 tests
in five suites, zero issues and zero skips**. It included the local queue red
control, exact encoded-byte/byte-admission coverage, both REST sinks, held busy
ordering, busy at-most-once rate refusal, pre/post-write cancellation, a
definitely unsent manual retry, 429 followed by a canceled retry wait, and 429
followed by a lost second write. The latter is indeterminate with two posts;
the canceled retry is pending with one post. The intermediate manual-retry test
initially exceeded its one-minute suite limit because its virtual clock held a
provisional rate credit after a known unsent first attempt. Advancing that
finite one-second window before the explicit second claim fixed the fixture;
the final selector above is the passing receipt. Existing bridge tests cover
continuation invalidation and token expiry. `Docs/Interactions.md`, the
RespondingToInteractions DocC guide and the changelog draft record the behavior.
`python3 Scripts/sync_copyright.py` reported zero drift and `git diff --check`
passed before staging. Full local and documentation gates, independent review,
Linux, hosted and native-device qualification remain for the checkpoint owner.

The next full interaction-lifecycle selector exposed one stale T05 test expectation:
the public custom sink's bare `DiscordError.validation` had been treated as a
definite no-send, despite supplying no submission proof. The conservative T05
contract leaves that case indeterminate. `initialFailureEvidence` now expects
indeterminate for this custom-sink arm and checks that a second callback and
continuation are blocked. This test alignment is separate from T06's claimed
auto-defer race and was checked with the `initialFailureEvidence` selector.

### T05 normal Gateway adapter coverage correction

An independent read-only inspection of sealed T05 `7850750b0c4e69f12d72d1b0d775ce79b4a3a536`
found that its new failure controls exercised the public REST sink, while the
normal `BotServiceAdapter.responseSink` had only success and one ambiguous-write
control in `BridgeTests`. No source defect was confirmed. Two new normal-adapter
controls use the existing bridge fixture: a zero-byte initial queue preserves
pending with zero posts until exact three-second expiry, and a completed 429
followed by loss of the second wire attempt remains indeterminate with two
posts and no fallback replay. Both verify released admission; the fixture's
initial rate and retry policy are now injectable without changing defaults.

The same five-suite T05 selector shown above passed **44 tests, zero issues and
zero skips** on the corrective working tree based on `7850750`. The first build
attempt stopped before tests on a compile error in a parked, unrun T06 red
control in another test target; that test expression was corrected and the
identical selector then passed. This was a setup failure, not an AC-R10 failure.
The T06 control remains outside the T05 selector and commit. The correction
adds tests only; it makes no product or guide behavior claim beyond the T05
receipt. Full checkpoint gates and independent review remain pending.

## Phase 2 T06 — joined automatic deferral

**AC-R11** resumed from T05-aligned `impl/LOCAL2` tip `7ffb309` in the same
worktree. The pre-fix `handlerFinishesAfterDeferralClaim` control held the sink
after the timer had started its initial callback, then returned handler value
42. Before releasing the sink, the old wrapper had finished and its eventual
responder state was not acknowledged. The exact required selector below ran
**39 tests in three suites** with **two intended failures**, both in that
test: the pre-release `!wrapperFinished && sinkCalls == 1` assertion and the
final acknowledged state. The stale T05 custom-sink expectation discovered by
an earlier first run was separately aligned and committed at `7ffb309`; it
passed all six parameter cases before this clean T06 red.

```sh
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'InteractionLifecycleTests|InteractionHTTPApplicationTests|ApplicationLifecycleTests'
```

The responder now has one synchronous actor-isolated callback claim shared by
manual and automatic response paths. The timer reports wake only; the parent
arbitrates that event against a captured handler `Result`. A claimed callback
is delivered and joined before returning the handler result. A delivery
failure cancels and joins unfinished handler work and wins over a simultaneous
handler error; its secondary handler family and outcome are emitted as fixed
diagnostic fields without error text. True owner cancellation propagates after
cleanup with T05 response certainty intact. A prior manual claim suppresses
the timer. An already expired state fails instead of being mistaken for a
manual winner. Inline HTTP consumes one response slot and sends no fallback
after a claimed callback entered it.

The identical selector after final source and test edits passed **44 tests in
three suites, zero issues and zero skips** on the T06 working tree. Controls
include claimed delivery after handler value 42; handler error after claim;
ambiguous sink with handler success and with a simultaneous handler error;
closed `application` secondary category; owner cancellation; exact cutoff;
a delayed timer wake after an explicit expired snapshot; manual response
victory; and inline HTTP success/failure with one reserved response and no
fallback. The command host lifecycle control confirms a competing
application-level timer is rejected while its ordinary signed path still
responds once. Every added test checks child timer/admission cleanup.
`Docs/CommandResponses.md`, `Docs/Interactions.md`, the interaction DocC guide
and changelog draft reflect the behavior. `python3 Scripts/sync_copyright.py`
reported zero drift and `git diff --check` passed before staging. This is
offline macOS arm64 Swift 6.4.2 local evidence; the checkout-local `.build`
reuse remained 1.7 GiB with 283 GiB free. Full checkpoint gates, independent
review, Linux, hosted, Apple-device and live consumer qualification remain
separate.

## Phase 2 T07 — trusted intake and ordered projection

**AC-R02a** resumed from clean `impl/LOCAL2` predecessor
`38d89894b6b263bfef49e5d9a90451bece4ce1d9` in the existing worktree.
The pre-fix `trustedOfferDuringPriorProjection` held READY projection while the
real shard queued its later interaction. With the serial path still selected,
the required three-suite selector below ran **20 tests in three suites** and
failed at the one intended assertion: the private offer remained zero while
prior projection was incomplete and public publication was empty. The first
sandboxed command could not write SwiftPM/Clang caches and ran stale compiled
tests; it is a setup failure, not red evidence. The authorized native run
compiled the new control and established the behavioral red.

```sh
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'ClientRegressionTests|ClientCacheProjectionTests|BridgeTests'
```

The package-only split mode retains the serial default. Per opted-in shard, a
single raw intake child reserves one additional bounded ordered entry before
offering an interaction privately, then commits it for the separate projection
child. The latter projects and publishes one public copy in arrival order before
advancing a checked run-local `UInt64` ordinal. Private copies carry the
required predecessor and a live progress/generation read; public copies strip
that capability even though their receipt-age observation survives. The shard
captures readiness at socket receipt before lease validation. Higher-sequence
interactions received before READY or RESUMED are projection-only with the
fixed `recoveryAgeUnknown` reason. Failed transfer, failure or Stop closes
admission and discards queue retention; normal intake EOF drains committed work
before exit. The aggregate budget charges the additional event/byte ceiling
only for split mode and rejects overflow or failed resize atomically.

The exact selector above passed **25 tests in three suites, zero issues and zero
skips** after the final source/test edits. The widened affected selector also
passed **115 tests in ten suites**:

```sh
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'ClientRegressionTests|ClientCacheProjectionTests|BridgeTests|ClientTests|GatewayConsumerTests'
```

Controls hold an earlier projection past three seconds plus one nanosecond and
show a private offer with incomplete predecessor, no public copy before
release, original age, ordered public copies afterward and invalidation after
Stop. Another shard projects independently while the held shard processes a
heartbeat ACK. A two-generation peer supplies a valid pre-RESUMED command and
a later valid live command: only the live one is privately offered, it gets
one confirmed HTTP 204 callback on the exact interaction/token path, and a
second initial callback is refused. The pre-RESUMED command appears once in
public order with RESUMED and the live command, with zero private effects or
callback posts. Separate Stop controls cancel/join a provisional private
offer and an active projection. Direct queue controls prove held-entry count,
byte boundary, normal EOF drain and zero retained bytes; budget controls
prove serial/split charges, maximum-integer overflow and failed-resize
atomicity. The earlier serial bridge expiry control remains in the selector.

The root package manifest adds existing DiscordInteractions and DiscordModels
products to the `DiscordClientTests` target for the valid callback control; no
runtime target, dependency pin or release contract changed. `Docs/Client.md`,
the SupervisedClient DocC guide and the changelog draft describe the extra
budget, dependency direction and package-only status. The 32 DocC example
listings and copyright coverage passed. An initial standalone curation check
found no emitted symbol graphs; the documented archive builder emitted fresh
graphs, passed curation and strict DocC conversion, then merged **36 public
module archives**. The rendered SupervisedClient route was found at
`data/documentation/discordclient/supervisedclient.json` with its expected
title. This is local macOS arm64 Apple Swift 6.4.2/Xcode 27.2 evidence with
committed SwiftPM pins, not native-device, Linux, hosted, consumer or release
qualification. The widened suite and DocC archive build used the existing
checkout-local build roots; one compiler job was admitted by the documentation
helper. Final checkpoint gates and independent review remain with the Phase 2
coordinator after T09.

The T07-owned merged archive (253 MiB) was inspected and released after the
strict build. The compatible checkout-local `.build` root is retained at 2.0
GiB for the next authorized Phase 2 task; 283 GiB remained free on the shared
filesystem. No unknown or other task's cache was removed.

### Exact T07 product receipt

The coherent T07 product, test, guide and first evidence commit is
`40295b2c95e4d77a5597c29eab6cd4a9ee8dbbf6` (tree
`517af2423424c82442f8524b8bbdc2a3eae3747c`), directly after verified
predecessor `38d89894b6b263bfef49e5d9a90451bece4ce1d9`. The worktree
was clean at that SHA. The exact three-suite selector above was rerun on this
committed revision and passed **25 tests in three suites, zero issues and zero
skips**. Its source and test contents match the earlier widened 115-test run;
the latter was not rerun after commit. The strict DocC build used the same
product and guide content before the commit. This record-only descendant
changes no source, tests, manifest or reader-facing guide.

## Phase 2 T08 · deadline-aware trusted admission

**AC-R02b.** T08 entered the existing clean `impl/LOCAL2` worktree at
`3b14748d6e31b2281cf7b334f916f430860e2d1b`, the T07 record-only tip.
The approved base is `ba8fbca7a5ce75215bca20a478b6f4aba99275de`;
the accepted T07 source product was `40295b2c95e4d77a5597c29eab6cd4a9ee8dbbf6`.
The coherent T08 source, test, API and guide commit is
`88a87e0379fa246a571bac4ea54d79c0c7cf02b8` (tree
`cfbf9f614eb03e6bdc2e0e2f8fbe525ae01d3a35`). T09 is next; this is
local implementation evidence, not independent checkpoint acceptance.

### Failing controls and correction

An isolated exact-`3b14748` export overlaid only
`Tests/DiscordBotDSLTests/GatewayBusyResponseTests.swift` (patch SHA-256
`d23076057316f68e152cb3795e15b7dc320523037355af8f9cf80afea672d16e`).
The native selector below, using separate owned scratch, executed **52 tests
in six existing suites** with exactly two intended issues:
`fifthCommandWithFourDeferredOwners` at line 124 and
`heldProjectionRefusesBeforeRoute` at line 149. Both expected a fifth
private callback after four confirmed type-5 defers; the legacy queue or
busy path had only four posts while the earlier reducer was held. No fifth
business route entered. The new `GatewayDeadlineTests` suite did not yet
exist on that base. A sandboxed initial attempt could not compile the
manifest/module cache and ran stale compiled tests. Two further fixture
attempts failed before the target assertion because the synthetic defers
shared one token/rate identity and a public type-5 defer has no `data` body.
Those setup failures are not red evidence.

```sh
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --scratch-path /private/tmp/local2-t08-red-build --filter 'GatewayDeadlineTests|GatewayBusyResponseTests|RecoveryTests|MC29GatewayTimingTests|EventHandlerOverloadTests|CommandRouterTests|CommandPolicyTests'
```

The explicit `GatewayInteractionDeadlinePolicy` selects T07 split intake.
The adapter requires receipt-time READY and the private projection
capability; a public copy with receipt age alone fails the private receiver.
The dispatcher decides once on predecessor, shard, local, FIFO-aware
shared, router and initial-ticket admission. Valid slash, user-menu and
message-menu commands can use one ephemeral mentions-disabled refusal
child. Full refusal/retained input, unsupported kinds and expired receipts
are counted without invented replies. The closed outcome keeps the **first**
blocking reason with joined delivery, including later expiry or ambiguity.
Malformed/foreign input remains terminal. A confirmed callback releases
only the initial ticket; the same application task retains other permits
until cleanup. The router's package reservation is single-use across actor
hops. The effect fence runs after preparation, policy/concurrency/middleware
waits and the terminal claim, and immediately before raw, typed or manual
family handlers. Pending work is exclusive at three seconds; confirmed defer
work uses the original 900-second token horizon.

Green controls cover the original two races, one refusal slot with sixth
unserved and seventh recovery, shared with spare local, router versus
initial capacity, serial versus concurrent same-shard dispatch, exact
retained count/encoded byte limits, autocomplete/unknown/foreign/malformed
and menu shapes, started autocomplete joined on Stop, pending and token
cutoff equality, predicate/middleware at −1 ns/equality/+1 ns, raw wrapper
delay, route reservation reuse, safe diagnostics, original receipt timing
and uncertain callback recovery. The O/M/A/P matrix ran **four singles,
six pairs and all four together**; an extra O+P loss arm proved no second
POST/fallback. Each row holds four confirmed defers, uses local 4/shared 8
with 16 configured shared waiters, and checks first reason, delivery, exact
four or five initial POSTs, zero fifth route entry and zero retained bytes,
credits and waiters after Stop. O holds and successfully joins the bot
coordinator's sole ordinary slot: this is **local ordinary-pool
saturation**. M fills live restrictive metadata in the fifth token's exact
shared-store partition until `metadataFull`. A holds four real callback
credits after the normal defers confirm. P holds the prior projection.
Separately, `sharedStoreProtectsInitialLane` proved that a shared
2-total/1-reserved store blocks a second ordinary grant but admits one
control callback.

### Corrective T07 edge and local qualification

An intermediate T08 selector exposed one P-only Stop race: releasing a
held projection immediately before shutdown could surface T07's
`OrderedProjectionFailure.closed` as a client failure. That run had **70
tests in seven suites with one issue**. `DiscordClient.offerSplitEvents` and
`publishSplitEvents` now translate queue closure only when their task is
actually cancelled; genuine transfer/projection failures remain visible.
The complete T07 `ClientRegressionTests|ClientCacheProjectionTests|BridgeTests`
selector passed **26 tests in three suites** on clean T08 product `88a87e0`,
zero issues/skips. Earlier `40295b2` is no longer the final tested split
source.

Source preflight initially found inherited T07 inventory drift: its
`Package.swift` addition of existing `DiscordInteractions`/`DiscordModels`
test dependencies had not refreshed the `Tools/ci/scheduling-policy.v1.json`
root manifest digest. T08 changed only that digest to current SHA-256
`424a40c15e5ecda8957e794be2da628f18e0a3434b20f0ee97ca5df1df38b54e`.
No new runtime dependency, pin or product target was introduced. Preflight
then passed 12 components, 34 declared root targets and 32 DocC examples.

On clean commit `88a87e0`, the exact seven-suite selector without export
scratch passed **77 tests in seven suites, zero issues/skips**. The offline
`Examples/DSLBot` package passed **three tests** with one shared rate store,
one protected initial lane, one opaque identity for its one synthetic token
across response clients, separate callback capacity and explicit deadline
policy. Copyright coverage, `git diff --check`, `git show --check`,
DiscordBotDSL public reference curation and offline Knowledge Base source
verification passed with zero link warnings. Strict DocC conversion was
rerun on clean product `88a87e0` and merged
**36 public modules**; rendered policy, reason, outcome, adapter,
HostingModules and InvocationRecovery routes were present. The only build
warning was the established SwiftPM native-build-system deprecation.
Git-common `air-workflow/handoffs/LOCAL-2/20261214T004410Z-t08-receipts/manifest.json`
retains seven compressed logs, read back against raw/compressed SHA-256
(manifest SHA-256
`5dbedd67431d4400a8244495c22c5273c7ddf9da5cd06aa9876e67fa413ba068`).

The host was macOS 27.2.1 arm64, Xcode 27.2 (27B52), Apple Swift 6.4.2.
These are local scripted/loopback checks. Both full-root Swift runners are
reserved for the combined T09 checkpoint and are not claimed here. Linux,
hosted CI, Apple devices, external stores, wall-clock soak, MiniCarson
consumption and release remain open. T07's capability is rechecked at each
available effect boundary, but its async observation cannot atomically
exclude a generation change between the last check and a queued callback's
physical first write. T11 owns early socket retirement and that later
qualification. No replay or fallback is authorized by this limit. No
tracker, provider, push, publication, integration, deployment, consumer or
release activity occurred.

## Phase 2 T09 — continuity stage attribution

**AC-Q02** began from clean `impl/LOCAL2` tip
`b321aa94f4dbce4afaf5ed3082a5178f96b79aa9`, the T08 record
descendant. The pre-fix `continuityFailureKeepsItsStage` control injected a
typed private-subscription continuity loss through an actual socket-backed
serial client. The exact required selector below ran **55 tests in five
suites** with one intended failure: `ClientRegressionTests.swift:36`
expected `GatewayEventDeliveryFailure.resynchronizationRequired` but received
`GatewayFailure.invalidPayload`. An earlier first attempt stopped before tests
because a new test read a private socket getter; that setup error was corrected
and is not red evidence.

```sh
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'ClientRegressionTests|EventHubTests|GatewayConsumerTests|DiagnosticTests|WebSocketAdapterTests'
```

Serial ingestion now separates private offer from reducer projection. Known
private hub loss retains its public error; arbitrary injected private receiver
failure becomes closed `ClientFailure.privateReceiverFailed`. Split intake
applies the same private-error policy. Both serial and split reducer failures
retain package-only `OrderedProjectionFailure.projectionFailed`. Entry and
post-reducer cancellation checks prevent a late public copy after Stop.
The ordered queue claims public publication atomically while continuity is
valid. A close denies new claims immediately; a copy already claimed can
finish its nonthrowing hub publication, and the structured projection child
releases its bytes before the supervisor reports the original break. No
queue limit was raised.

`BotFailureDiagnostic` now refines the observed client/event child to a fixed
`raw_queue`, `transfer`, `projection`, `invalid_input`, `private_delivery` or
`public_subscription` stage only for known typed failures. Both client and
interaction child observations of an actual private hub overflow map to
`private_delivery`; arbitrary error text is neither retained nor formatted.
The direct NIO wire boundary remains distinct. Gateway's bounded reconnect
can later report `retryLimitExceeded` without proving which transient wire
cause exhausted it; runtime diagnostics keep the observing `client` stage
instead of inventing a wire cause.

The final T09 five-suite selector on the working tree passed **67 tests in
five suites, zero issues and zero skips**. Independent controls exercised:
the NIO eight-message and one-MiB exact limits plus one beyond
(`capacityExceeded` versus `messageTooLarge`); terminal raw 128-event and
four-MiB limits; T07 ordered transfer with a held active projection at both
bounds; a paced real split-client transfer overflow; actual private hub count
and byte overflow; public subscriber resynchronization; serial/split typed and arbitrary private
receiver failures; serial/split reducer failure; malformed wire dispatch;
Stop during a reducer that ignored cancellation; and publication claim→close,
close→claim and cancelled-before-claim orders. Raw, transfer and hub owners
joined with zero retained bytes and zero replayed business effects; NIO
closed its connection after its typed queue failure. One already claimed public
copy may complete before failure is reported, but no new copy is admitted
after close. A slow public subscriber alone failed while an independently
drained subscriber continued. The early NIO/raw fixture attempts that failed
before final assertion or compile are not counted as acceptance: NIO
connection accounting was initially mistaken for a failure signal, a
macOS-15-only test barrier was used in a macOS-14 helper, and an empty
dispatch name did not exercise the intended invalid-sequence path. These
were corrected before the passing selector.

`Docs/Client.md`, `Docs/Gateway.md`, their relevant DocC guides, the generated
ClientFailure/BotFailureStage/BotFailureCategory references, migration notes
and verification record describe the stages and API implications. This is
offline scripted and local NIO loopback evidence on macOS 27.2.1 arm64, Xcode
27.2 and Apple Swift 6.4.2 with committed pins. The compatible checkout-local
`.build` was 3.1 GiB and 278 GiB remained free before final selectors; no
unknown cache was removed. The overlapping T05–T09 selectors passed,
respectively, **63/5, 44/3, 32/3, 77/7 and 67/5** tests/suites on this
working tree after the queue-claim change, all with zero issues/skips. The
T02 `weekWithAndWithoutHeaders` full-runtime pair passed both argument cases
in 23.541 seconds. These selectors overlap and must not be summed. The first
DocC curation initially found three stale generated reference pages. The
first regeneration used inherited T08 symbol graphs and could not represent
the new public cases. The repository helper refreshed **37 root public symbol
graphs** with the native two-job build, then regenerated exactly the three
affected pages; full curation check reported `changedFiles: 0` with the new
case links present. The strict archive builder reused those graphs and merged
**36 public-module DocC archives** with warnings treated as errors. The
SupervisedClient, GatewayEventsAndHandlers, ClientFailure, BotFailureStage and
BotFailureCategory routes were present in the 254-MiB merged archive. That
owned temporary archive was inspected, removed and verified absent. An
initial curation attempt failed before reading content because SwiftPM's
module cache was sandbox-blocked, then succeeded with authorized cache
access; an initial archive attempt rejected a path missing `.doccarchive`
before conversion. Final exact-candidate and full-root local runners and
independent checkpoint review remain separate gates. Linux,
hosted, devices, external stores, wall-clock soak, MiniCarson adoption and
release remain unverified.

## Phase 2 full-gate D6 control alignment

The first full default Swift test run on clean T09 product
`63a32e1e889c8120912ac551f2b3a3f68cdb220b` exited with one issue in
`ResponseCompletionRegressionTests.cancellationAfterEOFStillCommitsBodyRestriction`.
The identical old test also failed in focused default and native runs. It
expected an unknown mutation and `.possiblySubmitted` after a complete 429
body reached natural EOF, the owner cancelled during held body cleanup, and
the rate store committed the 30-second global restriction. T05 intentionally
records `.rateRejected` before propagating that cancellation: a complete 429
proves rejection even when the caller sees `CancellationError`. The prior
expectation was stale; no REST or rate-owner source change was needed.

The control now asserts `.possiblySubmitted` while cleanup is held, then
`CancellationError` and `.rateRejected` after the operation joins. It retains
the original one-attempt, 30-second global restriction and zero-resource
checks. Focused default and native rebuilds each passed **one test in one
suite, zero issues** on the corrected working tree. The pre-fix full-run
failure is not counted as a passing gate; both complete Swift runners remain
to be repeated on the committed correction before checkpoint review.

## Phase 2 checkpoint 2 — combined local qualification

The approved base is `ba8fbca7a5ce75215bca20a478b6f4aba99275de`.
The clean Phase 2 predecessor was
`4fe07a135619fd6127e330145fff8ada6a54d058`. T09 product
`63a32e1e889c8120912ac551f2b3a3f68cdb220b` and the test-only D6
alignment `4a2dd31f71a5f05f0f15dd74090e15b657054026` form the exact
qualified implementation tree. The latter commit changes only one regression
test and the two run records. All results below are local macOS 27.2.1 arm64,
Xcode 27.2, Apple Swift 6.4.2, Python 3.14 and Node execution with committed
SwiftPM pins; no live provider, Discord credential or external consumer was used.

| Acceptance | Local result on the qualified tree |
| --- | --- |
| AC-R10 · T05 | Fresh claim proof, normal and busy REST, definite unsent retry, complete 429, second-write loss and pre/post-write cancellation; T05 selector 63 tests/five suites passed. The D6 control now asserts definite 429 evidence after joined cancellation. |
| AC-R11 · T06 | Claimed auto-defer joins delivery across success, handler failure, ambiguity, owner cancellation, late wake and exact cutoff; T06 selector 44 tests/three suites passed. |
| AC-R02a · T07 | Split trusted intake, ordered projection, receipt-time readiness, private capability, count/byte budget and joined EOF/Stop; T07 selector 32 tests/three suites passed, including later Stop and publication-claim corrections. |
| AC-R02b · T08 | Explicit deadline policy, first reason plus wire outcome, initial/router/shared/local ownership, typed/manual/middleware fences, protected initial lane, 12 pressure cases and offline example; T08 selector 77 tests/seven suites passed. |
| AC-Q02 · T09 | Distinct NIO, raw, transfer, private and public continuity boundaries, fixed stages and no replay after join; T09 selector 67 tests/five suites passed. |

The five selectors used the exact plan filters under
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --skip-build --no-parallel --filter
'<selector>'` on `4a2dd31f`; every selector reported zero issues and zero
skips. They overlap and must not be summed. The T02
`--filter 'weekWithAndWithoutHeaders'` run passed both `learn` argument cases
in 25.538 seconds. The complete native runner also executed both cases.

The default configured pair ran with `--jobs 2` and `--no-parallel` for tests
in one owned `/private/tmp` scratch root. `swift build
--force-resolved-versions --jobs 2 --scratch-path <owned-default-root>` passed
in 135.90 seconds. `swift test --force-resolved-versions --jobs 2
--no-parallel --scratch-path <owned-default-root>` then passed **2,976 tests
in 358 suites**, with two opt-in MLS interoperability skips and zero issues.
The native reproduction sequence ran on the compatible checkout-local build
root: `swift build --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --build-tests` passed;
`swift test list` with the same native flags and `--skip-build` completed and
listed the T05–T09 and T02 controls; its saved output has one truncated
identifier, so the line count is not used as a discovery total. `swift test`
with those flags, `--skip-build --no-parallel`
passed **2,976 tests in 358 suites**, the same two MLS skips and zero issues.
The first default full run on pre-correction `63a32e1` failed only the stale
D6 assertion documented above; it is not substituted for the passing rerun.

`python3 -m unittest discover -s Tools/ci` ran **749 tests** in the initial
restricted sandbox but failed two process-group cleanup readbacks with
`groupState: unknown` and skipped eight. Those same two fixtures passed with
host process visibility. The complete suite then passed **749 tests with
eight skips** using host process visibility and HTTP proxies pointed at a
closed loopback port; the test's GitHub-shaped log lines were mocked fixture
output, not provider activity. `node --test
Browser/DiscordActivityBridge/*.test.mjs` passed **38/38**. Source preflight
validated **12 components and 34 declared root targets**; its inventory does
not claim discovered test leaves. The standalone documentation example check
verified **32** DocC listings. Offline Knowledge Base source/link verification
on `4a2dd31f` inspected **30 source documents and 38 planned pages** with
zero link warnings. An initial KB invocation with a mistyped revision failed
its revision guard before verification; the exact-SHA rerun passed.

Strict `build_documentation_site.py --archive-only --jobs 2` merged **36
public-module DocC archives**. Rendered SupervisedClient, Gateway events,
BotFailureStage/Category, deadline policy/outcome/reason, HostingModules and
InvocationRecovery routes had the expected titles. The offline DSLBot package
passed **three tests**; its executable completed `ready → ping → stop` with
one callback, zero registration requests and zero owned resources.
DiscordDSLMacros passed **34 tests/five suites** and DiscordDSLExtensions
passed **six tests/one suite** in separate owned scratch roots. Copyright
coverage and `git diff --check` passed.

The digest-only Git-common receipt at
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase2-final-receipts/manifest.json`
contains names, byte counts and SHA-256 digests for 30 local logs, not their
payloads. Its SHA-256 is
`d1ae05d837289019a48a2d4a82a3154b39200461f4d6fb54ea4d6620bfa394ef`.
The owned default, example, macro, extension and merged-DocC temporary output
was removed after receipt readback. The compatible implementation `.build`
is retired at checkpoint handoff; pre-existing nested build roots of uncertain
ownership are preserved. Free space was 281 GiB after final cleanup.

These checks establish local scripted, loopback and offline behavior only.
Linux, Apple devices, hosted TeamCity, external rate/lease stores, a seven-day
wall-clock soak, MiniCarson adoption and release remain unverified. Foundation's
pre-return 429-head interval and the async socket-generation check to
physical callback write remain separate qualifications; Gateway retry
exhaustion cannot prove which earlier transient wire failure caused it.
Independent exact-SHA review of the complete approved-base-to-candidate diff
is the next checkpoint, with no Phase 3 or external work under this prompt.

## Phase 3 T10 — selected NIO dial ownership

T10 / AC-R03 started from the accepted clean checkpoint
`7e914a7e39b205bfaa3d03b6c7be413114d36b1d` (approved base
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`) in the existing
`impl/LOCAL2` worktree. The red witness used a disposable export of that
accepted source with only the A/B `selectedChannelOwnsCancellation` control
added. It held two embedded candidates across a virtual 250 ms stagger.
The native plan selector
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel
--filter 'ConnectionAttemptTests|WebSocketAdapterTests|HTTPAdapterTests'`
failed as expected: **45 tests in five suites, four issues**. Both A-wins
and B-wins left a live candidate and missed one native close. The red log
`/private/tmp/local2-t10-native-red.log` has SHA-256
`a1404f22815c4937c320d0c82d226f9640f595404e1f3eb0fb608a95004625a5`.

Coherent product commit
`f7e12440d5faa3289c51ff461c542228b61b776c` (tree
`a7bb00dccb551db374f8d7dd2a1b636a1426f25c`) owns locked live
candidate identities, explicit selection and cancellation, and candidate-local
typed HTTP/upgrade results. The selected WebSocket or HTTP wire closes before
native closure joins; stale arrivals cannot replace the winner. Embedded
controls cover both winners, cancellation before/between installs, stale and
inactive selection, late initialization, losing failures and joined callback
completion. Existing local WebSocket and HTTP adapter selectors also exercise
idle receives, upload/close and pool cleanup. Source comments and the NIO
adapter/transport guides, roadmap and changelog were updated in that commit.

The exact `f7e1244` native and default plan selectors each passed **53 tests
in five suites, zero issues**, using isolated SwiftPM output. Their logs are
`/private/tmp/local2-t10-exact-native.log` (SHA-256
`cd095b5de964e5280f8d06bd88580a9d51d1024fdb4c369c71d0c63c6ccd50a2`)
and `/private/tmp/local2-t10-exact-default.log` (SHA-256
`6b2351cf578bb6b8738e4233752ef34067d53c85ea237a7be175ba165c4cd808`).
Both selected the named two-case winner witness and reported no skipped cases.
The exact-commit preflight receipts under
`/private/tmp/local2-t10-exact-preflight/` validated 12 components and 34
declared root targets (not discovered test leaves) and verified 32 DocC
example listings. Local macOS arm64, Apple Swift 6.4.2 and Xcode 27.2
with embedded and loopback peers establish this checkpoint. The pinned NIO
initializer's earlier pre-initializer interval, hosted/Linux/device execution
and live outage behavior remain unqualified. T10b is next; no Phase 3
combined gate or independent review is claimed by this task receipt.

## Phase 3 T10b — HTTP ingress ownership transfer

T10b / AC-Q03 began from clean T10 records tip
`23349960a9fa83bda884e68896ba98efaeded648`, on product predecessor
`f7e12440d5faa3289c51ff461c542228b61b776c`. A per-listener
test-only gate on the original `NIOHTTPIngress.accept` handoff held its
operation child after registry transfer but before the outer
`TransportContext.run` returned. Caller cancellation made the exact
native plan selector
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel
--scratch-path /private/tmp/local2-t10-native-green-build
--filter 'IngressAdapterTests|TransportContractTests'`
fail as expected: **24 tests in two suites, two issues**. The caller received
no responder, while the server channel remained active and the unreturned
request body was still readable. The red log
`/private/tmp/local2-t10b-red.log` has SHA-256
`b83bf7dc5dbc919ad50ef0eea81240628efeed1ad94c17a234c3c25f038d24d7`.
The red source was the clean T10b predecessor with the per-listener
observation seam and one failing test; no production transfer fix was present.

Coherent product commit
`d3d657af55d39320479302943db1f2b5010f8c21` (tree
`3409d5ca927fc0b24464841ac3d61578485c9654`) keeps the dequeued
exchange under a per-accept cleanup slot until the outer deadline race
returns. A final cancellation/inclusive deadline check immediately precedes
the synchronous registry handoff and return. Loss closes the request body
and responder, joins native socket closure and leaves no transferred owner.
A whole-operation reservation rejects competing accepts while the first
handoff is pending. Instance-local test gates do not affect uninstrumented
listeners. API comments, the NIO server guide, transport guide and
changelog explain the observed ownership contract.

The exact product native selector reused
`/private/tmp/local2-t10-native-green-build` and passed **27 tests in two
suites**, including six cancellation/expiry interleavings at dequeue,
before the outer race returns and at final handoff. Listener Close first,
successful caller-owned response through repeated Close, capacity reservation
and peer/body cleanup
also passed. Log `/private/tmp/local2-t10b-exact-native.log` has SHA-256
`6771c8c574c3c2e32110d7385b1ed2272b07a6bb05504a7c8cc06c6196939f19`.
The exact product default selector used the same filter in one command
with `--scratch-path /private/tmp/local2-t10-build` but
reported **13 TransportContractTests cases in one suite** and **14
IngressAdapterTests cases in one suite** as separate Swift Testing runs,
both passing; log `/private/tmp/local2-t10b-exact-default.log` has
SHA-256 `511b7da22683b5e0050026a0be9308a539d731143edb89a401494285dfb9f03e`.
Neither selected suite reported skips or issues. SwiftPM emitted only its
`--build-system native` deprecation warning in the native run.

Exact-revision source preflight under `/private/tmp/local2-t10b-preflight`
validated 12 components and 34 declared root targets (not discovered
test leaves); documentation examples verified 32 DocC listings. Offline Knowledge Base verification on `d3d657a`
checked 30 source documents and 38 planned pages with zero link warnings.
Copyright coverage and Git whitespace checks passed. These are local
macOS arm64, Apple Swift 6.4.2, Xcode 27.2, scripted/loopback results.
The registry count covers accepted child channels that own request handlers:
zero registered channels after joined closure is the handler cleanup proxy,
not an independent handler allocation measurement. Linux, devices, hosted
CI, live Discord/proxy ingress and the Phase 3 combined local gate remain
unqualified. T11 is next on this same implementation lineage.

## Phase 3 T11 — first-signal Gateway retirement

**AC-R04.** The clean T10b records tip was
`39335b9664f455ab67bcfa7ec3a083e29a93c9a1`; the approved base remains
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The coherent T11 product
commit is `f87c9f3bb7b567ab1e67b6f8ecbcebd8af71dff9`, tree
`9096840187a6040f55092d9286c6c6a3ec25e51e`.

The test-only red `retirementPrecedesCloseAndJoin` queued one of two member
chunks, delivered opcode 7, and independently held peer-code inspection and
post-physical-close cleanup. The native plan selector found **seven expected
issues** in that test among 79 tests/six suites: while both gates were held,
the shard still reported READY, retained the request, accepted a new opcode-3
application frame and advertised the old generation as ready. All other
selected tests passed. Command: `swift test --force-resolved-versions
--build-system native --disable-experimental-prebuilts --jobs 2
--no-parallel --scratch-path /private/tmp/local2-t10-native-green-build
--filter 'GatewayReconnectBudgetTests|GatewayRuntimeTests|GatewayRequestTests|ClientRegressionTests|GatewayDeadlineTests'`.
Log `/private/tmp/local2-t11-red.log`, SHA-256
`a5612760125ccfd2056bd15874c3c4d6d5b23ea372b08cfb70335e7a4346fc72`.

The shard now retires its current generation synchronously at the first
receive, heartbeat, authentication, cancellation, ownership or Stop signal.
It freezes recovery health, withdraws readiness, disconnects registrations
with bounded partial evidence and starts one selected physical close before
peer inspection or child join. Connect and retry waits race independent
run-local Stop streams; each loser is cancelled and joined, and a cancelled
waiter cannot terminate later races. The outer group drains both children
and gives an original renewal failure priority over derivative socket closure.
The first terminal origin keeps fatal/authority causes through a later Stop;
a Stop-first close remains controlled. The command path rechecks live
application readiness at the final pre-write point without changing
already-submitted delivery uncertainty. Client aggregate readiness rechecks
collected generations sequentially.

| Offline control | Result on `f87c9f3` |
| --- | --- |
| Held peer-code and post-close gates with a partial request | READY withdrawn, pending zero, one bounded disconnected partial, no new opcode-3 frame or replacement before release |
| Heartbeat loss with a blocked reader | Reader unblocked by the first close; no active generation remains ready |
| Concurrent Stop during physical close | One close owner; both callers and the run join before handoff |
| Stop during held dial and during registered retry sleep | Adapter child or timer cancelled and joined without peer help or clock advancement |
| Fatal 4014 followed by Stop during peer inspection | Fatal code retained; no retry or second physical close |
| Failing real-store renewal with close held | No replacement; original `coordinatorUnavailable` escapes after joined cleanup |
| Split client with held projection/private admission | The queued interaction's private proof becomes invalid after retirement; zero new business entries |
| Existing opcode 9, fatal, healthy recovery, request and T08 admission selectors | Preserved finite retry/Identify policy and ordered deadline authority |

The **exact-commit native T11 selector** above passed **87 tests in six suites**
with zero issues or skips. Log `/private/tmp/local2-t11-exact-native.log`,
SHA-256 `6714e4f9801fa9a3b12a0a0937381f66b10fa034045674e1fc5f9ec2e293a54e`.
The configured default variant used the same filter with
`swift test --force-resolved-versions --jobs 2 --no-parallel
--scratch-path /private/tmp/local2-t10-build` and passed **69 + 13 + 5 = 87
tests in six suites**, zero issues or skips. Its Swift Testing output split
those suites into three runs. Log `/private/tmp/local2-t11-exact-default.log`,
SHA-256 `702ca16afcfd794c9ec8c0ea71f38431186cca7ab29bc942cf91c49dcc53b3a6`.
The exact-commit T08 selector used the same native flags plus `--skip-build`
and filter
`GatewayDeadlineTests|GatewayBusyResponseTests|RecoveryTests|MC29GatewayTimingTests|EventHandlerOverloadTests|CommandRouterTests|CommandPolicyTests`:
**77 tests in seven suites** passed, zero issues or skips. Log
`/private/tmp/local2-t11-exact-t08.log`, SHA-256
`68c9ad08b159e81210b0a456809aab96d2b264e4bd7f6135ea427daed4ef9bd9`.
Native SwiftPM emitted its build-system deprecation warning; no new compiler
error or test warning was observed.

Exact-commit documentation examples verified **32 DocC listings**; offline
Knowledge Base verification found **30 source documents, 40 planned pages,
zero link warnings and no working-copy source drift**. Copyright coverage
reported 202 inline and 4,466 central/independent files. `git show --check`
and `git diff --check` passed. This is macOS 27.2.1 arm64, Apple Swift 6.4.2,
Xcode 27.2, offline/scripted evidence only. The one-shard held client control
proves immediate client readiness loss. The exact multi-shard generation
change *during* sequential snapshot collection was not deterministically
forced; the source's second pass rechecks each collected generation, but its
aggregate value is sampled rather than one atomic instant.

The cold strict DocC archive attempt first rejected a non-`.doccarchive`
output name before building. The corrected exact-commit attempt compiled the
root product and emitted runtime symbol graphs, then **failed** while loading
`DiscordKitPackageTests` for `dump-symbol-graph`. Log
`/private/tmp/local2-t11-docc.log`, SHA-256
`c090b0bf0ecd3d3c59545fd7a0660171ec7af89eb0e0110c3169b79e3f7bac32`.
This is the documented cold test-module prerequisite addressed later by T27b;
T11 changed no documentation tooling. A local native `swift build --build-tests`
prerequisite was started in the owned root output, then deliberately stopped
before completion to release the compiler for the next Phase 3 owner. It is
**not** a passing check. The partial log
`/private/tmp/local2-t11-docc-prereq.log` has SHA-256
`6fb5b008c4278c5fe4bd7a5de5e013a566878b2914da1d6873516f43bb5127da`.
The 1.3 GiB root `.build` remains an ignored, reusable Phase 3 cache for the
combined documentation gate; that gate must prime the test modules and run
strict DocC against its final candidate. No process remained active at this
handoff. Linux, devices, hosted CI, live Discord, full Phase 3 gates and
independent review remain unqualified. T12 is next.

## Phase 3 T12 — serialized lease publication

**AC-R05.** The clean T11 records tip was
`1754828cf09c74e3d46c1962d3bf84b1c601c6f3`; the approved base remains
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. T12 source, tests and
same-phase documentation were committed at
`29dfa257b429859217005f3b6a2edc5f1a0b7df4`, tree
`74203f755da0309a73ee386d85662d9f6dcfd517`.

The test-only red `renewalCommittedBeforeTicketDelivered` used a real
`InProcessShardLeaseStore`, committed N+1 and held its return. On the
pre-fix T11 product, the native plan selector ran 30 tests in three suites.
The new control produced **two expected issues**: the shard had already
withdrawn READY and its application write returned `notReady` while the
store's N+1 was held; all earlier selected controls passed. The first
attempt failed to compile because the test gate reused a property name;
that fixture error was corrected before the recorded red run. Command:
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel --filter
'LeaseReceiptControlTests|GatewayReconnectBudgetTests|ShardOwnershipTests'`.
Red log `/private/tmp/local2-t12-red.log`, SHA-256
`1a21cd603345a8aaf85b3e1f41daa4204c37f88a1320a502c2205eb9601a5d9e`.

The shard now publishes a single run-owned renewal before suspending in the
store. Local frame, heartbeat and application fences wait on actor-local
signals and validate N+1 before proceeding. A late N validation retries
only with an exact same-run predecessor receipt retained while that validation
is in flight. The renewal schedule uses the earlier configured half-life or
half the issued ticket's actual remaining lifetime. Its old-expiry timer
withdraws READY and wakes local waiters at equality, even when a committed
store return is still held. The owner separately cancels and joins that call,
captures a returned N+1 through Stop or timeout, and releases only the
same-owner ticket once. A malformed return is never released on another
owner's behalf. Unknown remote commit and release failures remain visible
after old-ticket cleanup. Store-origin cancellation on an uncancelled caller
retires authority; one caller's own cancellation leaves the run renewal live.

| Offline control | Result at `29dfa25` |
| --- | --- |
| Held N+1 before return, then frame, scheduled heartbeat and application write | No old-ticket send or false ownership loss; after delivery, one frame, heartbeat and application write |
| Held return through old expiry equality | READY withdrawn, application and event waiters wake before return; late N+1 joined and released |
| Stop before and after real commit | Both orders join the renewal, close the socket and leave zero tickets and sleepers |
| Late old validation | Exact predecessor receipt permits one new-ticket recheck and one write after N+1 publication |
| External cap of eight seconds | Renewal starts at four seconds, before the configured 30-second half-life |
| Real revocation, unavailable validation, unknown return and malformed return | All fail closed; unknown/malformed remote records remain visible until fixture reconciliation |
| Release failure and uncancelled store cancellation | No false clean handoff or application send; failed remote release remains observable |
| One cancelled application fence | The second caller uses the same renewed authority; one submitted application write |
| Four direct-store virtual weeks | One staggered pair and coincident cohorts of two, four and eight each advanced 20,160 thirty-second ticks; current tickets validated and stale tickets failed, with zero final records/sleepers |

The **exact-product native T12 selector** passed **39 tests in three suites**,
zero issues or skips. Log `/private/tmp/local2-t12-exact-native.log`, SHA-256
`df09a883d65e53cafcb63141986a5427a02eb1da3dc44339ca079b5f1ac502fc`.
The same selector on the default Swift runner with `--scratch-path
/private/tmp/local2-t12-default-build` passed **7 tests in one suite plus 32
in two suites**, totaling **39 in three**, zero issues or skips. Log
`/private/tmp/local2-t12-exact-default.log`, SHA-256
`27e722e7c1fc6a74ecd925e7d2abf103819edfa10c80bd564b5ae007c4c9f23c`.
The exact-product T11 regression filter
`GatewayReconnectBudgetTests|GatewayRuntimeTests|GatewayRequestTests|ClientRegressionTests|GatewayDeadlineTests`
passed **87 tests in six suites** on native and **69 + 13 + 5 = 87 tests in
six suites** on default, zero issues or skips. Native log
`/private/tmp/local2-t12-exact-t11.log`, SHA-256
`14963acd1432b0b3a618d2cd9e574ccc0475edd8a3cadb455b84bb3f5c97d85b`;
default log `/private/tmp/local2-t12-exact-default-t11.log`, SHA-256
`4fb7f68f8ea986d3c0f60bb639677d2545f4f7c097d43d2591eecf343dd37862`.
The first native T11 regression run exposed an unknown-error category
change; T12 then preserved the original sanitized category and the exact
reruns above passed. Native SwiftPM emitted its build-system deprecation
warning. The cold default build emitted existing deprecation and
unnecessary-`try` warnings outside the T12 diff.

Exact-product source preflight validated **12 components and 34 declared
targets**; it did not discover individual test leaves or evaluate SwiftPM.
Documentation examples verified **32 DocC listings**; offline Knowledge Base
verification found **30 source documents, 40 planned pages, zero link
warnings and no working-copy source drift**. Copyright coverage reported
**202 inline and 4,466 central/independent files**. `git show --check`,
`git diff --check` and staged diff checks passed. These are macOS 27.2.1
arm64, Apple Swift 6.4.2, Xcode 27.2, offline/scripted results. Real external
lease-store cancellation and remote commit behavior, Linux, devices, hosted
CI, live Discord, long wall-clock soak, the combined Phase 3 gate and
independent review remain unqualified. The strict merged DocC archive was
not run for T12; T11's cold test-module prerequisite remains for the combined
documentation gate.

At handoff, root `.build` measured about 2.0 GiB and the isolated default
scratch `/private/tmp/local2-t12-default-build` about 2.6 GiB, with 269 GiB
free host space. Both are compatible Phase 3 caches retained for the next
owner under the coordinator's aggregate budget; release after the combined
local gate. Compact exact logs and the source preflight receipt remain in
`/private/tmp/local2-t12-*`. No T12-owned compiler, test, server or watcher
remained active. T13 follows on the same clean `impl/LOCAL2` lineage.

## Phase 3 T13 — retained Resume and readiness age

**AC-R06 and AC-Q01.** The clean T12 records predecessor was
`212e4dccc69fdaaad778dcce3ad9f63165dd97a0` on the approved-base
`ba8fbca7a5ce75215bca20a478b6f4aba99275de` lineage. The coherent
source, tests and same-phase API/guide commit is
`3db3b08708514c26cdafea6b130a20c41fabd63e` (tree
`43a79c7cd4c63ab9094822b9b62ce5ecb5feca00`). A docs-only
correction to an older lease symbol link in the affected GatewayLifecycle
guide follows at `7d9e73c3c90b750cea23d22d196a68090120db66` (tree
`5b018e4efb64e4cd67881938dd71e5e05e686523`); no product source,
tests, manifest or build input changed in that descendant.

The test-only red `failedDialRetainsResume` used one Identify with an exact
zero-refill startup snapshot, READY, last dispatch sequence two, opcode 7,
two pre-socket dial failures and a final successful connection. A finite
script recorded all attempted URLs and settled either the final Resume send
or the run failure, so the red witness could not wait indefinitely. On the
clean T12 predecessor plus that test-only diff, the native plan selector
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel --scratch-path
/private/tmp/local2-t10-native-green-build --filter
'GatewayRuntimeTests|GatewayStartupTests|GatewayReconnectBudgetTests'`
ran **54 tests in four suites**, with **two expected issues only in the new
control**: no opcode-6 Resume and replacement URLs reverted to the initial
host. Red log `/private/tmp/local2-t13-red.log`, SHA-256
`ea9ff8e4fabf3085027d572cfe9d4eebce6adcea390e6b7cf7e76573930c6158`.

The repair distinguishes an absent socket from an established generic socket
in `connectionLoop`: a failed dial cannot invalidate a previously validated
session ID, last sequence or Resume URL. Generic established cleanup,
non-resumable opcode 9 and close-code Identify policy remain in force. The
first successful replacement sends Resume with sequence two, all three
replacements target the validated Resume host, and the coordinator still
reports zero Identify starts. No session material or retry payload is logged.

`GatewayShardSnapshot.awaitingReadyFor` begins only after the current
Identify or Resume adapter write succeeds. It is nil before that write,
after READY/RESUMED and at retirement. The caller-selected positive
`isReadinessDelayed(after:)` threshold includes equality; nonpositive
thresholds return false. Two parameter cases delivered **180 ACKs** while
holding READY or RESUMED and advancing the shared `ManualClock` by 180
seconds: phase remained identifying/resuming on the same generation, the
age reached exactly 180 seconds and no second Identify was reserved. A
quiet READY shard had nil waiting age after the same advance. Held auth-send
cases forced READY or RESUMED before adapter confirmation; the later
adapter return left the sampled waiting age nil. The test gate proves that
ordering at the adapter, while the exact scheduling of the shard's post-send
continuation is not independently instrumented. The source guards the
phase/generation before setting age. An Identify retired without READY also
cleared its age. No timeout-driven Identify loop was introduced.

| Exact-`3db3b08` offline check | Result | Log SHA-256 |
| --- | --- | --- |
| Native T13 plan selector | 58 tests, four suites, zero issues/skips | `/private/tmp/local2-t13-exact-native.log` `c470aeec89f73f38eaf4773a2f15fd34f9f3e38114840a0b15d7aaaf6dc03085` |
| Default T13 same filter | 58 tests, four suites, zero issues/skips | `/private/tmp/local2-t13-exact-default.log` `7d31636d41e775d3f912b52067f4f3ae72c5cf42738ff7fd321d4ce77ccf6702` |
| Native T11 retirement/client/admission selector | 92 tests, six suites, zero issues/skips | `/private/tmp/local2-t13-exact-t11.log` `9b28ab4298514b0d6f9a77d875550671a6d29a52f1ca2fd78ab2e1345aea1e09` |
| Native T12 lease selector | 39 tests, three suites, zero issues/skips | `/private/tmp/local2-t13-exact-t12.log` `1b2349467940a31fa97dd3289cfaf987f4e62e8f7db9494ca081d746249d198b` |
| Native Gateway protocol/close-code selector | 10 tests, one suite, zero issues/skips; includes 4007/4009 | `/private/tmp/local2-t13-exact-protocol.log` `c2e55d0c2db1580e0edf76528eb9dd09e87ba587f828e522f6187c650d26ce2f` |

The T13 selector includes existing direct Resume, true/false invalidation,
finite retry and cancellation-during-backoff controls. The T11 selector
also covers the private interaction admission fence. These selectors keep
T03 submission uncertainty and T07/T08 admission behavior in their
existing paths; the combined Phase 3 and full-root gates remain separate.
Native SwiftPM emitted its known `--build-system native` deprecation warning.
These are local macOS arm64, Apple Swift 6.4.2, Xcode 27.2,
scripted/injected-clock results; Linux, devices, hosted CI, external stores,
live Discord and prolonged wall-clock qualification remain unverified.

On the unchanged `3db3b08` source tree before commit, source preflight
passed **12 components and 34 declared root targets**, without discovered
test leaves or SwiftPM graph evaluation; DocC examples verified **32
listings**, copyright coverage **202 inline and 4,466 central/independent**
files, and whitespace checks passed. The same checks were repeated on the
exact docs-only descendant below.

The first merged DocC attempt at `3db3b08` failed on an unqualified
cross-module `ShardLeaseStore` symbol link in the earlier T12 paragraph of
GatewayLifecycle; its log `/private/tmp/local2-t13-docc.log` has SHA-256
`ab5cf764b2e87e47afd29f033597ffc8c9aa45e01e54833913502ebba34ef98e`.
The one-line docs-only `7d9e73c` correction changed that unresolved symbol
markup to code formatting. The strict native archive then built **36
public-module archives** at that exact docs tip; log
`/private/tmp/local2-t13-docc-fixed.log`, SHA-256
`cea148c988d290bd004d26fc6cfae6a9420cf496294ad0f8c4fc2696ba5f6459`.
Rendered GatewayShardSnapshot navigation and HTML contained both
`awaitingReadyFor` and `isReadinessDelayed(after:)`. Exact-docs-tip offline
Knowledge Base verification checked **30 source documents and 40 planned
pages, zero link warnings and zero working-copy drift**. The repeated
preflight, examples, copyright and Git checks passed on `7d9e73c`.

The DocC archive occupied 254 MiB in owned temporary output and is released
after recording this compact receipt. Root `.build` was about 2.0 GiB,
compatible native Swift scratch 1.7 GiB and default scratch 2.6 GiB, with
269 GiB host space free. The shared cache roots remain assigned to the
Phase 3 coordinator until the combined gate; they are not T13-disposable
output. T14 / AC-R12 follows on the same clean implementation lineage.

## Phase 3 T14 — reserved versus submitted request keys

**AC-R12.** T14 began from the clean T13 records tip
`b6ab6ccb233f4c828e7cc7003d93fe831c154023` on approved base
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The test-only red
`unsentNonceIsReusable` used two full-member requests without the member
intent, then one valid targeted member request on the same ready socket
with `maximumRequestKeys = 2`. The native plan selector
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel --scratch-path
/private/tmp/local2-t10-native-green-build --filter
'GatewayRequestTests|GatewayCommandTests'` ran **42 tests in two suites**
and failed only that control: the valid third request threw
`commandCapacityExceeded` before any opcode-8 member send. The red log
`/private/tmp/local2-t14-red.log` has SHA-256
`becfe119cb13ac2a2ce45a47fdfab8497fc84beef568ab309ec1aa110fbcf4dc`.
The product repair was absent from this red source.

The coherent source, tests, API and guide commit is
`c40c2c9c608d8ed25528641b709bf9eb97314ee3` (tree
`85736df0bb33d0708138b020df80ec8095cd51c1`). `GatewayRequestRegistry`
now reserves a member nonce or every nonce-less guild/family scope with a
per-operation `reserved` state. Pre-submission dispatch and RATE_LIMITED
metadata cannot complete that operation, although the original raw event
remains available. After intent, routing, command coordination, lease,
generation, cancellation, readiness and rolling-cap checks, the shard marks
it `submitted` in the final synchronous pre-write turn immediately before
calling the socket adapter. A correlated immediate reply during that adapter
call can complete. A raw `send` instead retires its key in that same turn,
before an adapter suspension could let the raw response correlate.

Definitely unsent preflight denial or cancellation releases reserved keys.
Submitted member nonces retire on every outcome, including a failed or
cancelled adapter call whose delivery cannot be ruled out. Ambiguous
nonce-less scopes remain poisoned until socket replacement; successful
unambiguous correlated scopes retain the existing reuse rule. Generation
reset clears those metadata sets. `GatewayShardSnapshot.pendingRequests`
still counts all registered operations; new nonsecret key counts separately
report reserved, active submitted, retired nonce and poisoned scope totals.
The 4,096-key default remains an aggregate active/retired cap. No key
identifier enters a snapshot or log.

The expanded selector covers missing intent, wrong shard, scripted local
rate denial, rolling 110-frame cap at equality, cancellation before and
after adapter entry, immediate correlated reply during a held send with
raw event publication, reserved reply and rate-event rejection, raw
multi-guild reservation and poisoning, nonce-less scope conflict,
4,096 submitted nonce tombstones and generation reset. Existing Gateway
request controls cover partial progress, duplicate/late replies and
successful nonce-less completion; runtime selectors exercise socket
replacement and joined cleanup. The final source did not alter T03's HTTP
submission gate or T07/T08's trusted intake path; their broader
qualification belongs to the combined local gate.

| Exact-`c40c2c9` offline check | Result | Log SHA-256 |
| --- | --- | --- |
| Native T14 `GatewayRequestTests|GatewayCommandTests` | 51 tests, two suites, zero issues/skips | `/private/tmp/local2-t14-exact-t14.log` `968d2277023db7c3e944b76e1189172f37e0e932641b8aecff7c6edede43bc01` |
| Default T14 same filter | 51 tests, two suites, zero issues/skips | `/private/tmp/local2-t14-exact-default.log` `43e5a16005089e446e7548ed69b8a61b17987d8eef8c0919ef115f8015bb84cd` |
| Native T10 selected dial | 53 tests, five suites, zero issues/skips | `/private/tmp/local2-t14-exact-t10.log` `ce724084d3e7c3ae3cf22ddec110f39c96165d47b58e9fa13510cb2175ff4881` |
| Native T10b ingress transfer | 27 tests, two suites, zero issues/skips | `/private/tmp/local2-t14-exact-t10b.log` `b0ba89bb9bbce726dc180d5b472b4c9f6e7ce95d0af0f7dc5522e056911d1d55` |
| Native T11 retirement/client/admission | 95 tests, six suites, zero issues/skips | `/private/tmp/local2-t14-exact-t11.log` `0b6b9d0b4e9c961f42a35a520dbf3734d96ac8e0064c6595caa8803907749c0a` |
| Native T12 lease ownership | 39 tests, three suites, zero issues/skips | `/private/tmp/local2-t14-exact-t12.log` `b915398dd794d8bb8c27b3ed7ffe28beea76b011633cfc7b5c810364126c4b84` |
| Native T13 Resume/readiness | 58 tests, four suites, zero issues/skips | `/private/tmp/local2-t14-exact-t13.log` `b0ed85ff17ef04416d0dbfec140a2afe27ae16b6b48bc3bd327bda73d6e73fb5` |
| Native T08 trusted-admission retirement | 77 tests, seven suites, zero issues/skips | `/private/tmp/local2-t14-exact-t08.log` `db46bdfc09e4632c61861aba1950eaf040a26fa08bf6652fe121c5f1e5fc9e90` |

All native selectors used the same pinned native flags, two jobs, no test
parallelism and compatible isolated scratch. SwiftPM emitted its known
`--build-system native` deprecation warning; no selected test was skipped.
The exact committed source preflight passed **12 components and 34 declared
root targets**, without discovered test leaves or SwiftPM graph evaluation;
**32 DocC example listings** and copyright coverage (**202 inline, 4,466
central/independent**) passed. Exact-SHA offline Knowledge Base verification
checked **30 source documents and 40 planned pages**, zero link warnings
and zero working-copy drift. Git whitespace and commit checks passed.

The exact-commit strict native DocC build produced **36 public-module
archives**. Rendered `GatewayShardSnapshot` navigation contains all four
new count properties; log `/private/tmp/local2-t14-exact-docc.log` has
SHA-256 `236d47e2c650082311a06068409487c40092ef9e0479355600ed1bb2e686e915`.
The two T14-owned 254 MiB temporary archive outputs were released after
inspection; compact logs and exact source preflight receipts remain readable.
The compatible native/default SwiftPM scratch roots are retained under the
Phase 3 coordinator for the combined local gate, not claimed as T14-disposable.
Host space was 269 GiB free after archive release.

These are local macOS arm64, Apple Swift 6.4.2 and Xcode 27.2 scripted,
embedded and loopback results. Linux, devices, hosted CI, external ownership
and rate stores, live Discord, sustained qualification, consumer adoption and
release remain unverified. The complete Phase 3 local gate and independent
review against the approved base remain the coordinator's next actions; no
Phase 4 or external work was performed in T14.

## Phase 3 checkpoint — combined local qualification

T10, T10b and T11–T14 cover AC-R03, AC-Q03, AC-R04, AC-R05, AC-R06,
AC-Q01 and AC-R12 in the approved plan's order. Their red/green witnesses,
coherent commits and API/guide changes are recorded in the task sections
above. The independent checkpoint-2 predecessor was
`7e914a7e39b205bfaa3d03b6c7be413114d36b1d`; the approved base is
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. T14 product
`c40c2c9c608d8ed25528641b709bf9eb97314ee3` has tree
`85736df0bb33d0708138b020df80ec8095cd51c1`. Its records-only
descendant `c04878fed4c36dd5e419d7c965695233cdebc5b9` has tree
`330a6bb7e777c6d8b2ea3f0c59613c1b2f59f1c8` and was the **clean
revision tested by the combined local gate**. The intervening diff changes
only this run's `STATE.md` and `EVIDENCE.md`; the product sources, tests,
examples, manifests, pins and DocC inputs are unchanged.

The configured default build and complete test used `--force-resolved-versions
--jobs 2` and `--scratch-path /private/tmp/local2-t12-default-build`;
tests used `--no-parallel`. Build passed in 5.99 seconds. The complete test
reported **3,023 tests in 358 suites**, zero issues, and two opt-in MLS
interoperability skips (`selectsEitherApplicableCandidate` and
`initialCandidateAcceptedByMLSpp`). The explicit native sequence used
`--build-system native --disable-experimental-prebuilts --jobs 2` in
`/private/tmp/local2-t10-native-green-build`: `swift build --build-tests`
passed, `swift test list --skip-build` discovered the named Phase 3 controls,
and complete `swift test --skip-build --no-parallel` reported the same
**3,023 tests in 358 suites**, zero issues and the same two skips. These
are two separate macOS arm64 Swift 6.4.2/Xcode 27.2 runners; neither
establishes Linux, device or hosted execution. The native build emitted
SwiftPM's existing `--build-system native` deprecation warning.

| Combined gate on `c04878f` | Result | Private log key |
| --- | --- | --- |
| Default build and complete test | Passed; 3,023 tests/358 suites, two skips | `default-build`, `default-full` |
| Native build-tests, discovery and complete test | Passed; 3,023 tests/358 suites, two skips | `native-build-tests`, `native-discovery`, `native-full` |
| T03 first-write certainty | 97 tests/eight suites, zero issues/skips | `t03` |
| T07 trusted intake and projection | 34 tests/three suites, zero issues/skips | `t07` |
| T08 deadline-aware admission | 77 tests/seven suites, zero issues/skips | `t08` |
| T10 selected NIO dial | 53 tests/five suites, zero issues/skips | `t10` |
| T10b HTTP accept transfer | 27 tests/two suites, zero issues/skips | `t10b` |
| T11 first-signal retirement | 95 tests/six suites, zero issues/skips | `t11` |
| T12 serialized lease | 39 tests/three suites, zero issues/skips | `t12` |
| T13 Resume/readiness | 58 tests/four suites, zero issues/skips | `t13` |
| T14 request-key submission | 51 tests/two suites, zero issues/skips | `t14` |

The selectors used the plan's native `check_swift` flags plus `--skip-build`
after the exact candidate's native test build. They overlap with each other
and the full runner; the counts must not be added. The `test list` output
contains the named controls but its line count is not treated as a discovered
test total. The complete default log's 34 target summaries total 3,023/358;
the native runner reported one aggregate 3,023/358 summary. Both full logs
are retained for independent read-back.

The configured Python CI-helper suite passed **749 tests with eight skips**
using host process visibility and HTTP proxies pointed at a closed loopback
port; its GitHub/TeamCity-shaped publication lines were mocked test fixtures,
not provider writes. Node's browser bridge passed **38/38**, with zero
skips. Source preflight reported **12 components and 34 declared root
targets**, explicitly not discovered test leaves or evaluated SwiftPM. The
standalone documentation check verified **32 DocC example listings**.
Exact-revision offline Knowledge Base verification inspected **30 source
documents and 40 planned pages** with zero working-copy drift or link
warnings. Copyright synchronization reported **202 inline and 4,466
central/independent files** with no drift. Strict DocC built and merged
**36 public-module archives**; rendered Gateway snapshot navigation
contained `awaitingReadyFor`, `isReadinessDelayed(after:)` and all four
request-key count properties. Offline DiscordDSLMacros and
DiscordDSLExtensions tests passed **34/five** and **six/one** respectively.

The DSLBot example test was **not run**. Automatic approval review rejected
the attempted command because this task explicitly prohibits consumer work;
no workaround or indirect consumer execution followed. Tools and release
qualification beyond the configured and affected Phase 3 gates were not
performed. No tracker, provider, push, integration, publication, deployment,
consumer or release mutation was made.

The private Git-common receipt directory
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase3-receipts/` retains
23 unfiltered logs as hash-verified gzip files plus seven source-preflight
files. Its `manifest.json` names every command log, raw byte count and
SHA-256, gzip byte count and SHA-256, tested revision and approved base.
The manifest SHA-256 is
`bee2983215a000bd5c71a1f658d4e1da2581a6829b8d1142376aad135a5bb2f2`.
The complete default and native test raw-log SHA-256 values are
`d3b38ac9d8a5aab329d198b56a3988c727dc7ac82312fac354ec2a6a906432f7`
and `20173f3ddf92ac172d48082e2140ddd4bab116711eef777fdb23eb9525235962`.
Compressed logs were decompressed and byte-compared before retention. This
receipt corrects the earlier checkpoint's review limitation where raw payload
logs were removed after only a manifest summary survived.

These checks are **local scripted, embedded and loopback** qualification.
External lease and rate stores, DNS/real outage behavior, Linux, Apple devices,
hosted CI, live Discord, seven-day endurance, consumer adoption and release
remain unqualified. A stalled or unknown remote lease commit remains a
fail-closed operational condition until reconciliation or expiry. The selected
Foundation pre-return 429-head interval, async generation check to physical
callback write, and Gateway transient wire-cause attribution remain separate
qualifications from earlier checkpoint reviews. Independent review of the
sealed Phase 3 candidate against the approved base is the next gate.

## Phase 3 review repair — selected dial handoff and provenance

The user-provided independent review returned **changes required** on sealed
Phase 3 candidate `81252f5c0d4549b05201d6b5546f4017179df562` against
approved base `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. P1 / AC-R04
and AC-R03 identified a live socket selected by `connectUntilStopped` but not
closed when run cancellation arrived during the losing Stop-waiter join. P3
identified the `Docs/Verification.md` claim that T08 and T10–T14 selectors
had run on `81252f5`; their retained combined logs actually tested
`c04878fed4c36dd5e419d7c965695233cdebc5b9`, and `81252f5` was its
five-file documentation/status descendant.

A mechanical extraction of the production dial/Stop task-group race into an
internal `GatewayDialSelection` helper preserved the reviewed post-join
cancellation check. Test-only cancellation-insensitive gates then forced a
selected dial winner, held the losing Stop waiter through group cancellation,
cancelled the run before that join returned, and released it. The native red
filter `selectedDialHandoffClosesWinner|stopFirstJoinsLateDialSocket` ran two
test functions in one suite with **one expected issue**: the selected-first
cancellation arm returned `CancellationError` while its socket stayed open.
The selected-first Stop and Stop-first late-socket arms passed. The red test
closed its deliberately leaked socket after asserting the failure and left no
test-owned waiter behind. Red log key: `handoff-red`.

Repair product commit `1d538f77fac0fe66a1c01e8668437834aa7d2eaf`, tree
`1581fe1f9043493845f432c9ae9d14be9e3f4d04`, changes six owned files:
`GatewayShard.swift`, `GatewayRuntimeTests.swift`, the Gateway DocC lifecycle
guide, `Docs/Gateway.md`, the changelog draft and `Docs/Verification.md`.
The selected socket remains locally owned through loser join and the live
shard-generation check. If cancellation wins before adoption, the helper
awaits the selected socket's close before throwing. If Stop invalidates the
shard during that handoff, it also closes before returning nil. A late dial
result after Stop is closed during joined loser cleanup; the caller retains
its post-return live-generation guard for any later Stop. A separate
cancellation-insensitive physical-close gate proves cancellation cannot
return while close completion is held. The deterministic Stop controls cover
selected-first and Stop-first order. No dependency pin, manifest, Identify
budget, lease contract, request-key boundary or public API changed.

The P3 repair replaces “exact review tip” with the actual prior tested
`c04878f` revision and names `81252f5` as its five-file descendant. The
Gateway API comments and guides describe the selected dial's local ownership
and joined cancellation/Stop cleanup. On the repaired source before commit,
the focused red witness became green (three test functions in one suite,
zero issues), including the held physical-close completion control.

| Exact `1d538f7` local check | Outcome | Private log key |
| --- | --- | --- |
| Default build and complete test | Passed; 3,026 tests/358 suites, two opt-in MLS skips, zero issues | `default-build`, `default-full` |
| Native build-tests, discovery and complete test | Passed; 3,026 tests/358 suites, same two skips, zero issues | `native-build-tests`, `native-discovery`, `native-full` |
| Selected dial handoff control | Three tests/one suite, zero issues/skips | `exact-handoff` |
| T03 first-write certainty | 97 tests/eight suites, zero issues/skips | `exact-t03` |
| T07 trusted intake/projection | 34 tests/three suites, zero issues/skips | `exact-t07` |
| T08 deadline-aware admission | 77 tests/seven suites, zero issues/skips | `exact-t08` |
| T10 NIO dial ownership | 53 tests/five suites, zero issues/skips | `exact-t10` |
| T10b HTTP accept transfer | 27 tests/two suites, zero issues/skips | `exact-t10b` |
| T11 retirement/client/admission | 98 tests/six suites, zero issues/skips | `exact-t11` |
| T12 lease renewal | 39 tests/three suites, zero issues/skips | `exact-t12` |
| T13 Resume/readiness | 61 tests/four suites, zero issues/skips | `exact-t13` |
| T14 request keys | 51 tests/two suites, zero issues/skips | `exact-t14` |

Exact commands for the tested `1d538f7` product were:

```bash
swift build --force-resolved-versions --jobs 2 --scratch-path /private/tmp/local2-t12-default-build
swift test --force-resolved-versions --jobs 2 --no-parallel --scratch-path /private/tmp/local2-t12-default-build
swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests --scratch-path /private/tmp/local2-t10-native-green-build
swift test list --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --scratch-path /private/tmp/local2-t10-native-green-build
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --no-parallel --scratch-path /private/tmp/local2-t10-native-green-build
```

The native red witness on the reviewed source plus the mechanical helper/test
fixture ran the same native `swift test` flags **without** `--skip-build`,
filtering `selectedDialHandoffClosesWinner|stopFirstJoinsLateDialSocket`.
After the fix, the green control added
`selectedDialCancellationJoinsWinnerClose` to that filter. The exact-product
named selectors used the native test command above with `--filter` set to:

| Log key | Exact `--filter` value |
| --- | --- |
| `exact-handoff` | `selectedDialHandoffClosesWinner|selectedDialCancellationJoinsWinnerClose|stopFirstJoinsLateDialSocket` |
| `exact-t03` | `AdmissionAuthorityRaceTests|RESTClientTests|MC29RateAccountingTests|HTTPAdapterTests|SharedHTTPConformanceTests|FoundationTransportTests` |
| `exact-t07` | `ClientRegressionTests|ClientCacheProjectionTests|BridgeTests` |
| `exact-t08` | `GatewayDeadlineTests|GatewayBusyResponseTests|RecoveryTests|MC29GatewayTimingTests|EventHandlerOverloadTests|CommandRouterTests|CommandPolicyTests` |
| `exact-t10` | `ConnectionAttemptTests|WebSocketAdapterTests|HTTPAdapterTests` |
| `exact-t10b` | `IngressAdapterTests|TransportContractTests` |
| `exact-t11` | `GatewayReconnectBudgetTests|GatewayRuntimeTests|GatewayRequestTests|ClientRegressionTests|GatewayDeadlineTests` |
| `exact-t12` | `LeaseReceiptControlTests|GatewayReconnectBudgetTests|ShardOwnershipTests` |
| `exact-t13` | `GatewayRuntimeTests|GatewayStartupTests|GatewayReconnectBudgetTests` |
| `exact-t14` | `GatewayRequestTests|GatewayCommandTests` |

The non-Swift commands were `python3 -m unittest discover -s Tools/ci -v`
with `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY` and lowercase equivalents set
to `http://127.0.0.1:9`, and `NO_PROXY`/`no_proxy` set to
`localhost,127.0.0.1,::1`; `node --test Browser/DiscordActivityBridge/*.test.mjs`;
`python3 Tools/ci/preflight.py source --output /private/tmp/local2-phase3-repair-source-preflight`;
`python3 Tools/ci/documentation_examples.py`;
`python3 Scripts/youtrack_knowledge_base.py verify --root . --revision 1d538f77fac0fe66a1c01e8668437834aa7d2eaf`;
`python3 Scripts/sync_copyright.py`; and
`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2 --output /private/tmp/local2-phase3-repair.doccarchive`.
`git diff --exit-code 81252f5c0d4549b05201d6b5546f4017179df562..HEAD -- Package.swift Package.resolved`
verified the unchanged pins, and `git diff --check` checked the patch.
Log redirection to the private receipt keys did not change these checks.

The exact default runner reported 34 target summaries totalling 3,026/358;
the native runner reported one aggregate 3,026/358. Both skipped only
`selectsEitherApplicableCandidate` and `initialCandidateAcceptedByMLSpp`,
which require opt-in MLS interoperability setup. All selectors overlap the
full suite; their counts are not additive. Native SwiftPM emitted its known
`--build-system native` deprecation warning. No new compiler or test issue
was observed. Source preflight passed 12 components and 34 declared root
targets (not discovered test leaves); `Package.swift` and `Package.resolved`
were unchanged from the reviewed candidate.

The configured Python CI-helper suite passed **749 tests with eight skips**
using host process visibility and closed loopback HTTP proxies; its
release-looking output lines are mocked fixture text, not provider writes.
Node passed **38/38**, standalone DocC examples **32 listings**, offline
Knowledge Base verification **30 sources/40 pages** with no drift or link
warnings, and copyright coverage **202 inline/4,466 central or independent**.
Strict native DocC merged **36 public-module archives**; rendered Gateway
lifecycle guidance includes the selected-dial joined handoff. `git diff
--check`, source preflight, documentation examples and copyright checks
passed on the repair. The private Git-common receipt directory
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase3-repair-receipts/`
contains **26** hash-verified gzip logs plus seven preflight files.
`manifest.json` has SHA-256
`4b1dada07a7baed37d7b53205189d48f40de9991f7d64c2593625a7f7350e57a`;
it records raw/gzip byte counts and digests, the approved base, reviewed
candidate, exact tested repair and tree. Complete default/native raw-log
SHA-256 values are
`08ccd12d6d78896c220fd3132fa59f9f93e6e24211bb8126da36df3aaabf8fa0`
and `b386bed5d029326b0a3f966c16d87e327caaa733de78e2e24e3928bb3eaf815f`.
The red raw-log SHA-256 is
`78d5545dda5266629cf3e6042261a9637bcae6e0a56f905b2d3bf44cf4431a8e`.
Each compressed log was decompressed and byte-compared before retention.

This is local macOS arm64, Apple Swift 6.4.2/Xcode 27.2,
scripted/embedded/loopback qualification only. The helper tests the exact
selected-winner cancellation and modeled Stop decision; existing shard Stop
controls cover live actor Stop in other orders. Hosted CI, Linux, Apple
devices, external lease/rate stores, real DNS/outage behavior, live Discord,
seven-day endurance and release remain unqualified. The pre-existing
Foundation pre-return 429-head interval, async generation check to physical
callback write, and Gateway transient wire-cause attribution remain separate
qualifications. A fresh independent review of the sealed repair against the
same approved base is next; this local result does not claim acceptance.

## Phase 4 T15 — tagged read supersession

Entry was clean `impl/LOCAL2` at user-identified, independently accepted
read-only Phase 3 candidate `a17b644ad110f0c019f56cf69183f2d7b2e82743`.
The approved base `ba8fbca7a5ce75215bca20a478b6f4aba99275de` was its
merge base; standard `main` stayed there. The repository has no stored Phase 3
acceptance verdict for this tip, so the acceptance provenance is the user's
Phase 4 instruction. The implementation coordinator was the sole writer after
the previous handoff released its ownership.

The native red selector on the `a17b644` source plus the new uncommitted
`messageDeleteDoesNotCancelCurrentUser` test fixture failed as intended:
91 tests/nine suites, one issue, `CancellationError` from the shared user GET
after unrelated DELETE 204. The initial restricted-shell Swift attempt could
not compile its manifest because nested sandboxing blocked the compiler cache;
the authorized native runner supplied the actual red result. Red log SHA-256:
`cfc836f057532d57b8e3bc7ee959bb8e558e87d66be8593fa26b1ec4abfbf414`.

Commit `ec8ecbfd949788c2248b36126363e05b4bc5c332`, tree
`f10e0b687202ffd533287892f78b318da208924e`, forwards bounded read tags
to flights and cache, marks superseded generations before cancellation, detaches
waiters once and joins retired physical work while retaining its capacity.
Same-key dependencies union up to 128 tags/65,536 UTF-8 bytes, then become
conservatively unknown. The cache retains its global revision fence; a second
scoped invalidation after the flight join closes the actor handoff insertion
window. Empty read tags are unknown in both completed and in-flight state.
`HTTPReadFailure.superseded` has one fixed safe diagnostic and remains local to
a matched invocation only under `.continueInvocations`; true cancellation,
closed owner and `.failFast` remain terminal. Unsafe mutations are not replayed.

The exact committed SHA passed this native selector: **100 tests/nine suites,
zero issues and zero skips**. It includes the acknowledged two-subscriber
current-user GET held through message DELETE, two successful read results, one
DELETE, a running runtime, and the next command on the same ready connection.
Other controls cover same/disjoint tags and identities, broad invalidation,
legacy unknown and over-budget tags, 65,536-byte equality, caller cancellation,
late held completion, capacity accounting, no stale completed cache entry,
close, owner loss, and fail-fast routing. The integrated fixture gates physical
GET transport entry before DELETE so scripted slots cannot overtake.

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'ReadReuseTests|ReadSafetyTests|RecoveryTests|LifecycleTests|DiagnosticTests' --scratch-path /private/tmp/local2-t10-native-green-build
python3 Tools/ci/documentation_examples.py
git diff --check
git diff --exit-code a17b644ad110f0c019f56cf69183f2d7b2e82743 -- Package.swift Package.resolved
```

The documentation example check passed 32 listings; `git diff --check` and
unchanged package pins passed before the coherent commit. The exact-commit
selector log is Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase4-receipts/t15-exact.log.gz`
(raw SHA-256
`3cc2e2f08664c1f5e0533d6fa9ea51d4060f0cb5486385d14c2497db41e9b151`);
it is private local evidence,
not hosted evidence. This is macOS arm64 scripted/embedded qualification only.
The complete Phase 4 gate, independent review, Linux/devices, hosted CI,
external stores, live Discord and sustained qualification remain pending.

## Phase 4 T16 — oldest observation freshness

T16 began from clean T15 records tip
`659cf9f517942279406507d54d718d57e48f3b33` with the unchanged approved
base `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. On that source plus the
uncommitted deterministic `sparseTopicCannotRenewName` fixture, the native
red selector ran **78 tests/six suites** and produced four expected issues:
after one patch at t=29 seconds and after 100 patches through t=2,900 seconds,
the inherited name was returned at t=31/t=2,902 without a loader. The
no-patch control loaded once. Red log SHA-256:
`c6fe5b59a6e1de1b444a5bf75f656bfe11003fc30ba9712f2e30e9011ef098a0`.

The coherent implementation commit
`8a656e922d87b784ab5c64b688dd91a4e6f13795`, tree
`9d61a0952327b4305c80d6d7289a5d317dda16f1`, captures a still-fresh
previous entry after pruning and order validation. Available sparse merges
conservatively retain the earlier indexed prior deadline or requested TTL;
full replacements, deletion and unavailability receive their own deadline.
At equality pruning prevents expired completeness from being inherited.
The existing global revision, stale-sequence rule, redaction/null semantics,
LRU and byte/index accounting remain in force. No per-field clock was added.

The exact committed SHA passed the native selector: **83 tests/six suites,
zero issues and zero skips**. Cases cover one and 100 sparse patches, t=29.999
seconds and equality, a shorter patch TTL, a full replacement before expiry,
zero TTL, sparse first observation, one joined refresh for two expired misses,
deletion during a held loader, bounded expiry and identity indices, scoped
projection isolation, RESUMED without renewal and fresh READY invalidation.
The existing selected suites also cover null, redaction, unavailable/deleted
state, stale sequence rejection and conservative refresh fences.

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'DiscordCacheTests|EntityCacheScalingTests|ClientCacheProjectionTests' --scratch-path /private/tmp/local2-t10-native-green-build
python3 Tools/ci/documentation_examples.py
git diff --check
git diff --exit-code 659cf9f517942279406507d54d718d57e48f3b33 -- Package.swift Package.resolved
```

Documentation examples passed 32 listings; the diff and unchanged pins checks
passed before commit. The scripted red witness changes two formerly cached
stale-name hits into one loader call each. That is the measured local hit-rate
effect; no production hit-rate sample was taken or inferred. The exact-commit
selector log is Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase4-receipts/t16-exact.log.gz`. This is local
macOS arm64 virtual-time qualification. The complete Phase 4 gate,
independent review, hosted CI, Linux/devices, external stores, live Discord
and sustained qualification remain pending.

## Phase 4 T17 — integration webhook cascade

T17 began at clean T16 records tip
`94b17776f9eb3feda7d4c9678cb7bc93b950b233`. The native red selector on
that source plus an uncommitted `integrationDeleteInvalidatesWebhookCatalog`
fixture ran **33 tests/three suites** with one expected issue: two seconds
after accepted integration DELETE 204, the second guild webhook list still
returned the cached one-element result after only two exchanges. Red log
SHA-256: `4eb3d6be1515aaca557c35b39dca609140dce8c3d5ff8a497a7b3adab4803924`.

Product commit `60201b32ccc68bd355c9ae21328494d69aa7651f`, tree
`2004429145b3ff8f7b3164ca951abc3af9ccd282`, shares the existing
`webhook-catalog` tag at module scope. Only `deleteIntegration` adds it to
the guild mutation tags through the documented helper parameter. The common
REST success path invalidates completed entries and T15 tagged flights after
confirmed success; rejected or uncertain mutation outcomes do not invalidate
or replay. The exact product SHA passed the native T17 selector: **40
tests/three suites, zero issues and zero skips**.

The green cases cover guild/channel webhook lists and individual gets, one
held in-flight list superseded while an unrelated user GET completes, a
separate identity's retained list, ordinary guild-only and direct webhook
mutation behavior, no completed cache, rejected 403, uncertain submitted 500,
one DELETE send on each outcome, and no stale cache entry after the successful
cascade. The test uses transport-entry barriers before DELETE to prevent
scripted request-slot overtaking. Local invalidation is independent of when
Discord finishes its provider-side cascade.

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'GuildEndpointTests|WebhookIntegrationTests|ReadSafetyTests' --scratch-path /private/tmp/local2-t10-native-green-build
python3 Tools/ci/documentation_examples.py
git diff --check
git diff --exit-code 94b17776f9eb3feda7d4c9678cb7bc93b950b233 -- Package.swift Package.resolved
```

Documentation examples passed 32 listings and the diff/pins checks passed
before the coherent commit. This is local scripted/embedded behavior, not a
live provider cascade or externally shared cache qualification.

## Phase 4 checkpoint — combined local qualification

The unchanged approved base was
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. T15 source/test/guide
`ec8ecbf`, T16 `8a656e9`, and T17 `60201b3` form the ordered Phase 4
product lineage, with T15/T16 record commits `659cf9f` and `94b1777`.
The complete local product gate tested **exact** T17 product
`60201b32ccc68bd355c9ae21328494d69aa7651f` on macOS arm64,
Apple Swift 6.4.2/Xcode 27.2. The standard `main` checkout remained clean
at the approved base. The three task selectors were also rerun on their
exact committed source SHAs before the combined gate.

| Exact-product root check | Outcome |
| --- | --- |
| Default `swift build` | Passed; compatible owned scratch, 9.03-second incremental build. |
| Complete default `swift test` | All 34 target summaries passed, totaling **3,050 tests/358 suites**; zero failed summaries, two opt-in MLS skips. The shell session handle expired after the complete log, so its wrapper exit line was unavailable; the unfiltered log contains every target summary. |
| Native `swift build --build-tests` | Passed, status file `0`. |
| Native `swift test list --skip-build` | Passed, status `0`; 3,050 discovered test entries. |
| Complete native `swift test --skip-build` | Passed, status `0`; **3,050 tests/358 suites**, zero issues, the same two opt-in MLS skips. |
| Python CI helpers | Passed **749 tests, eight skips** with host process visibility and closed loopback HTTP proxies. Release-looking lines are mocked fixtures; no provider write occurred. |
| Node browser bridge | Passed **38 tests**, zero failures/skips. |
| Source preflight | Passed **12 components/34 declared root targets**; this is source inventory, not test-leaf discovery. |
| Documentation examples and offline KB | Passed **32 listings** and **30 sources/40 pages**, zero drift/link warnings. The KB command performed no provider operation. |
| Copyright | Passed **202 inline/4,466 central or independent** notices. |
| Strict DocC | Passed a **36 public-module** local archive and rendered navigation inspection after the documented correction below. |

Exact root commands, with separate compatible output roots, were:

```bash
swift build --force-resolved-versions --jobs 2 --scratch-path /private/tmp/local2-t12-default-build
swift test --force-resolved-versions --jobs 2 --no-parallel --scratch-path /private/tmp/local2-t12-default-build
swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests --scratch-path /private/tmp/local2-t10-native-green-build
swift test list --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --scratch-path /private/tmp/local2-t10-native-green-build
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --no-parallel --scratch-path /private/tmp/local2-t10-native-green-build
```

Every preservation run used that native `swift test` command with the listed
`--filter` value. They overlap the full suites; counts must not be added.

| Control | Exact filter | Tests/suites | Status |
| --- | --- | ---: | --- |
| T03 first-write certainty | `AdmissionAuthorityRaceTests|RESTClientTests|MC29RateAccountingTests|HTTPAdapterTests|SharedHTTPConformanceTests|FoundationTransportTests` | 97/8 | 0 |
| T07 trusted projection | `ClientRegressionTests|ClientCacheProjectionTests|BridgeTests` | 35/3 | 0 |
| T08 deadline admission | `GatewayDeadlineTests|GatewayBusyResponseTests|RecoveryTests|MC29GatewayTimingTests|EventHandlerOverloadTests|CommandRouterTests|CommandPolicyTests` | 80/7 | 0 |
| T10 NIO dial | `ConnectionAttemptTests|WebSocketAdapterTests|HTTPAdapterTests` | 53/5 | 0 |
| T10b accept transfer | `IngressAdapterTests|TransportContractTests` | 27/2 | 0 |
| T11 retirement | `GatewayReconnectBudgetTests|GatewayRuntimeTests|GatewayRequestTests|ClientRegressionTests|GatewayDeadlineTests` | 98/6 | 0 |
| T12 lease renewal | `LeaseReceiptControlTests|GatewayReconnectBudgetTests|ShardOwnershipTests` | 39/3 | 0 |
| T13 Resume/readiness | `GatewayRuntimeTests|GatewayStartupTests|GatewayReconnectBudgetTests` | 61/4 | 0 |
| T14 request keys | `GatewayRequestTests|GatewayCommandTests` | 51/2 | 0 |

T03/REST, T12 lease and T14 key controls rechecked finite retry and
first-write certainty, committed renewal and joined release, and
proven-unsent request-key release without mutation replay. T07/T08 and
T10–T13 rechecked trusted admission, physical close/accept ownership,
retirement and Resume. All selectors returned status `0` with no issues or
skips. The full test and selector runs joined their owned transports,
handlers, refreshes, leases and request registrations; no test-owned
compiler/server process was retained. The Phase 4 diff from `a17b644` has
no `Package.swift` or `Package.resolved` change, and `git diff --check`
passed.

The offline helper commands were `python3 Tools/ci/preflight.py source
--output /private/tmp/local2-phase4-static-preflight`,
`python3 Tools/ci/documentation_examples.py`,
`python3 Scripts/youtrack_knowledge_base.py verify --root . --revision
60201b32ccc68bd355c9ae21328494d69aa7651f`,
`python3 Scripts/sync_copyright.py`, and
`node --test Browser/DiscordActivityBridge/*.test.mjs`. The Python CI command
was `python3 -m unittest discover -s Tools/ci -v` with `HTTP_PROXY`,
`HTTPS_PROXY`, `ALL_PROXY` and lowercase equivalents set to
`http://127.0.0.1:9`, and `NO_PROXY`/`no_proxy` set to
`localhost,127.0.0.1,::1`.

Strict DocC initially stopped on two stale generated enum reference pages.
`curate_docc.py --write` refreshed exactly `BotFailureCategory` and
`HTTPReadFailure` navigation. The next conversion exposed one cross-module
link in the BotDSL guide, changed to a code-formatted external type name.
These three documentation-only files were committed as
`5e3982bd7358e0d1ab1d9ebe906e5b9ba5c600c9`. The final archive command
passed with fresh exact-product symbol graphs reused from the preceding
attempts:

```bash
python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2 --skip-symbol-graphs --output /private/tmp/local2-phase4.doccarchive
```

The archive is a local 36-module `.doccarchive`; its rendered navigation and
data contain InvocationRecovery, RateLimitsRetriesAndReuse, ScopedEntityState,
the `HTTPReadFailure.superseded` case and `httpReadSuperseded` category.
Native SwiftPM emitted its known `--build-system native` deprecation warning;
the configured package tests retained the two opt-in MLS skips. No other
new compiler or DocC error remains after correction.

Git-common private receipts under
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase4-receipts/` contain
**32** gzip logs, individually decompressed and byte-compared with their raw
sources, plus seven hash-checked source-preflight files. `manifest.json` SHA-256 is
`bfb784f2e025f00925778d9c913756453060ad661123dbcb24aeef3af3401ab3`;
it records raw/compressed hashes, byte counts, the approved base and exact
tested product. Raw default and native complete-test log SHA-256 values are
`e0c5380ab79af6995eb9bad1c77ae33ceebc1ba6b1dd0adf23c32c43f6b87226`
and `018b0a6e4193a4db14fa090fe2e0897fe549907d24661971ed2adfc7c3fc9ca2`.
The first three DocC failure logs are retained as diagnostic history; only
the final archive is a passing DocC result.

At handoff, process inspection found no owned Swift compiler, test, DocC,
server or helper process still running. The prior compatible worktree `.build`
(2.0 GiB), native scratch (1.7 GiB), default scratch (2.6 GiB), and local
rendered DocC archive (254 MiB) remain under the implementation coordinator
for possible review repair and navigation inspection. They are ignored or
outside Git and have 270 GiB host free space after qualification. Their
cleanup trigger is independent review acceptance or the next authorized
phase transition; the successor coordinator must verify ownership before
removal. After all 32 compressed logs and seven preflight files were
decompressed or byte/hash verified, 69 owned raw log/status files and the
temporary preflight output were removed (15,941,155 raw bytes). The private
receipts remain readable for review.

This local gate does not establish Linux, device/simulator execution, hosted
CI, distributed lease/rate stores, real DNS/outages, live Discord provider
cascade, seven-day endurance, production acceptance, consumer adoption or
release. Downstream consumer, tracker, provider, push, integration,
publication, deployment, Phase 5 and release commands were excluded by the
user's scope. The next gate is fresh independent read-only review of the
final documentation-only descendant against the full approved-base diff.

## Phase 4 review repair — documentation and provenance

The user reported that independent read-only review of sealed
`bcb8832c8f1af859422dcf01c2d34142275ee699` against approved
`ba8fbca7a5ce75215bca20a478b6f4aba99275de` returned **changes
required**. The [Phase 4 review record](../../../Reviews/LOCAL-2.md#phase-4-checkpoint-review--15-december-2026)
lists P4-D1 through P4-D3. Repair commit
`0c0229600a095fcddabbfbe421e10c91077c8037` has tree
`531f3264366d5cf83764e7cb64a6b4b9da9c30fe` and parent `bcb8832`.
It corrects the [verification overview](../../../Verification.md#local-200-work),
[changelog](../../../Changelog-Draft.md#unreleased), public Swift documentation
comments and review record. The new sealed records descendant's exact SHA
belongs in the post-commit Git-common handoff.

The T15 native selector passed **100 tests/nine suites** at its exact source
commit `ec8ecbfd949788c2248b36126363e05b4bc5c332`; the T16 selector
passed **83 tests/six suites** at `8a656e922d87b784ab5c64b688dd91a4e6f13795`.
T17 passed **40 tests/three suites** at product
`60201b32ccc68bd355c9ae21328494d69aa7651f`. The full default/native
suites and nine T03, T07/T08, T10/T10b and T11–T14 preservation selectors
ran at that product as recorded in the [combined gate](#phase-4-checkpoint--combined-local-qualification).
The default suite's missing shell wrapper exit line remains a stated limit.
No selector pass is reattributed to the repaired documentation descendant.

`ReadSafetyTests.supersededLateCompletionCannotReplaceNewFlight` starts a
replacement while the old gate is held, then releases the old gate before
invalidation returns. The same test checks that a one-flight coalescer
rejects new work while a retired exchange is still charged. The changelog
now says the replacement can begin during old work, which stays charged and
is joined before invalidation returns.

The complete `60201b3..0c02296` name/status and Swift diffs were inspected.
They contain only Markdown/DocC changes and three added `///` lines in
`BotFailureDiagnostic.swift`; no executable Swift, test, package manifest or
resolved dependency changed. `git diff --check` on the repair and full
intervening diff, `git diff --exit-code 60201b3 -- Package.swift
Package.resolved`, and `git show --check` on the repair commit passed. This
supports retaining the earlier exact-product tests without rerunning them;
it does not turn those tests into tests of the later commit.

| Repair documentation check | Local outcome |
| --- | --- |
| `python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2 --output /private/tmp/local2-phase4-repair.doccarchive` | Passed with freshly emitted root, macro and extension symbol graphs, checked curation, strict DocC conversion and merge of **36 public modules**. The archive is a local artifact, not a published site. |
| Rendered `data/documentation/discordbotdsl/botfailurecategory/httpreadclosed.json` | Nonempty abstract: “An eligible shared read was refused because its coalescer had closed.” |
| Rendered `data/documentation/discordbotdsl/botfailurecategory/httpreadcapacityexceeded.json` | Nonempty abstract describing a bound reached, including representation size, subscriber count and active exchange limits. |
| `python3 Tools/ci/documentation_examples.py` | Passed **32 DocC example listings**. |
| `python3 Scripts/youtrack_knowledge_base.py verify --root . --revision 0c0229600a095fcddabbfbe421e10c91077c8037` | Offline verification passed **30 source documents/40 planned pages**, zero working-copy sources or configuration and zero link warnings; no provider call. |
| `python3 Scripts/sync_copyright.py` | Passed **202 inline/4,466 central or independent** notices. |

The fresh DocC log is `/private/tmp/local2-phase4-repair-docc.log`, SHA-256
`0c3c100a559b295243ce18652c8b4f05a8ef62c99933159975a15cc1568f6a5e`.
The first exact-SHA offline Knowledge Base source digest is
`5a63384dcc6d88977b13f4781738b305108587920d7e85ee9b52b7a9c2753753`.
The earlier Phase 4 private receipt manifest and its 32 logs/seven preflight
files are unchanged. The old and new local DocC archives each occupy about
254 MiB and remain available to the independent reviewer; the new text log
occupies under 1 MiB. Their owner is the implementation coordinator, with
cleanup after independent acceptance or the next authorized phase transition
once ownership is rechecked. No new product, hosted, Linux/device, live
provider, consumer or release qualification is claimed. Fresh independent
read-only review of the new exact sealed candidate is the remaining Phase 4
gate; Phase 5 stays unopened.

## Phase 5 T18 — failed voice guild retirement

The user authorized Phase 5 T18–T22 only from the independently accepted
`dbaf225b69c097a782389501034c8ab083990e55` entry, with the later
Git-common Phase 4 acceptance receipt checked before editing. Standard `main`
remained clean at `ba8fbca7a5ce75215bca20a478b6f4aba99275de`;
`impl/LOCAL2` was clean at entry with no observed Git operation or competing
writer. Process listing was denied by the sandbox, so cross-process ownership
was not asserted. Three research workers were read-only; the implementation
coordinator was the sole checkout writer. The host had 270 GiB free and the
reused `.build` was 2.0 GiB before the T18 selector. No cache was removed.

**AC-R15 red.** Added `failedSessionFreesGuildBeforeStop`, with a run-failure
gate separate from factory installation and `maximumGuilds: 1`. On the
`dbaf225` product source, the plan's exact command
`swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceManagerTests|VoiceRendezvousTests'`
exited 1: 27 tests/two suites, one issue. The named assertion failed at
`VoiceManagerTests.swift:520`: guild A still had a retained slot before Stop.
Log `/private/tmp/local2-p5-t18-red.log` SHA-256
`e597392172b797e3da05f739dc4f14b43f3faeb817f4f537f3854d05e44b2b01`.
The first sandboxed invocation could not write SwiftPM's existing build DB
or the compiler cache; the same command with the authorized filesystem access
produced the red result.

**AC-R15 green.** `sessionFinished` now reserves the existing once-only close
for the exact routing and credential generation, then returns without joining
its own run task. That close joins cleanup, sends at most one applicable leave,
logs a failed sender without revealing its error, and removes the slot even on
leave failure. The final fixture gates only A's run failure so B can stay
running. The same exact selector command exited 0 with 27 tests/two suites and
zero issues. It covers post-install failure, immediate-failure join race,
slot reuse, existing explicit leave, replacement, move, server departure,
sender failure, overlapping leaves and Stop controls. Log
`/private/tmp/local2-p5-t18-green2.log` SHA-256
`31f4f7834c277aed20155aed745d46f5c32016b06910c522412d08f279eeb835`.
An intermediate green run exited 1 because the old immediate-failure test
assumed a successful join even if the run ended during installation and B was
configured to fail as well; those fixture expectations were corrected before
the passing run. `python3 Scripts/sync_copyright.py`, `git diff --check` and
`git diff --cached --check` passed before the explicit four-path commit.

The exact source/test/guide commit is
`d825d4948201110a875ca0fe690615f7053df936`, tree
`9b3cb7a8e0f56bbb3ba1bdc79c206a1a599783dc`. The checked worktree was
clean afterward; its tree matches the just-tested working tree. This is local
SwiftPM qualification, not device, real audio, hosted or live-provider proof.

## Phase 5 T19 — media readiness and Speaking intent

**Entry and AC-R16 red.** Sole writer resumed clean `impl/LOCAL2` at
`21939cb2e18d0568637f699b2e5da2a19ce5b8e3`, after T18 source
`d825d4948201110a875ca0fe690615f7053df936`. The approved base is
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`, and the independently
accepted Phase 4 entry is `dbaf225b69c097a782389501034c8ab083990e55`.
With only fixtures changed, the plan's native selector
`swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceSessionTests|VoiceStateMachineTests|VoiceMediaPipelineTests'`
compiled but parked in an older VoiceSession test and was interrupted (exit 130).
That is not red evidence. Two test-only compile mistakes were corrected before
the discriminating command with identical flags and
`--filter 'readyAfterSpeakingAndAuthorization|offSurvivesMembershipAndResume'`
exited 1 on the unchanged T18 product: two tests/one suite, six intended
issues. A held first Speaking write exposed `.ready` and a pipeline, and
premature `play` disposed the owner; explicit off was followed by unsolicited
on and outbound permission after membership renewal and Resume. Log
`/private/tmp/local2-p5-t19-red-named.log`, SHA-256
`076e5c1c50c0e6f14df7f37431402c72aa89920d91ea70e089c36d07febed3f0`.

**Repair.** Voice now distinguishes desired Speaking, socket-confirmed Speaking,
the socket generation, authorization epoch and outbound permission. The one
Speaking writer captures its socket and pipeline, validates a candidate reducer
without publishing it, completes signaling, applies both media gates and merges
only the authorized phase. Off intent survives delayed on completion, renewal
and Resume. Premature `play` returns `.unavailable` without closing a healthy
session; an admitted playback Speaking transport failure still closes it.
Session-managed pipelines claim gate authority before exposure, so retained
references cannot use public standalone setters to reopen media. Standalone
pipeline use remains available. Manual-clock gates in the test fake open after
sleeper registration, and the playback control supplies a new frame after
reauthorization. No codec, crypto primitive, provider, dependency pin or
package manifest changed. Voice still uses an injected command sender and
DAVE still depends on Voice.

**Green and controls.** All results below are local offline Mac arm64 with
Apple Swift 6.4.2, the pinned SwiftPM resolution, two build jobs and serialized
tests. The product/test working tree was committed unchanged as
`c316d6405665fce7ec9c92e3e5aa93f08e8715ba`, tree
`0657c312e1991cea846cc5d22004cc1d7d190247`.

| Selector appended to `swift test --force-resolved-versions` | Result |
| --- | --- |
| `--build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'readyAfterSpeakingAndAuthorization|offSurvivesMembershipAndResume|speakingWriteFailureNeverPublishesMedia|stopFencesHeldSpeakingCompletion|offDuringRenewalFencesObsoleteSpeakingCompletion|offDuringHeldSpeakingOnDoesNotReopenOutbound|admittedPlaybackSpeakingWriteFailureClosesSession|retainedPipelineCannotSendDuringMembershipRenewal'` | Exited 0, **8 tests/one suite**, zero issues. `/private/tmp/local2-p5-t19-named-final.log` SHA-256 `681b1f63ba9a2bac98eda5c585c02cff8bce02733ffabe4a5c5da3a29bd3efbd`. |
| `--jobs 2 --no-parallel --filter 'VoiceSessionTests'` (default build system) | Exited 0 after a 302.29-second full package graph build, **39 tests/one suite**, zero issues. `/private/tmp/local2-p5-t19-voice-session-default.log` SHA-256 `0bc06978e2ce9635fb7fad7c599412234c4777d4b5a55d7c6195a88b5aee1dde`. Includes failure, Stop, off/renewal/Resume, stale completion, retained gate authority, cancellation, five protected silence frames and intentional restart. |
| `--build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceStateMachineTests'` | Exited 0, **20 tests/one suite**, zero issues. `/private/tmp/local2-p5-t19-state-machine.log` SHA-256 `07edb0a5289d6e6b9878a58cfe914c09d7cdce73d2199f680b99e7ba2f1064ad`. Candidate validation leaves phase suspended; merge preserves live ACK debt and sequence. |
| `--build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceMediaPipelineTests'` | Exited 0 after the gate-authority change, **30 tests/one suite**, zero issues. `/private/tmp/local2-p5-t19-media-pipeline-final.log` SHA-256 `0fe5198cb67f2e8877da420b019610dbb2012c04dd961083ac8baab8e31aa55e`. Standalone public gates and secure send/receive remain operative. |
| `--build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'pcmReauthorizationWaitIsBounded'` | Exited 0, one parameterized test/two cases after a real opcode-11 revoke. `/private/tmp/local2-p5-t19-pcm-wait.log` SHA-256 `e17461e892666cd57c2936199d2bcb17384b3869e3d587cd21fc71dc1c89b5d2`. |
| `--build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'finitePlaybackTerminatesSpeakingAndCanRestart'` | Exited 0, one test/one suite. `/private/tmp/local2-p5-t19-finite-playback.log` SHA-256 `379ffbe08effc9dd6fc18bfeae09ff22b2eab670123d183b8873d93d564355b3`. |

The exact combined native selector was interrupted on intermediate T19 trees
after its helper parked at different VoiceSession playback boundaries without
a failed assertion. A quiet variant and a VoiceSession-only native selector
also parked; none has a passing receipt. The final exact combined native
selector was not rerun after the last fixes. The complete default VoiceSession
pass and final native StateMachine/Pipeline and named controls establish the
stated local behavior but do **not** satisfy that combined native check.
Repeat it at the Phase 5 candidate gate and investigate any recurrence.

`python3 Tools/ci/documentation_examples.py` passed 32 DocC listings;
`python3 Scripts/sync_copyright.py` passed 202 inline and 4,466 central or
independent notices. `git diff --check`, `git diff --cached --check`,
`git diff --exit-code -- Package.swift Package.resolved`, complete staged
diff inspection and `git show --check` passed. Fresh symbol graphs and strict
DocC, full Phase 5/default/native regression, offline Knowledge Base at the
full sealed SHA and independent review remain for the Phase 5 exit gate. This
task did not qualify devices, real audio, interoperability, hosted CI or live
providers. The compatible `.build` grew from 2.0 GiB to 4.4 GiB after the
default graph; at least 268 GiB remained free. The implementation coordinator
retains that compatible cache for T19b–T22 and the Phase 5 gate within the
shared budget. Compact local logs remain as bounded review evidence;
disposable probes may be removed by their owner at the next phase handoff.

## Phase 5 T18 fixture repair — automatic leave failure

An independent read-only skim of T18 found no product defect, but the first
`failedSessionFreesGuildBeforeStop` fixture used a fixed 10,000-yield loop to
infer close completion and did not directly exercise automatic-close sender
failure. After the clean T19 records tip
`ee97608ce82bb20175d56ee9ede84d049f8b2f08`, the implementation
coordinator replaced that loop with an observed automatic leave command and a
join on the same close owner. The new
`failedSessionLeaveErrorStillFreesGuild` gates the automatic leave sender,
joins it through an isolated concurrent caller, observes the exact shared
sender error, one leave command, removal despite failure and successful guild
B admission before Stop. This repairs T18 acceptance evidence without changing
product code, package inputs or the T19 behavior under test.

The exact plan selector
`swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceManagerTests|VoiceRendezvousTests'`
exited 0 with **28 tests/two suites**, including both T18 failure fixtures and
zero issues. `/private/tmp/local2-p5-t18-repair-green.log` SHA-256
`c9e1826752a2bd4cf15848e5dca0d36fe4d15b0964656975d1ce656538f9963e`.
`python3 Scripts/sync_copyright.py`, `git diff --check`, staged whitespace,
explicit-path diff inspection and `git show --check` passed. The sole changed
path is `Tests/DiscordVoiceTests/VoiceManagerTests.swift` in
`fcb0b17d5c5f26171c72f7b32d07e3ce69d01201`, tree
`851b7f0b02ab1361d22c40521fcf5fd41860c283`. This test-only descendant
does not reattribute T19 tests to a later product SHA. No separate red run was
needed for the fixture repair; the original named T18 red witness remains in
the [T18 receipt](#phase-5-t18--failed-voice-guild-retirement).

## Phase 5 T19b — pending and terminal voice reauthorization

**Entry and characterization.** The sole T19b writer entered clean
`impl/LOCAL2` at `2738c4820b69c102c345245c83c5a97c1e1e0274`, tree
`5cfe0b8b5e02e03ed54933c8fc2b012dbcf9d15c`, after the T18 fixture
repair. The approved base remains
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. Only the T19b synthetic
fixture changed for the red run; product code was still at the entry revision.
The first attempted native red run was blocked before compilation by sandbox
denial of the worktree `.build` database and Clang module cache. With the
authorized local build permissions, a test-only access-level compile mistake
was corrected before behavioral interpretation. The exact discriminating red
command was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'terminalReauthorizationWithHealthyHeartbeats'
```

It exited **1** with three cases and **two intended issues**: after a prior
healthy ACK, the closed and unclassified backend authorization errors were
swallowed and replaced by a reconnect failure. Caller cancellation propagated
as a green control. The final characterization retains the socket after
self-disconnect and races joined termination against an observed later ACK,
with a bounded Stop fallback; it closes only for the backend's causal terminal
error. `/private/tmp/local2-t19b-red.log` is 4,758 bytes, SHA-256
`ee2232a0eba7845a34bd9902509402f792b4f249da082ef24a65d4e477cc8cf7`.
The contrast command with identical flags and
`--filter 'pendingReauthorizationCanRecover'` exited **0**: one temporary
pending epoch reauthorized on the next authenticated control, with no outbound
send while suspended. `/private/tmp/local2-t19b-control.log` is 1,816 bytes,
SHA-256 `60fab07d58364e074f636dc03c2f604a80d7ffbd1e0f526b2ac1a9776a7ae4da`.
The real DAVE fixture also confirms authenticated local self-disconnect closes
its backend; only `DAVESessionError.mediaUnavailable` reports `isPending`.

**Conditional repair.** Because terminal errors were demonstrably swallowed,
Voice now recognizes `VoiceAuthorizationFailure.isPending` for temporary epoch
absence only. DAVE conforms with `.mediaUnavailable` alone. Cancellation,
closed, unknown, invalid and admission failures propagate. This is a public
behavior migration for custom `VoiceSessionE2EE` backends: recoverable errors
must explicitly conform; all unclassified errors terminate. Voice keeps one
joined `handshakeTimeout` sleeper for initial/Resume negotiation and each later
uninterrupted authorization epoch. ACKs and repeated pending controls do not
extend it. A fresh per-attempt expiry stream prevents a canceled old socket
watcher from disabling Resume supervision. Expiry and unexpectedly failed
clock sleeps revoke both media gates before a fixed terminal outcome. The
authorization epoch, socket generation and gate revision fence late success,
late Speaking and obsolete timeouts. Stop, success and replacement cancel and
join the sleeper. No playback caller is required for expiry.

The coherent source/test/Docs/DocC commit is
`fb02b0e2a88f82a6fdd44e64f4c56f9671c95b17`, tree
`240a2b93e7eb959f58e8b1b28c6401af8fd2c83a`, directly after entry
`2738c482`. It changes no codec, cryptographic primitive, provider, manifest,
pin or package dependency. Voice still depends on its injected sender/backend;
DAVE depends on Voice.

**Green and controls.** The final exact plan selector was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceSessionDAVETests|DAVEProtocolSessionTests|VoiceSessionTests'
```

It exited **0**, **65 tests/three suites**, zero issues, on local macOS arm64
with Apple Swift 6.4.2, two jobs, serialized tests and pinned SwiftPM
resolution. The same product/test tree was committed unchanged at `fb02b0e`.
The suites cover the named terminal/healthy-ACK characterization, real DAVE
self-disconnect, pending recovery, current epoch expiry without playback,
repeated pending and ACKs, timely recovery, late success, stale expiry, Resume,
clock scheduling failure, cancellation and zero owned sleepers after terminal
cleanup. `/private/tmp/local2-t19b-combined-final.log` is 83,372 bytes,
SHA-256 `e5505def3f7b808c11fda1f01df90fe18bbcec48992a7e966107ca59ae4e5532`.

`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
--output /private/tmp/local2-t19b-final.doccarchive` emitted fresh root,
macro and extension symbol graphs, passed curated navigation and strict DocC,
then merged **36 public modules**. The new Voice authorization type and DAVE
`isPending` property rendered in the local archive before scratch release. The first DocC attempt
correctly detected stale generated navigation for the new public type; the
page was refreshed from the fresh graphs with
`python3 Tools/ci/curate_docc.py --repository . --symbolgraphs
.build/out/symbolgraph --write`, then strict conversion passed.
`/private/tmp/local2-t19b-docc-final.log` is 817,767 bytes, SHA-256
`9b2ad73afdfdd4e9c03ea3e0afc4d43ac4c75ce072e12d8dd6f065144572160f`.
`python3 Tools/ci/documentation_examples.py` passed **32 listings**.
`python3 Scripts/sync_copyright.py --root .` passed **202 inline/4,467
central or independent** notices after the new DocC page was staged.
`git diff --check`, staged whitespace, `git show --check`, complete staged
changed-file inspection and `git diff --exit-code -- Package.swift
Package.resolved` passed. Offline Knowledge Base verification at full
`fb02b0e2a88f82a6fdd44e64f4c56f9671c95b17` passed **30 sources/40
planned pages**, zero working-copy sources and zero link warnings. Its
`/private/tmp/local2-t19b-kb.log` is 379 bytes, SHA-256
`533efd709011df927fe47e64a179dde7ba2b7ba96c522914d4096e1bc4cec949`.

This is **local offline evidence** for AC-Q04. Device, real audio, independent
interoperability, hosted CI, live-provider, consumer and release qualification
remain unverified. The phase-wide default/native regressions and exact-SHA
independent review remain for the Phase 5 exit gate after T20–T22. Compatible
`.build` is retained at 4.4 GiB for the next serial task; the shared filesystem
had 266 GiB free. Both task-owned temporary DocC archives were released;
compact logs and source evidence remain for review. No tracker, provider, push,
integration, publication, deployment or Phase 6 work occurred.

## Phase 5 T20 — bounded Voice control intake and UDP retry

**Entry and AC-R17 red.** Sole writer entered clean `impl/LOCAL2` at
`94f1391ba3f3ff1fb7492573eb5621bc6e3f3637`, tree
`066701052512f67751925b2774f9a08f8e7fcf1e`, after T19b's
independently unreviewed local implementation. Standard `main` stayed at
approved `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. With only
`timelyACKDuringDiscovery` and `freshIdentifyClearsPartialUDP` plus their
scripted fixtures changed, the exact plan selector was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceSessionTests|VoiceStateMachineTests|VoiceGatewayTests'
```

It exited **1 with 79 tests/three suites and four intended issues** on the
unchanged product. The held discovery starved ACK processing before the next
heartbeat, and the pre-selection retry retained old UDP state: the second
Ready ended in `invalidTransition`, with no second factory admission or
SSRC-77 discovery request. `/private/tmp/local2-p5-t20-red-selector.log` is
SHA-256 `b4bf35fc7419c57d7978e6c69f276fa5bf3f483bfd8d3bd7cdfd60db378759ce`.

**Repair.** One socket reader parses each bounded control once, validates ACK
nonce/debt immediately, and admits other controls to a joined FIFO worker.
`VoiceControlQueue` charges active frames and bypassed ACK markers toward
32 records and checked `4 × maximumFrameBytes` wire bytes. Only the contiguous
applied arrival prefix advances `seq_ack`, including `UInt16` wrap; overflow
throws the documented public `controlQueueCapacityExceeded` case and closes.
A synchronous missed-heartbeat attempt fence preserves that causal error
against late ACKs or suspended backend output. UDP factory, request, reply,
peer check, deferred local binding and Select Protocol are checked against
the exact attempt. A pre-selection retry joins the old reader/worker and
releases partial UDP, early controls and attempted source bindings before
fresh Identify; post-selection/pre-description loss still requires rejoin.
True Resume retains its UDP reader, cipher, pipeline and packet history.
The T19b deadline remains per uninterrupted authorization epoch. Readiness
now clears its suspension flag and releases the Speaking writer before an
awaited timer join, so public `.ready`, `mediaPipeline()` and `setSpeaking`
agree. Stop is rechecked after awaited deadline disarm, media revoke, peer
close lookup, partial UDP close and socket close, before retry scheduling.
Voice still uses its injected command sender and DAVE still depends on Voice.

The coherent source/test/Docs/DocC commit is
`6e070cd59f3e67dc2856eeae4231d2cd8e137a3b`, tree
`de69e896814eaf5b318992be3938eb9e31dd4e87`, directly after the T19b
records tip. The final native focused source/test working tree was committed
unchanged at that SHA. No codec, cryptographic primitive, provider, manifest,
pin or package dependency changed. `Docs/Migration.md` records the new
public enum case for exhaustive switches.

**Green and controls.** The final local Mac arm64/Apple Swift 6.4.2 native
command, with two build jobs and serialized tests, was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'timelyACKDuringDiscovery|freshIdentifyClearsPartialUDP|controlQueueOverflowDuringDiscovery|wrongACKDuringDiscoveryFailsClosed|lateACKAfterMissedDeadlineKeepsFreshIdentify|repeatedFreshIdentifyReleasesPartialUDP|stopDuringDiscoveryStageJoinsOwners|stopDuringRetryCleanupPreventsNewAttempt|stopDuringPeerCloseClassificationReturnsNormally|boundedControlQueueTracksAppliedPrefix|acknowledgedHeartbeatDoesNotSkipAppliedSequence|bufferedResumeKeepsMatchedIdentity|heartbeatACKDoesNotExtendPendingAuthorization|interruptedProtocolSelectionRequiresFreshJoin'
```

It exited **0, 14 tests/three suites, zero issues**. Parameterized cases
include six held discovery stages, two held retry cleanup stages and four
true Resume variants. It also covers two timely ACKs and unchanged attempt
count, delayed/wrong ACK, 32-entry and byte overflow, sequence prefix/wrap,
partial UDP slot reuse over repeated retries, one socket reader, Stop and
post-selection rejoin. `/private/tmp/local2-p5-t20-focused-final.log` is
SHA-256 `716d501191de272057963f673d88b893885fe16e3505e46520bbaab13d71a3a4`.
The final compiled bundle's T19b preservation selector used the same native
flags plus `--skip-build --filter
'terminalReauthorizationWithHealthyHeartbeats|pendingReauthorizationCanRecover|pendingReauthorizationWithoutPlaybackExpires|authorizationClockFailureIsTerminal|heartbeatACKDoesNotExtendPendingAuthorization|staleAuthorizationExpiryCannotCloseNewEpoch|pendingAuthorizationAfterResumeStillExpires|lateAuthorizationSuccessAfterDeadlineStaysClosed'`.
It exited **0, eight tests/one suite**, zero issues; log
`/private/tmp/local2-p5-t20-t19b-preservation-final.log`, SHA-256
`76c47150d37c5d3acc31b2117618b31256522f9e5fc2d243ca833596c902c697`.

The **exact combined native** plan selector was attempted on intermediate
T20 trees. Initial attempts exposed older `VoiceSessionTests` read-entry
fixtures that assumed control effects had finished; those fixtures now wait
for observable phase or completed authorization events. A same-binary focused
matrix passed, then the broad `--skip-build` replay stalled without a failed
assertion at a later unrelated session test. The final exact combined native
selector was not rerun after the last Stop fixes. One default-build-system
`swift test --force-resolved-versions --jobs 2 --no-parallel --filter
'VoiceSessionTests'` build completed in 22.40 seconds on an intermediate tree,
but its helper stalled at `pcmPlaybackSurvivesMediaReauthorization(false)`
without a failed assertion and was interrupted. These are **incomplete**
qualifications, not passes or confirmed product defects. Repeat the complete
native/default Phase 5 gates at the final candidate and investigate any
recurrence; this focused result does not substitute for them.

`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
--output /private/tmp/local2-p5-t20.doccarchive` emitted fresh root, macro and
extension symbol graphs, checked curation, converted and merged **36 public
modules** with strict DocC diagnostics. The rendered VoiceControlFailure
`controlQueueCapacityExceeded` abstract is nonempty. Its text log is SHA-256
`e289b3256388b8ea46931eeb693ea9324fb1ac103a73f92a86337fbe3920e5e7`.
`python3 Tools/ci/documentation_examples.py` passed 32 listings;
`python3 Scripts/sync_copyright.py --apply` and the final check passed 202
inline and 4,468 central or independent notices after staging the new queue
source. `git diff --check`, staged whitespace, complete staged inventory/diff,
`git show --check` and unchanged `Package.swift`/`Package.resolved` passed.
Offline Knowledge Base verification at full product SHA
`6e070cd59f3e67dc2856eeae4231d2cd8e137a3b` passed 30 sources/40
planned pages, zero working-copy sources and zero link warnings; log SHA-256
`8999c65ae86ba3443361f491cf8a8fc85f4cb4c4347342effa10ed980d5fc711`.

This is **local offline evidence** for AC-R17. It does not establish device,
real-audio, interoperability, hosted, live-provider, consumer or release
qualification. The compatible `.build` is 4.5 GiB, the local strict DocC
archive 254 MiB and the shared filesystem had 264 GiB free. The build cache
remains owned for T21–T22 and the final Phase 5 gate; the DocC archive is
disposable after its rendered symbol/log evidence is recorded. No tracker,
provider, push, integration, publication, deployment or Phase 6 work occurred.

## Phase 5 T21 — RTP sample time across idle talkspurts

**Entry and AC-R18 red.** The sole T21 writer entered clean `impl/LOCAL2` at
`59fbf876c6b2561f8a80afce876846c10d928cd3`, tree
`1af12ac1baf93b6398c92060b68b59f8357743a0`, after T20's coherent
product and records. The standard `main` checkout remained at approved base
`ba8fbca7a5ce75215bca20a478b6f4aba99275de` and was not edited.
With only `sameSourcePlaysAfterIdle` added to
`Tests/DiscordVoiceTests/VoiceMediaPipelineTests.swift`, the exact plan
selector was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceMediaPipelineTests|VoiceSessionTests|VoicePacketTests'
```

The new sender/receiver fixture sent five protected termination frames, then
advanced **0, 1, 10 and 1,000** empty 20 ms playout slots before ten packets
at cadence from the same SSRC. Zero idle slots passed. The 1, 10 and 1,000
cases each recorded the required red decoded-frame-count failure against the
unchanged product; the resumed old RTP timestamp was late to the receiver.
The broad selector later parked in `interruptedProtocolSelectionRequiresFreshJoin`
after its expected `voice.session.failed` diagnostic and was interrupted
(shell exit **130**); it is
**not** a completed red suite. The retained log
`/private/tmp/local2-p5-t21-red-selector-authorized.log` is SHA-256
`5ca185d36ebc1e9f6629f7d451e44898ba94c4c9ec593c0fce0a81602ff79a22`.
An earlier sandboxed attempt could not write SwiftPM's build database/Clang
cache and ran an old bundle, so it supplies no red evidence.

**Repair and coverage.** The one shared private
`reserveTimestamp(frameCount:at:)` now reserves actual 48-kHz PCM, parsed
Opus, DTX and termination-frame durations after pacing and validation. Its
first-admitted monotonic anchor and checked `UInt64` sample cursor survive
Speaking off, authorization loss and Resume independently of the pacing
deadline. Elapsed time is computed from that same anchor in 400 exact
120-sample quanta per second, preserving fractional remainders. Only restart
or full-period lateness advances to the larger elapsed position; sub-frame
lateness retains scheduled cadence. Initial offset is added once on the wire,
whose 32-bit timestamp alone wraps. A forward gap at the first quantum beyond
half the RTP range requires `VoiceSessionFailure.rejoinRequired` before a
new RTP sequence or transport nonce. The guard also accounts for an ambiguous
prior UDP attempt. Generation checks after paced waits, one-send admission,
real codec/transport protection, receive reorder and genuine late rejection
remain in place. No codec, crypto primitive, provider, manifest, pin or
dependency changed.

The coherent seven-path source/test/Docs/DocC commit is
`71c215a2ffae29793896f6b5eec2df3cc547e090`, tree
`5b3727a10c51e646f221be8759bfa6b51377269b`, directly after the T20
records tip. The final native media/packet suite was run on the same product
and test tree before that commit; the staged diff was inspected and contained
no later Swift changes. Its exact command was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceMediaPipelineTests|VoicePacketTests'
```

It exited **0 with 43 tests/two suites and zero issues**. All four named idle
cases decoded exactly ten resumed 960-frame PCM packets without late rejection
and asserted each RTP timestamp. Other controls exercised variable 120/960
sample packets, PCM DTX and five silence frames, 20.1 ms fractional restart
carry, 32-bit wire wrap with successful playout, the permitted and first
ambiguous 120-sample quanta around half-range, a failed UDP attempt, stale
paced wake, authorization revocation, reorder, duplicates and genuine late
packets. `/private/tmp/local2-p5-t21-media-packet-final.log` is SHA-256
`51abd7f534cd82b30a93617151d71cfd216ecca25cd7b7c2cf1611177cae04cf`.
After sealing, the same compiled native bundle ran
`swift test --force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel --skip-build --filter
'bufferedResumeKeepsMatchedIdentity'`: **0, one parameterized test/four
cases**, with preserved pipeline identity, sequence and nonce and a measured
2,400-sample timestamp after its scripted 50 ms reconnect. Its log
`/private/tmp/local2-p5-t21-buffered-resume-final.log` is SHA-256
`45bedf13b4292a16d78ac203997a02edcae7985a5848858fd49a8d34a60ee773`.

**Incomplete selectors.** The exact native green selector above compiled at
the final source/test tree but emitted no test events after the build and was
interrupted after a bounded wait (exit **130**, log
`/private/tmp/local2-p5-t21-green-selector.log`, SHA-256
`75c2861a1a2746c109c79859ac2861cc57d874c95196ad76a1e063f5c223a00c`).
The isolated native `pcmPlaybackSurvivesMediaReauthorization` build compiled
the updated accepted-UDP-send clock observer but likewise emitted no test
events before interruption (exit **130**, log
`/private/tmp/local2-p5-t21-pcm-timeline-control.log`, SHA-256
`f6d118e7608c39ee5496b0edcca0ec22e6581bc01dbaed9820b138639362a35c`).
A bounded default-build-system invocation with `--filter
'pcmPlaybackSurvivesMediaReauthorization'` also compiled but emitted no test
events before interruption (exit **130**, log
`/private/tmp/local2-p5-t21-pcm-default.log`, SHA-256
`8acac907f4896778ecf6096cae40d532c4b0ddfa9b8d7b81842147efb5e314c0`).
The PCM assertion now derives 120-sample-quantized elapsed time from the
scripted peer's actual accepted send instants; its execution remains
**unverified**, and none of these incomplete runs is counted as a pass.

**Documentation and hygiene.** At the full product SHA,
`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
--output /private/tmp/local2-p5-t21-final.doccarchive` emitted fresh root,
macro and extension symbol graphs, checked curation, and merged **36 public
modules** under strict DocC diagnostics. The rendered DiscordVoice
`MediaAndPlayout` guide contained the new timeline text and appeared in the
archive index. `/private/tmp/local2-p5-t21-docc-final.log` is 817,769 bytes,
SHA-256 `f3505ed3226edb7b1e265c000ccb7d6087e8fed6b282fc4611cea7e9d03bafab`.
`python3 Tools/ci/documentation_examples.py` passed **32 listings**.
`python3 Scripts/sync_copyright.py --apply` and the exact-commit check
passed **202 inline/4,468 central or independent** notices. `git diff
--check`, staged whitespace, complete staged inventory/diff, `git show
--check`, unchanged `Package.swift`/`Package.resolved` and clean product
worktree passed. Offline `python3 Scripts/youtrack_knowledge_base.py verify
--root . --revision 71c215a2ffae29793896f6b5eec2df3cc547e090`
passed **30 sources/40 pages**, zero working-copy inputs and zero link
warnings; log `/private/tmp/local2-p5-t21-kb.log` is SHA-256
`929670bf45f9876cba8820315e92dd018918ac239f56396bdf93d4e98d565633`.

This is **local offline** AC-R18 evidence. It does not establish the complete
Phase 5 native/default suites or the manager-to-media failure/next-guild
integration test, which remain for the exit gate after T22. Device, real
audio, independent interoperability, hosted CI, live-provider, consumer and
release qualification remain unverified. The compatible 4.5 GiB `.build`
remains owned by the implementation coordinator within a 264 GiB free shared
filesystem budget. The two task-owned 254 MiB DocC archives were released
after the rendered guide/index and passing logs were checked. No tracker,
provider, push, integration, publication, deployment or Phase 6 work occurred.

## Phase 5 T22 — live decoder capacity and lifetime receive history

**Entry and AC-R19 red.** The sole T22 writer entered clean `impl/LOCAL2` at
`63a7628e514148c669a82bdf17c11ff973bf3897`, tree
`9aaf8375d24aa2a9684f57387974b7f89f2ec847`. Standard `main` remained
at approved `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The named
`speakerTurnoverRequiresFreshKeyAtHistoryLimit` fixture and scripted UDP read
barriers were first added with production source unchanged. It used real
XChaCha20-Poly1305 transport AEAD over complete synthetic RTP/E2EE Opus frames:
A authenticated, departed, B registered, then C arrived. The old configuration
could express one live stream but no separate two-window history budget.

The exact red plan selector was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'VoiceSessionTests|VoiceMediaPipelineTests|VoiceTransportCipherTests'
```

The first sandboxed attempt failed manifest/Clang-cache access before a valid
build. A task-local cache retry still reported a read-only `.build/build.db`
and ran a stale bundle; neither is test evidence. With authorized access to the
owned build cache, the exact selector compiled `VoiceSessionTests.swift` and
reached tests but parked in the existing
`idlePacingReanchorsWithoutCatchUp(false)` native helper case before the named
fixture. It was stopped after a bounded wait (shell exit **130**), log
`/private/tmp/local2-p5-t22-red-selector-escalated.log`, SHA-256
`99c566b63be616f12e181e844e74a99377381ea102b1b3ddcccb0a0f12ef8c59`.
The compiled bundle then ran:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --skip-build --filter 'speakerTurnoverRequiresFreshKeyAtHistoryLimit'
```

It exited **1, one test/one behavioral issue**: the required B-playable,
C-rejoin and no-ready-after-exhaustion assertion was false. The unchanged
session passed its live-stream cap to the cipher and swallowed the authenticated
history-limit error as a routine packet rejection. Log
`/private/tmp/local2-p5-t22-red-named-escalated.log`, SHA-256
`cd0f9917a67d674922492418fd32f1a642d9d7c6ada9d1f656a104576f1c16c2`.

**Repair and focused green.** `VoiceSessionConfiguration` retains its
`maximumReceiveStreams` live limit of 1...1,024 (default 64). Its old
initializer now delegates with `max(256, maximumReceiveStreams)` retained
history windows. A new initializer validates
`maximumReceiveHistoryStreams` from the live limit through 65,536; only that
value goes to `VoiceTransportCipher`. The pipeline and membership retain the
live decoder bound. The cipher implementation and no-eviction rule were not
edited. After real transport authentication proves a new SSRC exceeds history,
`receiveMedia` synchronously fences the session, revokes its pipeline gates,
logs exactly one fixed safe reason and throws
`VoiceSessionFailure.rejoinRequired`. Stop retains precedence if it completed
during the gate await. Authorization and attempt effects cannot reopen the
exhausted key; no Resume loop or key reuse is introduced.

The named green selector passed **one test/zero issues** after the fixture
adopted the new explicit one-live/two-history initializer. The additional
`receiveHistoryExhaustionSurvivesResume` selector passed **two session tests**
with the named turnover case; its log is
`/private/tmp/local2-p5-t22-session-resume.log`, SHA-256
`6bea01a427857639230672a6d948b83f638a16cc2ac00d32a5ec7cd3b0508fc3`.
The isolated `mediaHistoryFailureFreesManagerSlotForFreshKey` selector passed
**one test**: a real supervised session failed from authenticated history
exhaustion, the manager released its `maximumGuilds: 1` slot before Stop, and
guild B rejected an old-key packet then played a distinct-key packet. Log
`/private/tmp/local2-p5-t22-manager-integration.log`, SHA-256
`e0ed12496b1b6114b45aa96931bb3aba6ffe306fd1a52900581a14265066307e`.

The final focused command compiled the source/test tree subsequently committed
without Swift changes as product `ca0ee64a02f425e074a0218f2deedb45afee7bf1`
(tree `ec67f453961eeb2e39fbeaa17086d879fdb9c678`):

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'speakerTurnoverRequiresFreshKeyAtHistoryLimit|receiveHistoryExhaustionSurvivesResume|mediaHistoryFailureFreesManagerSlotForFreshKey|liveDecoderTurnoverRetainsCipherHistory|receiveHistoryCapEqualityAndFreshKey|endpointConfigurationAndClosePolicy|bufferedResumeKeepsMatchedIdentity|failedSessionFreesGuildBeforeStop|replayOrderingAndStreamCapacity|independentReceiveStreamsAndReorder|authenticatedRoundTripAndLoss'
```

It exited **0, 11 tests/four suites, zero issues**; the parameterized cases
included both transport AEAD modes and all four retained Resume variants.
`/private/tmp/local2-p5-t22-focused-sealed-source.log` is SHA-256
`aca94cdd41222951baf1148e6e76633ce1207f3abdecc55541672d884c4b60ca`.
The controls cover invalid live/history bounds and cap equality, registration
and bad tags not charging history, replay by returned A, B playout and
departure, C exhaustion, retained history through true Resume, and fresh-key
manager recovery. `VoiceTransportCipherTests` completed within the partial
combined selector before its later helper stall. The exact green plan selector
compiled an intermediate T22 tree but parked after
`VoiceMediaPipelineTests.admissionCancellationAndClose` without a failed
assertion; it was stopped (exit **130**), log
`/private/tmp/local2-p5-t22-green-selector.log`, SHA-256
`db2dd406c4c0a6a27ed2d26045ce7cabacb9af15f64595728a18deafe470898e`.
It is **incomplete**, not a passing combined suite. The final Phase 5 gate must
reconcile full native and default leaf coverage at the sealed candidate.

**Documentation and hygiene.** The product commit updates `Docs/Voice.md`,
`Docs/VoiceVerification.md`, the MediaAndPlayout DocC guide, curated
`VoiceSessionConfiguration` overload/property reference, roadmap and draft
changelog. At the full product SHA,
`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
--output /private/tmp/local2-p5-t22-sealed.doccarchive` refreshed symbol graphs,
converted and merged **36 public modules** with strict DocC diagnostics. The
rendered new property, initializer and guide text were checked. Log
`/private/tmp/local2-p5-t22-docc-sealed.log` is SHA-256
`b311edc817d9e3a9b6b9d09eab0c2d4764fe90a34d50011c0bcab692eaa28ab6`.
`python3 Tools/ci/documentation_examples.py` passed **32 listings**.
`python3 Scripts/sync_copyright.py --apply` and its check passed **202 inline,
4,468 central/independent** notices. `git diff --check`, staged whitespace,
complete staged inventory/diff, `git show --check`, unchanged manifest/pins and
clean product worktree passed. Offline
`python3 Scripts/youtrack_knowledge_base.py verify --root . --revision
ca0ee64a02f425e074a0218f2deedb45afee7bf1` passed **30 sources/40 pages**,
zero working-copy sources and zero link warnings; log
`/private/tmp/local2-p5-t22-kb.log` is SHA-256
`cc7668327787e70006230262126fbe685286c8d71dd1b081a049c04d8b9c9d00`.

This is **local offline** AC-R19 and manager-to-media test evidence, not a
completed default/native Phase 5 regression gate. Device, real audio,
independent interoperability, hosted CI, live-provider, consumer and release
qualification remain unverified. The compatible 4.5 GiB `.build` remains
owned for the final Phase 5 gate within the measured shared disk budget
(268 GiB free after cleanup). Both task-owned 254 MiB DocC archives and the
task-local sandbox cache were released after rendered evidence was checked;
compact logs remain. Standard `main`, earlier receipts and unrelated work were
untouched. No tracker, provider, push, branch integration, publication,
deployment, consumer, release or Phase 6 work occurred.

## Phase 5 exit gate — complete local qualification

The accepted Phase 4 entry was `dbaf225b69c097a782389501034c8ab083990e55`
against approved base `ba8fbca7a5ce75215bca20a478b6f4aba99275de`;
its post-commit independent acceptance is in the Git-common Phase 4 receipt.
T18–T22 source, tests and same-phase documentation were committed in plan order.
The T22 product is `ca0ee64a02f425e074a0218f2deedb45afee7bf1`.
The final local regression tested clean `impl/LOCAL2` at
`981e2abc690d6916e04eef76597b071a942abae6`, tree
`60286e6ee2edfacc9c8d27f3c72d8bca6262c60d`. The intervening
`ca0ee64..981e2ab` diff contains only T22 task records and two Swift test
fixture repairs; no executable product, manifest, pin or DocC input changed.

**Fixture qualification repairs.** A complete native module group at T22
records tip `244156e` reproduced a DAVE proposal test that sampled opcode 28
after a socket read rather than after T20's FIFO worker completed. Test-only
`62b927a61c190a2e3cfc7adf42fd78197a217596` added an output-effect gate;
the named test and its complete 483-leaf native group then passed. A later
native Voice cohort at `62b927a` reproduced premature membership/logging
assertions and a manual-clock PCM membership timeout after read-entry gates.
Test-only `981e2abc690d6916e04eef76597b071a942abae6` waits for actual
backend authorization, final logging and registered playback sleeps. Both
previously failing four-leaf cohorts passed with structured reconciliation.
The unsuccessful cohort logs and all repair runs are retained as diagnostic
history, separate from the final clean-source passes. Early scratch-runner
plans were likewise retained after a SwiftPM stderr warning corrupted a
combined discovery stream and an exact-leaf filter initially omitted the raw
event ID's source-location suffix; planning was corrected and a one-leaf event
stream proved the final filter before the complete runs.

**Execution contract and complete regressions.** Local macOS 27.2.1 arm64,
Xcode 27.2 (`27B52`), Apple Swift 6.4.2 and macOS SDK 27.2 were observed.
The exact clean-source build commands, run serially with two compiler jobs and
the existing compatible scratch roots, were:

```bash
swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests --scratch-path /private/tmp/local2-t10-native-green-build
swift build --force-resolved-versions --jobs 2 --build-tests --scratch-path /private/tmp/local2-t12-default-build
```

Both exited `0`. Their final logs are
`/private/tmp/local2-p5-gate-final-native-build.log` SHA-256
`613914a78c8a9b1a1b9c8e03ef8bcf66a6e3c6e7b637817e9ab2e3a76113c4e4`
and `/private/tmp/local2-p5-gate-final-default-build.log` SHA-256
`38805f381b7189c748f0fb37bd8716505abe8ea17cd18018a1a9566f7a33e760`.
Their source/binary graph receipts are SHA-256
`62ad1393fff6dbaf5dccb5997f98aa0df9fbb3a6d57cf07dcd8e5b69aba5587f`
and `d06b9e8bf387cc903d93f952a87201e5ae04b8293b433ecb403b2d9205aa14fd`.
The native root bundle and all 34 default module binaries were hashed before
and after testing; the manifests and resolved pins were unchanged.

The complete suites used a local, temporary partition runner rather than
counting any earlier interrupted monolithic helper as green. Its exact script
SHA-256 is `88dee76a5d3bc9a9f6956d9f8bbc76c6224dcbd9017fe83d2044900026646015`.
For each variant the runner invoked `plan`, then `run`, with these arguments:

```bash
python3 /private/tmp/local2_phase5_partition_runner.py plan --repository /Users/carsonrau/.codex/worktrees/impl/LOCAL2/DiscordKit --variant native --graph-root /private/tmp/local2-t10-native-green-build --graph-receipt /private/tmp/local2-p5-gate-final-native-graph.json --output /private/tmp/local2-p5-gate-final-native-partition4 --voice-cohort-size 4
python3 /private/tmp/local2_phase5_partition_runner.py run --repository /Users/carsonrau/.codex/worktrees/impl/LOCAL2/DiscordKit --variant native --graph-root /private/tmp/local2-t10-native-green-build --graph-receipt /private/tmp/local2-p5-gate-final-native-graph.json --output /private/tmp/local2-p5-gate-final-native-partition4 --voice-cohort-size 4
python3 /private/tmp/local2_phase5_partition_runner.py plan --repository /Users/carsonrau/.codex/worktrees/impl/LOCAL2/DiscordKit --variant default --graph-root /private/tmp/local2-t12-default-build --graph-receipt /private/tmp/local2-p5-gate-final-default-graph.json --output /private/tmp/local2-p5-gate-final-default-partition4 --voice-cohort-size 4
python3 /private/tmp/local2_phase5_partition_runner.py run --repository /Users/carsonrau/.codex/worktrees/impl/LOCAL2/DiscordKit --variant default --graph-root /private/tmp/local2-t12-default-build --graph-receipt /private/tmp/local2-p5-gate-final-default-graph.json --output /private/tmp/local2-p5-gate-final-default-partition4 --voice-cohort-size 4
```

`HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY` and their lowercase forms pointed to
`http://127.0.0.1:9`; `NO_PROXY`/`no_proxy` allowed local loopback only.
`swift test list --skip-build` discovered the same **3,090 exact leaves in 34
modules** for both variants. Each plan assigned four disjoint whole-module
groups and 41 four-or-fewer-leaf `DiscordVoiceTests` cohorts. Every child argv,
exit, bounded log, Swift Testing 6.4 JSON event stream and exact-leaf result
was retained. `test_results.reconcile` and `validate_result` rejected missing,
duplicate, failed or skipped active leaves. Both native and default runs exited
`0` and independently reconciled **3,088 passed leaves, 10,318 parameterized
cases and two predeclared opt-in MLS oracle exclusions** across 45 partitions,
with no missing or duplicate leaf. Native used 45 complete run boundaries;
default SwiftPM emitted 1,530 per-module/per-cohort run boundaries, all
reconciled. The exclusions require separately supplied MLS++ and libdave
oracles and are not interoperability qualification. Native/default final
aggregate SHA-256 values are
`9e426f883730d9bd26eebd448ee3457cf6b668ca815bff9a7e36e936347825a9`
and `8bf35dfd8366119672c82e0134d65be1975aa54557b5101a8caf7e017cce75ce`.
Their frozen plan SHA-256 values are
`cab82896b899e5edfe6ea1735c407691a6112ee1b50a887b7db6c103d50ed575`
and `adabd005536f2d2d5d8050fb2917605310bed6fbf99fbbf2571b14208a60b312`.

The final selector mapping is retained in the Git-common private receipt as
`local2-p5-gate-final-coverage.json`, SHA-256
`f3784aa5afa41aec76a95c0c4f967fa200cef9b6427ba9409d29bc5a6dc51f4b`.
These are overlapping subsets of the two complete suites; counts below are
coverage, not additional tests:

| Required acceptance or preservation | Passing leaves | Cases per variant |
| --- | ---: | ---: |
| T18 / AC-R15 | 28 | 39 |
| T19 / AC-R16 | 116 | 199 |
| T19b / AC-Q04 | 77 | 123 |
| T20 / AC-R17 | 91 | 201 |
| T21 / AC-R18 | 103 | 157 |
| T22 / AC-R19 | 102 | 161 |
| Manager-to-media failure / next guild | 1 | 1 |
| T03 preservation | 94 | 175 |
| T07 preservation | 35 | 50 |
| T08 preservation | 80 | 198 |
| T10 preservation | 48 | 123 |
| T10b preservation | 27 | 47 |
| T11 preservation | 87 | 125 |
| T12 preservation | 39 | 64 |
| T13 preservation | 50 | 82 |
| T14 preservation | 51 | 63 |

An independent read-only receipt check rehashed the native bundle, all 34
default module binaries and all 135 retained log/event/result artifacts per
variant, revalidated every 45-partition result and reproduced representative
event reconciliation. It found the same source SHA/tree, unchanged 28 pinned
resolution files, exact inventory union and selector coverage with no
discrepancy. This is evidence integrity, not independent code acceptance.

**Documentation, hygiene and limits.** T22's exact product SHA
`ca0ee64a02f425e074a0218f2deedb45afee7bf1` had fresh symbol graphs and
strict DocC conversion/merge of **36 public modules**, with rendered new
receive-history property, initializer and MediaAndPlayout guide checked.
The only descendants to tested `981e2ab` changed task records and two test
fixtures, so that product DocC evidence still covers the authored API/guide.
`python3 Tools/ci/preflight.py source` passed 12 components/34 declared root
targets and 32 documentation example listings at tested `981e2ab`.
`python3 Scripts/sync_copyright.py --root .` passed 202 inline and 4,468
central/independent notices. Offline Knowledge Base verification at full
`981e2abc690d6916e04eef76597b071a942abae6` passed 30 sources/40 pages
with zero link warnings. The CI Python helper suite passed **749 tests/eight
skips** with host process visibility and closed-loopback proxies; Node passed
**38 tests**. Those helpers ran at T22 records tip `244156e`, before the two
Swift test-only repairs; no Python, Node, product source or guide changed in
the intervening diff. An initial sandboxed Python run had two process-cleanup
`groupState: unknown` failures because process inspection was denied; the
authorized visible rerun passed and is the qualifying result. Printed release
and provider-looking lines in those Python logs are mocked fixtures.

`git diff --check` on the complete accepted-entry-to-tested diff passed;
the 34 changed paths are limited to the planned Voice/DAVE source, tests,
Docs/DocC and LOCAL-2 records. `Package.swift`, `Package.resolved` and
`.air/project.json` did not change. The standard `main` checkout remained
clean at approved `ba8fbca7`. Internal read-only complete-diff skims found
no confirmed cross-task blocker; they are not the requested fresh independent
`discordkit-review`. This gate establishes local macOS offline behavior only:
device, real audio, independent interoperability, hosted CI, live provider,
sustained, consumer and release qualification remain open. Phase 6 was not
started, and no tracker, provider, push, integration, publication or deployment
operation occurred.

The verified Git-common private archive at
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase5-receipts/`
contains **775** task/gate log, event, result and helper artifacts (130,490,267
raw bytes; 14,179,949 compressed bytes). Every member was decompressed and
SHA-256 checked against its manifest, then the copied archive and manifest
were hashed again from Git-common storage. Archive SHA-256 is
`5d536d6f329821f2ad1a740e928d3718dfce55cbf69b631c8cd81ba0d7b7f80d`;
manifest SHA-256 is
`a929056d2004ffa0b3b40ecdb05c0b170755bce0d38569c6ff9bfc4a29777451`.
The 4.5 GiB compatible worktree `.build`, 1.8 GiB native scratch and 2.6 GiB
default scratch remain under the implementation coordinator for independent
review and possible rework; 267 GiB host space remained free. Their cleanup
trigger is accepted independent review or the next authorized stage after
ownership is rechecked. The exact sealed documentation/status descendant SHA
and full-SHA offline Knowledge Base check belong in the post-commit Git-common
Phase 5 handoff. Next: request fresh independent read-only `discordkit-review`
against `ba8fbca7`; do not self-accept or begin Phase 6.

## Phase 5 independent review acceptance

The delegated independent read-only review **accepted**
`e55f09a53c41c54d6d1b7ba33c33a0c3fd01b49a`, tree
`74dc3d298c3b7a4ff61011d730b204703a2dd804`, against approved
`ba8fbca7a5ce75215bca20a478b6f4aba99275de` on 15 December 2026.
Its [versioned review attempt](../../../Reviews/LOCAL-2.md#phase-5-accepted-independent-review)
records scope and finding dispositions. Git-common receipt
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase5-review-accepted.md`
has SHA-256 `516f8712ecd494883cfee3420f61a9ccd473ec370af65a08462f42febd156827`.
The reviewer found no confirmed AC-R15–R19/AC-Q04 blocker or plan deviation.
The prior Phase 4 acceptance and rejected attempts remain separate.

The review checked the 34-path accepted-entry-to-candidate diff, relevant
Voice/DAVE source and named fixtures, all 775 private archive hashes, both
45-partition aggregate results, 16 acceptance/preservation selector mappings,
the five-file tested-to-sealed documentation diff and full-SHA offline
Knowledge Base read-back. The archive SHA-256 is
`5d536d6f329821f2ad1a740e928d3718dfce55cbf69b631c8cd81ba0d7b7f80d`;
its manifest SHA-256 is
`a929056d2004ffa0b3b40ecdb05c0b170755bce0d38569c6ff9bfc4a29777451`.
`sealed-kb.log` SHA-256 is
`08a2c62c5bbdbe6e089640080bc085c0d927a416ad747d1365933c5cf9b900d8`
and reports 30 sources/40 pages with zero link warnings at the full
`e55f09a` SHA. The original complete local test evidence remains bound to
tested `981e2abc690d6916e04eef76597b071a942abae6`. The reviewer did
not rerun compilation or tests. Device, real-audio, interoperability, hosted,
live-provider, sustained, consumer and release qualification remain open.

The current versioned review-record commit changes HEAD. Record its exact
SHA/tree in a separate Git-common handoff and obtain a fresh independent
read-only documentation follow-up of that descendant before declaring the
Phase 6 entry gate ready. Preserve the implementation ref/worktree and
named caches for the next authorized phase, subject to ownership recheck.

## Phase 6 T23–T25 — complete local qualification

**Entry and scope.** The clean implementation predecessor was the accepted
Phase 5 documentation follow-up
`b6d3d9d1290f7ac9ee21ab30bca841859c57375e` (tree
`caf7e1626ac179ef7757715a586b00d8de27f614`) against approved
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. Its independent
Git-common `20261214T004410Z-phase5-review-doc-followup.md` receipt
accepted that exact entry. The user authorized only T23–T25 and local
implementation, testing, documentation, validation and coherent commits.
The standard `main` checkout remained clean at the approved base. No
tracker, provider, push, merge, integration, publication, deployment,
consumer, release or Phase 7 action was performed. These optional clients
have no established causal link to the reported bot incident.

| Plan slice | Characterization and implementation | Local regression outcome |
| --- | --- | --- |
| T23 / AC-R20 | The validated 137-byte READY fit at 137 event bytes, while a 136-byte retained budget originally reported startup success before closing. `0ea0c58d2bf360b8f69fb1bd04ce4c210f07aedf` now validates and charges READY before resuming startup. Later audit found a string-nonce READY could be ignored as a late reply; `98a43899bc0c66f7b0764c376ec667880a87a090` rejects it before correlation. | The first red `readyFitsRetainedBudget` failed at 136 bytes; the initial focused selector passed 24 tests/three suites. After the audit repair, the three named Activity suites passed 29 tests, including forged startup/duplicate nonces and cancellation after accepted READY. The 80-test final combined selector includes them. |
| T24 / AC-R21 | At one upstream SUBSCRIBE held without ACK, 1/8/64/512 abort cycles left 5/19/131/1,027 unresolved fixture promises above baseline. `8d53de471ac3e99a4ab5b28b89f20e0e0198313e` replaced per-abort release work with at most one group completion. A separate audit showed explicit unsubscribe after abort could resolve before upstream removal; `970da76498365042bb0fbda4aad2535cfee743ae` joins the pending group release. | The initial focused browser red failed 1/29; the audit red failed 1/32 at `releaseObligations == 0`. The repaired focused suite passed 32/32 and the complete scripted Node suite passed 42/42, including ACK, timeout, host ERROR, close, late frame, repeated promise identity and one wire UNSUBSCRIBE. Counts are fixture-relative, not heap measurements. Real Discord browser-host embedding was not exercised. |
| T25 / AC-Q05 | A close-only peer showed that caller timeout removes pending bytes while a physical RPC or Activity write remains held and a second call queues without replay. A 4,096-byte RPC payload needed 4,104 raw Unix write bytes; the default 1,048,576-byte payload needed 1,048,584, eight above the default raw cap. Both conditional plan branches were therefore triggered. `838029801aa7b8b40b74a876b8ca9ef6a967e872` adds a default 30-second `maximumWriteDuration` overload (validated positive through one day), a generation/write-token watchdog that closes before external joins, and checked `RPCFrame.requiredWriteBytes`. Existing initializer shapes and explicit smaller raw IPC caps remain. | Pre-fix close-only and framing probes passed as characterization (9 tests/two suites and 10 tests/one suite). At the T25 commit the six named selector groups passed 61 tests/seven selected suites, including blocked handshake/pre-READY PONG, steady-state control write, caller deadline/cancellation, cooperative late progress, close, reconnect, frame boundaries and real local Unix sockets. |

The audit repairs and test-only
`ffda7e35cddf50b3d8cef7519a1cde13fc9bf9fe` are direct descendants
of T25. The latter fixes a scripted-peer observation race by recording
held bytes before waking the observer; it changes no product source. A
pre-fix combined selector at clean `98a43899` failed one pre-expiry test
assertion because that observation preceded the peer's held-byte update;
timeout and cleanup assertions still passed. The corrected combined selector
passed **80 tests/nine selected suites** at clean `ffda7e35` (tree
`4280f7530bd4f07b8f60604d6acab57d39b3b95b`). The command was:

```bash
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --no-parallel --filter 'ActivityClientTests|ActivityClientReviewTests|ActivityClientExtraTests|RPCClientTests|RPCQueuedCorrelationTests|RPCFramingTests|UnixRPCIntegrationTests|UnixIPCAdapterTests'
```

**Complete local exit gate at clean `ffda7e35`.** Apple Swift 6.4.2/Xcode
27.2 on macOS arm64 and Node 24.24.0 were the local tools. Native and
default `swift build --force-resolved-versions --jobs 2 --build-tests`
variants used separate compatible scratch roots; the native variant also
used `--build-system native --disable-experimental-prebuilts`. Both graph
builds passed, with fresh exact source/tree, dependency-pin and test-binary
receipts SHA-256 `0704fa164dceb08bbad9a8ec013589825be66289e63bc4391646f4b78fdb5dd2`
and `978cb4615fd4c81e64ddbd0cf3445eabf89ec758ec53975aaef5a873d83885c1`.
The complete Swift suites used the local sealed-binary partition runner
with 45 disjoint partitions per variant. This is **not** a claim that one
unfiltered `swift test --force-resolved-versions` process passed. Each
variant discovered 3,108 leaves in 34 test modules, passed 3,106 leaves
and 10,339 parameterized cases, with only the two predeclared opt-in
MLS++/libdave interoperability oracles excluded. Structured Swift Testing
events and aggregate receipts found no missing or duplicate passed leaves.

| Check at `ffda7e35` | Outcome and exact receipt |
| --- | --- |
| Native complete Swift inventory | **Passed** after append-only attempt 02: 45 passing partitions, 3,106 leaves/10,339 cases; aggregate SHA-256 `dabdb5062260c9ae08a4c6f2e91322e5b09768dfc920d2f37d5efb134cfb221a`. The first failed row is retained separately below. |
| Default complete Swift inventory | **Passed on attempt 01:** 45 passing partitions, the same leaf/case inventory and two exclusions; aggregate SHA-256 `1e68c34d0194d4a8ece147ade3a55974c6ca29cea4f586929c3aa480dfee0bfb`. |
| Complete browser suite | `node --test Browser/DiscordActivityBridge/*.test.mjs` passed **42/42** scripted Node/fake-DOM tests; log SHA-256 `3816060cf92d38b403263429b3e99e1ec91017c7ed87ecf9b694ce9ba813dd6b`. |
| Configured local build and helpers | `swift build --force-resolved-versions` passed (log SHA-256 `45456c6920344df5faa2369cabefc82c2ce9288ed07bf9e15f2f2108020f87bf`). `python3 -m unittest discover -s Tools/ci` passed **749** with **eight skips** (log `dd3454d04dea70890e860178297144b81678509ed40b695defa1e4493414984f`). Provider/release-looking Python stdout came from mock fixtures; no external write occurred. |
| Documentation and source checks | `python3 Tools/ci/documentation_examples.py` verified **32** listings. Fresh `build_documentation_site.py --archive-only --jobs 2` passed strict DocC and merged **36** public modules (log SHA-256 `842a0064d3c7c226f5f824a35f9992cb44c36a39920d494fdf4816961a6c6d5e`); rendered navigation covered both `maximumWriteDuration` initializers, `RPCFrame.requiredWriteBytes`, HostAuthentication, BrowserBridge and DesktopSessions (navigation receipt SHA-256 `c733bc21c6cd2fc5dfe29761ed56a85150a0d9e0834c0c6efe206b5ad1462a14`). Source preflight passed 12 components/34 root targets; copyright passed 202 inline/4,468 central or independent notices. Offline Knowledge Base verification passed 30 sources/40 pages with zero link warnings at the full tested SHA (log SHA-256 `1f64f16b315e29bc8181bbd8fd799761f0043c8cd76e774241c2281c77e83e32`). |
| Git and pin hygiene | `git diff --check b6d3d9d..ffda7e35` passed; `Package.swift`, `Package.resolved` and `.air/project.json` did not change in Phase 6. `main` and `impl/LOCAL2` remained clean at their recorded tips. |

The documentation and hygiene commands in that table were:

```bash
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2 --output /private/tmp/local2-p6-gate-docs-ffda7e35.doccarchive
python3 Tools/ci/preflight.py source
python3 Scripts/sync_copyright.py --root .
python3 Scripts/youtrack_knowledge_base.py verify --root .
git diff --check b6d3d9d1290f7ac9ee21ab30bca841859c57375e..ffda7e35cddf50b3d8cef7519a1cde13fc9bf9fe
```

**Native first-attempt limit.** Native `voice-29` attempt 01 stopped with a
Swift Testing 60-second time limit in
`pcmPlaybackSurvivesMediaReauthorization(socketLoss: true)`; its first
aggregate was failed after 32 passed partitions. Voice product source and
`VoiceSessionTests.swift` are byte unchanged from the independently
accepted Phase 5 tested `981e2abc690d6916e04eef76597b071a942abae6`,
where this exact two-case test passed. A separate focused rerun from the
same sealed Phase 6 native binary passed both cases in 0.242 seconds. A
read-only diagnosis found that the fixture's `second.waitForRead(3)` can
precede the separate Resume authorization worker, allowing its sole next
PCM frame to be consumed before reauthorization; the precise stalled
await cannot be proven from the log alone. No Voice file was changed under
the T23–T25-only authorization. The runner's `resume` reverified the same
SHA/tree, pins, binaries and 32 prior passing receipts, preserved the
failed log/events, then passed `voice-29` on attempt 02 and the remaining
cohorts. Report this native result as a complete **reconciled** inventory
with one first-attempt timeout, not an uninterrupted green run. The
first failed aggregate SHA-256 is
`cf1935de97d610dbd98df07e7c08dbb5ea349cbd9d0aa80b7657898c7fe88b81`;
the failed `voice-29` log/events SHA-256 values are
`aec6527696766ff64160ad306def6e14b6b8c0abb6a2a1ef5442cbcad558f5eb`
and `1cb388483df317472f02cbbfff88377c4127b387539dd4de1aa053023cdf9259`.

**Ownership, preservation and next gate.** The Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase6-receipts/`
contains a compressed archive with 444 evidence files plus its manifest
(71,369,191 evidence bytes; 8,329,901 archive bytes). Every evidence file was hashed and
verified after decompression, and the copied archive/manifest were hashed
against their source files. Archive SHA-256 is
`f367cc7d4f77228ed15c8b5df624db071792ce01893a693f7ce5826d4f3ac04c`;
manifest SHA-256 is
`62d117f50c0ebe517b3e373614a00f294f901bd13222653c74db450a7aa12358`.
The task-owned DocC archive was removed after rendered-navigation verification.
The LOCAL-2 coordinator retains compatible `.build`, native/default scratch,
Phase 5 receipts and this Phase 6 archive for independent review or rework;
cleanup follows accepted review or the next authorized stage after checking
owner and evidence. Host free space was 266 GiB after cleanup. Device, real
audio, real Discord browser host, Linux/Windows, external interoperability,
hosted CI, live provider, sustained, consumer and release qualification
remain open. The tested product/test SHA is `ffda7e35`; the exact sealed
records descendant and its full-SHA offline link check are in the post-commit
Git-common handoff. Request a fresh independent **read-only** Phase 6 review
of that sealed SHA/base; do not self-accept or begin Phase 7.

## Phase 7 T26 — shipped source API decision

The Phase 6 independent review receipt in Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase6-review-accepted.md`
accepted sealed `930e30a29bfe7042c9adcc85d307740eb41236a3` against
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. T26 alone follows on
`impl/LOCAL2`; the product, fixture, CI and documentation commit is
`b2b44ae9c948d4cc7aa37184fd22ed496a393a84`, tree
`87e455dd6feb6082c19494c70cc7b323cc881e2a`. The standard `main`
checkout and pinned `rev/LOCAL2` predecessor were not advanced.

**Red.** Before the repair, `test_shipped_baseline_is_required` failed with
`AssertionError: '0.20.0' != '2.0.0'`: the macOS public API lane used only
pre-1.0 evidence. A fresh local `v1.1.69` tag export was built on Apple
Swift 6.4.2/Xcode 27.2, macOS arm64, target `arm64-apple-macosx14.0`;
`git rev-parse 'v1.1.69^{commit}'` gave
`8bfc38b5d6956340442cb7e92e66678f25176846` and tree
`786e9d2b1fb71d54174ec6f724e07010bfe1c0fa`. Its lock SHA-256 was
`dd6c86faf979e3b991553d84ae0b378105629a3a010d71f842ed84dda9bf263c`.
The first cold graph command built the library but could not load
`DiscordKitPackageTests`; `swift build --build-tests` in that same export
then allowed 37 graph shards to emit. The tag snapshot contained 33 runtime
modules and 14,859 public symbols. Against the pre-T26 candidate graph
labeled 1.2.0, `api_baseline.py check` exited 1 with
`APICompatibilityError` and retained a failed comparison JSON with
`requiredIncrement: major`, 150 additions, four changed fingerprints,
181 added relationships and zero removals. This red comparison was not
relabeled as passing evidence.

**Reviewed source changes.** The clean T26 2.0.0 graph has the same 33
runtime modules, 15,009 public symbols and 20,522 relationships, compared
with 20,341 on the tag. The passed comparison has 150 added symbols,
five changed fingerprints, 181 added relationships, no removed symbols,
modules or relationships, and `requiredIncrement: major`. Every added
symbol was listed by module, path and kind. The 44 new enum cases comprise
38 in BotDSL, one Client, one HTTP, one Models (`MessageEmbedType.audio`),
two RPC and one Voice. The 181 edges comprise 133 `memberOf`, 43
`conformsTo`, three `requirementOf` and two `defaultImplementationOf`.
The three new requirements are the expiry-aware `RateLimitStore.reserve`
and submission-gated `HTTPTransport.execute`, both with default witnesses,
and `VoiceAuthorizationFailure.isPending`. Other additions are the
documented deadline/overload and progress surfaces, transport gates, media,
OAuth and RPC types and methods from earlier phases.

The five changed fingerprints were inspected against both raw symbol graphs.
`ActivityClient.init(applicationID:host:transport:clock:limits:)`,
`GatewayInteractionAdapter.init(...serializesPerShard:failurePolicy:...)`,
`InProcessRateLimitStore.init(policy:)` and
`RPCClient.init(applicationID:clock:connector:...maximumPayloadBytes:)`
retain their external labels but now have the `convenience` declaration
modifier as they delegate to new overloads. `RESTClient.init(...userAgent:...)`
changes the default identification from 0.19.0 to 2.0.0; explicit overrides
remain accepted. The conservative checker treats all five as changed,
regardless of which direct calls still compile. The
[release line](../../../Release/release-line.json) seals the canonical
comparison SHA-256 `41653a0ef94ebfbf11242fd3785bd946497c90e902ed3145a90164b75f75445f`
and an explicit major migration decision. Later public graph changes
require review and a new line.

**External consumer migration.** Nine current fixture source hashes match
between the tag and candidate compiler receipts. The shipped tag compiles
the exhaustive embed switch, previous Gateway adapter call, policy/store/
coordinator initializers, injected `RateLimitStore` and `HTTPTransport`
conformers, both bare stored method references and typed references. The
candidate still compiles those initializers and conformers; only the old
exhaustive switch fails for missing `.audio`, and bare `store.reserve`
and `rates.acquire` fail with their specific overload ambiguities.
Explicitly typed forms compile; the migrated switch returns
`true false` for audio/article. Missing-module, unrelated-error and
extra-enum-diagnostic controls are rejected. The source snapshots and
shipped compiler receipt are committed as
`Docs/Release/{api-baseline-1.1.69,consumer-1.1.69,release-line}.json`.
Their canonical snapshot, path-neutral graph and consumer digests match
the release line; a second export-root test changes location and
documentation URIs without changing the graph anchor. The raw archive is
hashed separately for byte integrity.

**CI contract.** A macOS `MacBuildPrevious` sibling starts after platform
qualification, builds the verified tag from an isolated `DiscordKit` export
with two Swift workers, and publishes `previous-release/{producer.json,
previous.json,shipped.json,graphs.tar.gz}`. Its work has one 145-minute
elapsed budget inside a 150-minute job and uses the repository's process-group
supervisor for child compilation, graph and fixture steps. Every native test
lane waits for this producer in the all-builds-before-tests barrier. macOS
TestCore receives its exact selected dependency build ID, checks it with
candidate SHA/tree, chain ID, tag/tree, compiler/SDK/target and all artifact
digests, then publishes the seven-file `api-compatibility/` decision bundle.
The decision contains the verified prior producer receipt digest, current
policy/lock digests, both graph snapshot digests, fixture digest, required
increment and reviewed migration. A local scripted producer from the
pre-T26 parent was interrupted after its line became obsolete; its child
compiler was joined and its partial export removed. The corrected local
producer completed, with its separate receipt bound to that parent. A
second supervised producer entered at clean `b2b44ae9`, compiled the tag's
test modules, emitted 37 shards, checked the nine fixtures, and passed the
exact candidate SHA/tree, source lock, reviewed graph and toolchain checks.
Its raw graph archive SHA-256 is
`08d7c4b31bf2529d9722c2b5eeabb7916475ce47594991aa0f8c459ba7d29fab`;
the `producer.json` file SHA-256 is
`a3335c4e1b754a69c0362fd9262a0cc68a4cddd5c25ee01dd20d549772eb4e0c`.
The seven-file local decision bundle rederived as `passed` with
`candidateCommit=b2b44ae9`, `requiredIncrement=major` and canonical
producer digest
`503736a9612843fb71fbed5a147ff89a457ff336865dad5c82e96b3fb7bb7427`.
Its decision file SHA-256 is
`daa2fae20466a2d8942e2bfdcde011c182905141720d5e9b97077bd59c8f92c7`.
Only this task-record prose changed in the implementation checkout after
the producer's clean entry; product, fixture, policy and line inputs stayed
unchanged. The local artifact is not a hosted TeamCity receipt.

Java 21.0.11 and Maven 3.9.16 generated the TeamCity 2026.2 Kotlin DSL
successfully at the product commit. The retained generation log has SHA-256
`789598430a38d00e4a825d85623c11d0233cde7ca5685013470e49d7f2caa40c`;
the version log has SHA-256
`3f2bc1a98d15546ff0fdcb248457ad5bd6e51fbb50ba6cecc77a44503c69deb4`.
Generated `MacBuildPrevious`, `MacTestRoot01` and `Certification` XML
have SHA-256 values `83da484bc79310f1cd77ebab6933a033040dc92039fba051ad58a151e116f7a6`,
`36579730fed6c51ec4be7ffc542787f06ed606c9ef3a12890a5fb9d4a33884c8`
and `3febe81cc050e8998ef2092012b695360e6049a9971114700c0016e0cb40c57b`.
Generated TestCore XML contains
`env.DISCORDKIT_PREVIOUS_BUILD_ID=%dep.RootProjectId_MacBuildPrevious.discordkit.build.id%`,
the same-chain prior artifact rule and the decision publication rule.
Certification includes the new producer prerequisite; T26b must still
transport and validate the decision before promotion.

**Sealed-source local checks.** At `b2b44ae9`, `test_api_baseline.py`
passed 15, `test_release_compatibility.py` passed five and
`test_teamcity_native.py` passed five. The focused native
`RESTClientTests` suite passed 18/18, including default identification and
the explicit override. The fresh candidate graph emitted 37 shards; the
sealed candidate snapshot and passed comparison SHA-256 values are
`fc0b62aa195c1827574d58bc29ca372c106817ae51d2bd50faf403e97d5f3d5a`
and `c09ebcc0d9d0d941b2933d6f9ebc9546c57fef6bba80be87344bd0df5e22ae00`.
The candidate fixture receipt SHA-256 is
`9d642c0282b6685e2eed19dff70f73ba198fb936c7006ea2bf307fe845210bde`.
The focused Swift log SHA-256 is
`45bcca9f047b33cdcf01d779bb15a20b6f24565f65686f484b61a3ba59969a55`.
Source preflight passed 12 components and 34 root targets and checked 32
DocC example listings at the product commit; its log SHA-256 is
`f44db0da12447be50d63a03dac5cf010ccb171967729ef85f6df016dea6b82f0`.
`Scripts/sync_copyright.py --apply` and the subsequent check passed
209 inline and 4,471 central/independent notices. `git show --check`,
staged `git diff --check` and parent-to-product `git diff --check` passed.
The exact local proof and producer artifacts, supervised command receipts,
red comparison and validation logs were copied to Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase7-t26-receipts/`.
All 36 regular files (30,007,531 bytes) rehashed after copying. The
`manifest.json` SHA-256 is
`404492f662654b2bad8ff1a54923728e73f430e15cdee692069ee40f10ec1917`.
The product source and release policy did not change during this copy.
The temporary tag export, obsolete prior-parent proof and task-owned
scratch were released after the producer stopped and the copied manifest
rehash passed. The compatible implementation `.build` and Git-common
receipt archive remain with the LOCAL-2 coordinator for T26b.

The attempted offline `Scripts/youtrack_knowledge_base.py verify --root .`
was **rejected by automatic approval review**: it invoked a Knowledge Base
script while this task prohibits Knowledge Base operations. It was not run
or retried. The remaining gaps are the authoritative current shipped release
checkpoint; hosted Swift 6.4.1 baseline and TestCore execution (the local
line binds Swift 6.4.2/Xcode 27.2); Linux/Windows, device and binary API
qualification; T26b promotion gates; and all Phase 8, sustained, consumer,
live and release gates. No tracker or provider write, push, merge, real
preparation/publication, deployment or MiniCarson change was made.

## Phase 7 T26b — release compatibility promotion

T26b follows the clean T26 record tip
`97056496f2ee908d054917cfd81ab52c4675198a` on the same
`impl/LOCAL2` run. Its coherent source, fake-provider tests and
documentation commit is `7699828f871ed8528500148b785638f36acfece3`,
tree `dfbcd26601967caa47a0cd08cfc92410783777d9`. The independent
focused read-only review accepted that exact clean commit for AC-R22 part
2b with no confirmed blocker. Its separate Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase7-t26b-focused-review.md`
receipt has SHA-256
`b9b79a069c42c8d7ba81bf44199808b794d463700ad4e0d594d3fa29f235881e`.
The review verdict and implementation checks are distinct evidence.

**Red.** Before behavior changes, the fake
`test_wrong_base_rejected_before_packaging` and
`test_wrong_commit_rejected_before_tag` each failed because no
`ValueError` was raised; the old paths reached the mocked package or
publisher call. The release selector ran 58 tests with only these two
expected failures; the existing three TeamCity gate tests remained green.
No real GitHub, TeamCity preparation or publication entrypoint ran.

**Green certification.** macOS TestCore continues to produce the
seven-file `api-compatibility/` bundle; `MacBuildPrevious` produces
the four-file `previous-release/` bundle. The generated TeamCity
Certification configuration downloads both from their exact same-chain
producers, requires their job receipts and selected build IDs, and
rehashes complete files. `teamcity_gate.certify` rederives the 2.0.0
decision against the candidate commit/tree, MacQualify chain,
policy/lock and fixture source digests, previous shipped graph and tag,
compiler/SDK/target and passing TestCore result. It emits schema-2
`apiCompatibility` and republishes both verified bundles only after
all prior jobs and the DocC archive pass. Missing, stale, failed,
cancelled, duplicate, foreign-chain, wrong-platform and corrupt
receipts or artifacts prevent certification. Schema-1 receipts remain
historical and cannot promote.

**Green promotion.** Preparation and publication both rederive the
selected certification proof from the promoted Git SHA, including its
committed release line, policy, lock and nine external fixture sources,
even when the release-tooling checkout has moved. They compare the
current approved line/policy, local peeled prior tag, normalized
requested stable base and exact candidate revision before versioning
or packaging. Both paths read the latest published stable GitHub
release and peel its tag before a provider write. Drafts and
prereleases are excluded; a newer two-component `v1.2+37`,
three-component version, ambiguous same base, missing/invalid
inventory, moved tag or bounded peel failure rejects the stale
`v1.1.69` line. No live GitHub release read was attempted locally.

In a temporary Git repository with fake provider clients, compatible
2.0.0 evidence on synthetic certification number 37 produced the
three-component tag `v2.0.0+37`, asset stem
`DiscordKit-2.0.0-build.37-source`, archive, checksum and JSON
manifest. The fake publication copied the exact selected Prepare
assets and wrote only to an in-memory GitHub model. Its manifest binds
the Prepare build ID and complete `ciRun` decision; publication
rearchives the promoted Git tree and checks archive bytes, checksum,
manifest, certification and default-branch membership before the
first fake tag write. Wrong stable base, commit, Prepare ID, policy,
old schema, corrupt bundle, changed `ciRun` or a forged archive with
matching sidecar and manifest caused zero fake provider writes. An
explicit additive 1.1.69-to-1.2.0 graph control passed under separately
matching minor-release evidence, so the gate does not categorically
reject minor versions.

**Local CI contract.** At clean product commit `7699828f`,
`python3 -m unittest discover -s Tools/ci -p 'test*release*.py'`
passed 68 tests and the matching `test_teamcity_gate.py` selector
passed four. `python3 Tools/ci/preflight.py source --output
.build/preflight/source` passed, including 32 DocC example listings.
Java 21.0.11/Maven 3.9.16 generated the default and a separate
release-enabled TeamCity 2026.2 DSL with fake context labels.
Generated XML checks found 16 default and 18 release classic
configurations, the all-builds-before-tests predecessor, exact
TestCore/Certification proof edges, version override, selected
Prepare ID, default-branch-only release jobs, named approval with
manual start not approval, a scoped GitHub App token, one publisher,
a certification VCS trigger and no release trigger. The temporary
fake-context POM was removed; no settings import or hosted job ran.
The exact-SHA release, gate, preflight, default DSL, release-enabled
DSL and XML contract receipts have SHA-256 values
`25f2b6795c7181db6a976843b3807e1168a25a44ad90a1a460cc0c57524a6c91`,
`84499de1f4e01e6a8e0dec975c92caa2fec08d0f97b72abef8cbe1253482de3d`,
`f44db0da12447be50d63a03dac5cf010ccb171967729ef85f6df016dea6b82f0`,
`8683e5cf70e4c5c0bbacc65c6dbdf73ba3c9f96b06b61add8ea433db2d1bbf9d`,
`f3f3bfa099448c2f9ef962b119bde28a226ce8ea0133684ef1b6c6bbeb42e728`
and `e9eaf838c0ebf576b352af036a07ceea8f0fddac86b58dcfe2621ab17f2de423`.

A broader precommit Python CI helper run found 768 tests with eight
predeclared skips but two existing macOS process-group supervisor
assertions observed `groupState=unknown` under sandboxed process
enumeration. Both exact probes passed 2/2 with local process
inspection available, and one full rerun passed 768 tests with the
same eight skips. The failed and passing logs remain distinct; the
passing full-suite log SHA-256 is
`0b95d5851eb5c1d5c67be97b57006193fa0b8b7a60265db5344bf7d208adcf18`.
This suite ran on the staged T26b Python source; the clean product
commit reran the required named selectors and CI contract. Copyright
sync passed 210 inline and 4,471 central/independent notices.
`git show --check`, staged `git diff --check` and the exact
T26-to-T26b `git diff --check` passed.

The exact local T26b logs, preflight summary, generated Certification,
TestCore, Prepare and Publish XML, and the failed/passing Python
attempts survive in Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase7-t26b-receipts/`.
All 25 regular files (67,208 bytes) rehashed after copying; its
`manifest.json` SHA-256 is
`bbe83f557114bd658404fb37355dd301a7f09d2cf849a2b5009bd5b223f7429e`.
The local proof still binds Apple Swift 6.4.2/Xcode 27.2 whereas
hosted TeamCity provisions Swift 6.4.1; a same-toolchain reviewed
baseline, an authoritative current shipped-release read-back, hosted
Certification, named approval and real publication remain open.
T27, T27b and Phase 8 are not covered by this T26b receipt. No
tracker, Knowledge Base, provider write, push, merge, real release
preparation/publication, deployment or MiniCarson change occurred.

## Phase 7 T27 — manifest-checked architecture

**Scope and revision.** T27/AC-R23a follows T26b record tip
`bc22aa43cb0b6752353da1481b234b8544f863fa`. The coherent diagram,
Python audit/test and affected DocC guide commit is clean
`c53f322e5b6dac4130cb01062e8e9971a4af234f`, tree
`721ba21419f4ba6f27ec2afd1f188010e73ca9a6`. The audit is a
separate `graph` CLI check so existing synthetic `validate_graph` fixtures
retain their scope. It selects one named Mermaid block, rejects malformed,
empty, duplicate or unknown edges and missing Client/Interactions/Voice
anchors, maps the labeled `SwiftCrypto` node to `swift-crypto/Crypto`, and
checks every solid arrow against the evaluated manifest's direct targets.
The selected view may omit other valid edges. The second diagram's dotted
arrows describe runtime callback/injected-sender flow; product selection is
kept in prose. The DocC article agrees, while its generic composition SVG
contains no false direct module arrow.

**Red.** With the named block and product-selection annotation isolated but
before correcting the two false arrows, the required
`python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_release_check.py'`
ran 37 tests and failed only `test_documented_module_edges_are_direct`:
`unexpectedEdges` contained `(DiscordClient, DiscordInteractions)` and
`(DiscordVoice, DiscordGateway)`. The pre-T27 source comparison was reproduced
from `bc22aa43` with the same parser and preserved in `red.log`. No manifest
dependency was added to satisfy the drawing.

**Green at clean `c53f322e`.** The same selector passed **37/37**; focused
fixtures reject an unknown endpoint, empty or malformed block, duplicate
edge, wrong external label, missing required anchor and a deliberately false
direct edge. A separately dotted injected relationship does not enter the
direct-edge set. `python3 Tools/DiscordKitTools/scripts/release_check.py graph
--repository .` passed the actual evaluated SwiftPM graph, including **33
products/33 targets, 73 selected direct arrows and one mapped external
product**. `git show --check c53f322e` and
`git diff --check bc22aa43..c53f322e` passed with a clean worktree.

**Documentation.** `python3 Tools/ci/documentation_examples.py` verified 32
listings. With `CLANG_MODULE_CACHE_PATH` directed to owned temporary scratch,
`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
--skip-symbol-graphs --output /private/tmp/local2-p7-t27-c53f322e.doccarchive`
passed strict conversion and merged **36 public modules** from existing
normalized graph inputs. The rendered DocC archive contains the changed
LibraryArchitecture article JSON and HTML navigation, its SVG, and all four
new dependency-boundary phrases. This reused graphs; it is **not** the cold
authoring-graph qualification reserved for T27b. The source preflight passed
12 components/34 root targets and the same 32 examples. Copyright sync
passed 210 inline and 4,471 central/independent notices.

The first DocC attempt failed because the sandbox denied the default Clang
module cache; the temporary cache rerun passed. The first preflight attempt
could not create its output under the restricted implementation `.build`;
the task-owned `/private/tmp` output rerun passed. Neither initial failure
was treated as green. The installed Mermaid bundle parsed both diagram
blocks as `flowchart-v2`, with 73 solid and three dotted arrows. A local
HTML preview was prepared, but the available in-app browser rejected the
`file:` protocol, and no visual render was claimed. The diagram source,
labels, arrows, prose and unchanged relative links were inspected directly;
the DocC article was checked in the strict rendered archive.

All nine final logs and navigation checks were copied to Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase7-t27-receipts/`.
Every file was rehashed against its manifest; `manifest.json` SHA-256 is
`a5813df018070cb2cc6127e5b22d7b8ed381829f69e9ead1d3f6ffa48937c5fb`.
The selector, graph, DocC and navigation log SHA-256 values are
`490803df77d4995282498ef0d954d5b06642ea658f23950d13c159a07dc52c4a`,
`2227a7101c27402db562916ebc23dab316693fb1a27be0ef007fffb0fc82dacb`,
`7ee0c2854ec9371ca02cbcd7d6768679bf6857a5dcac14fe051593436fd78d8d`
and `451e43bf6ba28da267d918b9332afdbd294de77465e0fd139dfbdd2d981dc3b3`.

An independent read-only focused review accepted exact product
`c53f322e` with no confirmed AC-R23a blocker. Its separate Git-common
`20261214T004410Z-phase7-t27-focused-review.md` SHA-256 is
`e68e87c0d4d5b562906216d696f15d8ca1dfd3a9f03d9c7d3a4cc65570f4098d`.
This local gate does not establish visual Mermaid presentation, cold DocC
reproduction, hosted Swift 6.4.1, provider, consumer or release acceptance.
T27b and Phase 8 remain open. No tracker, Knowledge Base, external provider
write, push, merge, real preparation/publication, deployment or MiniCarson
operation was performed.

## Phase 7 T27b — cold DocC from a clean export

**Entry and product.** T27b/AC-R23b follows T27 record tip
`aa4e48bc27c9186093885a50f5397ffc9665fa57`. The clean source,
test and documentation commit is
`ebbb591ee0df02bfd436e5498bc194b8e8decd58`, tree
`9c9e2f7b9e7f19b07661de524a18bdd8ce0e13b2`. The fresh local
graph branch now runs a bounded pinned native `swift build --build-tests`
for the root, Macros and Extensions packages immediately before each
package's graph emission. This prepares SwiftPM `PackageTests` modules
without executing tests. The sealed-input and `--skip-symbol-graphs`
branches continue to require their supplied artifacts and never fall
back to a local build. The graph emitter's atomic replacement path is
unchanged. BuildingDocumentation, Setup, Publishing-Documentation and
CI give the copyable cold archive command and distinguish hosted inputs.

**Red unit and cold execution.** Before the fix, the required
`test_cold_authoring_graphs_prepare_test_modules` failed in the 14-test
`test_documentation_site.py` selector: zero native `--build-tests`
commands were scheduled where two nested package preparations were first
expected. The final design also prepares the root after the cold
execution exposed its earlier prerequisite. A first `git archive` export
from `aa4e48bc` was named `DiscordKit` and verified to have no root or
nested `.build`. Its initial command was blocked at manifest evaluation
by the managed shell's `sandbox-exec` restriction; that diagnostic is
retained separately and is **not** the product red result. With local
SwiftPM sandbox access and task-owned `CLANG_MODULE_CACHE_PATH`, the same
published command exited 1 during the **root** symbol graph step:

```sh
python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
```

Apple Swift 6.4.2/Xcode 27.2 reported `Failed to emit symbol graph for
'DiscordKitPackageTests': Couldn't load module 'DiscordKitPackageTests'
in the current SDK and search paths.` It did not reach root DocC
conversion or the historical Macros failure. A separate root
`swift build --package-path <first-export>/DiscordKit --build-tests
--force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 1` passed in 319.98 seconds;
the same root `swift package ... dump-symbol-graph` then passed.
The prior review's nested `DiscordDSLMacrosPackageTests` failure remains
a historical 6.4.2 observation, not a result inferred for this first
export or hosted 6.4.1.

**Green controls at clean `ebbb591e`.** The named
`python3 -m unittest discover -s Tools/ci -p 'test_documentation_site.py'`
selector passed **15/15**. It asserts root/Macros/Extensions prebuild
ordering and admitted job propagation, plus rejection of a failed nested
build without stale-graph fallback. Existing cases cover sealed inputs,
`--skip-symbol-graphs`, missing/malformed/stale graphs, output ownership
and no fallback. The matching `test_emit_symbol_graphs.py` selector passed
**10/10**, including exact pinned build command and atomic replacement
failures. `python3 Tools/ci/preflight.py source --output
/private/tmp/local2-t27b-preflight-clean` passed 12 components/34 root
targets and checked 32 DocC example listings. The standalone examples
check passed 32; copyright sync passed 210 inline and 4,471
central/independent notices. `git show --check ebbb591e` and the
T27-to-product `git diff --check` passed with a clean checkout.

**Second clean export.** A new `git archive` export of exact product
`ebbb591e` was again named `DiscordKit` and verified before execution
to have no root or nested `.build`; neither export contained a tracked
`.build` path. The published command above, with only a task-owned
Clang module cache environment override, **passed**. The helper admitted
one compiler job from the requested limit of two. The log shows exactly
three ordered `--build-tests`/graph pairs. Root test-module build took
515.64 seconds. Compiler-produced graphs passed strict curation and
DocC conversion for **33 root, one Macros and two Extensions public
modules**, each once. The merged `DiscordKitLibrary.doccarchive`
contained exactly **36** modules against evaluated package manifests.

The archive inspection checked the umbrella landing page; all 36 module
landing and data pages; representative symbol pages under DiscordKit,
DiscordDSLMacros, DiscordBotExtensions and DiscordCommandExtensions; and
the changed BuildingDocumentation JSON and HTML, including its new
`--build-tests`, `PackageTests` and restored-graph guidance. The same cold
run verified 32 source-backed example listings. DocC conversion used
strict diagnostics; Swift compiler deprecation and native build-system
warnings remain separate from DocC warning-as-error status. This is
local Apple Swift 6.4.2/macOS arm64 evidence, not a hosted Swift 6.4.1
result or a publication.

The 13 red, green, compiler, export identity and archive inspection logs
were copied to Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase7-t27b-receipts/`.
Every file was rehashed against its manifest. `manifest.json` SHA-256 is
`530a2c4a3be5719210ac7774bbf5453e6a942130791285a06aceeb91b5897827`;
the first cold failure and second cold pass log SHA-256 values are
`ebf2cc2c1c5b1217656c55569e9e53c3ba0a001c1410e7fbd775ec22d109040c`
and `8cf07045b1e2386f16b14f2b3d6905b98dd25587109b9880447208b134aaff7c`.
The archive inspection log SHA-256 is
`dc8565fff24505e0f8fd86f1112934c17a01825d579808a6bf4796205e5c578e`.

An independent focused read-only review accepted exact clean product
`ebbb591e` with no confirmed AC-R23b blocker. Its separate Git-common
`20261214T004410Z-phase7-t27b-focused-review.md` SHA-256 is
`cea85effb746f8f6b7d565b00a9f5d9d763340bda6e12e5bca42d3382ae1041d`.
T26–T27b cross-slice reconciliation and the exact sealed records
descendant belong in the Phase 7 coordinator handoff. Phase 8 has not
started. Hosted, live-provider, consumer, sustained and release
qualification remain open. No tracker, Knowledge Base, external provider
write, push, merge, real preparation/publication, deployment or
MiniCarson operation was performed.

## Phase 7 exit — cross-slice reconciliation

At the clean final product/docs/test commit
`ebbb591ee0df02bfd436e5498bc194b8e8decd58`, the coordinator
independently repeated the following local selectors. These direct tool
results supplement the exact raw receipts for each task above; no new
external release preparation or publication was run.

| Final-product command | Outcome |
| --- | --- |
| `python3 -m unittest discover -s Tools/ci -p 'test*release*.py'` | Passed 68 tests; printed Prepare/Publish URLs belong to fake-client fixtures. |
| `python3 -m unittest discover -s Tools/ci -p 'test_teamcity_gate.py'` | Passed four tests. |
| `python3 -m unittest discover -s Tools/ci -p 'test_teamcity_native.py'` | Passed five tests. |
| `python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_api_baseline.py'` | Passed 15 tests. |
| `python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_release_check.py'` | Passed 37 tests. |
| `python3 -m unittest discover -s Tools/ci -p 'test_documentation_site.py'` | Passed 15 tests. |
| `python3 -m unittest discover -s Tools/ci -p 'test_emit_symbol_graphs.py'` | Passed ten tests. |

The exact T26 product `b2b44ae9`, T26b product `7699828f`, T27
product `c53f322e` and T27b product `ebbb591e` each have an
independent focused read-only acceptance receipt in Git-common.
The final-product selectors do not replace the T26 actual tag and
candidate graph comparison, T26b Java 21/Maven 3.9 local CI contract,
T27 evaluated SwiftPM graph audit, or T27b second clean-export strict
DocC archive evidence. Those remain bound to their recorded exact
product commits and archived logs. No behavior, dependency, manifest,
CI or DocC input changed between `ebbb591e` and the T27b record-only
descendant `ae8e25da`.

`git diff --check 930e30a29bfe7042c9adcc85d307740eb41236a3..ae8e25da47cdb635d905652675bde0c42d0b0678`
and `git show --check ae8e25da47cdb635d905652675bde0c42d0b0678`
passed. The coordinator will repeat both on the final records-only
descendant and identify its exact SHA/tree outside that commit.
The standard `main` checkout and both issue worktrees were clean at
their recorded tips before this final checkpoint. The first cold DocC
attempt's sandbox denial, first real root `PackageTests` failure, T27
visual preview block, T26b process-enumeration test rerun and the
Knowledge Base auto-review rejection remain distinct, visible limits.
The authoritative current shipped release, hosted Swift 6.4.1,
external/native/device/consumer/sustained/release qualification and
Phase 8 tasks remain open.

## Phase 8 T28 — bounded progress and joined shutdown

**Entry and source identity.** The sole implementation writer resumed clean
`impl/LOCAL2` at the sealed Phase 7 tip
`eca8f0cf6f8bd62c3b3b4ee00dd491005d383b1c`. Standard `main` stayed
clean at `ba8fbca7a5ce75215bca20a478b6f4aba99275de`; `rev/LOCAL2`
stayed clean and pinned to accepted Phase 6 `930e30a29bfe7042c9adcc85d307740eb41236a3`.
T28 source/API inputs froze at `3d47bfac83ee034233196235becc4a6790f7c214`.
Separate reviewed DocC curation was cherry-picked at
`dc32c5b29560e5173e13a823676e8f5d6b4a7310`. The final **clean tested
implementation** is `8e7f1dce7b858ee0a5ea979c334dd0df9e582677`, tree
`4f14e19951b64895407ae2a75fa0b41b55307ffd`; the diff from `dc32c5b2`
through that tested commit contains only the lease test and its warning
correction. Final records are a documentation-only descendant to be sealed after
this evidence and their exact SHA is recorded in the Git-common handoff.

The [private T28 manifest](STATE.md#phase-8-t28-local-exit--progress-and-joined-shutdown)
is at `air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase8-t28-receipts/manifest.json`,
SHA-256 `d7a681ca0676763bc97f23144b3e47553c9a2a150e1914000c5e8df08b4e22dd`.
It rehashes 25 retained logs against their original bytes and records each
command, exit, tested SHA when clean, result and supersession. Its explicit
status distribution is **21 passed, three failed, one incomplete**; failed
and incomplete controls are not candidate passes. No generated site, symbol
graphs, runtime store, credential or test cache is committed.

### Exact clean implementation checks

All commands below ran from `impl/LOCAL2` on macOS arm64, Apple Swift 6.4.2,
with `--force-resolved-versions --build-system native
--disable-experimental-prebuilts --jobs 2 --no-parallel`. The long filter
must be interpreted by its actual discovered tests, not by the names written
in the command. The final candidate's raw logs are separate from focused
predecessor checks.

| Check at `8e7f1dce` | Result | Retained log SHA-256 |
| --- | --- | --- |
| `--filter 'BotProgressTests\|LifecycleTests\|DiagnosticTests\|RESTCleanupOwnerTests\|DiscordIntervalTimingTests\|TransportContractTests'` (plan's exact T28 selector) | Exit 0; **94 tests/ten suites**. | `local2-t28-final-six-8e7f.log` `9b022ad9fe2be129df74ba1a1036201bbbd1b9b2558882b704a5eb39b517e256` |
| `--filter 'BotProgressTests\|BotFirstMissBoundaryTests\|BotFirstMissInfrastructureTests\|BotFirstMissLeaseTests\|fifthCommandWithFourDeferredOwners\|deadlineSharedCapacityUsesPrivateSlot\|serviceHTTPCallbacksAndContinuations\|normalServiceLocalRefusalLeavesPending\|normalServiceSecondWriteLossStaysIndeterminate\|deadlinePolicyKeepsOriginalReceiptTiming\|deadlineExpiredReceiptIsUnserved'` | Exit 0; **16 tests/seven suites**. Both new first-miss suites and the lease suite were actually discovered. | `local2-t28-final-firstmiss-8e7f.log` `2030c83ee5507ce6f1471accdc1a51de4edfec54c73b1f0b5322a451a30a971a` |
| Held receive/connect/body/shared read/projection/deferral/autocomplete/renewal/cleanup selector in manifest | Exit 0; **11 tests/seven suites**. Discovery inspection found held connect absent from this long-filter run. | `local2-t28-final-held-8e7f.log` `f6512bddaa3885880dd2f8f907a2cd20108ea4e818858e58e56e759469a20cb6` |
| `--filter 'stopDuringHeldConnectJoinsDial'` | Exit 0; **one test/one suite**, separately discovered and joined. | `local2-t28-final-held-connect-8e7f.log` `690d63ff5be85b037bf74df0f70ba5933054bdf2d413d0bc400ed91d8b090801` |
| `--filter 'stopDuringRetryBackoffJoinsSleep'` | Exit 0; **one test/one suite**, separately discovered and joined. | `local2-t28-final-retry-8e7f.log` `f171f0220362c4c008bb9940617716cc4fe311f269c23e3e57e685e977b69916` |
| Actual NIO pool/held-body filter in manifest | Exit 0; **four tests/one suite**, including two retained-body cases. | `local2-t28-final-nio-8e7f.log` `b6b7a46ea09dc4b5e984a0f27580f76b2a79d2e969bd1d01138064c3b745791f` |
| `python3 Tools/ci/curate_docc.py --repository . --check` | Exit 0; all public modules, `changedFiles=0`. Initial default-sandbox manifest subprocess denial was rerun with task-owned compiler/cache access; it was not a curation result. | `local2-t28-final-curate-8e7f.log` `145b98eb2ef395dd95e00b95cbb293ba179306dd735227708eee02d3a0557b83` |
| `python3 Tools/ci/preflight.py source --output /private/tmp/local2-t28-final-preflight-8e7f` | Exit 0; 12 components, 34 root targets, 32 DocC example listings; declared-target source inventory, **not** discovered test leaves or certification. | `local2-t28-final-preflight-8e7f.log` `f44db0da12447be50d63a03dac5cf010ccb171967729ef85f6df016dea6b82f0` |

`python3 Scripts/sync_copyright.py` passed with 213 inline and 4,486
central/independent notices; `git diff --check eca8f0cf..8e7f1dce` and
`git show --check 8e7f1dce` passed on the clean candidate. SwiftPM emits its
existing native build-system deprecation warning; a removed new test-only
unnecessary-`try` warning is not counted as a remaining product failure.

### First miss, finite progress and joined owner controls

| Boundary and control | Observable outcome at tested implementation |
| --- | --- |
| Quiet READY shard | `quietShardDoesNotInventMissingTransition` reports ready generation, zero trusted receipts/offers, no invented failure or active age. Sample and event sequences remain distinct; concurrent samples do not reuse an unsaturated sequence. |
| Previous confirmed command → handler | `BotFirstMissBoundaryTests.readyPriorSuccessThenFirstMiss(.handler)` holds the second routed callback before effect, keeps the same ready socket generation, then records `.invocationCompleted/.ownerFailure`. One earlier initial callback remains confirmed, with no duplicate effect after release. |
| Previous confirmed command → initial HTTP | The `.http` arm holds the second exact-token POST and returns complete 400. The active initial effect ages one virtual second while the socket stays ready; its first miss is `.initialResponse/.definiteRejection`, and the body closes once. |
| Previous confirmed command → original edit and follow-up | The `.originalEdit` and separate follow-up arms hold their own continuation HTTP owner and return complete 400. Both record `.continuation/.definiteRejection` with independent effect counts and no replay. The follow-up arm first completes its deferred original edit, as the responder requires. Telemetry off/on runs have equal peer sends, terminal outcomes and zero owner/queue/body residue. |
| Previous four confirmed commands → local and shared admission | `fifthCommandWithFourDeferredOwners` and `deadlineSharedCapacityUsesPrivateSlot` compare the same ready socket generation, preserve four confirmed initial callbacks and four real route starts, and record `.admission/.localHandlersFull` or `.admission/.sharedHandlersFull` before one private busy reply. The reply's later confirmation does not erase the first normal-admission miss. The dispatcher emits admission success only after local/shared permits are held; router entry has its own later stage. |
| Previous confirmed command → raw and ordered ingestion | `BotFirstMissInfrastructureTests.readyPriorSuccessThenIngestionQueueFails` holds the second command and advances the injected clock one second with actual queued frames on the same ready generation. Raw and split ordered gauges/bytes/oldest age remain separate. Runtime safe stages/categories are `.rawQueue/.gatewayEventCapacityExceeded` and `.transfer/.clientOrderedTransferCapacityExceeded`, not a guessed generic client failure. The second invocation's adapter cancellation is a distinct first missing interaction completion; all queue and lease owners join. |
| Previous confirmed command → missed ACK/recovery | `readyPriorSuccessThenMissedACKJoinsSecondCommand` holds a second command, misses an actual scheduled heartbeat ACK and exhausts the configured replacement budget. The heartbeat log preserves the first signal; runtime terminal category is `.gatewayRetryLimitExceeded` after policy, not a fabricated original `.gatewayMissedHeartbeatACK` result. The same generation is checked before retirement; command cancellation and joined release are separate observations. |
| Previous confirmed command → lease validation | `BotFirstMissLeaseTests.priorConfirmedThenHeldValidationFailsClosed` holds a real validation result after a confirmed callback, refuses competing replacement while the lease is retained, then releases the gate. Runtime reports client-stage `.shardOwnershipCoordinatorUnavailable` and joins local owners; no new command or socket is replayed. A separately held successful release proves replacement is admitted only after release completes. |
| Supervised Stop and external dependency | `stopWaitsForOwnedCleanup` holds lease release or final client cleanup after live READY, cancels one shutdown waiter, advances the injected progress clock three seconds and proves the owner remains joining. A second same-shard acquire fails before release and succeeds after it. Joined terminal samples report no local owners; `leaseReleaseFailureIsPreserved` separately retains a failed **remote** lease and reports cleanup failure instead of claiming remote release. `requestStop()` is the nonjoining callback operation; `shutdown()` is for an outside owner. |
| HTTP, sink, counter and malformed controls | Separate ordinary/initial/continuation rate snapshots sample 0/1/2 active grants without invoking token factories; optional pool samplers return three independent actual-owner values and reject malformed negative counts. A full one-entry interval sink reports one drop; a disabled/unknown sink reports nil rather than false zero. The bounded active-effect age returns nil with `activeEffects>0` when its cap fills, and retry counters saturate at `UInt64.max`. Scripted complete 429 then failed second write counts one logical uncertain outcome and exactly one real retry. A locally refused initial callback records `.preflightDenied` with zero peer sends. Untrusted public copies, malformed command input, typed diagnostics and redacted sentinel controls remain in the named selectors. |

The independent held-owner selector at clean `8e7f1dce` discovered 11 exact
tests covering private offer, projection, shared HTTP read, response body,
autocomplete, connect winner, lease renewal and external cleanup. A discovered
name audit found `stopDuringHeldConnectJoinsDial` absent from that long filter;
it and `stopDuringRetryBackoffJoinsSleep` passed as separate one-test runs at
the same SHA. The actual NIO owner tests observed `connectionCounts()` at
active/idle, held response-body and close/reuse boundaries; the bot's optional
`BotHTTPPoolSnapshot` reads injected physical owners and never treats rate
`activeCount` as sockets. Foundation/custom pool state remains nil unless its
owner supplies an equivalent reader. Host ring retention, durable checkpoints,
operator access, settings/storage latency, journal continuity, management
authorization and process incarnation remain host responsibilities. No file
export is performed synchronously from heartbeat or response paths.

### Failed controls, documentation and exclusions

The first `firstMissingTransitionIsVisible` behavioral control compiled at the
Phase 7 tip and failed because the actual private-overflow diagnostic lacked
the prior successful stage. A preceding compile-only missing-API attempt was
diagnostic, not the behavioral red. That pre-fix tool output had no retained raw
log; the subsequent public stage/reason, real READY overflow and quiet control
passed. Four later retained controls in the private manifest are explicitly
nonpassing or incomplete:

| Initial observation | Resolution and retained distinction |
| --- | --- |
| `local2-t28-effect-controls.log`: six tests/two suites, two issues. | The initial retry counter charged both adapter entry and the returned head for one physical send. `HTTPSubmissionEvidence` now counts the first possible-send transition only and restores proven no-send preflights. `local2-t28-effect-controls-r2.log` passed; final first-miss/effect selector at `8e7f1dce` passed. |
| `local2-t28-raw-ordered-first.log`: two tests/one suite, three issues. | The raw queue's future frame lacked interaction-only receipt age, and the test incorrectly expected generic `.client` instead of the existing refined `.rawQueue`/`.transfer` stages. A separate non-authorizing all-frame ingestion age and exact stage assertion repaired it; `local2-t28-raw-ordered-r3.log` and final selector passed. An intermediate misapplied test edit failed compilation and was corrected before the passing rerun. |
| `local2-t28-shared-admission-firstmiss.log`: one test, 64-second time-limit issue. | Deferring the first four commands selected the fixture's eight-permit default, so the fifth did not refuse. Explicit four-permit shared capacity restored the intended hold; `local2-t28-shared-admission-r2.log` and final selector passed. No production shared-limit change was made for this fixture error. |
| `local2-t28-continuation-firstmiss.log`: interrupted exit 130, no terminal test result. | The new follow-up fixture attempted `followup` before completing a deferred original response, so its held HTTP step was never reached. The required original edit now completes first; `local2-t28-followup-contract-fixed.log` and final selector passed. A helper stack sample showed an idle run loop, not a proved product deadlock. |

Initial managed-shell Swift/DocC cache denials were rerun with task-owned
compiler/cache access and are not product reds. The raw failed/incomplete logs
remain in the private manifest with `superseded_by`; they are not counted in
the final 94/16/11+1+1/4 test totals. Separate real-provider and hosted gates
have not run.

The fresh public graph producer at `3d47bfac` passed; the reviewed DocC
catalog commit `dc32c5b2` curated BotDSL, Client, Gateway, HTTP and Logging
references without changing source. Its strict `--archive-only --jobs 2`
procedure built root, Macros and Extensions test prerequisites, converted
**33 + 1 + 2 public modules** once each and merged a 36-module local archive
at `.build/DiscordKitLibrary-t28.doccarchive` (about 258 MiB). Rendered JSON
abstracts/navigation for the new progress, runtime, rate, shard, interval and
pool symbols were inspected; 32 source-backed examples passed. The archive
log SHA-256 is `ee545683d550eeb3df8da963cda44877f9b645ccff1c293e15530b548e0ff54f`.
Full curation at clean tested `8e7f1dce` found zero drift. The diff from
`dc32c5b2` to `8e7f1dce` changes only tests, so the DocC product inputs are
identical; a final record-only descendant must be checked for the same fact.
Compiler deprecation and existing generated reference notes are separate from
strict DocC warning-as-error conversion. The local result does not qualify
hosted Swift 6.4.1, Linux/Windows/Apple devices, real Discord/host telemetry,
uninterrupted seven-day operation, MiniCarson consumer adoption, external
stores, release certification or publication. T29–T30 and independent review
of the complete candidate remain open. No tracker/Knowledge Base operation,
external service write, push, merge, deployment or MiniCarson change occurred
in T28.

## Phase 8 T29 — finite local qualification and rejected predecessor

The T29 runner, report validator, real-clock duration engine and private
fixtures remain in the same `impl/LOCAL2` lineage. They drive actual
client/shard/lease/trusted BotDSL/typed REST owners against bounded offline
peers. The accelerated report keeps ten arms, two virtual-week rows and eight
fault rows in separate denominators; a full Linux duration session is a
different, unrun acceptance gate. No live Discord credential or provider
operation was used for this local qualification.

### Rejected first 40,961-round attempt

The first full run used clean `24e0be8627f7a06d5e6e2f044c1a9224d42d5ee2`
(tree `a6cb7d7d1de93bfbb97e40b79e6d99e5d62390e6`). It returned process
exit zero and a self-described `complete` report, but the global RSS plateau
was not measured during an idle interval. Its checkpoint labeled
`.quiescence` followed 327,688 completed eligible operations at
368.720268875 seconds; the first `.recovery` followed 368,649 at
514.455986083 seconds. **40,961 active eligible commands** occurred between
those labels. The attempt is `attempted_invalid_plateau`, not an AC-V02 pass.

The separate Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-t29-attempt1/`
retains 23 byte/hash-verified files: compact report, identical stdout,
stderr, source/compiler/executable/lock identities, launcher and verifier.
Its receipt manifest SHA-256 is
`c46f0a39d2710c818c1c9eae084d96330153234e4cf2567cfc94fb5ce9ef781d`,
blocker SHA-256 is
`b42850671cd4f7788ac8532eed5e54211a01acdacc87a94a7857fcb3af3f55cb`,
report/stdout SHA-256 is
`9031ec21143c7893264013c37c437e6bbd9437b868fd1faa52e0d1a11bae9eda`
and stderr SHA-256 is
`25a291b6c09e0a1b9ac9b2ac66dca611de9aa237fa71925c6c904b343e8abc89`.
That report's observed arm/week/fault counters remain diagnostics only; an
exit-zero process result cannot override the missing quiet proof.

### Repaired source and pre-rerun controls

The producer now pauses the actual process after seven joined arms, with no
new product task between two adjacent quiet checkpoints. The validator
requires the same eligible count and the last joined arm's zero owner/queue
census carried through an actual no-new-task interval of at least two wall
seconds. Those quiet fields do not claim fresh actor reads. RSS is freshly
sampled at both boundaries; `metadataRows == nil` because no rate store is
live. Steady/recovery arm-exit metadata remains a nonnil measured value. RSS
classification starts at the **post-idle** sample and checks later recovery.
The old one-quiet shape, a short 10 ms interval, advancing work, retained
owners/queue, false metadata and missing/growing RSS are negative controls.

Clean repaired source `f8a34c10b742d961c321a2486c9dc6ef6bf55756`,
tree `83e45ab80e271061673c7023dcf5d1204609e086`, passed these focused
local checks before the full rerun:

| Check | Exact result and retained raw log SHA-256 |
| --- | --- |
| Combined source/report controls | 15 tests/three suites; `local2-t29-impl-f8a-small-selectors.log` `4e93bc2e78229724d1ffae4873c10002f9b1ac48a93220ad9a6478933a53ceda`. |
| Real quiet and short negative | Two tests/one suite; `local2-t29-impl-f8a-quiet-controls.log` `c7cc44276b2a5942ed388e8893eb24ec9d7990a6c8d2e6ca8284ac516f2ac0ea`. |
| Complete Harness selector | 27 tests/one suite; `local2-t29-impl-f8a-full-harness.log` `217683a99448eaeb1b83b353898d0f449bf319907e6d28e89fa5a5a099c166d7`. |

These selectors did not themselves qualify 40,961 rounds. The independent
receipt review accepted the subsequent exact full run only after reading its
report, identities and real quiet pair.

### Accepted second attempt — exact local finite scope

The second run used the exact clean repaired source SHA/tree above. The
separate retained launcher
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-t29-attempt2-accepted/local2-t29-run-40961-attempt2.sh`
has SHA-256
`cbe6df6084e1f48bc32fc80789faffd148fcc42c25508beffec2bcf9a59a9073`.
It selected the absolute Xcode Swift binary, set `DK_RELIABILITY_SWIFT` to
that same compiler and executed this release-mode workload. The launcher and
run manifest retain the exact selected executable and cache arguments.

```sh
swift run --package-path Tools/DiscordKitLoadTests \
  --force-resolved-versions --jobs 2 -c release DiscordKitLoadTests \
  --scenario reliability --rounds 40961 \
  --report-path /private/tmp/local2-t29-40961-f8a34c10b742-attempt2.report.json
```

The independent verifier script SHA-256 is
`8f9e8290e5af5efba34b3d9e6ea794bc185a1f90ec2ef2b021e42640e78ac4b1`;
it exited zero for the source report, stdout, source/tree, lock and executable
identities. The copied bytes were rehashed on read-back. The process exit was
zero, source status before/after was empty,
and source commit/tree, lock and launch manifest digests remained unchanged.

| Exact artifact or identity | Read-back value |
| --- | --- |
| Report and stdout | Byte-identical **210,580 bytes**, SHA-256 `2334ff5741d235110e1e6a0ea2110f9f34cd8e57c8674e84f2103370e2b269b2`; report status `complete`, ten arms, two weeks, eight faults, 14 checkpoints, final owners zero. |
| Stderr | **37,536 bytes**, SHA-256 `04ff9d29d183a89d070a1d2c9f9604386231b9bb9a1bf3e284f12fba811dbf7e`. |
| Run manifest | **2,577 bytes**, SHA-256 `1afae5cb8434d11ab5cc00c9ee920ffe0b4e983d4c38c38c6622167c11a69ce5`. |
| Executable | Running release image SHA-256 `6c4189e36f1a3bb94bee8d9a03e8a1069b2616de27bcb3b71118cf6ff4556b2d`. |
| Resolved inputs | `Tools/DiscordKitLoadTests/Package.resolved` SHA-256 `447bf3ccefdc65c7cbe44f1c8b610f5616e971394c8e971956a3f1e9159cdb52`; source commit `f8a34c10b742d961c321a2486c9dc6ef6bf55756`, tree `83e45ab80e271061673c7023dcf5d1204609e086`. |
| Environment | Apple Swift 6.4.2, macOS 27.2.1 arm64, Mac15,10, 36 GiB physical RAM, seed 29. The report records the resolved `swift-frontend` path/version while the launcher records its selected executable `swift` path/version. |

The independent receipt reviewer accepted this **local finite** AC-V02
result after all required row, identity and plateau checks. The 27-file
Git-common accepted attempt is
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-t29-attempt2-accepted/`.
Its read-back receipt manifest SHA-256 is
`210c5fb0563935971ed1c884f27e1a7903795591621c7334f4268fb6d7456e31`;
the local-only acceptance receipt SHA-256 is
`e041a69d0f78d77590b4f73f07019b2dbc79bc12b1fc13de0b862ae88d132bce`.
Neither replaces the rejected attempt-1 receipt or the separate T28 records.

### Eligible operation and terminal reconciliation

Each arm has 40,961 eligible receipts, 40,961 confirmed terminals, zero
definite rejection, definitely unsent, expired or uncertain terminals, no
duplicate/early/expired send, and zero owners after Stop. The full-population
per-class histograms and first/last ordinals are in the compact report.
The peer physically observed **655,376** typed-effect sends across the
409,610 ten-arm eligible operations:

| Arm | Eligible/confirmed | Physical sends | Sampled metadata peak/cap | Release-to-recovery ms |
| --- | ---: | ---: | ---: | ---: |
| Bucket and remaining | 40,961/40,961 | 40,961 | 3,926/4,096 | 1.57025 |
| Bucket only | 40,961/40,961 | 40,961 | 3,926/4,096 | 1.6045 |
| Remaining only | 40,961/40,961 | 40,961 | 3,970/4,096 | 1.391541 |
| No headers | 40,961/40,961 | 40,961 | 3,970/4,096 | 1.470375 |
| Stable bot repeated major | 40,961/40,961 | 81,922 | 3,929/4,096 | 2.537916 |
| Stable bot distinct majors | 40,961/40,961 | 81,922 | 3,952/4,096 | 2.981458 |
| Continuation initial/edit/follow-up | 40,961/40,961 | 122,883 | 3,932/4,096 | 4.003041 |
| Alias migration | 40,961/40,961 | 81,922 | 3,929/4,096 | 2.345792 |
| Hot partition | 40,961/40,961 | 81,922 | **7/8** | 2.19 |
| Mixed two shards | 40,961/40,961 | 40,961 | 3,926/4,096 | 1.738375 |

The separately denominated header-free and learned virtual-week rows each
report 5,040/5,040 eligible/confirmed callbacks, **20,160 scheduled
heartbeats and 20,160 delivered ACKs**, seven populated day bins, final
generation one and zero owners. Their virtual clock does not prove a physical
week. The eight finite fault rows remain separate:

| Fault | Logical/eligible | Confirmed/rejected/uncertain | Physical sends | First recovery ms |
| --- | ---: | ---: | ---: | ---: |
| Storage hold | 2/1 | 1/0/0 | 1 | 0.575334 |
| Handler hold | 2/1 | 1/0/0 | 1 | 0.57 |
| Complete HTTP 429 | 2/2 | 1/1/0 | 3 | 0.603083 |
| Ambiguous write | 2/2 | 1/0/1 | 2 | 0.550541 |
| Missed ACK | 2/1 | 1/0/0 | 1 | 0.552917 |
| Reconnect | 2/1 | 1/0/0 | 1 | 0.566458 |
| Quiescence probe | 1/1 | 1/0/0 | 1 | 0.575875 |
| Renewed probe | 1/1 | 1/0/0 | 1 | 0.590834 |

The blocked counts in the hold/socket rows are deliberately excluded from
eligible denominators. The complete 429 is a definite rejection; the
post-submission ambiguous write remains `unknownMutationOutcome`, with no
automatic replay. Every first eligible post-unblock probe succeeded; the
fault rows have zero duplicate, early or expired sends and joined zero owners.

### Real idle pair, resource evidence and exclusions

The aggregate report contains 14 checkpoints. The seventh steady arm exit
sample (index 7) has 286,727 completed operations and 3,796 measured retained
rate metadata rows from that arm. After its owner joined, adjacent quiet
checkpoints **8 and 9** both retain 286,727 completed operations. Their zero
owner/queue values carry the seventh arm's joined census; they are not
fresh actor samples during idle. `metadataRows == nil` because there is no
live rate store to sample; RSS is sampled separately at each checkpoint.
Their wall times are **329.312481292** and **331.418124375** seconds, a real
**2.105643083-second** no-work interval.
The first post-idle recovery checkpoint (index 10) then advances to 327,688
completed operations at 379.909335125 seconds and again measures rate
metadata (3,849 rows). This is a new active arm after quiet, not a label on
one of the quiet samples. The prior attempt-1 report had 40,961 active
operations between its mislabeled quiet and recovery samples and remains
rejected.

Post-idle live RSS was 77,316,096 bytes; the maximum later live sample was
77,676,544 bytes, **0.4662%** higher. The report recomputed
`resourcePlateau.rss == withinPolicy` against its 10% threshold and finished
at 409,610 completed arm operations, 562.955055292 seconds, zero owners and
zero queue. Peak RSS includes actual process/allocator memory, independent
of per-authority metadata counts. The `maximumObservedQueueAgeMilliseconds`
fields are nil because these serial arms never retained an aged queue at a
sampled boundary; nil is **unavailable**, not proof of a zero queue age or a
lifetime queue maximum. In-process descriptor and thread gauges are
unavailable. The release build emitted the existing
`DiscordModels.premiumRequired` deprecation diagnostics; no no-new-warning
comparison is claimed from this run.

This result qualifies only the finite local 40,961-round AC-V02 workload on
the recorded Apple Swift 6.4.2/macOS arm64 host. It does not qualify Swift
6.4.1 hosted macOS/Linux, Windows/Android/Apple-device runtime, live Discord,
an external lease or rate store, uninterrupted seven-day Linux operation,
external host resource samples at least once per minute, MiniCarson consumer
adoption, independent complete-candidate review, T30, certification, named
approval or source release. The later record-only documentation descendant
must be bound to this tested source SHA by an exact diff/tree handoff; it
cannot make the unrun environments pass. No tracker/Knowledge Base write,
provider write, push, merge, deployment, release or MiniCarson change was
performed for T29.

## T30 exact36b local candidate evidence — records in progress

This section records an intermediate local checkpoint, not a sealed release report. Every result below is local macOS unless explicitly stated. Product commit `36b4268832a6dcceca81a2ebf98ef553d52c32dc`, tree `14ddf95bfaa3ddc16d6d7fbac06cc02d571e2698`.

| Observation | Receipt and result | Limit |
| --- | --- | --- |
| Finite load | Git-common SHA-256 `de9efd2c7367454714307faeebaae603bd64eb478b010df2ab1bf8fc1c6c4031`; ten arms × 40,961, two accelerated weeks, eight fault rows, joined final owners zero. | No seven-day Linux, hosted or live adoption. |
| Root default/native | Git-common SHA-256 `0d1407b43710d2f1fa45a87ce27d63d327349eeb8843d5ebfe5f69be0df8bd16`; five gates, 3,124 root methods selected, 3,122 passed, two named MLS opt-in exclusions. | Default/native are separate completed runs; skips are not passes. |
| Disjoint inventory | SHA-256 `934dd31838de4ff670fba972becafb20a093defce5693e47b2bc2f946b26c725`; 15 jobs, 4,634 selected, 4,624 passed, ten exclusions. | Eight CI Python diagnostic skips are nonrequired; final tracked inventory and seal pending. |
| Downstream | Git-common SHA-256 `1b53ea1581e8b3798c7c693336fe310e62797ce346f6ef33fbe7785b8aadbea3`; 56 exit-zero commands, 21 example cleanups, 14 job receipts, 26+3 compiler fixtures, 13 example builds and seven offline smokes. | Scripted/offline only; physical/live provider claims excluded. |
| Local API | Git-common T26 SHA-256 `ad48a14c3ff547400c99e3e7542c5e897b1d4bce9c9471ce362dce01b7874269`; same-toolchain Swift 6.4.2 comparison to shipped v1.1.69 requires major 2.0.0. | Hosted Swift 6.4.1 comparison and promotion-time provider read-back remain open. |
| Cold DocC T27b | Separate Git-common attempt seals SHA-256 `2ceeed9ea4496c16568108262125be1f2b7284113332f697e9331b76cc3e0778` and `ccd6d44ada997491a1068f1b2b9b8518c1dde5aef0b928f938f91661c6f56ffe`; both strict 33+1+2 conversions, 36 module roots, 34,600 archive files, 41 routes. | Parsed graphs equivalent; raw archive bytes differ. Source and final documentation SHAs remain distinct. |
| Documentation tools | Exact36b receipt SHA-256 `2f55cf46dc13ad81205c5bb1d23350bae4daa8a65b877feb3d2a34cd837fd34f`; matching tool binary SHA-256 `a08787c704d1b810b2759cfd6d2cc5e7f41bb5e9c3311999dab4efa7df8b0fe3`. All four current-date commands passed. | Syntactic audit found zero missing comments, while 15,481 inventory entries still need semantic review. Repeat affected checks on final docs SHA. |
| Noncompiler docs/CI | Exact36b graph, maintenance, historical report, social catalog, documentation examples, offline KB, copyright and diff receipt SHA-256 `95fdb4b320488a73d4c581479789ae00112d20043c8f960070a0a419d41e3726`. | Source preflight is `certifying:false`; current maintenance review due 2026-12-23 inclusive. |
| Generic-check source replay | Reviewed private script SHA-256 `942c4d3e08730de5b8e8d0c3e9ddfd38b6a46b7ddca147aa6f1fba3f5d79e2f4`, receipt SHA-256 `8c2addef00cec54af0c97e7d2b4fbc5a5db6fb7bdadb6246c1d8d72785a540b6`, observed-exit sidecar SHA-256 `912af5f1ffdbbcfc58cb3da26757542eb61d58660ccfe4de2c4aae3e2dac351d`; eleven private mutants reject. | Separate enforced coordinator gate; committed report validator alone accepts marker-only generic checks. |

The first private assembler attempt rejected a real Swift `@Test` after raw-string arguments because of a lexical false negative; its observed exit 1 is retained separately (receipt SHA-256 `1874d4b27ee406049a46e4642c939b454134b97d32672438a0ad4e5e6c1b1729`). A later private line matcher also rejected a valid `@MainActor @Test` and remains in attempt3 log SHA-256 `8e5f346f403d8c37fc0616577e41cd423e8ee244a09ee292eecc2c83fe6ed5a4`. Reviewed private repair replays 6,628 source-location observations and produces the byte-identical final inventory; neither assembler red was a product gate failure. The first T26 cold attempt failed because tests were not built; the corrected local T26 receipt above supersedes it without erasing the failed attempt. Both exact36b cold DocC attempts passed and were read back separately, as recorded above.

The private 77-row planning map has SHA-256 `c9d0eed168782d3a9bb155eb0090d2ee8410fccbfcf94d42b05b7a34a73c4b73`. Seventy-three test rows bind exact disjoint jobs and 120 row-bound methods; 11 additional validator-only required methods passed. `P3-SELECTED-DIAL` lists two MLS opt-in skips beside its passed Gateway control. P4-D1 selector provenance, P4-D3 row binding to the completed rendered DocC check, AC-V03 correction/aggregate and AC-V04 hosted handoff remain open. No one-row negative control has been recorded on the complete tracked candidate yet, so all 77 row dispositions remain pending.

Next receipt order: bind the drafted portable API decision and checklist; complete the 77-row tracked ledger/report; run current-candidate aggregate77 JSON and per-row witnesses; close the C01–C11 correction audit; rerun affected final-documentation SHA checks; create a separate external seal; obtain independent review, hosted certification and named human approval. Do not treat a pending, skipped or historical diagnostic as a current passed release gate.

## T30 exact71d local qualification — audit pending

The tested product source remains clean at
`71d7ec20b6edc1a5a9d3a10866f996feafcb7de2`, tree
`1b8253de126bf0ec63bff3da42c8a8eb296742ea`. The complete
LOCAL-2 budget guard is SHA-256
`e6d913c8a8744f93cf8c77b9593012fd6c2d641559c682bb6e38beb760d688c7`.
All results in this section are local macOS/Apple Swift 6.4.2 or offline
scripted checks, never hosted certification or live Discord behavior.

| Stage | Exact retained observation | Limit |
| --- | --- | --- |
| T29 finite reliability | Git-common manifest SHA-256 `efdf22ae090b9faac1d91811a57f751628f0b7191cb313956f963cefba6c8538`; report SHA-256 `ff2a02dde4b9f1e105f7d85ac0f45cbbadb556386702442dfe8537c3e9714e90`; original and copied executable SHA-256 `865d4db5565636ed3579aaafd51a6c7a84943364fc3de3744ef9c69ca48783c9`. | Ten arms each confirmed 40,961 eligible commands (409,610 total), 655,376 physical sends, two virtual weeks, eight fault rows and zero final owners. Real idle was 2.127142166 seconds. The uninterrupted seven-day Linux run is separate. |
| Downstream matrix | Git-common manifest SHA-256 `eb16d2fdbbd55db291c8c3255e48a75e2941b8446069aba0ef67786533d2a967`. | 56 exit-zero commands, 14 jobs, 13 example builds, seven offline smokes, 26+3 compiler fixtures, 21 cleanups, Python and browser checks. No live-provider claim. |
| Root attempt 6 and inventory | Git-common manifest SHA-256 `bdbaf0c20319e14ce4294d091c3ffb0fea44098a6192577886e3d435bd4e626b`; observed preservation exit SHA-256 `881010da1e6b35ff8289ef57ff3af4e15e328dff89ec16f45d1709b76838cdc1`; inventory SHA-256 `3e29dac5e4c9aec4ded5f8319da3a723542cce4d077e3f22b2ea1507af0e45d6`. | Five root default/native gates passed under six-root 4 GiB admission. The 15 disjoint jobs selected 4,634, passed 4,624 and excluded ten; 131 required test IDs were present. Two MLS opt-in skips and eight nonrequired CI Python skips were never counted as passes. |
| Local T26 API | Git-common compact manifest SHA-256 `80e0084de21a78da8e495c8481edb7c32b77603f75a7a1552870eaaabbd1b4c6`; result SHA-256 `05b9a0379adbce9c29888d716c50e2a595a5dd3a0df24151f61eb57697d6e5ff`; observed retention exit SHA-256 `adbe34272632d800a044b2ffbc73db6252e454adfdbe776e3f8f891ca469cfe9`. | Native test-module build, 37 graph shards, snapshot, major-version comparison and consumer fixtures passed on Apple Swift 6.4.2 against the reviewed `v1.1.69` anchor. Hosted Swift 6.4.1 and binary ABI remain unverified. |
| Local CI and noncompiler documentation | Exact 71d Java 21/Maven 3.9.16 static TeamCity manifest SHA-256 `7350130ce18ecec8356cf475b9eff931217bda2346c49da96eb6aa0212f02083`; December 17 noncompiler documentation manifest SHA-256 `55bc8af9e83570d78886c4666abbcca99412b108fa7a776c1d99f86f57402781`. | Generated 30-file DSL, negative wiring controls, maintenance, historical report, social catalog, examples, offline Knowledge Base, copyright and diff checks passed locally. The December 16 maintenance review is due December 23; no later upstream adoption review is claimed. |
| Documentation tool and CLI | Tool terminal/outer SHA-256 `4d0d7139a74a4006517c546b5c4212f5423a62ae94e3505f6dca8d113a0dd48d` / `018a0cdf2070ef9024140ba7166bfc3f838701bfbe15d089ecba4c55731b7788`; CLI terminal/outer SHA-256 `c27fd24690785cbe0ccf5922dabca8770b875c95e1a75e5eaadfc1f9f19d76a5` / `613cdd73510a5f00c74eec7db4a4bdf24a211e1bda56bbe22504372f551b81c1`. | The exact retained binary ran documentation audit, inventory validation, generation check and parity check as of 2026-12-17. These command exits do not by themselves complete schema-2 check source proofs. |
| Documentation graph and site | Graph terminal/outer SHA-256 `ca8b841ad5f0eec3d653d30dfd1e9e5199174958a281fd401df464f97e36ef43` / `a756b9c6d8d93cdd04c993be15553ad71612712d316727405ee5bd518ae38188`; site terminal/outer SHA-256 `ec4d6724b13355e18d4e2b0c4621a75b23904bd04583f11e441f96c44af6894e` / `56e9aa0414db0eb28959a95c052f6cd02e68c8cad6840036145b2455f2085b28`. | The site stage proves a local merged build and file inventory. Strict module roots and navigation routes are proven by the cold exports below. |
| Cold DocC attempt 1 | Separate Git-common seal SHA-256 `96c7a59e572ece1434f09cef5b799f4083ea4a245dd23b4cacf5ba2012810d99`. | Fresh source export, strict 33+1+2 conversions, 36 module roots, API reference and 41 route checks passed; its owned builds were retired after read-back. |
| Cold DocC attempt 2 | Separate Git-common seal SHA-256 `8a8a68d4ea01ee3bb21591bcc3bba60e2966702c5aa13ed6f4193212502e8bcf`. | Independently repeated clean export and strict checks; owned builds were retired after read-back. |
| P4-D3 rendered evidence | Private typed receipt SHA-256 `53bd5c1d654d746eac6f6acda00b24224094de955ce735e24d92f71b409c63d4`; Git-common companion manifest SHA-256 `573f114e8bdf7930a932ad3c080cb8dbeccf7af06e2872bc2560be9e7a314e02`. | Both rendered page hashes, exact abstract and navigation were inspected. The raw cross-attempt byte comparison failed (retained SHA-256 `ca4b7940dd5e1f4fb351eb88af4614c085b2167c5b0640c38dc2909343db688c`); the separate normalized semantic comparison passed, SHA-256 `11ab3c5f573150fcc65d88e24de4d124f9e7a246763c77b5a7aad380686883e1`. |

Earlier root attempts remain distinct. Attempt 1 was interrupted after its
commands but before a coordinator terminal. Attempt 4 failed receipt
scratch-path validation. Attempt 5 passed the commands and validator but
omitted known Maven roots from its budget admission. Their diagnostic
manifests have SHA-256 values
`d789c772a625647048ea42198d46d54f0916e4ffbc11afd8297fe0beeb6e4881`,
`f02541c5e96395c72ba81903091a8df24052db2aa3a4d9ab272146660a711025`
and `2c3b98f9686cefc514f2cccaab6bb9c2ac26509921d16124324be5b152242376`
respectively. None is labeled a qualified root pass. Reviewed exact-root
scratch retirement preserved the raw diagnostics and final root evidence
before deleting only task-owned build output.

The preliminary [coverage ledger](coverage.json) marks 76 source-backed local
rows passed and AC-V04 explicitly unverified. Its 77 withheld-control results
were observed in a private rehearsal, not the official clean-commit matrix.
The [draft schema-2 report](../../../Release/release-2.0.0-report.json) marks
16 local checks passed and 15 unverified. The all-16 source-proof audit passed
with receipt SHA-256 `ec512984cc94dd97f2dc1a89742df327c05497b8e9a65c3cb40d99f60479e6c3`
and observed outer-exit SHA-256
`dd116e4e1cf1818f6c9452ee6a33dcfd3ff84624a600ecce7dbaa3a86a3b5804`.
P4-D1 and P4-D3 have typed local receipts; AC-V04 remains unverified. The
official 77-row negative matrix passed on clean C1
`cf66a4304bc3c8c6b48e4a8c0b20e9b7609cdd88`: aggregate receipt SHA-256
`a766f2ec273979969c163e3778387cf9fcd22ea40574e87e5a1cf1f86472124f`
and 76 row witnesses derive from the same raw 77 results. The preliminary
C01-C11 input audit passed on C1, receipt SHA-256
`9ed6c2bfda2e7458bf493ddc7618ba88e6c6bbe2a7a60c61148ca0a7dbffac89`;
its status is explicitly not a final correction pass. A C2 matrix recheck,
strict correction audit, final documentation SHA and external local seal
follow this commit. No preliminary row or check status certifies the
candidate. No skipped test, missing platform, historical 36b result or
synthetic control is a pass. Hosted Swift 6.4.1, nonpersonal certification,
named human TeamCity approval, publication and MiniCarson adoption are not part of this local
handoff. No tracker issue, Knowledge Base publication, provider write, push,
merge or main/rev modification occurred.

## Phase 8 review rework — f00e source evidence and external seal

This draft supplements the historical C2 evidence. The first review retained
at Git-common
`20261214T004410Z-phase8-independent-review-attempt1/review.md` has SHA-256
`aca311063b567198e833e256449c0e5e7592bbe7319083ceac887b77716a07eb`
and a **changes required** verdict. The second, stopped review at
`20261214T004410Z-phase8-independent-review-attempt2-partial/review.md`
has SHA-256
`28b195b7da68efdbbe3efbc115e967b1976c25242fb6662a38a5959aece6bb93`
and **no acceptance verdict**. The user review waiver receipt SHA-256 is
`09a90f30c73fc7fdf18532672a502be3326ffa2b6f8b5067aef11a46553a91ab`.
No new independent review is claimed.

| Corrective item | Exact commit or disposition | Verification boundary |
| --- | --- | --- |
| P1 stale slash/component under `.continueInvocations` | `44d5427a7541b095a7c8a2f7ded48744e37f8492` | Both continue and fail-fast policies passed focused tests; full f00e root gates passed. The route and migration guides were updated. |
| P1 refused or losing WebSocket dial upgrade promise | `44d5427a7541b095a7c8a2f7ded48744e37f8492` | Real refused-dial and parallel-localhost tests passed; the WebSocket suite and source-bound root gates passed. |
| P2 negative-control wording | `d53211d271bdbb8f5ff716d5faa833ee0ae5723c` | The tracked 76 controls use `observed_ledger_rejection`; their exact official replay is a separate postcommit receipt, never a product-rejection claim. AC-V04 remains explicitly unavailable. |
| P2 Foundation unknown body length | Characterized limitation, no transport change | Transport and migration guides explain conservative rejection; do not claim a measured Discord frequency or product fix. |
| P2 unreadable shared 429 | `d53211d271bdbb8f5ff716d5faa833ee0ae5723c` documentation | Operator guide explains stop, reconcile and safe authority replacement. No automatic reset behavior changed. |
| P3 positive build metadata successor | `d53211d271bdbb8f5ff716d5faa833ee0ae5723c` | Focused release compatibility/GitHub release tests passed; the root/downstream f00e suites include them. Hosted predecessor proof remains separate. |
| Second review P6-T23-LATE-READY | `d53211d271bdbb8f5ff716d5faa833ee0ae5723c` | Ledger now binds the two READY nonce tests to `job-root-native`. |
| Second review P6-T24-RELEASE-JOIN | Same commit | Ledger now binds the Node bridge release test to `job-browser-node`. |
| Second review P6-T25-PEER-CONTROL | Same commit | Ledger now binds the held-write Activity and RPC peer tests to `job-root-native`; the fixture-only correction has no claimed clean pre-fix red. |
| Second review P4-D2 wording | Same commit | This is a non-test documentation row, backed by the exact accepted Phase 4 review SHA-256 `f9aa8ef85e14e478596690ab1dd68f37c3f31493bd4de75d734def30ce785955`. |
| Root test case-map drift | `f00e67126fe79b3b2c5f63435ad5119b76e22777` | The committed expected case map is SHA-256 `28e340d867080a1b8b29ac705fa38c25f9d9438d77dbe142925f7b1aaa056359`. |

The current source-bound local receipts are:

| Gate | Git-common manifest SHA-256 | Scope |
| --- | --- | --- |
| T29 finite | `5ac2392ffca277486225bf43c1bff522315ee4a191037421798623226c519502` | 409,610 eligible = confirmed; 10 arms, eight faults, two virtual weeks, zero duplicate effects/final owners. |
| Downstream composite | `4d2c556bc896bc32f9752054cb1d87d4520473186be78677c4de7b76504170c2` | 56 exit-zero commands and 14 jobs. Earlier budget and parser attempts remain failures. |
| Five root gates | `a9c3dc641820a670e52f26a8317e378cf9b19d538c942a12412d1df4c04f303b` | Mac default/native only; native opt-ins remain exclusions. |
| Disjoint test inventory | `a8d491aaf06abb58849bff2be79ce403d4e401af08b313be079984a6e5457185` | 15 jobs, 4,641 selected, 4,631 passed, ten excluded; exact inventory file SHA-256 `b69eb289fbc7b08bcd379b3e67e34341c4bcc3e7e99b68552801ac69eb2ad751`. |
| Local CI static | `27a34f45e6b3295a055d0bae5d8b6b4d4e11af9ece0ece1b6941a113d42bbb44` | Java 21/Maven 3.9.16 DSL and release wiring, not live TeamCity. |
| Local noncompiler | `1ffae4c45c72aabc1be142b2efabac8cb82514b04e095b99e76d11c8f2204e99` | Nine offline/source checks, including semantic maintenance review dated 16 December and due 23 December. |
| T26 Apple Swift 6.4.2 | `57af5d805254722ff29e4d0ddfafceff134a26e66678366123f1cd2b5724332f` | Local major-version decision against reviewed `v1.1.69` anchor; hosted Swift 6.4.1 unavailable. |
| T27b cold attempts | `04972fc42d22bf85ad7cad5b320e039fa5c3edf812970e98ec4295fdb5b2fdee`, `c06bb96dc0599ec607068e8528531d447bb8c6badae7d3b085501fe538dc0b55` | Two preserved 36-module, 34,600-file cold archives; semantic comparison SHA-256 `41ea8cf3b688fc5f523a1b9eae47c60f74d8e15e95aaa648984d38e01f513e3a`; raw bytes differed. |
| Documentation site | `4ac1c51ee9764b7a2c77f1517832371629ae7f2e482fa54f644340fde175dcb0`; selected rendered page audit `ffa93c61633cfe27e6529b143d33c63323c64bee0a411d151ed7dc6fa8122181` | Standalone local 34,600-file archive; hosted publication remains open. |
| All-16 source proof | `443f312baf914f54f3653194e5af863fbb562d3bbf38ac65f1eed75f5ce137ec` | Sixteen local checks and seventeen source-bound sidecars passed independent local replay. |

The 77-row coverage ledger binds the f00e 4,641-test inventory. Its 76
available controls use symbolic current-candidate witness IDs; the
provisional matrix is a precommit prerequisite. AC-V04 remains
explicitly unavailable. The strict C01–C11 audit, official matrix,
final documentation SHA and external seal use separate postcommit
receipts. The old C2 seal is immutable historical
evidence. These local receipts cannot establish protected integration,
hosted certification, named TeamCity approval, GitHub publication or
MiniCarson adoption.
