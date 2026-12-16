<!-- copyright:begin
File: Docs/Roadmap.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Roadmap

- The [2.0.0 plan](Plans/LOCAL-2.md) retains the approved
  `ba8fbca7a5ce75215bca20a478b6f4aba99275de` base. Independent Phase 5
  implementation review accepted `e55f09a53c41c54d6d1b7ba33c33a0c3fd01b49a`,
  and its documentation follow-up accepted the exact `b6d3d9d1290f7ac9ee21ab30bca841859c57375e`
  Phase 6 entry. Phase 6 T23–T25 now have a complete local offline gate on
  `impl/LOCAL2` at tested `ffda7e35cddf50b3d8cef7519a1cde13fc9bf9fe`;
  the exact sealed record descendant `930e30a29bfe7042c9adcc85d307740eb41236a3`
  has been accepted by independent read-only review. Phase 7 T26 has a local
  shipped-tag comparison and compiler fixture decision. T26b now has local
  fake-provider promotion gates; T27, T27b, hosted and sustained
  qualification, consumer adoption and release
  remain open. [Current evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-6-t23t25--complete-local-qualification)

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
