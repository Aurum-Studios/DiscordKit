<!-- copyright:begin
File: Docs/Reviews/LOCAL-3.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# LOCAL-3 · DiscordKit 2.1.0 review

See the [plan](../Plans/LOCAL-3.md) and [run evidence](../Tasks/LOCAL-3/20261218T053011Z/EVIDENCE.md). This review is tracker-free.

## Implementation handoffs · December 18, 2026

Ada requested changes on `c2220d21b85d2514d5251babba5baf65f50e68e0`
against `411afc1fd9f2707b73f073df2b61726bb9cfbc54`. Nested webhook ownership
missed Collapsible and Overflow Menu descendants, and custom ID comparisons
used canonical Swift string equality instead of literal wire identity.
Ada also rejected the follow-up patch `941293be4b5b147057d0d67d5eed8ab7844c89b010ce00403658b85a39ec4abc`:
a correctly parsed ID could disappear when escaped JSON exceeded the input
byte limit during projection. Those exact handoffs remain in the local run
records; they did not certify the corrected product.

## Consolidated candidate · December 18, 2026

Independent LOCAL-3 source and release-tooling reviewers inspected
`d8026b92ec54b952dceb4e1e1067e900a02f2f31` against shipped
`fc3e9f58aa05ce74f8250e54e420390b8cc73bc7`. The source reviewer confirmed by
inspection that the earlier custom ID and nested ownership findings were
resolved, but **requested changes**: re-encoding could still drop Collapsible
item text, Overflow Menu group headers, and Menu Action Item fields. The
release-tooling reviewer confirmed the merged ancestry and isolated CI path,
but the checked line still described 2.0.0 against 1.1.69.

The correction reads bounded decoded strings directly and keeps strict request
validation. Seven exact-limit cases failed before the correction and passed
with it. The regenerated [release line](../Release/release-line.json) binds
2.1.0 against `v2.0.0+8` on the authenticated swift.org compiler. The final
review receipt and hosted results are recorded separately at their exact SHA;
this record does not accept the rejected candidate or certify the successor.
