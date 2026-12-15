[//]: # "File: Sources/DiscordInteractions/DiscordInteractions.docc/Guides/RespondingToInteractions.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Replying, deferring and completing interactions

Reserve one initial response and preserve uncertainty after a possibly submitted callback.

## Overview

### One actor owns acknowledgement

``InteractionResponder`` binds the exact interaction ID, application ID, token, delivery mode, receipt time, clock, response sink and acknowledgement admission. ``InteractionContext`` validates that ownership when normalizing delivery. An unrelated token or another interaction's responder cannot be substituted accidentally.

The initial response deadline is strictly before receipt plus three seconds. A confirmed acknowledgement permits continuations strictly before receipt plus 900 seconds. Capture receipt before decoding or queueing. Future receipt offsets fail instead of extending token lifetime.

The actor reserves acknowledgement before its first suspension, preventing concurrent reply/defer calls from sending two callbacks. ``InteractionAcknowledgementAdmission`` bounds initial count and encoded JSON bytes independently of ordinary REST traffic.

### Choose the response that fits the trigger

`reply` is initial-only. `respond` supports implemented callback variants, including message, update/defer, autocomplete, modal and Activity results. An update needs an actual source-message snapshot. Unknown incoming kinds remain inspectable without inventing callback compatibility. Ephemeral visibility, quotas, permissions and application eligibility remain subject to Discord.

For work that needs longer than the initial window, defer first and complete the original response:

```swift
import DiscordInteractions
import DiscordModels

/// Completes an already normalized application interaction with explicit deferral.
/// - Parameter context: Authenticated context with a continuation-capable response sink.
/// - Throws: Admission, token expiry, response-sink or uncertain-mutation failures.
func completeDeferredExample(_ context: InteractionContext) async throws {
    try await context.responder.deferResponse(ephemeral: true)
    _ = try await context.responder.editOriginal(
        InteractionMessageEdit(content: .value("Work completed"),
            deferredResponse: true))
}
```

Ephemeral visibility is selected by the defer. A follow-up before completing that deferred original is rejected locally. Confirmed original deletion prevents another edit/delete through the owner. Only one continuation mutation can be active; overlapping callers fail promptly instead of accumulating a queue.

### Keep HTTP receipt separate from REST mechanics

HTTP and Gateway are alternative configured receipt modes. Gateway-delivered interactions still respond through HTTP. Use ``InteractionResponseSink`` with dedicated initial and continuation REST clients that retain the exact interaction token, shared token identity and applicable rate authority. Separate acknowledgement queues do not bypass learned route/resource limits.

Inline HTTP responses and external callback endpoints have different original-request acknowledgement mechanics. The supplied HTTP application uses inline JSON; a custom sink owns its matching response behavior.

The built-in REST sink reuses the responder's validated bytes and charges exactly
that serialization to acknowledgement admission. Each normal callback claim gets
new submission evidence. Trusted Gateway composition binds its callback and
continuation cutoffs to one socket receipt observation before queueing; the public
REST sink uses the responder's remaining duration as its local ceiling when socket
age is unavailable.

| Joined callback result | Responder state | Next action |
| --- | --- | --- |
| Proven local queue, ordering, metadata or pre-send refusal | Pending until the original three-second cutoff, then expired | A new explicit claim may run while pending. |
| Complete 429 | Pending while live | Normal REST can use its bounded completed-rejection retry; a busy refusal sends once. |
| Complete other 4xx | Pending while live, except 10062 expired and 40060 uncertain | Retry only a pending owner. |
| Confirmed 204 | Acknowledged | Use continuations within the original token lifetime. |
| Incomplete response, unsafe 5xx, or loss after handoff | Indeterminate | Reconcile; never replay the initial callback. |

A second normal attempt after a complete 429 begins with new possible-submission
evidence. Cancellation or connection loss after that handoff cannot reuse the
first attempt's rejection as proof that the callback was not delivered. Custom
sinks keep conservative state unless they supply positive no-send evidence.

### Handle auto-defer and uncertainty explicitly

``InteractionAutoDeferPolicy`` owns a bounded handler/timer pair through `runWithAutoDefer`. The timer reports its wake to the responder, which atomically claims a pending initial slot before starting delivery. Once claimed, delivery stays joined under the original three-second cutoff even if the handler returns first. Confirmed delivery returns the handler result or propagates its error. A callback failure wins over simultaneous handler failure; diagnostics retain a closed category for the secondary failure without exposing its text. True owner cancellation joins cleanup and propagates. A manual response reservation wins without a second callback. Message mode requires an explicit visibility choice; update mode requires a compatible message-associated trigger. PING, autocomplete and unknown kinds are not automatically deferred.

The inline HTTP application keeps its single response slot consumed once delivery starts. A claimed auto-defer failure after that point cannot send a fallback 500. A timer that wakes at or after the original cutoff fails without a callback, including when a concurrent state snapshot already marked the responder expired. `CommandApplication` still rejects a competing application-level auto-defer policy because its typed handlers own acknowledgement timing.

Unknown initial adapter failures leave an indeterminate owner and block another callback. Only positive not-submitted evidence or a complete rejection can reopen the slot. Continuation cancellation or transport loss after adapter entry can mean the write succeeded. Preserve acknowledged progress and reconcile before repeating a possibly applied operation.

Test concurrent initial calls, exact deadlines, fast/slow handlers, defer/manual races, unsupported triggers, original deletion, continuation overlap, explicit rejection, uncertain submission and cancellation joining children. Virtual clocks and barriers make those races deterministic.

## Observe confirmed response boundaries

An optional DiscordTransport `OperationTiming` observer records confirmed initial
sink completion, original-edit completion and acknowledgement-to-first-successful-
original-edit. Failed or uncertain delivery never emits a successful acknowledgement
or final-edit interval. These samples preserve the existing three-second initial
window, fifteen-minute continuation window, sole initial owner and joined cleanup.
Public `receivedAt` values retain deadline behavior but do not create trusted
Gateway receipt provenance; only the package-owned Gateway adapter installs that
observation. No timing sink is installed by default, and sinks retain no inputs.

The verifier, signed ingress and HTTP application independently accept an optional
`DiscordLogging.DiscordIntervalTiming`. Configure each cooperating owner to observe
body read/close, signature verification, replay admission, typed decoding, handler,
first inline response and complete joined workflow. The response clock is created
before observer callbacks so collection cannot extend the acknowledgement budget.
Workflow begin precedes the first-response begin callback; the first-response
interval excludes the earlier workflow begin callback. A confirmed first response
retains its success when a later handler or edit fails. Definite no-submission and
uncertain submission remain distinct, with no invented replacement response.
Application entry excludes earlier socket/listener time and grants no trusted
HTTP receipt provenance. Signed webhook durable-store work can be timed by an
explicit application wrapper around its existing transaction closure.
