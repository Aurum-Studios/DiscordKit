# copyright:begin
# File: Tools/ci/test_teamcity_release_wiring.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Check the generated TeamCity release chain with one-field negative controls.

This fixture generates Kotlin DSL settings in a temporary, release-enabled copy.
Synthetic connection, agent and approver names never reach TeamCity or GitHub.
"""

import copy
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
import xml.etree.ElementTree as ET


REPOSITORY = Path(__file__).resolve().parents[2]
APPROVER = "fixture.reviewer"
CONNECTION = "FixtureGitHubAppConnection"
AGENT = "fixture-linux-agent"
JOBS = {
    "LinuxBuildRoot": "LinuxBuildRoot",
    "LinuxBuildTooling": "LinuxBuildTooling",
    "LinuxBuildBenchmarks": "LinuxBuildBenchmarks",
    "MacBuildRoot": "MacBuildRoot",
    "MacBuildTooling": "MacBuildTooling",
    "MacBuildBenchmarks": "MacBuildBenchmarks",
    "MacBuildPrevious": "MacBuildPrevious",
    "LinuxTestRoot01": "LinuxTestRoot01",
    "LinuxTestTooling": "LinuxTestTooling",
    "MacTestRoot01": "MacTestRoot01",
    "MacTestTooling": "MacTestTooling",
    "LinuxQualify": "CandidatePlatforms",
    "MacQualify": "CandidatePlatforms",
    "LinuxBuildRelease": "ReleaseCompilation",
    "MacBuildRelease": "ReleaseCompilation",
    "CheckSource": "RepositoryVerification",
    "ValidateYouTrackDocumentation": "RepositoryVerification",
    "LinuxSource": "CandidateExports",
    "MacSource": "CandidateExports",
    "MacDocumentation": "CandidateExports",
}


def require(condition, reason):
    """Reject one altered generated setting with an actionable fixed category."""
    if not condition:
        raise ValueError(reason)


def named_values(root, path, key, value):
    """Return a unique name-to-value mapping from generated XML children."""
    values = {}
    for item in root.findall(path):
        name = item.get(key)
        require(name is not None and name not in values, "duplicate generated setting")
        values[name] = item.get(value)
    return values


BUILD_OPTIONS = "./settings/options/option"


def build_options(build):
    """Read build-level options without flattening options from snapshot edges."""
    return named_values(build, BUILD_OPTIONS, "name", "value")


def configuration(root, path):
    """Find one exact generated build type without guessing project IDs."""
    matches = list(root.rglob("*_" + path + ".xml"))
    require(len(matches) == 1, "missing or duplicate generated build type: " + path +
            " (found: " + ", ".join(item.name for item in root.rglob("*Release*.xml")) + ")")
    return ET.parse(matches[0]).getroot(), matches[0].stem.removesuffix("_" + path)


def artifacts(build):
    """Return artifact rules by source configuration, preserving duplicate edges."""
    return [(item.get("sourceBuildTypeId"), rule.get("sourcePath"))
            for item in build.findall(".//artifact-dependencies/dependency")
            for rule in item.findall(".//artifact")]


def same_chain_artifact(build, source, fragment):
    """Select one exact source rule and require TeamCity's same-chain revision."""
    matches = [item for item in build.findall(".//artifact-dependencies/dependency")
               if item.get("sourceBuildTypeId") == source and
               any(fragment in (part.get("sourcePath") or "")
                       for part in item.findall(".//artifact"))]
    require(len(matches) == 1, "missing same-chain artifact: " + fragment)
    rules = matches[0].findall("revisionRule")
    require(len(rules) == 1 and rules[0].get("name") == "sameChain" and
            rules[0].get("revision") == "latest.sameChain",
            "artifact can select a foreign build: " + fragment)
    paths = matches[0].findall("artifact")
    require(len(paths) == 1 and isinstance(paths[0].get("sourcePath"), str),
            "malformed artifact rule: " + fragment)
    return paths[0].get("sourcePath")


def dependencies(build):
    """Return the exact selected snapshot dependency configuration IDs."""
    return [item.get("sourceBuildTypeId") for item in build.findall(".//dependencies/depend-on")]


def script(build, needle):
    """Select the sole generated runner script containing a named command."""
    scripts = [item.text or item.get("value") or ""
               for item in build.findall(".//build-runners/runner/parameters/param")
               if item.get("name") == "script.content"]
    matches = [item for item in scripts if needle in item]
    require(len(matches) == 1, "missing or duplicate generated command: " + needle)
    return matches[0]


def validate_generated(builds, prefix):
    """Validate the full release-enabled chain against fixed reviewed wiring."""
    cert, previous, test_core, prepare, publish = (builds[name] for name in
        ("Certification", "MacBuildPrevious", "MacTestRoot01", "PrepareRelease",
         "PublishGitHubRelease"))
    def id_of(name):
        """Qualify one reviewed TeamCity build ID in the generated project."""
        return prefix + "_" + name
    expected_configs = {id_of(name) for name in set(JOBS.values())}
    cert_options = build_options(cert)
    cert_triggers = cert.findall(".//build-triggers/build-trigger")
    require(cert_options.get("allowPersonalBuildTriggering") == "false" and
            len(cert_triggers) == 1 and cert_triggers[0].get("type") == "vcsTrigger",
            "certification trigger or personal-build policy changed")
    require(set(dependencies(cert)) == expected_configs and
            len(dependencies(cert)) == len(expected_configs),
            "incomplete certification prerequisites")
    cert_artifacts = artifacts(cert)
    require({source for source, _ in cert_artifacts} == expected_configs and
            len(cert_artifacts) == len(expected_configs) + 2,
            "incomplete certification artifacts")
    required_artifacts = {
        (id_of("MacBuildPrevious"), "+:previous-release/** => .build/teamcity/in/previous-release"),
        (id_of("MacTestRoot01"), "+:api-compatibility/** => .build/teamcity/in/api-compatibility"),
    }
    require(required_artifacts.issubset(cert_artifacts), "missing API decision handoff")
    same_chain_artifact(cert, id_of("MacTestRoot01"), "api-compatibility/**")
    same_chain_artifact(cert, id_of("MacBuildPrevious"), "previous-release/**")
    docc = same_chain_artifact(cert, id_of("CandidateExports"),
                               "DiscordKitLibrary-doccarchive-tar-gz-parts")
    require("+:MacDocumentation/DiscordKitLibrary-doccarchive-tar-gz-parts/* => "
            ".build/teamcity/in/DiscordKitLibrary-doccarchive-tar-gz-parts" in
            docc.splitlines(), "DocC archive comes from another export job")
    command = script(cert, "teamcity_gate.py certify")
    matches = re.findall(r"^python3 Tools/ci/teamcity_gate\.py certify ([^\n]+)$", command,
                         flags=re.MULTILINE)
    require(len(matches) == 1, "missing certification command")
    expected = set()
    for job, source in JOBS.items():
        suffix = "." + job if source in {"CandidatePlatforms", "ReleaseCompilation",
                                           "RepositoryVerification", "CandidateExports"} else ""
        expected.add(f"{job}=%dep.{id_of(source)}.discordkit.build.id{suffix}%")
    selected = matches[0].split()
    require(len(selected) == len(expected) and set(selected) == expected,
            "wrong certification job selection")
    require("+:previous-release/** => .build/teamcity/in/previous-release" in
            same_chain_artifact(test_core, id_of("MacBuildPrevious"),
                                "previous-release/**").splitlines(),
            "missing TestCore previous producer")
    core_params = named_values(test_core, ".//parameters/param", "name", "value")
    require(core_params.get("env.DISCORDKIT_PREVIOUS_BUILD_ID") ==
            f"%dep.{id_of('MacBuildPrevious')}.discordkit.build.id%" and
            "teamcity_native.py check macos-arm64 public-api" in
                script(test_core, "teamcity_native.py check"),
            "missing TestCore API decision")
    previous_rules = build_options(previous)
    core_rules = build_options(test_core)
    require("previous-release/** => previous-release" in
                previous_rules.get("artifactRules", "") and
            "api-compatibility/** => api-compatibility" in
                core_rules.get("artifactRules", ""), "missing published API artifact")

    cert_id, prepare_id = id_of("Certification"), id_of("PrepareRelease")
    for name, build, command_name in (("PrepareRelease", prepare, "github_release.py prepare"),
                                      ("PublishGitHubRelease", publish, "github_release.py publish")):
        require(not build.findall(".//build-triggers/build-trigger"),
                "release build has automatic trigger: " + name)
        options = build_options(build)
        params = named_values(build, ".//parameters/param", "name", "value")
        same_chain_artifact(build, cert_id, "certification.json")
        require(options.get("branchFilter") == "+:<default>" and
                options.get("allowPersonalBuildTriggering") == "false" and
                params.get("env.RELEASE_VERSION") == "%release.version%" and
                params.get("env.TEAMCITY_CERTIFICATION_BUILD_ID") ==
                    f"%dep.{cert_id}.env.DISCORDKIT_CI_BUILD_ID%" and
                set(dependencies(build)) == ({cert_id} if name == "PrepareRelease" else
                                             {cert_id, prepare_id}) and
                len(dependencies(build)) == (1 if name == "PrepareRelease" else 2) and
                {source for source, _ in artifacts(build)} == {cert_id} and
                any("certification.json => .build/teamcity/in/certification" in rule and
                    "api-compatibility/** => .build/teamcity/in/certification/api-compatibility" in rule and
                    "previous-release/** => .build/teamcity/in/certification/previous-release" in rule
                    for _, rule in artifacts(build)) and
                ("python3 Tools/ci/github_release.py " +
                 ("prepare" if name == "PrepareRelease" else "publish")
                 + ' --version "$RELEASE_VERSION" --output '
                 + (".build/teamcity/out/release" if name == "PrepareRelease" else
                    ".build/teamcity/in/release")) in
                    script(build, command_name).splitlines(),
                "incorrect release dependency or artifact: " + name)
    prepare_params = named_values(prepare, ".//parameters/param", "name", "value")
    publish_params = named_values(publish, ".//parameters/param", "name", "value")
    require(prepare_params.get("release.version") == "" and
            publish_params.get("override.dep." + prepare_id + ".release.version") ==
                "%release.version%" and
            publish_params.get("env.TEAMCITY_PREPARE_BUILD_ID") ==
                f"%dep.{prepare_id}.env.DISCORDKIT_CI_BUILD_ID%" and
            "display='prompt'" in next((item.get("spec", "") for item in
                publish.findall(".//parameters/param") if item.get("name") == "release.version"), ""),
            "release version or Prepare selection did not propagate")

    options = build_options(publish)
    require(options.get("buildConfigurationType") == "DEPLOYMENT" and
            options.get("maximumNumberOfBuilds") == "1", "publication is not serialized")
    approvals = [item for item in publish.findall(".//build-extensions/extension")
                 if item.get("type") == "approval-feature"]
    require(len(approvals) == 1 and approvals[0].get("id") == "PublicationApproval",
            "missing named publication approval")
    approval = named_values(approvals[0], ".//param", "name", "value")
    require(approval.get("rules") == "user:" + APPROVER and
            approval.get("manualStartIsApproval") == "",
            "incorrect approver or self-approved manual run")
    token = [item for item in publish.findall(".//build-extensions/extension")
             if item.get("type") == "build-scoped-token"]
    require(len(token) == 1 and token[0].get("id") == "DiscordKitGitHubAppToken",
            "missing scoped GitHub App token")
    scoped = named_values(token[0], ".//param", "name", "value")
    require(scoped.get("buildScopedTokensConnection") == CONNECTION and
            scoped.get("buildScopedTokenVariableName") == "env.GH_TOKEN" and
            scoped.get("buildScopedTokensRepositories") == "DiscordKit",
            "wrong release connection or repository")
    require(any(item.get("name") == "teamcity.agent.name" and item.get("value") == AGENT
                for item in publish.findall(".//requirements/equals")),
            "wrong publication agent")
    return {"prerequisites": len(expected), "artifactSources": len(expected_configs),
            "approver": APPROVER, "prepareID": prepare_id}


class GeneratedBuildOptionTests(unittest.TestCase):
    """Distinguish build options from options owned by separate snapshot edges."""

    def test_same_option_on_separate_dependencies_is_not_a_duplicate(self):
        """Repeated reuse options on different edges do not change build options."""
        build = ET.fromstring("""
            <build-type>
              <settings>
                <options><option name="allowPersonalBuildTriggering" value="false"/></options>
                <dependencies>
                  <depend-on sourceBuildTypeId="Linux">
                    <options><option name="take-started-build-with-same-revisions" value="true"/></options>
                  </depend-on>
                  <depend-on sourceBuildTypeId="Mac">
                    <options><option name="take-started-build-with-same-revisions" value="true"/></options>
                  </depend-on>
                </dependencies>
              </settings>
            </build-type>
        """)
        self.assertEqual(build_options(build), {"allowPersonalBuildTriggering": "false"})

    def test_duplicate_option_in_build_scope_is_rejected(self):
        """Conflicting names in the build's own settings must still fail closed."""
        build = ET.fromstring("""
            <build-type>
              <settings><options>
                <option name="allowPersonalBuildTriggering" value="false"/>
                <option name="allowPersonalBuildTriggering" value="true"/>
              </options></settings>
            </build-type>
        """)
        with self.assertRaisesRegex(ValueError, "duplicate generated setting"):
            build_options(build)


class GeneratedTeamCityReleaseWiringTests(unittest.TestCase):
    """Generate one disposable release-enabled DSL and mutate its actual XML."""

    @classmethod
    def setUpClass(cls):
        """Generate with pinned Java 21/Maven 3.9 using only synthetic context."""
        super().setUpClass()
        cls.temporary = tempfile.TemporaryDirectory(prefix="local2-teamcity-wiring-")
        cls.addClassCleanup(cls.temporary.cleanup)
        root = Path(cls.temporary.name) / ".teamcity"
        root.mkdir()
        for source in (REPOSITORY / ".teamcity").glob("*.kt"):
            shutil.copy2(source, root / source.name)
        shutil.copy2(REPOSITORY / ".teamcity/settings.kts", root / "settings.kts")
        pom = (REPOSITORY / ".teamcity/pom.xml").read_text()
        marker = "<format>kotlin</format>"
        require(pom.count(marker) == 1, "missing Maven DSL output configuration")
        context = ("<contextParameters>\n"
                   f"            <github.releaseConnectionId>{CONNECTION}</github.releaseConnectionId>\n"
                   f"            <github.releaseApprover>{APPROVER}</github.releaseApprover>\n"
                   f"            <github.releaseAgentName>{AGENT}</github.releaseAgentName>\n"
                   "          </contextParameters>\n          ")
        (root / "pom.xml").write_text(pom.replace(marker, context + marker))
        maven = shutil.which("mvn")
        require(maven is not None, "Maven 3.9 is required for generated TeamCity fixture")
        version = subprocess.run([maven, "-version"], capture_output=True, text=True,
                                 timeout=15, check=True).stdout
        require("Apache Maven 3.9." in version and
                re.search(r"Java version: 21(?:[., ]|$)", version) is not None,
                "TeamCity fixture requires Maven 3.9 and Java 21")
        generation_log = root / "target/generation.log"
        generation_log.parent.mkdir()
        with generation_log.open("w") as stream:
            generated = subprocess.run([maven, "-B", "-o", "-f", str(root / "pom.xml"),
                                        "teamcity-configs:generate"], cwd=root,
                                       stdout=stream, stderr=subprocess.STDOUT,
                                       text=True, timeout=180)
        if generated.returncode != 0:
            with generation_log.open("rb") as stream:
                length = stream.seek(0, os.SEEK_END)
                stream.seek(max(0, length - 4000))
                tail = stream.read(4000).decode("utf-8", errors="replace")
            raise ValueError("Maven DSL generation failed: " + tail)
        cls.generated = root / "target/generated-configs"
        cls.builds = {}
        prefixes = set()
        for name in ("Certification", "MacBuildPrevious", "MacTestRoot01",
                     "PrepareRelease", "PublishGitHubRelease"):
            cls.builds[name], prefix = configuration(cls.generated, name)
            prefixes.add(prefix)
        require(len(prefixes) == 1, "release builds belong to different projects")
        cls.prefix = prefixes.pop()

    def test_generated_release_chain_is_exact(self):
        """Check actual Maven output before any in-memory mutation."""
        self.assertEqual(validate_generated(self.builds, self.prefix), {
            "prerequisites": 20, "artifactSources": 15,
            "approver": APPROVER, "prepareID": self.prefix + "_PrepareRelease"})

    def test_one_field_wiring_mutations_are_rejected(self):
        """Withhold or alter each critical release handoff independently."""
        def remove(build, path):
            """Delete one selected XML element from its actual parent."""
            parent, _, tail = path.rpartition("/")
            container = build.find(parent)
            require(container is not None, "missing mutation container")
            item = container.find(tail)
            require(item is not None, "missing mutation target")
            container.remove(item)

        def set_named(build, path, name, attribute, value):
            """Change one exact named generated option, parameter or feature."""
            items = [item for item in build.findall(path) if item.get("name") == name]
            require(len(items) == 1, "missing mutation field: " + name)
            items[0].set(attribute, value)

        def remove_artifact(build, source, fragment):
            """Withhold one exact artifact edge while preserving its siblings."""
            parent = build.find(".//artifact-dependencies")
            require(parent is not None, "missing artifact dependency container")
            matches = [item for item in parent.findall("dependency")
                       if item.get("sourceBuildTypeId") == self.prefix + "_" + source
                       and any(fragment in (part.get("sourcePath") or "")
                               for part in item.findall(".//artifact"))]
            require(len(matches) == 1, "missing artifact mutation target")
            parent.remove(matches[0])

        def artifact_dependency(build, source, fragment):
            """Find one selected artifact rule for an isolated attribute mutation."""
            matches = [item for item in build.findall(".//artifact-dependencies/dependency")
                       if item.get("sourceBuildTypeId") == self.prefix + "_" + source
                       and any(fragment in (part.get("sourcePath") or "")
                               for part in item.findall(".//artifact"))]
            require(len(matches) == 1, "missing artifact mutation target")
            return matches[0]

        def change_release_version_script(build, action):
            """Replace only the selected runner's version argument."""
            candidates = [item for item in build.findall(".//build-runners/runner/parameters/param")
                          if item.get("name") == "script.content" and
                          f"github_release.py {action}" in (item.text or "")]
            require(len(candidates) == 1, "missing release command mutation target")
            command = candidates[0]
            old = '--version "$RELEASE_VERSION"'
            require((command.text or "").count(old) == 1, "missing version argument")
            command.text = command.text.replace(old, '--version "2.0.0"')

        def remove_feature(build, feature):
            """Delete one named generated approval or token feature."""
            parent = build.find(".//build-extensions")
            require(parent is not None, "missing generated feature container")
            matches = [item for item in parent.findall("extension")
                       if item.get("id") == feature]
            require(len(matches) == 1, "missing feature mutation target")
            parent.remove(matches[0])

        def add_trigger(build):
            """Introduce one forbidden automatic publisher trigger."""
            settings = build.find(".//settings")
            require(settings is not None, "missing generated settings")
            trigger = ET.SubElement(settings, "build-triggers")
            ET.SubElement(trigger, "build-trigger", {"id": "TRIGGER_FIXTURE", "type": "vcsTrigger"})

        mutations = (
            ("missing prerequisite", lambda b: remove(b["Certification"],
                ".//dependencies/depend-on[@sourceBuildTypeId='" + self.prefix + "_MacTestRoot01']")),
            ("missing certification trigger", lambda b: remove(b["Certification"],
                ".//build-triggers/build-trigger[@type='vcsTrigger']")),
            ("personal certification", lambda b: set_named(b["Certification"],
                BUILD_OPTIONS, "allowPersonalBuildTriggering", "value", "true")),
            ("missing API artifact", lambda b: remove_artifact(
                b["Certification"], "MacTestRoot01", "api-compatibility/**")),
            ("API artifact loses same chain", lambda b: artifact_dependency(
                b["Certification"], "MacTestRoot01", "api-compatibility/**")
                .find("revisionRule").set("name", "latestSuccessful")),
            ("DocC artifact loses same chain", lambda b: artifact_dependency(
                b["Certification"], "CandidateExports", "DiscordKitLibrary-doccarchive")
                .find("revisionRule").set("name", "latestSuccessful")),
            ("DocC artifact uses wrong exported job", lambda b: artifact_dependency(
                b["Certification"], "CandidateExports", "DiscordKitLibrary-doccarchive")
                .find("artifact").set("sourcePath",
                    "MacSource/DiscordKitLibrary-doccarchive-tar-gz-parts/* => "
                    ".build/teamcity/in/DiscordKitLibrary-doccarchive-tar-gz-parts")),
            ("missing previous producer artifact", lambda b: remove_artifact(
                b["MacTestRoot01"], "MacBuildPrevious", "previous-release/**")),
            ("previous producer loses same chain", lambda b: artifact_dependency(
                b["MacTestRoot01"], "MacBuildPrevious", "previous-release/**")
                .find("revisionRule").set("name", "latestSuccessful")),
            ("missing Prepare dependency", lambda b: remove(b["PublishGitHubRelease"],
                ".//dependencies/depend-on[@sourceBuildTypeId='" + self.prefix + "_PrepareRelease']")),
            ("Prepare certification artifact loses same chain", lambda b: artifact_dependency(
                b["PrepareRelease"], "Certification", "certification.json")
                .find("revisionRule").set("name", "latestSuccessful")),
            ("Publish certification artifact loses same chain", lambda b: artifact_dependency(
                b["PublishGitHubRelease"], "Certification", "certification.json")
                .find("revisionRule").set("name", "latestSuccessful")),
            ("wrong producer handoff", lambda b: set_named(b["MacTestRoot01"],
                ".//parameters/param", "env.DISCORDKIT_PREVIOUS_BUILD_ID", "value", "%dep.foreign%")),
            ("missing TestCore API publication", lambda b: set_named(b["MacTestRoot01"],
                BUILD_OPTIONS, "artifactRules", "value", "receipts/MacTestRoot01.json => receipts")),
            ("wrong version override", lambda b: set_named(b["PublishGitHubRelease"],
                ".//parameters/param", "override.dep." + self.prefix + "_PrepareRelease.release.version",
                "value", "1.0.0")),
            ("Prepare script ignores propagated version", lambda b: change_release_version_script(
                b["PrepareRelease"], "prepare")),
            ("Publish script ignores propagated version", lambda b: change_release_version_script(
                b["PublishGitHubRelease"], "publish")),
            ("wrong Prepare ID", lambda b: set_named(b["PublishGitHubRelease"],
                ".//parameters/param", "env.TEAMCITY_PREPARE_BUILD_ID", "value", "%dep.foreign%")),
            ("missing version prompt", lambda b: next(item for item in
                b["PublishGitHubRelease"].findall(".//parameters/param")
                if item.get("name") == "release.version").set("spec", "text")),
            ("missing approval", lambda b: remove_feature(b["PublishGitHubRelease"],
                "PublicationApproval")),
            ("foreign approver", lambda b: set_named(
                b["PublishGitHubRelease"].find(".//build-extensions/extension[@id='PublicationApproval']"),
                ".//param", "rules", "value", "user:foreign.reviewer")),
            ("manual self approval", lambda b: set_named(
                b["PublishGitHubRelease"].find(".//build-extensions/extension[@id='PublicationApproval']"),
                ".//param", "manualStartIsApproval", "value", "true")),
            ("wrong branch", lambda b: set_named(b["PublishGitHubRelease"],
                BUILD_OPTIONS, "branchFilter", "value", "+:*")),
            ("parallel publisher", lambda b: set_named(b["PublishGitHubRelease"],
                BUILD_OPTIONS, "maximumNumberOfBuilds", "value", "2")),
            ("personal publisher", lambda b: set_named(b["PublishGitHubRelease"],
                BUILD_OPTIONS, "allowPersonalBuildTriggering", "value", "true")),
            ("personal Prepare", lambda b: set_named(b["PrepareRelease"],
                BUILD_OPTIONS, "allowPersonalBuildTriggering", "value", "true")),
            ("automatic publisher", lambda b: add_trigger(b["PublishGitHubRelease"])),
            ("wrong GitHub App", lambda b: set_named(
                b["PublishGitHubRelease"].find(".//build-extensions/extension[@id='DiscordKitGitHubAppToken']"),
                ".//param", "buildScopedTokensConnection", "value", "ForeignConnection")),
            ("wrong token variable", lambda b: set_named(
                b["PublishGitHubRelease"].find(".//build-extensions/extension[@id='DiscordKitGitHubAppToken']"),
                ".//param", "buildScopedTokenVariableName", "value", "env.WRONG_TOKEN")),
        )
        for name, mutation in mutations:
            with self.subTest(name=name):
                changed = copy.deepcopy(self.builds)
                mutation(changed)
                with self.assertRaises(ValueError):
                    validate_generated(changed, self.prefix)


if __name__ == "__main__":
    unittest.main()
