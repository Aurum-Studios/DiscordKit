<!-- copyright:begin
File: Docs/Plans/LOCAL-2.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DiscordKit 2.0.0 reliability and architecture implementation plan

> **For agentic workers** — Use Superpowers `superpowers:executing-plans` or
> `superpowers:subagent-driven-development` with `discordkit-implement` after approval of this exact plan
> commit. Work through the checkboxes in order. The coordinator owns the shared checkout, commits and
> evidence.

**Goal** — Keep long-running bots able to respond through rate-state turnover, pressure and reconnects, repair
every independently reproduced product defect, and make 2.0.0 eligibility depend on the exact SDK consumers
will receive.

**Architecture** — Retain the independently selectable SwiftPM products and one authority for each effect.
Give rate observations capacity before sending, track initial responses separately from application work, and
close admission before awaiting cleanup. Test each boundary with deterministic peers, then exercise the
complete runtime and release path.

**Tech stack** — Swift 6.4, SwiftPM, Swift Testing, pinned SwiftNIO, Foundation, DocC, Python, Node’s test
runner and TeamCity Kotlin DSL.

**Spec** — Read the [full independent review](../Reviews/LOCAL-2.md) with this plan. The review diagnoses
package defects. The first failed production command and the independent management outage remain
unattributed.

## Global constraints

- **Identity and scope.** Local task `LOCAL-2`, workspace key `LOCAL2`, run
  [20261214T004410Z](../Tasks/LOCAL-2/20261214T004410Z/STATE.md),
  [evidence ledger](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md). Reviewed source
  `cbc1940dd0b5371774d484d37a8ebe67a239bf26`, tree `5aa41d7aa2a3f045eade75d04114e8c58cc1c93d`. Planning base
  and separate review commit `e90d35b9aabad44a6d8f4a8819e379dbfaaf0a41`. Direct local `main` at `.` by
  request. The resulting approved plan SHA is `ba8fbca7a5ce75215bca20a478b6f4aba99275de`.
  That sentence describes the original planning checkpoint; current scope and status are in the linked run state.
- **One local run.** No invented DKIT issue, tracker sync, KB publication, external calls, vendor update,
  push, release, deployment or MiniCarson change. Treat later hosted and adoption sections as handoff
  requirements. No production experiment, process restart or automatic replay.
- **Compatibility.** Target the stable root base `2.0.0`. Preserve the existing release build suffix contract,
  package aliases, API v10, Swift 6 isolation, `Package.resolved` and nested pins. Retain macOS 13, iOS 16,
  tvOS 16, watchOS 9 and visionOS 1 floors. Keep the [Swift profile](../Languages/swift.md) and
  [identity allocation](../Identity.md) under `com.aurum-studios.libraries.discordkit`. No new runtime
  dependency, target, provider name or toolchain migration. CI pins Swift 6.4.1. The review used Apple Swift 6.4.2.
- **Clocks and authority.** Use the original monotonic receipt, initial cutoff at 3 seconds and token cutoff
  at 900 seconds. Equality is too late to start. Never fabricate a receipt, derive an identity from a token
  for diagnostics, merge token identities or bypass a quota. Preserve per-resource ordering, credential,
  global, egress, shared and invalid-request limits.
- **Bounded work.** One authenticated event path, one socket reader, one response owner, finite count and byte
  limits. Publish acquiring, retiring or failed state before suspension. Revalidate generation and authority
  on return. Cancel, physically unblock and join owned work. Keep caller-owned dependencies caller-owned. An
  ambiguous mutation requires reconciliation. No fallback response, blind retry, detached replacement,
  periodic purge or higher cap as a cure.
- **Evidence.** Fixed categories, counts, bounded ages and run-local correlation only. Exclude raw frames,
  payloads, tokens, tenant/member IDs, resource names, credential-derived labels and secrets from logs and
  artifacts. Keep persistence, authorization and operator access in the host. Distinguish local simulation,
  native execution, CI certification, release identity and consumer acceptance.

## Review focus

1. A newly learned bucket, shared block and unrelated reservation compete for the last partition slots. The
   observation must fit even if its original route moves. Exercise in
   [T01](#t01-reserve-the-completion-before-the-send).
2. A cancellation races the final adapter write after a grant expires. A proven zero-write remains
   distinguishable from an unknown result. Exercise in [T03](#t03-fence-the-first-wire-write).
3. Authorization or middleware returns on the exact cutoff after an apparently timely dispatch. No expired
   business handler starts. Exercise in [T08](#t08-admit-only-live-ordered-work).
4. A renewal commits just as Stop and a delayed old-generation validation arrive. Release the exact winner and
   preserve genuine loss. Exercise in [T12](#t12-serialize-lease-publication).
5. A delayed Speaking completion arrives after off intent, membership change or socket replacement. No stale
   send gate reopens. Exercise in [T19](#t19-publish-usable-media-and-preserve-intent).

## How to use this plan

The review’s [repair sequence](../Reviews/LOCAL-2.md#repair-order-and-acceptance) governs the critical path.
Freeze the consumer baseline first so future changes can be measured. Bring R10 and R11 forward because R02
needs trustworthy delivery evidence. Leave the publication decision until every product change is in the
measured snapshot. Each phase yields working local behavior with a focused regression suite. The final
candidate gets independent review across the complete diff.

| Phase | Required result | Stable acceptance IDs |
| --- | --- | --- |
| [0](#phase-0--freeze-the-comparison) | A reproducible consumer and test baseline | AC-R22 part 1 |
| [1](#phase-1--restore-http-progress) | Learned-state turnover, safe sends, FIFO without wire starvation | AC-R01, AC-R08, AC-R09 |
| [2](#phase-2--keep-initial-responses-available) | Truthful single responses and bounded trusted admission | AC-R10, AC-R11, AC-R02, AC-Q02 |
| [3](#phase-3--own-the-connection-and-the-generation) | Selected socket, early retirement, real lease and Resume authority | AC-R03, AC-R04, AC-R05, AC-R06, AC-R12, AC-Q01, AC-Q03 |
| [4](#phase-4--make-read-freshness-explicit) | Invocation-local supersession and fresh projections | AC-R07, AC-R13, AC-R14 |
| [5](#phase-5--keep-voice-sessions-usable) | Exact session cleanup, working media, safe participant turnover | AC-R15, AC-R16, AC-R17, AC-R18, AC-R19, AC-Q04 |
| [6](#phase-6--bound-optional-client-work) | Honest Activity startup, finite browser work and writer progress | AC-R20, AC-R21, AC-Q05 |
| [7](#phase-7--bind-release-evidence-to-200) | Accurate graph, cold DocC build and version-bound certification | AC-R23, AC-R22 part 2 |
| [8](#phase-8--qualify-and-hand-off) | Progress evidence, joined shutdown, full candidate and adoption gates | AC-Q06, AC-V01 through AC-V04 |

For a direct jump from a finding to its tests, open the
[finding-by-finding ledger](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#review-coverage). All implementation
choices below are proposed for review. The requested release base and local planning destination are fixed.

**Phase 0–1 entry checkpoint.** The local T00–T04 CR6 repair is sealed at
`9811f9b1836da0829b070c24fd23be41c01d3bc3` on `impl/LOCAL2`, after the
[rejected checkpoint re-review](../Reviews/LOCAL-2.md#independent-re-review-of-the-sealed-checkpoint).
The [sixth correction evidence](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#sixth-phase-1-review-repair)
records red/green controls, both full local Swift runners and the refreshed DocC archive.
The earlier D1–D6 and CR1–CR5 products and checks remain in the same run history.
Independent source and record review [accepted this local checkpoint](../Reviews/LOCAL-2.md#accepted-phase-01-checkpoint-receipt)
at product `9811f9b` and record tip `c4431ad`. That review opened the Phase 2
entry gate; T05 was the next task at that time.
The original checkboxes preserve the ordered implementation instructions; they do not mean T00–T04
have never been attempted. The [run state](../Tasks/LOCAL-2/20261214T004410Z/STATE.md) and
[evidence](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md) identify completed attempts and rejected
candidates. T26, hosted qualification
and release remain open.

**Phase 2 checkpoint.** T05–T09 have local implementation receipts in the same
run. T09 product `63a32e1e889c8120912ac551f2b3a3f68cdb220b` was followed
by test-only complete-429 control alignment at
`4a2dd31f71a5f05f0f15dd74090e15b657054026`. The
[combined local qualification](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-2-checkpoint-2--combined-local-qualification)
records both full Swift runners, the affected selectors, offline helpers,
documentation and limits. At that checkpoint, independent review and Phase 3
were still open. The later accepted checkpoint-2 candidate is recorded in this
run's review receipt.

**Phase 3 local candidate.** T10, T10b and T11–T14 now have coherent local
source, test and documentation commits on `impl/LOCAL2`. The combined
[Phase 3 qualification](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-3-checkpoint--combined-local-qualification)
ran both complete Swift runners and the affected preservation selectors at
`c04878fed4c36dd5e419d7c965695233cdebc5b9`. Independent review of
sealed `81252f5` then required selected-dial handoff and provenance repairs.
The [local repair](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-3-review-repair--selected-dial-handoff-and-provenance)
is tested at `1d538f77fac0fe66a1c01e8668437834aa7d2eaf` against the same
approved base. Fresh independent review was the next gate at that checkpoint.
Hosted, external-store, device, consumer and release qualification remain open.

**Phase 4 local candidate.** The user supplied read-only acceptance of the
clean Phase 3 `a17b644ad110f0c019f56cf69183f2d7b2e82743` tip; no separate
stored acceptance verdict was found in the run or Git-common records. T15–T17
now have ordered source/test/documentation commits and exact local receipts on
the same `impl/LOCAL2` lineage. The complete [Phase 4 qualification](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-4-checkpoint--combined-local-qualification)
tested product `60201b32ccc68bd355c9ae21328494d69aa7651f` against approved
base `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The user-reported
independent [Phase 4 review](../Reviews/LOCAL-2.md#phase-4-checkpoint-review--15-december-2026)
required three documentation repairs to sealed `bcb8832`. Repair commit
`0c0229600a095fcddabbfbe421e10c91077c8037` corrects the selector
provenance, supersession lifecycle wording and public diagnostic abstracts.
Its complete intervening diff from `60201b3` changes no executable behavior;
fresh strict DocC and offline documentation checks passed. At that checkpoint,
a new exact-SHA independent review was next and Phase 5 had not opened.

**Historical Phase 6 local candidate.** Independent Phase 5 review
accepted `e55f09a53c41c54d6d1b7ba33c33a0c3fd01b49a`, and a separate
documentation follow-up accepted `b6d3d9d1290f7ac9ee21ab30bca841859c57375e`
for Phase 6 entry. T23–T25 have local implementation, tests and documentation
on the same `impl/LOCAL2` lineage. The [Phase 6 gate](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-6-t23t25--complete-local-qualification)
tested `ffda7e35cddf50b3d8cef7519a1cde13fc9bf9fe` with both complete
partitioned Swift variants and the full browser suite. Its sealed record
descendant awaited independent read-only review; Phase 7 had not begun at
that checkpoint.

**Phase 7 local exit.** Fresh independent Phase 6 review accepted exact
`930e30a29bfe7042c9adcc85d307740eb41236a3`. T26, T26b, T27 and T27b
have local implementation, focused independent review and task-specific
qualification on the same `impl/LOCAL2` lineage. The latest tested product
is `ebbb591ee0df02bfd436e5498bc194b8e8decd58`; its clean-export cold
DocC run merged 36 modules. See the [Phase 7 exit state](../Tasks/LOCAL-2/20261214T004410Z/STATE.md#phase-7-exit-and-phase-8-entry)
and [evidence](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-7-exit--cross-slice-reconciliation).
Phase 8 T28 has scoped local implementation and qualification at clean
`8e7f1dce7b858ee0a5ea979c334dd0df9e582677`; its first-miss, joined-owner
and DocC receipts are in the [T28 evidence](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-8-t28--bounded-progress-and-joined-shutdown).
T29–T30, hosted Swift 6.4.1 qualification, authoritative shipped-release
verification, consumer and release acceptance remain open.

`AC-Rnn` means the corresponding [review finding](../Reviews/LOCAL-2.md#first-repairs) passes **every**
positive and negative check in its tasks. The ten P1 findings are R01–R05, R07, R15, R16, R18 and R22. All
twelve P2 findings and P3 R23 also block completion of this plan. `AC-Q01` through `AC-Q06` track the
[open questions](../Reviews/LOCAL-2.md#open-questions-and-deliberate-tradeoffs) in review order. Characterize
each first. Retain a passing contract and its regression test when a hypothesized defect cannot be reproduced.
Record the interleaving tried, remaining uncertainty and the precise trigger for any conditional change. Never
promote a hypothesis to an incident cause.

### Decisions for implementation review

- **State retirement.** Increasing the metadata ceiling delays the same failure. A timer that deletes old
  records can erase outstanding debit. Use pressure-driven reclamation with explicit ownership, restriction
  horizons and response credits. A shared store with eight partitions stays the default.
- **Interaction scheduling.** Preserving FIFO alone lets a prior projection consume all three seconds.
  Automatically deferring every receipt conflicts with modals, autocomplete, policy checks and visibility. Add
  opt-in early refusal when prerequisites are missing. Keep typed defer and durable work together under
  supervision. The compatibility queue remains the default, including its historical late-entry behavior.
- **Risk and speed.** Implement in one serial phase lineage. Within a ready phase, independent fixture design,
  source inspection and documentation review can overlap on disjoint paths. Serialize writers to the same
  owners, generated catalogs, compiler output and release configuration. Begin planning Linux capacity and the
  consumer test window early. A provisional soak is diagnostic only. Full duration on the sealed candidate is
  required for the adoption claim.
- **Release choice.** Keep `MessageEmbedType.audio` and migrate exhaustive switches under 2.0.0. A
  compatibility shim cannot make an existing exhaustive switch know a new case. Audit additional public cases,
  default arguments, protocol requirements and behavior. Preserve independent macro and extension version
  decisions.

### Execution contract

1. On explicit implementation approval, read the [stage contract](../Air-Workflow/contract.md) and
   [worktree lifecycle](../Air-Workflow/worktree-lifecycle.md). Verify the exact plan SHA, review parent,
   records, owner, branch, worktrees, status, staged changes, active writers and interrupted operations again.
   Record approval, predecessor and intended successor in surviving storage. Start or reattach `impl/LOCAL2`
   at that SHA under the configured worktree root. Reconcile a moved target before integration. Leave the
   standard checkout intact. Keep this run through `rev/LOCAL2`, `docs/LOCAL2` and, only if needed,
   `integrate/LOCAL2`. Do not create any of them during planning.
2. Every **red** step writes the named test and runs the stated selector on the pre-fix parent. Record the
   actual failing assertion, path and sanitized outcome. For new API, start with an existing behavioral
   witness and then add compile coverage. Prove the specified controls still pass. A setup failure, missing
   compiler, swallowed failure, skipped check or zero matched leaves is not red evidence. For an
   already-correct contract, record that fact, keep a characterization and avoid a manufactured change.
3. Every **green** step repeats the identical selector after the smallest coherent repair, checks the control
   suites and records exact commands and results. Preserve negative cases. Use
   `Tests/DiscordTestSupport/{ManualClock,Barrier,ScriptedTransports,ResourceTracker}.swift`, injected peers
   and explicit arrival/release barriers. Race both orders, repeat cancellation and close, and join every task
   before final snapshots. No polling sleeps, Internet, live credentials or production storage. Assert
   observable outcomes. The inline Swift assertions describe the result fields the named fixture must return.
4. Every **commit** step includes the tests, behavior, diagnostics and same-phase documentation listed. File
   lists are relative to the repository. Brace notation enumerates exact files. `S/Module` means
   `Sources/Module`, `T/Module` means `Tests/ModuleTests`, and `G/Module/Page` means
   `Sources/Module/Module.docc/Guides/Page.md`. Existing files are edits unless marked new. Update affected
   DocC `Reference` pages, curation and examples with each API. Document every callable, property and
   invariant including tests, helpers and initializers. Update `Docs/Changelog-Draft.md`,
   `Docs/Verification.md`, `Docs/Migration.md` and `Docs/Roadmap.md` as applicable to actual changes. Record
   exact tested parent, diff, AC, before/after and remaining gaps in the run. Use a checked subsequent receipt
   for the resulting SHA.
5. Use explicit owned paths for every commit. From `impl/LOCAL2` stage each reviewed name with `git add --`,
   check `python3 Scripts/sync_copyright.py`, apply `python3 Scripts/sync_copyright.py --apply` when needed
   and restage only owned notices. Inspect `git diff --check`, `git diff --cached --check` and the complete
   `git diff --cached`. Commit by the same explicit paths with the message in the task. Verify parent and
   changed paths with `git show --stat --oneline HEAD` and `git show --check HEAD`. Keep unrelated changes
   untouched. A phase exits only with its green checks, docs and verified commits, or an explicit blocker with
   the candidate held.

Use this Bash function from the implementation root for focused Swift Testing runs. Rebuild after any source
or test edit. For example, `check_swift 'GatewayRequestTests|GatewayCommandTests'` matches the named suites.
Verify actual discovery and individual test events. Expected success is every named assertion executed, zero
issues and all cleanup checks complete. Use a smaller admitted job count if needed.

```bash
check_swift() {
  swift test --force-resolved-versions --build-system native \
    --disable-experimental-prebuilts --jobs 2 --no-parallel --filter "$1"
}
```

### Disk and cache budget

At 2026-12-14 00:44 UTC on the planning host, `df -h .` showed 305 GiB available. Root `.build` was absent,
`.swiftpm` was 24 KiB and the existing user SwiftPM cache was 242 MiB. Planning uses one writer, read-only
investigations and under 10 MiB incremental scratch. Other sessions’ peak demand is unknown. No heavy work is
admitted by this observation.

Use the [shared budget](../Dependencies.md#cache-budgets-and-cleanup) before implementation and every heavy
phase. The coordinator measures all active repositories, SwiftPM caches, toolchains, module caches,
DerivedData, exports, tests, graphs, archives and logs together. Start with 20 GiB aggregate, review at 16
GiB, leave at least 10 GiB free after peak. Initial estimates for scheduling are up to 12 GiB additional for
one isolated native graph, 3 GiB for normalized graphs and DocC staging, 1 GiB for temporary copies and
receipts. Validate those estimates against a measured build and stop before crossing the budget. Serialize
tag, candidate, authoring packages and clean-export builds. Keep compact hashes and normalized evidence before
releasing each export. Remeasure or obtain a recorded host-specific budget if the measured single job will not
fit.

Use compatible locked dependency caches, never share mutable outputs. Include nested CPU, memory, disk and
test parallelism. Begin with one compiler invocation, at most two Swift jobs and serialized tests. Release
owned scratch on success, failure, cancellation and handoff after joining workers. Preserve active and unknown
caches, reviewed pins and unique receipts. Verify post-cleanup usage separately from bytes removed.

## Phase 0 · Freeze the comparison

**Entry** — Approved plan and verified implementation checkout. This short step prevents loss of the
pre-change consumer and test evidence. No version or publication setting changes yet.

### T00 Freeze the shipped consumer contract

**AC-R22 part 1.** Create
`Tests/Fixtures/ReleaseCompatibility/{EmbedSwitch,EmbedSwitchMigrated,GatewayInitializer}.swift` and
`Tools/ci/test_release_compatibility.py`. Read `Sources/DiscordModels/MessageValues.swift`,
`Sources/DiscordBotDSL/GatewayInteractionAdapter.swift` and `Tools/DiscordKitTools/scripts/api_baseline.py`.
Preserve the historical baselines.

- [ ] **Pin the inputs.** Confirm `git rev-parse 'v1.1.69^{commit}'` gives
  `8bfc38b5d6956340442cb7e92e66678f25176846` and `git rev-parse 'cbc1940^{tree}'` gives the reviewed tree.
  Check `shasum -a 256 Package.resolved` against
  `dd6c86faf979e3b991553d84ae0b378105629a3a010d71f842ed84dda9bf263c`. Record local tags separately from a
  later authoritative shipping check. Keep this consumer as a regression anchor even if another version ships.
- [ ] **Inventory the controls.** Run the
  [native baseline commands](../Reviews/LOCAL-2.md#reproducing-the-results) on a clean owned export, save
  compiler, SDK, target triple, lock digest, test inventory and baseline failures. Compare to 2,800 reviewed
  candidate leaves across 34 modules. Explain differences. The tag’s `HTTPAdapterTests.requestValidation`
  mismatch is historical. Do not exempt that assertion on current source.
- [ ] **Red.** Implement `test_legacy_consumer_matrix` using temporary compiler inputs and a separate explicit
  `python3 Tools/ci/test_release_compatibility.py --matrix --side shipped --package "$previous" --output "$evidence"`
  mode for the actual tag. Run again with `--side candidate --package .` instead of the shipped arguments
  after releasing the first export. Store separate receipts under the same evidence directory. Keep the
  ordinary Python discovery path offline with fake compiler results. In matrix mode type-check a public
  `switch` on `MessageEmbedType` covering
  `.rich, .article, .link, .poll_result, .components, .image, .video, .gifv` without a default. Use the same
  Swift 6 flags and each export’s actual `Modules` directory and dependency search paths. Require success on
  the tag and the specific missing `.audio` non-exhaustiveness diagnostic on the reviewed SDK. A missing
  import is a setup failure. Compile the previous delegating adapter call shape unchanged on both.
- [ ] **Green.** Add `.audio` to the media arm in the migrated fixture. Prove `containsMedia(.audio) == true`
  and `containsMedia(.article) == false` on the candidate. Record unmodified source, diagnostic and
  migrated-source digests, actual toolchain and outcomes. Use a fresh writable `evidence` directory and a
  clean tag export named `DiscordKit` at `previous`. Persist the tag result before releasing that build. Use
  `python3 -m unittest discover -s Tools/ci -p 'test_release_compatibility.py'` for fixture logic and the
  actual compiled matrix in [T26](#t26-seal-the-source-api-decision).
- [ ] **Commit** `LOCAL-2 Freeze the shipped Swift consumer and migration controls`. Exit with reproducible
  inputs and a documented expected negative compile, independently of whether the companion kit is available.

The optional `DiscordKit-Offline-Review-Evidence.zip` has SHA-256
`112ae2e7feb12127da1872f9e77755f4db9eb37e016991d0b742083c32f190f1`. Verify its 67 listed hashes before using
it. Read `Peer.swift` and the named probes below as fixture recipes. Adapt their gates and assertions into
owned test targets. The kit stays outside Git and CI. Its runner records observations and can wait for faults
that disappear after repair. Runner success cannot qualify a fix.

## Phase 1 · Restore HTTP progress

**Entry** — T00 evidence. Preserve `SchedulingPolicy` defaults of 4,096 metadata entries, 64 concurrent
requests, eight per identity, 60-second reservations and the existing partitioning. A genuine live restriction
wins over throughput. Work T01 → T02 → T03 → T04 in this order.

### Corrective acceptance for the current checkpoint

These six counterexamples are required Phase 1 acceptance, not a new product phase. The prior
observational review of `9d921611` stopped before a final acceptance receipt. Add permanent
behavioral tests that fail on that candidate, run them on the corrected product with the same
inputs, and retain positive and negative controls. Record exact test IDs, peer effects and both
Swift runner results in the run evidence. A green original R finding does not excuse a red
counterexample. The correction belongs to the existing T01–T04 lineage.

| ID | Owning tasks | Required failing input and corrected outcome |
| --- | --- | --- |
| D1 | T03 | A Foundation HTTP/1.1 chunked 429 ends after a complete data chunk without the terminating chunk. The peer previously received two unsafe POSTs, and forwarding the incomplete stream as an upload admitted a new request through either built-in adapter. Require trustworthy completion from the original producer before definite rejection or upload admission. Retain the known restrictive head, report the original mutation as uncertain, permit no retry and no forwarded request. Check complete chunked, verified fixed-length, decoded and intentional-empty controls on Foundation and NIO. Native EOF, a nonnil stream, valid JSON or a coding label alone is insufficient proof. |
| D2 | T01–T03 | A possible debit with contradictory H/J bucket observations precedes two sibling windows; a later overlapping response or hint withdrawal extends an applicable reset. Neither sibling may spend that debit before its actual safe horizon. Exercise both response orders, both adapters, elapsed sibling windows, uncertain completion, unrelated major progress and exact recovery without a blanket extension. |
| D3 | T02–T03 | Two late 401/403 replies move a route to J, the second reports zero through 31.201 seconds, then another pending response recreates former hash H. H and J stay restricted as applicable despite the move. Check reversed reply order, 429, timely distinct confirmation, unrelated major and recovery. Preserve bounded admission-time association or equivalent evidence until owners settle. |
| D4 | T02 and T04 | A known B request is parked behind an unconfirmed sibling and has a deadline at second 4. Timely distinct confirmation at second 1 must wake or recheck B and reach the peer while the clock is held at 1.02. A measured zero or uncertain sibling remains blocked. Keep the original opposite-direction wakeup and one-coordinator FIFO controls. |
| D5 | T02–T03 | An unmeasured count-only H window expires while its owner remains open and then merges into measured J. The same reply at 1.1 seconds must permit eight J grants whether H admission was at 0.999 or 1.000 seconds, then ten on refill. Keep a possible debit charged once; an actual measured four-unit H ceiling remains binding. Test 200, 401/403, late and stale replies. |
| D6 | T03 | A complete 429 carries a 30-second global delay only in its body. Cancellation after original EOF but during cleanup must preserve that restriction while retaining the caller's cancellation result. A valid 1,048,577-byte JSON body within the current 8 MiB receive budget must not silently drop the restriction because the generic parser stops at 1 MiB. Define a bounded body-derived rate parsing rule or fail closed, and preserve incomplete-body uncertainty, header controls and recovery at 30 seconds. |

For D1 and D6, distinguish the response producer's whole-transfer evidence from a returned
head, a decoded prefix and the caller's cancellation result. A peer's complete chunked reply
may still remain uncertain on Foundation when its native adapter cannot prove that completion;
never require an unsafe retry from bytes alone. For D2, D3 and D5, preserve
possible spend across alias moves and window turnover without inventing positive quota.
For D4, re-enter the shared store before any new grant; a notification only changes when
the caller asks again. Document the resulting contracts in `Docs/{HTTP,Transport,Migration,Changelog-Draft}.md`
and affected DocC guides in the same corrective commits.

The corrective source owners are `Sources/DiscordHTTP/{RateLimitStore,RateLimitCoordinator,RESTClient,ResponseCodec}.swift`,
`Sources/DiscordTransport/{BodyStream,HTTPTransport}.swift` and the built-in Foundation and NIO
HTTP adapters where their completion evidence is produced. Inspect the generic JSON parser's
bound without broadening it for unrelated callers. Put the permanent cases in the existing
`RateWindowRegressionTests`, `RateRetiredAliasRegressionTests`, `RateResponseHorizonRegressionTests`,
`ResponseCompletionRegressionTests`, `AdmissionNotificationTests`, `MessageUploadTests`,
`ResponseAdapterRegressionTests` and `FoundationTransportTests` as their contracts require.
Exercise real loopback peer counts for D1 and scheduler arrival for D4; a store-only grant or
a mocked response head cannot establish either outcome. Re-run T01–T04 and every prior
corrective control after the last source edit, then request fresh independent review of the
complete `ba8fbca` to corrected-tip diff.

### Corrective acceptance after the checkpoint re-review

**CR6 belongs to T03 and D1/D6.** A final 429 can carry `global` and
`retry_after` only in its body. If the original response body cannot be proven
complete, a head-only route restriction cannot rule out a wider block. Close
shared built-in admission before another coordinator grants, record the
maximum supported 30-day global restriction with any trustworthy head fields,
keep the submitted unsafe operation uncertain and allow no automatic retry.
Apply this to premature peer FIN, missing chunk terminator, interruption before
EOF, a failed head handoff and receive bounds. A complete body that exceeds
bounded JSON parsing still proves a 429 rejection while quarantining unknown
rate fields; it does not make the original send uncertain. A complete body whose
cleanup is cancelled after natural EOF still commits its actual fields first.
Use real NIO and Foundation loopback peers with body-only fields and a sibling
coordinator, plus deterministic cancellation and the prior complete/head
controls. Re-run affected Phase 1 selectors and both full Swift runners before
the next exact-SHA independent review. This clarifies the conservative
unknown-body case without changing valid response parsing or token lifetimes.

The built-in store must fence the interval **from the first adapter-visible final 429
head through completed body observation**, including every coordinator sharing
it. Register the head synchronously at NIO's event-loop final head or at
Foundation's return from the asynchronous `URLSession.bytes(for:delegate:)`
call. Foundation cannot claim exclusion before that return without a separately
qualified native response callback. Block new reservations and grant publication
while the head is pending. Recheck already granted but unspent first-write gates
against the same fence. Multiple pending
heads retain independent owners. A complete 429 releases its marker only after
actual rate effects commit and revokes overlapping pregranted, unspent owners
without revoking unrelated scopes. An unreadable body latches shared
unavailability, including at the first-write gate, before releasing its marker.
The gate rechecks cancellation and the inclusive send cutoff inside the shared
claim. Exercise a held body, an acquisition paused after debit, a pregranted
first write, claim-time expiry and overlapping 429 heads. The existing external-store
protocol does not provide this early shared hook; an external adapter needs its
own atomic shared fence and racing-sibling qualification before claiming parity.

### T01 Reserve the completion before the send

**AC-R01a.** Edit `S/DiscordHTTP/{RateLimitStore,RateLimitCoordinator,SchedulingPolicy}.swift`, create
`S/DiscordHTTP/RateLimitRetention.swift` for internal value types and pure sizing rules. Extend
`T/DiscordHTTP/{EgressGlobalTests,EgressGlobalIntegrationTests,RateLimitTests,RateLimitStoreContractTests,MC29RateAccountingTests}.swift`.
The store owns correctness across coordinators.

- [ ] **Red** — In `completionFitsOrNothingIsSent` adapt `RateReview`’s three-entry case. After one learned
  two-entry callback, try a second token before reset. Hold the clock fixed for this pressure case and
  separately replay the kit’s one-minute cadence with both known and absent expiry. Assert
  `#expect(posts == 1 && possibleEffects == 0 && !disabled)`. The old store sends twice and loses the second
  observation. Parameterize one below, exactly at and above each required cost. Run
  `check_swift 'EgressGlobalTests|EgressGlobalIntegrationTests|RateLimitTests|RateLimitStoreContractTests|MC29RateAccountingTests'`.
- [ ] **Specify the claim.** In `RateLimitOwnership` give each reservation ID a single path through acquiring
  → admitted → finalizing → released. Add
  `RateLimitPartition.prepare(_ request: RateLimitClaimRequest, now: Instant) throws -> RateLimitClaim<Instant>`
  for a partition-local requirement set and `finishClaim(_ id: UUID, committed: Bool)` for consuming or
  returning capacity. Define `RateLimitClaimRequest` with reservation UUID, required keys, maximum net growth
  and partition index. Return the pinned keys, incremental credits, observed version and optional
  blocked-until instant in `RateLimitClaim`. Key claims by reservation ID and partition. Keep claims internal
  to DiscordHTTP, charged and non-reusable. Bind completions to the original full reservation. Prevent
  duplicate completion/release from altering a newer owner.
- [ ] **Calculate the high-water mark.** On the identity partition hold the provisional route or pinned
  learned target, credential-global row if applicable, and one net spare entry for a new alias if absent.
  Conversion of a provisional route to bucket plus alias replaces one entry. An existing alias retargets with
  its group. On the major partition reserve ability to block `.shared(major)` for a nonempty major. On the
  egress partition cover `.egress` invalid accounting and `.egressGlobal` when applicable. Deduplicate equal
  keys, pin existing rows, count a shared credit once with explicit owners, and combine collocated partition
  claims. Charge worst simultaneous growth, including aliases and any grouping hints. A future 401, 403,
  global or shared 429 must fit.
- [ ] **Commit admission atomically.** Prepare affected partitions in stable index order with no lock held
  across an await. Use an ownership-actor version per live claim to fence conflicting scope changes. Recheck
  availability and all overlapping block versions before publishing the grant. If a completion started first,
  wait for its observation or return a bounded retry. On denial, cancellation, deadline or partial acquisition
  unwind pins, credits and concurrency exactly once. Never refund an applied debit. A predictable shortfall
  throws `metadataFull` before transport and leaves unrelated admission available.
- [ ] **Finish authoritatively.** In `complete` reserve finalization before suspension. Apply hash migration,
  remaining floors, resets, shared/global blocks and invalid counts before releasing the final claim. Preserve
  the conservative `merge` and charge every outstanding debit once. Genuine lost completion or remote
  authority uncertainty still fails closed for the store and coordinator. Wake waiters with the correct cause.
  Do not clear that latch on expiry.
- [ ] **Green** — Repeat the selector for both native and wrapped `adapterContract` paths. Race two
  coordinators, reverse completion order, collide partitions, change hashes, delay cancellation at each
  acquisition and inject a real failed observation. Require
  `#expect(committed + credits <= cap && danglingClaims == 0)`. Split
  `metadataFailuresReleaseConcurrencyAndFailClosed` into predictable preflight failure and injected authority
  failure. Give `metadataExhaustionPreservesDepletedBudget` enough room for its first legal transition.
  Preserve `aliasMetadataRemainsBounded` and no-refund checks.
- [ ] **Commit** `LOCAL-2 Guarantee room for every admitted rate observation`. Update `Docs/HTTP.md` and
  `G/DiscordHTTP/RateLimitsRetriesAndReuse` with the revised tiny-cap behavior and external store contract.

### T02 Retire learned groups without reopening live quota

**AC-R01b.** Continue T01 files. Edit
`S/DiscordHTTP/{RESTClient,Endpoint,Resources/InteractionEndpoints}.swift` and
`S/DiscordClient/ServiceContext.swift`. Create `T/DiscordHTTP/RateTurnoverTests.swift` and
`T/DiscordBotDSL/GatewayTurnoverTests.swift`. Use `RateReview`, `ScopeReview`, `RuntimeReview` and
`WeekReview`.

- [ ] **Red** — Run `check_swift 'RateTurnoverTests|GatewayTurnoverTests'`. Give every callback a fresh opaque
  identity. Use the four header rows below with a one-second reset where headers exist, advancing one minute
  per call. Keep a single store. Reproduce the bot case with one identity, one bucket hash and 300 distinct
  channel IDs. T01 may move the old failure before send. Preserve the original pre-T01 observation separately.

| 6,144 sequential callbacks | Reviewed successes | Required eligible successes |
| --- | ---: | ---: |
| Bucket and remaining | 2,048 | 6,144 |
| Bucket only | 2,048 | 6,144 |
| Remaining only | 4,096 | 6,144 |
| Neither | 6,144 | 6,144 |

- [ ] **Carry scope explicitly.** Add `RateLimitStore.reserve(_:now:interactionExpiresAt:)` with `Instant?`
  and the same async throwing admission result. Preserve the old overload and implement a conservative
  compatibility default that delegates to it. Add
  `RateLimitCoordinator.acquire(_:deadline:interactionExpiresAt:)` and
  `RESTClient.execute(_:deadline:interactionExpiresAt:)` with typed `C.Instant?`, plus the matching
  `ServiceContext.execute` pass-through preserving both mutation invalidations. Accept an expiry only for
  typed `.interaction` path credentials. Bind it once at receipt, carry it through every retry and
  continuation, and never extend an earlier known expiry. Validate on entry and just before sending. Nil uses
  safe idle reclamation. An external adapter that ignores the hint must still satisfy turnover and completion
  conformance before being qualified. Never persist a local monotonic instant across processes.
- [ ] **Define eligibility.** Add `reclaimableGroups(at:preserving:)` inside `RateLimitPartition` over the
  bounded rows. Sweep before refreshing expired windows on allocation pressure. Capture absolute restriction
  horizons independently of last access. Track token deadlines and last effects separately. Do not renew a
  token’s 900-second expiry on follow-up. Expiry alone never removes a restriction. A group includes each
  bucket and every referring alias, or one learned/provisional unaliased route. Refuse eviction while pinned,
  acquiring, admitted, finalizing, waiting on a possible late observation, or carrying an unexpired block,
  reset, invalid-request window or outstanding debit. At reset carry open owners forward. Expired uncertain
  debit can age out only after its applicable window and joined transport resolution. Missing or malformed
  headers never grant positive quota.
- [ ] **Reclaim.** Prefer expired interaction groups, then safely idle unscoped and stable major groups.
  Retire a stable `(identity, major)` together after its dependent routes are quiescent. Retain bounded
  method/template-to-hash hints charged to the same partition for conservative grouping across majors. Never
  copy positive quota between majors. When a hint must be discarded, retain a constant-size conservative mode
  flag for that partition. Relearn an unknown route under one provisional probe at a time for that identity
  and major. A potentially related in-flight, depleted, uncertain or blocked sibling must clear before the
  probe. An unrelated major can still progress. Keep first-ever cold discovery controls and avoid
  per-retired-ID tombstones. Retire expired idle global, egress, shared and invalid counters independently.
- [ ] **Prove the edge.** In `stableMajorTurnover` require
  `#expect(successes == 300 && requests == 300 && afterDayAdmitted)` for both repeated and distinct channels
  at the review cadence. Verify success through #256, then a new identity. In `allLiveThenExpiry` fill one
  partition with live restrictions, require a local denial and zero sends, advance through the last safe
  horizon and admit again without replacing the store. Test alias merging, migration into an existing bucket,
  exhausted sibling, missing headers, partial token expiry, skew, two shards, shuffled completions and genuine
  shared/global 429s. Force skew via a test-only partition selector or one-partition policy, never a
  particular randomized Swift hash.
- [ ] **Green** — Repeat both suites plus T01. Run `rapidTurnover` in two modes. The unchanged 3,072-call,
  frozen-clock burst may legitimately run out of **live** capacity. Require
  `confirmed + provenLocalRefusals == 3_072`, zero authority loss, no post-send capacity surprise and a
  successful new command after safe expiry. A second run advancing beyond reset and token expiry between
  bounded cohorts must confirm all 3,072. Run `weekWithAndWithoutHeaders` for 20,160 heartbeat ACKs and 5,040
  commands per arm at 30 seconds per tick, one command every fourth tick. Require
  `#expect(confirmed == 5_040 && metadataFull == 0 && duplicates == 0)` in both arms, daily progress,
  generation 1 and zero leases, sleepers, waiters or handlers after Stop. Repeat the four header shapes and
  stable-bot churn for **40,961** eligible scopes each in T29’s qualification profile. Keep just the fast
  turnover tests in this task’s ordinary suite. Record occupancy and recovery, never a hard-coded
  first-refusal index. See [T29](#t29-prove-sustained-progress).
- [ ] **Commit** `LOCAL-2 Reclaim quiescent aliases and retain live quota across churn`. Update
  `Docs/Scalability.md`, `G/DiscordHTTP/RESTClientSetup` and `G/DiscordClient/ClientStateAndServices` with
  stable versus ephemeral lifetimes and shared authority.

### T03 Fence the first wire write

**AC-R08.** Edit `S/DiscordHTTP/{RateLimitCoordinator,RateLimitStore,RESTClient}.swift`,
`S/DiscordTransport/{HTTPTransport,Lifecycle}.swift`, `S/DiscordNIOTransport/NIOHTTPTransport.swift`,
`S/DiscordFoundationTransport/FoundationHTTPTransport.swift` and
`Tests/DiscordTestSupport/ScriptedTransports.swift`. Extend
`T/DiscordHTTP/{AdmissionAuthorityRaceTests,RESTClientTests,MC29RateAccountingTests}.swift`,
`T/DiscordNIOTransport/HTTPAdapterTests.swift` and
`T/DiscordFoundationTransport/FoundationTransportTests.swift`.

- [ ] **Red** — In `grantExpiresAtHandoff` delay a one-second grant through admission, construction observer,
  body opening, fresh connect, reused channel and upload. Apply 999, 1,000 and 1,001 ms separately at each
  gate. Require `#expect(posts == (milliseconds < 1_000 ? 1 : 0))`. Run
  `check_swift 'AdmissionAuthorityRaceTests|RESTClientTests|MC29RateAccountingTests|HTTPAdapterTests|SharedHTTPConformanceTests|FoundationTransportTests'`.
- [ ] **Recheck the grant.** Test `now < min(waiterDeadline, expiresAt)` on return from the store, after
  `joinIdleTimer` and before handing out the reservation. Recheck in `sendObserved` before constructing a body
  and after all construction hooks. At expiry close any opened stream and finalize a matched `.notSent`
  release once. Return `RateLimitFailure.reservationExpired` for the grant boundary, preserve the earlier
  caller deadline when it wins. Release concurrency without refunding quota. A matching expired unsent release
  must not trip coordinator unavailability. Keep unknown ID, double consumption and expired submitted
  completion distinct.
- [ ] **Fence transport.** Add a sendable `HTTPSubmissionGate<C: Clock>` where `C.Duration == Duration` in
  DiscordTransport with `begin() throws` and a locked single-use state. Carry the minimum new-send cutoff of
  caller, exchange, grant and applicable interaction deadlines. Preserve the separate response/body deadline.
  Add a gate-aware `HTTPTransport.execute(_:context:submission:) async throws -> HTTPResponse` overload with a
  conservative default for existing conformers. That default checks the gate at transfer to the opaque
  adapter, treats the effect as possible thereafter and supplies a context bounded by the earlier cutoff.
  Document the tighter completion deadline for the fallback. Require custom adapters claiming exact
  first-write coverage to implement the overload.
- [ ] **Prove physical handoff.** Call `begin` inside `HTTPWire.begin` on the event loop immediately before
  first head submission, after `completeUpload` and channel validation. Arbitrate cancellation and admission
  through the same gate. In Foundation check immediately before `owner.session.bytes(for:)` after upload
  collection. That is the observable transfer to URLSession. Reject a closed gate before any write, dispose
  the lease/body and settle its promise. Map the positive handoff to `HTTPSubmissionEvidence` without a
  Transport → HTTP import. A joined unsent attempt stays known unsent. Any entered adapter write followed by
  cancellation or missing confirmation stays uncertain.
- [ ] **Separate late observation from permission.** A timely send may finish after grant expiry. Keep its
  matching completion claim until the transport joins. Ignore stale positive quota, never refund or shorten a
  window. For a matched late 429, apply only restrictive information under the pinned scopes, including
  route/alias group, shared or credential/egress global block and applicable invalid count. Use the most
  conservative valid delay from receipt. Fence any uncertain alias group until safe rediscovery. If a required
  restriction cannot be represented, latch shared authority unavailable. Unknown and forged completions never
  change somebody else’s grant.
- [ ] **Test the two coordinators.** In `lateRejectionRestrictsBothCoordinators` submit at 999 ms, deliver a
  complete 429 with five seconds of delay at 1,001 ms, and probe from each coordinator. Require zero matching
  sends until the block ends, an unaffected scope still usable, then recovery. A successfully recorded
  definitive 429 remains a rejection in T05, with no automatic new attempt on the expired grant. An incomplete
  or ambiguous response never justifies replay. Keep the old `reservationExpired` result for stale 200
  learning. Distinguish matched safe cleanup from genuine authority failure in
  `RateLimitCoordinator.complete`.
- [ ] **Green** — Repeat the selector with cancellation on both sides of `begin` and a late response. Prove
  zero late submissions, no leaked bodies, no automatic unsafe retry, later eligible progress and unchanged
  `expiredCompletionCannotLearnOrRefund` behavior. Check both Darwin-specific tests and Linux exclusions
  explicitly.
- [ ] **Commit** `LOCAL-2 Enforce reservation expiry at transport handoff`. Document the adapter contract and
  the limit of Foundation evidence in `Docs/Transport.md` and `G/DiscordNIOTransport/NetworkAdapters`.

### T04 Separate ordered work and reserve callback capacity

**AC-R09 and AC-R02 prerequisite.** Edit
`S/DiscordHTTP/{RateLimitCoordinator,RateLimitStore,SchedulingPolicy,RESTClient,Endpoint,Resources/InteractionEndpoints}.swift`.
Extend `T/DiscordHTTP/{RateLimitTests,AdmissionNotificationTests,RESTClientTests}.swift`,
`T/DiscordNIOTransport/HTTPAdapterTests.swift` and
`T/DiscordFoundationTransport/FoundationTransportTests.swift`. Use `ScopeReview.retry`.

- [ ] **Red** — `parkedMutationDoesNotOwnWire` runs A → non-global 429 with five seconds of delay, queued A2
  on the same key, and B with three seconds remaining. At a wire cap of one require
  `#expect(order == ["A429", "B", "A", "A2"])` and no retry before five seconds. Repeat at two slots and with
  a different major on A’s identity. Run
  `check_swift 'RateLimitTests|AdmissionNotificationTests|RESTClientTests|HTTPAdapterTests|FoundationTransportTests'`.
- [ ] **Split accounting.** Keep `withOrdering` around the whole unsafe retry loop and `QueuePartition` keyed
  by identity, method/route, major and class. Change `eligibleOrderingHead(at:)` to use separate finite
  ordered-operation count and retained-byte bounds, total and per identity. Initially derive these independent
  limits from `maximumQueuedRequests`, `maximumQueuedRequestsPerIdentity`, `maximumQueuedBytes` and
  `maximumQueuedBytesPerIdentity`. Move credits between waiting and held atomically. Bound the nested
  admission ticket separately without charging the same payload twice. Count only active and admitting
  attempts against concurrent wire caps. Preserve FIFO for conflicts, oldest eligible progress for others, and
  one notification timer. A complete 429 goes back through the store’s retry window.
- [ ] **Provide a concrete opt-in composition.** Mark only typed initial callbacks as control traffic with an
  internal descriptor flag. Pass that provenance into the reservation separately from public
  `SchedulingClass.control`, which alone must not consume the reserved initial share. Preserve ordinary
  continuation, follow-up and bot scheduling. Add a validated `SchedulingPolicy` overload with
  `reservedInitialRequests: Int`, default behavior zero through the existing initializer. With a positive
  value, partition the shared store’s active budget between initial and ordinary work, preserving per-identity
  ceilings and all authority checks. Require both shares nonempty. At aggregate one retain fair serialization
  with no isolation claim. Keep bounded coordinator queues per class over the **same** store. Headroom cannot
  override metadata pressure or a genuine block.
- [ ] **Exercise the real pools.** Demonstrate separate initial and ordinary transports under one host budget,
  e.g. NIO 2 + 30 total connections and 1 + 7 per origin within 32/8, separate bounded Foundation owners on
  Darwin. Split HTTP wire slots 2 + 62 within 64. Count idle channels and held response streams. Use held
  ordinary bodies, reused connections and sustained initial traffic. Verify an eligible initial callback
  reaches a peer and an ordinary request still progresses. Saturate both shares and require a precise refusal.
  Keep existing shared transport composition supported without promising spare capacity.
- [ ] **Green** — Repeat with A timing out, cancellation, Close, many parked keys, queue byte exhaustion,
  shared and global delays. Verify FIFO, one active exchange at cap one, no early send,
  `#expect(ordered == 0 && queuedBytes == 0 && sleepers == 0)` and all transport owners joined. Repeat T01–T03
  selectors.
- [ ] **Commit** `LOCAL-2 Bound parked FIFO owners independently of active exchanges`. Update `Docs/HTTP.md`,
  `Docs/Scalability.md` and `G/DiscordHTTP/RateLimitsRetriesAndReuse`. Phase exit requires both sustained
  turnover and protected ordering under actual contention.

## Phase 2 · Keep initial responses available

**Entry** — T01–T04 are green. Use the protected HTTP composition for pressure tests. Keep HTTP inline
responses, ordinary Gateway responses and the one-slot busy path distinct.

### T05 Carry delivery evidence through normal callbacks

**AC-R10.** Edit `S/DiscordHTTP/RESTClient.swift`,
`S/DiscordInteractions/{InteractionResponseSink,InteractionResponder}.swift` and
`S/DiscordBotDSL/{BotServiceAdapter,GatewayInteractionAdapter}.swift`. Extend
`T/DiscordInteractions/{InteractionRESTSinkTests,InteractionEncodingReuseTests,InteractionOperationFailureTests}.swift`
and `T/DiscordBotDSL/{BridgeTests,GatewayBusyResponseTests}.swift`.

- [ ] **Red** — In `localRefusalLeavesPending` set the initial queue-byte cap to zero and submit a valid
  command. Assert `#expect(posts == 0 && state == .pending)` with original `queueFull`, then `.expired` at
  three seconds. Run
  `check_swift 'InteractionRESTSinkTests|InteractionEncodingReuseTests|InteractionOperationFailureTests|BridgeTests|GatewayBusyResponseTests'`.
- [ ] **Bind once.** Introduce `package struct InteractionDeadlines<I: InstantProtocol>` with `initial: I` and
  `token: I` where `I.Duration == Duration`. In the adapter sample transport and response clocks **before**
  reading trusted elapsed age. Reject a missing or negative age. Compute both cutoffs from that single
  observation. Add a deadline-bound overload of `InteractionResponseSink.rest`. Preserve the old entry point
  with the responder’s remaining duration as a ceiling and safe unknown-scope reclamation. Do not start a new
  window inside a queued operation.
- [ ] **Unify encoded delivery.** Add
  `RESTClient.executeCallback(_:deadline:interactionExpiresAt:allowsRetries:evidence:) async throws -> EmptyResponse`
  for validated initial `Endpoint<EmptyResponse>` only. Use `InteractionEndpoints.createValidatedResponse`
  with the exact validated bytes. Supply fresh `HTTPSubmissionEvidence` from each responder claim, including
  an explicit new manual claim after a definite rejection. Keep it through deadline races and join. Use
  `allowsRetries: true` for normal finite completed-429 handling and `false` for busy. Continuations retain
  `ServiceContext` invalidation and token cutoff. Custom sinks without proof keep conservative semantics.
- [ ] **Classify** after the join. Local queue, ordering, metadata or pre-send expiry with proof leaves
  pending only while live. A complete 429 can authorize the existing bounded normal retry. Move `rateRejected`
  back to `possiblySubmitted` on the next handoff. Preserve API 10062 expiry, 40060 uncertainty, other
  definite rejections, owner failures and ambiguous 5xx, timeout, truncated response or cancellation after
  handoff. Never replay an uncertain initial response. A confirmed response cannot regress to pending.
- [ ] **Green** — Repeat the selector with both sinks, held ordering, 429 then cancellation, 429 then
  second-write loss, pre/post-write cancellation, and manual retry after a definitely unsent first call.
  Assert one encoding, exact byte admission, busy attempts ≤ 1, and
  `#expect(state == .indeterminate && fallbackPosts == 0)` on ambiguity.
- [ ] **Commit** `LOCAL-2 Preserve initial response certainty across both REST sinks`. Update
  `Docs/Interactions.md` and `G/DiscordInteractions/RespondingToInteractions` with the decision table.

### T06 Join claimed automatic deferrals

**AC-R11.** Edit `S/DiscordInteractions/{InteractionResponder,InteractionHTTPApplication}.swift`. Extend
`T/DiscordInteractions/{InteractionLifecycleTests,InteractionHTTPApplicationTests}.swift` and
`T/DiscordCommandDSL/ApplicationLifecycleTests.swift`.

- [ ] **Red** — `handlerFinishesAfterDeferralClaim` gates the sink after the timer claims the initial
  response. Let the handler return 42. Before release require `#expect(!wrapperFinished && sinkCalls == 1)`.
  Run `check_swift 'InteractionLifecycleTests|InteractionHTTPApplicationTests|ApplicationLifecycleTests'`. The
  old wrapper cancels delivery and reports 42.
- [ ] **Arbitrate on the responder.** In `performAutoDefer` have the timer child report wake only and the
  operation child return a captured `Result<Value, any Error>`. The parent handles the first result. If
  handling wins before claim, cancel and join the sleeper. If the timer wins, atomically validate and change
  pending to acknowledging through the same actor-isolated claim used by `respond`. No suspension between
  decision and claim. Manual victory suppresses the timer.
- [ ] **Resolve the race.** After claim, join delivery under the original cutoff regardless of handler
  completion. On confirmed delivery return 42 or propagate the handler error. Delivery failure wins over
  synthetic success, preserves the handler failure in diagnostics when both fail and cancels/joins unfinished
  work. Propagate true owner cancellation after cleanup, keeping T05 certainty. Never send a second inline
  response after slot consumption. Keep `CommandApplication`’s rejection of competing auto-defer.
- [ ] **Green** — Repeat with success, handler throw, owner cancellation, ambiguous sink, a manual winner,
  exact timeout and a late timer. Check one callback, correct responder state, zero sleepers and admission
  credits, and no unhandled child error.
- [ ] **Commit** `LOCAL-2 Join automatic deferral once the responder claims delivery`. Update
  `Docs/CommandResponses.md` and `G/DiscordInteractions/RespondingToInteractions`.

### T07 Decouple trusted intake from projection

**AC-R02a.** Edit `S/DiscordClient/{DiscordClient,ClientConfiguration}.swift` and
`S/DiscordGateway/{GatewayProtocol,GatewayShard}.swift`. Create
`S/DiscordClient/OrderedProjectionQueue.swift`. Extend
`T/DiscordClient/{ClientRegressionTests,ClientCacheProjectionTests}.swift` and
`T/DiscordBotDSL/BridgeTests.swift`. This step adds the package-only path selected in T08.

- [ ] **Red** — `trustedOfferDuringPriorProjection` holds event N in the reducer and injects trusted N+1
  followed by a heartbeat and an event on another shard. Assert
  `#expect(privateOffers == 1 && priorComplete == false && publicOrder.isEmpty)` on the held shard before
  release. Run `check_swift 'ClientRegressionTests|ClientCacheProjectionTests|BridgeTests'`. Preserve the
  serial compatibility control.
- [ ] **Split the consumer.** Extend package `setInteractionHandler` with a distinct split mode. Under
  `ingest` supervise one intake and one projection child per opted-in shard. The intake uses the sole
  `nextEvents` consumer, reserves the ordered FIFO entry before private offer and commits it only on
  successful transfer. The projection child drains committed entries in arrival order, awaits `project`, then
  publishes one public copy. Close and join both on failure or shutdown. Preserve socket receipt age and
  duplicate filtering. No user callback, REST operation or per-frame task on the control reader.
- [ ] **Carry progress safely.** For each run and shard issue monotonically increasing `UInt64` ordinals with
  checked overflow. Add package-only `GatewayEvent` metadata for the private copy with required predecessor
  and a sendable read of completed ordinal and current generation validity. Advance only after ordered
  projection and public publication. Never use the Discord sequence as a cross-session watermark. Strip the
  capability from public copies. No synthetic event, replay or public hub can exercise the private receiver.
  Invalidate outstanding admission on run failure. T11 connects early socket retirement.
- [ ] **Preserve receipt-time readiness.** In `S/DiscordGateway/GatewayShard.swift` capture whether the socket
  was already ready at frame receipt, before a lease wait. Pass this fact through the private queued event.
  Under the new policy, higher-sequence dispatches received before READY or RESUMED are projection-only.
  Record `recoveryAgeUnknown` for such interactions. Never infer remaining callback time from the new socket’s
  receipt alone. No handler, busy reply or later re-offer is permitted for them. Keep duplicate sequence
  filtering and legacy behavior unchanged. In `preResumeInteractionIsProjectionOnly` hold projection across
  RESUMED and prove zero private effects, one ordered public event and normal response to the next live
  command.
- [ ] **Bound the transfer.** Use at most the shard’s configured event and byte bounds again for the ordered
  queue, including the active item and any drained batch. Debit that additional allocation in
  `ClientResourceBudget.reserve/resize` only in split mode, checking overflow before starting. Drain one event
  at a time or reserve an entire batch before taking it. A failed transfer terminates continuity, clears
  reserved entries and closes waiters. Do not silently drop a projected event.
- [ ] **Green** — Repeat the selector with earlier projection gated past three seconds plus one nanosecond.
  Verify private progress before release, independent control and second-shard progress, ordered public
  delivery exactly once after release, Stop during both waits, zero retained bytes and unchanged non-opted
  ordering.
- [ ] **Commit** `LOCAL-2 Separate trusted intake from ordered projection`. Update `Docs/Client.md` and
  `G/DiscordClient/SupervisedClient` with the extra budget and explicit dependency direction.

### T08 Admit only live ordered work

**AC-R02b.** Add `S/DiscordBotDSL/GatewayInteractionDeadlinePolicy.swift`. Edit
`S/DiscordBotDSL/{GatewayInteractionAdapter,BotServiceAdapter,BotRuntime,BotFailureDiagnostic}.swift`,
`S/DiscordGateway/EventHandlers.swift`,
`S/DiscordInteractions/{InteractionContext,InteractionResponder}.swift`,
`S/DiscordCommands/CommandRouter.swift` and `S/DiscordCommandDSL/{CommandPolicies,CommandHandlers}.swift`.
Create `T/DiscordBotDSL/GatewayDeadlineTests.swift`. Extend
`T/DiscordBotDSL/{GatewayBusyResponseTests,RecoveryTests,MC29GatewayTimingTests}.swift`,
`T/DiscordGateway/EventHandlerOverloadTests.swift`, `T/DiscordCommands/CommandRouterTests.swift` and
`T/DiscordCommandDSL/PolicyTests.swift`.

- [ ] **Red** — Recreate `RuntimeReview` in `fifthCommandWithFourDeferredOwners`. Hold four **confirmed**
  defers in cleanup. Use four local slots, eight shared permits and 16 waiters. In
  `heldProjectionRefusesBeforeRoute` block the previous reducer. Legacy queue can enter late, legacy busy
  handles the fifth but waits behind projection. New policy requires
  `#expect(normalPosts == 4 && privateBusy == 1 && fifthRouteEntries == 0)` in the first case and one timely
  refusal with zero handler entries in the second. Run
  `check_swift 'GatewayDeadlineTests|GatewayBusyResponseTests|RecoveryTests|MC29GatewayTimingTests|EventHandlerOverloadTests|CommandRouterTests|CommandPolicyTests'`.
- [ ] **Expose a separate choice.** Add
  `GatewayInteractionDeadlinePolicy.init(maximumInitialHandlers:observer:) throws` with a positive `Int` up to
  the configured local handler limit, and optional prompt
  `@Sendable (GatewayInteractionDeadlineOutcome) -> Void`. Mirror the `serializesPerShard:overloadPolicy:`
  adapter initializer with `deadlinePolicy:` instead. Keep old overloads and `.queue` and `.busy` untouched.
  Select T07 only here. Provide closed reason and delivery fields so a projection delay followed by successful
  refusal records both facts.
- [ ] **Decide exactly once.** Validate provenance, age, application, route key, and typed shape, including
  menu targets. If expired record `expiredBeforeExecution` and do nothing. If a predecessor is incomplete,
  shard is serially occupied, or local, shared or router capacity is unavailable, use the dedicated existing
  single refusal slot with zero waiters for supported slash, user and message commands. Reuse the fixed
  ephemeral mentions-disabled busy message. A full refusal slot or unsupported interaction yields a counted
  unserved outcome. Never synthesize a command reply for autocomplete, modal, unknown type, malformed or
  foreign input. Keep unauthorized and untrusted data away from business logic.
- [ ] **Hold the right ownership.** Reserve an initial ticket, bounded application task and retained bytes,
  shard ordering, FIFO-aware shared permit and router admission before normal execution. Use a package-only
  router reservation consumed once by `routeOwned` to prevent a check-then-admit race. Unwind partial grants
  in reverse. On confirmed acknowledgement release the initial ticket exactly once via an internal responder
  notification. Transition the same task to post-response accounting. Keep the application, policy, shared and
  ordering reservations until cleanup completes. A handler returning without confirmation releases its
  remaining ticket at exit. Refusal bypasses only normal handler capacity. It still uses callback, rate and
  transport limits.
- [ ] **Fence effects.** Add package `InteractionContext.checkExecutionAdmission() async throws` for opted-in
  contexts. Check after preparation, policy/concurrency waits and middleware, at the single-use terminal
  continuation and immediately before each typed or manual handler. Re-read generation, cancellation and
  monotonic time after suspension. Reject a pending call at ≥ 3 seconds and a continuation at ≥ 900 seconds. A
  confirmed typed defer allows its intended work. Preserve existing visibility, validation, authorization,
  rejection and mutation ordering. Never inject a generic defer, replay an ambiguous effect, or cancel an
  already-started mutation just because the initial window passed.
- [ ] **Green** — Repeat the selector with a sixth command while refusal is held and a seventh after release,
  shared exhaustion with spare local slots, router exhaustion, same-shard serial versus concurrent, blocked
  autocomplete cleanup, and both admission limits. Hold authorization or middleware to −1 ns, equality and +1
  ns around cutoff. Assert no expired effects, no stale-state use, one completion per ticket and complete
  Stop. Combine ordinary pool pressure, full metadata, exhausted callback slots and delayed projection
  pairwise and all together. Require the exact first blocking reason and wire result, with no duplicate
  response after uncertainty.
- [ ] **Commit** `LOCAL-2 Add deadline-aware trusted interaction admission`. Update
  `Docs/{BotApplications,CommandDSL,CommandPolicies}.md`,
  `S/DiscordBotDSL/DiscordBotDSL.docc/HostingModules.md` and `G/DiscordBotDSL/InvocationRecovery`. In
  `Examples/DSLBot/Sources/DSLBot/DSLBot.swift` and
  `Sources/DiscordKit/DiscordKit.docc/Resources/Examples/DSLBot.swift.txt` show one shared rate authority, one
  stable opaque identity per interaction token for both clients, separate bounded initial capacity, and
  explicit policy selection. Keep the demo offline.

### T09 Distinguish queue continuity failures

**AC-Q02.** Edit `S/DiscordClient/DiscordClient.swift`,
`S/DiscordBotDSL/{GatewayInteractionAdapter,BotFailureDiagnostic}.swift` and
`S/DiscordGateway/{EventHub,GatewayShard}.swift` only where classification is lost. Extend
`T/DiscordClient/ClientRegressionTests.swift`, `T/DiscordGateway/{EventHubTests,GatewayConsumerTests}.swift`,
`T/DiscordBotDSL/DiagnosticTests.swift` and `T/DiscordNIOTransport/WebSocketAdapterTests.swift`.

- [ ] **Characterize** `continuityFailureKeepsItsStage` using replay bursts at count and byte limits and one
  beyond. Exercise NIO 8 messages/1 MiB, raw 128 events/4 MiB, T07 transfer, private hub and public
  resynchronization independently. Hold the reducer. Run
  `check_swift 'ClientRegressionTests|EventHubTests|GatewayConsumerTests|DiagnosticTests|WebSocketAdapterTests'`.
- [ ] **Repair** the single catch that currently maps private publication failure to `invalidPayload`. Retain
  `GatewayEventDeliveryFailure.resynchronizationRequired` and a distinct fixed stage for transfer overflow,
  projection, invalid input and wire failure. Preserve terminal raw overflow and recoverable wire policy. A
  continuity break admits no further work on that owner. Keep existing bounds until measurements justify an
  independent change.
- [ ] **Verify and commit** `LOCAL-2 Preserve the failing stage on continuity loss`. Repeat the selector,
  require `#expect(replayedEffects == 0 && retainedBytes == 0)` after join, and document the categories in
  `Docs/{Client,Gateway}.md`. Exit with T05–T09 plus T02’s full-runtime pair passing.

## Phase 3 · Own the connection and the generation

**Entry** — T03 first-write gate, T07 intake and T08 admission exist. Preserve the pinned NIO revision and the
existing finite retry and Identify policies. R03’s selection mismatch was reproduced. A real Internet outage
was not.

### T10 Bind cancellation to the selected channel

**AC-R03.** Edit `S/DiscordNIOTransport/{TLSPolicy,NIOWebSocketTransport,NIOHTTPTransport}.swift`. Extend
`T/DiscordNIOTransport/{ConnectionAttemptTests,WebSocketAdapterTests,HTTPAdapterTests}.swift`. Use `NIORace`’s
two embedded candidates, held connects and 250 ms stagger. No DNS or public sockets.

- [ ] **Red** — `selectedChannelOwnsCancellation` starts A, starts B, then chooses A or B. Drain scheduled
  work after cancellation. Assert `#expect(!winner.isActive && winnerCloseCompleted && loserClosed)` for both
  orders. Run `check_swift 'ConnectionAttemptTests|WebSocketAdapterTests|HTTPAdapterTests'`.
- [ ] **Own each candidate.** Replace the single last-installed slot in `NIOConnectionAttempt` with locked
  live candidate identities, terminal cancellation and `select(_ channel: any Channel) throws`. Register
  before initialization suspends, forget closed candidates, latch cancellation before selection, reject a
  stale selection and close late arrivals. After selection target only the selected live channel. Ensure
  existing idle-wire reuse explicitly selects that channel. Schedule native close once per owned channel on
  its event loop. Release registrations without a channel/attempt retain cycle.
- [ ] **Use the connector result.** Have the pinned typed connect initializer return the matching `HTTPWire`
  or candidate-local upgrade completion bound to its channel. Remove the shared HTTP result box and global
  upgrade promise. Write the handshake only on the winner. A losing observer can fail only its own promise.
  Close the selected wire before joining `closeFuture`, complete pending reads and body cleanup, then release
  the logical lease. Distinguish a failed/inactive peer (`NIOAdapterFailure.connectionFailed`) from explicit
  transport-owner `TransportFailure.closed`. Preserve T03 certainty.
- [ ] **Green** — Repeat the selector for loser failure before upgrade, both failures, cancellation before
  first install, between installs, between selection and upgrade, after upgrade, idle receive, pending HTTP
  upload, idle reuse, repeated close and Stop without peer assistance. Preserve
  `cancellationSchedulesOneClose`. Require one settled completion, no unjoined event-loop tasks, pending reads
  or active pool slots and no stale wire returned.
- [ ] **Commit** `LOCAL-2 Tie NIO cancellation and upgrade to the winning dial`. Update
  `G/DiscordNIOTransport/NetworkAdapters` and `Docs/Transport.md`. Keep the connector’s private test API out
  of runtime source.

### T10b Prove HTTP ingress transfer

**AC-Q03.** Inspect `S/DiscordTransport/Lifecycle.swift` and `S/DiscordNIOTransport/NIOHTTPIngress.swift`.
Extend `T/DiscordNIOTransport/IngressAdapterTests.swift`.

- [ ] **Characterize** `cancelBetweenAcceptAndReturn` with an injected gate after dequeue, at registry handoff
  and before the outer deadline race returns. Race caller cancel, exact deadline, concurrent accept and
  listener Close. Run `check_swift 'IngressAdapterTests|TransportContractTests'`. Require
  `#expect(deliveredResponder != orphanFreePeerClosure)` where the two outcomes are exclusive at transfer.
- [ ] **If a responder escapes cleanup**, return the pending `NIOIngressAccepted` from `context.run` while
  still registry-owned. Check caller cancellation and inclusive deadline before the final synchronous
  `registry.handoff` and return with no intervening throwing or suspending work. A lost transfer closes the
  responder and joins socket closure. Keep successful caller-owned exchanges alive through listener close.
- [ ] **Verify and commit** `LOCAL-2 Specify cancellation at HTTP accept ownership transfer`. Repeat both race
  orders, check handler/body/registry counts, explicit caller close and repeated listener close. Update
  `G/DiscordNIOTransport/ServerAndDatagramIO` only for the proven contract.

### T11 Retire readiness on the first terminal signal

**AC-R04.** Edit
`S/DiscordGateway/{GatewayShard,GatewayProtocol,GatewayRequests,GatewayReconnectBudgetPolicy}.swift` and
`S/DiscordClient/DiscordClient.swift`. Extend
`T/DiscordGateway/{GatewayReconnectBudgetTests,GatewayRuntimeTests,GatewayRequestTests}.swift`,
`T/DiscordClient/ClientRegressionTests.swift` and T08’s suite.

- [ ] **Red** — `retirementPrecedesCloseAndJoin` inserts a partial correlated request and opcode 7. Hold
  peer-code inspection, reconnect close and a sibling receive independently. Before opening each gate require
  `#expect(!clientReady && pendingRequests == 0 && newApplicationFrames == 0)`, a disconnected waiter with
  bounded partial events and no new trusted business entry. Run
  `check_swift 'GatewayReconnectBudgetTests|GatewayRuntimeTests|GatewayRequestTests|ClientRegressionTests|GatewayDeadlineTests'`.
- [ ] **Retire synchronously.** Add actor-isolated `retire(generation: UInt64, at: C.Instant)`, idempotent for
  exactly the current attempt. Freeze `GatewayRecoveryHealth` once at the first terminal receive, heartbeat,
  failed authentication, lost ownership, cancellation or Stop signal. Successful finite authentication is not
  terminal. Apply `.reconnect` once for recovery or `.drain` for Stop. Invalidate T07’s admission observation,
  disconnect registrations with partial evidence, close heartbeat accounting and wake local waiters before
  querying the peer or joining children.
- [ ] **Unblock cleanup.** Call retirement from the failing control child and outer ownership path before
  task-group exit. Cancel siblings and initiate the single appropriate physical close while any stuck reader
  can still unblock. Preserve the peer close disposition and original failure separately from cleanup errors.
  Remove the later duplicate phase transition. Do not let cleanup time earn healthy-session credit. Do not
  start a new generation until the old transport and control children join.
- [ ] **Fence reentrancy.** Check running, active generation and retirement in `fence` before and after
  awaits. Repeat the application-ready check after coordinator admission and just before `socket.send`. Late
  frames and old callbacks cannot publish READY or reactivate a retired generation. Preserve already-submitted
  uncertainty and terminal evidence. `DiscordClient.snapshot()` must derive readiness from the current live
  owners, including a generation change while collecting multiple shards.
- [ ] **Green and commit** `LOCAL-2 Withdraw shard readiness before transport cleanup`. Repeat the selector
  for heartbeat loss, opcode 9, fatal close, held authentication, Stop during close, concurrent Stop and a
  healthy recovery episode. Verify no second close, replay or late-generation effects. Update
  `Docs/Gateway.md` and `G/DiscordGateway/{GatewayLifecycle,GatewayReconnectBudgets}`.

### T12 Serialize lease publication

**AC-R05.** Edit `S/DiscordGateway/GatewayShard.swift` and the contract in
`S/DiscordTransport/ShardOwnership.swift`. Extend
`T/DiscordGateway/{LeaseReceiptControlTests,GatewayReconnectBudgetTests}.swift` and
`T/DiscordTransport/ShardOwnershipTests.swift`. Use `GatewayReview` and `SteadyReview`.

- [ ] **Red** — `renewalCommittedBeforeTicketDelivered` wraps the real store, installs N+1 and holds its
  return. Inject a frame, scheduled heartbeat and application write. Expect no send under N and
  `#expect(deliveredOnce && !falseOwnershipLoss)` after delivery. Run
  `check_swift 'LeaseReceiptControlTests|GatewayReconnectBudgetTests|ShardOwnershipTests'`.
- [ ] **Publish in progress first.** Give `ownershipLoop` a single shared renewal result indexed by old ticket
  and run, visible before `renew` suspends. Calculate the next renewal from the earlier of the configured
  half-life and half the actual issued remaining duration. Use the same injected clock domain. Bound the
  operation by the old ticket’s actual expiry, including a capped external lease. Let validation already in
  flight recheck a changed ticket or join its matching renewal, then revalidate the installed replacement.
  Never suppress a stale result unrelated to that renewal. Canceling one waiter cannot cancel the run’s
  renewal.
- [ ] **Resolve ownership.** Check shard, owner, strictly newer generation, live expiry and external
  validation before admitting work. On timeout or authority failure retire immediately, wake waiters, cancel
  and join renewal. If a replacement committed, capture the returned ticket even when Stop wins and `release`
  it once from cancellation-safe cleanup. Specify that a store must return a committed ticket or compensate
  internally on cancellation. Unknown remote commit remains a visible failed release until reconciliation or
  expiry. Never release somebody else’s replacement.
- [ ] **Green and commit** `LOCAL-2 Serialize renewal and validation across ticket replacement`. Repeat for
  real revocation, unavailable store, old validation returning late, expiry at equality, Stop before/after
  commitment and release error. Require zero local tickets/sleepers on successful cleanup. Run four
  direct-store virtual weeks, one staggered and three coincident, each 20,160 ticks. Document the injected
  lease contract in `Docs/{Transport,Gateway}.md`.

### T13 Preserve valid Resume state and measure readiness

**AC-R06 and AC-Q01.** Edit `S/DiscordGateway/{GatewayShard,GatewayProtocol,GatewayStartup}.swift` and
`T/DiscordGateway/{GatewayRuntimeTests,GatewayStartupTests,GatewayReconnectBudgetTests}.swift`. Keep startup
accounting authoritative.

- [ ] **Red** — `failedDialRetainsResume` supplies one Identify, zero refill, READY, last sequence,
  disconnect, two failed dials and a successful connection. Require
  `#expect(opcodes == [2, 6] && identifyRemaining == 0 && lastSequencePreserved)` with all replacements
  targeting the validated Resume URL. Run
  `check_swift 'GatewayRuntimeTests|GatewayStartupTests|GatewayReconnectBudgetTests'`.
- [ ] **Split the failure paths.** In `connectionLoop` distinguish no socket, established generic connection
  and resumable session connection. Preserve the validated session ID, sequence and Resume URL on pre-socket
  failure. Apply the existing established-connection rules, non-resumable opcode 9 and codes 4007/4009. Honor
  fatal codes, Stop, retry caps and jitter. A real new Identify goes through `reserveIdentify`. No retry or
  session material is logged.
- [ ] **Characterize** `ackOnlyIdentifyIsObservable`. Supply 180 heartbeat ACKs without READY. Keep
  `.identifying` on generation 1, then accept READY. Repeat for Resume and a quiet ready shard. Expose
  `awaitingReadyFor: Duration?` from the successful Identify/Resume write on `GatewayShardSnapshot`, clear it
  on READY, RESUMED or retirement. Add `isReadinessDelayed(after: Duration) -> Bool` for caller-selected
  positive alert thresholds. Handle READY racing send confirmation. No timeout-driven Identify loop.
- [ ] **Green and commit** `LOCAL-2 Retain Resume across failed dials and report readiness age`. Repeat the
  selector with direct reconnect, true invalidation, exhausted retries and cancellation during backoff. Update
  `G/DiscordGateway/GatewayLifecycle` and `Docs/Gateway.md` with distinguishable waiting, ready and degraded
  observations.

### T14 Release only proven-unsent correlation keys

**AC-R12.** Edit `S/DiscordGateway/{GatewayRequests,GatewayShard}.swift` and
`T/DiscordGateway/{GatewayRequestTests,GatewayCommandTests}.swift`. Cover both `request` and raw `send`.

- [ ] **Red** — `unsentNonceIsReusable` sets `maximumRequestKeys = 2`, rejects two full-member requests
  without intent and then performs one valid targeted request. Require
  `#expect(sentMemberCommands == 1 && pending == 0 && retired == 1)`. Run
  `check_swift 'GatewayRequestTests|GatewayCommandTests'`.
- [ ] **Bind the key to the write.** Reserve nonce or all guild/family keys before a possible response. Add a
  `reserved` or `submitted` state per operation. Pass the operation ID through `sendCommand` to the final
  synchronous pre-write point after intent, routing, coordinator, generation, caller cancellation and
  rolling-cap checks. Mark submitted immediately before calling the socket. Raw `fenceUncorrelated` must
  reserve without prematurely retiring. Ignore pre-submission events for correlation, preserve raw publication
  and allow an immediate reply during send.
- [ ] **Dispose once.** Release reserved keys on definite preflight denial or cancellation. Retire submitted
  member nonces on every outcome. Keep nonce-less ambiguous scopes poisoned through socket retirement and free
  successful unambiguous scopes under the existing rule. Reset on generation change. Expose reserved, pending,
  retired and poisoned counts separately without identifiers.
- [ ] **Green and commit** `LOCAL-2 Retire Gateway request keys only after submission becomes possible`.
  Repeat for wrong shard, local rate denial, cancellation before and after handoff, partial timeout, duplicate
  late reply, nonce-less multi-guild requests, raw sends, capacity equality and replacement. Verify the
  default 4,096-key limit still protects transmitted keys. Update `Docs/Gateway.md` and
  `G/DiscordGateway/GatewayCommandsAndRequests`. Repeat all phase 3 suites including T08’s retirement case.

## Phase 4 · Make read freshness explicit

**Entry** — Working response and shutdown boundaries. Keep read sharing and caching optional. Preserve global
refresh generation fences and ordinary fatal-owner behavior.

### T15 Keep supersession local to the invocation

**AC-R07.** Edit `S/DiscordHTTP/{RequestCoalescer,RESTClient,ReadCache}.swift` and
`S/DiscordBotDSL/{GatewayInteractionAdapter,BotFailureDiagnostic}.swift`. Extend
`T/DiscordHTTP/{ReadReuseTests,ReadSafetyTests}.swift` and
`T/DiscordBotDSL/{RecoveryTests,LifecycleTests,DiagnosticTests}.swift`. Use `RateReview` and `RuntimeReview`.

- [ ] **Red** — In `messageDeleteDoesNotCancelCurrentUser` hold a coalesced current-user GET after
  acknowledgement, join a second subscriber, then complete an unrelated message DELETE. Assert
  `#expect(readSuccesses == 2 && deletes == 1 && runtimeRunning)` and a successful next command on the same
  generation. Run `check_swift 'ReadReuseTests|ReadSafetyTests|RecoveryTests|LifecycleTests|DiagnosticTests'`.
- [ ] **Match dependencies.** Add overloads `RequestCoalescer.run(key:tags:operation:) async throws -> Data`
  and `invalidate(identity:tags:) async` using `Set<String>` and existing operation type. Preserve old methods
  as unscoped delegates. Forward `ReadPolicy.tags` from REST to both cache and flights. Empty invalidation
  means every flight in that identity. Unknown dependencies are conservatively affected. For known tags
  intersect sets. For same-key subscribers union bounded dependencies, falling back to unknown above the
  existing 128-tag/65,536-byte limits. Avoid publishing a cache entry with weaker dependencies than the read
  it represents.
- [ ] **Mark before cancelling.** Record the superseded flight generation and terminal
  `HTTPReadFailure.superseded` before cancelling the shared operation. Freeze membership, detach affected
  waiters once, join the old task and charge its capacity until completion. A new read cannot join it, accept
  its stale bytes or lose its own entry to a late finish. Keep cache invalidation’s revision-before-insertion
  fence, including operations completing between the two actors. Ensure no superseded success is inserted
  after invalidation returns.
- [ ] **Route outcomes.** Translate only explicit supersession to a fixed invocation-local diagnostic under
  `.continueInvocations`. Preserve true subscriber cancellation, final waiter cancellation, explicit coalescer
  Close, real owner loss and `.failFast`. Do not suppress arbitrary `CancellationError` in `BotRuntime`. Never
  retry the mutation.
- [ ] **Green and commit** `LOCAL-2 Separate tagged read supersession from owner cancellation`. Repeat with
  same/disjoint tags and identities, broad invalidation, cancellation raced with supersession, late
  cooperative and held completions, and shutdown. Require
  `#expect(superseded == 2 && !callerCancelled && flights == 0 && waiters == 0)` for the intersecting case.
  Update `G/DiscordHTTP/RateLimitsRetriesAndReuse` and `G/DiscordBotDSL/InvocationRecovery`.

### T16 Bound sparse snapshot freshness

**AC-R13.** Edit `S/DiscordCache/{EntityCache,CacheValues}.swift` and
`T/DiscordCache/{DiscordCacheTests,EntityCacheScalingTests}.swift`. Extend
`T/DiscordClient/ClientCacheProjectionTests.swift`. Use `ScopeReview`.

- [ ] **Red** — `sparseTopicCannotRenewName` caches a complete name at t=0 with a 30-second TTL. Apply a topic
  patch at 29 seconds. Request the name and completeness at 31 seconds. Repeat with 100 patches at 29-second
  intervals and a final read at 2,902 seconds. Assert `#expect(loads == 1 && returnedName == refreshedName)`,
  matching the no-patch control. Run
  `check_swift 'DiscordCacheTests|EntityCacheScalingTests|ClientCacheProjectionTests'`.
- [ ] **Clamp the existing entry.** In `apply` capture the prior entry after pruning and order validation,
  before removal. Where `merge` preserves a previous available snapshot’s fields, presence metadata or
  completeness, use `min(previous.deadline, now.advanced(by: ttl))`. A full replacement earns its own
  deadline. An expired previous snapshot cannot confer completeness. Preserve explicit null, redaction,
  deletions, unavailable state, stale sequence rejection, LRU/byte accounting and the existing conservative
  revision fence. Cached state grants no current permission.
- [ ] **Green and commit** `LOCAL-2 Bound inherited entity freshness by its oldest observation`. Test 29.999
  seconds, equality, shorter TTL, complete renewal, zero TTL, sparse first observation, fresh READY, Resume,
  deletion during load and isolated scopes. Require no unexpected loads for fresh controls, one joined refresh
  for concurrent misses and bounded indices. Update `G/DiscordCache/ScopedEntityState` and `Docs/Client.md`.
  Record any measured hit-rate change before considering per-field clocks.

### T17 Invalidate the webhook cascade

**AC-R14.** Edit `S/DiscordHTTP/Resources/{GuildEndpoints,WebhookEndpoints}.swift` and
`T/DiscordHTTP/{GuildEndpointTests,WebhookIntegrationTests,ReadSafetyTests}.swift`. Use `CacheReview` and
T15’s tagged flights.

- [ ] **Red** — `integrationDeleteInvalidatesWebhookCatalog` primes one webhook for 30 seconds, receives
  DELETE 204, advances two seconds and loads again. Assert `#expect(second.isEmpty && exchanges == 3)` versus
  the old cached one-element result after two exchanges. Run
  `check_swift 'GuildEndpointTests|WebhookIntegrationTests|ReadSafetyTests'`.
- [ ] **Target the mutation.** Share the existing module-local `webhook-catalog` tag set. Thread
  `additionalInvalidations: Set<String> = []` through `guildEmpty` and `guildMutation`, union with `guildTags`
  for `deleteIntegration` only. Keep credentials and unrelated identities isolated. Use the existing success
  invalidation path for both completed entries and in-flight work.
- [ ] **Green and commit** `LOCAL-2 Invalidate scoped webhook reads after integration deletion`. Table-test
  deletion against `WebhookEndpoints.guild`, `channel` and `get`, success with an in-flight old list, no
  cache, another identity, an unrelated user GET, a webhook mutation, an ordinary guild-only mutation and an
  explicit failed delete. Preserve uncertain mutation semantics and no replay. Update
  `Docs/{Guilds,WebhooksInteractionsVoice}.md`. Phase exit proves local invalidation independently of provider
  cascade timing.

## Phase 5 · Keep voice sessions usable

**Entry** — T10–T12 establish connection and ownership patterns. Reuse `VoiceReview` and `OptionalReview` with
injected media authorization, synthetic frames and scripted control/UDP peers. Preserve Voice → injected
command sender and DAVE → Voice. No codec, crypto primitive or provider substitution.

### T18 Release the failed guild owner

**AC-R15.** Edit `S/DiscordVoice/VoiceManager.swift` and `T/DiscordVoice/VoiceManagerTests.swift`.

- [ ] **Red** — `failedSessionFreesGuildBeforeStop` admits guild A with `maximumGuilds: 1`. Gate its run
  failure independently of installation and observe before Stop. Assert
  `#expect(retainedGuildCount == 0 && retainedOperationCount == 0 && generationA == nil)` and successful B
  admission. Run `check_swift 'VoiceManagerTests|VoiceRendezvousTests'`.
- [ ] **Retire the right owner.** In `sessionFinished(guildID:generation:connectionGeneration:failed:)` count
  completion once, compare routing and credential generations and inspect closing state. For a current
  terminal return synchronously mark closing and reserve the shared `beginClose` task. Return from the
  finishing child without joining itself. Route teardown, physical stop, waiter failure, optional main-Gateway
  leave and removal through the one close owner. Ensure its join order cannot cycle with the initial `install`
  operation. Release credentials and admission even if leave fails. Surface that failure without reissuing a
  leave.
- [ ] **Green and commit** `LOCAL-2 Retire the finished voice guild generation`. Race immediate failure at
  install, explicit leave, server departure, move, replacement under the same routing generation, sender error
  and Stop. Require one effective cleanup, at most one applicable leave, no stale leave or removal of a
  replacement and slot reuse after join. Update `Docs/VoiceSessions.md` and
  `G/DiscordVoice/SessionsAndRendezvous`. Keep the consumer’s explicit leave path a separate acceptance check.

### T19 Publish usable media and preserve intent

**AC-R16.** Edit `S/DiscordVoice/{VoiceSession,VoiceStateMachine,VoiceMediaPipeline}.swift` and
`T/DiscordVoice/{VoiceSessionTests,VoiceStateMachineTests}.swift`.

- [ ] **Red** — `readyAfterSpeakingAndAuthorization` holds the first opcode 5 write. Require
  `#expect(!ready && pipeline == nil && speakingWrites == [1])`. Premature `play` must fail without closing.
  In `offSurvivesMembershipAndResume` send off then reauthorize. Require
  `#expect(!sendingAllowed && !reenabledWithoutIntent)`, with no unsolicited 1 after `[1, 0]`. Run
  `check_swift 'VoiceSessionTests|VoiceStateMachineTests|VoiceMediaPipelineTests'`.
- [ ] **Commit readiness last.** Store desired Speaking separately from socket-confirmed Speaking,
  authorization epoch and actual send permission. Preserve the initial on intent of encoded-pipeline clients.
  Reserve a single Speaking writer for `authorizeIfAvailable`, `setSpeaking` and `play`. Capture the exact
  socket, pipeline and epoch before suspension. Revoke prior sending on suspension of authority. Validate the
  candidate reducer without publishing it. Finish required signaling, check current intent, set both media
  gates, then merge only the authorized phase with `acceptAuthorization(from:)`. Preserve live heartbeat and
  sequence state.
- [ ] **Guard old references.** Require the same generation on every gate change, including retained pipeline
  references. Invalidate older work before any close or replacement. Apply queued early controls in order
  before first readiness. An explicit off keeps receive available and outbound closed through membership
  change and Resume. Only a new explicit on or intentional play may start another talkspurt. Reserve playback
  before spawning work. Return `.unavailable` on premature admission and `.concurrentPlayback` on overlap
  without disposing a healthy session.
- [ ] **Green and commit** `LOCAL-2 Publish media readiness after signaling and preserve Speaking intent`.
  Repeat with write failure, Stop, off during renewal, delayed obsolete completion and intentional restart.
  Require five protected termination-silence frames and no competing write. Update `Docs/VoiceSessions.md` and
  `G/DiscordVoice/SessionsAndRendezvous`.

### T19b Bound later authorization waits

**AC-Q04.** Inspect `S/DiscordDAVE/{DAVEProtocolSession,VoiceSessionDAVE,DAVESignaling}.swift` and
`S/DiscordVoice/VoiceSession.swift`. Extend `T/DiscordDAVE/VoiceSessionDAVETests.swift` and
`T/DiscordVoice/VoiceSessionTests.swift`.

- [ ] **Characterize** `terminalReauthorizationWithHealthyHeartbeats`. Start usable media, trigger
  self-disconnect and keep ACKs coming without another membership event or playback. Contrast temporary
  `.mediaUnavailable`, a closed backend, unknown failure and caller cancellation. Require
  `#expect(!outboundEnabled && (terminated || reestablishedWithinBudget))`. Run
  `check_swift 'VoiceSessionDAVETests|DAVEProtocolSessionTests|VoiceSessionTests'`.
- [ ] **If terminal errors are swallowed**, define Voice’s `VoiceAuthorizationFailure: Error` with
  `var isPending: Bool { get }`. Conform `DAVESessionError` in DiscordDAVE for `.mediaUnavailable` alone.
  Propagate terminal and cancellation outcomes. Specify migration for custom backends. If pending can persist
  after startup, arm one joined deadline for that uninterrupted authorization epoch using `handshakeTimeout`,
  default 30 seconds. Neither ACK nor repeated pending extends it. Gate media throughout. Disarm on success,
  stop or replacement. Ignore obsolete expiries.
- [ ] **Verify and commit** `LOCAL-2 Distinguish pending and terminal voice reauthorization`. Repeat with
  timely recovery, indefinite pending, late success and stale timeout. Require zero owned sleepers after
  termination. Update `Docs/{DAVE,VoiceSessions}.md` with the observed backend contract and include public
  changes in T26.

### T20 Keep control reads moving during discovery

**AC-R17.** Edit `S/DiscordVoice/{VoiceSession,VoiceStateMachine}.swift`. Add
`S/DiscordVoice/VoiceControlQueue.swift`. Extend
`T/DiscordVoice/{VoiceSessionTests,VoiceStateMachineTests,VoiceGatewayTests}.swift`.

- [ ] **Red** — `timelyACKDuringDiscovery` holds UDP discovery across two one-second heartbeat deadlines while
  the peer immediately replies. Require `#expect(acksProcessed >= 2 && attempts == 1)`. In
  `freshIdentifyClearsPartialUDP` omit an ACK and then provide a new Ready with another SSRC. Require no
  `invalidTransition`. Run `check_swift 'VoiceSessionTests|VoiceStateMachineTests|VoiceGatewayTests'`.
- [ ] **Separate intake and effects.** Under `attempt` keep exactly one socket reader and one joined FIFO
  worker applying dependent transitions. Permit validated heartbeat ACK handling while the worker awaits
  setup. Bound queued controls including the active frame by 32 entries and four times `maximumFrameBytes`
  with checked arithmetic. Fail visibly on overflow. Validate nonce and sequence once, respect UInt16 wrap,
  and track the contiguous applied prefix for `seq_ack`. A bypassed ACK cannot advance past unprocessed
  dependent frames or rewind a later sequence.
- [ ] **Reset by transition.** Fence the datagram factory, discovery request, receive, peer validation, local
  binding and Select Protocol by attempt. On retry before protocol selection cancel, close and join partial
  UDP work, clear datagram, peer, SSRC, discovery flags, pending controls and attempted bindings, and reset
  the waiting reader before fresh Identify. Defer irreversible backend binding until current. Preserve the
  established post-selection/pre-description rejoin rule. Genuine Resume keeps its sole UDP reader, pipeline
  and packet history. Maintain Media Sink Wants admission only on the appropriate validated attempt.
- [ ] **Green and commit** `LOCAL-2 Process voice ACKs during bounded UDP discovery`. Hold every stage, test
  missing/late ACK, wrong peer, Stop, overflow, repeated retries and true Resume. Verify one reader, ordered
  applied controls and zero retained sockets after close. Replace read-count proxies with explicit effect
  barriers. Update `Docs/VoiceSessions.md` and `G/DiscordVoice/SessionsAndRendezvous`.

### T21 Preserve media time across silence

**AC-R18.** Edit `S/DiscordVoice/VoiceMediaPipeline.swift` and
`T/DiscordVoice/{VoiceMediaPipelineTests,VoiceSessionTests}.swift`. Keep receive reordering and genuine
late-packet rejection intact.

- [ ] **Red** — `sameSourcePlaysAfterIdle` pairs local sender and receiver. Send the five termination frames,
  advance 0, 1, 10 and 1,000 empty 20 ms playout slots and resume ten packets at cadence with the same SSRC.
  Require `#expect(decodedNextFrames == 10 && rejectedAsLate == 0)` and actual expected decoded PCM frame
  counts. Run `check_swift 'VoiceMediaPipelineTests|VoiceSessionTests|VoicePacketTests'`.
- [ ] **Share one timeline.** Add private `reserveTimestamp(frameCount: Int, at: C.Instant) throws -> UInt32`
  after pacing and validation for PCM, encoded Opus and silence. Keep a first-admitted monotonic anchor and an
  extended sample cursor independent of `nextSendDeadline`. On restart or full-period pacing reanchor, advance
  to the larger of the reserved cursor and elapsed 48 kHz samples quantized to 120-sample units. Use checked
  integer duration arithmetic from the same origin so fractional time is retained. Add the initial timestamp
  offset once. Advance the cursor by actual frame samples including DTX. Sequence and nonce advance only under
  their existing transmit reservations.
- [ ] **Protect discontinuities.** Wrap only the wire timestamp, refuse ambiguous jumps of at least half the
  UInt32 range with a fresh-session outcome. Never burst to catch up or fabricate packets. Revalidate
  authorization and sending generations after a paced wait. Preserve small-lateness scheduling.
- [ ] **Green and commit** `LOCAL-2 Advance RTP sample time across idle talkspurts`. Exercise 960 samples per
  20 ms, variable packets, DTX, reorder, duplicates, wrap, stale paced wake, authorization loss, Resume and
  stop/start. Reconcile `idlePacingReanchorsWithoutCatchUp`, `bufferedResumeKeepsMatchedIdentity` and
  `pcmPlaybackSurvivesMediaReauthorization` with the measured timeline. Update `Docs/Voice.md` and
  `G/DiscordVoice/MediaAndPlayout`.

### T22 Separate decoder capacity from packet history

**AC-R19.** Edit `S/DiscordVoice/VoiceSession.swift`. Preserve
`S/DiscordVoiceCrypto/VoiceTransportCipher.swift`’s no-eviction rule. Extend
`T/DiscordVoice/{VoiceSessionTests,VoiceMediaPipelineTests}.swift` and
`T/DiscordVoiceCrypto/VoiceTransportCipherTests.swift`.

- [ ] **Red** — `speakerTurnoverRequiresFreshKeyAtHistoryLimit` runs one live decoder and two historical
  streams. Authenticate A, depart A, register B, authenticate B, then C. Require
  `#expect(bPlayable && cRequiresRejoin && !readyAfterExhaustion)`. Run
  `check_swift 'VoiceSessionTests|VoiceMediaPipelineTests|VoiceTransportCipherTests'`.
- [ ] **Expose independent budgets.** Retain `maximumReceiveStreams` at 1…1,024, default 64. Add a
  `VoiceSessionConfiguration` initializer accepting `maximumReceiveHistoryStreams: Int` in the live
  limit…65,536 range. Have the old initializer delegate with `max(256, maximumReceiveStreams)`, aligned with
  the cipher’s default. Document the additional memory ceiling. Pass the new value only to the cipher. Decoder
  removal never erases receive history.
- [ ] **Propagate exhaustion.** In `receiveMedia` separate authenticated `VoiceCryptoError.receiveStreamLimit`
  from routine packet rejection. Gate media, report one fixed reason, terminate with
  `VoiceSessionFailure.rejoinRequired` and let T18 release the owner. Do not recycle the key through Resume or
  loop automatically.
- [ ] **Green and commit** `LOCAL-2 Separate live speakers from lifetime receive history`. Test invalid
  bounds, cap equality, registration without packets, bad tags, returning A replay, B departure, exhaustion
  through Resume and fresh-key recovery. Update `Docs/{Voice,VoiceVerification}.md` and
  `G/DiscordVoice/MediaAndPlayout`. Phase exit requires all phase 5 suites plus a manager-to-media
  failure/next-guild integration test. Keep device, real audio and independent interoperability claims
  pending.

## Phase 6 · Bound optional client work

**Entry** — Reuse the joined cancellation and deadline conventions. These three tasks cover products with no
established connection to the bot incident. T23 and T24 fixtures can be prepared separately. T25 follows T23
because both touch Activity cleanup.

### T23 Retain READY before reporting success

**AC-R20.** Edit `S/DiscordActivities/ActivityClient.swift` and
`T/DiscordActivities/{ActivityClientTests,ActivityClientReviewTests,ActivityClientExtraTests}.swift`. Keep
`ActivityClientLimits` frame and event budgets independent.

- [ ] **Red** — `readyFitsRetainedBudget` sends `OptionalReview`’s validated 137-byte READY. Keep the frame
  limit large enough. With 137 event bytes require
  `#expect(startSucceeded && eventBytes == 137 && events == 1)`. With 136 require
  `#expect(startError == .overloaded && events == 0 && transportClosed)`. Run
  `check_swift 'ActivityClientTests|ActivityClientReviewTests|ActivityClientExtraTests'`.
- [ ] **Commit state atomically.** In `accept(_:)` validate the envelope, null nonce, version, startup state
  and duplicate rule. Check both count and available bytes using subtraction. Append the event and charge
  bytes before setting `.ready` and taking and resuming the startup continuation, all without suspension. On
  failure keep the startup waiter for `fail` to reject and join cleanup. A drain releases its byte charge
  once.
- [ ] **Green and commit** `LOCAL-2 Retain Activity READY before completing startup`. Repeat with queued
  synchronous READY, invalid or repeated READY, startup cancellation before/after acceptance, timeout and
  repeated close. Verify one settled startup, no pending operations and no false success on rejected frames.
  Update `Docs/Activities.md` and `G/DiscordActivities/HostAuthentication`.

### T24 Bound browser release obligations

**AC-R21.** Edit `Browser/DiscordActivityBridge/{ActivityBridge.mjs,ActivityBridge.test.mjs,README.md}` and
`G/DiscordActivities/BrowserBridge`. Keep the built-in Node runner.

- [ ] **Red** — Port `BridgeReview.mjs` into `"abort churn keeps one upstream completion"`. At one listener,
  subscription and pending request, withhold SUBSCRIBE acknowledgement across 1, 8, 64 and 512 subscribe/abort
  cycles. Run `node --test Browser/DiscordActivityBridge/ActivityBridge.test.mjs`. Count unsettled work
  relative to the fixture’s own baseline after microtasks settle. The original 6 → 1,028 promises describe the
  whole fixture. Do not use those values as a heap assertion.
- [ ] **Separate abort from awaiting release.** Replace `group.releases[]` with at most one group transition
  completion. In `#release` detach the token and AbortSignal listener, settle the local subscriber and update
  desired membership synchronously. Abort paths allocate no deferred release and attach no per-abort `catch`
  or `then` to a shared pending promise. Only an explicit last `unsubscribe()` needing reconciliation acquires
  the group’s shared completion. Repeated calls reuse the handle’s promise. Keep one serialized `#reconcile`
  and fixed-size `diagnostics.releaseObligations` accounting.
- [ ] **Reconcile.** A late SUBSCRIBE success with no listeners triggers exactly one UNSUBSCRIBE. New
  listeners while a transition runs follow final desired membership. Resolve the release when stable, reject
  once on failure, timeout or `#terminate`, remove group, clear timers and detach host listener on close.
  Never retain an aborted token to finish later. Preserve synchronous response and idempotent close semantics.
- [ ] **Green and commit** `LOCAL-2 Bound Activity bridge releases during subscription churn`. Require
  `assert.ok(bridge.diagnostics.releaseObligations <= 1)` throughout, no growth with cycle count, one pending
  wire request, zero listeners after abort and zero obligations, pending requests and registrations on every
  terminal path. Exercise eventual ACK, timeout, host error, explicit close, repeated unsubscribe, resubscribe
  and a late frame. Run `node --test Browser/DiscordActivityBridge/*.test.mjs`. Record scripted Node and real
  browser-host results separately.

### T25 Bound writer stalls and reconcile IPC framing

**AC-Q05.** Inspect `S/DiscordRPC/{RPCClient,RPCConnection,RPCFraming}.swift`,
`S/DiscordActivities/{ActivityClient,ActivityTransport}.swift` and
`S/DiscordUnixPlatform/UnixIPCTransport.swift`. Extend
`T/DiscordRPC/{RPCClientTests,RPCQueuedCorrelationTests,RPCFramingTests}.swift`,
`T/DiscordActivities/ActivityClientExtraTests.swift` and
`T/DiscordUnixPlatform/{UnixRPCIntegrationTests,UnixIPCAdapterTests}.swift`.

- [ ] **Characterize** `callerTimeoutDoesNotReplayOwnedWrite` in each client with a peer whose write returns
  only on physical close. Let the caller time out and another caller enqueue. Record pending versus
  writer-held bytes, oldest write age, frames and close/join order. Run
  `check_swift 'RPCClientTests|RPCQueuedCorrelationTests|RPCFramingTests|ActivityClientExtraTests|UnixRPCIntegrationTests|UnixIPCAdapterTests'`.
  Caller completion alone cannot prove that the writer stopped.
- [ ] **If the writer can block indefinitely**, add an explicit `maximumWriteDuration: Duration` configuration
  overload with a proposed 30-second session budget, validated positive. Preserve old call shapes. Time the
  current physical write independently of individual request deadlines. A generation-scoped watchdog first
  withdraws admission and closes the physical connection to unblock the writer, then joins it from an external
  cleanup owner. Never wait for a blocked writer before starting close, including Activity’s optional close
  notice. Keep one timer per live writer, cancel it on progress, and reject stale timer effects. A cooperative
  late completion before the limit permits the next request. Expiry fails the generation without replay.
- [ ] **Check framing** in `unixWriteIncludesFrameHeader`. Compare payload 4,096 against write caps 4,103 and
  4,104, and default payload 1,048,576 against the default Unix cap. Verify the eight-byte header, overflow
  and one-over-payload rejection. If the documented default RPC payload cannot be sent, add
  `RPCFrame.requiredWriteBytes(maximumPayloadBytes: Int) throws -> Int` in `RPCFraming.swift` using checked
  addition of eight. Show the caller passing that value to `UnixIPCTransport.connect` in `Docs/RPC.md` and
  verify the default 1,048,576-byte payload fits the resulting 1,048,584-byte write allowance. Preserve
  explicit smaller raw IPC caps and receive accounting.
- [ ] **Verify and commit** `LOCAL-2 Specify session writer progress and RPC wire limits`. Repeat the selector
  with close, cancellation, reconnect, a blocked control write and normal deadline completion. Require
  `#expect(replays == 0 && retainedWriterBytes == 0 && sleepers == 0)` after shutdown. Update
  `Docs/{RPC,Activities}.md` and `G/DiscordRPC/DesktopSessions`. Exit with T23–T25 and the complete browser
  suite green.

## Phase 7 · Bind release evidence to 2.0.0

**Entry** — All product deltas through T25 have focused tests. T26 and T27 establish the gates. Re-run them
after T28–T30, any review repair and the final documentation commit. The SDK’s stable release base is `2.0.0`.
The publication workflow retains its certification build metadata.

### T26 Seal the source API decision

**AC-R22 part 2a.** Extend `Tools/DiscordKitTools/scripts/{api_baseline,test_api_baseline}.py`,
`Tools/ci/{teamcity_native,test_teamcity_native,test_release_compatibility}.py`,
`.teamcity/Builds.kt` and T00’s fixtures. Create
`Tools/ci/release_compatibility.py`, `Docs/Release/release-line.json`, `Docs/Release/consumer-1.1.69.json` and
a reviewed `Docs/Release/api-baseline-1.1.69.json` from the shipped source. Preserve earlier snapshots. Edit
`Sources/DiscordHTTP/RESTClient.swift` and `Tests/DiscordHTTPTests/RESTClientTests.swift` for the versioned
default identification.

- [ ] **Red** — `test_shipped_baseline_is_required` must reject a passing pre-1.0 result as sole evidence. Run
  `python3 -m unittest discover -s Tools/ci -p 'test_release_compatibility.py'` and
  `python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_api_baseline.py'`. Compare the
  actual 1.1.69 tag to the reviewed SDK labeled 1.2.0. Require `APICompatibilityError`, retained comparison
  JSON and `requiredIncrement == "major"`.
- [ ] **Freeze the baseline.** Verify the authoritative previous stable release and peeled revision at the
  authorized release checkpoint. For local work use T00’s tag and record that limitation. Using identical
  compiler, SDK, target and build flags, export the exact tag as a directory named `DiscordKit`, emit
  normalized graphs and review the immutable snapshot and digest. Bind `release-line.json` to previous tag,
  revision, stable base, graph digest, toolchain, platform and requested base. If a newer stable release
  exists, add its separately reviewed baseline and compare that as well. Never silently fall back to `0.19.0`
  or relabel old graph contents.
- [ ] **Run like for like.** From the candidate root set `previous` to the isolated tag export and `evidence`
  to a new owned directory. Run sequentially, preserving the first snapshot before releasing that build. Use
  the same checker revision for both. The following commands assume T00’s shipped anchor.

```bash
checker=Tools/DiscordKitTools/scripts/api_baseline.py
python3 Tools/ci/emit_symbol_graphs.py --repository "$previous" --jobs 2
python3 "$checker" snapshot --repository "$previous" \
  --symbolgraphs "$previous/.build/out/symbolgraph" --version 1.1.69 \
  --output "$evidence/previous.json"
python3 Tools/ci/emit_symbol_graphs.py --repository . --jobs 2
python3 "$checker" snapshot --repository . --symbolgraphs .build/out/symbolgraph \
  --version 2.0.0 --output "$evidence/candidate.json"
python3 "$checker" check --baseline "$evidence/previous.json" \
  --candidate "$evidence/candidate.json" --version 2.0.0 \
  --output "$evidence/comparison.json"
```

- [ ] **Decide from the graph.** Require `candidate.version == proposed` and a strictly increasing shipping
  base. Keep the conservative checker, explicitly review cases in new enums, the `convenience` fingerprint and
  each newly altered public declaration, relationship, availability or requirement. The review’s 14,859 →
  14,921 symbols, 62 additions, one changed fingerprint, zero removals and 80 added relationships describe the
  old pair only. Record measured candidate counts. Run the T00 consumer matrix, including existing policy
  initializers, injected store and transport conformers, and the migrated exhaustive switch. Add external
  compiler fixtures for bare `store.reserve` and `rates.acquire` method references: the shipped tag accepts
  them, current overloads make them ambiguous, and explicitly typed references must compile against the
  candidate. Review the resulting source migration alongside every changed public fingerprint.
  Under macOS TestCore consume the reviewed tag compilation receipt and snapshot from the same exact
  toolchain. Compile the candidate fixtures against the verified restored root modules. A different compiler
  requires a new tag receipt. Keep the tag source build outside the test job. Keep independent
  macro/extension comparisons at their reviewed `0.15.0` baselines unless their own diffs require a
  separate version decision.
- [ ] **Provide the previous-release producer.** The current TeamCity build graph has candidate producers
  only. Add an independent macOS producer for the immutable, verified shipped tag and peeled revision,
  admitted after required platform qualification and within the all-builds-before-tests barrier.
  It builds from an isolated export at the exact compiler, SDK, target and flags used by the candidate
  graph; no TestCore job performs this build. Publish the normalized graph, compiler and target identity,
  source/tag/tree and lock digests, consumer fixture results and a bounded build receipt as same-chain
  artifacts. TestCore verifies producer build ID, revision, toolchain, artifact paths and digests before
  comparing the candidate. Reject a missing, foreign, stale, partial or mismatched artifact rather than
  falling back to a pre-1.0 baseline. Budget one additional macOS build producer in the measured CPU,
  memory, disk and agent schedule, serialize conflicting compiler outputs and record actual admitted
  capacity. Keep other build siblings independent.
- [ ] **Seal the result.** In `public_api` use the release-line root version in place of `0.20.0`, retaining
  historical comparisons as additional evidence. Add
  `build_decision(line: dict, baseline: dict, candidate: dict, comparison: dict, fixtures: dict, identity: dict) -> dict`
  taking the verified inputs. Output `api-compatibility.json` with schema version, candidate commit/tree,
  platform/SDK/compiler, lockfile and policy digests, baseline tag/revision/hash, stable proposal,
  snapshot/comparison/fixture digests, required increment, explicit migration decision and job ID. Seal
  generated data as job artifacts outside the source commit. Do not attempt to put a commit’s hash inside that
  commit.
- [ ] **Green and commit** `LOCAL-2 Compare the 2.0.0 API against the shipped consumer contract`. Repeat both
  Python selectors and `python3 -m unittest discover -s Tools/ci -p 'test_teamcity_native.py'`. Cover
  unchanged patch, additive minor, additive patch rejection, breaking minor rejection, breaking major
  acceptance, both bare-reference failures and typed migrations, mixed platforms, changed tag, missing
  producer, missing module, corrupted digest and stale fixtures. Change the REST default identification
  version from 0.19.0 to 2.0.0, preserve explicit overrides and verify
  `check_swift 'RESTClientTests'`. Generate and inspect TeamCity Kotlin DSL with the pinned Java, Maven
  and server API when available; a missing DSL compiler leaves this CI configuration unqualified.
  Document the reviewed predecessor, source-only limits and each migration in
  `Docs/{Setup,Migration,ReleaseTooling,Release/README}.md`. Label historical 0.19.0 evidence by date and
  distinguish the 2.0.0 candidate from a shipped version.

### T26b Enforce the decision before preparation and publication

**AC-R22 part 2b.** Edit `.teamcity/{Builds,Delivery}.kt`,
`Tools/ci/{teamcity_gate,teamcity_release,github_release,package_release,release_compatibility}.py` and
`Tools/ci/{test_teamcity_gate,test_teamcity_release,test_github_release,test_package_release,test_release_compatibility}.py`.
Reuse the macOS TestCore public-api lane. No live publishing command belongs in this task.

- [ ] **Red** — `test_wrong_base_rejected_before_packaging` and `test_wrong_commit_rejected_before_tag` use
  temporary Git fixtures, recorded local artifacts and fake provider clients. Inject an otherwise valid
  certification for a different stable base, producer or revision. Assert
  `self.assertEqual((archiveCalls, providerWrites), (0, 0))` for preparation mismatch and zero writes for
  publish mismatch. Run `python3 -m unittest discover -s Tools/ci -p 'test*release*.py'` and
  `python3 -m unittest discover -s Tools/ci -p 'test_teamcity_gate.py'`.
- [ ] **Transport the proof.** Publish the macOS decision and its supporting bundle from the same TestCore
  producer. Bind the separate previous-release producer's verified tag receipt and graph digest inside that
  decision. Add its same-chain dependency to Certification. Verify exact producer build IDs, revisions, hashes,
  completeness, platform and passing decision in `teamcity_gate.certify`. Bump certification schema to 2 for
  the added required `apiCompatibility` object and bundle digest. Preserve existing prerequisite and DocC
  checks. Require the new evidence for promotion. Older receipts remain historical and require fresh
  certification to promote. Include the decision and digest in returned `ciRun` and the field allowlist in
  `package_release` so manifest equality survives the download check.
- [ ] **Check twice.** Add `stable_base(value: str) -> str` using existing input grammar, removing one
  optional `v` and filling a missing patch with zero for comparison. Reject leading zeros, suffixes and
  user-supplied build numbers. In both `prepare` and `publish` compare with the verified promoted decision **before**
  `release_version` appends the selected certification number. Use the promoted SHA for SDK data even if
  current release tooling has moved. Revalidate the previous shipped identity, default branch inclusion,
  certification ID/number, current approved policy and comparison evidence. A changed shipping baseline,
  missing evidence or different tooling policy blocks promotion for requalification.
- [ ] **Keep exact assets.** For the 2.0.0 run use the three-component input `2.0.0`. A synthetic
  certification number 37 must produce `v2.0.0+37` and asset stem `DiscordKit-2.0.0-build.37-source` with
  source archive, checksum and JSON manifest. Check exact Prepare build ID, `ciRun`, archive tree and all
  digests after download before any write. Preserve the single-publisher limit, named approval, nonpersonal
  default-branch requirements and existing refusal to replace tags or drafts. Never run the real `prepare` or
  `publish` entrypoint for a local dry run.
- [ ] **Green and commit** `LOCAL-2 Reject promotions without matching release compatibility evidence`. Repeat
  both selectors including synthetic success, 1.2.0 rejection, explicit additive control, tampering,
  duplicate/missing receipts, old schema, foreign chain and mismatched prepared assets. Run the
  [local CI contract](#t30-audit-the-complete-local-candidate) before handing off this task. Update
  `Docs/{CI,TeamCitySetup,ReleaseTooling}.md`. Record a successful fake promotion as offline evidence only.

### T27 Verify the architecture against the manifest

**AC-R23a.** Edit `Docs/Architecture.md` and
`Tools/DiscordKitTools/scripts/{release_check,test_release_check}.py`. Inspect
`Sources/DiscordKit/DiscordKit.docc/{LibraryArchitecture.md,Resources/LibraryArchitecture.svg}` for matching
claims, changing only affected material.

- [ ] **Red** — `test_documented_module_edges_are_direct` parses the named Mermaid product block and compares
  its solid local target arrows with direct edges from the evaluated `swift package dump-package` graph.
  Require `assertEqual(unexpectedEdges, set())`. Demonstrate failures for
  `DiscordClient → DiscordInteractions` and `DiscordVoice → DiscordGateway`. Run
  `python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_release_check.py'`.
- [ ] **Correct the diagram and prose.** Show the package-only Client callback consumed by BotDSL, where
  normalization creates the interaction context, and Voice’s injected main-Gateway command sender. Use a
  legend and separate dotted runtime flow. Explicitly map external package labels such as Swift Crypto and
  keep product-selection annotations outside the direct-edge set. Reject unknown endpoints, empty parses and
  broken expected edges. A selected view can omit unrelated edges. The manifest remains authoritative.
- [ ] **Green and commit** `LOCAL-2 Check documented module edges against SwiftPM`. Repeat the selector and
  `python3 Tools/DiscordKitTools/scripts/release_check.py graph --repository .`. Exercise a deliberately false
  edge and an injected relationship in temporary fixtures. Inspect the rendered diagram, labels, prose and
  links. Never add a package dependency to satisfy a drawing.

### T27b Make the documented cold DocC build reproducible

**AC-R23b.** Edit
`Tools/ci/{build_documentation_site,emit_symbol_graphs,test_documentation_site,test_emit_symbol_graphs}.py`,
`Sources/DiscordKit/DiscordKit.docc/BuildingDocumentation.md`, `Docs/{Setup,Publishing-Documentation}.md` and
`Docs/CI.md`.

- [ ] **Red** — `test_cold_authoring_graphs_prepare_test_modules` records command order. Reproduce
  `python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2` in a new `git archive` export named
  `DiscordKit` with no root or nested `.build`. Retain the actual diagnostic and compiler. The 6.4.2 review
  reached 33 modules before missing `DiscordDSLMacrosPackageTests`. Do not infer the same failure on 6.4.1.
- [ ] **Remove the hidden prerequisite.** In the local fresh-graph branch, before nested package graph
  emission run
  `swift build --package-path "$package" --build-tests --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2`
  for `Packages/DiscordDSLMacros` and `Packages/DiscordDSLExtensions` using the admitted job count. If
  building alone cannot supply the module, verify the review’s explicit nested `swift test` prerequisite and
  document that exact cold sequence. Never silently assume a warm graph. Preserve strict curation, diagnostics
  and atomic graph replacement. Keep sealed inputs and `--skip-symbol-graphs` fail-closed without a local
  fallback build.
- [ ] **Green and commit** `LOCAL-2 Make cold authoring graph prerequisites reproducible`. Run
  `python3 -m unittest discover -s Tools/ci -p 'test_documentation_site.py'` and the matching
  `test_emit_symbol_graphs.py` selector. Re-run the published command sequence from a **second** clean export.
  Check 33 root and three authoring modules against actual inventory, each once, strict diagnostics, merged
  archive, umbrella and changed module navigation, symbol pages and examples. Test malformed, stale and
  missing graph inputs. Report compiler-specific outcomes separately. Phase exit requires T26–T27b evidence,
  including the cold procedure a new maintainer can copy.

## Phase 8 · Qualify and hand off

**Entry** — All six product repair phases and the release gates are present. Make each task’s counters
observable while implementing it. Reconcile them here with cross-product tests. No local result substitutes
for the later gates.

### T28 Observe progress and join every owner

**AC-Q06 and AC-V01.** Extend `S/DiscordHTTP/{SchedulingPolicy,RateLimitStore,RateLimitCoordinator}.swift`,
`S/DiscordGateway/{GatewayShard,EventHandlers}.swift`, `S/DiscordClient/DiscordClient.swift`,
`S/DiscordBotDSL/{BotRuntime,GatewayInteractionAdapter,BotFailureDiagnostic}.swift` and
`S/DiscordLogging/DiscordIntervalTiming.swift`. Create `S/DiscordBotDSL/BotProgressSnapshot.swift` and
`T/DiscordBotDSL/BotProgressTests.swift`. Extend `T/DiscordBotDSL/{LifecycleTests,DiagnosticTests}.swift`,
`T/DiscordHTTP/RESTCleanupOwnerTests.swift`, `T/DiscordLogging/DiscordIntervalTimingTests.swift` and
`T/DiscordTransport/TransportContractTests.swift`.

- [ ] **Red** — `firstMissingTransitionIsVisible` holds the pipeline once at each boundary below. Compare a
  previous success with the first missed command while the socket remains ready. Run
  `check_swift 'BotProgressTests|LifecycleTests|DiagnosticTests|RESTCleanupOwnerTests|DiscordIntervalTimingTests|TransportContractTests'`.
  Require a distinguishable last stage and reason without private fields. Test a quiet shard separately.
- [ ] **Expose snapshots.** Add `GatewayInteractionAdapter.progressSnapshot() async -> BotProgressSnapshot`
  and extend existing scheduling and shard snapshots, preserving old initializers. Sample actor-owned state
  through bounded reads. Store saturating `UInt64` counts, finite current gauges, monotonic age of oldest
  active work and last successful transition per stage, diagnostic loss and a run-local event sequence. Reuse
  existing interval IDs, with no global per-command history. Each sample identifies its observation time and
  generation. Do not imply multiple actors were sampled atomically.

| Boundary | Required data and distinction |
| --- | --- |
| Socket and lease | Interaction receipt, socket generation and selected channel state, last scheduled heartbeat and ACK ages, Identify/Resume age, renewal stage, retirement reason, reconnect credit, close start/end and join duration |
| Ingestion | Raw and ordered queue counts/bytes, oldest unprojected age, reducer duration, private offers, public publication and independent overflow reasons |
| Admission | Queued, pre-response, post-response, shared held/waiting, refusal slot, attempted/refused/dropped/expired-before-entry, oldest active and route starts |
| HTTP | Initial and continuation samples separately, maximum partition occupancy, committed/learned/reclaimable/pinned/reserved rows, header presence only, oldest grant, preflight denial versus unavailable authority, actual pool usage |
| Effects | Initial attempts, confirmed, definite rejection, definitely unsent, expired and uncertain, with retries counted separately from logical outcomes. Count original edits and follow-ups independently |
| Supervision | Failing stage, original category, actual caller cancellation, cleanup owner, still-joining duration, released resources and dropped observations |

- [ ] **Characterize** `stopWaitsForOwnedCleanup` with held receive, connect, HTTP body, shared read, a
  projection blocked on storage, deferral, autocomplete and lease renewal. Make cooperative transports
  physically unblock, join children and report any cleanup failure. Include a deliberately uncooperative but
  externally releasable dependency. Show the owner still joining and no replacement until release. If any
  supported adapter cannot unblock on close, repair that precise adapter with its deterministic witness before
  exit. Document `requestStop()` from an owned callback and `shutdown()` only from an outside owner. Do not
  detach a timed-out child.
- [ ] **Green and commit** `LOCAL-2 Expose bounded service progress and shutdown evidence`. Repeat with
  observation disabled, a full bounded sink, counter saturation, malformed input, clock advance and repeated
  sampling. Assert `#expect(duplicateEffects == 0 && retainedOwners == 0 && sentinelLeaks == 0)` and equal
  delivery outcomes with telemetry off. Update `Docs/{Logging,Concurrency,Verification}.md` with a first-miss
  checklist. Host ring, durable checkpoint, operator access, settings/storage latency, journal continuity,
  management authorization and process incarnation remain host responsibilities. No synchronous file export
  from heartbeat or response paths.

### T29 Prove sustained progress

**AC-V02.** Extend `Tools/DiscordKitLoadTests/Sources/DiscordKitLoadTests/main.swift`. Add
`ReliabilityRunner.swift` and `ReliabilityReport.swift` in that directory and
`Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/ReliabilityRunnerTests.swift`. Update
`Tools/DiscordKitLoadTests/README.md` and `Docs/Scalability.md`. Reuse its existing product dependencies. T02
remains the deterministic fast regression suite.

- [ ] **Red** — `turnoverProfileRejectsHollowSuccess` feeds missing completions, duplicates, stopped progress
  with a low queue, nonzero owner residue and stale generation data to the report validator. Run
  `swift test --package-path Tools/DiscordKitLoadTests --force-resolved-versions --jobs 2 --no-parallel --filter ReliabilityRunnerTests`.
  Require rejection of every incomplete result even on process exit zero.
- [ ] **Build a finite, opt-in runner.** Add `--scenario reliability` with mutually exclusive `--rounds 40961`
  for accelerated turnover and `--duration-seconds 604800` for continuous seven-day qualification. Permit
  smaller positive counts for fixtures and validate checked maxima of 1,000,000 rounds and 604,800 seconds for
  this scenario alone. Keep the existing cache soak’s 3,600-second CLI ceiling unchanged. Support a bounded
  report path, periodic summaries and cancellation-safe final accounting. Do not retain one record per event
  for seven days.
- [ ] **Exercise the composition.** Drive a real client, shard, lease ledger, trusted BotDSL, router,
  responder and typed REST against scripted peers. Run header-free and learned pairs, T02’s four header
  shapes, bot major-resource and continuation churn, alias migration, one hot partition and mixed shards. Add
  staged storage/handler holds, 429 resets, ambiguous write, missed ACK, reconnect, quiescence and renewed
  eligible commands. Bound the synthetic working set. Sample p50/p95/p99 receipt-to-confirmation by class,
  first/last success and miss, refusal reason, time to recovery, peak occupancy, queue ages, RSS, descriptors,
  threads, live owned tasks and cleanup. Mark unsupported measurements unavailable.
- [ ] **Green locally.** Repeat the selector and run the new command below from the repository root. Require
  40,961 of 40,961 eligible operations in each churn arm, the complete T02 week pair and daily progress. For
  fault injections require exact expected counts, no duplicate, early or expired sends, first eligible probe
  after the known unblock succeeds, and a successful final command on each shard. Separate deliberately
  blocked work from eligible denominators. Reconcile every logical receipt to one terminal outcome. Check caps
  throughout and zero owners after Stop. Investigate any sustained growth after warm-up and after quiescence.
  Follow the [measurement policy](../Release/README.md#measurements) for repeated regressions above 10%.

```bash
swift run --package-path Tools/DiscordKitLoadTests --force-resolved-versions \
  --jobs 2 -c release DiscordKitLoadTests --scenario reliability --rounds 40961
```

- [ ] **Commit** `LOCAL-2 Qualify sustained callback progress under turnover and pressure`. Save compact
  per-arm reports, exact executable and source digests, environment, seed, fault schedule and diagnostics.
  Require the separate wall-clock receipt below before MiniCarson adoption. No seven-day delay in the ordinary
  unit-test gate.

### T30 Audit the complete local candidate

**AC-V03.** Reconcile
`Docs/{Migration,Changelog-Draft,Roadmap,Verification,PlatformSupport,Release/README}.md` and this run’s
`STATE.md` and `EVIDENCE.md`. Add `Docs/Release/release-2.0.0.md` with the scoped release checklist and a new
`Docs/Release/release-2.0.0-report.json` using the existing report policy. Keep past evidence immutable.
Implementation may update the command inventory and affected test partitions in
`Tools/ci/{suite-groups.v1,scheduling-policy.v1}.json` only where actual discovery or new checks require it.

- [ ] **Red** — In an isolated fixture withhold a required test ID, change a candidate hash and omit the API
  decision in turn. Require aggregate rejection for each. Compare every R and Q row and every subsequent
  corrective finding—F01–F06, the seven findings from the second checkpoint, C1–C9 and D1–D6—to its
  owning test, corrective commit, exact tested revision, result, negative control, current guide and any
  exclusion. Keep a stable ledger entry even when several findings share a test. Withhold one corrective
  control at a time and require aggregate rejection. No `pending` local defect may be labeled passed.
  A missing required environment stays visible.
- [ ] **Local CI contract first.** Run `python3 Tools/ci/preflight.py source --output .build/preflight/source`
  and `mvn -f .teamcity/pom.xml teamcity-configs:generate` using Java 21, Maven 3.9 and TeamCity 2026.2 DSL.
  Inspect generated barriers, macOS decision artifact handoff, version parameter propagation, exact Prepare
  build selection, approvals and triggers. Test failing, missing, stale, cancelled, duplicate, wrong-platform
  and corrupt inputs. No automatic weakening of the aggregate when tools or packages are unavailable.
- [ ] **Run the root checks.** Use an owned clean implementation checkout at a recorded candidate. Run the
  normal configured build and test pair. Then run the explicit native reproduction sequence below in its own
  compatible output root when the selected variants differ. Record equivalent flags once if they select the
  same build. Inspect discovery, zero-selection failures, per-suite results, sanitizer or platform exclusions,
  compiler warnings and repeated race tests. Reconcile the [configured checks](../../.air/project.json) with
  exact flags and separate commands. Save unfiltered logs outside Git.

```bash
swift build --force-resolved-versions --jobs 2
swift test --force-resolved-versions --jobs 2 --no-parallel
swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests
swift test list --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --no-parallel
```

- [ ] **Check downstream packages.** Serialize the following in Bash with `set -euo pipefail`. Preserve the
  expected compile failures in the fixture drivers. Match the current example inventory, especially DSLBot,
  GatewayBot, VoiceBot, RPCApp, HTTPApp and ActivityHost. Run only documented offline scenarios.

```bash
for package in Packages/DiscordDSLMacros Packages/DiscordDSLExtensions Tools/DiscordKitTools Tools/DiscordKitLoadTests
do
  swift test --package-path "$package" --force-resolved-versions --jobs 2 --no-parallel
done
swift test --package-path Examples/DSLBot --force-resolved-versions --jobs 2 --no-parallel
swift run --package-path Examples/DSLBot --force-resolved-versions --jobs 2 DSLBot
python3 Tools/ci/dsl_compile_fixtures.py --repository . --jobs 2
python3 Tools/ci/dsl_extension_fixtures.py --repository . --jobs 2
python3 -m unittest discover -s Tools/DiscordKitLoadTests/scripts -p 'test_*.py'
python3 -m unittest discover -s Tools/DiscordKitTools/scripts -p 'test_*.py'
python3 -m unittest discover -s Tools/ci
node --test Browser/DiscordActivityBridge/*.test.mjs
```

- [ ] **Check documentation and release evidence.** Run the commands below with the real validation date and
  the matching built tools binary. Repeat T26 on the actual candidate. Follow T27b from clean inputs. Resolve
  new diagnostics and inspect rendered symbol, guide, example and archive navigation. Verify Markdown paths,
  exact casing, fragments, curation and every changed callable at every visibility. Validate declarations and
  relationships separately from compiler diagnostics. Preserve the historical report check and validate the
  new record independently.

```bash
day=$(date -u +%F)
tool=Tools/DiscordKitTools/.build/debug/DiscordKitTools
"$tool" documentation audit --repository .
"$tool" inventory validate --repository . --as-of "$day"
"$tool" generate --check --repository . --as-of "$day"
"$tool" parity check --repository . --as-of "$day"
python3 Tools/DiscordKitTools/scripts/release_check.py graph --repository .
python3 Tools/DiscordKitTools/scripts/release_check.py report --repository .
python3 Tools/DiscordKitTools/scripts/release_check.py report --repository . --report Docs/Release/release-2.0.0-report.json
python3 Tools/DiscordKitTools/scripts/release_check.py maintenance --repository . --as-of "$day"
python3 Tools/DiscordKitTools/scripts/verify_social_catalog.py
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2
python3 Scripts/youtrack_knowledge_base.py verify --root . --revision "$(git rev-parse HEAD)"
python3 Scripts/sync_copyright.py
git diff --check
git diff --cached --check
```

- [ ] **Resolve freshness honestly.** The maintenance record was due 2026-12-13. If overdue, preserve the
  failure and require a fresh semantic review of affected official sources, hashes, dated transition fixtures
  and recorded classifications through the existing maintenance process before initial certification.
  Repeat the freshness check after the seven-day wall-clock run and before MiniCarson adoption; a pre-soak
  refresh may expire during that run. If the post-soak review changes the sealed source revision, record and
  verify the exact documentation-only descendant against the soaked product, then recertify the final SHA
  or rerun affected identity and qualification gates as required. A release promotion also requires current
  maintenance evidence for its certified SHA, even if adoption is later. Certification and release artifacts
  identify the actual final SHA. No date backdating, fabricated freshness or claim of full API parity.
  Keep the local task independent of separately authorized upstream service work.
- [ ] **Commit and seal** `LOCAL-2 Record 2.0.0 migration and candidate qualification`. Check the entire
  base-to-candidate diff and history, prove all task commits included and run the affected commands on the
  sealed revision. Reuse source results only for verified documentation-only descendants with preserved
  identities. Record external receipt locations, tested SHA and gaps outside the sealed commit. No implicit
  approval to integrate.

### CI and release handoff

**AC-V04.** The following gates need their own authorization and receipts. Keep them unchecked in the local
implementation handoff. Use the [build-chain guide](../Continuous-Integration.md), [repository CI](../CI.md),
[service connections](../Service-Connections.md) and [release validation](../Release/README.md).

- [ ] **Review and documentation.** Pin `rev/LOCAL2` to the checked implementation tip. The independent
  reviewer reads it against the plan base without editing and returns a verdict. Append a separate attempt to
  [the review record](../Reviews/LOCAL-2.md), preserving the original review. Reopen `impl/LOCAL2` for
  confirmed issues and rerun affected checks. After acceptance use `docs/LOCAL2` and `discordkit-docs` for
  migration, changelog, examples, documentation and evidence reconciliation. Require independent approval of
  the exact sealed documentation SHA and diff from the accepted candidate. Preserve that receipt outside the
  sealed history.
- [ ] **Authorized integration.** Before any push inspect VCS triggers and target freshness, reconcile local
  `main` including the pre-existing downloader change, and validate the actual combined candidate. Use
  `discordkit-integrate` only within the granted scope. Verify inclusion by full SHA and tree. Preserve
  predecessor refs and evidence until successor completion. Use
  [final cleanup](../Air-Workflow/worktree-lifecycle.md#final-cleanup-before-done) for eligible issue-owned
  resources, never remove the standard checkout. Record retained owner, reason and trigger.
- [ ] **Hosted qualification.** Through MCP verify imported settings and actual capacity. Qualify
  `macos-arm64` and `linux-x64` with exact Swift 6.4.1, SDKs, pins and runner receipts first. Then admit
  independent core, package, benchmark and release builds including Apple SDK compilation. Only after **all**
  required builds pass run disjoint native suites, compiler fixtures, repository/browser checks, API/DocC and
  offline guide validation in parallel. Verify same-chain artifacts, paths, compiler/ABI and hashes before
  `--skip-build`. Seal a complete disjoint inventory per platform including new tests. Keep independent
  siblings runnable and bound nested workers against observed CPU, memory and disk.
- [ ] **Certify.** Require candidate exports on both platforms and the macOS DocC bundle after all tests.
  Reconcile exact build IDs, test leaves, attempts, receipts, source and artifact hashes, API decision and
  DocC digest through `DiscordKit_Certification`. Reject missing, foreign, cancelled, deferred, unexpected
  skips or empty assignments. Record actual job overlaps and queue times before speed claims. The historical
  7183/7068 builds cannot qualify this candidate. Apple compile, Linux runtime, browser host and device
  results have different scopes.
- [ ] **Wall-clock acceptance.** Before MiniCarson adoption run T29 on a representative isolated Linux host
  for `--duration-seconds 604800` in place of `--rounds 40961`. Keep one uninterrupted runtime and its stores,
  one command every two minutes and 30-second heartbeats in the steady segments. Schedule churn, controlled
  stalls and reconnects, a 30-minute quiescent interval and a final hour of renewed traffic. Record the exact
  fault schedule, expected eligible count and external resource samples at least once per minute, plus per-day
  progress. Reject unexplained misses, unbounded retention, unexpected replacement, leaked ownership, repeated
  growth after quiescence or any duplicate effect. Reconcile resource plateaus and p50/p95/p99 against matched
  controls. Record the tested product SHA, tree, pins and executable digest for comparison with the
  post-soak maintenance review, certified candidate and consumer artifact. Recheck semantic-maintenance
  freshness after this run and reconcile any descendant with the tested product before adoption; recertify
  a changed final SHA. Restarting hourly would invalidate this test.
- [ ] **Promotion and artifact.** With explicit publication authorization promote the intended successful
  nonpersonal default-branch certification at stable base `2.0.0`. Require named TeamCity approval. Verify
  T26b evidence, prepared source archive, checksum and manifest against the selected commit. Recheck
  downloaded bytes, published tag target, release, asset sizes and hashes by provider read-back. On any
  uncertain write stop further writes and reconcile existing tag, draft and assets before resuming. Do not
  overwrite an existing version.
- [ ] **Consumer qualification.** Separately verify the release revision, checksum, MiniCarson’s actual CI pin
  and resolved consumer source, including the sibling-checkout difference. Compile against that artifact.
  Repeat MINI-17 storage, fifth-command and cancelled autocomplete holds, with the member-activity reducer
  enabled and disabled. Confirm explicit overload choice, bounded projected state, separate HTTP headroom and
  authorization/mutation order. Verify command and host-health telemetry survive replacement. Neither an
  unadopted SDK option nor a passing standalone soak proves consumer behavior.
- [ ] **Rollout and rollback.** After separate rollout authorization verify installed SDK, bot revision and
  generation, fresh READY, a harmless confirmed command, unrelated command under pressure, appropriate
  follow-up and independent authenticated management responsiveness. A signed-out 401 proves reachability
  only. On regression preserve the first missed stage, prior success and host evidence, stop the affected
  generation through joined shutdown and restore the last compatible approved complete artifact. Recheck all
  acceptance probes. Never replay uncertain effects, erase observations, auto-reboot or declare the historic
  incident explained without evidence.

**Original planning stop** — Commit `ba8fbca7a5ce75215bca20a478b6f4aba99275de` ended the first
plan-only request. The current [run state](../Tasks/LOCAL-2/20261214T004410Z/STATE.md) records the
subsequent approved T00–T04 implementation, rejected review checkpoints and this corrective
acceptance amendment on the same `impl/LOCAL2` lineage. This amendment does not claim a new
application fix, independent acceptance, Phase 2 entry, hosted qualification or release.
