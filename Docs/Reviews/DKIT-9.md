<!-- copyright:begin
File: Docs/Reviews/DKIT-9.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-9 independent implementation review

[Approved plan](../Plans/DKIT-9.md) · [Run state](../Tasks/DKIT-9/20261206T142416Z/STATE.md)

## December 6, 2026 review of the first candidate

| Field | Value |
| --- | --- |
| Run and workspace key | `20261206T142416Z` and `DKIT9` |
| Review time | 2026-12-06T17:43:28+00:00 |
| Reviewer | Codex review coordinator with three fresh-context read-only reviewers |
| Review type | Independent implementation candidate review |
| Candidate | `1f9f94dea6c930f9c5357f92551573c12d92e0be` |
| Base | `9abd9d2ee0aba8458e93eba67465ac93e869c185` |
| Approved plan | `eb2e071a86c2e19c73f082512d9bfd336dc080d9` |
| Review workspace | Coordinator-pinned `rev/DKIT9`, clean at the candidate |
| Verdict | **Pending** for the AC4 reconnect test and AC5 refresh guidance |
| Tracker | `Review` read back at displayed revision `2026-12-06 09:04:10`. The review gate remains open. |

### Findings

- **P2 · The reconnect assertion does not isolate selection invalidation.**
  `Tests/DiscordVoiceTests/VoiceSessionTests.swift:801` waits for retry backoff
  with the previous selection still holding its reservation. By then the session
  has also cleared its connection. Either condition forces `unavailable` at
  `Sources/DiscordVoice/VoiceSession.swift:355`, even if selection invalidation
  during retirement regresses. Gate retirement at `VoiceSession.swift:303`
  before the owner clears the old connection. With the write reservation free,
  assert `unavailable` and zero new opcode-15 writes on the retained socket.
  The source revokes admission before cleanup suspends. The gap is in the
  offline AC4 evidence.

- **P3 · The guides omit how to refresh a stream SSRC.**
  `Docs/VoiceSessions.md:102` and
  `Sources/DiscordVoice/DiscordVoice.docc/Guides/SessionsAndRendezvous.md:65`
  ask callers to refresh their SSRCs when a mapping changes.
  `VoiceSession.swift:316` exposes a count, and the actual mapping stays
  private. Describe the caller-owned metadata path from authenticated Speaking
  events. For example, the injected E2EE wrapper can track successful
  `bindSSRC` and `removeParticipant` calls for the current session while
  forwarding them to the real backend. This completes the approved plan's
  AC5 guidance. [Discord Speaking payloads](https://docs.discord.com/developers/topics/voice-connections#speaking)

- **P3 · Document that an admitted write failure can close the shared socket.**
  The test fixture in `VoiceSessionTests.swift:739` keeps the socket live
  after cancellation and timeout. The shipped adapters may close it at
  `Sources/DiscordNIOTransport/NIOWebSocketTransport.swift:258` and
  `Sources/DiscordFoundationTransport/FoundationWebSocketTransport.swift:245`.
  A cancellation or deadline during early Ready can leave a later
  Select Protocol or heartbeat write on a closed socket. The current guide
  covers uncertainty about delivery. It should also explain that the caller
  may need to wait for Resume or obtain a fresh join before reapplying
  selection. AC3's scripted admission and propagation checks have supporting
  evidence. This finding is a caller-facing recovery follow-up.

### Verification

- Verified exact review and implementation tips, approved plan ancestry, the
  actual base-to-candidate diff, and the full documentation-only difference
  between product checkpoint `b48eba66ba853874f761358ed3a5bbe63eba5280`
  and the sealed candidate.
- Inspected AC1–AC5 against the source, tests and implementation handoff.
  Confirmed wire and same-socket replacement coverage, rejection and stale
  completion checks, the distinct awaiting-Resumed assertion, explicit
  reapplication, fresh Identify, and the concrete manager join and move path.
  The findings above identify the remaining gaps.
- Independently passed `git diff --check`, copyright validation, 32 DocC
  example snapshots, exact-revision Knowledge Base rendering with zero link
  warnings, and all 38 browser bridge tests.
- Swift, Python CI helpers, API baseline comparisons and native DocC conversion
  were reviewed from the existing implementation receipts. The independent
  review did not rerun those checks. Hosted and live qualification and the
  YouTrack task article remain outside the evidence for this gate.

### Handoff

The coordinator can resolve the acceptance gaps on the implementation
lineage and submit the new exact candidate for independent review. The
review worktree, index and history were inspected read-only. No YouTrack
write was needed at this gate.

## Review of the repair candidate

| Field | Value |
| --- | --- |
| Candidate | `2fa2f04cc80fd7e78a1941119fb0c44a0010aadb` |
| Base | `9abd9d2ee0aba8458e93eba67465ac93e869c185` |
| Independent review | **Pass** on December 6, 2026 |
| Receipt SHA-256 | `d93c2db7e593e2dc51c19a99d1bc55f45bbc2049f345934a9385f02da48da9be` |

The new AC4 fixture reaches reconnect retirement with a writable socket and
the previous selection complete. It verifies no additional writes and no
automatic replay. AC5 guidance now explains how the E2EE wrapper tracks
Speaking SSRCs. The guide and API describe shared-socket recovery after
cancellation or deadline expiry. The reviewer reconciled all five criteria,
the product diff and the repair candidate’s checks.
[Review rework evidence](../Tasks/DKIT-9/20261206T142416Z/EVIDENCE.md#review-rework)

The independent implementation receipt is in the run’s Git-common receipt
directory as `independent-review-2fa2f04cc80fd7e78a1941119fb0c44a0010aadb.md`.
The exact documentation candidate has a separate final review receipt and
readiness record in that directory.
