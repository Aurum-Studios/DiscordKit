<!--
File: Docs/Migration.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# Compatibility and migration

## 2.1.0 embedded applications

The [December 22 review](Parity/changes/2026-12-22-upstream-review.md)
adds typed `conjure_project_id` access to
application objects embedded in messages and guild integrations. No request
or endpoint changes. Keep using `message.application` if you only need its
existing partial view. Use `message.applicationDetails` for the Conjure ID;
`GatewayMessageUpdate` and `MessageAttachment` expose the same view. On a
guild integration, read `GuildIntegrationApplication.conjureProjectID`.

Discord removed `vibegrations_project_id` from the stable and preview schemas.
The shipped `Application.vibegrationsProjectID` remains available for older
payloads and returns `.absent` when omitted. On the partial views, use
`rawFields` if you need to inspect a historical value. No new accessor
or type check is applied to that retired key there.

An embedded application can have a null `type`. Its `.null` is distinct from
a partial response omitting `type` and from omitting the entire application.
The Conjure ID is optional. A present value must be a valid Discord
snowflake string; null, numeric JSON and overflowing values now fail the
known-field checks instead of passing through as unmodeled data. Exact raw
fields remain available on valid responses.

The original byte limit applies to the received JSON, not a re-escaped copy
of its text. This covers `MessageApplication.name` and the names and
descriptions on full applications, guild integration applications and
[REST and Gateway invite targets](Channels.md). Invite project keys remain
raw fields. See the [application guide](ApplicationsUsers.md#embedded-application-projects).

The public `RESTClient` initializer keeps its 2.0.0 `userAgent` default.
The release policy includes default arguments in the source signature.
Pass `userAgent` explicitly if you need a different version in that header.

## December 17 upstream follow-up

The [LOCAL-3 follow-up](Plans/LOCAL-3.md) adds typed access and authoring after
the [December 17 upstream review](Parity/changes/2026-12-17-upstream-review.md).
It keeps the original `ComponentType` and `ModalInput` cases and does not
require callers to migrate existing exhaustive switches or codecs. The new API
is additive, which requires at least a minor increment under the current
[release policy](Release/README.md#required-checks). The selected version is
2.1.0 against the shipped `v2.0.0+8` baseline.

### Upstream components

Discord documented Collapsible (24), Overflow Menu (25), Menu Action Item (26),
Color Picker (28) and Thumbnail sizes on 2026-12-17. Read the new kinds via
`MessageComponent.kind` or `InteractionComponentData.kind`:

- The original `type.knownValue` is still nil for these kinds. The new typed
  fields project recognized values and `rawFields` keeps the complete object,
  including malformed or unrecognized fields that are not projected.
- Use the [typed builders](MessageBuilders.md#preserve-component-grammar) or
  continue adopting exact JSON with `MessageComponent(jsonValue:)`. The same
  Models validator controls request placement, nullability and limits.
- Collapsibles and Overflow Menus require `IS_COMPONENTS_V2`. Automatic message
  mode recognizes an Action Row with an Overflow Menu; explicit legacy mode
  still rejects it.
- `thumbnailSize` names the documented sizes without changing the existing
  numeric `size`, which also carries a File's response-only byte count.
- Use [Menu Action Command and Modal Color Field](CommandFamilies.md#components-and-modal-submissions)
  to handle menu clicks and RGB submissions. Link items send no interaction.

### Thread membership and Activities guidance

Membership endpoints document that Discord's thread guide now allows joining,
leaving, adding and removing members on archived threads, while its endpoint
reference still asks for an unarchived thread. DiscordKit performs no archive
check either way. `requestProxyTicketRefresh` is now documented for every
Activity platform with no extra scopes; the call and its response are
unchanged.

## 2.0.0 work in progress

This section preserves the migration record and qualification status from
development. DiscordKit 2.0.0 subsequently [shipped as `v2.0.0+8`](Release/README.md).
The previous stable release for **2.1.0** is that tag, not `v1.1.69`.

The local source comparison uses the checked-out `v1.1.69` tag at
`8bfc38b5d6956340442cb7e92e66678f25176846` as the previous stable
consumer. The Aurum GitHub connection verified it as the latest published
stable release on 2026-12-16; recheck that status at promotion. At clean
product source `f00e67126fe79b3b2c5f63435ad5119b76e22777` (tree
`a06078c44869e0c0b0bdbc0913e456ced8f3be2e`), the shipped and candidate
graphs cover the same 33 runtime modules on Apple Swift 6.4.2, macOS arm64
targeting macOS 14. The local T26 comparison adds 357 public symbols and 423
relationships, changes five declaration fingerprints, and removes four
initializer symbols and their four member relationships. New enum cases,
required protocol members and declaration changes require a major source
version increment; the proposed base is 2.0.0. The local T26 manifest has
SHA-256 `57af5d805254722ff29e4d0ddfafceff134a26e66678366123f1cd2b5724332f`.
Its 37 candidate symbol graphs have a separate exact archive. The final
documentation descendant must reconcile this decision and its source identity.
The same comparison holds with the swift.org Swift 6.4.2 toolchain pinned by
TeamCity; the hosted decision remains unverified. The [release line](Release/release-line.json) and
[shipped graph](Release/api-baseline-1.1.69.json) preserve the local anchor.
This comparison is source-only and does not qualify another platform, binary
compatibility or publication.

When moving from `v1.1.69`, include `.audio` in exhaustive switches over `MessageEmbedType`.
The [migrated consumer](../Tests/Fixtures/ReleaseCompatibility/EmbedSwitchMigrated.swift) classifies
audio with other media. The previous serialized Gateway adapter initializer remains callable.
[Local comparison](Tasks/LOCAL-2/20261214T004410Z/EVIDENCE.md#phase-0--ac-r22-part-1) covers these two
source shapes. Release qualification remains pending.

Four removed graph symbols are the prior four-argument `BotServiceAdapter`
initializer, six-argument `BotRuntime` initializer, and both
`GatewayEventHandlerDispatcher` initializers. The replacement declarations add
defaulted observation parameters. The [external initializer fixture](../Tests/Fixtures/ReleaseCompatibility/GatewayInitializer.swift)
compiled those original source calls against both the shipped tag and the
current local candidate on the same compiler. It also compiled both original
`GatewayInteractionAdapter` forms, with and without `serializesPerShard`.
Four of the five changed fingerprints mark delegating convenience initializers
for `ActivityClient`, the explicit `GatewayInteractionAdapter` overload,
`InProcessRateLimitStore` and `RPCClient`; their original source call labels
remain. The fifth is the real `RESTClient` default `userAgent` change from
0.19.0 to 2.0.0. A caller-supplied `userAgent` still takes precedence. These
source-call results do not establish binary ABI compatibility.

The shipped bare `store.reserve` and `rates.acquire` method references no
longer typecheck without context because new overloads share their names.
Use the typed forms below when storing either callable. External store and
transport protocol witnesses still compile in the local consumer matrix. A
hosted previous-release producer and candidate TestCore lane must reproduce
the same-toolchain comparison before certification.

An exhaustive switch over `VoiceControlFailure` must handle the new
`controlQueueCapacityExceeded` case. It reports a local Voice control queue
limit before more frames are retained; obtain fresh voice credentials after
the closed attempt instead of replaying its controls.

Existing rate stores and HTTP transports retain their original call shapes. Qualify any injected store
against the new [completion and turnover requirements](HTTP.md#shared-authority-and-ordering).
The [legacy transport fallback](Transport.md#http-submission-and-completion) can tighten response deadlines.
Separate FIFO retention can increase the number of parked owners up to the configured queue bounds.
Account for held bytes and opt into protected initial capacity only with an explicit host budget.
Handle `NIOAdapterFailure.capacityExceeded` and `FoundationTransportFailure.admissionRejected`
when a built-in pool is full. Typed REST now returns those local errors before any submission.

Give each upload attempt its own fresh producer. Closing that producer or an active multipart
file early now ends the attempt with the built-in adapter's `invalidRequest`. Typed REST preserves
that preflight error. Return natural EOF for an intentional empty body. A submitted
unsafe request with a known 429 but incomplete body transfer remains uncertain and
cannot retry. Premature FIN, a missing chunk end, pre-EOF cancellation, response-head
handoff failure and receive bounds can hide body-only global fields. A body that reaches
trustworthy EOF but exceeds JSON parser limits proves the 429 and reports an API error;
it still cannot retry while shared admission is closed. Both paths retain trustworthy
head fields, add a conservative 30-day global hold and close built-in shared admission
before another grant. With NIO and one shared in-process store, the event-loop parser
marks a final 429 before delivering its head. Foundation marks only when
[`URLSession.bytes(for:delegate:)`](https://developer.apple.com/documentation/foundation/urlsession/bytes%28for%3Adelegate%3A%29)
returns its asynchronous response tuple; the API specifies no synchronous head
callback before that return. Strict pre-return native-head exclusion is unqualified
for Foundation. From its first observable tuple return through rate completion,
the shared fence excludes new reserve, publication and first-write claims until
a parseable body commits actual fields or unreadable evidence latches shared
authority unavailable. The NIO fence starts at the parser callback. A complete
restrictive 429 revokes only affected, pregranted reservation IDs with an unspent
first write before releasing its head hold. Unrelated
identity and major owners remain eligible when the restriction does not cover them.
A revoked owner reports a proven local `reservationExpired` unless caller cancellation
wins the race. Already in-flight writes cannot be recalled. An unreadable-body latch
remains unavailable even after the pending-head marker clears. Reconcile rate state
before replacing the coordinator and authority. The current injectable `RateLimitStore` protocol has no
pre-completion head hook; external stores need an explicit shared head fence or out-of-band
integration and racing-sibling qualification before claiming this protection.
Cancellation during cleanup after complete-body EOF commits the actual fields before returning.
An interaction token expiry prevents a new send; it does not shorten response
collection for a send that began in time. Keep the caller's response deadline
separate when passing the original token expiry.

Foundation HTTP requests `Accept-Encoding: identity` by default. Update outbound-header fixtures
and account for potentially larger transfers. An explicit preference is honored. A compressed
reply with a declared length requires comparable wire and decoded byte counts for typed REST
to accept it. When native evidence is unavailable, an unsafe write stays uncertain. Expect
a failed body read if Foundation cannot verify a declared length. Forward the original stream
when rebuilding response metadata. If you transform the body, validate its original framing,
propagate read failures and report the size of the delivered bytes. See [transport completion](Transport.md#http-submission-and-completion).
URLSession can hide the final boundary of a chunked response. Foundation treats a
bodyful reply with no verifiable declared length as incomplete, including one whose
decoded stream reached EOF; unsafe callers must reconcile its outcome. Explicit
zero-length and protocol-bodyless replies remain usable.

Keep rate metadata intact across adapter boundaries. Identical duplicates and comma-joined
rate fields are equivalent. Conflicting observations can delay admission until the latest
applicable reset. The [rate rules](HTTP.md#retry-safety) describe the exact scope and count
behavior. For fair serialization at one active slot, share one coordinator and align its local
limits with the shared store. A store alone cannot order separate queues.
When a sibling response resolves a provisional bucket association, a local parked
caller rechecks the shared store immediately. An actual zero or uncertain debit
continues to block it. External store implementations must preserve possible debits
through every applicable sibling window and retain the original association until
each outstanding response has settled.

**T26 compatibility inventory.** The new overloads make untyped references such as
`let reserve = store.reserve` and `let acquire = rates.acquire` ambiguous. Direct calls keep
their existing labels. When storing a method reference, give it the desired function type.
For a `ContinuousClock` store, the original reserve type is
`(RateLimitRequest, ContinuousClock.Instant) async throws -> RateLimitAdmission<ContinuousClock.Instant>`.
For its coordinator, use
`(RateLimitRequest, ContinuousClock.Instant?) async throws -> RateLimitReservation<ContinuousClock.Instant>`.
Carry both forms into the T26 consumer decision alongside the initializer and default-witness checks.

The historical runtime candidate below was **0.19.0**. Package versions are independent of
REST/Gateway **v10**, Voice **v8**, RPC **v1**, MLS **1.0** with ciphersuite **2**,
and DAVE **v1**. Candidate validation does not establish a published package or tag.

## 0.19.0 publication candidate

`RESTClient` now defaults to the library identification value
`DiscordBot (https://github.com/CarsonAurum/DiscordKit, 0.19.0)`. Applications that
set `userAgent` explicitly retain their chosen value. If outbound-header fixtures
assert the previous default, update them to the new repository and candidate version.
This default-argument change and the additive Gateway construction options require
a pre-1.0 minor increment under the source-API policy.

`GatewayEventHandlerDispatcher` preserves callback ordering within each complete
shard identity by default. Its explicit `serializesPerShard` initializer permits
independent same-shard callbacks to overlap when set to `false`; the configured
concurrency, retention and shared admission limits still apply. Keep the default
for callbacks whose completion order matters. `GatewayInteractionAdapter` also exposes
an explicit `serializesPerShard` initializer; use `false` only when independent
same-shard command execution may overlap. Existing interaction response ownership,
deadlines and bounded authorities still apply. Review the
[API comparison](Release/publication-api-comparison.json) and retain earlier
baselines when assessing upgrades. The candidate has no publication tag.

`GatewayInteractionDeadlinePolicy` is a separate opt-in constructor choice. It
selects split trusted intake, doubles the selected shard's raw event/byte
ceiling charge in `ClientResourceBudget` for ordered projection, and requires a
positive initial-handler cap no higher than local dispatcher concurrency.
Hosts adopting it should budget the additional queue, reserve an independent
callback lane in the shared REST rate authority and assign one stable opaque
rate identity per interaction token across initial and continuation clients.
The default queue and earlier busy initializer retain their behavior. The
closed deadline observer exposes the first blocking reason and joined refusal
result without token, route or submitted input. This is local source behavior;
release and consumer adoption still require their separate gates.

Exhaustive switches over the public `GatewayInteractionFailure` must also handle
`expiredBeforeExecution` and `invalidGeneration`. Under the deadline policy,
an expired receipt or invalid socket generation is left unserved without a
replacement callback; a handler's execution-admission check can report the
same errors before its next effect. Do not replay that callback; only a distinct
fresh interaction may enter a current run. See
[deadline-aware bot admission](BotApplications.md#admit-only-live-ordered-interactions).

Hosts using optional read reuse can pass bounded dependency tags to the new
`RequestCoalescer.run(key:tags:operation:)` and
`invalidate(identity:tags:)` overloads. The earlier unscoped calls remain
available. A successful local write or explicit invalidation supersedes
intersecting in-flight reads within one authorization identity; affected
callers receive `HTTPReadFailure.superseded`, while disjoint reads continue.
An empty dependency set is conservatively broad. Treat supersession as a
fresh-read decision, not as permission to replay a mutation. A closed
coalescer still reports `HTTPReadFailure.closed` and remains terminal to a
bot runtime. See [read reuse and invalidation](HTTP.md#coalescing-freshness-and-bounded-ownership).

Sparse `EntityCache` observations no longer renew the expiry of fields or
completeness inherited from an earlier snapshot. Request an explicit joined
refresh when those facts expire; a full replacement earns a new TTL. See
[optional entity projections](Client.md#optional-entity-projections). A
confirmed `GuildEndpoints.deleteIntegration` also invalidates webhook list
and individual-read entries in the same bot identity, and joins matching
in-flight reads before returning. A failed or uncertain deletion does not
claim that local state changed; reconcile its outcome without replaying the
unsafe DELETE. The local invalidation does not establish when Discord finishes
its provider-side cascade. See [guild request reduction](Guilds.md#request-reduction-and-explicit-bulk-work)
and [webhook ownership](WebhooksInteractionsVoice.md#webhook-ownership-and-execution).

The local continuity repair adds `ClientFailure.privateReceiverFailed`, fixed
`BotFailureStage` queue/input values and closed `BotFailureCategory` entries for
ordered transfer and projection. Source consumers with exhaustive switches on
these public enums must handle the new cases for 2.0.0. An external reducer
failure now reports the fixed projection category; a private subscription's
`resynchronizationRequired` remains its original public error. No release or
consumer migration is claimed by this source change.

## Semantic logging migration

Logging now uses dotted component labels, for example `discordkit.http.execution`
and `discordkit.gateway.session`. Update exact-label filters from the earlier flat
labels; `dk.module` groups logical modules and `dk.subsystem` identifies the full
component. Existing event identities remain where their meaning is unchanged.

Info and notice now record significant library lifecycle outcomes and milestones,
so default SwiftLog configuration exposes those events. Trace records fine execution
steps; debug records diagnostic summaries. Use `DiscordLogConfiguration` to select
thresholds by longest dotted-prefix match, and `DiscordLog.context` or correlated
operation scopes to follow work through child components.

Changing a native multiplex logger's threshold also changes child thresholds.
Wrap outputs with `DiscordLevelFilterLogHandler` to preserve a console's minimum
severity while enabling trace to a file. Bootstrap and output lifetime remain owned
by the executable. See [logging adoption](Logging.md) for setup and privacy details.

## Local Swift API changes

Compare the current emitted public symbol graphs with the committed API baseline
before publishing. The baseline records its compiler/platform scope; compare using
the same toolchain and host. Treat removed declarations, signature changes,
default-argument changes, enum evolution, concurrency/isolation changes, behavior
and error contracts as compatibility review inputs. Symbol graph comparison cannot
establish binary ABI, source compatibility on every platform or unchanged behavior.

Use semantic versioning: after 1.0, incompatible public changes require a major
version; backward-compatible additions require a minor version; compatible fixes
require a patch. During 0.x, use a minor increment for breaking API design changes
and document each affected symbol and migration. Do not silently reset a baseline
to make a check pass. Retain the previous baseline/report for release comparison,
review the difference, explain required edits, then adopt the new baseline as part
of the approved release change.

Independent adoption remains the preferred migration path: replace umbrella imports
with the products your consumer needs, inject the shared authorities it owns,
start work explicitly, and await closure. Values with `Field.absent`, `.null` and
`.value` retain different update meanings. Unknown enum values and raw fields do
not prove implemented support for the corresponding upstream feature.

## Adopt typed command authoring

Follow [the adoption guide](DSLAdoption.md) for a source-backed route from minimal
protocol/macro commands to actor dependencies, policies and HTTP/Gateway hosts.
The [design guide](DSLDesign.md) explains each layer's dependency and lifetime
ownership. Existing direct consumers can adopt one route or module at a time.

Existing `DiscordCommands` consumers require no migration. Select `DiscordDSL`
for structural modules and `DiscordCommandDSL` for typed argument decoding and
manual root slash handlers. A `SlashCommand` contribution captures one schema and
lowers it to existing `CommandDefinition`/`CommandRoute` values; inspect the
compiled definitions before explicit reconciliation or registration.

To adopt an existing root slash definition and exact matching route incrementally,
wrap them in `ExistingSlashCommand`. This adapter performs no typed decoding and
rejects unsupported families, nesting and autocomplete. Use `ExistingCommandFamily`
for complete low-level catalogs or the typed family adapters.
Use `ManualSlashCommandHandler` with the existing `InteractionContext.responder`
for explicit response ownership. Optional macros replace schema/metadata
boilerplate with the separate [macro package](MacroDSL.md), retaining the same
protocols and decoders. DiscordKit provides opt-in `SlashCommandHandler` and
`DeferredSlashCommandHandler` contracts; change `execute` to accept the restricted
typed context and return `MessageResponse` or `DeferredMessageResponse`. The adapter
owns acknowledgement and edit-original completion. Manual handlers need no changes.
Use `CommandApplication` for signed HTTP composition and call `synchronize` separately
when registration is intended. Do not configure application auto-defer alongside it.
Message builders optionally replace direct message construction with `Text`, `Embed` and
`Components` inside a response builder. `MessageContent` escapes ordinary strings
and admits mentions through typed interpolation; explicit raw segments retain
caller-owned formatting and never enable broad parsing by themselves. Existing raw
Models remain available. See [message builders](MessageBuilders.md) for field
presence, validation and intentional mention policies. DiscordKit provides optional
[command-family adapters](CommandFamilies.md) without changing existing handlers.
Use a command tree for nested slash paths and keep partial autocomplete distinct from
complete invocation arguments. Context menus use typed partial targets; component and
modal routes use separate exact-ID namespaces. Synchronization still manages only
compiled name/type pairs and never deletes unmanaged commands. DiscordKit provides optional [policies and middleware](CommandPolicies.md) with explicit authorization,
shared concurrency admission and rejection/error mapping. See
[response ownership](CommandResponses.md) and [the guide](CommandDSL.md)
for argument presence, limits, diagnostics and the custom-code contract.

## Adopt the supervised module host

Existing direct Gateway/client consumers require no migration.
[Event modules](GatewayEventModules.md) compile and run through explicit subscription
owners. `DiscordBotDSL` also includes Client and CommandDSL for
[supervised bot applications](BotApplications.md); the shared and command-only
graphs remain independent. A consumer that audits an
event-only product closure must accept these host dependencies or retain direct
Gateway dispatcher adoption. Selecting BotDSL starts no client or command work.

Supply the existing client, compiled event plan, handler configuration and optional
trusted interaction adapter to `BotRuntime`; place explicit dependency construction
in a `BotApplication.makeRuntime` factory when an application entry point is useful.
Use `requestStop` inside handlers and await `run` or external `shutdown` to join
cleanup. Keep authorities shared across modules and client replacements. The bridge
receives trusted input only from client ingestion, while responses remain HTTP
callbacks. Continue to synchronize commands explicitly. The [DSLBot example](../Examples/DSLBot/README.md)
exercises synthetic host composition without credentials or external sockets.

The DSL optionally installs reusable modules under `ModuleNamespace` and validates
explicit typed `ModuleDependencies` through `DependentModule` before creating its
body. Existing unnamespaced IDs retain their duplicate checks; namespaces preserve
raw IDs and never rewrite command routes or runtime handler IDs. Duplicate event
handler IDs now fail event compilation before a subscription is created. Select
external libraries explicitly and pass the same application-owned services to each
module. See [external modules and typed dependencies](ModuleExtensions.md) for bounds,
diagnostics and the independent HTTP/Gateway consumers.

## Upstream protocol changes

An upstream addition, deprecation, effective-date change or removal is separate
from a local Swift API break. Append parity history with previous/current wire
behavior, affected symbols/payloads, official sources, announcement/effective dates
or `unknown`, the verification day, local release/commit and migration advice.
Review affected inventory rows and regression fixtures together. Keep future
effective transitions distinct from the current contract; do not infer introduction
dates from local commits or automatically apply changed documentation to code.

In particular, the announced channel-obfuscation HTTP transition is effective
**2026-11-16**. The dated transition fixtures and release report identify the
pre-effective and future-effective expectations. A fixture is regression evidence,
not a live preproduction or post-effective Discord result. Reverify the official
[change log](https://docs.discord.com/developers/change-log) and applicable
[HTTP guidance](HTTP.md) at release time; policy or error handling changes must be
reviewed before that effective date.

## Evidence carried with releases

API baselines for root, macro and extension packages are checked separately.
Compare fresh compiler graphs against the applicable reviewed baseline when
assessing compatibility. Existing runtime consumers can continue to use direct
APIs without adopting DSL products or macros. See [release tooling](ReleaseTooling.md)
for the exact API comparisons.

Each release includes a machine-readable report and a readable companion identifying
toolchain, protocols, source verification day, platform matrix, public API baseline,
isolation/build/test/generation results, capacity evidence and excluded gates.
The current [release directory](Release/README.md) explains the initial records.
Run the report validator and current-source/maintenance checks before publishing.
Changing a date does not refresh upstream evidence.

Retain workload, hardware and revision alongside performance results. Investigate a
greater-than-10% baseline regression reproduced in three runs on matching hardware.
A local 30-minute fixed-working-set soak measures its named cohort and resources;
it does not count logical accounts as real sockets or qualify a live fleet.
Unverified infrastructure, hardware, live Discord and independent cryptographic
review remain excluded from the associated claims even when all local tests pass.
