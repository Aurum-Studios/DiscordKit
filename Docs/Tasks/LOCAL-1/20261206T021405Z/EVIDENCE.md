<!-- copyright:begin
File: Docs/Tasks/LOCAL-1/20261206T021405Z/EVIDENCE.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-1 evidence

The standard checkout began on a clean `main` at
`a63def878341ac6df6a5daba33d483857649dabb`. Both repositories' remote
default revision read-backs matched their corresponding local `main`.
DiscordKit's existing legacy DKIT-2 run has its own branch and checkout.

## Discrepancy audit

Compared the complete generated Swift library scaffold from Blank
`033566585c76f97b31c758009067689e36cc6ecf` against this repository's
tracked files. The prior DiscordKit sync at `a63def8` already cited the same
Blank revision. The omissions below predated this run.

| Area | Discrepancy and adoption |
| --- | --- |
| Phase workspaces | DiscordKit still used one branch through every stage. All 12 Air skills and their prompts, the lifecycle, task templates and tracker handoffs now use phase workspaces, exact Git handoffs, rework and closure for new runs. Active legacy runs retain their recorded workspace and approval paths. |
| Documentation records | Plans, reviews and applicable staging receipts have their per-key indexes, with run-specific state and evidence. The initialization record moved to the handbook root. Existing DKIT-1 plan/evidence paths remain accessible. |
| Project guidance | Reconciled repository layout, engineering, dependency budgets, resource naming, service connections, versioned settings, documentation delivery and Swift validation examples. Deployment and native staging guidance applies when an application owner uses those surfaces. |
| Tooling | Added common ignore rules and support for canonical committed-plan approvals. The publisher still validates legacy approvals and keeps existing article identities, curated sources, audience and exact-revision checks. |
| Product choices | DiscordKit's root SwiftPM library and nested packages, resolved dependency graphs, registered skills directory, product validation commands, CI configuration and GitHub releases already have established contracts. The starter CI, application hosting, local initializer installation and unattended provider setup do not apply to this adoption. |

TeamCity read-back for `DiscordKit_DiscordKitGitHub` reported default
`refs/heads/main` and branch discovery `+:refs/heads/*`. Repository candidate
filters exclude the Pages publication branch. This already admits phase naming
for published review revisions. GitHub and TeamCity configuration were read-only.
