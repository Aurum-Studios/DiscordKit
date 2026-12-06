<!-- copyright:begin
File: Docs/Plans/DKIT-13.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-13 · Preserve applicable same-epoch DAVE commit candidates for selection

## Identity and approval

| Record | Value |
| --- | --- |
| Issue | [DKIT-13](https://issues.aurum-studios.com/issue/DKIT-13), scope read at tracker revision `2026-12-06 02:04:07` |
| Run | [20261206T142423Z](../Tasks/DKIT-13/20261206T142423Z/STATE.md) |
| Repository and base | [Aurum-Studios/DiscordKit](https://github.com/Aurum-Studios/DiscordKit), default `origin/main` at `9abd9d2ee0aba8458e93eba67465ac93e869c185` |
| Workspace | `DKIT13`, ref and relative worktree path `plan/DKIT13` |
| Approval | Pending explicit approval of the exact plan SHA in the handoff |

## Baseline and scope

- `MLSGroup` stores one signed Commit, its optional Welcome and its next epoch
  state. A novel proposal append or a known revoke clears that slot. Unchanged
  input replays the prepared bytes. The exact current local echo can advance
  even at epoch zero. An older local echo misses the slot and the remote path
  rejects self-sent commits. Remote validation already requires unique references
  covering the complete current proposal set. [MLSGroup](../../Sources/DiscordMLS/MLSGroup.swift)
- The production Voice receive loop dispatches through `DAVEVoiceSession` to
  `DAVEProtocolSession`. Opcode 27 applies proposal mutations and prepares opcode
  28. Opcode 29 selects an MLS Commit. An accepted selection prepares one epoch
  for Ready (23) and Execute (22), with immediate activation for transition zero.
  Invalid selection takes the existing Invalid Commit/Welcome and fresh
  KeyPackage recovery path (31, 26). Authenticated local removal generates a
  fresh KeyPackage (26). [VoiceSession](../../Sources/DiscordVoice/VoiceSession.swift) ·
  [DAVEVoiceSession](../../Sources/DiscordDAVE/VoiceSessionDAVE.swift) ·
  [DAVEProtocolSession](../../Sources/DiscordDAVE/DAVEProtocolSession.swift)
- `initialCandidateRevocationAndExactSelfEcho` currently expects the first B-only
  candidate to fail after Add C is revoked. At that point the first B-only
  candidate and the new B-only candidate both cover the current proposal set.
  Revoking C instead makes the B+C candidate inapplicable. The existing pinned
  Cisco MLS++ oracle checks initial Commit framing, signatures and a Welcome
  join. It lacks libdave session selection and established-epoch membership MAC
  coverage. [DAVE lifecycle test](../../Tests/DiscordDAVETests/DAVESessionLifecycleTests.swift) ·
  [Existing oracle](../../Tools/DAVEInterop/README.md)

Use the shipped libdave `v1.3.0/cpp` commit
`b5463c443df74db75a713c775b09a847621e6d62`, which includes candidate retention
change `785b86ba92498b719f8cdb320b1653cf53657794`. The release retains 16
outbound candidate states in creation order. It authenticates the selected
message and requires unique references matching the current queue. A revoked
reference makes its candidate inapplicable while absent. Authenticated reappend
of that exact proposal can restore applicability while the original candidate is
still retained. The local selected state belongs to the exact commit, even when
multiple candidates have the same reference set. [Release](https://github.com/discord/libdave/releases/tag/v1.3.0%2Fcpp) ·
[Retention change](https://github.com/discord/libdave/commit/785b86ba92498b719f8cdb320b1653cf53657794) ·
[Shipped selection](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/src/mls/session.cpp#L381-L501) ·
[Shipped tests](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/test/mls_session_tests.cpp#L348-L531)

[DKIT-10](https://issues.aurum-studios.com/issue/DKIT-10) owns transactional
proposal batches and their failure policy. Coordinate overlap in `MLSGroup` and
DAVE tests at implementation entry. This plan can run on the pinned base through
its existing single-entry APIs. [DKIT-12](https://issues.aurum-studios.com/issue/DKIT-12)
landed its maintenance record on the base. Add focused candidate evidence and
preserve that historical record. Wire framing, media transitions, cryptographic
algorithms, public signatures and SwiftPM production dependencies stay in their
existing paths.

## Acceptance criteria

| ID | Observable outcome |
| --- | --- |
| AC-1 | In fresh independent offline libdave-backed scenarios, prepare earlier and later distinct local Commits in one epoch for the same applicable reference set. Selecting either complete authenticated identity advances MLS once to the state paired with that Commit and Welcome. The independent peer agrees on the next epoch, roster and epoch authenticator. Replaying the selected Commit or selecting its sibling cannot advance MLS again. |
| AC-2 | Referencing an absent revoked proposal, selecting stale or unrelated bytes, or altering an authenticated byte fails without MLS state mutation. Check exact queue coverage, trusted membership fences, valid remote winner and self-removal, and the existing DAVE Ready/Execute and recovery outcomes. Retention has a deterministic 16-entry limit and clears on epoch advance, a changed trusted participant set, and close or removal. |
| AC-3 | MLS and DAVE declaration docs and guides explain the candidate lifetime, applicable reference set, exact selection and recovery. Parity evidence pins the libdave revision and records the exercised offline paths, with distinct hosted and live qualification status. |

## Ordered implementation phases

### 1. Establish the pinned reference fixture and reproduce the baseline

After approval, open `impl/DKIT13` at the approved plan SHA. Verify the current
base, reconcile DKIT-10 ownership and run the affected existing suites before
changing their expectations. Own fixture harness and test paths in
`Tools/DAVEInterop/` and `Tests/DiscordMLSTests/`. Add an opt-in libdave session
case beside the existing Cisco MLS++ oracle. Use a verified clean libdave release
checkout and its pinned MLS++ overlay `1cc50a124a3bc4e143a787ec934280dc70c1034d`.
Record actual package/toolchain pins, including the vcpkg gitlink
`16c71a39e5a0fc0bdb3fad03beef8f38ee00ee3b` if provisioning it. Build against an
explicit native environment and document commands, arguments and binary digest
in the harness README and run evidence. Keep the native adapter and dependencies
outside SwiftPM product and ordinary test builds. [Upstream build instructions](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/README.md) ·
[MLS++ port pin](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/vcpkg-alts/overlay-ports/mlspp/vcpkg.json)

With `libdave_dir` pointing to the verified source and `interop_out` to an
owned absolute build root, use the pinned native setup to build and run the
shipped earlier, latest, revoked and bounded tests.

```sh
make -C "$libdave_dir/cpp" test BUILD_DIR="$interop_out/libdave" BUILD_TYPE=Release SSL=openssl_3
"$interop_out/libdave/test/libdave_test" --gtest_filter='MlsSessionTests.SessionOwnEarlierPreparedCommitUsesItsCachedState:MlsSessionTests.SessionOwnLatestPreparedCommitUsesCachedState:MlsSessionTests.SessionOwnCommitReferencingRevokedProposalIsRejected:MlsSessionTests.SessionRetainsBoundedOutboundCommits'
```

Drive a synthetic established Swift creator and libdave peer over bounded
anonymous pipes with a watchdog, joined cleanup and redacted native diagnostics.
Use fresh owners for each branch and hold the trusted participant set fixed
while changing the proposal queue. Starting with a nonempty set, add a proposal then revoke it to
restore the original set and elicit another distinct Commit. Feed the selected
Swift Commit to the native peer with matching proposal state. Independently
check the candidate-specific Welcome with an invited peer where applicable.
Compare the selected roster and epoch authenticator without persisting keys,
authenticators or session payloads. Record production-wire boundaries of Commit
and Welcome. Exercise the epoch-zero variant in DAVE's synthetic lifecycle tests.

Wire the new synthetic transcript runner to an explicit executable path via
`DISCORDKIT_LIBDAVE_SESSION_ORACLE`, and have the opt-in invocation assert that
both selected-candidate scenarios ran. Exit with reproducible native reference
results, an earlier-echo baseline failure at the identified local selection
point and a passing newest-candidate control.
Record intended red evidence without landing a permanently red ordinary suite.
An MLS++-only result or a skipped native suite leaves AC-1 open.

### 2. Implement bounded retention in MLSGroup

Own `Sources/DiscordMLS/MLSGroup.swift`, relevant MLS reference/guide updates and
focused `Tests/DiscordMLSTests/` coverage. Keep each complete locally produced
Commit, paired Welcome, next state and unique proposal references together in an
actor-owned FIFO. Keep at most 16 entries, subject to existing per-message,
proposal and member bounds. Evict the oldest only after a successful distinct
prepare. Separate the unchanged-input replay decision from retained-state
selection so a real queue mutation can prepare a fresh candidate and duplicate
append, unknown revoke and unchanged membership keep their existing behavior.
Failed preparation or selection leaves retained and active state intact.

Require exact equality with the complete signed, membership-tagged local wire
message, plus the current group/epoch and current unique proposal reference set.
Revalidate trusted membership before installing the associated state. A candidate
may be held across a queue change while inapplicable, within the FIFO limit.
Restore applicability only when the exact authenticated reference set returns.
Retain epoch-zero and remote validation checks. Clear entries and replay state on
successful epoch advance, a changed trusted participant set, removal or close.
Keep the public snapshot shape and define its flag as an applicable retained
candidate in the current state.

Test both choices, changed/missing/reappended refs, retained candidates after
failed preparation, byte mutation, another group, stale epoch, duplicate or
competing selection, and valid remote winners. Exercise overflow through real
append/revoke cycles, rejecting the evicted echo and accepting the oldest
remaining applicable one in independent runs. Check cleanup by observable state
and selection behavior. Update touched declaration comments, including private
helpers and tests, and the MLS delivery guide. Exit with the pinned mixed-peer
and focused MLS suites green for AC-1 and the MLS portion of AC-2.

### 3. Validate DAVE delivery, document the contract and seal the candidate

Own the DAVE lifecycle test, DAVE session declaration docs and DAVE/MLS guides.
Change the existing regression to deliver B-only earlier and later winners in
fresh runs, each with its matching Welcome. Deliver the obsolete B+C selection
in a separate recovery run. Assert one Ready and one Execute activation,
media gating and an authenticated frame after successful selection. Exercise
invalid recovery (31 then 26, preserved signer, fresh HPKE, retired old media),
valid remote winner and authenticated removal. Keep existing duplicate opcode 29
handling. The Voice transport and DAVE recovery paths need changes only if
validation exposes a DKIT-13 regression.

Update [MLS](../MLS.md), [DAVE](../DAVE.md), the MLS DocC `DeliveryAndRecovery`
and DAVE DocC `SignalingAndTransitions` guides, and affected declaration-derived
reference pages. Document applicable candidates, cap/eviction, epoch and
membership lifetimes, snapshot semantics and synthetic interop limits. Add a
focused receipt linked from the [parity index](../Parity/README.md),
[DAVE validation](../Parity/dave-validation.json) and
[MLS validation](../Parity/mls-validation.json) as their schemas allow. Preserve
older receipts and the partial MLS/DAVE parity classifications. Reconcile the
[verification record](../Verification.md), [roadmap](../Roadmap.md) and
[changelog draft](../Changelog-Draft.md) with the tested behavior.

Use the named Swift suites (`MLSGroupTests`, `MLSPolicyTests`,
`MLSRemoteCommitTests`, `MLSNativeDAVEInteropTests`, `DAVESessionLifecycleTests`,
`DAVEProtocolSessionTests` and applicable `DiscordVoiceTests`) plus the mandatory
opt-in libdave suite from phase 1. For a new opt-in case, reconcile the repository's
existing native test inventory and reasoned exclusion handling if needed by its
platform enumeration. Run the configured checks for affected paths on the sealed
candidate with the pinned Swift toolchain and no service credentials.

```sh
swift test --force-resolved-versions --filter 'MLSGroupTests|MLSPolicyTests|MLSRemoteCommitTests|MLSNativeDAVEInteropTests|DAVESessionLifecycleTests|DAVEProtocolSessionTests|DiscordVoiceTests'
swift build --force-resolved-versions
swift test --force-resolved-versions
swift run --package-path Examples/VoiceBot --force-resolved-versions VoiceBot
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools inventory validate --repository .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools generate --check --repository .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools parity check --repository .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools documentation audit --repository .
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only
python3 Scripts/youtrack_knowledge_base.py verify --root .
python3 Scripts/sync_copyright.py
git diff --check
```

Run the existing CI helper tests if native inventory tooling changes. Use the
[release symbol graph procedure](../ReleaseTooling.md#source-api-baselines) to
compare the affected declarations with the exact base, resolving any inherited
published-baseline difference separately. Inspect rendered DocC navigation,
links, fragments and example results. Record commands, tested SHA, toolchain,
actual skips and gaps in [EVIDENCE](../Tasks/DKIT-13/20261206T142423Z/EVIDENCE.md).
Exit with all three criteria verified and a sealed candidate for independent
review. Hosted native qualification, live Discord and independent cryptographic
review retain separate evidence and authorization.

## Compatibility, resources and handoff

Candidate state is ephemeral. Consumer data migration and new configuration are
unnecessary. Reuse SwiftPM pins, Swift Testing and DocC. An authorized rollback
can revert the scoped behavior and its corresponding documentation/evidence
updates together. The shipped libdave test environment and mixed-peer transcripts
still need execution during implementation.

Planning used read-only research and a docs worktree. The host showed 313 GiB
available and 213 MiB in the existing SwiftPM cache. Before implementation
compiles or provisions native dependencies, measure the relevant shared cache,
build and scratch roots and concurrent demand. Use the repository's 20 GiB
aggregate budget, 80% review threshold and 10 GiB free-space reserve. Assign a
single coordinator, bound build jobs, use compatible locked caches, and serialize
native provisioning, Swift builds and DocC when peak usage is uncertain. Isolate
mutable output and release owned temporary native workspaces and transcripts
at the phase boundary. [Cache policy](../Dependencies.md#cache-budgets-and-cleanup)

Approval cites the exact plan commit from the handoff. The implementation
coordinator rechecks the base and tracker, records approval and authorized
publication, then starts `impl/DKIT13` from that plan commit.
