<!-- copyright:begin
File: Docs/Plans/DKIT-5.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# DKIT-5 · Support the documented Desktop RPC AUTHORIZE arguments

## Scope and starting point

[DKIT-5](https://issues.aurum-studios.com/issue/DKIT-5) is the Desktop RPC v1
request-argument follow-up from [DKIT-12](DKIT-12.md). Plan against
`main` at `9abd9d2ee0aba8458e93eba67465ac93e869c185`, verified against
the remote default branch on December 6, 2026. Run `20261206T142257Z` uses
workspace key `DKIT5`. [State](../Tasks/DKIT-5/20261206T142257Z/STATE.md) and
[evidence](../Tasks/DKIT-5/20261206T142257Z/EVIDENCE.md) carry the gate and receipts.

The written contract comes from the [pinned Desktop RPC specification][rpc-pin]
and the [nullable arguments clarification][rpc-change]. The [upstream review
ledger](../Release/sources/2026-12-06-upstream-review.json) records the file's
revision and digest. The [December source refresh](../Parity/changes/2026-12-06-reviewed-source-refresh.md)
records the pre-change capability. Discord's client still controls consent,
tester and application restrictions, and granted scopes. The caller starts
the flow and owns the PKCE verifier, code exchange, and credential lifetime.
This task covers offline Desktop RPC source and documentation. Activity iframe
RPC, browser OAuth redirects, native Social SDK integration, releases, and live
Discord acceptance each have their own contracts.

## Baseline and callers

- The [catalog](../../Sources/DiscordRPC/RPCCatalog.swift) exposes
  `RPCRequest.authorize(clientID:scopes:rpcToken:username:)` and the
  public `init(command:arguments:event:userApprovedForcedMove:limits:)`.
  The legacy factory emits a decimal string `client_id` and a plural
  `scopes` array, adding the token and guest name by request. The raw
  initializer first checks the entire JSON object, then the AUTHORIZE case
  requires a nonempty valid plural array. A canonical-only, string-only,
  omitted, or null scope selection currently fails. Additional OAuth keys can
  travel as unchecked future fields if the legacy array passes.
- The string application ID is already validated as a nonzero decimal
  `UInt64` through [RPCObject](../../Sources/DiscordRPC/RPCPayload.swift).
  Existing validation rejects empty or whitespace-bearing scope elements,
  `bot`, empty `rpc_token` or `username`, and RPC token use with
  `messages.read`. [Catalog tests](../../Tests/DiscordRPCTests/RPCCatalogTests.swift)
  exercise these checks, the maximum snowflake, authorization-code projection,
  and redaction. Those are the only checked-in Swift callers of the desktop
  factory. [RPCApp](../../Examples/RPCApp/README.md) describes the Desktop flow.
  [ActivityHost](../../Examples/ActivityHost/README.md) exercises its own
  `ActivityRequests.authorize` and browser bridge.
- [RPCClient](../../Sources/DiscordRPC/RPCClient.swift) puts the argument object
  under `args` and creates a separate UUID for the frame's `nonce`. It
  correlates by envelope nonce and command and emits category-only request
  diagnostics. The [response dispatcher](../../Sources/DiscordRPC/RPCDispatch.swift)
  already projects the code through `RPCAuthorization`. The
  [scripted peer](../../Tests/DiscordRPCTests/RPCClientTests.swift) can inspect
  outgoing frames and reply using the request's envelope nonce.
- The exact base has recorded macOS build and 2,740 passing Swift tests,
  including `RPCCatalogTests`, from the DKIT-3 integration. TeamCity
  [Offline certification 6906](https://ci.aurum-studios.com/build/6906) has a
  verified success receipt for that base. Those runs exercise the existing
  contract. The rejection of the newly documented forms was established by
  tracing the source. DKIT-5's new cases are pending implementation.

## Contract decisions

| Argument | Request and validation contract |
| --- | --- |
| `client_id` | Required nonzero decimal string within the existing `ApplicationID` bounds. Reject absent, null, numeric JSON, zero, and overflow. Preserve the exact typed factory encoding. |
| `scope` and `scopes` | Each accepts absence, null, a space-delimited string, or an array of strings. Validate every supplied nonnull form. Strings use single ASCII spaces between nonempty tokens. Keep the existing array token rules and reject explicit empty strings, empty arrays, and empty or whitespace-bearing tokens. Absence and null express no selection. A nonnull legacy value takes precedence, including for scope-dependent checks. A null legacy value falls back to a nonnull canonical value. Keep both keys, input shape, token order, case, and future scope spellings on the raw wire. |
| `rpc_token` and `username` | Preserve optional-by-omission nonempty strings and preserve their contents. Reject explicit null, wrong types, and empty strings as before. Enforce the existing `bot` prohibition on requested scopes and reject `rpc_token` when the effective scopes include `messages.read`. |
| `response_type` and `prompt` | Accept absence and explicit null. Preserve them on the wire and leave default code behavior to Discord. Accept explicit `code`, and prompt values `consent` and `none`. Reject other nonnull values. |
| `code_challenge` and `code_challenge_method` | Accept absent or null values for either field when neither has a value. For PKCE require both values, method `S256`, and a 43-character unpadded base64url challenge. Reject incomplete pairs, `plain`, other methods, and malformed challenges. The library sends the supplied proof challenge and the caller retains the verifier. [Discord authorization-server metadata][oauth-metadata] · [RFC 7636][pkce] |
| `state` and `nonce` | Accept absent, null, or caller-supplied opaque strings within the existing JSON limits. Preserve the strings verbatim. `args.nonce` belongs to the OAuth request. Frame correlation uses the independently generated top-level nonce. |

The Desktop specification leaves empty containers, null alias fallback, and
PKCE method validation implicit. The table makes the library's decisions
explicit. Empty explicit scopes remain invalid. The PKCE pair follows
Discord's advertised S256 policy and avoids an implicit method fallback.
Previously unchecked values for the newly recognized keys can now fail
validation through the raw initializer. Document those cases in the migration
note.

Keep the exact legacy overload, including its default parameters, accepted
calls and plural-array output. Add a canonical request factory with a
string-or-array scope value, using `DiscordCore.Field` for omission, null,
and presence, and a small options value for the optional OAuth fields.
Keep `rpc_token` and `username` available to callers of the canonical
factory. Redact the options value in ordinary, debug, and reflective output,
as the descriptor already does. The raw initializer remains the entry point
for explicit plural strings, dual-field combinations, and future keys.
Use the existing command validation and serialization path for both factories
and raw arguments. Preserve the descriptor defaults of 1 MiB, depth 64 and
100,000 nodes, caller-selected JSON limits, the runtime frame cap, and
sanitized errors. Use the current SwiftPM target graph without new
dependencies.

## Acceptance criteria

| ID | Observable result |
| --- | --- |
| AC-01 | Typed and raw creation preserve documented wire shapes and presence. Raw scope selection handles canonical and legacy string and array forms, omitted and null forms, and dual-field precedence. Invalid scopes and application IDs fail during construction. Existing overload references compile and valid legacy calls emit the same JSON. |
| AC-02 | The canonical factory represents each documented OAuth argument. Raw and typed paths preserve omission/null and validated values. The client rejects a non-code response type, unsupported prompt, orphan or malformed PKCE fields, and known type mismatches. The effective scope controls the existing token compatibility rule. |
| AC-03 | Default and explicit JSON limits remain enforced, future keys survive, and descriptions, reflection, errors, and captured transport diagnostics conceal synthetic token, guest name, challenge, state, OAuth nonce, and authorization-code sentinels. |
| AC-04 | A scripted Desktop RPC peer observes a legacy frame and a canonical frame, with exact `args` and independent top-level nonces. Two requests sharing an OAuth nonce complete with their own projected authorization codes when their envelope-correlated replies arrive out of order. Invalid descriptors fail before any request can be sent. |
| AC-05 | The Desktop guide and DocC reference show canonical usage, both aliases and forms, precedence, presence, options, token compatibility, exchange ownership and nonce separation. The parity record links verified source and offline tests. Swift API comparison reports no removed or changed legacy declaration. |

## Ordered implementation phases

### 1. Establish the shared argument contract

**Entry.** Obtain approval of the exact planning commit and open
`impl/DKIT5` at that commit. Recheck the target and the affected package,
catalog, guides and parity rows for drift. Keep the verified plan ancestry.

Implement the canonical factory, scope representation, redacted options, and
shared validation in `Sources/DiscordRPC`. Add table-driven cases in
`RPCCatalogTests` for all four nonnull alias/form combinations, omitted and
explicit-null combinations, precedence with conflicting effective scopes and
RPC tokens in both directions, invalid aliases including a malformed shadowed
one, scope tokens and invalid IDs, and unchanged legacy wire output and
function-reference compatibility. Exercise nullable and malformed OAuth
fields, code-only values, valid and malformed PKCE, both prompts, JSON bounds,
and redaction. Document every new or changed callable and type in its source.

**Validation and exit.** Build the real DiscordRPC target with
`swift build --target DiscordRPC --force-resolved-versions --jobs 4`.
Run `swift test --force-resolved-versions --jobs 4 --filter RPCCatalogTests`.
Run the whitespace check and record acceptance evidence for AC-01, AC-02 and
the descriptor portion of AC-03 before committing this phase.

### 2. Prove the public execution path and document adoption

**Entry.** Phase 1 passes and its argument contract is recorded.

Use the existing scripted peer and log recorder in `DiscordRPCTests` for
AC-03 and AC-04. Decode requests as JSON, compare fields and presence, reply
out of order, and verify response-code projection and diagnostic redaction
without a Discord session. Keep the existing client transport and response
path. Update the [RPC guide](../RPC.md),
[Desktop Sessions](../../Sources/DiscordRPC/DiscordRPC.docc/Guides/DesktopSessions.md),
[RPCRequest reference](../../Sources/DiscordRPC/DiscordRPC.docc/Reference/RPCRequest.md),
and any new symbol references. Type-check a canonical sample as a consumer of
the public product. Update the [changelog](../Changelog-Draft.md) and the
[reviewed parity data](../Parity/reviewed-v1.json)
`manual.10.LocalAuthorization` row with candidate test anchors and a
scoped, dated source note. Regenerate the affected parity views. Retain the
historical source-review record and the row's partial status for broader
authorization and unverified desktop-host behavior.

**Validation and exit.** Run the commands below on the candidate under the
[testing policy](../Testing.md). Record compiler and toolchain versions,
selection and exit codes. Use isolated mutable output, the compatible
SwiftPM cache, and one bounded compiler workload at a time. Reconcile
applicable native and hosted checks at their separately authorized gates.

```sh
swift build --force-resolved-versions --jobs 4
swift test --force-resolved-versions --jobs 4 --filter 'RPCCatalogTests|RPCClientTests'
swift test --force-resolved-versions --jobs 4
python3 Tools/ci/documentation_examples.py
python3 Tools/ci/build_documentation_site.py --archive-only
python3 Scripts/youtrack_knowledge_base.py verify --root .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools inventory validate --repository .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools generate --check --repository .
swift run --package-path Tools/DiscordKitTools --force-resolved-versions DiscordKitTools parity check --repository .
git diff --check
```

Use compiler-generated root symbol graphs and the checked-in
`api-baseline-0.19.0.json` with the configured `0.20.0` candidate version
from `Tools/ci/teamcity_native.py`. Compare the declared changes with the
exact base symbol graphs and check explicitly for zero removals or signature
changes to the existing factory. Preserve the sealed baseline. Follow the
[API comparison procedure](../ReleaseTooling.md#source-api-baselines).
Inspect rendered Desktop Sessions navigation, symbol links and example
output. Check the new Markdown links and fragments. Record AC-01 through AC-05 against the exact candidate and commit the phase
with its tests and documentation.
Hand the candidate and base to independent review, identifying any
unavailable qualification.

## Compatibility and downstream gates

Consumers of the legacy factory can keep their existing calls. New callers can
select canonical arguments, including no scope selection, without migrating
an existing session or data. Adoption requires no configuration or storage
migration. Any rollback after adoption must account for downstream source
using the new factory and raw calls relying on the expanded wire contract.

Offline validation verifies DiscordKit's serialization and response handling.
Host behavior at ambiguous protocol edges, consent prompts and application
eligibility remain unqualified until an authorized live Desktop session
establishes them. Release compatibility, platform qualification, integration
and publication follow their normal later gates.

[rpc-pin]: https://github.com/discord/discord-api-docs/blob/bb6484953b729f0ce67e80caa5509e9ec25796ae/developers/topics/rpc.mdx#authorize-authorize-argument-structure
[rpc-change]: https://github.com/discord/discord-api-docs/commit/a929d79cdfbaef7bf6fad7e396e638f60c2d2ac0
[oauth-metadata]: https://discord.com/.well-known/oauth-authorization-server
[pkce]: https://www.rfc-editor.org/rfc/rfc7636#section-4.2
