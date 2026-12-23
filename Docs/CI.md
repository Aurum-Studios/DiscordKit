<!--
File: Docs/CI.md
Created by Carson Rau.
Copyright (c) 2026 Aurum Studios.
https://aurum-studios.com
-->

# DiscordKit continuous integration

DiscordKit’s TeamCity chain verifies the same candidate on Ubuntu 24.04 x64
and macOS 26 or 27 ARM64 with Swift 6.4.2. The [versioned settings](../.teamcity/settings.kts)
use Kotlin-defined Pipelines on TeamCity 2026.2 and the three-agent Aurum
Studios fleet. Actual concurrency depends on agent availability and
compatibility. The latest source layout and display names can be verified
locally by generating the DSL, then read back in TeamCity after import.
[TeamCity project setup](TeamCitySetup.md)

## Versioned settings layout

The [TeamCity settings directory](../.teamcity) contains these source files.

| File | Responsibility |
| --- | --- |
| [settings.kts](../.teamcity/settings.kts) and [pom.xml](../.teamcity/pom.xml) | Register the project settings, build chains and provider integrations and select the Kotlin DSL generation toolchain |
| `Execution.kt` | Share checkout, agent routing, toolchain checks, bounded execution and artifact naming between classic builds and pipeline jobs |
| [Builds.kt](../.teamcity/Builds.kt) | Define qualification, compilation, testing, verification, export and receipt reconciliation |
| `Maintenance.kt` | Define independent timing and upstream review jobs |
| [Delivery.kt](../.teamcity/Delivery.kt) | Define release preparation and approved GitHub publication |

Run the product checks through their repository-owned entry points in
`Tools/ci/`. Use the explicit Kotlin IDs in TeamCity links and automation.

The configured VCS root discovers phase branches under `refs/heads/*`. The
configured candidate filters and protected release gates determine whether a
discovered revision is eligible for validation or publication.
[TeamCity setup](TeamCitySetup.md#import-the-teamcity-project)

## Certification chain

| Phase | Work | Admission |
| --- | --- | --- |
| Qualify | **Qualification — Candidate Platforms** (`CandidatePlatforms`) qualifies the native compiler, linker, runtime, SDKs and reviewed SwiftPM inventory on both platforms | Exact VCS revision assigned |
| Build | Classic core, package and benchmark builds, the independent macOS **Shipped Source API Build**, plus **Subtask — Release Compilation** (`ReleaseCompilation`), which checks release-mode builds on both platforms and the Apple SDKs on macOS | Both qualifications pass |
| Test | Classic core and package suites on each platform, including compiler fixtures and macOS public API and strict DocC conversions | All classic build jobs and both release compilations pass |
| Repository checks | **Subtask — Repository Verification** (`RepositoryVerification`) runs source, Python, browser and maintenance checks alongside **Subtask — YouTrack Documentation** | All classic build jobs and both release compilations pass. Runs alongside native tests. |
| Export | **Subtask — Candidate Exports** (`CandidateExports`) packages a SwiftPM source archive on each platform and assembles the macOS DocC archive | All native tests and repository checks pass |
| Certify | Classic **Offline certification** checks required job receipts, the DocC archive and the macOS TestCore source API decision with its previous-release producer bundle | All prerequisites and artifacts come from the same candidate chain |

These four pipelines use four pipeline slots. The benchmark pilot defines 16
classic configurations by default, or 18 with release publishing enabled.
That count includes seven native build configurations, four native test
configurations, the certification gate, upstream review, both benchmark jobs
and the retained macOS controlled comparison. After the comparison is retired,
the expected configuration counts are 15 and 17 respectively. Verify licensing
and the active configuration counts separately after import.
[TeamCity licensing](https://www.jetbrains.com/help/teamcity/licensing-policy.html) · [Benchmark rollout](TeamCitySetup.md#roll-out-the-benchmark-jobs)

The native configurations use the existing SwiftPM graphs for the root package,
macros, extensions, tooling, load tests, benchmarks, timing support and timing
products, examples and release-mode builds. The four root groups retain the
reviewed suite allocation. The other checks consume the graphs they need.
Runtime checks use the signed-off test inventories and SwiftPM `--skip-build`.
Compiler fixtures intentionally compile their fixtures during the test phase.
Apple device and simulator SDK compilation establishes build coverage for the
configured SDKs. The [native driver](../Tools/ci/teamcity_native.py) retains the
execution commands and results for each platform.

Snapshot dependencies synchronize revisions and enforce the phase barriers.
Artifact dependencies select **Build from the same chain**. Every SwiftPM
consumer verifies archive contents, revision, toolchain, host compatibility
and qualification identity before restoring. The native build and test
configurations that exchange SwiftPM products use a fixed checkout path.
Classic same-agent dependencies keep Linux producers and their consumers on
the same native Linux or Windows WSL agent. Independent bundles can use
separate compatible agents. [TeamCity dependencies](https://www.jetbrains.com/help/teamcity/configuring-dependencies.html)

The shipped source API producer exports the reviewed previous tag into an
isolated `DiscordKit` directory, builds its test modules and emits normalized
graphs under the same macOS compiler, SDK and target as the candidate. It
publishes the graph archive, snapshot, external consumer receipt and producer
identity. All test lanes wait for that build; macOS TestCore verifies its
selected build ID and complete same-chain bundle before publishing the
seven-file `api-compatibility/` decision. Certification verifies and republishes
both bundles, requires schema-2 `apiCompatibility` evidence, and withholds a
receipt for missing, stale, foreign, cancelled or corrupt inputs. Earlier
schema-1 certification receipts remain historical and cannot promote.
When certification runs on WSL, the [bridge](../Tools/ci/teamcity_wsl.sh)
stages `api-compatibility/` and `previous-release/` before `certification.json`
for return to Windows. Check for all three on the selected build. Both
[release jobs](ReleaseTooling.md#manual-github-releases) need the bundles;
the JSON receipt alone cannot be promoted. If an older build lacks a
bundle, select a new successful certification from a corrected checkout.
Changing the release job cannot restore an earlier build's missing files.

Transported archives omit object files, except that the macOS root archive keeps
the `DiscordBits`, `DiscordCore` and `DiscordModels` debug objects. TestCore
links the candidate's migrated external client against those frozen objects.
The release line is pinned to the swift.org Swift 6.4.2 toolchain that TeamCity
provisions. Xcode's Swift 6.4.2 reports a different compiler identity and
cannot satisfy this gate.

**Repository Checks** (`CheckSource`) prepares the Kotlin DSL dependencies
on the agent running the checks. After verifying the checkout, the
[pipeline driver](../Tools/ci/teamcity_pipeline.py) runs the `workflow`
preflight before the repository script. Maven may fetch missing dependencies
from the [configured repositories](../.teamcity/pom.xml). This setup has its
own 300-second preflight budget inside the existing job timeout. It does not
import settings into TeamCity. The separate [release-wiring fixture](../Tools/ci/test_teamcity_release_wiring.py)
still runs offline, with synthetic release parameters, on every CI Python run.

If setup fails, inspect `CheckSource/workflow/commands.json` and its command
log under the job's published files. Setup diagnostics cannot satisfy the
required `preflight/` output from the checks. A failure withholds the job
receipt. Check Java, Maven and repository availability on the selected
[Linux or WSL agent](TeamCitySetup.md#qualify-the-three-build-agents) before
retrying. A warm cache on another agent is not sufficient.

**Package Tests** runs the restored `DiscordKitTools` audits with
`--skip-build`. Documentation, inventory, generation, parity and the
Python checks use the [helper limit](../Tools/ci/scheduling-policy.v1.json)
of 300 seconds per command. One 600-second deadline covers the full
source scan, remaining audit commands and final identity checks. The
[native driver](../Tools/ci/native_jobs.py) reserves setup, transfer,
diagnostics and cleanup time separately. Actual timing smokes still have
120 seconds. On a timeout, check `deadlineSource` and `timeoutCategory`
in the command receipt under `evidence/check/audit/tooling/` to distinguish
the command limit from the shared deadline.

Between test groups, the native driver clears the selected SwiftPM output
before restoring its verified archive. Each phase keeps separate diagnostics.
On macOS, a denied signal during an optional diagnostic probe is recorded in
the diagnostic output. After a denied command-group signal, the supervisor
requires a reaped parent and verifies that the group has no live processes.
The default SwiftPM worker budget is two per job. The native helper also checks
observed host resources before starting bounded commands. Linux root, release,
and load-test compile commands have a 40-minute timeout. The load-test package
has an 81-minute compile budget for its debug and optimized builds plus setup.
The hosted macOS core build also allows 40 minutes for its cold SwiftPM command,
with a 60-minute compilation budget including public symbol graph emission.
This accommodates one-worker agents without changing compiler admission, test
deadlines, test selection, or artifact verification.

TeamCity uploads each archive part as a separate file. Use artifact directory
names such as `root-tar-gz-parts` so TeamCity treats the destination as a
directory and keeps each file separate. The consumer verifies the manifest
and reconstructs `root.tar.gz` before restoring the native build.

When R2 storage is enabled for DiscordKit, TeamCity agents can upload published
artifacts directly to `discordkit-builds`. This can reduce time spent on artifact
transfer and ease load on the TeamCity server. Swift compilation still follows the
same build chain, and the time savings depend on upload and download throughput
and agent cache hits. [R2 artifact storage setup and verification](TeamCitySetup.md#configure-r2-artifact-storage)

Native jobs also bundle diagnostics into `evidence-tar-gz-parts`, including
evidence collected before a failed command. Download the directory and use
the same `join` command with `evidence.tar.gz` as the output, then extract it
to inspect the logs and reports.
If a compilation producer detects identity drift, its log and command report
list changed identity fields without printing their values. It still withholds
the compiled archive and certification evidence.

Start **Offline certification** (`DiscordKit_Certification`) to run the full
chain. It also owns VCS-triggered runs once the project is connected. The final
job reconciles each required classic configuration and each required pipeline
job against its own TeamCity build ID and the exact VCS hash. It publishes
`certification.json` only after all expected receipts and the sealed DocC
archive verify. Failed or cancelled prerequisites prevent certification.
Rerunning certification on the same commit with unchanged settings reuses each
successful prerequisite build and pipeline job, and runs only the failed,
cancelled or missing ones. A new commit or settings change runs the whole chain.
Certification still checks every receipt against its own build ID.
The certification keeps its existing display name while the GitHub status
context is unverified. When GitHub status publishing is configured, this
configuration reports the merge check. [Merge check setup](TeamCitySetup.md#switch-github-merge-checks)

The source export jobs retain a SwiftPM source bundle, a SHA-256 sidecar and
native provenance for each platform. From a successful **Offline certification**
build on `main`, choose **Actions → Promote → Release — GitHub** to package
the exact certified commit and append that build's number to the release version.
Publication requires approval. [Release procedure](ReleaseTooling.md#manual-github-releases)

The required chain covers offline Linux and macOS behavior and the declared
Apple SDK compile checks. Windows and Android remain outside the full
certification scope. Real Discord calls, Apple device runtime execution and
controlled performance claims have their own qualification evidence.

## Documentation

The macOS core test configuration emits and seals DocC conversions for the
root, macro and extension packages. **Subtask — DocC Export (macOS ARM64)** in
**Subtask — Candidate Exports** verifies the downloaded parts before replacing any archives
reconstructed by an earlier run in the same checkout. It then merges the fresh
archives. In the run's artifacts, download the entire
`DiscordKitLibrary-doccarchive-tar-gz-parts` directory from the documentation
job's artifact group, including `manifest.json`.

A fresh local archive uses
`python3 Tools/ci/build_documentation_site.py --archive-only --jobs 2` from a
cold checkout. The helper builds the root and both authoring packages' test
modules with pinned native flags before graph emission, then validates curation,
examples and strict DocC conversion. This local sequence is distinct from the
same-chain hosted artifact consumer. Running it with Xcode's compiler does not
qualify the CI-pinned swift.org Swift 6.4.2 toolchain.

From a checkout of the same revision, reconstruct and extract the archive.

```sh
python3 Tools/ci/teamcity_artifact_transport.py join \
  DiscordKitLibrary-doccarchive-tar-gz-parts DiscordKitLibrary.doccarchive.tar.gz
tar -xzf DiscordKitLibrary.doccarchive.tar.gz
```

Open `DiscordKitLibrary.doccarchive` in Xcode. Certification records the
reconstructed archive's SHA-256 digest. TeamCity transports native build bundles,
DocC inputs, and the final DocC bundle as files of up to 32 MiB. Consumers verify
each part and the full archive before using it.

## Maintenance and timing

**Qualification — Upstream Review Evidence** retains the weekly official-source collection and
can also run manually. A maintainer reviews the evidence and updates the committed
`Docs/Release/maintenance.json` when appropriate. The separate freshness gate
reports an expired review and keeps the candidate uncertified until the record
is current. [Upstream review procedure](ReleaseTooling.md#upstream-review-and-dated-transitions)

### Run benchmarks

After TeamCity imports the benchmark settings, open the configuration for your
platform. Select **Run** for the default profile. Use **Run Custom Build**
to choose a different value for `timing.profile`. The job builds its own
executables from the selected source revision and uses offline fixtures or
loopback. It needs no operator-supplied credentials, executable paths or
comparison files. Benchmark jobs run independently of Offline certification.

| Configuration | Execution contract |
| --- | --- |
| [Benchmarks — macOS ARM64](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_TimingStress?mode=builds) | Native macOS ARM64 with the qualified Apple SDK and pinned Swift toolchain |
| [Benchmarks — Linux x64](https://ci.aurum-studios.com/buildConfiguration/DiscordKit_LinuxTimingComparison?mode=builds) | Native Ubuntu 24.04 x64 on the pinned Swift agent image |

Both platforms offer the same four profiles. The default uses small workloads
across the timing suites. Each deeper profile selects its own workload.

| Profile | Workloads on both native hosts |
| --- | --- |
| `default` | Instrumentation, foundation JSON parsing, paired direct/DSL authoring, scripted REST and NIO loopback, scripted Gateway and synthetic commands, cache and client operations, in-memory OAuth, RTP and scripted voice lifecycle, and an eight-second recovery smoke |
| `stress` | Three instrumentation contention observations at different cohort sizes with up to 60 measured seconds each |
| `soak` | 600 measured seconds in the existing cache and broadcast continuity workload |
| `integration` | 1,800 measured seconds in the existing integrated recovery soak |

Measured durations constrain the workloads. Time from **Run** to available
artifacts includes queueing, agent setup, preflight, package builds, validation
and upload. The 215-minute runner budget starts on the agent before setup,
after queueing. TeamCity's 230-minute limit leaves time for publication. Each
job runs preflight, builds each required release product once, then measures
the selected workloads serially. Rows outside the selected profile
appear as skipped with their reason. Full platform-specific codec, physical
audio, browser embedding and live Discord workloads use separate qualification
procedures. [Workload inventory](../Tools/ci/timing_inventory.py) · [Timing workload guide](Tasks/latency-timing/INVENTORY.md)

The macOS weekly schedule is disabled by default. Setting the versioned settings
context parameter `ci.periodicTiming=true` runs `default` on the default branch
at 07:41 Sunday in TeamCity's schedule timezone. Scheduled runs formerly selected
`all`. Use the three individual profiles for manually requesting longer runs.

### Read benchmark results

Open the completed or failed build's **Artifacts** tab.

- `timing/summary.md` shows the overall outcome, each workload's status, timing
  populations, count and throughput units, and available percentile or rate estimates.
- `timing/manifest.json` records the exact source, observed platform and
  toolchain, planned rows and artifact links with byte counts and digests. It
  is the authoritative checkpoint if an interruption stops the summary update.
- `timing/suites/` retains original native and common reports, supervised
  process evidence and diagnostic logs. `timing/builds/` retains release build
  receipts. `platform/probe.json` records the native platform check. The
  macOS job also publishes `platform/swift-toolchain.json` when available.

A failed or cancelled run can publish bounded evidence from closed stages.
Start with the failed stage and reason in the summary or manifest. For a
preflight failure, check `platform/probe.json` and the retained
`timing/preflight/probe.log`. Each row requires terminal cleanup evidence
for its observations and nested validators. If the manifest includes
`withheldArtifacts`, its `stage` identifies the stage that needs attention.
Any withheld raw output stays in agent scratch, outside the artifact roots.

If the manifest is absent, open `timing/launch.txt` and **Build Log**. A launch
marker of `stage=agent-setup` locates the failure before the runner was invoked.
`stage=runner` means the shell reached the Python entry point. If the agent
could not start or publish artifacts, use TeamCity's status and build log.
Numerical measurements are informational. A failed workload, missing required
evidence, resource limit or incomplete cleanup fails the benchmark run.
[Local invocation and report fields](../Tools/DiscordBenchmarkSupport/README.md#informational-job-reports)

### Run a controlled comparison

On a controlled host, prepare the baseline and candidate release receipts, a
capture specification and an independent no-change series. Run capture from
the repository root. Review the captured series and its hashes, then evaluate
that same series with the reviewed policy. Use a new output directory for
each invocation. [Preparation, capture and policy review](../Tools/DiscordBenchmarkSupport/README.md#paired-capture-and-reviewed-regression-policies)

```sh
python3 Tools/ci/timing_jobs.py controlled --stage capture \
  --spec comparison-spec.json --noise-series no-change-series.json \
  --output .build/controlled-capture

python3 Tools/ci/timing_jobs.py controlled --stage evaluate \
  --series .build/controlled-capture/capture/series.json --policy reviewed-policy.json \
  --output .build/controlled-evaluation
```

## Local validation and historical evidence

Run the source and helper checks from the root without hosted credentials.
Use Java 21 and Maven 3.9. On a fresh machine, prepare the Kotlin DSL with
the first command before running the offline Python tests. Use a fresh
output directory for each preflight invocation.

```sh
python3 Tools/ci/preflight.py workflow --output .build/preflight/workflow
python3 Tools/ci/preflight.py source --output .build/preflight/source
python3 -m unittest discover -s Tools/ci
node --test Browser/DiscordActivityBridge/*.test.mjs
```

The workflow preflight generates classic configuration XML and pipeline
definitions against the server's TeamCity 2026.2 DSL. Its Maven command is:

```sh
mvn -B -ntp -nsu -f .teamcity/pom.xml teamcity-configs:generate
```

`-nsu` suppresses routine updates of cached snapshots. After a TeamCity
upgrade, explicitly refresh the DSL with
`mvn -U -f .teamcity/pom.xml teamcity-configs:generate` and recheck the
generated configuration before relying on the offline fixture.

Historical Actions fixtures live in [the legacy CI fixture directory](../Tools/ci/legacy-actions).
The [former CI guide](https://github.com/Aurum-Studios/DiscordKit/blob/8bfc38b5d6956340442cb7e92e66678f25176846/Docs/CI.md)
and [CI reliability records](Tasks/ci-reliability/PLAN.md) document the earlier
runs, platform evidence and recovery history.
