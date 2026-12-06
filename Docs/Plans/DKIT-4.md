<!-- copyright:begin
File: Docs/Plans/DKIT-4.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-4 · Enforce Discord’s 4,000-character Text Display limit

## Identity and approval

| Field | Value |
| --- | --- |
| Issue | [DKIT-4](https://issues.aurum-studios.com/issue/DKIT-4), DiscordKit, observed in Backlog at YouTrack revision `2026-12-06 02:03:16` |
| Repository and base | [Aurum-Studios/DiscordKit](https://github.com/Aurum-Studios/DiscordKit), default `origin/main` at `9abd9d2ee0aba8458e93eba67465ac93e869c185` |
| Run and workspace key | `20261206T142235Z`, `DKIT4` |
| Planning ref and relative worktree | `plan/DKIT4` |
| Approval | Pending approval of the exact plan commit. See [run state](../Tasks/DKIT-4/20261206T142235Z/STATE.md) and [evidence](../Tasks/DKIT-4/20261206T142235Z/EVIDENCE.md). |

## Current behavior and callers

Discord specifies up to 4,000 characters in one Text Display and across all
Text Displays in a message or modal. The current reference and its original
change give no Unicode counting unit. The December review records the gap at
this base. [Discord Component Reference](https://docs.discord.com/developers/components/reference#text-display)
· [Upstream change](https://github.com/discord/discord-api-docs/commit/5a61ef8ebaf5e5702d3dc80e052d57001229ab1b)
· [December upstream review](../Parity/changes/2026-12-06-upstream-review.md#carried-forward-gaps)

| Path | Verified behavior at the base |
| --- | --- |
| V2 message component validation | `MessageComponent.validateMessage` already visits roots, container children and section children, including sections within containers. The type-10 case requires a present string, permits empty text and has no length check. [Component.swift](../../Sources/DiscordModels/Component.swift) |
| Typed message create and edit | `MessageCreate` and `MessageEdit` validate when constructed and when serialized. HTTP channel create/edit and the forum/media starter use these models. The edit path takes explicit prior flags where needed and preserves omitted and cleared fields. [MessageRequest.swift](../../Sources/DiscordModels/MessageRequest.swift) · [MessageEndpoints.swift](../../Sources/DiscordHTTP/Resources/MessageEndpoints.swift) · [ChannelRequest.swift](../../Sources/DiscordModels/ChannelRequest.swift) · [ChannelEndpoints.swift](../../Sources/DiscordHTTP/Resources/ChannelEndpoints.swift) |
| Webhooks and interaction messages | `WebhookExecute`, `WebhookMessageEdit` and `InteractionMessageCreate/Edit` wrap the same message models. Those models feed typed webhook execute/edit, interaction message/update callbacks (including the callback-result variant), edit-original and create/edit-follow-up. Callback responses also serialize through the typed interaction model. [WebhookRequest.swift](../../Sources/DiscordModels/WebhookRequest.swift) · [WebhookEndpoints.swift](../../Sources/DiscordHTTP/Resources/WebhookEndpoints.swift) · [InteractionRequest.swift](../../Sources/DiscordModels/InteractionRequest.swift) · [InteractionEndpoints.swift](../../Sources/DiscordHTTP/Resources/InteractionEndpoints.swift) |
| DSL message builders | `MessageBody.lower` validates the complete component array after rendering safe strings and combining all `Components` blocks, including typed and raw adoption. Immediate and deferred builders wrap the typed interaction models. Existing DSL tests exercise mention and JSON resource budgets without testing this character boundary. [ComponentBuilder.swift](../../Sources/DiscordCommandDSL/ComponentBuilder.swift) · [MessageBuilder.swift](../../Sources/DiscordCommandDSL/MessageBuilder.swift) · [BuilderTests.swift](../../Tests/DiscordCommandDSLTests/BuilderTests.swift) |
| Modal definition | `InteractionModal` accepts one to five roots. Text Displays are root-only and each requires 1…4,000 Unicode scalars. Sibling displays can currently exceed 4,000 in total. DSL `ModalResponse` takes an already validated modal. [InteractionRequest.swift](../../Sources/DiscordModels/InteractionRequest.swift) · [FamilyResponses.swift](../../Sources/DiscordCommandDSL/FamilyResponses.swift) |
| Adjacent contracts | Inbound component projections retain wire values and future fields within existing parser bounds. Website `ComponentEmbed` shares message component validation and adds its stricter 3,000-byte encoded limit. [Message.swift](../../Sources/DiscordModels/Message.swift) · [Interaction.swift](../../Sources/DiscordModels/Interaction.swift) · [ComponentEmbed.swift](../../Sources/DiscordModels/ComponentEmbed.swift) |

## Acceptance criteria

| ID | Observable result and proof |
| --- | --- |
| AC-01 | An outgoing V2 message accepts one or multiple displays totaling 4,000 ASCII characters and rejects 4,001 with `DiscordError.validation(.invalidValue)`. Test single-root, root siblings and a mixed tree spanning root, Section, direct Container child and Section inside Container. Accepted components serialize in the supplied order with exact text. |
| AC-02 | An outgoing modal accepts one display or sibling displays totaling 4,000 ASCII characters and rejects 4,001. Keep the existing root-only placement and nonempty requirement. A modal can include a 4,000-scalar Text Input preset and a full Text Display budget. Text Input min/max, preset and other field checks still apply independently. |
| AC-03 | Typed channel, webhook and interaction create/edit reject over-budget data before an HTTP request can be sent. Verify accepted and rejected payloads through typed constructors and representative endpoint/body paths, including callback message/update and modal, interaction follow-up/edit-original, and forum starter wiring. Exercise immediate and deferred DSL builds with a shared total across multiple blocks, typed and raw displays, and an escaping case that crosses the limit in rendered wire text. |
| AC-04 | DiscordKit counts Unicode scalars per supplied Text Display string. Cover both decomposed and supplementary characters so the tests distinguish scalars from graphemes, UTF-16 units and UTF-8 bytes. Preserve exact strings, inbound partial/unknown/over-budget projection, edit omission/null/clear behavior, message empty content behavior, unrelated component and parser bounds, and the website Component Embed byte cap. Repeated constructions each have their own budget. |
| AC-05 | Swift API documentation, request authoring guidance, the changelog and parity evidence state the new outgoing rule, its SDK counting convention and the scope of verified results. Check source links, rendered DocC symbol sections and maintained examples. Record the candidate, toolchain, checks, and any baseline or unavailable qualification. |

## Ordered phases

### 1. Add the shared Models validation

Start on the approved plan lineage after rechecking the base and reproducing the
documented gap with the new boundary assertions. Own
`Sources/DiscordModels/Component.swift`, `InteractionRequest.swift`, and the
relevant component, modal and inbound tests in `Tests/DiscordModelsTests`.

Use one internal budget shared by the existing outgoing message and modal
validators. Start with 4,000 available scalars for each validation call and
consume each valid type-10 content string once during the existing traversal.
Bound the count by the remaining allowance plus one. A nonnegative remaining
allowance gives both the individual and cumulative ceilings. Retain the present
content requirement for messages and the nonempty requirement for modals.
Return the existing redacted invalid-value error on overflow. Document the
budget and error in the affected public and internal Swift comments.

Verify AC-01, AC-02 and AC-04 offline with `ComponentTests`,
`InteractionRequestTests`, inbound message/modal projection tests and
`ComponentEmbedTests`. Include a repeated valid construction after a rejection
and an edit with already-V2 prior flags when testing edit behavior. Exit when
all boundary and compatibility assertions pass and the validated scope is
committed on the implementation ref.

### 2. Verify the public request and DSL paths

After the Models contract passes, own coverage in `Tests/DiscordModelsTests`,
`Tests/DiscordHTTPTests`, and `Tests/DiscordCommandDSLTests/BuilderTests.swift`.
Reuse typed create/edit, endpoint and scripted transport fixtures. Verify the
common constructors once per distinct create/edit path. Serialize the accepted
boundary through representative endpoints and callback variants, and assert
that each oversized typed request fails before a scripted transport is
invoked. Use existing webhook ownership/with-components settings and compatible
V2 edit flags so a different validation rule cannot satisfy the overflow test.
Cover the modal builder/type-9 wrapper with a boundary payload.

Exercise typed and raw DSL contributions over independently declared
`Components` blocks. For example, 1,999 dynamically escaped asterisks produce
3,998 wire scalars. A second display can give a 4,000- or 4,001-scalar total.
Ensure both the immediate response and deferred edit see the complete total,
and compare accepted fields with the typed wire payload. Keep the policy in
Models and use existing caller validation. If the fixtures reveal a bypass,
repair the delegation in the affected typed caller and document it beside
that entry point.

Update the DSL `Component.textDisplay` authoring comment,
[Message Builders](../MessageBuilders.md) and the
[DSL adoption guide](../../Sources/DiscordCommandDSL/DiscordCommandDSL.docc/AdoptingCommands.md)
with the shared, rendered-content rule. Exit when AC-03 passes across the
traced paths and the test and caller documentation changes are committed.

### 3. Update parity evidence and qualify the candidate

After caller coverage passes, update the
[Models payload guide](../../Sources/DiscordModels/DiscordModels.docc/Guides/ConstructingPayloads.md)
and the [changelog](../Changelog-Draft.md). Describe the validation contract in
the Swift declarations backing the generated
[MessageComponent](../../Sources/DiscordModels/DiscordModels.docc/Reference/MessageComponent.md)
and [InteractionModal](../../Sources/DiscordModels/DiscordModels.docc/Reference/InteractionModal.md)
reference pages. Add a follow-up to the review ledger under `Docs/Parity/changes/`
with the pinned upstream evidence, fixture coverage and local qualification.
Keep the reviewed December source snapshot as historical evidence. Refresh
affected examples and roadmapped status where they describe the old behavior.

From the isolated implementation checkout, run the affected suites with
`swift test --force-resolved-versions --filter '<suite-or-test-regex>' -j 2`,
then the configured root Swift build and full test suite with pinned dependencies.
Run the configured Python and browser checks, `python3 Tools/ci/documentation_examples.py`,
`python3 Tools/ci/build_documentation_site.py --archive-only`,
`python3 Scripts/youtrack_knowledge_base.py verify --root .`, and
`git diff --check`. Inspect both rendered API references and authoring guides
for navigation, broken links and diagnostics. Record check commands, exact
candidate, macOS toolchain and skipped or baseline failures in the run evidence.
Keep native hosted qualification and any later release acceptance tied to their
own candidate receipts under the [CI](../CI.md) and [release guides](../Release/README.md).

Exit when AC-05 is complete, the final implementation candidate covers all five
criteria, and the exact candidate and base are ready for independent review.
Any unresolved check has a recorded outcome and owner under the repository’s
review gate.

## Disk, compatibility and rollout

The planning baseline used a disposable offline package with the three actual
local modules and two Swift jobs. For implementation, the coordinator measures
aggregate usage before admission, applies the shared 20 GiB ceiling, 80%
review threshold and 10 GiB free reserve, and budgets for both root builds and
the DocC archive. Start with one heavy check at a time, use a compatible
checkout-local scratch path with two Swift jobs, and release owned temporary
outputs after recording evidence. [Cache policy](../Dependencies.md#cache-budgets-and-cleanup)

SwiftPM products, pinned dependencies and public signatures stay compatible.
Applications that exceed the budget receive a local validation error and must
shorten their rendered text or distribute it over separate payloads. Existing
payloads within the budget serialize as supplied. This change has no persisted
state or migration. An authorized source release carries the fix, and a source
revert can restore prior behavior if required. Raw HTTP bodies outside the typed
request builders follow their existing contracts. Live Discord Unicode counting
remains unverified. Preserve the repository’s scalar convention unless there is
separate evidence and approval for a compatibility change.

## Approval handoff

Approve the verified commit at `plan/DKIT4` and then invoke
`discordkit-implement` for DKIT-4. The implementing coordinator verifies the
approved SHA and the current target, records the approval, and starts
`impl/DKIT4` at that exact planning commit.
