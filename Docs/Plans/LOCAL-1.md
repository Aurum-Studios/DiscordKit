<!-- copyright:begin
File: Docs/Plans/LOCAL-1.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-1 · Synchronize DiscordKit with Blank

Use Blank `033566585c76f97b31c758009067689e36cc6ecf` (verified against its
remote main) and compare the generated DiscordKit-shaped scaffold with
DiscordKit base `a63def878341ac6df6a5daba33d483857649dabb`. The previous
refresh changed selected documents and TeamCity organization while leaving
the Air lifecycle, skills and entry prompts under the old single-branch
policy. LOCAL-1 identifies this repository maintenance run.

## Acceptance criteria

- **AC1**. New work uses matching `plan/<key>`, `impl/<key>`,
  `rev/<key>`, `docs/<key>` and optional `integrate/<key>` branches and
  paths. Handoffs preserve exact commits, verified gates and recoverable
  history. Active legacy runs can finish with their existing refs and paths.
- **AC2**. Adopt the applicable template deltas across stage skills, prompts,
  engineering, documentation, project setup, service guidance, Swift and
  shared repository tooling. Record why product-specific differences remain,
  including Swift package boundaries, hosted build/release, and third-party
  service and documentation delivery contracts.
- **AC3**. New tasks use per-key plan and review records, and qualification
  records when applicable. Legacy approval, links, article identities and
  task history remain usable. Keep the existing tracker project, audience,
  curated publishing and exact revision safeguards.
- **AC4**. Validate rendered/template parity, changed links, copyright,
  Git handoffs, shared helper regression paths and relevant repository
  checks. Record exact results, then independently review the candidate.

## Implementation phases

1. Audit generated files and prior sync, adopt the workflow and record
   contracts as a coordinated change, and update workflow navigation.
2. Adapt shared repository and service guidance to the existing library;
   update compatible helper behavior, preserve published identities and
   document applicability, historical records, and product exceptions.
3. Run scoped documentation, repository and helper checks. Review the
   sealed candidate and record Git evidence, exact failures or skipped
   qualification, and the state of the new local branch.

Use the current local branch/commit authorization and preserve the standard
checkout, existing trackers, active issue worktrees and hosted settings.
