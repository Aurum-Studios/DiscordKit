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

## Local verification

Candidate `3585a3cca54f0a04c33a4c170e9f5a955d3a525c` was checked on macOS
27.2.1 arm64 with Python 3.14.0, Node 24.22.3 and Git. The repository's
Swift and DocC sources, package graphs, TeamCity settings and curated guide
manifest are identical to the base. Full Swift compilation/runtime, a new
native DocC artifact and hosted certification were outside this guidance and
helper change's verification scope.

| Check | Outcome |
| --- | --- |
| `python3 -m unittest discover -s Tools/ci -v` | 705 tests, 697 passed and eight skipped. The same platform and optional SDK skips occurred in the 701-test baseline. Four new regressions cover committed legacy and canonical approvals, invalid approvals and stable curated article identity. |
| `node --test Browser/DiscordActivityBridge/*.test.mjs` | 38 passed. |
| `python3 Tools/ci/preflight.py source --output <scratch>` and `python3 Tools/ci/documentation_examples.py` | Source inventory and all 32 example listings verified. |
| `python3 Scripts/youtrack_knowledge_base.py verify --root . --revision <candidate>` | 30 sources and 36 pages with zero unresolved links and zero working-copy inputs. |
| Blank Markdown validator, copyright and Git | 592 local links across 64 changed Markdown files, 12 skill manifests and copyright validation passed. No tracked paths matched the new ignore rules. A disposable Git walkthrough verified all phase paths, exact successor commits, interrupted retry, pinned review and rework, refusal to remove a dirty predecessor and preservation of the standard checkout's staged, unstaged and untracked state. |
| Upstream maintenance freshness | The candidate and baseline both report overdue upstream semantic review. The existing due date was November 28, 2026. |
| [Independent review](../../../Reviews/LOCAL-1.md) | Accepted the full candidate and the repair to the DiscordKit release instructions. |

Hosted publication, TeamCity certification and interactive Air/IDE grouping
were outside local verification. The phase walkthrough used Git.
