<!-- copyright:begin
File: Docs/Plans/README.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Implementation plans

Create `Docs/Plans/<KEY>.md` for each planned issue, for example
`Docs/Plans/DKIT-5.md`. Use the exact [task key](../Tasks/README.md#task-keys)
without a title suffix, run folder, or added zero padding. Add the key and a
descriptive title to this index when committing the plan.

Use the [plan template](../Tasks/Templates/PLAN.md) to capture scope, acceptance
criteria, ordered phases, dependencies, validation and exit conditions. Link the
plan from Air's plan viewer and the current run. Update the same file when the
plan changes. Record the approved commit SHA with each run so its exact plan
version stays retrievable. See [staging qualification](../Qualify/README.md) and
[independent review](../Reviews/README.md) for the corresponding evidence records.

- [LOCAL-1 · Synchronize DiscordKit with Blank](LOCAL-1.md)
- [LOCAL-2 · DiscordKit 2.0.0 reliability and architecture implementation plan](LOCAL-2.md) · [Independent review](../Reviews/LOCAL-2.md)
- [LOCAL-3 · DiscordKit 2.0.1 upstream review follow-up](LOCAL-3.md)
- [DKIT-1 · Trusted Gateway busy response](../Tasks/DKIT-1/20261205T172741Z/PLAN.md) (original approved plan)
- [DKIT-3 · Decode Discord audio link previews as typed message embeds](DKIT-3.md)
- [DKIT-4 · Enforce Discord’s 4,000-character Text Display limit](DKIT-4.md)
- [DKIT-5 · Support the documented Desktop RPC AUTHORIZE arguments](DKIT-5.md)
- [DKIT-6 · Align OAuth token client authentication with Discord discovery](DKIT-6.md)
- [DKIT-7 · Align Application Identity user IDs with the documented lookup contract](DKIT-7.md)
- [DKIT-8 · Validate the negotiated Voice Gateway version from Hello](DKIT-8.md)
- [DKIT-9 · Add Voice Gateway Media Sink Wants receive selection](DKIT-9.md)
- [DKIT-10 · Apply DAVE proposal batches transactionally](DKIT-10.md)
- [DKIT-11 · Document the effect of game deauthorization on relationships](DKIT-11.md)
- [DKIT-12 · Refresh the upstream review ledger and compatibility fixtures](DKIT-12.md)
- [DKIT-13 · Preserve applicable same-epoch DAVE commit candidates for selection](DKIT-13.md)
- [DKIT-14 · On-demand macOS and Linux benchmarks](DKIT-14.md)

The [repository initialization record](../Repository-Initialization.md)
describes the adopted SwiftPM baseline.
