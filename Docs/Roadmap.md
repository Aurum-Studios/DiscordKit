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
  predecessor. Phase 7 T26, T26b, T27 and T27b are complete locally on
  `impl/LOCAL2`; each product commit has focused independent review. The
  Phase 7 product `ebbb591ee0df02bfd436e5498bc194b8e8decd58`
  passed the cold 36-module DocC procedure. Phase 8 T28 progress snapshots
  and joined shutdown passed scoped local qualification at clean
  `8e7f1dce7b858ee0a5ea979c334dd0df9e582677`; its refreshed public
  reference passed a strict 36-module archive. T29–T30, hosted Swift 6.4.1
  and sustained qualification, authoritative shipped-release verification,
  consumer adoption and release remain open.
  [Current evidence](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-8-t28--bounded-progress-and-joined-shutdown)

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
