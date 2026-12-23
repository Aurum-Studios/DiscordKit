<!-- copyright:begin
File: Docs/Verification.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Verification record

## December 22 application follow-up

The [2.1.0 working candidate](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#december-22-application-follow-up)
includes the [December 22 Discord review](Parity/changes/2026-12-22-upstream-review.md).
Before the test-only follow-up, Xcode Swift 6.4.2 reported 3,179 root tests:
3,177 passed and two opt-in interoperability tests skipped. After adding
the [review cases](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#independent-review-follow-up),
all 167 tests in the focused selection passed. That was not another full run.
Those results predate a [same-day correction](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#same-day-upstream-correction)
to Discord's application schemas. The corrected partial views expose only
the Conjure ID. The pinned swift.org comparison to `v2.0.0+8` was additive.
The [corrected local run](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#corrected-local-test-run)
passed 3,180 of 3,182 discovered root tests with the two opt-in MLS tests
excluded. That run predates the [invite application correction](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#invite-application-boundary-correction).
With that correction, the pinned macOS suite passed 3,182 of 3,184 tests
with the same two exclusions. The public API snapshot was unchanged.
Exact-revision TeamCity certification is a separate gate.

The [repository check repair](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#repository-check-repair)
addresses a missing offline Maven input in [certification 8793](https://ci.aurum-studios.com/build/8793).
Local checks reproduced the failure and verified the restored dependency.
The CI Python suite reported 783 tests with eight skips and no failures.
After the [WSL transfer correction](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#wsl-certification-transfer),
it reported 785 tests with the same eight skips and no failures. Local
Bash checks verified the returned evidence, not a Windows host.

## December 23 qualification follow-up

[Branch certification 8830](https://ci.aurum-studios.com/build/8830)
passed Maven setup on WSL, guide validation and the two core test jobs.
It failed before export because Linux applied the timing smoke timeout
to the full documentation audit. The [local comparison](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#restored-audit-deadline)
reproduced the timeout with a larger input and verified the corrected
deadline with the same audit executable. No release qualification follows
from that local result.

## December 17 component follow-up

The [LOCAL-3 evidence](Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md#typed-support-checkpoint--2026-12-18)
binds typed component support to product `0bf5b685`. Local Apple Swift 6.4.2
root testing passed, with 3,150 tests reported by Swift Testing. The affected
DocC catalogs converted, and the two-module comparison to `411afc1f` found
only additive public API changes. Local Python CI is not green; two issues
reproduce at that base. Independent review, current-base validation and hosted
qualification remain separate from those local results.

## Local 2.0.0 work

The current clean Phase 8 product is
`f00e67126fe79b3b2c5f63435ad5119b76e22777` (tree
`a06078c44869e0c0b0bdbc0913e456ced8f3be2e`). Its Apple Swift
6.4.2/macOS arm64 finite reliability run confirmed all 409,610 eligible
operations across ten 40,961-round arms. Two virtual-week controls and eight
fault rows retained their separate outcomes; the run ended with zero owners,
zero duplicate effects and RSS `withinPolicy`. Descriptor and thread gauges
remain unavailable. The report SHA-256 is
`5b22f9c4d9646e303d4deb02255050355413c110217e715b1ab3ac7a35533f64`,
the launched executable SHA-256 is
`f143c9258ab5b85339fb68a35da17a6cc6fa39729b5cb6996b6bed83206fafe3`,
and its Git-common manifest SHA-256 is
`5ac2392ffca277486225bf43c1bff522315ee4a191037421798623226c519502`.
This is finite local evidence, not the uninterrupted seven-day Linux run or
MiniCarson adoption.

The `f00e` downstream matrix is a reconciled three-attempt composite with
Git-common manifest SHA-256
`4d2c556bc896bc32f9752054cb1d87d4520473186be78677c4de7b76504170c2`;
the budget and parser failures remain separate. The default/native root gates
passed with manifest SHA-256
`a9c3dc641820a670e52f26a8317e378cf9b19d538c942a12412d1df4c04f303b`.
Fifteen disjoint jobs selected 4,641 methods, passed 4,631 and explicitly
excluded ten: two MLS opt-in cases and eight nonrequired CI Python skips. The
source-bound inventory has SHA-256
`b69eb289fbc7b08bcd379b3e67e34341c4bcc3e7e99b68552801ac69eb2ad751`.
No excluded test is counted as a pass. Earlier failed root and downstream
attempts retain their own receipts.

The local T26 Apple Swift 6.4.2 comparison to the reviewed `v1.1.69` source
anchor requires the 2.0.0 major increment. Its compact manifest SHA-256 is
`57af5d805254722ff29e4d0ddfafceff134a26e66678366123f1cd2b5724332f`;
the separate 37-shard candidate symbol-graph archive has SHA-256
`c2d0650791c1b997d14d40316af4bdf7c4a9798b22cebc6ec7abd6200f9340bb`.
Hosted Swift 6.4.1 and binary ABI remain unverified. Two independent `f00e`
clean-export DocC attempts passed strict 33 + 1 + 2 public-module conversion,
36-module merged reference and rendered guide checks. Their Git-common
manifest SHA-256 values are
`04972fc42d22bf85ad7cad5b320e039fa5c3edf812970e98ec4295fdb5b2fdee`
and `c06bb96dc0599ec607068e8528531d447bb8c6badae7d3b085501fe538dc0b55`.
The raw archive bytes differ. Independent semantic comparison passed after
normalizing three generated indexes; its manifest SHA-256 is
`41ea8cf3b688fc5f523a1b9eae47c60f74d8e15e95aaa648984d38e01f513e3a`.
Known compiler warnings were retained and checked separately from strict DocC
diagnostics.

The exact `f00e` documentation tool, CLI and release graph checks passed with
separate observed outer exits. The local TeamCity DSL and nine noncompiler
checks were repeated to capture their previously missing observed outer exits;
these establish only local checks. The standalone documentation site stage
passed with a 34,600-file inventory. The all-16 source-proof audit passed
locally. The official 77-row negative matrix, strict C01–C11 audit,
final documentation revision and candidate seal use separate exact
postcommit receipts. The first independent review
required changes and the second stopped early. The user waived any further
independent review for 2.0.0; the separate waiver receipt has SHA-256
`09a90f30c73fc7fdf18532672a502be3326ffa2b6f8b5067aef11a46553a91ab`.
A waiver is not an acceptance verdict. Hosted
Swift 6.4.1, complete nonpersonal certification, named human TeamCity approval,
publication and MiniCarson adoption remain separate gates. The prior
`71d7ec20` receipts and unsuffixed C2 seal remain historical for their exact
source revision and cannot certify `f00e`.

The earlier 36b finite run, report SHA-256
`2f560efb6807ffaf2d36f6f3144b6d5aa267027ddb58ed464b30a079172724c7`,
was accepted for its own source revision but does not certify `f00e`. Its other
root, API and DocC receipts remain historical.

The earlier accepted T29 **local finite** qualification ran at clean
`f8a34c10b742d961c321a2486c9dc6ef6bf55756` (tree
`83e45ab80e271061673c7023dcf5d1204609e086`) on Apple Swift
6.4.2/macOS 27.2.1 arm64. Each of ten arms confirmed 40,961 eligible
commands (409,610 total) with 655,376 physical typed-effect sends; two
separate virtual-week rows each confirmed 5,040 commands and 20,160 scheduled
ACKs, and eight fault rows preserved their exact blocked/rejected/uncertain
partitions. The real no-product-work interval had two fresh RSS checkpoints at
the same 286,727 completed commands, carrying the seventh arm's joined zero
owner/queue census rather than claiming fresh actor reads. No rate metadata
authority remained live. The samples were 2.105643083 seconds apart; first
recovery advanced to 327,688. Post-idle live RSS grew at most 0.4662%, and
the report classified RSS as `withinPolicy`. Final local owners were zero.
The compact report and identical stdout
are 210,580 bytes, SHA-256
`2334ff5741d235110e1e6a0ea2110f9f34cd8e57c8674e84f2103370e2b269b2`.
The [T29 evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md) retains the
separate accepted-attempt manifest and its rejected predecessor.

The preceding clean `24e0be86` attempt exited zero but is **rejected**: its
quiescence and recovery labels had 40,961 active eligible commands between
them. Its Git-common receipt remains `attempted_invalid_plateau` and does not
qualify AC-V02. Serial traffic did not measure an aged queue; descriptor and
thread gauges remain unavailable. The successful finite qualification is local
and does not qualify hosted Swift 6.4.1, Linux seven-day operation, external
minute samples, MiniCarson, complete-candidate review, certification or release.
This earlier result did not seal T30.

Phase 8 T28 has **local offline** progress and joined-shutdown qualification at
clean implementation `8e7f1dce7b858ee0a5ea979c334dd0df9e582677` (tree
`4f14e19951b64895407ae2a75fa0b41b55307ffd`) on Apple Swift
6.4.2/macOS arm64. The plan's named six-suite selector passed 94 tests;
separately selected first-miss, effect and admission controls passed 16;
held dependency controls passed 11 plus independent held-connect and retry
selectors; real NIO physical-pool/body controls passed four. The first-miss
tests compare a confirmed earlier command with a later held or failed command
on the same READY socket, covering raw and ordered ingestion, local and shared
admission, handler, initial HTTP, original edit, follow-up, missed heartbeat
recovery and lease validation. Joined cleanup, no replacement before held
lease release, quiet-shard behavior, full bounded sink loss, telemetry-off
effect parity and separate HTTP authorities have focused checks. The
[T28 evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-8-t28--bounded-progress-and-joined-shutdown)
separates failed/incomplete early controls from passing exact-candidate logs.

Public source/API inputs were frozen at `3d47bfac83ee034233196235becc4a6790f7c214`.
Fresh symbol graphs and curated reference at `dc32c5b29560e5173e13a823676e8f5d6b4a7310`
passed a strict local 36-module DocC archive; the later diff to the tested
implementation changes only tests. Full curation reported zero drift at
`8e7f1dce`, source preflight covered 12 components/34 root targets and 32
examples, and copyright/diff checks passed. These are local results, not
hosted Swift 6.4.1, other-platform, real Discord, seven-day, consumer or
release qualification. T29's later local finite results are recorded above;
At that T28 point the T30 seal remained open; the later review attempts
and waiver are recorded above.

Phase 7 T27's evaluated SwiftPM graph audit now checks the documented
Mermaid direct edges; its exact `c53f322e5b6dac4130cb01062e8e9971a4af234f`
product passed the 37-test selector and graph audit. T27b's exact
`ebbb591ee0df02bfd436e5498bc194b8e8decd58` product passed the
15-test documentation-site and ten-test symbol-graph selectors. From a
second clean Swift 6.4.2 Git export, the published cold command built
root, Macros and Extensions test modules before graph emission and
strictly merged 33 + 1 + 2 public modules into one 36-module DocC
archive. Independent focused read-only reviews accepted both product
commits. The [Phase 7 exit evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-7-exit--cross-slice-reconciliation)
keeps the first cold root test-module failure and the successful second
export separate. Visual Mermaid appearance and hosted Swift 6.4.1
remain unverified; the separate T28 local result is recorded above.

Phase 7 T26b's local fake-provider checks require schema-2 Certification
proof, the selected macOS TestCore and shipped-source build IDs, matching
stable base and candidate commit, current approved policy and latest published
stable tag, exact Prepare build ID and rearchived source tree. The named
release and certification selectors and Java 21/Maven 3.9 TeamCity DSL
generation passed locally; the two production release entrypoints were not
invoked. The local proof remains on Apple Swift 6.4.2, while hosted CI pins
Swift 6.4.1. Hosted qualification, promotion-time shipped-release recheck
and release approval remain open. [T26b evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md)

Phase 6 independent review accepted exact sealed
`930e30a29bfe7042c9adcc85d307740eb41236a3` against the approved
`ba8fbca7a5ce75215bca20a478b6f4aba99275de` base. Phase 7 T26 uses
the local `v1.1.69` tag as its shipped source anchor. The fresh Apple
Swift 6.4.2/macOS arm64 comparison of 33 root modules requires a major
increment for 2.0.0. The Aurum GitHub connection verified `v1.1.69` as the
latest published stable release on 2026-12-16; promotion must recheck it.
The hosted compiler, platform and promotion checks remain unverified. See the
[release line](Release/release-line.json) and
[task evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md).

Phase 6 T23–T25 have complete **local offline** qualification at clean tested
`ffda7e35cddf50b3d8cef7519a1cde13fc9bf9fe` (tree
`4280f7530bd4f07b8f60604d6acab57d39b3b95b`) against approved
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The named Activity/RPC/Unix
selector passed 80 tests; the complete scripted Node browser suite passed 42.
Native and default Swift 6.4.2/macOS graphs each discovered 3,108 leaves and
reconciled 3,106 passing leaves/10,339 cases across 45 disjoint partitions,
with two declared opt-in MLS/libdave exclusions. The native aggregate preserves
one 60-second Voice fixture timeout in its first attempt before a passing
append-only retry; the default aggregate passed on its first attempt. Fresh
strict DocC merged 36 modules, and configured Python, examples, offline links,
preflight and copyright checks passed. This is a partitioned complete suite,
not an unfiltered single-command Swift test pass. The [Phase 6 evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-6-t23t25--complete-local-qualification)
records exact receipts and limits. Independent Phase 6 review has accepted
the sealed descendant;
device, real browser host, hosted CI, live-provider, sustained, consumer and
release qualification remain open.

Phase 5 T18–T22 and the manager-to-media failure/next-guild integration have
complete **local offline** regression coverage at clean tested
`981e2abc690d6916e04eef76597b071a942abae6` against approved
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. Native and default macOS
Swift 6.4.2 graphs each passed **3,088 executed test leaves/10,318 cases**
across 45 disjoint, structured-event-reconciled partitions. Two predeclared
MLS++/libdave oracle leaves remain opt-in exclusions. All six Phase 5
selectors, the integration leaf and nine earlier preservation selectors map
to passed leaves in both complete inventories. Strict DocC built 36 modules
at the unchanged T22 product; examples, Python/Node helpers, source preflight,
copyright and offline Knowledge Base links passed as scoped in the
[Phase 5 combined gate](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-5-exit-gate--complete-local-qualification).
A [separate independent Phase 5 review](Reviews/LOCAL-2.md#phase-5-accepted-independent-review)
accepted sealed implementation candidate
`e55f09a53c41c54d6d1b7ba33c33a0c3fd01b49a` (tree
`74dc3d298c3b7a4ff61011d730b204703a2dd804`) against the same
approved base. The post-commit Git-common acceptance receipt is
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase5-review-accepted.md`.
The reviewer did not rerun compilation or tests. A later independent
documentation-only follow-up accepted exact review-record commit
`b6d3d9d1290f7ac9ee21ab30bca841859c57375e` for Phase 6 entry; its
Git-common receipt is
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase5-review-doc-followup.md`.
Device, real audio, independent interoperability, hosted CI,
live-provider, sustained, consumer and release qualification remain open.

Phase 5 T20 product `6e070cd59f3e67dc2856eeae4231d2cd8e137a3b`
keeps Voice heartbeat ACKs moving during bounded UDP discovery and frees
partial UDP ownership before fresh Identify. The named pre-fix native
three-suite selector failed four assertions across two tests. The final
focused native matrix passed 14 tests/three suites, including queue limits,
sequence wrap, held discovery and retry cleanup, true Resume and Stop; eight
T19b authorization controls also passed. Fresh strict DocC merged 36 public
modules, examples passed 32 listings, and offline Knowledge Base verification
at the exact product SHA found zero link warnings. The exact combined native
selector and one default VoiceSession run were interrupted after helper stalls
without a failing assertion. Those were incomplete T20-checkpoint attempts;
the complete partitioned Phase 5 gate above now covers their test leaves.
Local device, real-audio, interoperability, hosted and live-provider acceptance
is not established. [T20 evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-5-t20--bounded-voice-control-intake-and-udp-retry)

Phase 4 T15–T17 product `60201b32ccc68bd355c9ae21328494d69aa7651f`
followed the clean Phase 3 `a17b644` tip that the user identified as accepted
by read-only independent review. This checkout has no separate stored Phase 3
acceptance receipt, so the run records preserve that provenance. The approved
base is `ba8fbca7a5ce75215bca20a478b6f4aba99275de`.

On macOS arm64 with Apple Swift 6.4.2/Xcode 27.2, the default root log has
34 passing target summaries totaling **3,050 tests in 358 suites** with two
opt-in MLS interoperability skips. Its shell exit line was not retained after
the session handle expired. The native runner exited `0` and reported the
same **3,050 tests/358 suites**, skips and zero issues. The native T15 selector
passed at source commit `ec8ecbfd949788c2248b36126363e05b4bc5c332`, T16
at `8a656e922d87b784ab5c64b688dd91a4e6f13795`, and T17 at the exact
product `60201b3`. Both complete suites and the nine T03, T07/T08, T10/T10b
and T11–T14 preservation selectors ran at `60201b3`. Python CI helpers passed
749 tests with eight skips; Node passed 38 tests. Source preflight, 32 DocC
examples, offline Knowledge Base links and copyright checks passed. Strict
DocC merged **36 public modules** after a documentation-only symbol-navigation
and link correction at `5e3982b`. Repair `0c0229600a095fcddabbfbe421e10c91077c8037`
then passed a fresh strict 36-module DocC build with rendered abstracts for
`httpReadClosed` and `httpReadCapacityExceeded`.
The [Phase 4 evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-4-checkpoint--combined-local-qualification)
names exact commands, receipts, scope and limits. Independent review of sealed
`bcb8832` required three documentation repairs; the repaired
`dbaf225b69c097a782389501034c8ab083990e55` was independently accepted
in a later Git-common receipt. The [repair evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-4-review-repair--documentation-and-provenance)
records the local checks. Hosted, Linux/device, external-store, live
Discord, sustained, consumer and release qualification remain open.

The independent Phase 3 review of `81252f5c0d4549b05201d6b5546f4017179df562`
returned changes required for a selected Gateway dial socket lost during
cancellation and for the test-provenance sentence below. Repair product
`1d538f77fac0fe66a1c01e8668437834aa7d2eaf` closes and joins the
selected socket before cancellation can escape; deterministic selected-first
cancellation and Stop-order controls passed. Its complete default and native
macOS Swift runners each reported **3,026 tests in 358 suites**, zero issues
and the same two opt-in MLS skips. T03, T07/T08 and T10–T14 preservation
selectors, Python CI helpers, Node, preflight, offline links, copyright and
strict 36-module DocC also passed locally. The exact source-tested SHA and
readable red/green logs are in the
[repair evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-3-review-repair--selected-dial-handoff-and-provenance).
At that checkpoint a fresh independent review of the sealed repair against
approved `ba8fbca7` was next; hosted, other-platform, external-store, live and
release qualification remained open.

Phase 3 T10, T10b and T11–T14 have a clean locally qualified candidate
on `impl/LOCAL2`; the combined checks tested records tip
`c04878fed4c36dd5e419d7c965695233cdebc5b9`, which differs from T14
product `c40c2c9c608d8ed25528641b709bf9eb97314ee3` only in run records.
Default and native macOS Swift runners each reported **3,023 tests in 358
suites**, zero issues and the same two opt-in MLS skips. T03 and T07
preservation selectors passed 97/8 and 34/3; T08 and T10–T14 selectors
passed on the tested `c04878fed4c36dd5e419d7c965695233cdebc5b9`
revision. The reviewed `81252f5c0d4549b05201d6b5546f4017179df562`
tip is its five-file documentation/status descendant. Python CI helpers
passed 749 tests with eight skips, Node 38/38, source preflight 12 components/34 declared targets,
32 DocC example listings, offline KB 30 sources/40 pages with no link warnings,
and strict DocC merged 36 public modules. Macros and extensions passed their
offline package tests. Automatic approval review rejected a DSLBot example
test because this task explicitly excludes consumer work; it was not run.
At that checkpoint fresh independent Phase 3 review of the repair and
other-platform, hosted, external-store, live, consumer, sustained and release
qualification remained open.
[Combined Phase 3 evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-3-checkpoint--combined-local-qualification)

Phase 3 T12 product `29dfa257b429859217005f3b6a2edc5f1a0b7df4`
serialized Gateway lease renewal and validation through a committed but
undelivered replacement. Exact native and default T12 selectors each passed
39 tests in three suites; both T11 regression selectors passed 87 in six.
Four direct-store virtual weeks advanced 20,160 ticks each. The local
controls cover old-ticket equality, capped issuance, Stop and cancellation,
revocation, outage, uncertain remote commit and release failure. External
store integration, hosted qualification, complete Phase 3 gates and independent
review remain open. [T12 evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-3-t12--serialized-lease-publication)

Phase 2 checkpoint 2 qualified local implementation tree
`4a2dd31f71a5f05f0f15dd74090e15b657054026` after T05–T09 and a
test-only complete-429 control alignment. The default and native macOS Swift
runners each passed **2,976 tests in 358 suites** with the same two opt-in
MLS skips. The overlapping T05–T09 selectors passed 63/5, 44/3, 32/3,
77/7 and 67/5 tests/suites; T02's full-runtime pair passed both cases.
The full Python CI-helper suite passed 749 tests with eight skips using host
process visibility and closed-loopback HTTP proxies; an earlier restricted
run had two process-group visibility failures. Node passed 38 tests, source
preflight validated 12 components/34 declared targets, 32 DocC examples and
offline KB links passed, strict DocC merged 36 modules, and the DSLBot,
macro and extension package tests passed. The local checks do not establish
Linux, device, hosted, external-store, consumer or release acceptance.
[Combined checkpoint evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-2-checkpoint-2--combined-local-qualification)

The [consumer comparison](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-0--ac-r22-part-1)
reproduced the shipped exhaustive switch break and executed the audio migration on macOS arm64.
The tag's host validation mismatch remains a historical failure. The approved base had 2,798 passes
and two opt-in MLS skips out of 2,800 discovered tests. No provider release or consumer adoption was checked.

At the [Phase 1 checkpoint](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-1--local-execution),
both accelerated weeks acknowledged 5,040 of 5,040 eligible callbacks, with and without rate headers.
All four header shapes confirmed 6,144 each. Both stable channel arms confirmed 300 of 300.
The native and default macOS runners each reported 2,832 passes and two opt-in MLS skips across 350
suites. Manual-clock and loopback tests exercised reservation expiry and FIFO under contention. These results
leave wall-clock endurance, host incident attribution and live adoption unverified.

The [Phase 1 review rework](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-01-review-rework)
tested retained quota through alias retirement and global window changes, long and late rejections,
and Foundation handoff diagnostics. Both local build systems reported 2,842 passes across 353 suites
with two unprovisioned native MLS tests skipped. Independent review requested further changes.

The [second correction](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#second-phase-1-correction)
preserves uncertainty on forced closure, carries quota across sibling refills, retains known rate
headers on failed response transfer and reports pre-submission pool exhaustion. Both local runners
passed 2,856 functions with two MLS skips and 9,742 executed cases each. The independent adapter
matrix went from 18 early grants to zero in 48 scenarios. These are local implementation checks.
Independent review returned **CHANGES REQUIRED** on this checkpoint.

The [third correction](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#third-phase-1-correction)
checks response framing and upload completion on both adapters. It preserves measured rate
limits through migration, handles repeated fields and rechecks transient sibling conflicts.
On product `c7187ad`, both local runners passed 2,887 functions with 9,955 executed cases
and the same two native MLS skips. Both matrices held every required restriction with zero
early grants across 48 original and 220 additional scenarios per runner. The receipt retains
the raw waiter timing and the synchronized comparison separately. These local results and
the documentation-only changes above the product await fresh independent review.

The [fourth Phase 1 correction](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#fourth-phase-1-correction)
adds D1–D6 regressions for original response completion, unresolved rate debits,
late former-hash protection, parked peer arrival, count-only migration and
body-derived 429 restrictions. Each finding failed on rejected `9d921611`
with its permanent test input. Product `6002137` passed the focused gate,
the full default Swift runner (2,891 selected tests, two MLS skips) and the
native runner (2,902 selected tests, the same two skips) on macOS arm64 with
Swift 6.4.2. The 36-module DocC archive, configured Python CI unit suite,
browser Node tests and offline source/documentation checks passed locally.
The exact log digests and earlier sandbox/DocC setup failures are in the run
evidence. Independent acceptance and hosted or consumer qualification remain open.

The [fifth Phase 1 review repair](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#fifth-phase-1-review-repair)
at product `6db3c38` covers native response caps, a separate interaction send
cutoff, bodyless response framing and per-chunk 429 bounds. Each new behavior
had a failing local control on the rejected or intermediate product. The final
native and default Swift runners each passed 2,907 selected tests in 357 suites,
with the same two opt-in MLS skips. The configured Python CI helpers passed
749 tests with eight skips, the browser bridge passed 38 tests, source preflight
and 32 DocC examples passed, and strict DocC conversion merged 36 public
modules. This is local Mac qualification; exact-candidate independent review,
Linux, hosted, device, external store, wall-clock soak and consumer checks remain open.

The [sixth Phase 1 review repair](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#sixth-phase-1-review-repair)
at product `9811f9b` closes built-in shared rate admission when a final 429
body is unresolved, retains permanent closure after unreadable evidence and
revokes affected pregranted first writes after a complete restrictive 429.
The gate rechecks its inclusive deadline at the shared claim. On the final
source tree the native runner passed 2,917 tests in 357 suites; the default
runner's 34 runs totaled the same 2,917 tests and 357 suites. Each skipped the
same two opt-in MLS tests. Offline Python helpers passed 749 tests with eight
skips; Node passed 38, source preflight and 32 DocC examples passed, and strict
DocC merged 36 public modules. Foundation's fence begins when its asynchronous
URLSession response tuple becomes visible; earlier native head receipt and
external-store pre-completion fencing remain unqualified. Independent exact-SHA
source and record review accepted product `9811f9b` and record tip `c4431ad` for
the local Phase 2 entry gate. Hosted and consumer acceptance remain open.

The [Phase 2 T08 local receipt](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-2-t08--deadline-aware-trusted-admission)
binds the original two failing controls at pre-fix `3b14748` to clean
product `88a87e0`. The exact native seven-suite selector passed 77 tests;
the T07 split regression selector passed 26 after correcting a Stop race.
The local O/M/A/P pressure matrix covered four singles, six pairs and all
four together, with a separate ambiguous-loss arm. The offline DSLBot
consumer passed three tests, source preflight and 32 DocC examples passed,
and strict DocC merged 36 modules. These are macOS arm64 scripted checks;
the full combined Swift runners remain for T09. Async generation observation
still leaves a last-check-to-physical-write interval for T11 qualification.

## Native TeamCity benchmarks

Independent source review accepted DKIT-14 candidate
`4346f963ab89aadae1d7df4f984571a8f488c09d` against
`ab2d7e16f97b4fb5599b4f592aa110df84d3bd67`. On macOS ARM64, the exact candidate
passed 739 CI tooling tests with eight skipped, 98 wrapper tests, source
preflight and documentation checks. Cleanup regressions verified that unsafe
rows are withheld and confirmed-closed failures retain bounded diagnostics.
The local macOS launch retained failure artifacts when native preflight found
Swift 6.4.2 and required 6.4.1. All 16 default rows stopped before measurement.

During source review, TeamCity still reported settings from the base. The
original macOS failure remains unattributed. The hosted pilot still needs
paired default runs on the same source revision, retrievable artifacts and
a hosted failure witness before the final legacy job is retired.
[Run evidence](Tasks/DKIT-14/20261207T043708Z/EVIDENCE.md) ·
[Independent source review](Reviews/DKIT-14.md#accepted-source-review) ·
[Hosted rollout](TeamCitySetup.md#roll-out-the-benchmark-jobs)

## Voice Gateway Hello version

DKIT-8's focused offline suites passed 85 tests on macOS with Swift 6.4.2.
The suites exercised explicit and omitted v8 Hello on initial connections and
Resume, malformed and incompatible advertisements, heartbeat/ACK sequence
handling, DAVE reauthorization, terminal diagnostics and resource cleanup.
The scripted evidence covers the expected wire behavior without a live peer.
[Voice session guide](VoiceSessions.md#session-supervision-and-secure-composition) ·
[DKIT-8 evidence](Tasks/DKIT-8/20261206T142317Z/EVIDENCE.md)


## Application Identity lookup compatibility

DKIT-7 recorded Discord's required `user_id` field for both lookup routes and
verified that older responses still decode to `.absent`. The macOS arm64
run at `6326ef78cf73cd1d1db12ae7d7b74faff406c5ea` passed
35 focused tests and reported 2,744 tests across 342 suites with one opt-in
interoperability skip. Strict DocC conversion merged 36 public modules and
verified nine affected rendered pages. The compiler API snapshot matched the
approved base byte for byte. The documentation checkpoint clarifies owning
bot and user consent for both lookup routes and uses the exact wire names for
the two provider identifiers. [DKIT-7 evidence](Tasks/DKIT-7/20261206T142252Z/EVIDENCE.md#phase-2--candidate-validation) ·
[Independent review](Reviews/DKIT-7.md)

## OAuth client authentication

Independent review accepted `8171ebfe7ff87e9f274c0910ea948b56e8f12ab4`.
The exact candidate passed 102 focused Swift tests in 12 suites. They covered
legacy factory inference, all five named descriptor factories, authentication
placement, S256 binding, revocation, redaction and bounded retry behavior.
The full serial macOS arm64 run on Swift 6.4.2 reported 2,747 tests in
343 suites with one opt-in MLS++ interoperability skip. A separate concurrent
attempt reported 62 issues, including deadline failures. The OAuthApp build,
approved-base API comparison and strict 33-module root DocC conversion passed.

The 89 focused tests and the full run reporting 2,745 tests in 342 suites
belong to the earlier blocked checkpoint
`5487ecc6d8f56e801355dbfe16951812f32f6521`. Hosted and authenticated Discord
qualification remain pending.
[OAuth parity and provenance](Parity/changes/2026-12-06-oauth-client-authentication.md) ·
[Independent review](Reviews/DKIT-6.md) ·
[DKIT-6 evidence](Tasks/DKIT-6/20261206T142235Z/EVIDENCE.md)

## Voice Gateway receive selection

DKIT-9 adds an opt-in whole-map media selection after Voice Gateway Ready.
The focused checks passed 80 tests, including stale writes, manual
reapplication after Resumed and the receive-all default on a fresh session.
Apple Swift 6.4.2 built and tested product commit
`b48eba66ba853874f761358ed3a5bbe63eba5280` on arm64 macOS. The Swift
package run reported 2,749 tests across 342 suites, with the opt-in MLS++
interoperability fixture skipped. The supervised DocC example type-checked
against the same DiscordVoice module. The API snapshot against the approved
base showed seven additions, with existing DiscordVoice signatures and
relationships preserved. All six reviewed release baseline comparisons
accepted the 0.20.0 candidate. Strict DocC conversion merged all 36 public
module archives and verified eight links in the rendered selection guide
and API navigation. Scripted peers establish the client contract. Live
Discord delivery and server retention across Resume remain unverified. [DKIT-9 evidence](Tasks/DKIT-9/20261206T142416Z/EVIDENCE.md)

The DKIT-9 review rework verified selection rejection while the retiring
socket could still accept writes and the write reservation was free.
The affected DocC archive shows how to refresh authenticated SSRC bindings
and recover when cancellation or deadline expiry closes the shared socket.
[Review rework evidence](Tasks/DKIT-9/20261206T142416Z/EVIDENCE.md#review-rework)

The documentation checkpoint describes how a supervised caller can observe
initial Voice Gateway Ready and submit a selection before media authorization.
It links the offline VoiceBot example to that supervised path.
[Documentation checks](Tasks/DKIT-9/20261206T142416Z/EVIDENCE.md#documentation-checkpoint)

## DAVE proposal batch transactions

DKIT-10 exercised proposal append and revoke rollback through real MLS and
DAVE Voice peers, including preservation and selection of the exact earlier
candidate and a subsequent successful batch. The pinned libdave suite passed
16 cases. The scoped DAVE, MLS and Voice run reported 269 tests across 34
suites on macOS 27.2.1 arm64, including one opt-in MLS++ skip. The exact
implementation source was committed at
`0d781f8ba885c29fe834e2f13746afee6bbd58cf`. Those results cover the initial
implementation. Independent review blocked candidate
`2f31a430bdac25dcf4ec2948108b2b41bc635a5a` on the supervised Voice output limit.
Independent review accepted repair `74a5b67011fde427efb7dc2681ea8420e3e49115`.
The focused rerun reported 272 DAVE, MLS and Voice cases across 35 suites,
with one opt-in standalone MLS++ skip. It verified the supervised output
limit before publication, partial multi-revoke through commit selection, and
the distinct self-removal result. The run evidence records the test scope
and remaining qualification.
[Parity record](Parity/changes/2026-12-06-dave-proposal-batches.md) ·
[Independent review](Reviews/DKIT-10.md) ·
[DKIT-10 evidence](Tasks/DKIT-10/20261206T142329Z/EVIDENCE.md)

## Game deauthorization and relationships

DKIT-11 documents which game relationships Discord removes or transfers after
permanent deauthorization. The guides distinguish local cleanup, request
acknowledgement and Discord's asynchronous migration. The temporary-ban
exception applies to game relationships that cannot transfer.
[Parity coverage](Parity/coverage.md#social-game-deauthorization)

On macOS arm64, the accepted candidate `5fa8b2c301005e4214b2cc643178682f5e1b4c2b`
passed strict DocC conversion for 36 public modules and rendered both guide
paths. SwiftPM's graph export reported a generated test-wrapper error for
each package. The complete public library graphs were verified before
conversion. The independent review also verified all 32 existing DocC
listings, Markdown links and fragments, and exact-revision local Knowledge
Base verification.

The Documentation checkpoint corrects the private unmerge helper's contract
and adds the review and readiness records. Its native-reference evidence is
attributed to the accepted candidate. The checkpoint verifies the private
comment delta and reruns the applicable documentation checks against the
sealed source. Hosted certification and live Discord behavior have separate
verification gates. [Independent review](Reviews/DKIT-11.md) ·
[Run evidence](Tasks/DKIT-11/20261206T142421Z/EVIDENCE.md#documentation-checkpoint)

## DAVE same-epoch selection

The pinned native libdave reference passed its earlier, latest, revoked and
bounded candidate tests. In the mixed Swift/libdave fixture, the baseline failed
only the earlier local selection. Both choices passed with retention, with the
independent established member and invited member agreeing on the selected epoch
state. [Scope and provenance](Parity/changes/2026-12-06-dave-candidate-selection.md) · [Independent review](Reviews/DKIT-13.md)

## December 6 UTC upstream maintenance and compatibility

DKIT-12 binds all 29 maintained sources to the reviewed snapshot. The local
freshness check accepted the December 13 UTC deadline and rejected December 14
as overdue. Inventory, parity and generation checks passed.
[Upstream maintenance review](Parity/changes/2026-12-06-upstream-review.md)

The macOS run at `f59ab667bba34211793b05ad73b5f2fc0afdffb7` reported 2,732 Swift
tests across 342 suites, with one opt-in MLS++ interoperability skip. Strict
DocC conversion merged 36 public modules and verified the six affected symbol
links. Hosted certification and live Discord qualification remain separate.
[DKIT-12 evidence](Tasks/DKIT-12/20261206T070232Z/EVIDENCE.md) ·
[Independent review](Reviews/DKIT-12.md)

## Shared Text Display budget

The independently reviewed DKIT-4 candidate
`687b38c77dfa802edc08ece211b99e4c4474e373` applies one budget across each outgoing message or
modal. The local macOS run verified the inclusive boundary, 12 typed HTTP
routes, immediate and deferred builders, and inbound compatibility.
DiscordKit counts Unicode scalars. Discord's live counting convention
remains unverified. [DKIT-4 evidence](Tasks/DKIT-4/20261206T142235Z/EVIDENCE.md) ·
[Independent review](Reviews/DKIT-4.md)

## Message actor decoding

The DKIT-2 Swift build and all 35 focused tests passed on macOS 27.2.1 arm64.
The public API comparison against the approved base showed two additions,
`Message.actor` and `GatewayMessageUpdate.actor`. Strict DocC conversion
merged 36 public module archives from verified library graphs. Both actor
references rendered and resolved from their parent pages.

The initial candidate reproduced the base's `hostNUL` failure and inherited
parity expiry. The full Swift package run at
`91a2269362e0f9e5db3e7cec5cce8b1e8822a7f5` passed and reported 2,731 tests across
342 suites. The opt-in native MLS++ interoperability test was skipped because
`DISCORDKIT_DAVE_INTEROP_EXECUTABLE` was unset.

Current-date inventory, generation and parity validation passed, and strict
DocC conversion merged a new 36-module archive. The repairs retain the 30-day
policy and give all 57 inherited sources individual verification evidence.
[DKIT-2 evidence](Tasks/DKIT-2/20261206T020349Z/EVIDENCE.md#repair-validation)

## Blank workflow and repository guidance sync

The follow-up audit found that the earlier sync retained the single-branch
Air workflow. The new guidance follows Blank `0335665` for phase workspaces,
per-key task records and the applicable repository and service conventions.
The reviewed candidate passed the Git fixture, 697 Python tests with eight
skips, 38 browser tests and the exact-revision Knowledge Base rendering.
The upstream maintenance freshness check still reports the baseline overdue
review. [Audit and verification](Tasks/LOCAL-1/20261206T021405Z/EVIDENCE.md) ·
[Independent review](Reviews/LOCAL-1.md)

## Initial Blank guidance alignment

DiscordKit's local candidate based on `a1e8cdce9fc29184c852f9094a6c433fcfffb135`
adopted selected engineering, documentation and CI guidance from Blank
`033566585c76f97b31c758009067689e36cc6ecf`. Both revisions matched their
respective GitHub default branches at the time of comparison.

| Check | Local result |
| --- | --- |
| TeamCity DSL 2026.2, Maven 3.9.11 and Java 21 | Generated baseline and candidate settings both with the default context and with release publishing configured. Differences were limited to display labels. The 15 default and 17 release-enabled classic configurations, four pipelines, nine pipeline jobs and 19 required certification receipts matched. |
| SwiftPM and package boundaries | Apple Swift 6.4.2 evaluated 29 tracked manifests and resolved the root with its committed pins. The release graph and product isolation audit passed. Git ignore checks confirmed that new package inputs and shared SwiftPM settings are visible and local build and install output stays ignored. |
| Repository helpers and browser bridge | Python 3.14.0 ran 701 CI helper tests, with 693 passed and eight skipped. Node 24.22.3 ran 38 browser tests, all passed. Source preflight and all 32 DocC example snapshots passed. |
| Knowledge Base | The working-copy renderer planned 36 pages from 30 sources with zero link warnings. YouTrack resolved the DiscordKit project and Overview article to `DKIT` and `DKIT-A-1`. |

The existing TeamCity run on `a1e8cdc` stopped when the Linux tooling build
reached its 20-minute cold compilation deadline. The required maintenance audit
also reports an overdue upstream review when run locally. The source alignment
retains both gates. Exact-candidate hosted certification and Knowledge Base
publication have separate verification.
[TeamCity certification 6374](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_Certification/6374)
· [Linux tooling build 6362](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_LinuxBuildTooling/6362?buildTab=buildLog)

Verify the versioned settings import and Knowledge Base publication against their
committed candidate. [TeamCity settings verification](TeamCitySetup.md#import-the-teamcity-project)
· [Knowledge Base verification](YouTrack/Knowledge-Base.md#verify-the-project-and-preview)

The initial sync retained the single-branch Air workflow.
[LOCAL-1](Plans/LOCAL-1.md) records the subsequent phase-branch adoption and
full generated-guidance audit.

## Trusted Gateway busy response

DKIT-1 adds an opt-in private busy reply when normal Gateway command
admission is full. On macOS arm64, Apple Swift 6.4.2 verified the local
and shared saturation cases, original receipt deadline, one-attempt
delivery, uncertainty and joined cleanup at
`9389a83d0da6ff3a3c2ab4d9f998b1317df52269`. All 54 focused tests passed.
The full package run reported one HTTP host-validation failure among
2,723 tests. The identical failure reproduced on the exact base.
Strict DiscordBotDSL DocC conversion and the documentation examples
passed. Hosted qualification and release remain pending.

The DKIT-1 review repair verifies Stop and receipt expiry while busy
callbacks wait for REST admission, preserved uncertainty after
submission, and validation of both context-menu command families at
`b3265336207dce7b64e4b656e5eea8f9d9556353`. The affected
Swift checks passed 115 tests, followed by 63 timing, cleanup, decode
and command-family checks. All three repeated regression runs,
strict DocC conversion and the documentation examples passed.

The documentation checkpoint carries forward the reviewed implementation at
`55d168559e0d61d320d7a4269a94410d08fabfbd`. The exact
HostingModules snippet type-checked after the DiscordBotDSL build.
Strict DocC conversion and rendered navigation, the 32 example listings
and the curated Knowledge Base check passed.
[DKIT-1 evidence](Tasks/DKIT-1/20261205T172741Z/EVIDENCE.md)

## Typed message audio previews

DKIT-3's repaired product passed the full Swift suite, strict DocC conversion,
and current-date parity checks on arm64 macOS. The NIO malformed-host regression
passes after validating the decoded host before connection admission. The parity
audit uses a verified refresh of the inherited source pins and a separate
reviewed audio-preview pin. [DKIT-3 triage evidence](Tasks/DKIT-3/20261206T055046Z/EVIDENCE.md#triage-checkpoint)

## GitHub release preparation DNS failure

On November 25, 2026, Prepare GitHub release #5 failed on a DNS lookup and the
publish job failed to start. The Linux agent subsequently resolved both GitHub
hosts and reached the repository API. Prepare #6 reused Offline certification
#2 for `e7e8c63b3dcc7881339dfb653fc8ea50a4686d41` and retained the source archive,
checksum and manifest for `v1.2+2`. Publication remains subject to TeamCity
approval. [Failed preparation](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_PrepareRelease/4345) ·
[Successful retry and artifacts](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_PrepareRelease/4412?buildTab=artifacts)

The local patch adds two attempts after a DNS failure on a TeamCity GitHub API
read. The regression fixtures reproduced the original lookup failure and
verified recovery, persistent error reporting, proxy handling and a single
attempt for writes. All 47 focused release tests passed on macOS with Python
3.14.0. The full CI helper suite ran 701 tests with six skips. The local
documentation verification reported zero link warnings. The hosted retry used
the existing release tooling.

## Mixed-load cache expiration

On November 24, 2026, the macOS package job for certification 3962 ran
`completeMixedCycle()` on `5e0a6ae5` and recorded zero cache expirations.
Overflow can reject the scheduled arrivals that advance the fixture clock.
Each band now advances the clock on its first arrival, which has a waiting
worker, and retains the periodic advances during the band.
[macOS package job 3959](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_MacTestTooling/3959?buildTab=buildLog) ·
[Mixed-load procedure](../Tools/DiscordKitLoadTests/README.md#performance-phase-10-integration-and-recovery)

Local validation on macOS 27.0.1 ARM64 used Swift 6.4.2 and the resolved
dependency versions. The four `Phase10TimingTests` passed, followed by all
161 load-tool package tests. Three additional filtered `completeMixedCycle()`
runs passed. Hosted certification of the repair is pending.

## Offline certification DocC retry repair

On November 24, 2026, the certification chain reached the macOS DocC export
with 21 successful prerequisites. The export stopped when the archive join
encountered `documentation-inputs/root.tar.gz` left by an earlier run. The
pipeline preserves incoming artifacts in incremental checkouts. The repair
allows this job to replace its reconstructed archives after verifying the
current same-chain parts. [Certification 3933](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_Certification/3933) ·
[DocC export 3936](https://ci.aurum-studios.com/pipeline/DiscordKit_CandidateExports/3932?job=3936&tab=log)

Local validation on macOS used base `738eb697315921ad31e785485f04fd2285f0974f`.
The repair passed independent review.

| Check | Result |
| --- | --- |
| Maven 3.9.11, Java 21 and TeamCity DSL 2026.2 | `mvn -o -f .teamcity/pom.xml teamcity-configs:generate` passed for the base and the repair. Generated settings differed only in the three DocC joins, and both generated scripts passed Bash syntax validation. |
| Incremental checkout | The generated base commands reproduced the hosted failure on a second run. The repair joined fresh fixtures for all three inputs on two retries. Corrupt parts withheld the export receipt and preserved the previous complete archive. |
| Certification receipt fixture | The generated classic gate accepted 19 matching fixture receipts and recorded the verified archive SHA-256. |
| CI helpers | `python3 -m unittest discover -s Tools/ci` ran 698 tests, with 692 passed and six skipped. |

Hosted qualification of the repair remains pending a new Offline certification
run on the published revision.

## TeamCity and YouTrack migration

The migration uses Aurum Studios Blank at `deded696cb08f13a64c56c13076cbc4ec2778cf4`
and starts from DiscordKit `8bfc38b5d6956340442cb7e92e66678f25176846`. This record
covers the uncommitted migration candidate checked on November 21, 2026.

| Area | Evidence | Hosted acceptance |
| --- | --- | --- |
| GitHub Actions | GitHub accepted the repository-level disable request. Policy read-back returned `enabled=false`. Follow-up run queries found zero active or queued runs. | Repository shutdown verified. The working-copy workflow removal still awaits source integration. |
| TeamCity configuration | `mvn -f .teamcity/pom.xml teamcity-configs:generate` passed with Maven 3.9.11, Java 21.0.11 and the Aurum server plugin API. Generated 69 default configurations and 71 with release and integration settings. Both variants had 59 required same-chain receipts. Generated shell syntax passed, and the DocC artifact was present in both variants. | Import authenticated project settings, qualify the three agents and run both lanes. |
| CI helpers | `python3 -m unittest discover -s Tools/ci` ran 671 tests. 663 passed, 6 skipped, and 2 unchanged process-group tests failed where the macOS sandbox limits process visibility. All 40 focused release tests passed. Source preflight and upstream maintenance checks passed. The next upstream review is due November 28. | Check same-chain artifacts and exact-SHA certification on TeamCity. |
| Browser and docs | All 38 Node browser tests and 32 DocC example snapshots validated locally. The DocC site remains a certification artifact. | Render and retain the full site in the macOS chain. Its publishing destination is pending. |
| YouTrack | Air configuration records YouTrack as the tracker. GitHub reported zero open issues. Project key, State mapping and Knowledge Base publication are pending. | Authenticate, discover the project, verify schema and issue links, and confirm the library audience. |
| Release | The TeamCity workflow prepares exact-SHA assets and uses a named approver and the build-scoped GitHub App credential for publication. | Connect the approved App, verify hosted certification read-back and qualify the deployment. |

TeamCity project discovery and YouTrack administration returned HTTP 401 without
authenticated access. Native platform execution, release qualification and
Knowledge Base publication remain pending. [Service setup](TeamCitySetup.md) ·
[CI coverage](CI.md)
