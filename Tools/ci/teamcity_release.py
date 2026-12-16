# File: Tools/ci/teamcity_release.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Read TeamCity certification and preparation evidence for a DiscordKit release."""

from base64 import b64encode
import hashlib
import json
import os
import re
import shutil
import subprocess
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

import release_compatibility


TEAMCITY_URL = "https://ci.aurum-studios.com"
# Cloudflare's Browser Integrity Check in front of TeamCity blocks urllib's
# default "Python-urllib" User-Agent, so downloads identify themselves.
USER_AGENT = "DiscordKit-Release-Assets/1.0"
CERTIFICATION_ID = "DiscordKit_Certification"
PREPARATION_ID = "DiscordKit_PrepareRelease"
CERTIFICATION_RECEIPT = ".build/teamcity/in/certification/certification.json"
BUILD_NUMBER_PATTERN = r"[1-9][0-9]*"
PROOF_ROOT = ".build/teamcity/in/certification"


def git_bytes(repository, *arguments):
    """Read immutable promoted Git data without relying on the tooling checkout."""
    return subprocess.check_output(["git", "-C", str(repository), *arguments])


def verify_promotion_evidence(repository, receipt, revision):
    """Rederive the certified API proof from the promoted commit and current policy."""
    bundle = repository / PROOF_ROOT / "api-compatibility"
    previous = repository / PROOF_ROOT / "previous-release"
    line = release_compatibility.parse_json(
        git_bytes(repository, "show", f"{revision}:Docs/Release/release-line.json"))
    current_line = release_compatibility.read_json(repository / "Docs/Release/release-line.json")
    if line != current_line:
        raise ValueError("Current shipped release line differs from the certified revision")
    policy_path = "Tools/DiscordKitTools/release-policy.json"
    policy_sha = hashlib.sha256(git_bytes(repository, "show", f"{revision}:{policy_path}")).hexdigest()
    if hashlib.sha256((repository / policy_path).read_bytes()).hexdigest() != policy_sha:
        raise ValueError("Current approved release policy differs from the certified revision")
    tree = git_bytes(repository, "rev-parse", f"{revision}^{{tree}}").decode().strip()
    if (git_bytes(repository, "rev-parse", f"{line['previous']['tag']}^{{commit}}").decode().strip()
            != line["previous"]["revision"]
            or git_bytes(repository, "rev-parse", f"{line['previous']['tag']}^{{tree}}").decode().strip()
            != line["previous"]["tree"]):
        raise ValueError("Current shipped tag identity differs from certified release line")
    fixture = release_compatibility.read_json(bundle / "fixtures.json")
    current_fixture = fixture.get("candidate") if isinstance(fixture, dict) else None
    names = current_fixture.get("sources") if isinstance(current_fixture, dict) else None
    if (not isinstance(names, dict) or not release_compatibility.REQUIRED_FIXTURES.issubset(names)
            or any(not re.fullmatch(r"[A-Za-z][A-Za-z0-9]*", name) for name in names)):
        raise ValueError("Certified consumer fixture inventory differs")
    fixture_hashes = {
        name: hashlib.sha256(git_bytes(
            repository, "show",
            f"{revision}:Tests/Fixtures/ReleaseCompatibility/{name}.swift")).hexdigest()
        for name in names
    }
    prerequisites = receipt["prerequisites"]
    for name in ("MacQualify", "MacBuildPrevious", "MacTestRoot01"):
        if name not in prerequisites:
            raise ValueError("Certification lacks a source API prerequisite")
    observed = release_compatibility.verify_ci_proof(
        line, bundle, previous, revision=revision, tree=tree,
        lock_sha=hashlib.sha256(git_bytes(
            repository, "show", f"{revision}:Package.resolved")).hexdigest(),
        policy_sha=policy_sha,
        fixture_sources_sha=release_compatibility.digest(fixture_hashes),
        test_build_id=prerequisites["MacTestRoot01"],
        previous_build_id=prerequisites["MacBuildPrevious"],
        chain_id=prerequisites["MacQualify"])
    if receipt["apiCompatibility"] != observed:
        raise ValueError("Certification API compatibility proof differs from downloaded artifacts")
    return observed


class RejectRedirects(HTTPRedirectHandler):
    """Avoid forwarding a credential to a redirect target."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        """Reject redirected requests so the original credential stays on its origin."""
        return None


class ArtifactRedirects(HTTPRedirectHandler):
    """Allow HTTPS redirects to TeamCity's artifact storage."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        """Follow only HTTPS redirects. The unredirected auth header stays on TeamCity."""
        if urlsplit(newurl).scheme != "https":
            return None
        return super().redirect_request(req, fp, code, msg, headers, newurl)


class TeamCityCertification:
    """Bind a release job to its exact TeamCity snapshot dependency and coverage receipt."""

    def __init__(self):
        """Read the trusted VCS root and default branch configured for release builds."""
        self.root = os.environ["TEAMCITY_VCS_ROOT_ID"]
        self.branch = os.environ["RELEASE_DEFAULT_BRANCH"]
        if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]*", self.root):
            raise ValueError("Invalid TeamCity VCS root ID")

    def require_current_checkout(self, repository, configuration_id):
        """Require the intended release job and its default-branch tooling checkout."""
        if os.environ.get("TEAMCITY_DEFAULT_BRANCH") != "true":
            raise ValueError("Run the release from the repository's default branch")
        head = subprocess.check_output(
            ["git", "-C", str(repository), "rev-parse", "HEAD"], text=True).strip()
        if (os.environ.get("TEAMCITY_BUILD_TYPE_ID") != configuration_id
                or os.environ.get("DISCORDKIT_VCS_REVISION") != head):
            raise ValueError("Release tooling must use the current TeamCity default-branch checkout")
        if subprocess.check_output(
                ["git", "-C", str(repository), "status", "--porcelain",
                 "--untracked-files=no"]):
            raise ValueError("Release tooling checkout has modified tracked source")

    def current_build_id(self):
        """Read this Prepare job's exact TeamCity identity for its asset manifest."""
        value = os.environ.get("DISCORDKIT_CI_BUILD_ID", "")
        if not re.fullmatch(BUILD_NUMBER_PATTERN, value):
            raise ValueError("Invalid TeamCity Prepare build ID")
        return value

    def promoted(self, repository, configuration_id):
        """Validate the promoted build's chain properties and sealed receipt in this job."""
        self.require_current_checkout(repository, configuration_id)
        build_id = os.environ.get("TEAMCITY_CERTIFICATION_BUILD_ID", "")
        number = os.environ.get("TEAMCITY_CERTIFICATION_BUILD_NUMBER", "")
        revision = os.environ.get("TEAMCITY_CERTIFICATION_REVISION", "")
        if os.environ.get("TEAMCITY_CERTIFICATION_DEFAULT_BRANCH") != "true":
            raise ValueError("Promote a successful default-branch TeamCity Offline certification build")
        if not re.fullmatch(BUILD_NUMBER_PATTERN, build_id):
            raise ValueError("Invalid TeamCity certification build ID")
        if not re.fullmatch(BUILD_NUMBER_PATTERN, number):
            raise ValueError("Invalid TeamCity certification build number")
        if not re.fullmatch(r"[0-9a-f]{40}", revision):
            raise ValueError("Invalid TeamCity certification revision")

        receipt_path = repository / CERTIFICATION_RECEIPT
        if receipt_path.is_symlink() or not receipt_path.is_file():
            raise ValueError("Selected TeamCity certification receipt is missing or linked")
        contents = receipt_path.read_bytes()
        receipt = release_compatibility.parse_json(contents)
        prerequisites = receipt.get("prerequisites")
        doc_digest = receipt.get("documentationArchiveSHA256")
        if (not isinstance(receipt, dict)
                or set(receipt) != {"schemaVersion", "status", "buildId", "revision",
                            "documentationArchiveSHA256", "prerequisites",
                            "apiCompatibility"}
                or receipt.get("schemaVersion") != 2 or receipt.get("status") != "passed"
                or receipt.get("buildId") != build_id or receipt.get("revision") != revision
                or not isinstance(doc_digest, str) or not re.fullmatch(r"[0-9a-f]{64}", doc_digest)
                or not isinstance(prerequisites, dict) or not prerequisites
                or any(not isinstance(item, str) or not re.fullmatch(BUILD_NUMBER_PATTERN, item)
                       or item == build_id for item in prerequisites.values())
                or len(set(prerequisites.values())) != len(prerequisites)
                or not isinstance(receipt.get("apiCompatibility"), dict)):
            raise ValueError("TeamCity certification did not produce complete coverage evidence")
        proof = verify_promotion_evidence(repository, receipt, revision)
        return {
            "provider": "teamcity",
            "id": int(build_id),
            "number": number,
            "buildTypeId": CERTIFICATION_ID,
            "vcsRootId": self.root,
            "branch": self.branch,
            "coverageSHA256": hashlib.sha256(contents).hexdigest(),
            "html_url": f"{TEAMCITY_URL}/build/{build_id}",
            "head_sha": revision,
            "apiCompatibility": proof,
        }

    def preparation_build_id(self):
        """Select the exact completed Prepare dependency before downloading assets."""
        value = os.environ.get("TEAMCITY_PREPARE_BUILD_ID", "")
        if not re.fullmatch(BUILD_NUMBER_PATTERN, value):
            raise ValueError("Invalid TeamCity release preparation build ID")
        return value

    def download_prepared_assets(self, assets):
        """Stream each expected release file from the completed Prepare snapshot dependency.

        Asset paths are derived from the validated release version. TeamCity's temporary
        build credentials provide read access, and a missing asset aborts publication.
        """
        build_id = os.environ.get("TEAMCITY_PREPARE_BUILD_ID", "")
        if not re.fullmatch(BUILD_NUMBER_PATTERN, build_id):
            raise ValueError("Invalid TeamCity release preparation build ID")
        user = os.environ.get("TEAMCITY_ARTIFACT_USER", "")
        password = os.environ.get("TEAMCITY_ARTIFACT_PASSWORD", "")
        if not user or not password:
            raise ValueError("TeamCity build credentials are required to download release assets")
        authorization = b64encode(f"{user}:{password}".encode()).decode("ascii")
        opener = build_opener(ArtifactRedirects())
        source = f"{TEAMCITY_URL}/httpAuth/repository/download/{PREPARATION_ID}/{build_id}:id/release"
        for asset in assets:
            if asset.is_symlink():
                raise ValueError("Selected Prepare asset destination is linked")
            request = Request(f"{source}/{asset.name}", headers={"User-Agent": USER_AGENT})
            request.add_unredirected_header("Authorization", f"Basic {authorization}")
            try:
                with opener.open(request, timeout=60) as response, asset.open("wb") as output:
                    shutil.copyfileobj(response, output)
            except HTTPError as error:
                error.close()
                raise RuntimeError(f"TeamCity preparation build {build_id} could not supply "
                                   f"{asset.name} (HTTP {error.code})") from None
        print(f"Downloaded {len(assets)} release assets from TeamCity preparation build {build_id}")
