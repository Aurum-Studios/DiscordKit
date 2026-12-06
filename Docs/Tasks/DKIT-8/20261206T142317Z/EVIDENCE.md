<!-- copyright:begin
File: Docs/Tasks/DKIT-8/20261206T142317Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-8 evidence

## Baseline and acceptance coverage

Observed December 6, 2026, on `9abd9d2ee0aba8458e93eba67465ac93e869c185` after
fetching `origin/main` and verifying the advertised default branch.
[Plan and acceptance criteria](../../../Plans/DKIT-8.md#acceptance-criteria)

| ID | Planning evidence and gap |
| --- | --- |
| DKIT-8-AC1 | Supervisor URL and frame constant both select v8. The common reducer ignores Hello `v` on both initial and reconnect paths. Direct and supervised omitted-field callers were identified. Candidate coverage is pending. |
| DKIT-8-AC2 | Reducer validates heartbeat interval before emitting an effect. Its receive operation commits only on success, but there is no reported-version validation or diagnostic. Rejection regression checks are pending. |
| DKIT-8-AC3 | Existing deterministic reducer and session checks cover Identify, exact ACK, sequence sentinel/wrap, buffered Resume and retained media. The added explicit-v8 and mixed-generation cases are pending. |
| DKIT-8-AC4 | The supervisor already joins terminal children and releases owned resources. Retry is scoped to connection loss or missed ACK. A malformed or mismatched version does not currently exercise terminal cleanup. Candidate cleanup and DAVE checks are pending. |
| DKIT-8-AC5 | The guides describe v8 and the voice-control inventory records the reported-version gap. Behavior, symbol docs, inventory and DocC verification are scheduled in the plan. |

## Verification and handoff

- Traced the current callers and offline fixtures against the exact base.
  Discord's protocol documentation confirms Hello `d.v` and the v8
  requirements for sequence acknowledgement on Heartbeat and Resume.
  [Voice versioning](https://docs.discord.com/developers/topics/voice-connections#voice-gateway-versioning) ·
  [Buffered resume](https://docs.discord.com/developers/topics/voice-connections#buffered-resume)
- The existing [offline TeamCity certification](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_Certification/6906)
  records a successful run for the exact base. Its saved receipt is under
  `dkit-receipts/DKIT-3/20261206T055046Z/certification/verified-certification.json`
  in Git-common storage. It is baseline evidence. The planning checkout did
  not rerun Swift builds, Swift tests or DocC, and no DKIT-8 implementation
  or live Discord acceptance has been verified.
- The post-commit handoff in Git-common storage records scoped path,
  whitespace, notice, Markdown navigation and tracker read-back results
  for the plan SHA. Review, integration, delivery and final cleanup are
  held at their respective gates.

## Resource disposition

Planning used a Git worktree from the verified base and read-only analysis.
At preflight, the host volume had about 315 GiB free. The existing SwiftPM
cache measured 213 MiB and was observed without taking ownership. Swift
compilers were already active and the plan stage allocated no build, test
or DocC scratch. The standard checkout's branch, HEAD and index were
observed clean. The handoff records final verification and the retained
planning ref and checkout.

## Phase 1 · Reproduce the gap and validate Hello

On December 6 UTC, Apple Swift 6.4.2 and Xcode 27.2 built the pinned SwiftPM graph
with two jobs. The baseline was `473d5a0a0e04dde4485893bd6f651f92d1058468`
plus the reducer regression tests, with the approved base's product source.
The focused Voice, manager and DAVE command ran with `--no-parallel`.
The 13 invalid advertisements produced 78 failed assertions in the new
regression test, all from acceptance and state changes on initial and resumed
connections. The pre-existing focused tests passed, including the 16 DAVE tests.
The baseline Python suite reported 705 tests with eight skips and no failures.
All 38 browser checks and 32 DocC example snapshots passed.

The reducer and supervisor share a single exact version check. The supervisor
uses the same v8 constant in the URL, reports a fixed failure reason and
preserves the existing public `invalidPayload` classification. The direct
Voice guide, supervisor guide, DocC guide, declaration comments, and changelog
record the behavior. Implementation receipts and commands are in the Git-common
`dkit-receipts/DKIT-8/20261206T142317Z/validation/` directory.

The same reducer assertions passed with the fix, including the mixed
explicit/omitted paths. The pinned focused frame and reducer run passed
all 26 tests in two suites. This covers AC1 and AC2 at the reducer
boundary. The scripted supervisor and cleanup checks follow in Phase 2.

## Phase 2 · Scripted connections and cleanup

The pinned focused Voice/manager/DAVE run passed 85 tests across six suites.
The session cases exercised four explicit/omitted version pairings and 24
rejections across both connection generations. They checked secure v8 URLs,
Identify fields, v8 heartbeat/ACK and wrapped Resume payloads, single protocol
selection, DAVE reauthorization, and preservation of RTP/AEAD counters.
Rejected sockets sent no control frames, opened no further connections and
released their owned resources. The diagnostics preserved the public failure
and excluded fixture payloads, endpoint and credentials. Both capability JSON
files parsed and the `voice-control` change retained the partial coverage and
qualification gates. The compiled public DiscordVoice comparison across
376 symbols found no declaration or relationship changes.

## Phase 3 · Candidate validation

The full validation checkpoint was `a2ebbd8b53c55a6c6509f7748066fbd644f204f2` on December 6 UTC.
Apple Swift 6.4.2 and Xcode 27.2 on arm64 macOS used the checked-in SwiftPM
pins, two build jobs and serial test execution. Command and exit receipts
are under `validation/` in this run's Git-common receipt directory.

| Check | Result |
| --- | --- |
| Pinned SwiftPM build and full test suite | Pass. Swift Testing reported 2,743 tests in 342 suites with the opt-in native MLS++ interoperability case skipped. |
| Curated Python and browser checks | Pass. 705 Python tests with eight skips and 38 browser tests. |
| Examples and offline Knowledge Base | Pass. 32 DocC listings, 30 curated sources and 36 planned Knowledge Base pages with zero link warnings. |
| Inventory, generation and parity | Pass at the current UTC audit date. The generator verified five byte-identical artifacts. The Voice capability and history JSON also parsed independently. |
| Public DiscordVoice API | Pass. The compiled comparison covered 376 public symbols and their relationships and matched the baseline. |
| Strict archive and navigation | Pass. Reused exact-candidate root library modules for graph extraction. SwiftPM's two authoring packages emitted all public library graphs and reported only the known synthetic test-module graph errors. Normalized the verified library graph set and converted and merged 36 modules with strict warnings and analysis. Inspected rendered Voice guide, session, reducer and failure navigation. |
| Supplemental Markdown and repository hygiene | Pass. Checked 34 added local links including 10 fragments, notices and the committed diff. |

### Acceptance coverage

| ID | Verified outcome |
| --- | --- |
| DKIT-8-AC1 | The URL and Hello check share the v8 constant. Mixed explicit and omitted reports work on both socket generations. |
| DKIT-8-AC2 | All reducer and scripted malformed/incompatible cases fail before state or handshake effects, with the public error and a redacted reason. |
| DKIT-8-AC3 | Identify, nonce ACK, sequence sentinel and wrap, and buffered Resume use the v8 wire shapes. Resume retains the pipeline and counters and revalidates E2EE readiness. |
| DKIT-8-AC4 | The rejected socket sends no control frames, extra retries stay unused, and terminal ownership cleanup joins and releases socket, media, UDP and DAVE resources as applicable. Manager and DAVE lifecycle suites pass. |
| DKIT-8-AC5 | Updated Voice guides, declaration contracts, changelog and dated capability evidence. Strict archive and rendered links confirm the documented boundary. |

The final record checkpoint contains stage and evidence updates. Its exact
review SHA, narrow diff verification, resource disposition and tracker receipt
are in the Git-common review handoff. Independent source review, hosted
certification, live Discord, and native MLS++ interoperability remain separate
qualification steps.

## Documentation checkpoint

The Documentation checkout starts at the independently accepted implementation
candidate `f8684b845a115ff73bfa2c82a089a2b243c9567e`. The [review record](../../../Reviews/DKIT-8.md)
links that decision to the approved base. The new Voice guide section
explains the terminal error, fixed diagnostic fields, managed-session failure
accounting and recovery through a fresh join. The DocC guide links the version
constant, reducer, run method and failure case. The changelog and offline
VoiceBot example point readers to the relevant guide and scripted checks.

The checkpoint uses Markdown and preserves the Swift sources, symbol contracts,
example implementation, dependencies and build configuration. Earlier tested
code evidence applies to the same product inputs. Native reference validation
reuses the retained Swift 6.4.2 DiscordVoice symbol graph from the accepted
source and converts the affected catalog with strict diagnostics. Its curation,
rendered references, local documentation links, example listings, exact-revision
Knowledge Base preview, notices and diff checks are recorded under
`dkit-receipts/DKIT-8/20261206T142317Z/docs/` in Git-common storage. The exact
final independent review and readiness receipt remain there to preserve the seal.
