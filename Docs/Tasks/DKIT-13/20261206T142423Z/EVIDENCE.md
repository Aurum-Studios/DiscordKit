<!-- copyright:begin
File: Docs/Tasks/DKIT-13/20261206T142423Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-13 evidence

## Planning baseline

- On December 6, 2026, `git fetch origin`, `git ls-remote --symref origin HEAD`
  and local ref reads agreed on default `main` at
  `9abd9d2ee0aba8458e93eba67465ac93e869c185`.
- `git diff --exit-code 69a1fb0cffd0b8b6bd39ce26c72f667d420b2a3c..9abd9d2ee0aba8458e93eba67465ac93e869c185 -- Sources/DiscordMLS Sources/DiscordDAVE Tests/DiscordMLSTests Tests/DiscordDAVETests Tools/DAVEInterop Docs/Parity/dave-validation.json`
  exited 0. Source inspection located the single-slot loss and the DAVE
  lifecycle test asserting the older B-only selection recovers after C is revoked.
  [Callers and baseline](../../../Plans/DKIT-13.md#baseline-and-scope)
- `git merge-base --is-ancestor 2ecbd4e2ded4b5fcba716a3700ef2ad8dc797819 HEAD`
  passed. DKIT-12 is included. DKIT-10 has its own task scope and planning
  activity. The pinned base still has single-entry proposal mutation.
- The official GitHub release and repository reads verified
  `v1.3.0/cpp` at `b5463c443df74db75a713c775b09a847621e6d62`. The current
  pinned code and test sources establish retention, exact message selection,
  queue validation and candidate expiry. The older Cisco MLS++ oracle has a
  separate, narrower contract. [Reference links](../../../Plans/DKIT-13.md#baseline-and-scope)
- Host observations were macOS 27.2.1 (26B131), arm64, Xcode 27.2 (27B52),
  Apple Swift 6.4.2 and Python 3.14.0. This baseline is from source inspection.
  Fresh Swift execution, libdave builds, rendered DocC and hosted/live
  qualification are pending. The historical DKIT-12 Swift result applies to
  its own revision. [Verification record](../../../Verification.md)

## Acceptance coverage

| ID | Planning evidence | Implementation evidence pending |
| --- | --- | --- |
| AC-1 | Single-slot failure path and pinned native reference tests identified | Mixed-peer earlier/latest results and candidate-specific authenticator agreement |
| AC-2 | Existing membership, selection, recovery and capacity paths inventoried | Exact-reference and byte checks, deterministic eviction and cleanup, remote and signaling regressions |
| AC-3 | Affected declaration docs, guides and evidence paths identified | Updated API documentation, rendered navigation, example checks and a scoped parity receipt |

## Seal and handoff

The plan-only diff, link and copyright checks, exact Git parent and SHA,
tracker read-back, and resource disposition are recorded in the Git-common
handoff named in [STATE](STATE.md#current-identity). Approval and candidate
validation remain open.
