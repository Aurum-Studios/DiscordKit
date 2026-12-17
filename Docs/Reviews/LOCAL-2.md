<!-- copyright:begin
File: Docs/Reviews/LOCAL-2.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DiscordKit reliability and architecture review

**Independent review for Carson Rau · 13 December 2026 · Review only**

## Decision

**Request changes before treating DiscordKit as qualified for unattended, long-running bot service.** In a scripted run, the bot stayed connected and continued receiving commands after it stopped answering them. The strongest explanation in the package is the lifetime of learned HTTP rate-limit records. I would put that repair first.

In eight paired seven-day simulations, four on MiniCarson’s pinned SDK and four on current source, each runtime acknowledged **2,048 of 5,040** commands when the simulated peer supplied bucket and remaining headers. It rejected **2,992** locally. The control runs without those headers answered **all 5,040**. No handler needed to hang, no socket needed to break, and no growing queue was required. The rate store stayed within its size limit but ran out of reusable slots.

**The production trigger is still open.** The trace needed to tie the first missed MiniCarson command to a local denial, transport failure or blocked dependency was absent. The December incident also included a failed management request on a separate code path. A DiscordKit repair can remove several ways to lose command service without resolving a host failure.

**Recommended starting points**

1. [R01 · Stop rate-record exhaustion](#r01-rate-records-outlive-their-useful-scopes) for the gradual collapse in callbacks.
2. [R02 · Give acknowledgements a bounded path](#r02-acknowledgements-wait-for-unrelated-work) when application work is slow.
3. [R03 · Close the winning socket](#r03-cancellation-can-target-the-losing-socket) and [R04 · Retire readiness promptly](#r04-a-retiring-shard-still-advertises-readiness) when reconnect stalls.

| Section | What it answers |
| --- | --- |
| [Seven-day replay](#seven-day-replay) | Why callbacks can disappear after days while the socket stays READY |
| [MiniCarson boundary](#minicarson-boundary) | Which package mechanisms the bot uses and what the incident proves |
| [First repairs](#first-repairs) | Rate state, admission, socket ownership and supervision |
| [Other runtime findings](#other-runtime-findings) | Response certainty, HTTP scheduling and stale cached state |
| [Voice and optional products](#voice-and-optional-products) | Independent failures in sessions, audio and Activities |
| [Release and documentation](#release-and-documentation) | Why the current version check misses a real consumer break |
| [Open questions and deliberate tradeoffs](#open-questions-and-deliberate-tradeoffs) | Which additional concerns need a targeted test before action |
| [Repair order and acceptance](#repair-order-and-acceptance) | Proposed ownership, compatibility constraints and pass criteria |
| [Next incident](#next-incident) | The smallest useful set of observations to capture before replacement |
| [Review receipt](#review-receipt) | Exact source revisions, checks, coverage, replay instructions and limits |

**Keep the product boundaries.** The small, independently selectable SwiftPM products, injected transports, explicit clocks, bounded queues and joined cleanup made it possible to isolate these failures. The biggest improvements are to give temporary state a safe end of life, give initial responses a path that stays available under load, and stop admitting work to a connection as soon as it is known to be retiring. A scheduled restart could temporarily free the slots while erasing the evidence of why service stopped.

## Seven-day replay

The `WeekReview` probe uses a real `DiscordClient`, `GatewayShard`, `InProcessShardLeaseStore`, `BotRuntime`, trusted `GatewayInteractionAdapter`, `CommandRouter`, `InteractionResponder`, typed REST requests and the default in-process rate store. A scripted WebSocket supplies Hello, READY, slash interactions and heartbeat acknowledgements. A scripted HTTP peer serves discovery and returns 204 to every callback it receives. No MiniCarson binary or live Discord connection participates.

Each run advances a manual clock by 30 seconds, waits for the scheduled heartbeat, supplies its acknowledgement and waits for the reader to resume. Every fourth tick it sends a new interaction, waits for that invocation to finish, then continues. The test handler immediately attempts a deferred response. An acknowledgement in this report means its initial HTTP callback succeeded. It does not establish that any subsequent application work or original-response edit succeeded. There is one shard, a fresh opaque identity per interaction, four local handler slots, eight shared permits, separate initial and ordinary rate coordinators and MiniCarson’s healthy-session retry policy. The only changed server behavior between the two samples is the rate metadata on the callback response.

| End of virtual day | Commands so far | Acknowledged with headers | Locally refused | Acknowledged without headers |
| --- | ---: | ---: | ---: | ---: |
| 1 | 720 | 720 | 0 | 720 |
| 2 | 1,440 | 1,440 | 0 | 1,440 |
| 3 | 2,160 | 2,042 | 118 | 2,160 |
| 4 | 2,880 | 2,048 | 832 | 2,880 |
| 5 | 3,600 | 2,048 | 1,552 | 3,600 |
| 6 | 4,320 | 2,048 | 2,272 | 4,320 |
| 7 | 5,040 | 2,048 | 2,992 | 5,040 |

This is the first current-source run. It received its last successful callback at command 2,229. The Gateway stayed READY on socket generation 1 at every daily observation, through 20,160 heartbeats. Active and queued rate reservations were zero at those samples. Stop returned with zero lease records, sleepers, handler owners, shared waiters and active response reservations.

Across all eight pairs, the **first refusal** fell between commands 1,814 and 1,979. Some later commands still succeeded because the identity hash selected a different partition. The **last success** fell between 2,110 and 2,385. Every later invocation on those runs failed with `rate_limit.metadata_full` before HTTP. All controls succeeded. The separate `RuntimeReview` rapid replay also produced 2,048 successes and 1,024 local refusals in 3,072 commands on each revision while the runtime reported `running` and the client reported `ready`.

The timing is illustrative. One command every two minutes, a 30-second heartbeat, a constant bucket label and a one-second reset were experimental inputs. Real traffic, header frequency, route mix and partition skew will change the point of failure. This is accelerated protocol time, with no claim about a seven-day physical memory profile, provider behavior or predicted outage date. Discord describes rate headers as optional and gives interactions a three-second initial-response window and a fifteen-minute token lifetime. [Discord rate limits](https://docs.discord.com/developers/topics/rate-limits) · [Interaction responses](https://docs.discord.com/developers/interactions/receiving-and-responding)

### What actually accumulates

A separate test sent 6,144 sequential callbacks an injected minute apart through the typed initial-response descriptor. All were distinct tokens. There was no 429, retry storm, application handler or live network. Each row was run three times on each revision.

| Response shape | Confirmed | Local refusals | Explanation |
| --- | ---: | ---: | --- |
| Bucket and remaining | 2,048 | 4,096 | One bucket record plus one route alias per identity |
| Bucket without remaining | 2,048 | 4,096 | The alias keeps the bucket reachable |
| Remaining without bucket | 4,096 | 2,048 | The route becomes learned and stays resident |
| No rate headers | 6,144 | 0 | Expired provisional routes can make room |

The first three rows also included a one-second reset. Their clock advanced another 901 seconds after the last callback. Each learned store still retained its records. **Even the healthy control can show 4,096 metadata records.** The diagnostic distinction is how many records are safely reclaimable and whether new requests are refused. A monitor that reports queue length or total record count alone can miss this failure.

The other critical test used the ordinary bot credential path. One identity reading **one** channel 300 times succeeded 300 times. Reading **300 distinct** channels under the same identity and bucket hash produced 255 successes. Request 256 reached the peer and received a valid HTTP 200. Recording its newly learned bucket failed. The next 44 requests never reached HTTP, and an unrelated identity was still denied after a simulated day. This occurred at **512 of 4,096** stored entries, with zero active requests. See [R01](#r01-rate-records-outlive-their-useful-scopes) for why the blast radius differs.

## MiniCarson boundary

The local review candidate is `cbc1940dd0b5371774d484d37a8ebe67a239bf26`. The GitHub main commit was [`41be5c7`](https://github.com/Aurum-Studios/DiscordKit/commit/41be5c79f1abf95db89be6864cc0f17c8e09bd6a) on read-back. The only intervening file was `Tools/ci/teamcity_release.py`, which changes how the downloader identifies itself. All SDK runtime and test links below point at byte-identical files on GitHub unless explicitly marked as the older tag.

[MiniCarson deployment 3754](https://ci.aurum-studios.com/buildConfiguration/MiniCarson_DeployCloudflare/3754) records MiniCarson `23cf175393478ceb18f300df1ef79103c380f4b7` and DiscordKit [`v1.1.69`](https://github.com/Aurum-Studios/DiscordKit/tree/8bfc38b5d6956340442cb7e92e66678f25176846). The deployment was successful. [MINI-17](https://issues.aurum-studios.com/issue/MINI-17) identifies this artifact in the December 2 incident. This is historical provenance. I made no assumption about which process or artifact is running today.

I also checked local MiniCarson `9cd8cd4ae8cbedf9a670150476b5209010644fb5`. Its manifest uses a [sibling checkout](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Package.swift#L40), while its [CI configuration](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Scripts/teamcity_ci.py#L32) pins the release SHA. Local development can therefore exercise newer SDK code without changing a hosted artifact. The runtime factory, per-token REST clients, runtime HTTP adapter, member-activity projection and command-health files match the incident revision. Other MiniCarson code has moved on. Consumer links use the incident revision.

### How a command travels

```text
Discord Gateway
    │
    ├─ WebSocket → heartbeat, session control and lease checks
    │
    └─ ordered raw events on each shard
         │
         └─ DiscordClient processes one event at a time on that shard
              ├─ if interaction, offer it to the private trusted queue
              │    └─ local and shared admission → handler → initial callback over HTTP
              │                                          └─ later edits and follow-ups
              └─ await projection → publish to public subscribers → take next event
```

A prior event’s projection can delay everything below it on that shard. A long-running command can retain a permit after a successful acknowledgement. A full rate store can refuse a new callback after the command has already been admitted. All three are compatible with successful heartbeat acknowledgements.

| Boundary | Verified wiring | Consequence |
| --- | --- | --- |
| Transport | [The factory named `foundation()`](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L34-L50) constructs NIO WebSocket and [NIO HTTP](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/RuntimeHTTPTransport.swift#L13-L30) owners. | Both NIO findings matter to this composition. Foundation URLSession results alone would miss them. |
| Reconnect | [Five healthy minutes and two scheduled ACKs](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L54-L64) qualify a session to reset the next recoverable episode. | The SDK’s default five replacements over the entire run is a poor explanation for this bot. Short failure bursts can still exhaust an episode. |
| HTTP ownership | [Two long-lived rate coordinators](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L707-L729) and [one stable opaque identity per token](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/RuntimeInteractionRESTClients.swift#L54-L84). | Initial callbacks have a separate queue. Continuations share the ordinary bot coordinator. Both use the shared HTTP transport. Separate queues do not guarantee spare connections. |
| Trusted commands | [Eight shared permits, 16 waiters](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L746-L751) and [four default local slots, concurrent same-shard dispatch, invocation recovery](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L1317-L1336). | The fifth command can wait despite spare aggregate permits. The checked call site selects the queue. |
| Projection | [Optional member-activity setup](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L769-L792) and [an awaited projection](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L803-L807). | For eligible events the host may perform settings reads on the ordered path. Actual production delay is unknown. |
| Read sharing | The checked [bot REST initializer](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L725-L728) supplies neither a read cache nor a coalescer. | The shared-read cancellation and optional cache findings need repairs in the package. Their use was absent from this path. |
| Health | [The monitor samples client readiness and selected counters](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L1387-L1447). [Command health](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/RuntimeCommandHealth.swift#L108-L177) observes dispatcher and responder intervals. | A socket phase, process status or last successful command cannot show that a newly received command can get through admission now. |

### What the incident supports

- **November 26.** [MINI-16](https://issues.aurum-studios.com/issue/MINI-16) records container availability failures during recovery and a replacement daemon that loaded with the bot stopped. A later explicit Start reached READY. Presence was visible even while the operator reported the bot stopped.
- **November 27 through December 2.** [MINI-17](https://issues.aurum-studios.com/issue/MINI-17) records READY on November 27, then a monitor rejection. On December 2 operators reported unanswered commands. Management bootstrap returned 503, and later log review confirmed repeated `dispatch.host unavailable` failures. The same-artifact replacement reached READY at 22:08:10 UTC. The record does not establish a successful harmless command on that generation.
- **The 503 is a separate clue.** The [bootstrap dispatch](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonHost/HostWebControl.swift#L170-L180) calls [host authorization and vault reads](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonHost/HostWebControl.swift#L317-L326). Its [error mapping](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonHost/HostWebControl.swift#L127-L149) collapses several failures into unavailable. It does not send a Discord interaction callback. A shared infrastructure or storage interruption could affect both paths. No captured evidence establishes that link.
- **Visibility was incomplete.** [MINI-18](https://issues.aurum-studios.com/issue/MINI-18) covers the journal gap after monitor rejection. [MINI-19](https://issues.aurum-studios.com/issue/MINI-19) covers command evidence lost on replacement. [DKIT-1](https://issues.aurum-studios.com/issue/DKIT-1) added the optional busy response on newer SDK source. Its tracker state does not establish release adoption. The pin has [no busy option](https://github.com/Aurum-Studios/DiscordKit/blob/8bfc38b5d6956340442cb7e92e66678f25176846/Sources/DiscordBotDSL/GatewayInteractionAdapter.swift#L151-L176).

I would investigate **R01 first for gradual loss of replies**, **R02 for a stall correlated with slow storage or feature work**, and **R03–R06 for lost progress around a connection change**. If historical traffic was low, no rate metadata was learned, or management failed simultaneously, the host and transport paths deserve more weight. Replacing a process clears several independent kinds of state, so successful recovery cannot identify the one that failed.

## First repairs

The 23 local review references include 10 P1 findings, 12 P2 findings and one P3 finding. Each rating applies to the affected product. **P1** means a supported path can lose service, accept work after its owner is invalid, or become unable to recover without intervention. **P2** means a narrower correctness, continuity or release failure. **P3** means a documentation or operational defect. Severity reflects consequence. The separate MiniCarson assessment reflects reachability. All remedies and acceptance criteria below are proposals for an authorized implementer.

### R01 Rate records outlive their useful scopes

**P1 · Reproduced on both revisions · Strongest cumulative candidate.** `RateReview`, `ScopeReview`, `RuntimeReview` and `WeekReview` exercise four layers of the same failure.

The [callback contract](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/Resources/InteractionEndpoints.swift#L10-L15) asks for a stable opaque identity per interaction token. The [default metadata budget](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/SchedulingPolicy.swift#L51-L65) is 4,096. [The store](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L153-L177) divides it into eight actors with 512 entries each. [The identity hash](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L308-L313) chooses one actor for a credential’s rate state.

For a new token the callback is exempt from the normal global budget. The store creates a provisional route, then [learns the server bucket](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L577-L628) and keeps an alias keyed by identity, method, route and major resource. [Reclamation](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L733-L760) removes only expired, unowned, unlearned, unreferenced records. Refreshing a window restores quota but never retires an alias. The coordinator has no signal that the caller’s token lifetime has ended. The old identities in these probes were never used again.

There are **two different outcomes**.

1. **Admission is refused before a send.** A full partition throws `metadataFull` when it cannot allocate the new route. [Reservation error handling](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitCoordinator.swift#L106-L118) does not latch this case. [Invocation recovery](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/GatewayInteractionAdapter.swift#L561-L587) can keep dispatching into the same full store forever. This explains a green Gateway and an empty HTTP queue alongside unanswered commands. Busy responses use the same initial client and can hit the same limit.
2. **Learning fails after a response.** The bot path reserves one credential-global record. With one bot and one route across 255 channel IDs, the same partition holds `1 + 255 × 2 = 511` entries. [The next request](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L488-L515) fits a provisional key in slot 512. Its response needs an additional alias. The store cannot record the restriction and [disables admission across the store](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L247-L278). [The coordinator](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitCoordinator.swift#L228-L240) also latches unavailable. The [channel GET](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/Resources/ChannelEndpoints.swift#L22-L33) test proved this with default settings. On an unsafe operation the caller can receive an unknown outcome despite the peer returning success. With a three-entry test cap I saw one confirmed callback, one uncertain result and 18 subsequent refusals.

The safety decision to preserve active rate restrictions is intentional. The [existing cap test](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordHTTPTests/MC29RateAccountingTests.swift#L256-L269) verifies refusal. It does not require progress after an expired population turns over. The store needs **a safe way to retire obsolete records and reserve enough space to record a response**.

**Recommended design.** Keep the existing shared authority. Give ephemeral interaction scopes an explicit upper lifetime derived from the original receipt. Track owners, outstanding debits, unresolved sends, live blocks and alias groups together. Retire a group only when no outstanding work, possible late completion or live quota restriction can depend on it. Handle stable bot resources separately. Preserve known route grouping while compacting idle per-resource state, with a conservative rediscovery rule for any removed mapping. Preserve shared-resource, invalid-request and global limits across retirement. Reserve space for the worst supported response transition before handing a request to transport. Refuse locally if that guarantee cannot be made. Keep the fail-closed behavior for a real authority error.

**Acceptance.** Exercise at least ten times the selected cap across rotated tokens, a single credential with many channel IDs, skewed partitions, aliases, hash changes and missing headers. Include concurrent owners, genuine 429s and uncertain writes spanning resets. Require progress for new eligible work after safe expiry, no over-admission, no replay and zero queued or active owners after shutdown. Demonstrate that the 256th channel can no longer disable the whole store. Do not collapse unrelated tokens into one identity, discard all learned state on a timer, or merely raise the cap.

### R02 Acknowledgements wait for unrelated work

**P1 · Reproduced on both revisions · Direct MiniCarson exposure.** There are two successive places where an invocation can lose its entire response window.

**Before the dispatcher.** [The shard](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L557-L579) timestamps each read and [retains the interaction’s age](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L794-L809). [Client ingestion](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordClient/DiscordClient.swift#L330-L365) offers an interaction before projecting that same event. It still awaits projection and public publication of every earlier event on that shard before reaching the interaction. In `RuntimeReview`, a single earlier projection held for three seconds plus one nanosecond left READY true, zero active handlers and the new command in raw input. When released, the route ran, the responder expired and HTTP saw zero callbacks. Enabling `.busy` did not change the outcome.

The host wires [message and reaction projection](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/MemberActivityGatewayObserver.swift#L205-L232) through [consumer admission](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/MemberActivityGatewayObserver.swift#L519-L528) to [guild configuration and translation policy reads](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L78-L111). This is a credible place for slow storage to affect an unrelated command. The optional feature and an actual wait at incident time remain unconfirmed. The separate member lookup runs in [hydration](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/MemberActivityGatewayObserver.swift#L242-L277) and should not be blamed for an inline wait without a trace.

**At the dispatcher.** [Local admission](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/EventHandlers.swift#L299-L380) transfers at most four normal callbacks with the defaults. [Shared ownership](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/EventHandlers.swift#L427-L450) is also held until the handler returns, including post-acknowledgement cleanup. Four already deferred commands were enough to make a fifth command from another guild expire. Eight shared permits did not help. With the new [busy option](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/GatewayInteractionAdapter.swift#L408-L440), the same script sent four normal acknowledgements and one private busy reply while the four handlers remained held. The fifth route did not run. The extra slot is restricted to supported commands, holds at most one refusal, has no refusal waiters and cannot bypass HTTP capacity.

**Why this matters beyond lost replies.** The queued path [constructs a responder and invokes the router](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/GatewayInteractionAdapter.swift#L329-L355) even when the receipt is already too old. [The responder](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordInteractions/InteractionResponder.swift#L148-L161) enforces expiry at response time. A manual or [immediate handler](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordCommandDSL/CommandHandlers.swift#L164-L187) can therefore run application work before discovering that the user cannot be acknowledged. The fixture counted route entry only. It made no durable mutation.

**Recommended design.** Introduce an explicit deadline-aware policy at trusted ingress. Preserve a single authenticated delivery and timestamp. Allow bounded acknowledgement or refusal before slow application work. Maintain ordered projection and normal handler ordering when declared. If a handler depends on projected state, wait to execute it until that state is current, or refuse it. Do not run it against stale state to improve latency. Separate initial response capacity from bounded post-response work, including equivalent HTTP and transport headroom. Keep one owner for each effect and join every continuation on Stop. Provide an explicit expired-before-execution outcome so the policy can forbid business work on dead arrivals. Preserve the existing queue as a compatibility choice.

**Acceptance.** Run the four-held-plus-fifth case, held prior projection, exhausted shared permits, cancelled autocomplete cleanup, saturated transport and full metadata tests in combination. Require a timely callback or supported bounded refusal when capacity is available. Otherwise report the precise failure. Assert zero expired manual effects under the new policy, zero duplicate callbacks, no fallback after uncertainty, preserved per-shard projection order and complete release on Stop. Use the [current overload fixtures](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordBotDSLTests/GatewayBusyResponseTests.swift#L78-L152) as controls.

### R03 Cancellation can target the losing socket

**P1 · Connector behavior reproduced on both revisions · End-to-end network incidence unknown.** This is the most credible package path I found to an actual wait that cannot finish without help from the peer.

SwiftNIO’s [initializer contract](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/Sources/NIOPosix/Bootstrap.swift#L871-L891) explicitly allows multiple connection candidates. The [pinned connector](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/Sources/NIOPosix/HappyEyeballs.swift#L648-L724) may start candidate B while A is pending, select A and close B. This can occur with multiple addresses. The [dependency resolution](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Package.resolved#L50-L64) was identical across the two SDK builds.

The SDK’s [cancellation object](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/TLSPolicy.swift#L122-L150) remembers only the last installed channel. The [WebSocket initializer](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOWebSocketTransport.swift#L180-L229) installs every candidate and uses a single upgrade completion. If A wins after B starts, the established wire can use A while cancellation still targets B. On shutdown [the wire](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOWebSocketTransport.swift#L413-L429) calls that cancellation object and waits for A’s close future before discarding pending reads. [A pending read](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOWebSocketTransport.swift#L390-L403) depends on a channel callback. A silent peer can therefore hold the structured join open. A [missed heartbeat](https://docs.discord.com/developers/events/gateway) can trigger recovery correctly and still leave recovery stuck.

The [HTTP version](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOHTTPTransport.swift#L285-L316) independently discards the channel returned by `connect` and reads the last initialized wire from a shared box. The wrong wire can already be closed, while the winner is absent from the lease. [The wire reports closed](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOHTTPTransport.swift#L481-L487), and [REST can classify that as a transport-owner failure](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RESTClient.swift#L511-L531). A transient connection loss should not be indistinguishable from a deliberately shut-down transport.

**Evidence.** `NIORace` uses the actual pinned Happy Eyeballs connector, two embedded channels and the real `NIOConnectionAttempt`. It advances the embedded loop 250 ms before completing a dial. When the later candidate won, cancellation completed the winner’s close. When the earlier candidate won, it remained active and its close future was incomplete after draining scheduled work. This proves the selection mismatch. The stalled WebSocket and orphaned HTTP winner are consequences traced in source. I did not reproduce an Internet, DNS, TLS or Discord outage. [The existing latch test](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordNIOTransportTests/ConnectionAttemptTests.swift#L12-L39) exercises repeated cancellation of one channel.

**Repair and proof.** Make initialization output specific to each candidate. Bind ownership to the actual winner, including cancellation before selection. The pinned [typed connect overload](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/Sources/NIOPosix/Bootstrap.swift#L1286-L1301) is one option. Isolate upgrade completion as well. Explicitly close the selected wire before awaiting its close future. Test both winner orders, loser failure before upgrade, cancellation before and after selection, an idle receive, an HTTP upload and Stop. Withhold peer assistance and require every native channel and logical slot to be released exactly once.

### R04 A retiring shard still advertises readiness

**P1 · Reproduced on both revisions.** [Reconnect handling](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L470-L504) awaits peer status and physical close before resetting pending requests or leaving `.ready`. [The client snapshot](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordClient/DiscordClient.swift#L217-L222) derives readiness from those phases. The control children also join before the outer catch, so a stalled sibling can extend the stale interval.

In `GatewayReview` a peer sent opcode 7 with one outstanding request. During a held reconnect close, the snapshot still read `ready`, the request was still pending, and a new voice-state command reached the scripted socket. Real NIO may reject the write once its own closed flag changes. The demonstrated defect is admission and stale readiness at the shard boundary. The existing [held-close test](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordGatewayTests/GatewayReconnectBudgetTests.swift#L323-L339) checks retry credit, making it a good home for this regression.

**Repair and proof.** At the first terminal child signal, synchronously retire the current generation for application work, freeze health evidence, fail waiters with bounded partial results and transition to a non-ready phase. Then join transport cleanup. Recheck admission after every suspension. Hold close and the sibling receive separately. Require `ready == false`, no new application sends and prompt pending-request termination before either gate opens. No replacement may use the old generation.

### R05 A successful renewal can look like ownership loss

**P1 · Reproduced with a delayed renewal result · Frequency in ordinary use unknown.** The [lease store](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordTransport/ShardOwnership.swift#L179-L200) makes ticket N stale when it installs N+1. [The shard](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L754-L785) awaits that operation before it can store N+1 itself. A read or heartbeat that validates N in the gap can fail first. The retry guard compares with the shard’s still-old ticket, propagates `staleLease` and [ends sibling runs](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L886-L905). The default 60-second lease renews halfway through its lifetime.

`GatewayReview` delayed only the return of a successful renewal from a wrapper around the real in-process ledger. With the next frame inside that gap the run ended in `staleLease`. With the ticket delivered first the frame was accepted. No revocation occurred. Both paths released all leases and sleepers. The control, `SteadyReview`, completed a staggered week and three coincident-timer weeks with the direct in-process store, 20,160 ticks each. Ordinary clock coincidence by itself did not reproduce the failure. This failure **ends the run**. Whether the host notices that exit is a separate question.

**Repair and proof.** Give each shard a single renewal in progress. Validation must observe its result and then revalidate the replacement, or stop on genuine loss. Bound renewal by the remaining valid lease and ensure Stop can release a committed replacement even after cancellation. Do not ignore stale tickets. Test delayed return, actual revocation, expiry, failure and Stop in the gap.

### R06 A failed dial discards a valid Resume opportunity

**P2 · Reproduced on both revisions.** After a resumable disconnect, [a failed replacement dial](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L457-L489) leaves `connection` nil. The generic socket branch still calls `clearSession()`. The following attempt uses the original Gateway URL and needs a new Identify. [Startup admission](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayStartup.swift#L139-L155) can then wait until reset or demand refreshed discovery.

With exactly one initial Identify available and no automatic refill, direct reconnect used the Resume URL and opcode 6. Adding one failed dial made the next attempt switch to the original URL and terminate with `startupRefreshRequired`. No peer invalidation had occurred. Discord’s [Resume contract](https://docs.discord.com/developers/events/gateway#resuming) distinguishes resumable loss from an invalid session.

**Repair and proof.** Distinguish a dial that never produced a socket from closing an established generic socket. Preserve the last resumable session until a real invalidating condition. Test consecutive dial failures, Resume with the prior sequence, non-resumable opcode 9, codes 4007 and 4009, fatal codes and cancellation. Preserve bounded backoff and Identify accounting.

### R07 A routine shared-read cancellation can stop the whole bot

**P1 · Reproduced on both revisions · Optional coalescer.** Hold a coalesced [current-user GET](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/Resources/UserEndpoints.swift#L17-L28) inside an acknowledged command. Complete an unrelated [message DELETE](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/Resources/MessageEndpoints.swift#L365-L396) on the same bot identity. [REST invalidation](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RESTClient.swift#L261-L269) forwards tags to the cache but cancels every coalesced flight for that identity. [The coalescer](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RequestCoalescer.swift#L84-L91) intentionally cancels its operations and [delivers their errors to subscribers](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RequestCoalescer.swift#L159-L165).

`RateReview` received `CancellationError` on a subscriber whose task was not cancelled. `RuntimeReview` then proved the cross-component effect. The [interaction adapter](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/GatewayInteractionAdapter.swift#L352-L386) propagates that error even under `.continueInvocations`. [The supervisor](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/BotRuntime.swift#L211-L251) cancels the sibling pipelines, joins cleanup and ends `stopped` with the owning task itself uncancelled. The host would need a new runtime.

**Repair and proof.** Separate read supersession from cancellation of the calling task. Match invalidation tags where the dependency is known. Keep broad invalidation for true scope changes. Affected readers need a typed, invocation-local supersession result. Preserve terminal treatment of actual owner cancellation. Exercise disjoint and intersecting tags with two subscribers, explicit shutdown and a subsequent successful command on the same socket. Do not automatically replay a mutation.

## Other runtime findings

### R08 A rate reservation can expire before submission

**P2 · Reproduced on both revisions · Configuration-dependent.** The [reservation contract](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L70-L90) forbids beginning a send at or after expiry. [The coordinator](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitCoordinator.swift#L120-L138) tests the waiter’s deadline on admission. [The REST client](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RESTClient.swift#L384-L440) checks the exchange deadline after constructing the request. Neither check enforces the reservation’s earlier expiry.

`RateReview` set a one-second reservation and advanced a manual clock in the construction observer. At 999 ms the callback succeeded and the coordinator accepted another request. At 1,000 ms the transport still received a POST. [Completion rejected the expired reservation](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitStore.swift#L361-L369), the mutation became uncertain and the next unrelated request failed. The default 60-second reservation exceeds the default 30-second exchange. This case needs a changed lifetime, a late grant or equivalent delay.

**Repair and proof.** Reject an expired grant and recheck immediately before handoff. Carry the earliest permissible new-send deadline to the adapter, close any opened body, preserve the conservative debit and distinguish expiry before sending from uncertain completion. Exercise just-before, exact and just-after expiry, including delay inside adapter connection setup. No late write or quota refund is permissible.

### R09 Backoff holds capacity needed by unrelated writes

**P2 · Reproduced on both revisions · Finite starvation.** [An unsafe operation](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RESTClient.swift#L281-L342) holds an ordering lease across retries, which protects same-key ordering. [Ordering ownership](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitCoordinator.swift#L175-L216) also consumes a slot counted against [the total and per-identity limits](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitCoordinator.swift#L333-L348) while the attempt waits.

In `ScopeReview` mutation A received a non-global 429 with a five-second wait. With one allowed concurrent request, A had no active wire reservation but retained the sole ordering slot. B, a different identity and channel with a three-second deadline, made zero sends. With two slots B succeeded during the wait. The test used reduced limits. The default policy is susceptible only when enough independent ordering owners park together.

**Repair and proof.** Keep whole-operation FIFO for conflicting keys. Bound parked ordering state separately from active exchanges. Reserve real transport headroom for initial responses and test ordinary-work fairness. A scheduling class label alone is insufficient because [the classes share equal weight and caps](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/SchedulingPolicy.swift#L8-L13). Test the last available slot under 429, deadline, cancellation and Close. Require B to proceed while a second A remains behind the original A. Preserve Discord’s [retry rules](https://docs.discord.com/developers/topics/rate-limits#exceeding-a-rate-limit).

### R10 Normal callbacks can misreport a definite local refusal

**P2 · Reproduced on both revisions.** In `RateReview` a valid command using the built-in REST sink and an initial queue byte cap of zero returned `queueFull` with zero HTTP attempts. The responder nevertheless entered `indeterminate`. This prevents the caller from distinguishing known local refusal from a callback that Discord may already have accepted.

[The built-in sink](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordInteractions/InteractionResponseSink.swift#L87-L106) and [the normal bot path](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/BotServiceAdapter.swift#L73-L94) lack the submission evidence used by [the newer busy path](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/BotServiceAdapter.swift#L103-L111). [Failure classification](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordInteractions/InteractionResponder.swift#L579-L591) has to assume uncertainty. The normal bot adapter also rebuilds the typed callback after the responder has serialized it.

**Repair and proof.** Share the receipt-bound delivery machinery across normal and busy callbacks while preserving their distinct retry contracts. Carry submission evidence for the specific logical attempt. An unsent refusal should leave the original response available only within its original window, or expired afterwards. Preserve uncertainty on an unconfirmed send. Cover failure before ordering, during admission, after submission, explicit 429 and cancellation around each boundary. Do not make the framework replay an initial response.

### R11 A completed handler can cancel a claimed automatic deferral

**P2 · Reproduced on both revisions · Opt-in automatic deferral.** [The task group](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordInteractions/InteractionResponder.swift#L396-L427) cancels its remaining children as soon as the handler returns. This includes a timer child that has already claimed the initial response and entered delivery. `RateReview` made the handler return 42 after the sink began waiting on a cancellable gate. The wrapper returned 42, the response was `indeterminate` and no delivery was confirmed. The [existing success test](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordInteractionsTests/InteractionLifecycleTests.swift#L490-L509) waits for acknowledgement to finish before allowing the handler to return.

This matters to direct users and [the optional HTTP interaction path](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordInteractions/InteractionHTTPApplication.swift#L128-L155). The [inline slot](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordInteractions/InteractionHTTPApplication.swift#L211-L230) can already be consumed. The trusted Gateway adapter does not install this timer, and [the typed HTTP DSL](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordCommandDSL/CommandApplication.swift#L42-L58) explicitly rejects competing automatic deferral.

**Repair and proof.** Allow a handler to cancel a timer that has not claimed the response. Once claimed, join delivery under the original deadline and propagate its outcome. Test handler success, error and cancellation while delivery is in flight, including ambiguous completion. Require one callback owner and no synthetic success or fallback replay.

### R12 Unsent requests consume socket-lifetime correlation keys

**P2 · Reproduced on both revisions · Correlated Gateway requests only.** [Request registration](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L337-L353) precedes [intent and admission checks](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L385-L401). [Removal](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayRequests.swift#L171-L197) retires a nonce even if no send was possible. With `maximumRequestKeys = 2`, two failed full-member requests lacking the required intent used both keys. A third valid targeted request failed with `commandCapacityExceeded`. The peer saw zero member commands and pending count was zero.

Retiring a possibly transmitted nonce protects against late replies. The [documented generation-local cap](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/Gateway.md#L223-L249) also limits successful use to 4,096 retained keys by default. I found no equivalent correlated member-request call on the inspected MiniCarson path.

**Repair and proof.** Separate reserved, submitted and retired keys. Release proven-unsent reservations while retaining late-response protection for submitted requests, including ambiguous sends. Surface retirement pressure separately from pending count. Test unsupported intents, rate denial and cancellation before handoff followed by a valid request, then repeat after a real write with a late reply.

### R13 Sparse updates keep old fields fresh indefinitely

**P2 · Reproduced on both revisions · Optional entity cache.** [Each accepted observation](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordCache/EntityCache.swift#L151-L189) assigns a fresh deadline to the entire [merged snapshot](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordCache/EntityCache.swift#L464-L478), including inherited fields and retained completeness. [Refresh](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordCache/EntityCache.swift#L239-L264) can therefore skip the loader for fields that have not been observed within the [configured freshness ceiling](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordCache/CacheValues.swift#L154-L172).

With the 30-second minimal policy, a complete name at time zero reloaded at 31 seconds without intervening activity. A topic-only patch at second 29 prevented the reload. After 100 topic-only patches, the same 2,902-second-old name still satisfied a complete read with zero loads. The global revision that can supersede unrelated in-flight refreshes is a separately [documented tradeoff](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordCache/DiscordCache.docc/Guides/ScopedEntityState.md#L39-L49).

**Repair and proof.** Initially clamp merged freshness to the oldest inherited value or downgrade completeness and require revalidation. Adopt per-field expiry only if measured hit-rate loss warrants it. Verify omitted fields, explicit null, redaction, replacement, deletion, fresh READY and Resume boundaries. Preserve the rule that cached data cannot authorize a current operation.

### R14 A confirmed integration deletion leaves cached webhooks visible

**P2 · Reproduced on both revisions · Opt-in HTTP cache.** Discord’s [Delete Guild Integration](https://docs.discord.com/developers/resources/guild#delete-guild-integration) also removes its associated webhooks. [The deletion](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/Resources/GuildEndpoints.swift#L595-L605) uses [guild invalidation tags](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/Resources/GuildEndpoints.swift#L637-L643), which omit [the webhook catalog](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/Resources/WebhookEndpoints.swift#L249-L264).

`CacheReview` modeled an integration with one associated webhook. It primed the list, received a successful deletion and read again two seconds later. A 30-second cache returned the old one-element list after two total exchanges. The uncached control fetched the empty list on exchange three. The fixture measured local reuse. The timing of a remote cascade remains unverified.

**Repair and proof.** Extend invalidation to affected webhook lists and objects. Add a small cross-catalog test table for documented cascade effects and verify that unrelated identities remain independent. Use it for completed-cache entries and, together with R07, in-flight reads.

## Voice and optional products

These issues can degrade their respective features. I have no evidence that voice or an Activity triggered the reported command outage. The tests use scripted control peers, injected readiness and synthetic silence. They establish local lifecycle and timing behavior only. They do not establish live audio quality, real device behavior, independent cryptographic assurance or Discord interoperability.

### R15 A failed voice session keeps its guild slot

**P1 for multi-guild voice · Reproduced.** After a successful join, let the owned session fail without an external leave. [The manager](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceManager.swift#L481-L506) stops the session and counts the failure but clears only the session and task. The guild entry, routing generation and credential state remain. [Admission](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceManager.swift#L155-L163) still counts the entry. This conflicts with the [documented failure-retention rule](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/VoiceSessions.md#L34-L43).

In `OptionalReview`, a manager limited to one guild reported one retained guild, zero active sessions, a live routing generation and no leave. A second guild got `capacityExceeded`. Explicit Stop then issued one leave and returned the count to zero. The [existing failure test](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordVoiceTests/VoiceManagerTests.swift#L473-L488) stops the manager before taking its final snapshot.

**Repair and proof.** Retire the exact finished generation, discard its ephemeral state, and serialize any required main-Gateway leave through the existing owner. Avoid joining the finishing task from itself. A late callback must never remove or leave a replacement. Assert the next guild can join without a global Stop and that concurrent explicit leave, replacement and Stop send at most one leave for the retired owner. MiniCarson has its own [explicit leave path](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/MusicVoiceReadiness.swift#L1071-L1086), so check which failure exits actually reach it.

### R16 Voice readiness precedes usable media and can override speaking intent

**P1 for playback startup · Reproduced.** [Authorization](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L683-L702) commits `.ready` before awaiting Speaking and enabling media. [The public pipeline](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L338-L354) is already visible. During a held first Speaking write, `VoiceReview` observed a non-nil pipeline with `authorized == false`. [Starting playback](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L397-L428) attempted a competing Speaking write, returned `unavailable` and disposed the session. MiniCarson’s [extra readiness check](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/MusicVoiceSessionFactory.swift#L188-L216) mitigates this initial race.

The same function sends Speaking on every successful reauthorization. After an explicit `setSpeaking(false)` and a membership change, the probe saw outbound values `[1, 0, 1]` and an enabled send gate without another user request. This is an observed signaling and state change. No audio capture was tested or implied.

**Repair and proof.** Keep protocol authorization, application speaking intent and permission to send distinct. Publish usable readiness only after all prerequisites complete for the same session generation. Preserve an explicit off state through membership and Resume. Reject premature play without destroying a healthy owner. Gate the first write, exercise stop and reconnect during it, then prove that one new intentional talkspurt works.

### R17 Slow UDP setup prevents timely control reads and breaks retry

**P2 · Reproduced.** The only [control reader](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L507-L536) awaits [UDP discovery](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L600-L620) after saving its datagram transport. The heartbeat runs independently but its ACK waits behind that work. With a scripted one-second heartbeat, the peer immediately queued the first ACK. The client had read only Hello and Ready when the next deadline fired.

[The reducer](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceStateMachine.swift#L300-L320) correctly selects a fresh Identify for this pre-selection failure. [Retry cleanup](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L281-L321) retains the old datagram owner. `VoiceReview` observed the second Identify followed by `invalidTransition` on the replacement Ready because the old datagram was still installed. Existing post-selection behavior intentionally differs.

**Repair and proof.** Keep control intake able to process heartbeat replies during bounded discovery, with ordered application of dependent transitions. Dispose and clear partially initialized UDP state before fresh Identify, while preserving the established owner for a genuine Resume. Delay each discovery stage, inject timely and missing ACKs separately, then test repeated joins and zero retained sockets.

### R18 Audio can stay silent after an idle interval

**P1 for continuous playout · Reproduced locally.** [Speaking-off](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceMediaPipeline.swift#L261-L269) clears pacing. [Sending](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceMediaPipeline.swift#L355-L391) advances RTP time only for frames it processes. The receiver’s [empty playout](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceMediaPipeline.swift#L492-L525) advances expected media time even while the sender is idle. A subsequent in-order packet can fail the [timestamp check](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceMediaPipeline.swift#L427-L448) as `duplicateOrLate`. Equal-rate sending and playout then keep the offset.

`OptionalReview` passed the SDK’s five termination-silence packets through two local pipelines, kept the same source, and resumed at 20 ms cadence. With no empty slot, all ten next packets played. With one or ten empty slots, **all ten** were rejected as late. This concerns the time between talkspurts. The [existing DTX test](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordVoiceTests/VoiceMediaPipelineTests.swift#L736-L765) supplies already-advanced timestamps.

**Repair and proof.** Give the sender a monotonic sample-time anchor across discontinuities, or explicitly negotiate a new trusted playout anchor. Preserve real late-packet filtering, sequence behavior, wraparound and packet history. Check short and long pauses, the five-frame termination sequence, DTX, reorder, Resume and stop/start with actual decoded output. [RTP sampling time](https://www.rfc-editor.org/rfc/rfc3550.html#section-5.1) · [Opus RTP clock](https://www.rfc-editor.org/rfc/rfc7587.html#section-4.1) · [Discord voice guidance](https://docs.discord.com/developers/topics/voice-connections)

### R19 Speaker turnover exhausts a different limit than active speakers

**P2 · Reproduced at the pipeline boundary.** [Composition](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L621-L635) uses one configured value, default 64, for the number of live decoders and the lifetime of distinct received audio sources under a transport key. [Membership changes](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L716-L744) can release a decoder. [The packet owner](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoiceCrypto/VoiceTransportCipher.swift#L110-L122) deliberately retains prior source history until closure. When that limit is reached, [the receive loop](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L542-L556) counts rejections but can stay ready.

With one live slot, source A sent a valid packet and departed. Source B registered in the free slot. Its first packet failed with `receiveStreamLimit` when the history cap was one, and succeeded with a cap of two. Registration alone does not consume this lifetime allowance. A source must actually reach packet processing.

**Repair and proof.** Separate concurrent decoder and lifetime source budgets. Preserve the [no-eviction guarantee](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/Voice.md#L332-L339) for packet history. Surface terminal exhaustion as an explicit fresh-session requirement, or decline new sources before advertising them as playable. Run turnover beyond the configured history cap and distinguish ordinary packet loss from persistent inability to receive a new source.

### R20 Activity start reports success after rejecting READY

**P2 · Reproduced.** [The Activity client](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordActivities/ActivityClient.swift#L385-L396) resumes startup before accounting for READY in the event buffer. [Frame and retained-event byte limits](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordActivities/ActivityTransport.swift#L96-L114) are independently configurable. A 137-byte READY with a 137-byte event budget started normally and retained one event. At 136 bytes the same startup returned success, then [cleanup](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordActivities/ActivityClient.swift#L519-L535) closed the transport with zero events.

**Repair and proof.** Reserve event bytes and commit the READY event before resuming startup. Verify exact capacity, one-byte shortage, concurrent cancellation and repeated close. Require one successful start with a retained event or one explicit overload with complete cleanup.

### R21 The browser bridge accumulates uncounted release promises

**P2 · Reproduced with Node and a scripted host.** [Repeated subscribe then abort](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Browser/DiscordActivityBridge/ActivityBridge.mjs#L330-L353) can keep one upstream transition pending while returning the listener count to zero. Each final local abort [adds a new deferred release](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Browser/DiscordActivityBridge/ActivityBridge.mjs#L480-L511). The running transition suppresses another wire request, but its release list has no count limit.

With listener, subscription and pending-request limits each set to one, `BridgeReview` held the host acknowledgement. Node observed 6, 20, 132 and 1,028 unsettled promises after 1, 8, 64 and 512 cycles. The bridge reported one upstream request and zero listeners. After close the fixture reported one unsettled promise and no pending bridge requests. This is growth during the pending interval. The counter covered the whole fixture. It cannot measure retained bytes or establish permanent retention.

**Repair and proof.** Give each upstream transition one bounded completion owner. Avoid adding a promise or attached reaction for every aborted listener. Count retained release obligations explicitly. Exercise repeated churn with a withheld acknowledgement, eventual acknowledgement, timeout and close. Require stable retained work, one reconciled unsubscribe when needed and zero listener registrations on exit.

## Release and documentation

### R22 Certification is comparing a different version line from the consumer

**P1 for publication · Verified against two compiled SDKs.** [The published tag](https://github.com/Aurum-Studios/DiscordKit/tree/8bfc38b5d6956340442cb7e92e66678f25176846) is `v1.1.69`. [The local guide](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/ReleaseTooling.md#L102-L115) still asks for a root comparison at `0.19.0`. [The native CI driver](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tools/ci/teamcity_native.py#L38-L43) uses `0.20.0` against pre-1.0 baselines. [The publication job](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/.teamcity/Delivery.kt#L83-L113) accepts a separately supplied base version. [Release preparation](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tools/ci/github_release.py#L225-L236) checks certification and asset identity without applying a comparison against the latest shipped public API at that requested base.

| Same macOS arm64 toolchain | Result from the repository checker |
| --- | --- |
| Preserved `0.19.0` baseline → current source labeled `0.19.0` | Rejected as breaking |
| Preserved `0.19.0` baseline → current source labeled `0.20.0` | Accepted by its pre-1.0 exception |
| Fresh `1.1.69` tag graph → current source labeled **hypothetical** `1.2.0` | Rejected, requires major under the current rule |
| Independent macro and extension baselines → current `0.15.0` snapshots | Both accepted, no changes |

The like-for-like root comparison found 14,859 public symbols at the tag and 14,921 on current source. There were **62 additions, one changed signature fingerprint, zero removals and 80 added relationships**. The changed fingerprint is the [delegating interaction adapter initializer](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/GatewayInteractionAdapter.swift#L187-L200), which the compiler now describes as `convenience`. Its earlier call shape still compiled in the review. The [checker](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tools/DiscordKitTools/scripts/api_baseline.py#L153-L196) also counts cases inside brand-new enums as breaking. Its classification needs interpretation.

There is a demonstrated break independent of that conservatism. `EmbedSwitch.swift` compiles unchanged against the [old public enum](https://github.com/Aurum-Studios/DiscordKit/blob/8bfc38b5d6956340442cb7e92e66678f25176846/Sources/DiscordModels/MessageValues.swift#L253-L270). The current [`MessageEmbedType.audio` case](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordModels/MessageValues.swift#L254-L273) makes that switch non-exhaustive. The [original plan](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/Plans/DKIT-3.md#L162-L171) already acknowledges this migration. I did not find that exhaustive switch in MiniCarson’s inspected runtime sources.

**Repair and proof.** Bind public API and compatibility evidence to the previous shipped tag, the promoted commit and the requested stable base before adding build metadata. Retain tag, revision, platform, toolchain, baseline digest, comparison, consumer fixture and explicit compatibility decision together. Preserve previous baselines. Either preserve the old consumer contract or select a release line consistent with the actual breaking delta and document migration. Do not infer a release decision from the hypothetical version used here. Validate both permitted additive and rejected breaking promotions without publishing.

### R23 The architecture guide and clean-build instructions drift from the implementation

**P3 · Verified.** The [architecture diagram](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/Architecture.md#L157-L164) shows direct Client → Interactions and Voice → Gateway dependencies. The [explanatory text](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/Architecture.md#L198-L204) repeats the first. Neither edge exists in the [manifest](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Package.swift#L84-L102). The client supplies a package-only event callback, BotDSL creates the interaction context, and Voice receives an injected command sender. The product graph audit passed. Correct the diagram and validate asserted edges against the evaluated manifest, distinguishing injected messages from import dependencies.

On this host, `build_documentation_site.py --archive-only --jobs 2` converted all 33 root modules, then SwiftPM could not load `DiscordDSLMacrosPackageTests` during graph generation. Running the [macro](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Packages/DiscordDSLMacros/Package.swift#L24-L46) and [extension](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Packages/DiscordDSLExtensions/Package.swift#L11-L32) test packages first, emitting their graphs and assembling with `--skip-symbol-graphs` produced all 36 modules with strict diagnostics. This is a cold-start prerequisite observed on Swift 6.4.2. Document or remove that dependency and test the published local command from a clean export. Do not infer a hosted 6.4.1 failure.

## Open questions and deliberate tradeoffs

The following are separate from the reproduced defects. Each needs evidence appropriate to its boundary before changing defaults.

- **Heartbeat ACKs can precede readiness.** A scripted peer acknowledged 180 consecutive heartbeats after Identify without sending READY. The shard remained `identifying` on generation 1 and accepted a subsequent READY. [Hello and control writes](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L521-L545) have deadlines. Session readiness has a different contract. Discord [explicitly advises continuing heartbeats during an outage](https://docs.discord.com/developers/events/gateway#sending-heartbeats). Expose time since successful Identify or Resume and a configurable degraded-state alert. Avoid a forced Identify loop. A quiet ready shard is also a valid state.
- **A full raw queue is a continuity failure.** The default [NIO buffer](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOWebSocketTransport.swift#L20-L46) permits eight messages and 1 MiB in aggregate. The [raw shard queue](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordGateway/GatewayShard.swift#L29-L57) permits 128 events and 4 MiB. They are distinct. A wire overflow can trigger reconnect, while raw overflow ends the run. A [private publication failure](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/GatewayInteractionAdapter.swift#L291-L302) can also surface through [the projection error mapping](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordClient/DiscordClient.swift#L338-L352) as `invalidPayload`. Preserve separate failure categories and test replay bursts with a held reducer before changing capacities.
- **HTTP ingress handoff needs a cancellation test.** [Accept](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOHTTPIngress.swift#L144-L166) marks the channel handed off inside [a deadline race](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordTransport/Lifecycle.swift#L57-L76) that can still throw. [Listener cleanup](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordNIOTransport/NIOHTTPIngress.swift#L243-L266) preserves handed-off sockets. Cancel between handoff and return and require either a delivered responder or a closed peer. The potential ownership gap is based on source inspection. I did not force that interleaving.
- **Voice reauthorization needs a terminal outcome.** The [DAVE owner](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordDAVE/DAVEProtocolSession.swift#L332-L339) can close on self-disconnect. [The Voice supervisor](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L683-L695) treats every non-cancellation authorization error as pending, and its [initial handshake check](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordVoice/VoiceSession.swift#L562-L570) runs once per socket. Test a later terminal backend transition with continuing ACKs and no intervening Gateway event. Require visible termination or bounded re-establishment with media still gated. This hypothesis still needs a review of the combined behavior.
- **RPC and Activity own writes longer than callers.** [RPC documents this](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordRPC/RPCClient.swift#L197-L206). [Its sole writer](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordRPC/RPCClient.swift#L333-L355) and [the Activity writer](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordActivities/ActivityClient.swift#L299-L321) can be busy after pending callers time out. Test a transport that never completes a write until close. Track writer age and bound loss of progress at the session level without replaying the request. Also reconcile the [eight-byte framing overhead](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordRPC/RPCFraming.swift#L48-L60) with [the default Unix write cap](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordUnixPlatform/UnixIPCTransport.swift#L63-L76). [The native test](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tests/DiscordUnixPlatformTests/UnixRPCIntegrationTests.swift#L88-L92) explicitly budgets 4,104 bytes for a 4,096-byte payload.
- **Shutdown needs a cooperative dependency.** [Structured deadline races](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordTransport/Lifecycle.swift#L43-L76) cancel and join the loser. An uncooperative callback can keep the owner waiting. Retain joined cleanup, add per-owner timing and test physical cancellation at transport and storage boundaries. An application callback should use [the nonjoining stop request](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/BotRuntime.swift#L142-L173) when a joining shutdown would wait for itself. Avoid detached replacement generations.

### Architecture worth preserving

The graph check examined all 33 root products, 365 runtime Swift files and 843 import observations. The source review followed the highest-risk execution and ownership paths, then sampled surrounding contracts and test coverage. This is not a claim of exhaustive semantic review of every model field, codec calculation or supported platform.

| Product group | Review disposition |
| --- | --- |
| DiscordBits, DiscordCore, DiscordModels, DiscordKit | Preserve exact IDs, field presence, raw future values and the narrow umbrella. Exercise old consumers when adding public cases. |
| DiscordTransport, DiscordFoundationTransport, DiscordNIOTransport, DiscordUnixPlatform, DiscordApplePlatform | Keep explicit platform injection and separate native ownership. Fix the NIO race. Foundation, Unix and Apple lifecycle results do not qualify Linux networking or devices. |
| DiscordGateway, DiscordClient, DiscordBotDSL | Keep a single shard receiver and one authenticated path. Separate response progress from projection and invalidate a retiring generation immediately. |
| DiscordDSL, DiscordCommandDSL, DiscordCommands, DiscordInteractions | Preserve compile-time definitions and the one-response owner. Make expiry, cancellation and delivery certainty consistent across typed and manual paths. |
| DiscordHTTP, DiscordCache | Preserve independent HTTP adoption and opt-in caches. Change rate state lifetimes and make invalidation explicit across catalogs. |
| DiscordLogging, DiscordLogHandlers | Keep application-owned logging and finite content-free interval IDs. [File output is synchronous](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordLogHandlers/DiscordFileLogHandler.swift#L98-L110). Do not add blocking incident export to a heartbeat or response path. |
| DiscordOAuth, DiscordGameServices, DiscordCommerce | Keep explicit service contracts and durable compare-and-exchange ownership. [OAuth close](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordOAuth/TokenCoordinator.swift#L298-L312) joins owned exchanges, while the application must join mutations. No real-provider acceptance was attempted. |
| DiscordRPC, DiscordCertifiedDevices, DiscordActivities, DiscordSocial | Preserve adapter isolation and caller-owned provider lifetimes. Exercise terminal cleanup, queue accounting and state changes across suspension. Native Social parity remains limited. |
| DiscordVoice, DiscordMedia, DiscordVoiceCodecs, DiscordVoiceCrypto, DiscordMLS, DiscordDAVE | Preserve exact-session ownership and separate protocol and media responsibilities. Address R15–R19 before changing codecs or substituting the media stack. |
| Separate authoring and browser packages | Keep SwiftSyntax and plugins outside runtime products. The macro and extension tests passed. The browser bridge needs bounded release ownership. |

## Repair order and acceptance

I would make the following changes as separate, reviewable units. This is a prioritization for planning. No issue, branch or implementation has been created. In each unit, first capture the failing behavior with an injected clock or peer, then demonstrate the corrected behavior on the exact candidate and preserve its negative controls.

| Order | Owner and scope | Minimum exit evidence |
| --- | --- | --- |
| 1 | **DiscordHTTP** — R01, R08 and R09. Give learned state a safe retirement rule and guarantee completion capacity. | Both rotating-token and stable-bot workloads keep making progress. Active 429s, concurrent debits, uncertainty and cross-resource restrictions survive. Expired grants cannot start a send. |
| 2 | **DiscordClient, DiscordGateway and DiscordBotDSL** — R02. Isolate acknowledgement intake from earlier projections and post-response cleanup. | A fifth eligible invocation gets one response or bounded refusal before the original cutoff. No expired work enters business handlers under the new policy. A stuck reducer does not suspend control traffic or consume all initial-response capacity. |
| 3 | **DiscordNIOTransport and DiscordGateway** — R03–R06 and R12. Tie ownership to the selected connection and coordinate generation transitions. | Both candidate orders, held close, failed dial, competing renewal and genuine revocation pass with correct readiness, retained Resume state where valid and no leaked resources. |
| 4 | **DiscordInteractions and DiscordHTTP** — R07, R10, R11, R13 and R14. Separate cancellation, supersession, refusal and uncertainty. | Unaffected commands survive read invalidation. Claimed responses are joined. Unsent work is classified correctly. Stale fields and invalidated resources reload. |
| 5 | **DiscordVoice and DiscordActivities** — R15–R21. Repair lifecycle transitions, audio timing and participant turnover independently. | The local controls in the evidence kit turn into permanent regressions. Real audio, interoperability and browser-host acceptance have separate evidence. |
| Before publication | **Release tooling and guides** — R22–R23. Keep release evidence tied to the actual consumer baseline. | A current public API comparison, old consumer compilation, migration notes, clean archive build, reviewed SDK version and matching same-candidate CI receipts. |

### Design constraints for the first two units

- **Use two lifetimes for two kinds of state.** A rate bucket is authoritative for as long as a quota, alias or possible outstanding effect depends on it. An interaction token is ephemeral. An expired token must not indefinitely consume scarce routing capacity. A stable bot credential may remain live for months and needs a different retirement rule for idle major resources. Keep the opaque per-token identity. A shared identity creates unrelated FIFO coupling.
- **Make the state transition observable before the wait.** Mark ownership as acquiring, active, retiring or failed before suspending for work that can change the answer. Keep generation checks after suspension. Publish health from the same owner that decides whether work can proceed.
- **Separate acknowledgement from completion.** After a confirmed defer, transfer slow follow-up work only to an explicitly bounded, supervised owner. Preserve user-visible response rules, one initial callback, per-resource ordering and limits on concurrent durable effects. Do not automatically defer operations that need a modal or autocomplete result.
- **Preserve the decision on an uncertain effect.** A transport timeout does not establish that the remote side failed to act. Refuse, stop, or require explicit reconciliation as the evidence permits. No generic duplicate responses, blind mutation retries or new uncoordinated quota stores.
- **Keep backward compatibility explicit.** Introduce any changed scheduling policy through an additive opt-in first. Existing queue and ordering users may rely on execution even when their reply window has closed. Document the effects of dropping expired invocations and adding public Swift cases. Audit the old interface under R22.
- **Keep the scope small.** There is no evidence here that replacing Swift concurrency, switching networking libraries, splitting the repository, rewriting the bot in another language or expanding the number of workers would cure the observed failure.

### Qualification before MiniCarson adoption

1. **Reproduce the exact failure.** Promote the supplied observations to assertions in their owning test modules. Use the same default limits as well as small boundary values. Include negative controls for header-free callbacks, unchanged keys, stale completions, real loss of ownership and a non-responding peer.
2. **Prove sustained progress.** Run the accelerated week and an additional turnover workload beyond ten times the metadata limit. Vary traffic across shards, routes and major resources. Record first and last progress, time to recovery, p50/p95/p99 receipt-to-acknowledgement, deadline misses, refusal reasons, state occupancy and released owners. A test that ends at the first bounded refusal does not establish recovery.
3. **Prove the real runtime.** Run native macOS and Linux checks on the exact candidate under the existing TeamCity phase barriers. Add an instrumented wall-clock soak long enough to cover the reported multi-day interval on a representative, isolated Linux host. Include fresh token churn, controlled peer stalls and reconnects, then a quiescent interval and renewed traffic. Report memory, descriptors, worker threads, live tasks and queue ages alongside throughput. The [fixed-working-set soak](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Docs/Scalability.md#L189-L201) remains useful for a different question.
4. **Review independently and deliver deliberately.** Bind tests, public API evidence, documentation and source archive to the selected commit. Qualify the exact release artifact against MiniCarson’s pinned dependency checks. Re-run the [MINI-17](https://issues.aurum-studios.com/issue/MINI-17) storage and autocomplete holds. Explicitly choose the overload policy and verify whether the member-activity reducer needs a bounded local snapshot. Keep business authorization and mutation ordering in MiniCarson.
5. **Separate delivery from acceptance.** After separately authorized rollout, verify the installed SDK and bot revision, a fresh READY, a harmless command with a confirmed response, an unrelated command during pressure, a successful follow-up where appropriate and independent management responsiveness. On regression, stop the affected generation through the host’s joined lifecycle and use the last compatible approved artifact. Retain incident evidence first. No automatic reboot or replay is part of this recommendation.

## Next incident

Start by locating **the last completed stage of the first missed command** and comparing it with the previous success. Capture these measurements before replacement when possible. The fields below are proposed where the current package does not expose them. Record a monotonic age and a bounded, run-local correlation ID at each boundary. Attach the build and generation at the capture level. Never log interaction tokens, raw payloads, member IDs, tenant labels or credential-derived keys.

| Observation | Strongest interpretation | What would distinguish it |
| --- | --- | --- |
| Receipt and route entry advance. HTTP submissions flatten. `rate_limit.metadata_full` rises. | R01 admission refusal | Inspect learned versus reclaimable entries, busiest partition occupancy and response header **presence** on initial and continuation traffic separately. |
| The last operation reached HTTP. New work fails even on unrelated identities. | Authority disabled after a completion failure | Correlate `http.admission.unavailable`, `rate_limit.coordinator_unavailable`, last reservation age and the observation that failed. Distinguish R01 from R08 or a store outage. |
| Gateway frames advance. Raw backlog ages. Trusted dispatch never starts. | Prior ingestion or projection wait | Capture oldest unprojected event age and time in the reducer. Compare with host storage latency and settings availability. |
| Dispatch is queued, four normal handlers remain occupied, and several have already acknowledged. | R02 local saturation | Distinguish pre-response and post-response ownership, oldest handler age, shared permits, busy-slot status and drops. |
| ACKs or event receipt stop while the old generation still claims READY. | Stalled socket, close or supervisor | Capture last heartbeat send and ACK ages, terminal-control receipt, winner channel, close-start/finish and current lease generation. Quiet command traffic alone is inconclusive. |
| The runtime stops or fails, especially during recovery. | A terminal child escaped | Capture original stage, category, cleanup join, renewal progress, reconnect budget and whether actual caller cancellation was requested. |
| Host bootstrap also fails or local evidence disappears. | Independent host path or common dependency | Preserve host authorization outcome category, storage availability, monitor journal continuity, process incarnation and placement. An HTTP 401 on a signed-out probe only shows reachability. |

**Use the existing signals first.** [The SDK categories](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordBotDSL/BotFailureDiagnostic.swift#L95-L108) and [MiniCarson’s invocation and runtime log hooks](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/RuntimeFailureLogging.swift#L11-L42) are already useful when errors reach them. [Scheduling snapshots](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordHTTP/RateLimitCoordinator.swift#L271-L278) expose aggregate metadata and ordering counts. The [consumer samples the initial coordinator only at trace level](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L1426-L1445), and [its projection](https://github.com/Aurum-Studios/MiniCarson/blob/23cf175393478ceb18f300df1ef79103c380f4b7/Sources/MiniCarsonRuntime/BotRuntimeFactory.swift#L1528-L1540) emits queued requests, active reservations and queued bytes, omitting the retained metadata count. The SDK does not report per-partition reclaimability or a structured unavailable flag there.

**Add a low-volume progress record.** Keep fixed counters for socket interaction receipts, private offers, normal admission, refusals, callbacks attempted, confirmed, expired, definitely unsent and uncertain. Retain the age of the oldest active item and the last successful transition at each boundary. Count diagnostic loss. Use a bounded host-owned ring and checkpoint significant transitions independently of the failing dispatcher. The SDK should expose the observation, while the host owns persistence, generation validation and operator access. [Existing timing sinks](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Sources/DiscordLogging/DiscordIntervalTiming.swift#L187-L202) must remain prompt. Do not require permanent trace logging.

**Use real traffic to challenge the leading theory.** At 100 distinct bucket-bearing callbacks per day, 2,048 successful callbacks represent roughly 20 days of traffic. At 720 per day they represent about 2.8 days. Those estimates describe total capacity. The timing of the first and last denial varies with the workload. A low count or missing callback headers weakens the per-token explanation. Check ordinary bot major-resource churn and continuation responses independently. A new `READY` within the same runtime leaves both rate stores in place.

## Review receipt

**Reviewer** — Codex, independent architecture and reliability review, 13 December 2026 Central time. I used the repository review contract, Superpowers systematic debugging and verification, and three independent read-only subsystem reviews. I traced the consumer wiring, checked the reviewers’ claims against source and ran the experiments separately. No implementation or service change was authorized or performed.

| Evidence | Exact scope |
| --- | --- |
| Candidate | `cbc1940dd0b5371774d484d37a8ebe67a239bf26` · tree `5aa41d7aa2a3f045eade75d04114e8c58cc1c93d` |
| Comparison base | `41be5c79f1abf95db89be6864cc0f17c8e09bd6a` · verified GitHub main. Full-package review, including pre-existing behavior. |
| Consumer baseline | `8bfc38b5d6956340442cb7e92e66678f25176846` · `v1.1.69` · the SDK in the historical MiniCarson deployment |
| Host | macOS 27.2.1 arm64, Xcode 27.2 build 27B52, Apple Swift 6.4.2, Python 3.14.0, Node 24.22.3 for the browser tests and 24.22.1 for the locked artifact fixtures |
| Isolation | Git archive exports, private mutable build and module output, serialized SwiftPM builds, at most two build jobs and serialized Swift Testing. All 4,643 tracked candidate files and 2,615 selected tag inputs matched their Git blobs. Both SDKs used identical manifests and lockfiles. |
| Dependency digest | `Package.resolved` SHA-256 `dd6c86faf979e3b991553d84ae0b378105629a3a010d71f842ed84dda9bf263c` |
| Hosted context | [Certification 7183](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_Certification/7183) succeeded for `41be5c7`. [Preparation 7068](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_PrepareRelease/7068) used `a11ce87`. Neither constitutes publication of the reviewed local tip. |

### Executed checks

| Check | Outcome |
| --- | --- |
| Candidate native debug build and root test suite | **2,800 tests in 348 suites passed**. Discovery found 2,800 distinct leaves in 34 modules. The four local macOS assignments covered all modules once. |
| Published tag under the same toolchain | **2,713 tests in 340 suites, one issue**. [HTTPAdapterTests.requestValidation](https://github.com/Aurum-Studios/DiscordKit/blob/8bfc38b5d6956340442cb7e92e66678f25176846/Tests/DiscordNIOTransportTests/HTTPAdapterTests.swift#L637-L653) expected `invalidRequest` for `hostNUL` and received `connectionFailed`. The current suite passed. This is separate from the stall. |
| Separate packages | 34 macro tests, 6 extension tests and 106 Swift developer-tool tests passed. The two independent API baselines matched. |
| Browser and Python | 38 Node tests and 236 release-tool Python tests passed. Of 747 CI Python tests, 741 passed and 6 Linux-only process tests skipped. The restricted run first reported two unknown process-group states. Repeating with process visibility resolved both. Enabling two locked artifact fixtures from the local cache removed two additional skips. |
| Documentation | 32 example listings matched. Strict DocC converted and merged 36 public modules after the R23 prerequisite. I checked the generated navigator data for the umbrella and five runtime modules. Offline Knowledge Base verification covered 30 sources and 36 planned pages, with zero link warnings. |
| Source and contracts | The callable audit found 10,932 explicit declarations across 1,005 Swift files with zero missing comments. The graph, historical report evidence, Social catalog and maintenance checks passed for their recorded scopes. The maintenance record’s next review date is 13 December 2026. |
| Inventory, generation and parity | Passed at the recorded review date and at 13 December. Five generated outputs were byte-identical. The inventory contains 18,269 discovery records, 15,481 pending semantic review and 256 mapped implemented endpoints. Counts overlap across source kinds and do not imply full Discord API parity. |
| Public API | R22 records the passing and rejected comparisons. Both source graphs used the same compiler and platform. The old switch compiled on the tag and failed on current source. |
| Hygiene | Copyright coverage included 187 inline and 4,456 centrally covered or independently owned files. Candidate whitespace checks passed. The original branch, index, worktrees and MiniCarson checkout were preserved. |

The compiler emitted existing deprecation and unnecessary-`try` warnings and SwiftPM warned that its native build-system option is deprecated. The repository uses that option for the current native job layout. The local compiler is newer than the [Swift 6.4.1 CI pin](https://github.com/Aurum-Studios/DiscordKit/blob/41be5c79f1abf95db89be6864cc0f17c8e09bd6a/Tools/ci/provisioning-policy.v1.json#L1-L10). The original SwiftPM sandbox could not load a manifest. The checks used the host toolchain in the isolated exports.

### Reproducing the results

The companion **DiscordKit-Offline-Review-Evidence.zip** contains the independent probe sources, a replay runner, the original paired observations, the end-to-end runner checks, a compact API comparison and instructions. It contains no product binaries, downloaded dependencies or live traffic. The original six trials comprised three paired experiments per revision. Verification of the replay runner added one pair per revision with the same totals. Partition order varies by process. The probes are observations of existing defects. A successful runner exit only confirms that it collected observations.

The core commands below ran from each isolated export. The release tag’s failing baseline remains a failing result. The additional commands and paths used for the audits are in the companion evidence.

```sh
swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests
swift test list --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build
swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --no-parallel
```

**Limits.** The review did not run a live bot, contact Discord using a bot account, change MiniCarson, exercise production storage, publish a release or inspect private customer payloads. No new hosted, Linux, device, binary ABI, long wall-clock soak, full example build matrix or independent media-interoperability qualification is claimed. Local timing observations do not measure hosted throughput. The recommended repair order is an engineering judgment. Actual incident attribution requires the missing progress evidence.

**Disposition.** Retain these observations for issue planning and independent verification of the next candidate. The findings apply to the revisions named here. No tracked review record, implementation patch, tracker change, push, deployment or publication was made.

## Phase 1 checkpoint review · 14 December 2026

The independent read-only checkpoint review examined `71fba1afe71a5099d0a52c643aa0b04b5305fb77`
against approved base `ba8fbca7a5ce75215bca20a478b6f4aba99275de`, including T00–T04,
the prior rejected checkpoints and D1–D6. The verdict for **that exact candidate** is
**changes required**. Rate-state and scheduling reviewers found no additional confirmed
defect in their assigned scopes. The transport reviewer found CR1–CR3; a separate
read-only patch check exposed CR4–CR5 before a replacement candidate was sealed.
No reviewer edited source or ran a compiler. The implementation coordinator owns
the regressions, repair, validation and request for fresh exact-revision review.

| ID | Severity | Trigger and consequence | Required disposition |
| --- | --- | --- | --- |
| CR1 | P1 | A built-in adapter rejects a 429 at its own response cap. REST retains the head but misses a body-only global delay, allowing another coordinator to admit. | Classify native receive caps and latch shared authority after a conservative global observation. Exercise both adapters and both head-time and body-read limits. |
| CR2 | P2 | A typed interaction send begins before token expiry, but the response arrives afterward. The token cutoff cancels the response context and reports an uncertain mutation. | Use the token horizon for admission and first write only; retain the caller's response deadline and the store's original observation lease. |
| CR3 | P2 | A custom adapter returns payload bytes on HEAD, 204 or 304. Framing accepts them and may pass bytes to a decoder or classify an unsafe success incorrectly. | Require zero delivered body bytes while preserving valid representation metadata. |
| CR4 | P1 | A returned 429 body stream exceeds its per-chunk receive bound. The unrecognized `chunkTooLarge` error leaves body-only global evidence unread and the shared authority available. | Apply the same bounded-429 fail-closed rule to this explicit stream limit. |
| CR5 | P2 | A custom adapter supplies bytes on HTTP 205, another bodyless success status. The generic framing check accepts them. | Include 205 in the bodyless check and retain a protocol-valid empty-body status fixture. |

The original fourth-correction logs use different aggregate SwiftPM summary counts for
default and native runners. Reconciliation of their saved logs found the same 2,899
named passing terminal test events and the same two MLS skips in both. This explains
the count difference without claiming hosted or consumer qualification. The repair
evidence and the next exact-SHA verdict belong in the
[run ledger](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md).

### Independent re-review of the sealed checkpoint

The fresh read-only review of `796ff83b325c704f1892c86b8088b69e1ec33ae5`
(tree `1ea39af9fa21363599ee87be6311aa3321e41fbb`) against approved
`ba8fbca7a5ce75215bca20a478b6f4aba99275de` returned **changes required**
for one additional P1 finding, **CR6**. The rate and T00/T04/documentation
reviewers found no additional defect in their scopes and independently checked
the candidate and local receipt digests. The transport reviewer found that
`RESTClient.sendObserved` treats an unreadable 429 body as head-only whenever
the failure is not an explicit size bound. A premature FIN, missing chunk
terminator, failed head transfer or pre-EOF cancellation can therefore conceal
body-only global fields. At two seconds an unrelated route can be granted by
another coordinator sharing the store, despite a 30-second global delay in
the unread body. Earlier incomplete-response fixtures supplied restrictive
headers, which masked this case. The reviewers made no source edits or hosted
calls. The corresponding correction and fresh exact-SHA verdict remain pending.

A read-only patch check then found the same missing-evidence interval **before**
the body fails: after a known 429 head, the store still publishes sibling grants
while the body read is suspended. Later fail-closed handling cannot retract
those grants. CR6 acceptance therefore also requires a synchronous shared
head-to-completion fence at built-in admission, grant publication and first
wire write. External stores have no pre-completion notification in the current
public protocol and remain unqualified for that race without their own shared
fence and a consuming-adapter test.

Further read-only patch checks exposed three edges of that fence. A pregranted
write could start after an unreadable 429 permanently closed the store, because
the temporary marker cleared. A completed restrictive 429 could also release
its marker while an overlapping pregranted write remained unspent. Finally,
the physical gate checked its deadline before entering the shared lock but
did not recheck at the eventual claim. Each edge received a deterministic
failing control before correction. A separate platform review established
that NIO can mark its decoder's final head on the event loop, while the
Foundation `bytes(for:delegate:)` adapter can only mark the first response
tuple it receives after its async call resumes. Exclusion before that
Foundation return is not claimed for this checkpoint.

### Accepted Phase 0–1 checkpoint receipt

The fresh independent source reviews **accepted** product
`9811f9b1836da0829b070c24fd23be41c01d3bc3` (tree
`a12b6aeae7d708ce02b96acc20ab6e5262ba3431`) against approved base
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The rate-store/coordinator
and REST/transport reviewers found no remaining source blocker in T00–T04,
D1–D6 or CR1–CR6. The independent records reviewer confirmed the saved local
qualification receipts and T00/T04 evidence. Its first inspection of record
tip `1e1b84d` required two current-entrypoint link fixes; it then **accepted**
clean `c4431ad8dd796711a3ee8e72ff92701ccda6e9af` (tree
`d454955cbc5e6998f8c3f356ad0895427b6252fe`) after checking the exact
two-line descendant. No source, test, manifest or tooling input changed
between the accepted product and that record tip.

The [run ledger](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#sixth-phase-1-review-repair)
records the failing controls and corrected behavior. Native and default local
Swift runners each passed 2,917 tests in 357 suites with the same two opt-in
MLS skips; Python CI helpers passed 749 tests with eight skips, Node passed 38,
source preflight and 32 DocC examples passed, and strict DocC merged 36
public modules. The checked Git-common receipt is
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-review-accepted.md` outside
the sealed candidate history. These results accept **local checkpoint 1 for
Phase 2 entry**. T05 has not started.

NIO's final-head fence begins at the event-loop parser. Foundation's begins
when `URLSession.bytes(for:delegate:)` returns its asynchronous response tuple;
the earlier native interval remains unqualified. External rate stores need
their own shared early-head fence and racing-sibling tests. Linux, hosted CI,
Apple devices, seven-day wall-clock soak, MiniCarson consumption, release and
production acceptance remain open. The final documentation-only descendant
has a separate exact-SHA read-only verdict in Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-final-doc-review.md`.

## Phase 4 checkpoint review · 15 December 2026

The user reported an independent read-only verdict of **changes required** for
sealed candidate `bcb8832c8f1af859422dcf01c2d34142275ee699` against approved
base `ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The findings concern
documentation accuracy and public symbol abstracts. They do not revoke the
earlier local product results at `60201b32ccc68bd355c9ae21328494d69aa7651f`;
retaining those results for a repaired candidate depends on checking its
complete intervening diff for behavior changes.

| Finding | Evidence in the rejected candidate | Required repair |
| --- | --- | --- |
| P4-D1 | [Verification](../Verification.md#local-200-work) attributes all T15–T17 selector passes to the final product, although T15 and T16 passed at their source commits. | State each selector's tested revision and distinguish the complete default/native suites and nine preservation selectors at `60201b3`. |
| P4-D2 | [Changelog draft](../Changelog-Draft.md#unreleased) says old work is joined before replacement. [ReadSafetyTests](../../Tests/DiscordHTTPTests/ReadSafetyTests.swift) starts a replacement while the old exchange remains held. | State that retiring work remains capacity charged and is joined before invalidation returns. |
| P4-D3 | Public `httpReadClosed` and `httpReadCapacityExceeded` cases in [BotFailureDiagnostic.swift](../../Sources/DiscordBotDSL/BotFailureDiagnostic.swift) have no descriptions. | Document each trigger and meaning, then inspect fresh rendered DocC pages for abstracts. |

The implementation coordinator owns the repair, documentation validation and
new exact-SHA handoff in the [run ledger](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md).
Only a fresh independent read-only review can accept the repaired candidate.
Phase 5 remains unopened.

## Phase 5 accepted independent review

On 15 December 2026, a delegated independent, read-only `discordkit-review`
**accepted** sealed Phase 5 candidate
`e55f09a53c41c54d6d1b7ba33c33a0c3fd01b49a` (tree
`74dc3d298c3b7a4ff61011d730b204703a2dd804`) against approved base
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. The review covered
T18–T22, AC-R15–R19 and AC-Q04, the manager-to-media failure/next-guild
control, preservation selectors, the changed guides and the final status
descendant. It found no confirmed blocker or approved-plan deviation.
This is a separate review attempt; the earlier rejected attempts and
[Phase 4 acceptance](../Tasks/LOCAL-2/20261214T004410Z/STATE.md#phase-5-t18-local-implementation)
retain their own exact-candidate dispositions.

The reviewer inspected the complete 34-path Phase 4-entry-to-candidate diff,
relevant Voice/DAVE ownership, authorization, control intake, media timing and
receive-history source and fixtures, and the exact five-file
`981e2abc690d6916e04eef76597b071a942abae6` to `e55f09a`
documentation/status diff. The reviewer rehashed all 775 private archive
artifacts, verified the native/default 45-partition aggregate and 16 selector
mappings, checked the full-SHA offline Knowledge Base read-back and ran
`git diff --check`. Native and default local receipts each reconcile 3,090
discovered leaves to 3,088 passed leaves, 10,318 cases and two declared opt-in
oracle exclusions. The [Phase 5 gate](../Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-5-exit-gate--complete-local-qualification)
retains the exact test commands and outcomes.

The reviewer did not rerun compilation or tests. The tested source/test revision
is `981e2abc690d6916e04eef76597b071a942abae6` (tree
`60286e6ee2edfacc9c8d27f3c72d8bca6262c60d`); its five-file sealed
descendant changes no product, test, manifest, pin or DocC input. Device,
real audio, independent interoperability, hosted, live-provider, sustained,
consumer and release qualification remain open.

The post-commit independent acceptance receipt is in Git-common storage at
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase5-review-accepted.md`
(SHA-256 `516f8712ecd494883cfee3420f61a9ccd473ec370af65a08462f42febd156827`).
The private archive SHA-256 is
`5d536d6f329821f2ad1a740e928d3718dfce55cbf69b631c8cd81ba0d7b7f80d`;
the full-SHA Knowledge Base log SHA-256 is
`08a2c62c5bbdbe6e089640080bc085c0d927a416ad747d1365933c5cf9b900d8`.
This versioned review-record commit requires a separate independent exact-SHA
documentation follow-up before the Phase 6 entry gate can be treated as ready.

## Phase 8 independent review attempt 1 · 17 December 2026

The first independent review returned **changes required** for sealed candidate
`ec89f61ac822eab337ef97a9fb1fc8f68d205caa` (tree
`c92e4f901489055f927f2e34f012b53098294f08`) against approved base
`ba8fbca7a5ce75215bca20a478b6f4aba99275de`. Its tested product was
`71d7ec20b6edc1a5a9d3a10866f996feafcb7de2`. The exact user-supplied
review text is preserved separately in Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase8-independent-review-attempt1/review.md`
at SHA-256 `aca311063b567198e833e256449c0e5e7592bbe7319083ceac887b77716a07eb`.
A more detailed review is in progress; this is the first verdict only.

| Finding | Independent observation | Disposition required |
| --- | --- | --- |
| P1 stale route with deadline policy | A stale command terminates `run()` under `.continueInvocations` when the deadline policy is enabled; the control without that policy continues. The reviewer identified the same path for unregistered components. | Make the recoverable route diagnostic and continue under `.continueInvocations`, retain `.failFast`, and prove a following command is served for both route kinds and policies. |
| P1 refused WebSocket dial | A refused real dial crashes a debug build with a leaked SwiftNIO upgrade promise; a refused first address can do so even when the IPv4 server accepts a later dial. | Settle every candidate promise on pre-activation close, loss and setup failure; prove both real transport cases. |
| P2 evidence label | The 77-row aggregate negative matrix withholds each row's receipt list; it does not mutate product code. | Describe these as ledger rejection controls and identify separate failing-before-repair product evidence. |
| P2 Foundation response and 429 recovery | Unknown-length response bodies are conservatively rejected. An unreadable 429 closes shared admission until authority is reconstructed. | Retain the documented limitation and make the operator alert and recovery procedure explicit; no transport behavior change is established by this observation. |
| P3 future release tag | A later release using `v2.0.0+<number>` as predecessor will fail the current plain-semver predecessor gate. | Record follow-up before the release after 2.0.0; this does not qualify or block the current candidate's predecessor decision. |

The reviewer ran focused probes on source exports on local macOS debug builds
and reconciled the existing 119-file seal, ledger and local receipts. The reviewer
did not rerun the complete suites, finite runner or DocC. The source fixes require
a new tested product revision, affected qualification, new seal and fresh
independent review. This receipt does not accept `AC-V04` or authorize a push,
integration, hosted certification, approval or release.

## Phase 8 independent review attempt 2, stopped early · 17 December 2026

The second independent pass stopped at the user's request before a full-diff
review and **gave no acceptance verdict**. It inspected the same rejected
`ec89f61ac822eab337ef97a9fb1fc8f68d205caa` candidate. The exact partial
report is retained separately in Git-common
`air-workflow/handoffs/LOCAL-2/20261214T004410Z-phase8-independent-review-attempt2-partial/review.md`
at SHA-256 `28b195b7da68efdbbe3efbc115e967b1976c25242fb6662a38a5959aece6bb93`.

Its reproduced AC-V03 defect is that coverage rows `P6-T23-LATE-READY`,
`P6-T24-RELEASE-JOIN` and `P6-T25-PEER-CONTROL` name
`readyFitsRetainedBudget` as their owning test. That test still passes when
each later fix is absent. The reviewer identified failing READY tests for T23
and a failing browser unsubscribe test for T24; the T25 row needs a fixture
test that actually observes its held-write ordering. The review also found
that `P4-D2` describes a documentation-only correction but points to a behavior
test that passes without the wording change. Rebind these rows to truthful
tests and receipts, or a non-test documentation receipt for `P4-D2`, before
resealing. Their product tests were present in the old inventory; the error
is the claimed finding-to-test relationship.

The review independently reran the old candidate's local inventory and seal
checks, but its own finite run stopped after eight of ten arms and does not
qualify anything. The remaining notes in its section 3 are unverified leads,
not confirmed defects. Its partial review cannot accept the repaired candidate;
the new candidate will require its own exact-SHA independent verdict.
