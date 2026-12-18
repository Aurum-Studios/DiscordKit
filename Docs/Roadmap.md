<!-- copyright:begin
File: Docs/Roadmap.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Roadmap

- The [2.0.0 plan](Plans/LOCAL-2.md) retains the approved
  `ba8fbca7a5ce75215bca20a478b6f4aba99275de` base. Independent review
  accepted the sealed Phase 6 `930e30a29bfe7042c9adcc85d307740eb41236a3`
  predecessor, and Phase 7 T26–T27b has local qualification. Phase 8 T28
  progress snapshots and joined shutdown and T29's finite runner are
  implemented. The current clean product source is
  `f00e67126fe79b3b2c5f63435ad5119b76e22777` after corrections from
  two independent review attempts. Neither attempt accepted this candidate;
  the user waived further independent review for 2.0.0. That waiver is not
  an independent acceptance verdict.

  At `f00e6712`, the 40,961-round run passed ten local arms with 409,610
  eligible operations confirmed. The downstream composite and default/native
  root gates passed; 15 disjoint test jobs selected 4,641 methods, passed
  4,631 and explicitly excluded ten. The Apple Swift 6.4.2 API comparison
  requires a major version. Two strict cold DocC exports passed a separate
  semantic comparison; their raw archive bytes differ. The documentation
  tool, CLI, release graph and standalone site checks passed locally.
  The all-16 source-proof audit passed with a separate observed outer
  exit. The official 77-row negative matrix, strict C01–C11 audit,
  final documentation SHA and local seal require exact external
  receipts for the Docs-only candidate. The earlier `71d7ec20` qualification and seal
  remain historical evidence for that revision.

  The Aurum GitHub connection verified `v1.1.69` as the latest published
  stable release on 2026-12-16, subject to a promotion-time recheck. Hosted
  Swift 6.4.2 qualification, nonpersonal certification, the named human
  TeamCity approval and release remain open. MiniCarson's uninterrupted
  seven-day Linux run, consumer qualification and rollout are separate
  adoption gates. [Current run evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md)

- The [2.0.1 plan](Plans/LOCAL-3.md) follows the December 17 upstream review
  without public API changes. It validates Collapsibles, Overflow Menus, Menu
  Action Items, Color Pickers and Thumbnail sizes from raw component JSON. Typed
  `ComponentType` cases, a Color Picker modal codec and typed Menu Action Item
  handlers wait for the next major version. Its release identity waits for
  2.0.0 publication.
- See the [available products](../README.md#available-products) for the library's current scope.
- Use the [service setup plan](TeamCitySetup.md) to activate and verify TeamCity,
  YouTrack and GitHub delivery against the actual projects and agents.
- Qualify the [TeamCity benchmark pilot](TeamCitySetup.md#roll-out-the-benchmark-jobs)
  on both native hosts and verify its artifacts before retiring the remaining
  legacy timing job.
- The [OAuth client](OAuth.md#token-operations-and-request-policy) implements
  Basic opt-in, confidential form credentials and no-secret S256 exchange.
  The [OAuth parity record](Parity/changes/2026-12-06-oauth-client-authentication.md)
  records platform and live-service evidence limits.
- Review the [parity ledger](Parity/README.md) and [task records](Tasks/README.md)
  when selecting the next product milestone. Use `discordkit-plan` to record its
  acceptance criteria and verification commands.
- For DAVE, the [same-epoch selection evidence](Parity/changes/2026-12-06-dave-candidate-selection.md)
  covers pinned offline libdave scenarios. Hosted platform qualification, live Discord
  voice acceptance and independent cryptographic review remain open.
