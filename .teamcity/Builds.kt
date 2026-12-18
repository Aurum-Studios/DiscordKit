// copyright:begin
// File: .teamcity/Builds.kt
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import jetbrains.buildServer.configs.kotlin.*
import jetbrains.buildServer.configs.kotlin.buildFeatures.CommitStatusPublisher
import jetbrains.buildServer.configs.kotlin.buildFeatures.PullRequests
import jetbrains.buildServer.configs.kotlin.buildFeatures.commitStatusPublisher
import jetbrains.buildServer.configs.kotlin.buildFeatures.pullRequests
import jetbrains.buildServer.configs.kotlin.pipelines.Job
import jetbrains.buildServer.configs.kotlin.pipelines.Pipeline
import jetbrains.buildServer.configs.kotlin.triggers.vcs

private const val doccArtifact = "DiscordKitLibrary.doccarchive.tar.gz"

/**
 * Fail closed when any synchronized prerequisite is missing, cancelled or unsuccessful.
 * A rerun of the same revision and settings reuses each successful prerequisite, so
 * only failed, cancelled or changed work runs again.
 */
internal fun Dependencies.passed(
    upstream: Collection<IdOwner>,
    reuse: ReuseBuilds = ReuseBuilds.SUCCESSFUL,
    sameAgent: Boolean = false,
) {
    upstream.distinct().forEach { producer ->
        snapshot(requireNotNull(producer.id)) {
            synchronizeRevisions = true
            runOnSameAgent = sameAgent
            reuseBuilds = reuse
            onDependencyFailure = FailureAction.FAIL_TO_START
            onDependencyCancel = FailureAction.FAIL_TO_START
        }
    }
}

/** Resolve IDs and artifacts only from the prerequisite build in this chain. */
internal fun BuildType.chainBuildId() = "%dep.${id!!.value}.$receiptBuildId%"

/** Resolve one exact job ID from the selected pipeline instance. */
private fun Pipeline.chainBuildId(job: String) = "%dep.${id!!.value}.$receiptBuildId.$job%"

/** Match individual same-chain files and require them before starting the consumer. */
internal fun Dependencies.sameChainArtifact(producer: IdOwner, rules: String) {
    artifacts(requireNotNull(producer.id)) {
        buildRule = sameChain()
        artifactRules = rules
    }
}

private data class NativePlatform(val id: String, val value: String, val agent: Agent)

private val platforms = listOf(
    NativePlatform("Linux", "linux-x64", Agent.Linux),
    NativePlatform("Mac", "macos-arm64", Agent.Mac),
)

private val compileLanes = linkedMapOf(
    "BuildCore" to listOf("root", "macros", "extensions"),
    "BuildPackages" to listOf("tooling", "load", "consumers"),
    "BuildBenchmarks" to listOf("benchmarks", "timing-support", "timing", "foundation", "media"),
)

private val testLanes = linkedMapOf(
    "TestCore" to listOf("root-01", "root-02", "root-03", "root-04", "authoring", "fixtures"),
    "TestPackages" to listOf("load", "tooling", "audit", "consumers", "benchmarks"),
)
private val nativeLaneLabels = mapOf(
    "BuildCore" to "Core Build",
    "BuildPrevious" to "Shipped Source API Build",
    "BuildPackages" to "Package Build",
    "BuildBenchmarks" to "Benchmark Build",
    "TestCore" to "Core Tests",
    "TestPackages" to "Package Tests",
)
private val testInputs = mapOf(
    "TestCore" to compileLanes.getValue("BuildCore"),
    "TestPackages" to compileLanes.getValue("BuildPackages") + compileLanes.getValue("BuildBenchmarks"),
)
// Reuse the representative configuration ID for each bundle during the import.
private val retainedLaneIds = mapOf(
    "BuildCore" to "BuildRoot",
    "BuildPackages" to "BuildTooling",
    "TestCore" to "TestRoot01",
    "TestPackages" to "TestTooling",
)

private fun splitArchive(archive: String) = "$artifactTransport split $output/$archive $output/${archiveParts(archive)}"
/** Verify downloaded parts, replacing a previously joined copy only in incremental pipeline checkouts. */
private fun joinArchive(archive: String, replace: Boolean = false): String {
    val option = if (replace) " --replace" else ""
    return "$artifactTransport join $incoming/${archiveParts(archive)} $incoming/$archive$option"
}
private fun publishArchive(archive: String) = "+:$output/${archiveParts(archive)}/* => ${archiveParts(archive)}"
private fun downloadArchive(archive: String, prefix: String = "") =
    "+:$prefix${archiveParts(archive)}/* => $incoming/${archiveParts(archive)}"
private val documentationInputs = listOf("root", "macros", "extensions").map { "documentation-inputs/$it.tar.gz" }

/** Keep phase evidence separate and transport each archive as individually verified parts. */
private fun nativeCommands(
    commands: List<String>, uploads: List<String>, downloads: List<String>, replaceDownloads: Boolean = false,
): String =
    (downloads.map { joinArchive(it, replaceDownloads) } +
        commands.map { "python3 Tools/ci/teamcity_native.py $it --separate-evidence" } +
        uploads.map(::splitArchive)).joinToString("\n")

/** Define a pipeline over the same VCS root used by the classic certification chain. */
private fun candidatePipeline(pipelineId: String, title: String, configure: Pipeline.() -> Unit) = Pipeline {
    id(pipelineId)
    name = title
    repositories { repository(DslContext.settingsRoot) }
    configure()
}

/** Run native work and reconstruct fresh archives from the downloads in the incremental checkout. */
private fun Pipeline.nativeJob(
    platform: NativePlatform,
    lane: String,
    title: String,
    commands: List<String>,
    minutes: Int,
    qualification: Pipeline? = null,
    uploads: List<String> = emptyList(),
    downloads: List<String> = emptyList(),
    outputs: List<String> = emptyList(),
    configure: Job.() -> Unit = {},
) = agentJob(platform.id + lane, "Subtask — $title (${platform.agent.platformLabel})",
    // Pipeline cleanup preserves the incoming tree, including archives reconstructed by a previous job.
    nativeCommands(commands, uploads, downloads, replaceDownloads = true),
    minutes, platform.agent, native = true,
    outputs = outputs + uploads.map(::archiveParts)) {
    params {
        param("env.DISCORDKIT_CI_CHAIN_ID", qualification?.chainBuildId(platform.id + "Qualify") ?: currentBuildId)
        param("env.DISCORDKIT_CI_REPOSITORY", repositoryName)
    }
    configure()
}

private val qualifications = candidatePipeline("CandidatePlatforms", "Qualification — Candidate Platforms") {
    platforms.forEach { nativeJob(it, "Qualify", "Platform Qualification", listOf("qualify ${it.value}"), 30) }
}

private val releaseCompilation = candidatePipeline("ReleaseCompilation", "Subtask — Release Compilation") {
    dependencies { passed(listOf(qualifications)) }
    platforms.forEach { platform ->
        val components = if (platform.agent == Agent.Mac) listOf("release", "apple") else listOf("release")
        nativeJob(platform, "BuildRelease", "Release Compilation",
            components.map { "build ${platform.value} $it" }, 150 * components.size,
            qualifications, uploads = listOf("release.tar.gz"))
    }
}

/** Keep matching build and test jobs on compatible agents with a stable SwiftPM checkout path. */
private fun nativeBuild(
    platform: NativePlatform,
    lane: String,
    commands: List<String>,
    minutes: Int,
    uploads: List<String> = emptyList(),
    downloads: List<String> = emptyList(),
    configure: BuildType.() -> Unit = {},
) = agentBuild(platform.id + retainedLaneIds.getOrDefault(lane, lane),
    "Subtask — ${nativeLaneLabels.getValue(lane)} (${platform.agent.platformLabel})",
    nativeCommands(commands, uploads, downloads), minutes, platform.agent,
    native = true, receipt = true, bundleEvidence = true, wsl = true) {
    publishArtifacts = PublishMode.ALWAYS
    artifactRules += "\n${publishArchive(evidenceArchive)}"
    uploads.forEach { artifactRules += "\n${publishArchive(it)}" }
    params {
        param("env.DISCORDKIT_CI_CHAIN_ID", qualifications.chainBuildId(platform.id + "Qualify"))
        param("env.DISCORDKIT_CI_REPOSITORY", repositoryName)
    }
    configure()
}

private val builds = platforms.associateWith { platform ->
    compileLanes.mapValues { (lane, graphs) ->
        nativeBuild(platform, lane, graphs.map { "build ${platform.value} $it" }, 150 * graphs.size,
            uploads = graphs.map { "$it.tar.gz" }) {
            dependencies { passed(listOf(qualifications)) }
        }
    }
}

/** Compile the reviewed shipped tag once after platform qualification, before any test job. */
private val previousBuild = nativeBuild(
    platforms.first { it.agent == Agent.Mac }, "BuildPrevious",
    listOf("previous macos-arm64"), 150
) {
    artifactRules += "\n+:$output/previous-release/** => previous-release"
    dependencies { passed(listOf(qualifications)) }
}

private val compileBuilds = builds.values.flatMap { it.values } + previousBuild

private val checks = platforms.associateWith { platform ->
    testLanes.mapValues { (lane, suites) ->
        val publicApi = lane == "TestCore" && platform.agent == Agent.Mac
        val groups = if (publicApi) suites + "public-api" else suites
        val inputs = testInputs.getValue(lane)
        val producers = compileLanes.filterValues { graphs -> graphs.any { it in inputs } }
        nativeBuild(platform, lane, groups.map { "check ${platform.value} $it --clean-inputs" },
            125 * groups.size, uploads = if (publicApi) documentationInputs else emptyList(),
            downloads = inputs.map { "$it.tar.gz" }) {
            if (publicApi) artifactRules += "\n+:$output/api-compatibility/** => api-compatibility"
            if (publicApi) params {
                param("env.DISCORDKIT_PREVIOUS_BUILD_ID", previousBuild.chainBuildId())
            }
            dependencies {
                val platformBuilds = builds.getValue(platform)
                val artifactBuilds = producers.keys.map(platformBuilds::getValue)
                passed(listOf(qualifications, releaseCompilation) + (compileBuilds - artifactBuilds.toSet()))
                // SwiftPM products encode the checkout path and carry exact host ABI receipts.
                passed(artifactBuilds,
                    sameAgent = platform.agent == Agent.Linux && nativeWslEnabled)
                producers.forEach { (producer, graphs) ->
                    val rules = graphs.filter { it in inputs }.joinToString("\n") { downloadArchive("$it.tar.gz") }
                    sameChainArtifact(platformBuilds.getValue(producer), rules)
                }
                if (publicApi) {
                    sameChainArtifact(previousBuild,
                        "+:previous-release/** => $incoming/previous-release")
                }
            }
        }
    }
}

private val repositoryChecks = """
    node_version="${'$'}(node --version)"
    echo "Node.js ${'$'}node_version"
    case "${'$'}node_version" in
        v24.*) ;;
        *) echo 'DiscordKit CI requires Node.js 24' >&2; exit 1 ;;
    esac
    npm --version
    python3 Scripts/sync_copyright.py
    git show --format= --check --first-parent HEAD
    python3 Tools/ci/preflight.py source --output $output/preflight/source
    for group in ci-python tooling-python benchmark-python browser; do
        python3 Tools/ci/preflight.py group --group "${'$'}group" --output "$output/preflight/${'$'}group"
    done
    python3 Tools/DiscordKitTools/scripts/release_check.py maintenance --repository . --record Docs/Release/maintenance.json
""".trimIndent()

private val repositoryVerification = candidatePipeline("RepositoryVerification", "Subtask — Repository Verification") {
    dependencies { passed(listOf(releaseCompilation) + compileBuilds) }
    agentJob("CheckSource", "Subtask — Repository Checks", repositoryChecks, 150, outputs = listOf("preflight"))
    agentJob("ValidateYouTrackDocumentation", "Subtask — YouTrack Documentation", """
        mkdir -p $output/knowledge-base
        python3 Scripts/youtrack_knowledge_base.py verify --root . --revision "${'$'}DISCORDKIT_VCS_REVISION" > $output/knowledge-base/validation.json
    """.trimIndent(), 15, outputs = listOf("knowledge-base/validation.json"))
}

private val testBuilds = checks.values.flatMap { it.values }
private val mac = platforms.single { it.agent == Agent.Mac }
private val publicApi = checks.getValue(mac).getValue("TestCore")
private const val documentationJob = "MacDocumentation"

private val exports = candidatePipeline("CandidateExports", "Subtask — Candidate Exports") {
    dependencies { passed(listOf(qualifications, repositoryVerification) + testBuilds) }
    platforms.forEach {
        nativeJob(it, "Source", "Source Export", listOf("package ${it.value}"), 25, qualifications,
            outputs = listOf("DiscordKit-*.tar.gz", "DiscordKit-*.tar.gz.sha256", "DiscordKit-*.json"))
    }
    nativeJob(mac, "Documentation", "DocC Export", listOf("documentation ${mac.value}"), 40, qualifications,
        uploads = listOf(doccArtifact), downloads = documentationInputs) {
        download {
            artifacts(publicApi) {
                buildRule = sameChain()
                artifactRules = documentationInputs.joinToString("\n") { downloadArchive(it) }
                cleanDestination = true
            }
        }
    }
}

internal val VerificationBuilds = compileBuilds + testBuilds
internal val VerificationPipelines = listOf(qualifications, releaseCompilation, repositoryVerification, exports)

/** Define the complete set of mandatory receipts and verify each against its original build ID. */
internal fun certification(statusToken: String, watchPullRequests: Boolean): BuildType {
    val buildEvidence = VerificationBuilds.map { build ->
        build.id!!.value.removePrefix("${DslContext.projectId.value}_") to build.chainBuildId()
    }
    val pipelineEvidence = VerificationPipelines.flatMap { pipeline ->
        pipeline.jobs.map { job -> job.id to pipeline.chainBuildId(job.id) }
    }
    val evidence = (buildEvidence + pipelineEvidence).joinToString(" ") { (job, id) -> "$job=$id" }
    val command = "${joinArchive(doccArtifact)}\npython3 Tools/ci/teamcity_gate.py certify $evidence"
    // Preserve the existing label until the GitHub status context is verified.
    return agentBuild("Certification", "Offline certification", command, 10, wsl = true) {
        artifactRules = "+:$output/certification.json\n+:$output/api-compatibility/** => api-compatibility\n+:$output/previous-release/** => previous-release"
        publishArtifacts = PublishMode.SUCCESSFUL
        dependencies {
            passed(VerificationBuilds + VerificationPipelines)
            VerificationBuilds.zip(buildEvidence).forEach { (producer, evidence) ->
                sameChainArtifact(producer, "receipts/${evidence.first}.json => $incoming/receipts")
            }
            VerificationPipelines.forEach { pipeline ->
                val rules = pipeline.jobs.map { "${it.id}/receipts/${it.id}.json => $incoming/receipts" }
                val docc = if (pipeline == exports) listOf(downloadArchive(doccArtifact, "$documentationJob/")) else emptyList()
                sameChainArtifact(pipeline, (rules + docc).joinToString("\n"))
            }
            sameChainArtifact(previousBuild,
                "+:previous-release/** => $incoming/previous-release")
            sameChainArtifact(checks.getValue(platforms.first { it.agent == Agent.Mac }).getValue("TestCore"),
                "+:api-compatibility/** => $incoming/api-compatibility")
        }
        triggers {
            vcs {
                branchFilter = if (watchPullRequests) "$candidateBranches\n-pr:*\n+pr:draft=false sourceRepo=same" else candidateBranches
            }
        }
        if (statusToken.isNotEmpty()) features {
            commitStatusPublisher {
                vcsRootExtId = DslContext.settingsRootId.value
                publisher = github {
                    githubUrl = "https://api.github.com"
                    authType = personalToken { token = statusToken }
                }
            }
            if (watchPullRequests) pullRequests {
                vcsRootExtId = DslContext.settingsRootId.value
                provider = github {
                    authType = token { token = statusToken }
                    filterAuthorRole = PullRequests.GitHubRoleFilter.MEMBER_OR_COLLABORATOR
                    filterTargetBranch = "+:refs/heads/main"
                    ignoreDrafts = true
                    discoveryMode = PullRequests.branchesDiscoveryMode.source
                }
            }
        }
    }
}
