<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-dave-proposal-batches.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DAVE opcode-27 proposal batches

DKIT-10 gives each authenticated proposal append or revoke an atomic boundary.
The transaction includes authentication, queue validation, and bounded
construction of any outbound Commit/Welcome. Expected batch refusal preserves
the prior queue, exact tentative candidate and active epoch. The session
returns no commands and can process the next valid control.
[DAVE session contract](../../DAVE.md#session-admission-and-signaling) ·
[DKIT-10](https://issues.aurum-studios.com/issue/DKIT-10)

## Reference provenance and compatibility

The comparison uses libdave `v1.3.0/cpp` at
`b5463c443df74db75a713c775b09a847621e6d62` with the release's MLS++ overlay at
`1cc50a124a3bc4e143a787ec934280dc70c1034d`. The October DAVE validation and
the standalone initial-candidate MLS++ exercise retain their original scope
and source pins.
[libdave release](https://github.com/discord/libdave/releases/tag/v1.3.0%2Fcpp) ·
[Transactional libdave change](https://github.com/discord/libdave/commit/b5463c443df74db75a713c775b09a847621e6d62) ·
[Pinned MLS++](https://github.com/cisco/mlspp/tree/1cc50a124a3bc4e143a787ec934280dc70c1034d) ·
[October validation](../dave-validation.json) ·
[Standalone MLS++ harness](../../../Tools/DAVEInterop/README.md)

| Scenario | DiscordKit behavior |
| --- | --- |
| Valid multi-entry append or revoke | Apply the entire vector and publish a bounded candidate when the remaining queue permits a local commit. A partial multi-revocation preserves the order of the surviving proposals in the replacement candidate. |
| Duplicate append, unknown or repeated revoke, invalid entry, stale queued proposal or expected candidate/output refusal | Return no commands and keep previously admitted proposals and the candidate available. Reject at the batch boundary even when a preceding entry was valid. |
| Revocation empties the queue | Apply the complete revocation without producing a candidate. |
| Empty operation with a nonempty queue | Emit a candidate that covers the queue. DiscordKit reuses the exact current candidate when available. libdave can emit a fresh candidate for its unchanged queue. |
| Authenticated removal targets the local member | Stage the valid removal when another current member remains to commit it. The batch reports that it is waiting for a peer commit and emits zero commands. Authenticate and verify the selected peer commit before removal and fresh-package recovery. The pinned libdave removed member rejects the proposal and the later selected peer commit. A surviving member can commit the removal. |
| Trailing byte after the vector | Refuse the batch body because the vector must consume it completely. The pinned libdave fixture accepts the append vector and commits its expected references. |

The wire decoder requires canonical full-vector consumption. Voice framing,
ownership, setup, transition state and cancellation retain their existing
checks. The public MLS single-entry methods retain their authenticated
duplicate and unknown-reference behavior. DKIT-13 tracks separate changes to
retention and selection among multiple local candidates.
[MLS handshake methods](../../MLS.md#actor-api-and-lifecycle) ·
[DKIT-13](https://issues.aurum-studios.com/issue/DKIT-13)

For a supervised Voice session, serialization checks the smaller of its
configured outbound frame limit and DAVE's one-MiB limit before publishing the
queue or candidate. Direct DAVE calls use the one-MiB limit. Public custom Voice
backends retain the existing interface.

## Offline verification

The pinned `libdave_test` executable passed all 16 selected cases on
macOS 27.2.1 (`26B131`) arm64, with 10 upstream cases and six supplemental
cases. The build used Apple clang 21.0.0 (`clang-2100.4.1.1`), CMake 4.2.3,
and OpenSSL 3.5.10. The built test executable had SHA-256
`de7e4f4901b8cf51db6b8bb9d02789b169fa1a9713fb4811b4fb2cd1bddeb3d8`.
The replay recipe records the dependency revisions, build flags and exact
case filter.
[Native fixture recipe and replay](../../../Tools/DAVEInterop/ProposalBatches/README.md)

The reference accepted the exact earlier Commit after both late append
and late revoke refusal. Candidate preparation rejected two distinct
references to one KeyPackage and the earlier Commit remained selectable.
The removed member then refused the selected peer commit because it had no
staged proposal queue. Checks compare observable queue effects and exact candidate
selection because both accepted and rejected batches can produce no
commands. The Swift counterpart to the native partial multi-revoke checks the
references in the replacement candidate and selects and executes it. Review
rework also covers an oversized outbound candidate under supervised Voice and
the distinct result when the local member awaits a peer commit. The task
evidence records the results and tested candidate.
[Approved fixture plan](../../Plans/DKIT-10.md#1-establish-the-reference-and-red-regressions) ·
[Run evidence](../../Tasks/DKIT-10/20261206T142329Z/EVIDENCE.md)

Complete-client interoperation with libdave, live Discord acceptance,
independent cryptographic review, and additional native-platform and hardware
qualification remain separate checks.
