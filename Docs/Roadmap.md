<!-- copyright:begin
File: Docs/Roadmap.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Roadmap

- The [2.0.0 plan](Plans/LOCAL-2.md) has an independently accepted Phase 4
  candidate at `dbaf225b69c097a782389501034c8ab083990e55` against the
  approved `ba8fbca7a5ce75215bca20a478b6f4aba99275de` base. Phase 5
  has complete local offline T18–T22 and manager-to-media qualification on
  `impl/LOCAL2` at tested `981e2abc`. An
  [independent Phase 5 review](Reviews/LOCAL-2.md#phase-5-accepted-independent-review)
  accepted sealed `e55f09a53c41c54d6d1b7ba33c33a0c3fd01b49a`; the
  documentation-only review-record descendant needs its own exact-SHA
  independent follow-up before Phase 6 entry. Phase 6 and later work,
  hosted and sustained qualification, consumer adoption and release remain
  open. [Current evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-5-independent-review-acceptance)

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
