// copyright:begin
// File: .teamcity/Maintenance.kt
// Created by Carson Rau.
// Copyright (c) 2026 Aurum Studios.
// https://aurum-studios.com
// copyright:end

import jetbrains.buildServer.configs.kotlin.*
import jetbrains.buildServer.configs.kotlin.triggers.ScheduleTrigger
import jetbrains.buildServer.configs.kotlin.triggers.schedule

/**
 * Register both manual benchmark jobs under their existing IDs so saved build links stay valid.
 *
 * [scheduleEnabled] enables only the macOS default profile on the default branch.
 * Each native agent starts the shared execution budget before toolchain setup
 * so the runner can leave time for evidence publication.
 */
internal fun informationalTiming(scheduleEnabled: Boolean): List<BuildType> = listOf(
    Triple("TimingStress", "macos-arm64", Agent.Mac),
    Triple("LinuxTimingComparison", "linux-x64", Agent.Linux),
).map { (id, platform, agent) ->
    val launchMarker = "$output/timing-launch/launch.txt"
    val start = """
        mkdir -p '$output/timing-launch'
        DISCORDKIT_TIMING_STARTED_AT=''
        record_timing_launch() {
            {
                echo "stage=${'$'}1"
                echo 'platform=$platform'
                echo "buildId=${'$'}{DISCORDKIT_CI_BUILD_ID:-unavailable}"
                echo "configurationId=${'$'}{DISCORDKIT_TIMING_CONFIGURATION:-unavailable}"
                echo "assignedRevision=${'$'}{DISCORDKIT_VCS_REVISION:-unavailable}"
                echo "startedAtEpoch=${'$'}{DISCORDKIT_TIMING_STARTED_AT:-unavailable}"
            } > '$launchMarker.tmp'
            mv '$launchMarker.tmp' '$launchMarker'
        }
        record_timing_launch agent-setup
        DISCORDKIT_TIMING_STARTED_AT="${'$'}(date +%%s)"
        export DISCORDKIT_TIMING_STARTED_AT
        record_timing_launch agent-setup
    """.trimIndent()
    agentBuild(id, "Benchmarks — ${agent.platformLabel}", """
        record_timing_launch runner
        exec python3 Tools/ci/timing_jobs.py informational --platform $platform --profile "${'$'}TIMING_PROFILE" \
            --output '$output/timing' --platform-output '$output/platform'
    """.trimIndent(), 230, agent, native = true, beforeSetup = start) {
        description = "Run the default offline benchmarks or choose another profile in Run Custom Build."
        maxRunningBuilds = 1
        publishArtifacts = PublishMode.ALWAYS
        val artifacts = listOf(
            "+:$launchMarker => timing",
            "+:$output/timing/** => timing",
            "+:$output/platform/** => platform",
        )
        artifactRules = (if (agent == Agent.Mac)
            artifacts + "+:$output/evidence/swift-toolchain.json => platform" else artifacts).joinToString("\n")
        params {
            select("timing.profile", "default", label = "Benchmark profile",
                description = "Default runs the short suite. Stress, soak, and integration select longer workloads.",
                display = ParameterDisplay.NORMAL, options = listOf("default", "stress", "soak", "integration"))
            param("env.TIMING_PROFILE", "%timing.profile%")
            param("env.DISCORDKIT_TIMING_CONFIGURATION", "%system.teamcity.buildType.id%")
        }
        if (scheduleEnabled && agent == Agent.Mac) triggers {
            schedule {
                schedulingPolicy = weekly { dayOfWeek = ScheduleTrigger.DAY.Sunday; hour = 7; minute = 41 }
                branchFilter = defaultBranch
                triggerBuild = always()
                withPendingChangesOnly = false
            }
        }
    }
}

/** Preserve the macOS controlled comparison configuration during the hosted pilot. */
internal val legacyMacControlledTiming =
    agentBuild("MacTimingComparison", "Qualification — Controlled Timing Comparison (${Agent.Mac.platformLabel})", """
        python3 Tools/ci/platform_probe.py --platform macos-arm64 --output $output/platform
        case "${'$'}TIMING_STAGE" in
            capture)
                python3 Tools/ci/timing_jobs.py controlled --stage capture --spec "${'$'}TIMING_SPEC" \
                    --noise-series "${'$'}TIMING_NOISE_SERIES" --output $output/timing
                ;;
            evaluate)
                python3 Tools/ci/timing_jobs.py controlled --stage evaluate --series "${'$'}TIMING_SERIES" \
                    --policy "${'$'}TIMING_POLICY" --output $output/timing
                ;;
            *) exit 2 ;;
        esac
        git diff --exit-code
    """.trimIndent(), 110, Agent.Mac, native = true) {
        maxRunningBuilds = 1
        publishArtifacts = PublishMode.ALWAYS
        artifactRules = "+:$output/platform/** => platform\n+:$output/timing/** => timing"
        params {
            select("timing.stage", "capture", display = ParameterDisplay.PROMPT, options = listOf("capture", "evaluate"))
            text("timing.spec", "", label = "Capture specification", display = ParameterDisplay.PROMPT)
            text("timing.noiseSeries", "", label = "Capture noise series", display = ParameterDisplay.PROMPT)
            text("timing.series", "", label = "Recorded evaluation series", display = ParameterDisplay.PROMPT)
            text("timing.policy", "", label = "Reviewed evaluation policy", display = ParameterDisplay.PROMPT)
            param("env.TIMING_STAGE", "%timing.stage%")
            param("env.TIMING_SPEC", "%timing.spec%")
            param("env.TIMING_NOISE_SERIES", "%timing.noiseSeries%")
            param("env.TIMING_SERIES", "%timing.series%")
            param("env.TIMING_POLICY", "%timing.policy%")
        }
    }

/** Collect weekly upstream review inputs separately from the human maintenance gate. */
internal val UpstreamReview = agentBuild("UpstreamReview", "Qualification — Upstream Review Evidence", """
    mkdir -p .build/upstream-review
    python3 -m unittest discover -s Tools/ci -p test_ci_helpers.py -k upstream -v
    python3 Tools/ci/review_upstream.py
    git diff --exit-code
    cat .build/upstream-review/review.md
""".trimIndent(), 15) {
    vcs { branchFilter = defaultBranch }
    publishArtifacts = PublishMode.ALWAYS
    artifactRules = "+:.build/upstream-review/** => upstream-review"
    triggers {
        schedule {
            schedulingPolicy = weekly { dayOfWeek = ScheduleTrigger.DAY.Monday; hour = 14 }
            branchFilter = defaultBranch
            triggerBuild = always()
            withPendingChangesOnly = false
        }
    }
}
