<!-- copyright:begin
File: Docs/Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-2 · Acceptance and evidence ledger

[State](STATE.md) · [Implementation plan](../../../Plans/LOCAL-2.md) · [Independent review](../../../Reviews/LOCAL-2.md)

## Review coverage

All rows below are **planned and unverified for 2.0.0**. Each finding ID opens the original observation. Each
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
