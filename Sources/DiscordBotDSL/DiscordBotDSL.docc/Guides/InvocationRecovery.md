[//]: # "File: Sources/DiscordBotDSL/DiscordBotDSL.docc/Guides/InvocationRecovery.md | Created by Carson Rau. | Copyright (c) 2026 Aurum Studios. | https://aurum-studios.com"

# Recover invocation failures and observe diagnostics

Select `failurePolicy: .continueInvocations` when constructing
``GatewayInteractionAdapter`` to keep serving after an ordinary invocation fails.
The default ``GatewayInvocationFailurePolicy/failFast`` preserves supervised shutdown.
To opt into a busy reply at admission, configure
``GatewayInteractionOverloadPolicy`` separately. See <doc:HostingModules>.
The separate ``GatewayInteractionDeadlinePolicy`` selects trusted split intake
and reports the first admission reason with the joined refusal result. It does
not change the selected invocation failure policy.

## Preserve response and lifetime ownership

Recovery observes matched handler, acknowledgement, continuation and structurally
valid unmatched-command failures after router cleanup. Expired acknowledgement or
token windows end only that invocation. Recovery sends no response, retries no
operation, refreshes no token and never repeats a handler. An indeterminate callback
remains indeterminate; confirmed deferral retains the existing responder state.
Applications reconcile possible side effects explicitly.

An explicit `HTTPReadFailure.superseded` from a matched handler or response
operation is one invocation's failure under `.continueInvocations`. Its fixed
`http_read.superseded` diagnostic contains no read key, tags or credential.
The host can serve the next command on the same live owner. Real caller
cancellation, closed read ownership and other terminal owner failures still stop
the supervised runtime; `.failFast` also stops on supersession.

Deadline-aware admission counts an expired, stale or unsupported private input
without invoking a handler. Its one refusal slot still uses the original
callback deadline and cannot reply twice after an uncertain send. An initial
handler ticket is released on confirmed acknowledgement, while all normal
handler and policy permits remain owned through cleanup.
For a well-formed command or component whose route was removed, the adapter
records one safe unmatched-route diagnostic and leaves the interaction unserved
without a callback. `.continueInvocations` keeps the owner available for the
next interaction; `.failFast` still ends it.

Malformed input or routing shape, failed typed preparation, untrusted provenance,
wrong application, input overflow/continuity loss, cancellation and owner/setup
failures remain terminal. Closed safe owner evidence is captured before HTTP or
continuation error translation, preserving terminal authority failures even when
the public error correctly remains mutation uncertainty. The generic Gateway dispatcher and ``BotRuntime`` continue
to cancel and join siblings on terminal failure. Constructing these values starts
no tasks, registration or I/O; synchronization remains explicit.

## Consume finite safe metadata

Pass ``BotFailureObserver`` separately to the adapter for invocation failures and
the runtime for terminal operation failures. The synchronous nonthrowing callback
receives only ``BotFailureDiagnostic``: a fixed stage/category and optional numeric
HTTP status/API code/fatal close code. It must return promptly and support concurrent
calls. The library creates no observer tasks, queue or token-indexed retention.
Unknown injected errors map to `unclassified`. No arbitrary error formatting,
interaction options, credentials, bodies, headers, URLs or route paths are exposed.

``BotFailureDiagnostic/classify(_:stage:)`` classifies aggregate errors separately,
up to three entries; nested aggregates are unclassified. Runtime aggregates retain
bounded safe observations alongside explicit original error access.

Setup/client/event/router/lease-release stages are recorded at owned boundaries.
Known response failures record one closed safe fingerprint per invocation, without
changing errors visible to application catches; successful operations clear it.
The router correlates matching fingerprints with acknowledgement/continuation
observations. Unknown or differently mapped errors use the handler boundary.
Same-category application replacements cannot be distinguished causally; diagnostic
stages describe observations and do not establish mutation retry safety.

Local synthetic regression tests establish ownership/recovery behavior only.
Live Discord acceptance, platform/hardware qualification and production capacity
require separate evidence.
