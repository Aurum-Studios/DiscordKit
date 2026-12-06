<!-- copyright:begin
File: Docs/Parity/changes/2026-12-06-dave-candidate-selection.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DAVE same-epoch commit selection

DiscordKit keeps up to 16 locally prepared MLS candidates in creation order.
A candidate holds the exact authenticated Commit, its paired Welcome and its
proposed epoch state. The current unrevoked proposal set must match its signed
references. Revoking a reference disables candidates that include it while the
reference is absent. Authenticating and reappending the exact proposal can make
a retained candidate applicable again. A successful selection, trusted
participant change or close releases all retained candidates. [MLS lifecycle](../../MLS.md#actor-api-and-lifecycle)

Selection at the DAVE signaling boundary prepares the winning epoch for Ready
and Execute. Invalid selection follows the existing opcode 31 and fresh opcode
26 recovery. The selected Welcome carries the chosen candidate's state. The
proposal-batch transaction policy is tracked separately. [DAVE signaling](../../DAVE.md#session-admission-and-signaling) ·
[DKIT-10](https://issues.aurum-studios.com/issue/DKIT-10)

## Pinned source and offline evidence

The reference is official libdave `v1.3.0/cpp` at
`b5463c443df74db75a713c775b09a847621e6d62`, including retention change
`785b86ba92498b719f8cdb320b1653cf53657794`. The release uses the MLS++ overlay
at `1cc50a124a3bc4e143a787ec934280dc70c1034d`. [libdave release](https://github.com/discord/libdave/releases/tag/v1.3.0%2Fcpp) ·
[Shipped selection](https://github.com/discord/libdave/blob/b5463c443df74db75a713c775b09a847621e6d62/cpp/src/mls/session.cpp#L381-L501)

- The four released C++ earlier, latest, revoked and capacity cases passed on
  macOS 27.2.1 arm64 with Apple Clang 21.0.0 and OpenSSL 3.0.7. The Swift
  fixture ran with the statically linked native adapter at SHA-256
  `773aa4b508338ffdcb67cb53d31e4840ac214e81c998d6879a6cec7d4ca040fd`.
- After a proposal append and revoke restored the reference set, an established
  native libdave peer accepted the earlier or later Swift Commit in separate
  runs. A second native peer joined that Commit's paired Welcome. The baseline
  rejected the earlier local echo. With the fix, both runs matched Swift's
  selected roster and epoch authenticator. Replay and the sibling echo could
  not advance the Swift epoch again.
- Focused behavior tests covered invalid bytes, proposal and membership fences,
  bounded eviction, exact reappend, remote winners, removal and closure.
  The run evidence records candidate revisions and exact checks. [Reproduction](../../../Tools/DAVEInterop/README.md#offline-libdave-same-epoch-selection) ·
  [DKIT-13 run evidence](../../Tasks/DKIT-13/20261206T142423Z/EVIDENCE.md)

The [historical DAVE](../dave-validation.json) and [MLS](../mls-validation.json)
records cover their originally tested revisions. Hosted native qualification,
live Discord signaling, complete client interoperability and independent
cryptographic review remain open.
