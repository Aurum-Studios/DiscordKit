<!-- copyright:begin
File: Docs/TeamCitySetup.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
copyright:end -->

# Set up DiscordKit on TeamCity and YouTrack

DiscordKit adopts the portable Kotlin DSL and Air workflow from the private Aurum
Studios Blank template. TeamCity owns build, test, validation and release jobs.
YouTrack is the destination for issues and the project Knowledge Base. GitHub
continues to host the source and release assets. Follow the
[service connections guide](Service-Connections.md) for connector access and
provider read-back.

## GitHub Actions retirement

GitHub Actions was disabled at repository level on November 21, 2026. GitHub
read-back confirmed that setting and returned no active runs. Keep Actions
disabled while qualifying TeamCity. Existing required checks, if any, can
block merging until the verified TeamCity check replaces them.
[GitHub Actions settings](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository)

## Connect the YouTrack project

1. Use the existing **DiscordKit** project with key `DKIT`. Confirm its
   project identity, lead and team before configuring the connection.
   [DiscordKit project](https://issues.aurum-studios.com/projects/DKIT)
2. Compare the verified project key and State mapping against
   `.air/project.json`. For authorized REST administration, use an account
   with the permissions needed to manage the affected fields, bundles and board.
   Set `YOUTRACK_URL=https://issues.aurum-studios.com` and provide
   `YOUTRACK_TOKEN` through the trusted environment or secret manager. Use the
   schema read-back to record actual State field and value IDs. For an existing
   populated project, map its current State values through read-only discovery.
   [Adopted repository setup](YouTrack/Automatic-Setup.md#configure-an-adopted-repository)
3. Verify issue links and Air state transitions with the intended team. Confirm
   the article audience and source inventory before seeding the project
   library. [Knowledge Base setup](YouTrack/Knowledge-Base.md)

## Import the TeamCity project

For programmatic provisioning, set `TEAMCITY_URL=https://ci.aurum-studios.com`
and supply `TEAMCITY_TOKEN` through the trusted environment or secret manager.
Use an account with access to create the project, manage its VCS root and
versioned settings, and assign the intended agent pools. The pipeline topology
requires TeamCity 2026.2 or newer. Check the server version before importing.
[TeamCity authentication](https://www.jetbrains.com/help/teamcity/teamcity-cli-authentication.html)
[Kotlin DSL for pipelines](https://www.jetbrains.com/help/teamcity/pipelines-dsl.html)

1. Look up **DiscordKit** by external project ID `DiscordKit` and create it if
   absent. Add a Git VCS root for
   `https://github.com/Aurum-Studios/DiscordKit.git` with default
   branch `refs/heads/main` and branch specification `+:refs/heads/*` on
   `DiscordKit_DiscordKitGitHub`. This discovers authorized published phase
   branches such as `impl/DKIT3`. The candidate filters exclude the Pages
   publication branch. Use full agent-side checkout so the release job can
   resolve historical certified commits. [Aurum Studios TeamCity](https://ci.aurum-studios.com)
2. In **Project Settings → Versioned Settings → Configuration**, synchronize
   with that VCS root and load the portable Kotlin DSL from `.teamcity`.
   Leave **Allow editing project settings via UI** unchecked. Store secure
   values outside Git and use approved default-branch settings when running
   review revisions. Check the import status against the expected Git commit
   and compare the classic configuration, pipeline and job names under the
   existing IDs. [Versioned settings layout](CI.md#versioned-settings-layout)
   [Versioned settings](https://www.jetbrains.com/help/teamcity/storing-project-settings-in-version-control.html)
3. In the project, use **Actions → Generate token for a secure value** to store
   a YouTrack permanent token scoped to reading the DiscordKit project. Set
   `youtrack.tokenRef` in **Versioned Settings → Context Parameters** to the
   complete generated `credentialsJSON:` reference. The Kotlin DSL sets the
   issue prefix to `DKIT`. After import, verify the active connection prefix and
   confirm that a `DKIT-<number>` reference in a commit links to its YouTrack
   issue in the build's **Changes** tab. Remove the obsolete
   `youtrack.projectIds` context parameter after confirming the imported prefix.
   Air coordinators handle issue State transitions using the
   [tracker lifecycle](Air-Workflow/state-transitions.md).
   [TeamCity YouTrack integration](https://www.jetbrains.com/help/teamcity/youtrack.html)

## Configure R2 artifact storage

The DiscordKit project publishes new build artifacts to the private Standard R2
bucket `discordkit-builds` when the storage context is configured. Create an R2
S3 credential with **Object Read & Write** scoped to that bucket and keep public
access disabled. [Cloudflare R2 credentials](https://developers.cloudflare.com/r2/api/tokens/)

Set `artifactStorage.r2AccountId` in **Versioned Settings → Context Parameters** to
the 32-character Cloudflare account ID. When it is empty, the DSL leaves storage
selection to TeamCity's default or inherited settings.

The bucket-scoped access key ID and the `credentialsJSON:` reference to its secret
are set in [settings.kts](../.teamcity/settings.kts). To rotate the key, use
**Actions → Generate token for a secure value** in the DiscordKit project to store
the new secret access key, then commit the new key ID and reference together.
Keep the secret itself out of Git. Malformed identifiers fail settings generation.

With the account ID set, the DSL activates `DiscordKitPrivateArtifacts` with
presigned uploads, path-style addressing and post-upload integrity checks.
[TeamCity S3-compatible storage](https://www.jetbrains.com/help/teamcity/storing-build-artifacts-in-amazon-s3.html)

1. Verify the expected settings revision imported successfully and confirm in
   **Artifacts Storage** that `DiscordKitPrivateArtifacts` is active for DiscordKit.
2. Run **Offline certification** for the imported revision with fresh producer
   builds. Check that a native compile job publishes its archive parts and
   manifest to R2 and that a dependent native test restores them from the same
   producer. Verify the macOS shipped-source API build and TestCore decision
   use the same candidate chain, then inspect their four-file and seven-file
   artifacts. Verify the pipeline DocC export and open `certification.json` in
   the completed build's **Artifacts** tab. During release qualification,
   confirm that **Subtask — Prepare GitHub Release** downloads that receipt from the
   promoted build. To measure impact, compare upload and dependency download
   times for similar artifact sizes and agent placements. Account for any agent
   cache hits.
3. Keep prior storage available for older builds and use TeamCity cleanup rules
   for retention. If new uploads need to return to built-in storage, import a
   settings revision with `DiscordKitActiveArtifacts` selecting `DefaultStorage`.
   Keep the R2 registration and its working credentials so retained R2 artifacts
   remain readable. Verify new publication and representative older downloads.
   [TeamCity active storage](https://teamcity.jetbrains.com/app/dsl-documentation/projectFeatures/active-storage/index.html)

## Move an existing project to pipelines

1. Record the current settings revision, the project’s classic configuration
   IDs, and the GitHub check used by branch protection. Preserve any historical
   artifacts and job receipts needed from configurations that will be retired.
   Before import, check **Administration → Licenses** or read
   `GET /app/rest/server/licensingData` with an authorized account. Record
   `buildTypesLeft` and `pipelinesLeft` to compare before and after the change.
   [TeamCity licensing data](https://www.jetbrains.com/help/teamcity/rest/licensingdata.html)
2. Once the new revision is available, verify **Versioned Settings** reports a
   successful import of that revision. Check that DiscordKit has four
   pipelines and the expected configuration count for the imported topology.
   The benchmark pilot defines 16 classic configurations, or 18 with release
   publishing enabled. Check the retired classic IDs and server license counters.
   [Benchmark rollout and retirement](#roll-out-the-benchmark-jobs)
   Archived configurations continue to count toward the license limit. TeamCity
   can remove the history of deleted configurations after its cleanup grace
   period, so preserve needed evidence before removing a leftover configuration.
   [TeamCity licensing](https://www.jetbrains.com/help/teamcity/licensing-policy.html)
   [Deleted configuration cleanup](https://www.jetbrains.com/help/teamcity/copy-move-delete-build-configuration.html)
3. Run **Offline certification** for the imported commit on `main` and verify the
   phase and agent placement checks below. Inspect the pipeline job artifact
   groups, the same-chain artifact sources, and the final schema-2 `certification.json`.
   Confirm that every prerequisite points to its exact TeamCity build ID and
   that `apiCompatibility` binds the macOS TestCore and shipped-source
   producer IDs, compiler, tag revision, graph archive and decision bundle.
   that the GitHub status still appears on the same commit under the existing
   check context. Confirm that a failed or cancelled dependency withholds
   certification. [Certification chain](CI.md#certification-chain)
4. If the imported topology fails qualification, revert the settings change on
   the versioned settings branch. Check available classic configuration slots
   first because the older topology requires more of them. Verify the reverted
   settings import and run **Offline certification** on the rollback revision.
   Preserve the failed run and import diagnostics for comparison.

## Roll out the benchmark jobs

Treat the pilot and the retirement as separate settings changes. TeamCity
uses the currently imported versioned settings (`alwaysUseCurrent`). Selecting
a source branch changes the checkout. Import the approved settings revision
through the normal delivery route to change the job definitions, then record
the settings commit and the build source commit separately.

1. Inventory active configuration IDs, triggers, compatible agents, dependency
   links, artifact retention and license counters. Retain historical results
   that must survive retirement. The pilot reuses `DiscordKit_TimingStress`
   for macOS ARM64 and `DiscordKit_LinuxTimingComparison` for Linux x64.
   It retains `DiscordKit_MacTimingComparison` for the controlled comparison.
2. After importing the pilot, verify the two new labels and `timing.profile`
   defaults, native agent routing and failed-run artifact publication. Confirm
   that the scheduled macOS build remains off unless `ci.periodicTiming` is
   explicitly enabled. Check four certification pipelines and 16 classic
   configurations, or 18 with release publishing enabled. Verify the timing
   jobs are outside the certification dependency chain.
3. Manually run both benchmark jobs with defaults on the same exact source
   revision. Record the settings revision, source revision, IDs, agents and
   timelines. Open the summary, manifest and original artifacts on both runs.
   Exercise a deterministic failed or incomplete workload on an authorized
   disposable source revision using the same pilot settings. Check that
   TeamCity marks it failed and publishes the bounded evidence it can retain.
   Record the failed stage, affected rows and the artifact links with the
   build ID. If a manifest names `withheldArtifacts`, confirm that the
   affected scope is absent from the published artifacts.
   [Operator steps and artifact paths](CI.md#run-benchmarks)
4. After both defaults pass and required history is preserved, remove the
   `DiscordKit_MacTimingComparison` registration through a reviewed retirement
   change. The expected counts are four pipelines and 15 classic
   configurations, or 17 with release publishing enabled. Read back active
   configurations and license counters. Run both defaults against the same
   exact retirement source revision and verify the artifacts again.
   [Controlled CLI workflow](CI.md#run-a-controlled-comparison)
5. If either pilot fails, preserve the remaining controlled configuration and
   the failed receipts. If rollback is required, restore the settings revision
   that preceded the pilot through the approved settings route. A retirement
   rollback restores the previous verified pilot settings. Check license
   headroom first, then verify the imported revision, the intended entries and
   agent routing, and retained artifact readability. For a retirement rollback,
   repeat both default benchmarks against the same source revision.

## Qualify the three build agents

Assign the three agents to pools available to DiscordKit. Verify compatible
agents by OS and architecture for classic configurations and pipeline jobs.
Jobs check the installed tools at runtime and report their versions. Provide
Git and Python 3.12 or newer on each agent. The browser bridge and CI helper
checks also require Node.js 24 and npm on the Linux agent.

Provide Java 21 and Maven 3.9 for **Repository Checks** on both native Linux
and inside the Windows agent's WSL distribution. The job's account needs a
writable Maven repository and access to the repositories in
[pom.xml](../.teamcity/pom.xml) for missing artifacts. The [workflow
preflight](CI.md#local-validation-and-historical-evidence) resolves these
before the offline fixture. Check this under the actual build account:
do not assume another agent's Maven cache is available.

Qualify Ubuntu 24.04 x64 and macOS 26 or 27 ARM64 with Swift 6.4.2. Native Linux
steps run directly on the existing containerized TeamCity agent. Its image
contains the [official Swift toolchain](https://hub.docker.com/_/swift) pinned
by digest in the TeamCity settings and reports the matching
`DISCORDKIT_AGENT_SWIFT_IMAGE` environment value. The DiscordKit native steps
select `/opt/discordkit/swift/usr/bin` when that dedicated toolchain is present.
Qualification records the image, observed compiler, linker, runtime library
hashes and Ubuntu package versions. The macOS job verifies the Swift package's
digest and notarized vendor signature, then unpacks it with `pkgutil` into
`~/.cache/aurum/discordkit/toolchain`. It can use framework Python 3.14 and
Xcode-beta when the agent's defaults do not satisfy the runtime checks.

Give compatible agents the same absolute TeamCity checkout path within each platform so
transferred SwiftPM products can resolve paths. On a shared host or filesystem,
use distinct physical work directories for the agents and map them to the
common checkout path inside each agent's environment. Compare the actual SDK
and toolchain paths, OS and kernel, and Linux Swift runtime libraries before
admitting agents that exchange native artifacts. [CI lanes and evidence](CI.md),
[Agent pools](https://www.jetbrains.com/help/teamcity/configuring-agent-pools.html)

The Linux certification jobs can also use `windows.ci.aurum-studios.com`
through its `AurumCI` WSL2 distribution. The Windows service account must
be able to launch the distribution and use a full Git checkout. Inside WSL,
provide the verified Ubuntu 24.04 x64 toolchain, including Swift 6.4.2 at
`/opt/discordkit/swift/usr/bin` and Python 3.12 or newer. Repository checks use
Linux Node.js 24 and npm, with a checksum-verified download when needed.
The bridge stages the exact TeamCity revision and inputs in a clean,
locked checkout on the distribution's Linux filesystem. After execution it
transfers the selected artifacts back to the Windows checkout for upload.
TeamCity keeps each Linux compile-and-test group on one agent so SwiftPM
paths and the full host compatibility facts match. Independent groups can
run on different agents.

Confirm compatibility on both agents after importing the DSL. To use a
different installed distribution, set the versioned settings context parameter
`ci.windowsWslDistribution`. Set it to an empty value to disable WSL routing,
or set `ci.windowsWslNative=false` to keep the Swift jobs on native Linux while
the repository checks, guide validation and certification remain eligible for WSL.
[Microsoft WSL command reference](https://learn.microsoft.com/en-us/windows/wsl/basic-commands)

Run **Offline certification** on a known `main` revision after TeamCity imports
the settings for that commit. Verify that both platform qualifications finish
before native compilation starts. Verify that all classic builds and both
release compilations finish before native tests and repository verification
start. Check that native test bundles restore only their matching producers.
Both source exports and the DocC assembly wait for all native tests and
repository verification.
The aggregate result must cover every required check for the selected SHA.

## Enable GitHub release publishing

The release configuration appears after you set its connection and required
parameters. Use a TeamCity GitHub App connection with **Enable build-scoped
tokens** selected, following Foilward and Pagebright. Confirm that the App
installation includes `Aurum-Studios/DiscordKit` and grants the **Contents**
write permission used to create tags and releases. TeamCity issues a scoped
installation token for each release build.
[Build-scoped tokens](https://www.jetbrains.com/help/teamcity/build-scoped-token.html)

| Context parameter | Server value |
| --- | --- |
| `github.releaseConnectionId` | TeamCity GitHub App connection ID for DiscordKit |
| `github.releaseApprover` | TeamCity username authorized to approve publication |
| `github.releaseAgentName` | Exact TeamCity name of the trusted release agent |
| `github.readTokenRef` | Optional `credentialsJSON:` reference for an authenticated GitHub metadata read during release preparation |

TeamCity supplies the selected certification's schema-2 receipt, verified
API decision and previous-release bundle, and build metadata through its
same-chain artifact and snapshot dependencies. Preparation and publication
rederive the source decision from the promoted SHA, compare the current
release line and approved policy, read the latest published stable GitHub
release and peel its tag before archive or tag writes. Publication also
checks the selected Prepare build ID, manifest `ciRun`, checksums and
reconstructed Git archive tree. To configure
authenticated GitHub metadata reads, store the optional GitHub read token using
**Generate token for a secure value** and set `github.readTokenRef` to the
generated reference.

After TeamCity imports the current release settings, open a finished,
successful **Offline certification** build on `main` and confirm that
**Actions → Promote** lists **Release — GitHub**. Use the current server
settings if the promotion dialog offers a settings choice. When a release is
authorized, confirm that it waits for the named approver, reuses the selected
certification and appends its displayed build number to the entered version.
[Release procedure](ReleaseTooling.md#manual-github-releases)

## Switch GitHub merge checks

Store a GitHub token with commit-status write access in TeamCity and set
`github.statusTokenRef` to its `credentialsJSON:` reference. For trusted
GitHub pull-request builds, provide a token with pull-request read access and
set `github.pullRequests=true`. Verify that TeamCity publishes the aggregate
result for the expected SHA on GitHub and record the exact status context.
Keep the **Offline certification** display name until that context is verified
and the impact of renaming it on active merge rules is accounted for.
Replace any obsolete Actions check in
the repository's active rulesets or branch protection with the observed
TeamCity check. Verify that a failing or incomplete TeamCity run blocks
merging. [TeamCity Commit Status Publisher](https://www.jetbrains.com/help/teamcity/commit-status-publisher.html)

## Retain DocC artifacts

**Subtask — DocC Export (macOS ARM64)** in **Subtask — Candidate Exports**
retains the archive parts and a SHA-256 manifest. Follow the reconstruction steps to open
the bundle in Xcode. The chain certificate records the reconstructed archive
digest and source SHA. [Download the DocC archive](CI.md#documentation)
