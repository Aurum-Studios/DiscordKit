<!-- copyright:begin
File: Docs/Cloudflare-Deployment.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Cloudflare Worker deployment

Use this guide when configuring or operating Cloudflare staging and production
Workers for a project that owns an application deployment. DiscordKit is a
library with package certification and GitHub releases. Its optional R2 build
storage follows the [TeamCity setup](TeamCitySetup.md#configure-r2-artifact-storage).
A consuming application owns its runtime deployment and acceptance.

For a project using this delivery model, complete the
[TeamCity repository setup](Continuous-Integration.md#connect-a-repository) and
verify the [service connections](Service-Connections.md) before hosted work.
Hosted setup, staging deployment and production promotion each need their
applicable authorization.

## Configure the Worker environments

Configure exactly two Cloudflare Workers for the project. The staging Worker
serves staging application traffic, and the production Worker serves production
application traffic. Route web and API traffic within each environment's Worker.
Record the approved account, Worker names, routes, target bindings and
configuration owners in the project plan. Verify both targets before wiring
deployment. Apply the [Cloudflare resource naming conventions](Resource-Naming.md#cloudflare)
when allocating Workers, storage, routes and Access applications.

When the project publishes a handbook or reference site, use the exact
`docs.<approved-product-domain>` host. Serve it through the production Worker
or an approved static host that requires no additional Worker. Keep the
documentation assets, routes and access configuration out of the staging
deployment. Follow the [documentation publication procedure](Publishing-Documentation.md#publish-the-handbook-and-generated-reference).

Give each environment its own settings, secrets and mutable resources. Point
staging at dedicated test data and fixtures. Apply environment-specific bindings
at deployment so the same Worker release artifact can run in both environments.
Use a durable staging route and inventory its expected bindings, access policy and
enabled features. Verify the effective routes, provider account, bindings and
access policy before releasing. Disable unused alternate ingress and check that
enabled features have all required secrets without reading or recording values.

Place staging credentials in the trusted default-branch release job. Grant the
minimum supported permissions for the actual commands, including asset uploads
when applicable. Verify which resources the provider lets the credential reach.
Enforce the exact allowed target in the job and restrict who can edit or
customize the job and use its credentials. When provider scope exceeds policy,
keep publication with an authorized operator and have CI verify that deployment.
Isolate production credentials in the protected promotion process. Keep
credentials in approved secret storage and out of artifacts and evidence.

Connect the staging Worker to the project's approved staging authentication
integration. Use the existing `staging-a`, `staging-b`, and `staging-operator`
accounts in [Aurum Studios Authentik](https://accounts.aurum-studios.com) for
staging acceptance. Verify each identity's configured project access and test
the applicable sign-in and permission boundaries. These are shared Aurum staging
accounts. Keep the account names product-neutral, grant staging access per project,
and use only approved test credentials and fixtures. Use the
[Authentik naming conventions](Resource-Naming.md#authentik) for project-owned
applications, providers, groups and policies.

Where a release serves several hosts or clients, record each host and path's
purpose, access audience and expected fallback. Dispatch by host and route
before browser fallback or static asset handling. Verify that private assets
and API responses stay behind their intended access checks across aliases,
fallbacks and both environments.

Pin the identity issuer, client, intended audience and exact callback for each
environment and client type. When a route or issuer changes, verify effective
provider policies, including inherited settings and login choices on neighboring
applications. Before retiring a registration, check its live consumers and any
shared flows or policies that other projects use. Check that existing identities
still link to their intended owners and that prior sessions are fenced or revoked
where required. Keep admission closed during an identity migration if the old and
new configurations cannot safely coexist. Exercise the current registered
callback using a fresh sign-in with the client built for that environment.

## Deploy and qualify staging

Set the regular TeamCity deployment configuration to deploy only to the staging
Worker. From the successful build-and-test qualification for the intended
revision, promote its release artifact to **Release — Cloudflare Staging**.
Validate the selected producer IDs, source revision, byte count and digest from
the same chain. Confirm the exact staging target and reviewed resource inventory
before publishing. Retain the immutable Worker artifact for later promotion.

For an authorized operator upload, publish the verified archive from that same
chain and use a read-only verifier such as **Qualification — Existing Cloudflare
Staging Deployment**. The verifier reconciles the selected producers and archive
with provider read-back and issues the same staging receipt for acceptance.

For products with schema migrations, derive migration evidence from the selected
source and authoritative staging history when the job has an approved read path.
Compare it with the candidate's reviewed migration inventory and baseline using
the migration tool's IDs, order and checksums as supported. For a Cloudflare D1
ledger that identifies migrations by filename, compare the full ordered list
from the staging primary. The sealed artifact establishes the migration bytes.
Recheck before activation and issuing the receipt. If CI cannot read the history,
document how an operator obtains and submits the same evidence bound to that
archive and database. Apply pending migrations under the separate authorized
migration procedure. Reconcile mismatches and any uncertain writes before
retrying the release.

1. Read back the active route, deployment and immutable Worker version. Confirm
   they match the staging release receipt and check signed-out access separately.
   For projects that publish a documentation site, verify that staging routes
   and bindings exclude the site. Request representative handbook and reference
   paths on staging and check for the expected application or missing-page response.
2. Exercise the required authenticated journeys with each designated account.
   Confirm each reader's own access and isolation from the other reader and the
   operator. Where applicable, exercise sign-in, session lifecycle and shared
   state across clients, protected dependency health and the agreed rollback
   procedure. Follow the [native client procedure](#qualify-native-clients-on-staging)
   for native journeys. A signed-out challenge or provider configuration
   read-back establishes only that behavior.
3. Record the results and times in [`Docs/Qualify/<KEY>.md`](Qualify/README.md)
   or its linked run evidence. Include the exact revision, producer/build
   and artifact IDs, byte count and digest, staging target, deployment and
   immutable version. Link the record from its index and current task run.
   Read back the deployment before and after the checks. A different serving
   deployment or version requires a fresh qualification for that release.
4. Promote the successful staging publication or verification build to
   **Qualification — Cloudflare Staging Acceptance**. Have the job derive its
   inputs and receipt from the selected chain and active deployment. Use an
   explicit, audited approval from a named approver for the separately recorded
   observations. Require that approval even
   for a manual run or promotion. Keep pending checks and missing evidence
   unapproved. The approval records the attestation and its approver. The linked
   run evidence records what actually ran. Keep both for the exact release and
   avoid requiring operators to paste duplicate JSON.

Write the operator runbook against the configured jobs. Give the exact starting
build, promotion menu or command, required approvals, remaining inputs, expected
receipt and steps for recovering from a failed check. Choose a new qualifying
build when a fix changes the pipeline scripts at the selected source revision.

### Qualify native clients on staging

Run the staging-configured candidate in a supported simulator or emulator
wherever feasible. Use the exact serving staging endpoints and exercise the
applicable sign-in callback, session and cross-client journeys. Record the app
build, simulated device and runtime, staging endpoints and observed results.

Plan hardware-only checks under authorized production verification using the
production app. Record simulator limitations and the corresponding production
checks in staging qualification. Use supported staging checks for behavior
that can be verified there. A required staging check without adequate evidence
stays pending. Reserve physical-device installs for production versions.

#### Use the shared iOS staging simulators

For local, interactive iOS staging on macOS, use the workstation's existing
`Aurum Staging iPhone` and `Aurum Staging iPad`. Qualify each device against
the product's supported type and iOS runtime. Use the project's selected
Xcode toolchain to look up the device names, UDIDs, types, and state.

```sh
xcrun simctl list devices available --json
xcrun simctl list devicetypes
xcrun simctl list runtimes
```

Match each exact name, verify its type and runtime, then reserve its UDID
with the other operators or agents on the host before using the device. Keep
that reservation through the interactive checks. Use the exact UDID in every
device-specific command.

For each reserved device, set `staging_simulator_udid` to its verified UDID,
`staging_app_path` to the simulator build's `.app` path, and
`staging_bundle_id` to this product's own staging bundle ID. If the device is
shut down, run `xcrun simctl boot "$staging_simulator_udid"` and wait until it
is ready. Verify that the bundle declares this ID and the intended staging
configuration, then install and launch it.

```sh
xcrun simctl install "$staging_simulator_udid" "$staging_app_path"
xcrun simctl launch "$staging_simulator_udid" "$staging_bundle_id"
```

Open the device in Device Hub or Simulator, as provided by the selected Xcode
installation, for interactive checks. Keep the shared devices, other apps,
and their data intact. Release the reservation at handoff. On a fresh
workstation, install compatible iOS runtimes with Xcode and set up this named
pair once for the host. If a device is missing, ambiguous, incompatible, or
reserved by someone else, record the gap and leave the affected check pending
until the shared device is available.

Managed CI uses the qualified devices and isolation in its platform lane.
Other platforms use their supported simulator or emulator procedure.

## Promote the qualified release

Configure a separate protected TeamCity production promotion. Require explicit
production approval for the exact artifact and successful staging evidence.
An ordinary push, successful build or staging deployment leaves production
promotion pending.

Promote the successful staging acceptance build to **Release — Cloudflare
Production** when authorized, retaining the same release artifact and producer
chain. Before contacting the production runner or attempting provider writes,
recheck the artifact digest and size, matching staging and acceptance receipts,
and intended production account, Worker and route. Promote those identical
application modules and assets with the approved production bindings, settings
and secrets. Verify any independently sealed documentation archive and its
production-only target when publishing it with the release. A missing or
mismatched required receipt blocks promotion.
Keep only one production promotion in progress per target and reconcile the
last known deployment before retrying an uncertain result.

## Verify delivery and recover

Before promotion, record the previous known-good production deployment and the
authorized rollback procedure. Account for any configuration or data migrations
that affect compatibility with the previous Worker. Specify the order of route
closure and session revocation when revocation depends on a serving route.
After promotion, read back the active production Worker deployment and route,
then perform the approved production smoke checks with the intended access.
When publishing the documentation site, read back its host, verify the serving
archive and exercise its audience and route boundaries under the
[publication procedure](Publishing-Documentation.md#publish-the-handbook-and-generated-reference).
When a production check needs a physical device, install the approved production
version with production endpoints. Record the app build identifier, device and
OS version, target and observed results in the production verification evidence.
Keep separate staging and production receipts that identify the candidate,
environment, provider version/deployment and observed checks. Record the
production approval and rollback reference with the promotion.

If production fails verification, reconcile the observed deployment with the
release record and follow the authorized recovery procedure. Verify the restored
deployment and its runtime checks, and capture the outcome before retrying
promotion. Record unavailable checks with their remaining acceptance scope.
