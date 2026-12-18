// copyright:begin
// File: .teamcity/Execution.kt
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import jetbrains.buildServer.configs.kotlin.*
import jetbrains.buildServer.configs.kotlin.buildSteps.ScriptBuildStep
import jetbrains.buildServer.configs.kotlin.pipelines.Job
import jetbrains.buildServer.configs.kotlin.pipelines.Pipeline

internal const val incoming = ".build/teamcity/in"
internal const val output = ".build/teamcity/out"
internal const val defaultBranch = "+:<default>"
internal const val repositoryName = "Aurum-Studios/DiscordKit"
internal const val currentBuildId = "%teamcity.build.id%"
internal const val receiptBuildId = "discordkit.build.id"
internal const val candidateBranches = "+:*\n-:gh-pages\n-:refs/heads/gh-pages"
private const val linuxSwiftImage = "docker.io/library/swift:6.4.2-noble@sha256:97b9d09f1e922ee794067ea8eec4874083c97d2d5027a6a409e398d82ebca016"
private const val linuxAgent = "linux.ci.aurum-studios.com"
private const val windowsAgent = "windows.ci.aurum-studios.com"
private val windowsWslDistribution = DslContext.getParameter("ci.windowsWslDistribution", "AurumCI").also {
    require(it.isEmpty() || it.matches(Regex("[A-Za-z0-9][A-Za-z0-9_.-]*"))) {
        "Set ci.windowsWslDistribution to the WSL2 distribution visible to the Windows agent account."
    }
}
private val windowsWslNative = DslContext.getParameter("ci.windowsWslNative", "true") == "true"


/** Report whether Linux SwiftPM producers and consumers must share an agent. */
internal val nativeWslEnabled = windowsWslNative && windowsWslDistribution.isNotEmpty()

internal const val artifactTransport = "python3 Tools/ci/teamcity_artifact_transport.py"
internal const val evidenceArchive = "evidence.tar.gz"

/** Keep archive extensions out of directory names so TeamCity uploads each part separately. */
internal fun archiveParts(archive: String) = archive.replace('.', '-') + "-parts"

/** Describe an execution contract for routing and display. */
internal enum class Agent(val os: String, val architecture: String, val platformLabel: String) {
    Linux("Linux", "amd64|x86_64", "Linux x64"),
    Mac("Mac", "aarch64|arm64", "macOS ARM64"),
}

/** Configure identical shell prerequisites for classic builds and pipeline jobs. */
private class AgentExecution(private val agent: Agent, native: Boolean, wsl: Boolean) {
    private val linuxNative = native && agent == Agent.Linux
    val useWsl = agent == Agent.Linux && wsl && windowsWslDistribution.isNotEmpty() &&
        (!linuxNative || windowsWslNative)

    /** Admit the configured OS/toolchain or the explicit Linux and WSL routes. */
    fun requireAgent(requirements: Requirements) = with(requirements) {
        matches("teamcity.agent.jvm.os.arch", agent.architecture)
        if (useWsl) {
            matches("teamcity.agent.name", listOf(linuxAgent, windowsAgent).joinToString("|") { Regex.escape(it) })
        } else {
            contains("teamcity.agent.jvm.os.name", agent.os)
            if (linuxNative) equals("env.DISCORDKIT_AGENT_SWIFT_IMAGE", linuxSwiftImage)
        }
    }

    /** Pass TeamCity identity to the driver and add WSL bridge inputs when needed. */
    fun parameters(parameters: ParametrizedWithType, wslScript: String) {
        parameters.param("env.CI", "true")
        parameters.param("env.DISCORDKIT_VCS_REVISION", "%build.vcs.number%")
        parameters.param("env.DISCORDKIT_CI_BUILD_ID", currentBuildId)
        parameters.param("env.PYTHONUNBUFFERED", "1")
        parameters.param("env.SWIFTNIO_STRICT", "1")
        if (linuxNative) parameters.param("env.DISCORDKIT_CI_SWIFT_IMAGE", linuxSwiftImage)
        if (useWsl) {
            parameters.param("env.DISCORDKIT_WSL_SCRIPT", wslScript)
            parameters.param("env.DISCORDKIT_WSL_TEMP", "%system.teamcity.build.tempDir%")
        }
    }

    private val macPython = if (agent == Agent.Mac) """
        if ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 12))' 2>/dev/null; then
            mac_python=/Library/Frameworks/Python.framework/Versions/3.14/bin
            if [ -x "${'$'}mac_python/python3" ]; then
                export PATH="${'$'}mac_python:${'$'}PATH"
            fi
        fi
    """.trimIndent() + "\n" else ""
    private val pythonSetup = macPython + """
        python3 --version
        python3 -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 12) else "DiscordKit CI requires Python 3.12 or newer")'
    """.trimIndent() + "\n"
    private val macSdk = if (native && agent == Agent.Mac) """
        macos_version="${'$'}(sw_vers -productVersion)"
        echo "macOS ${'$'}macos_version"
        case "${'$'}macos_version" in
            26.*|27.*) ;;
            *) echo 'DiscordKit requires macOS 26 or 27 for this lane' >&2; exit 1 ;;
        esac
        if ! xcodebuild -version >/dev/null 2>&1; then
            fallback_xcode=/Applications/Xcode-beta.app/Contents/Developer
            if [ -x "${'$'}fallback_xcode/usr/bin/xcodebuild" ]; then
                export DEVELOPER_DIR="${'$'}fallback_xcode"
            fi
        fi
        xcodebuild -version
        SDKROOT="${'$'}(xcrun --sdk macosx --show-sdk-path)"
        test -d "${'$'}SDKROOT"
        export SDKROOT
    """.trimIndent() + "\n" else ""
    private val macToolchain = if (native && agent == Agent.Mac) macSdk + """
        python3 Tools/ci/teamcity_toolchain.py --bin-output $output/swift-bin \
            --evidence $output/evidence/swift-toolchain.json
        swift_bin="${'$'}(cat $output/swift-bin)"
        export PATH="${'$'}swift_bin:${'$'}PATH"
    """.trimIndent() + "\n" else ""
    private val linuxToolchain = if (linuxNative) """
        if [ "${'$'}{DISCORDKIT_AGENT_SWIFT_IMAGE:-}" != "${'$'}DISCORDKIT_CI_SWIFT_IMAGE" ]; then
            echo 'The Linux agent image does not provide the pinned DiscordKit Swift release' >&2
            exit 1
        fi
        swift_bin=/opt/discordkit/swift/usr/bin
        if [ -x "${'$'}swift_bin/swift" ]; then
            export PATH="${'$'}swift_bin:${'$'}PATH"
        fi
    """.trimIndent() + "\n" else ""
    /** Format a fail-fast script with an optional shell-only action before Python and toolchain setup. */
    fun body(command: String, bridge: Boolean, bundleEvidence: Boolean, receipt: String? = null,
             beforeSetup: String? = null): String {
        val start = beforeSetup?.let { "$it\n" }.orEmpty()
        val toolchain = if (bridge) "" else linuxToolchain + macToolchain
        val pack = "$artifactTransport pack $output/evidence $output/${archiveParts(evidenceArchive)}"
        val preserve = if (bundleEvidence) "trap 'status=${'$'}?; $pack || :; exit \"${'$'}status\"' EXIT\n" else ""
        val finish = if (bundleEvidence) "\ntrap - EXIT\n$pack" else ""
        val record = receipt?.let { "\npython3 Tools/ci/teamcity_gate.py record $it" }.orEmpty()
        return "set -eu\n$start$pythonSetup$preserve$toolchain$command$finish$record"
    }

    /** Run a pipeline job under a bounded supervisor in the selected agent's Linux or macOS checkout. */
    fun pipelineBody(job: String, command: String, minutes: Int, bridge: Boolean,
                     bundleEvidence: Boolean, outputs: List<String>): String {
        val arguments = outputs.joinToString(" ") { "'$it'" }
        val script = body(command, bridge, bundleEvidence)
        val supervisor = """
            run_pipeline_job() {
                DISCORDKIT_PIPELINE_SCRIPT=${'$'}(cat)
                export DISCORDKIT_PIPELINE_SCRIPT
                python3 Tools/ci/teamcity_pipeline.py $job $minutes $arguments
            }
            run_pipeline_job <<'DISCORDKIT_JOB_SCRIPT'
        """.trimIndent()
        return "set -eu\n$pythonSetup$supervisor\n$script\nDISCORDKIT_JOB_SCRIPT"
    }

    /** Invoke the staged Linux command from the Windows agent's PowerShell. */
    fun windowsCommand(job: String) = "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy RemoteSigned " +
        "-File Tools\\ci\\teamcity_wsl.ps1 $windowsWslDistribution $job"

    /** Route the platform scripts through the same TeamCity step conditions. */
    fun steps(job: String, displayName: String, localScript: String): List<ScriptBuildStep> {
        val local = ScriptBuildStep {
            name = displayName
            if (useWsl) conditions { equals("teamcity.agent.name", linuxAgent) }
            scriptContent = localScript
        }
        val windows = if (useWsl) ScriptBuildStep {
            name = "$displayName (Windows WSL)"
            conditions { equals("teamcity.agent.name", windowsAgent) }
            scriptContent = windowsCommand(job)
        } else null
        return listOfNotNull(local, windows)
    }
}

/**
 * Define one clean, agent-side job using the source root connected by TeamCity.
 *
 * [beforeSetup] is an optional fail-fast shell fragment for evidence that must survive
 * interpreter or native-toolchain failures. It runs in the same script as [command].
 */
internal fun agentBuild(
    buildId: String,
    displayName: String,
    command: String,
    minutes: Int,
    agent: Agent = Agent.Linux,
    native: Boolean = false,
    receipt: Boolean = false,
    bundleEvidence: Boolean = false,
    wsl: Boolean = false,
    beforeSetup: String? = null,
    configure: BuildType.() -> Unit = {},
): BuildType = BuildType {
    val execution = AgentExecution(agent, native, wsl)
    val receiptName = if (receipt) buildId else null
    id(buildId)
    name = displayName
    enablePersonalBuilds = false
    vcs {
        root(DslContext.settingsRoot)
        checkoutMode = CheckoutMode.ON_AGENT
        cleanCheckout = true
        branchFilter = candidateBranches
        if (native) checkoutDir = "discordkit-native"
    }
    requirements { execution.requireAgent(this) }
    params { execution.parameters(this, execution.body(command, true, bundleEvidence, receiptName, beforeSetup)) }
    failureConditions { executionTimeoutMin = minutes }
    if (receipt) {
        artifactRules = "+:$output/receipts/$buildId.json => receipts"
        outputParams {
            exposeAllParameters = false
            param(receiptBuildId, currentBuildId)
        }
    }
    steps {
        val script = execution.body(command, false, bundleEvidence, receiptName, beforeSetup)
        execution.steps(buildId, displayName, script).forEach(::step)
    }
    configure()
}

/** Register a fresh pipeline job with independent, individually published artifacts. */
internal fun Pipeline.agentJob(
    jobId: String,
    displayName: String,
    command: String,
    minutes: Int,
    agent: Agent = Agent.Linux,
    native: Boolean = false,
    outputs: List<String>,
    configure: Job.() -> Unit = {},
) {
    val execution = AgentExecution(agent, native, wsl = true)
    val artifacts = if (native) outputs + archiveParts(evidenceArchive) else outputs
    val localScript = execution.pipelineBody(jobId, command, minutes, false, native, artifacts)
    job {
        id(jobId)
        name = displayName
        // A rerun of the same revision and settings keeps this job's successful result.
        allowReuse = true
        repositories { repository(DslContext.settingsRoot, checkoutPath = ".") }
        requirements { execution.requireAgent(this) }
        params {
            execution.parameters(this, execution.pipelineBody(jobId, command, minutes, true, native, artifacts))
            param(receiptBuildId, currentBuildId)
            if (execution.useWsl) param("env.DISCORDKIT_PIPELINE_LOCAL_SCRIPT", localScript)
        }
        steps {
            step(ScriptBuildStep {
                name = displayName
                // TeamCity 2026.2 drops step conditions when serializing pipeline jobs.
                // CMD skips the leading label. On Linux, exec replaces the shell.
                scriptContent = if (execution.useWsl) """
                    :; exec /bin/bash -c "${'$'}DISCORDKIT_PIPELINE_LOCAL_SCRIPT"
                    @echo off
                    ${execution.windowsCommand(jobId)} -Pipeline
                """.trimIndent() else localScript
            })
        }
        outputFiles { pipelineArtifacts("$output/pipeline/**") }
        configure()
    }
    outputParams { param("$receiptBuildId.$jobId", "%job.$jobId.$receiptBuildId%") }
}
