<!-- copyright:begin
File: Docs/Changelog-Draft.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Changelog draft

## Unreleased

- DiscordKit 2.1.0 exposes the Conjure project ID on embedded message and
  guild integration applications. The full application retains its legacy
  Vibegrations accessor. Message decoding now accepts null application types.
  Message application names and the names and descriptions on full applications,
  guild integrations and invite targets respect the original input byte limit.
  See [embedded applications](Migration.md#210-embedded-applications).
- Document PNG, JPEG, WebP and AVIF for [avatar decoration downloads](HTTP.md#requests-and-responses).
- Add typed Collapsibles, Overflow Menus, Menu Action Items, modal Color
  Pickers and Thumbnail sizes. Existing exhaustive switches remain valid;
  the new APIs are additive against `v2.0.0+8`. Archived
  thread membership and Activity proxy-ticket guidance follow the upstream
  review. [Upstream components](Migration.md#upstream-components)

## Historical draft through [v2.0.0+8](https://github.com/Aurum-Studios/DiscordKit/releases/tag/v2.0.0%2B8)

The status notes below describe the checks at the time of each draft.
See [release validation](Release/README.md) for the shipped baseline.

- Expose bounded bot, client, shard and HTTP progress snapshots with the first
  missing interaction stage, independent initial/continuation rate authority
  samples, effect certainty and joined shutdown ownership. The host still owns
  durable checkpointing and operator access. T28 has scoped local qualification;
  hosted and consumer acceptance remain pending.
  [Progress checklist](Logging.md#bot-progress-snapshots)

- Add a finite reliability runner and fail-closed report validation for ten
  40,961-command churn arms, virtual-week controls, fault outcomes and joined
  cleanup. The full profile passed locally on the Phase 8 candidate; the
  uninterrupted seven-day Linux and consumer adoption gates remain separate.
  [Reliability qualification](../Tools/DiscordKitLoadTests/README.md#local-2-reliability-qualification)

- Bind release preparation and publication to a schema-2 source API decision,
  the exact shipped-source producer and selected certification. Promotion
  refuses a changed stable base, prior shipped tag, policy, candidate source,
  Prepare build or archive tree before a GitHub write. These gates have local
  fake-provider coverage; no release has been published.
  [Release tooling](ReleaseTooling.md#manual-github-releases)

- Compare the 2.0.0 root source API against the locally checked shipped
  `v1.1.69` consumer, including stored rate-method references. The default
  REST identification now reports 2.0.0; explicit identities remain caller
  controlled. Hosted certification and release are still pending.
  [Migration](Migration.md#200-work-in-progress)

- Keep tagged read supersession local to affected callers. Unrelated mutations
  leave current-user reads and their runtime alive, while a superseded read has
  a fixed safe diagnostic. A replacement can begin while the old exchange
  remains held; the old work stays capacity charged and is joined before
  invalidation returns.
  [HTTP reuse](HTTP.md#coalescing-freshness-and-bounded-ownership)

- Bound a sparse entity patch by the oldest available observation it inherits.
  A topic-only update no longer renews an old channel name or completeness;
  a full replacement receives a new TTL.
  [Client cache](Client.md#optional-entity-projections)

- Invalidate completed and in-flight webhook catalog reads after confirmed
  integration deletion in the same identity. Rejected or uncertain deletion
  retains local snapshots for explicit reconciliation.
  [Guild integration deletion](Guilds.md#request-reduction-and-explicit-bulk-work)

- Release Gateway correlation keys when intent, routing, rate, cancellation or
  another local check proves an operation was not submitted. A nonce or ambiguous
  scope is retained only after the socket adapter call begins; raw sends fence at
  that same boundary. Snapshot counts distinguish reserved, submitted, retired
  and poisoned keys without exposing identifiers.
  [Gateway requests](Gateway.md#bounded-requests-and-outgoing-admission)

- Retain a validated Gateway Resume session and last sequence across failed
  pre-socket dials, without consuming another Identify start. Snapshot readiness
  age begins only after a confirmed Identify or Resume write; 180 ACKs alone do
  not imply READY or start a new authentication loop. Caller-selected positive
  thresholds expose a delayed wait while quiet ready shards stay clear.
  [Gateway readiness](Gateway.md#sharded-gateway-lifecycle-dispatches-and-requests)

- Serialize Gateway lease renewal with frame, heartbeat and application
  validation. Capped external leases renew against their issued expiry;
  old-ticket expiry retires readiness and wakes waiters before a held return.
  Stop joins renewal and releases the exact committed ticket, while unknown
  remote outcomes remain visible for reconciliation.
  [Shard ownership](Gateway.md#coordination-and-budgets)

- Withdraw Gateway shard readiness and trusted interaction admission at the first
  terminal signal, before peer inspection or socket cleanup. Partial requests
  disconnect promptly, Stop wakes held dials and retry sleeps, and a selected
  dial socket closes and joins if cancellation or Stop wins before shard adoption.
  A generation cannot restart until its physical close and control children
  join. Fatal peer and ownership failures retain their cause through a racing Stop.
  [Gateway lifecycle](Gateway.md#sharded-gateway-lifecycle-dispatches-and-requests)

- Bind NIO HTTP and WebSocket connection results to the selected dial channel.
  Cancellation closes the chosen socket, losing candidates cannot supply a stale
  HTTP wire or settle its WebSocket upgrade, and adapter shutdown joins pending
  initializer and socket cleanup. Inactive peers report connection failure
  separately from explicit adapter closure. [Transport ownership](Transport.md#implemented-behavior-and-budgets)

- Transfer local NIO HTTP ingress responders only after the outer accept
  deadline race and final caller check. Cancellation, exact expiration or
  listener Close closes an unreturned body/socket; concurrent accepts cannot
  consume a second request before the first handoff finishes.
  [Ingress ownership](Transport.md#implemented-behavior-and-budgets)

- Preserve the source of Gateway continuity failures. Private hub
  resynchronization no longer becomes malformed input; raw, ordered transfer,
  projection and invalid-input stages have separate closed diagnostics. Wire
  queue overflow remains subject to bounded reconnect, while a public hub
  failure affects only its subscriber. [Client continuity](Client.md#diagnose-continuity-by-owning-queue)

- Add explicit deadline-aware trusted Gateway interaction admission. Split intake
  can refuse a later valid command while an earlier projection is held; initial
  response tickets release on confirmed acknowledgement while handler cleanup
  remains bounded. Effect fences prevent pending business work at the original
  three-second cutoff and preserve confirmed defer work under the 900-second
  token horizon. Closed outcomes retain the first refusal reason and joined
  delivery result. [Bot applications](BotApplications.md#admit-only-live-ordered-interactions)

- Add package-owned split interaction intake: trusted offers can advance while
  earlier same-shard projection is held, with a separately budgeted ordered queue,
  receipt-time READY filtering and joined cleanup. Hosts select this path with
  the explicit deadline policy. [Consumer client](Client.md#broadcast-subscriptions-and-handlers)

- Join a claimed automatic interaction defer before returning a fast handler result.
  Callback failure or owner cancellation retains its response certainty and
  completes child cleanup; a consumed inline HTTP slot cannot emit a second
  response. [Command response ownership](CommandResponses.md#admission-cancellation-and-delivery)

- Preserve initial callback certainty across the built-in REST sink and trusted
  Gateway bridge. Proven local refusals leave a live responder pending, while a
  lost second attempt after a complete 429 stays indeterminate. Normal callbacks
  reuse exact validated bytes and original receipt deadlines; busy replies still
  send at most once. [Interaction response ownership](Interactions.md#response-ownership-and-deadlines)

- Reject interrupted uploads before sending any bytes. A short or unverified 429 leaves
  an unsafe write uncertain. Foundation checks the original stream before an upload can
  reuse it. URLSession responses without a provable body boundary also stay uncertain.
  A known 429 with an unreadable body now closes built-in shared rate admission and
  records a conservative 30-day global hold before another grant; the submitted unsafe
  write remains uncertain. A complete 429 that exceeds JSON parser limits also closes
  admission, but proves rejection and returns an API error without retry. A complete body
  cancelled after natural EOF commits its actual rate fields. HTTP requests use identity
  encoding by default on Foundation and honor explicit
  preferences. See the [migration notes](Migration.md#200-work-in-progress).

- Preserve rate restrictions across duplicate fields, overlapping bucket changes and
  alias retirement. Possible debits remain charged through applicable sibling windows,
  including late former-hash replies and a count-only window that expires while its owner
  is open. Recheck queued requests when an in-flight sibling confirms a distinct bucket.
  Typed REST reports local pool exhaustion without retrying. See
  [retry safety](HTTP.md#retry-safety).

- Keep unrelated HTTP mutations moving while a rejected operation waits for its FIFO retry.
  [Reserve initial callback capacity](HTTP.md#reserve-capacity-for-initial-callbacks) on the shared
  store when the host has separate queue and transport budgets.

- HTTP adapters can enforce a single-use submission cutoff independently of response reads.
  A response to a timely interaction send keeps its separate deadline and rate
  observation lifetime after token expiry. Delayed rate rejections still restrict
  later callers. Built-in native adapters synchronously fence the shared in-process rate
  store at a final 429 head until body observation settles; new grants and first-write
  claims cannot proceed. A complete restrictive reply revokes overlapping pregranted,
  unspent writes by reservation ID while unrelated scopes remain usable; cancellation
  wins a racing local refusal. Already in-flight writes cannot be recalled. Unreadable
  bodies permanently latch shared admission unavailable, even after the head clears. Injected external rate stores
  need separate head-fence integration and race qualification. Bodyless replies reject
  payload bytes from custom adapters. [Transport contract](Transport.md#http-submission-and-completion)

- HTTP reserves metadata for the response before granting a send. Small partitions can report
  `metadataFull` earlier, preserving live quota and avoiding an uncertain mutation after a successful
  response. [Size the shared authority](HTTP.md#shared-authority-and-ordering)

- Define one on-demand TeamCity benchmark job each for macOS ARM64 and Linux
  x64. Each offers a short default suite, optional stress, soak and recovery
  profiles, and a Markdown summary with a machine-readable manifest. Controlled
  comparisons remain available through the specialist CLI. Hosted rollout is
  pending. [Run benchmarks](CI.md#run-benchmarks)

- Support canonical Desktop RPC `AUTHORIZE` scope strings and arrays, nullable
  OAuth arguments, and canonical S256 PKCE challenges. The legacy factory
  emits its `scopes` array. Raw requests validate the documented OAuth field
  types and values.
  [Desktop RPC authorization](RPC.md#catalog-authorization-and-compatibility)

- Bound each Desktop RPC physical send, including startup handshake and PONG,
  with a session progress deadline independent of callers. Closing the socket
  unblocks and joins a stalled writer before reconnect. The additive initializer
  configures the deadline, and `RPCFrame.requiredWriteBytes` sizes a Unix raw
  write cap for the eight-byte IPC header.
  [Desktop RPC ownership](RPC.md#connection-and-ownership)

- Bound Activity startup and command sends with an independent session writer
  deadline. A stalled send closes the transport before joined cleanup, while a
  caller timeout leaves an admitted send owned without replay. The additive
  initializer configures this budget.
  [Activity ownership](Activities.md#protocol-and-resource-ownership)

- Select incoming Discord voice streams through `VoiceSession.setMediaSinkWants(_:)`.
  Send a complete replacement map after Voice Gateway Ready. After Resumed,
  reapply it with current SSRCs when needed. Fresh sessions receive all
  streams until the caller submits a selection.
  [Supervised voice selection](VoiceSessions.md#selecting-received-streams)

- Apply each DAVE proposal append or revoke batch atomically. A refused batch
  preserves the live epoch, queued proposals and retained commits, so the
  session can process the next valid control. The built-in DAVE Voice adapter
  checks its configured outbound cap before publishing a Commit/Welcome.
  [DAVE batch behavior and parity](Parity/changes/2026-12-06-dave-proposal-batches.md)

- Accept an earlier DAVE Commit when its exact candidate is retained and still
  covers every current proposal. Deliver the Welcome paired with the selected
  Commit to join that epoch. [Offline libdave evidence](Parity/changes/2026-12-06-dave-candidate-selection.md)

- Reject percent-encoded control bytes in NIO HTTP and WebSocket hosts
  before opening a connection.
- Validate the Voice Gateway version advertised in Hello on initial connection
  and reconnect. Omitted versions use the requested v8 protocol. Malformed or
  incompatible versions close the session before the affected socket sends
  Identify, Resume or a heartbeat. [Failure diagnostics and recovery](VoiceSessions.md#diagnose-a-rejected-hello)
- Retire a managed Voice guild when its run ends, joining physical cleanup and
  issuing at most one applicable leave before freeing its slot for another
  guild. [Supervised voice sessions](VoiceSessions.md#construction-and-account-ownership)
- Publish Voice media readiness only after the current socket's Speaking write
  and media gates complete. Explicit Speaking off survives membership renewal
  and Resume; premature playback returns `unavailable` without closing a
  healthy session. [Supervised media](VoiceSessions.md#sending-receiving-and-recording)
- Keep Voice heartbeat ACKs responsive during UDP discovery with one socket
  reader and a bounded FIFO control worker. Retry before Select Protocol
  releases partial UDP ownership; Resume retains established media history.
  [Voice session supervision](VoiceSessions.md#session-supervision-and-secure-composition)
- Keep the same speaker playable after an idle talkspurt by advancing the
  supervised RTP sample timeline with elapsed 48-kHz media time. PCM, encoded
  Opus, DTX and termination frames share the timeline; long ambiguous gaps
  require a fresh session. [Voice media](Voice.md#transport-encryption-and-rtp)
- Bound concurrent Voice decoders separately from per-key authenticated SSRC
  replay history. Departure frees a live decoder without erasing replay
  protection; history exhaustion closes media and requires a fresh session
  with distinct transport key material.
  [Voice receive budgets](Voice.md#transport-encryption-and-rtp)
- Expose the optional message actor in REST messages, Gateway message creation
  and sparse Gateway message updates. For bot joins, it identifies the user who
  added the bot. [Message actor coverage](Parity/changes/2026-12-05-message-actor.md)
- Clarify thread-starter message references, audit actions for channel category
  moves, and the scopes Discord returns from bot authorization and refresh.
  The upstream review ledger and offline compatibility fixtures cover these
  existing contracts. [December 6 UTC upstream review](Parity/changes/2026-12-06-upstream-review.md)
- Decode Discord-generated audio link previews in REST messages and Gateway
  message events. `MessageEmbed.audio` exposes optional metadata, including
  URL strings, content type, and `mediaDescription`. Handle `.audio` in
  exhaustive switches on `MessageEmbedType`. [Audio preview behavior and compatibility](Parity/changes/2026-12-06-audio-link-previews.md)
- Enforce a shared limit of 4,000 Unicode scalars across all Text Displays in
  an outgoing Components V2 message or modal. Oversized typed requests and DSL
  responses fail during construction. [Text Display validation](Parity/changes/2026-12-06-text-display-budget.md)
- Document the owning bot and user consent requirements for both Application
  Identity lookups. Typed fixtures cover Discord `user_id` values and older
  results that decode an omitted ID as `.absent`. [Application Identity lookup contract](Parity/changes/2026-12-06-application-identity-user-id.md)
- Offer HTTP Basic client authentication for OAuth code exchange, refresh,
  client credentials, and access or refresh token revocation through
  `OAuthClient.confidential` and the named descriptor factories. Existing
  confidential calls keep form credentials and existing factory references
  keep their inferred types. No-secret S256 code exchange is available
  independently of the Developer Portal setting required for no-secret refresh.
  [OAuth client authentication](Parity/changes/2026-12-06-oauth-client-authentication.md)
- Document which game friendships and pending requests Discord transfers or
  deletes after deauthorization, including the temporary-ban exception and
  what a revoke or unmerge acknowledgement establishes.
  [Social game deauthorization](Parity/coverage.md#social-game-deauthorization)
- Adopt Aurum Studios' Air and YouTrack project conventions from Blank.
- Define TeamCity certification for Linux x64 and macOS ARM64, with independent
  build and test jobs, a manual GitHub Release deployment and a retained DocC
  artifact. [Migration and setup](TeamCitySetup.md)
