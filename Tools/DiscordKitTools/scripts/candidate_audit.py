#!/usr/bin/env python3
# File: Tools/DiscordKitTools/scripts/candidate_audit.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com

"""Fail-closed 2.0.0 candidate coverage and separate local/provider seal validation.

The committed report names a tested source ancestor and hash-bound evidence,
never its own final commit. A post-commit seal supplies that final identity.
Neither an external seal nor a local pass is independent provider attestation.
"""

import ast
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import shlex
import subprocess
import tarfile
import zipfile


# Reviewed T30 inventory is code-pinned independently of report and policy JSON.
# Changing either set requires a reviewed tooling change before candidate sealing.
RUN_ID = "20261214T004410Z"
APPROVED_BASE = "ba8fbca7a5ce75215bca20a478b6f4aba99275de"
FINDING_SET_SHA256 = "000b69abf427d98faecdc2d033aef4f552a5d5b05e218457a9c245b95272e7dc"
TEST_SET_SHA256 = "d3a7e64f7866ca0b9feb7cd8035c56e5bb2b639b336103bcdee8e2b69b201b91"
CHECK_SET_SHA256 = "67c1d9d78fb1adb5e910b584869afe14618b385b5c5c600df40367330b8e3429"
BINDING_MAP_SHA256 = "8c3d8c6c70d4b83c9c42957d983d649773d20dade30072961d23b024eddd959e"
FINDING_COUNT = 77
TEST_COUNT = 135
VALIDATOR_TEST_IDS = frozenset({
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_candidate_hash_api_decision_and_control_cannot_disappear",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_complete_candidate_fixture_and_non_test_receipt",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_correction_ancestry_and_observation_receipt_are_required",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_disjoint_job_inventory_rejects_duplicate_or_omitted_tests",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_missing_or_foreign_external_seal_rejects",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_pending_defect_and_unreviewed_api_baseline_cannot_pass",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_portable_source_archive_requires_actual_evidence_bytes",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_required_test_id_and_row_cannot_be_withheld",
    "Tools/DiscordKitTools/scripts/test_release_check.py::test_schema_one_cannot_claim_2_0_0",
    "Tools/ci/test_teamcity_release_wiring.py::test_generated_release_chain_is_exact",
    "Tools/ci/test_teamcity_release_wiring.py::test_one_field_wiring_mutations_are_rejected",
})
CORRECTION_TABLE = "Docs/Tasks/LOCAL-2/20261214T004410Z/T30-CORRECTIONS.md"
CORRECTION_TABLE_COMPLETE = (
    "Local candidate disposition: complete; exact tested SHA/tree are bound "
    "by the external correction audit receipt."
)
CORRECTION_TESTS = {
    "T30-C01": "Tests/DiscordVoiceTests/VoiceSessionTests.swift::mediaSinkWantsReleasesOneWriteReservation",
    "T30-C02": "Tools/DiscordKitTools/scripts/test_release_check.py::test_complete_candidate_fixture_and_non_test_receipt",
    "T30-C03": "Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/VoiceLifecycleTimingTests.swift::completePopulationsAndCleanup",
    "T30-C04": "Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/HTTPPolicyRunnerTests.swift::mixedWorkloadAndCleanup",
    "T30-C05": "Tools/DiscordKitLoadTests/Tests/DiscordKitLoadTestsTests/LocalPeerShutdownTests.swift::termResistantChildIsStoppedButRejected",
    "T30-C06": "Tools/ci/test_teamcity_release_wiring.py::test_one_field_wiring_mutations_are_rejected",
    "T30-C07": "Tools/DiscordKitTools/scripts/test_release_check.py::test_generated_release_wiring_methods_are_required",
    "T30-C08": None,  # Four typed documentation/inventory/generation/parity check receipts.
    "T30-C09": "Tools/DiscordKitTools/scripts/test_release_check.py::test_default_list_producer_rejects_stale_skip_build",
    "T30-C10": "Tools/DiscordKitTools/scripts/test_release_check.py::test_disjoint_job_inventory_rejects_duplicate_or_omitted_tests",
    "T30-C11": "Tests/DiscordVoiceTests/VoiceSessionTests.swift::pcmPlaybackSurvivesMediaReauthorization",
}
CORRECTION_COMMITS = {
    "T30-C01": ("f6161cd1f05ffbbb4e1bfaa9b1f74bb7b198d0da",),
    "T30-C02": ("f64a6d2b8c68da85e2908b36bd7bdd4258cd87fa",),
    "T30-C03": ("c8622569add3720f4a2d765d0fb35fd835a2e9b7",),
    "T30-C04": ("c8622569add3720f4a2d765d0fb35fd835a2e9b7",),
    "T30-C05": ("c8622569add3720f4a2d765d0fb35fd835a2e9b7",),
    "T30-C06": ("02861b2d8eb37770cd21c0ba2a56554565e2b755",
                "059a117e744d01df078b0b045f199f4e95f2e1a2",
                "a7e6d7939d6dafd6d0a9c3310c2c12665202654e"),
    "T30-C07": ("a91ddbaf160c746b19d7b270e7c01e1702380812",),
    "T30-C08": ("4aceb3d45dfd63db5adfd92010915feb6d291994",),
    "T30-C09": ("bc39928d84ad274168e3ffae2f51ee300e1fd040",),
    "T30-C10": ("9e948a45b68a8328f689a316b6d5af7af8c51753",
                "4efd5818fcd611501e0de3b2a3c3182323624d8d",
                "89e29f8b25a2f34969e912d56a819c96a08e0a51",
                "173addb65ccf64db3de852e3580b1f076e1859f5",
                "19ba758d1564dc55f565886015253449c00269e9"),
    "T30-C11": ("4eea1d79f6765979919c3d59771be0b8086ad461",),
}
CORRECTION_GUIDES = {
    "T30-C01": "Docs/Verification.md",
    "T30-C02": "Docs/Release/README.md",
    "T30-C03": "Tools/DiscordKitLoadTests/README.md",
    "T30-C04": "Tools/DiscordKitLoadTests/README.md",
    "T30-C05": "Tools/DiscordKitLoadTests/README.md",
    "T30-C06": "Docs/CI.md",
    "T30-C07": "Docs/Release/README.md",
    "T30-C08": "Docs/Documentation.md",
    "T30-C09": "Docs/Testing.md",
    "T30-C10": "Docs/Testing.md",
    "T30-C11": "Docs/Testing.md",
}
CORRECTION_NEGATIVE_MARKERS = {
    identifier: test.split("::", 1)[1] for identifier, test in CORRECTION_TESTS.items()
    if test is not None
}
CORRECTION_NEGATIVE_MARKERS["T30-C08"] = "Documentation presence audit"
CORRECTION_NEGATIVE_SOURCES = {
    "T30-C01": "0fb8db1418c6d904bdb3850810e98919576870a1",
    "T30-C02": "0fb8db1418c6d904bdb3850810e98919576870a1",
    "T30-C03": "f6161cd1f05ffbbb4e1bfaa9b1f74bb7b198d0da",
    "T30-C04": "f6161cd1f05ffbbb4e1bfaa9b1f74bb7b198d0da",
    "T30-C05": None,  # Current-source characterized rejection; no clean pre-fix red.
    "T30-C06": None,  # Historical child red used an uncommitted test overlay.
    "T30-C07": None,  # Historical policy red used an uncommitted test overlay.
    "T30-C08": "a91ddbaf160c746b19d7b270e7c01e1702380812",
    "T30-C09": None,  # Current-source characterized producer rejection.
    "T30-C10": "8e38bae5b35a12b036819881cdc06a9024450952",
    "T30-C11": "2a7306a91a027b8334a8f3856d76719a96f82ddb",
}
CORRECTION_NEGATIVE_HASHES = {
    "T30-C01": "5244bb95807ce6364ed7ded60bb01d2a0f365e9767698e201d5327e69c4c2d76",
    "T30-C02": "0c391036ee5f237e15f3105668b72c3aa7ccaf1b0f4e73e3ea2d04ced29e93b6",
    "T30-C03": "ccc702355924b4170ad2cce877a5ca8dbc783d4ac512b9c54541c58ad30b806e",
    "T30-C04": "ccc702355924b4170ad2cce877a5ca8dbc783d4ac512b9c54541c58ad30b806e",
    "T30-C05": None,
    "T30-C06": None,
    "T30-C07": None,
    "T30-C08": "72ca59838354e3f5e7a955f21a8c4a1fdd7bfbf7d817f618fedd9484d3b71f44",
    "T30-C09": None,
    "T30-C10": "6c68c94794ab94c4e4a179cc3cbeb697e344e42fcbbd64746d7ed47afb0e12d3",
    "T30-C11": "ea96de2ac9f0ccea96b48206a95a93e2ffc32aba2dd395a0e4d377ea1b7cc2ff",
}
CORRECTION_SECONDARY_NEGATIVE_HASHES = {
    "T30-C08": "3afc9a7df7d5a717cbbe4feba736e481ef37ee6113ca4428156f1b9b7a356149",
    "T30-C10": "7aef2e4c3ceb66cb2f49b7121e27a66d9a134462ae90a45f9b168aa136cbf691",
    "T30-C11": "f769284be3a4383faa611bfbd2f7b36e5cf1908045171e67099a475413569555",
}
CORRECTION_GENERATED_FILES = (
    "Docs/Generated/ReviewedAPI.md",
    "Docs/Parity/generated-reviewed.md",
)
CORRECTION_DYNAMIC_PATHS = {
    "T30-C08": CORRECTION_GENERATED_FILES,
    "T30-C09": ("Tools/DiscordKitTools/scripts/candidate_audit.py",),
}
CORRECTION_DYNAMIC_BASE = "a91ddbaf160c746b19d7b270e7c01e1702380812"
CHECK_COUNT = 31
ALLOWED_UNVERIFIED = frozenset({"AC-V04"})
ALLOWED_TEST_EXCLUSIONS = (
    ("Tests/DiscordMLSTests/MLSLibDAVESelectionTests.swift::selectsEitherApplicableCandidate",
     "opt-in DISCORDKIT_LIBDAVE_SESSION_ORACLE not provisioned"),
    ("Tests/DiscordMLSTests/MLSNativeDAVEInteropTests.swift::initialCandidateAcceptedByMLSpp",
     "opt-in DISCORDKIT_DAVE_INTEROP_EXECUTABLE not provisioned"),
)
ALLOWED_DIAGNOSTIC_EXCLUSIONS = (
    ("Tools/ci/test_artifact_transfer.py::test_actual_sdk_single_rpc_attempt_classifies_auth_and_service_failure",
     "Install the pinned artifact SDK to execute protocol fault tests"),
    ("Tools/ci/test_artifact_transfer.py::test_actual_sdk_upload_success_preserves_zip_bytes_and_finalize_provenance",
     "Install the pinned artifact SDK to execute protocol success tests"),
    ("Tools/ci/test_linux_ci.py::test_exited_parent_cannot_leave_separate_groups_holding_output",
     "Linux session ownership covers distinct child groups"),
    ("Tools/ci/test_linux_ci.py::test_malformed_session_rows_cannot_claim_an_empty_session",
     "Linux session ownership covers distinct child groups"),
    ("Tools/ci/test_linux_ci.py::test_sigterm_cleans_separate_child_and_grandchild_groups",
     "Linux session ownership covers distinct child groups"),
    ("Tools/ci/test_linux_ci.py::test_success_cleans_separate_groups_without_inherited_output",
     "Linux session ownership covers distinct child groups"),
    ("Tools/ci/test_linux_ci.py::test_timeout_cleans_separate_child_and_grandchild_groups",
     "Linux session ownership covers distinct child groups"),
    ("Tools/ci/test_linux_ci.py::test_unavailable_linux_session_verification_fails_closed",
     "Linux cleanup requires verified session enumeration"),
)
PHASE4_DOC_REVIEW_ID = "phase4-review-P4-D2"
PHASE4_DOC_REVIEW_SHA256 = "f9aa8ef85e14e478596690ab1dd68f37c3f31493bd4de75d734def30ce785955"
NON_TEST_RECEIPTS = (("AC-V03", "candidate-aggregate"),
                     ("AC-V04", "hosted-handoff"),
                     ("P4-D1", "selector-provenance"),
                     ("P4-D2", "phase4-documentation-review"),
                     ("P4-D3", "rendered-docc"))
REQUIRED_LOCAL_PASSES = frozenset({
    "root-build", "root-tests", "tooling", "inventory", "generation",
    "parity", "declaration-docs", "docc", "product-isolation",
    "api-baseline", "examples", "browser", "social-catalog", "local-load",
    "semantic-documentation", "upstream-collection",
})
REQUIRED_CANDIDATE_GATES = (
    ("root-default-build", "build"),
    ("root-default-test", "test"),
    ("root-native-build", "build"),
    ("root-native-list", "list"),
    ("root-native-test", "test"),
)
REQUIRE_STRUCTURED_ROOT = True
REQUIRE_STRUCTURED_SWIFT = True
EXPECTED_ROOT_CASE_MAP_SHA256 = (
    "28e340d867080a1b8b29ac705fa38c25f9d9438d77dbe142925f7b1aaa056359"
)
EXPECTED_SWIFT_CASE_MAP_SHA256 = {
    "Packages/DiscordDSLMacros": "68a0e9f532fbec33b61de2f0f0fd7af5c4d56022541301315c33d7764c7e6a92",
    "Packages/DiscordDSLExtensions": "a167f32c7a2f0648d582b23225dc6dee9edc5293e1003020583b97e693195f22",
    "Tools/DiscordKitTools": "3a6fe1f62dc67a8f71072441759470c5de2f8d8e119ba0b4d917b179dbd3bf22",
    "Tools/DiscordKitLoadTests": "dc8498e0a0426eebabdcba206593e524f9952176dad1cc9c019293c8ba7f19f5",
    "Examples/LoggingApp": "497ae3d8be607c110f288c869aadd4765754f4d8614cb619a0b246c1ec4a2095",
    "Examples/CommandsApp": "444b87687ee20d27eb7879b9df5321e8b8452e73d54ee7ae47f85eda10fcde1e",
    "Examples/DSLCommands": "4796d43ddb3f49b8c2bfa7df024843e9ab0e322064b0f1dd8a4fe2287ff57e5d",
    "Examples/DSLEvents": "f08deba6558e032af102691d89ec6a2890613ee05570e77cf8409f0638d03efe",
    "Examples/DSLBot": "61e3f52e2ee7c215edca93e87b8962eac2cec6717635c9b6ec2dbf7b233ce844",
    "Examples/ActivityHost": "1e38c6e3020612dd10d6dd72df2e267cf1bbb8518bd8cc3903e039ce00e150f5",
}
GATE_COMMANDS = {
    "root-default-build": "swift build --force-resolved-versions --jobs 2",
    "root-default-test": "swift test --force-resolved-versions --jobs 2 --no-parallel",
    "root-native-build": "swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests",
    "root-native-list": "swift test list --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build",
    "root-native-test": "swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --no-parallel",
}
DEFAULT_LIST_COMMAND = "swift test list --force-resolved-versions --jobs 2"
NEGATIVE_MATRIX_COMMAND = (
    "python3 Tools/DiscordKitTools/scripts/release_check.py negative-matrix "
    "--repository . --report Docs/Release/release-2.0.0-report.json"
)
FINAL_DOC_CHECKS = ("t26-api", "t27-documentation", "cold-docc", "links")
RELIABILITY_ARMS = ("bucketAndRemaining", "bucketOnly", "remainingOnly",
                    "noHeaders", "stableBotRepeated", "stableBotDistinct",
                    "continuation", "aliasMigration", "hotPartition",
                    "mixedShards")
RELIABILITY_ARM_SENDS = dict(zip(RELIABILITY_ARMS,
                                 (1, 1, 1, 1, 2, 2, 3, 2, 2, 1)))
RELIABILITY_FAULTS = ("storageHold", "handlerHold", "rate429",
                      "ambiguousWrite", "missedACK", "reconnect",
                      "quiescence", "renewedProbe")
RELIABILITY_FAULT_SENDS = dict(zip(RELIABILITY_FAULTS,
                                   (1, 1, 3, 2, 1, 1, 1, 1)))
RELIABILITY_FAULT_TERMINALS = {
    "storageHold": (1, 1, 1, 0, 0, None),
    "handlerHold": (1, 1, 1, 0, 0, None),
    "rate429": (0, 2, 1, 1, 0, "completeHTTP429"),
    "ambiguousWrite": (0, 2, 1, 0, 1, "unknownMutationOutcome"),
    "missedACK": (1, 1, 1, 0, 0, None),
    "reconnect": (1, 1, 1, 0, 0, None),
    "quiescence": (0, 1, 1, 0, 0, None),
    "renewedProbe": (0, 1, 1, 0, 0, None),
}
RELIABILITY_VERIFIER_SHA256 = "75ef7775beb6cf4ef6b2dec84cdce3600aebc3a5962079df8a12d9c627e8cc8e"


def require(condition, reason):
    """Reject one absent or contradictory candidate invariant with a fixed category."""
    if not condition:
        raise ValueError(reason)


def hex_field(value, width, reason):
    """Require one lowercase fixed-width Git object or SHA-256 digest."""
    require(isinstance(value, str) and re.fullmatch("[0-9a-f]{" + str(width) + "}", value), reason)
    return value


def unique_strings(values, reason, *, maximum=10_000):
    """Require a bounded array of nonempty, distinct strings."""
    require(isinstance(values, list) and len(values) <= maximum and
            all(isinstance(item, str) and item for item in values) and
            len(values) == len(set(values)), reason)
    return set(values)


def read_json(path):
    """Read one UTF-8 JSON object without accepting duplicate keys."""
    def unique(pairs):
        """Reject a duplicate JSON key instead of silently keeping its last value."""
        result = {}
        for key, value in pairs:
            require(key not in result, "candidateDuplicateJSON")
            result[key] = value
        return result
    path = Path(path)
    require(path.stat().st_size <= 4_194_304, "candidateEvidenceSize")
    return json.loads(path.read_text(), object_pairs_hook=unique)


def safe_file(root, relative, reason):
    """Resolve one existing relative file without traversal or symlink escape."""
    require(isinstance(relative, str) and relative and not Path(relative).is_absolute() and
            ".." not in Path(relative).parts, reason)
    root = Path(root).resolve()
    path = (root / relative).resolve()
    require(path.is_relative_to(root) and path.is_file(), reason)
    return path


def digest(path):
    """Hash exact file bytes without trusting a report-side digest claim."""
    checksum = hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1_048_576), b""):
            checksum.update(chunk)
    return checksum.hexdigest()


def evidence_file(root, item, reason):
    """Verify one in-repository evidence path and exact lowercase SHA-256."""
    require(isinstance(item, dict), reason)
    path = safe_file(root, item.get("path"), reason)
    hex_field(item.get("sha256"), 64, reason)
    require(digest(path) == item["sha256"], reason)
    return path


def policy_block(policy):
    """Load the independent required finding/test sets and non-test receipt kinds."""
    block = policy.get("candidateAudit")
    require(isinstance(block, dict) and block.get("releaseVersion") == "2.0.0", "candidatePolicy")
    require(block.get("runID") == RUN_ID, "candidatePolicy")
    require(block.get("approvedBase") == APPROVED_BASE,
            "candidatePolicyPinned")
    checks = unique_strings(policy.get("requiredCheckIDs"), "candidatePolicy")
    require(len(checks) == CHECK_COUNT and
            hashlib.sha256("\n".join(sorted(checks)).encode()).hexdigest() ==
                CHECK_SET_SHA256, "candidatePolicyPinned")
    findings = unique_strings(block.get("requiredFindingIDs"), "candidatePolicy")
    tests = unique_strings(block.get("requiredTestIDs"), "candidatePolicy")
    require(len(findings) == FINDING_COUNT and len(tests) == TEST_COUNT and
            hashlib.sha256("\n".join(sorted(findings)).encode()).hexdigest() ==
                FINDING_SET_SHA256 and
            hashlib.sha256("\n".join(sorted(tests)).encode()).hexdigest() ==
                TEST_SET_SHA256, "candidatePolicyPinned")
    require(findings and tests and all(test.count("::") == 1 and
            not test.startswith("::") and not test.endswith("::") for test in tests),
            "candidatePolicy")
    non_test = block.get("nonTestReceiptTypes", {})
    require(isinstance(non_test, dict) and
            tuple(sorted(non_test.items())) == NON_TEST_RECEIPTS,
            "candidatePolicyPinned")
    bindings = block.get("findingTestBindings")
    require(isinstance(bindings, dict) and
            set(bindings) == findings.difference(non_test) and
            all(unique_strings(names, "candidatePolicy") and
                set(names).issubset(tests) for names in bindings.values()) and
            hashlib.sha256(json.dumps(bindings, sort_keys=True,
                                      separators=(",", ":")).encode()).hexdigest() ==
                BINDING_MAP_SHA256, "candidatePolicyPinned")
    allowed = unique_strings(block.get("allowedUnverifiedFindingIDs", []), "candidatePolicy")
    skipped = block.get("allowedTestExclusions")
    require(isinstance(skipped, dict) and
            tuple(sorted(skipped.items())) == ALLOWED_TEST_EXCLUSIONS and
            allowed == ALLOWED_UNVERIFIED,
            "candidatePolicyPinned")
    diagnostic_skips = block.get("allowedDiagnosticTestExclusions")
    require(isinstance(diagnostic_skips, dict) and
            tuple(sorted(diagnostic_skips.items())) ==
                ALLOWED_DIAGNOSTIC_EXCLUSIONS and
            set(diagnostic_skips).isdisjoint(tests),
            "candidatePolicyPinned")
    validator_tests = unique_strings(block.get("requiredValidatorTestIDs"),
                                     "candidatePolicy")
    mapped = {name for names in bindings.values() for name in names}
    require(validator_tests == VALIDATOR_TEST_IDS and
            validator_tests.isdisjoint(mapped) and
            mapped.union(validator_tests) == tests,
            "candidatePolicyPinned")
    corrections = unique_strings(block.get("requiredLocalCorrectionIDs", []),
                                 "candidatePolicy")
    require(corrections == set(CORRECTION_TESTS) == set(CORRECTION_COMMITS) ==
            set(CORRECTION_GUIDES) == set(CORRECTION_NEGATIVE_SOURCES) ==
            set(CORRECTION_NEGATIVE_HASHES) == set(CORRECTION_NEGATIVE_MARKERS) and
            set(CORRECTION_SECONDARY_NEGATIVE_HASHES) ==
                ({"T30-C08", "T30-C10", "T30-C11"}.intersection(CORRECTION_TESTS)),
            "candidatePolicyPinned")
    gates = block.get("requiredCandidateGateJobs")
    require(isinstance(gates, dict) and
            tuple(sorted(gates.items())) == REQUIRED_CANDIDATE_GATES,
            "candidatePolicyPinned")
    return block


def policy_digest(policy):
    """Hash the exact parsed policy content independent of JSON whitespace."""
    return hashlib.sha256(json.dumps(policy, sort_keys=True, separators=(",", ":")
                   ).encode()).hexdigest()


def validate_local_checks(checks):
    """Prevent an all-unverified schema-2 record from qualifying locally."""
    require(all(checks.get(identifier, {}).get("status") == "passed" for
                identifier in REQUIRED_LOCAL_PASSES), "candidateLocalGate")


def receipt_ids(values, reason):
    """Bound named external receipt references without accepting pending placeholders."""
    ids = unique_strings(values, reason, maximum=512)
    require(ids and all(re.fullmatch("[A-Za-z0-9][A-Za-z0-9._-]{0,127}", value)
                        for value in ids), reason)
    return ids


def swift_declarations(source):
    """Remove nested comments and quoted text before locating Swift test attributes."""
    output, index, length = [], 0, len(source)
    while index < length:
        if source.startswith("//", index):
            end = source.find("\n", index)
            end = length if end < 0 else end
            output.extend(" " * (end - index))
            index = end
        elif source.startswith("/*", index):
            depth = 1
            output.extend("  ")
            index += 2
            while index < length and depth:
                if source.startswith("/*", index):
                    depth += 1
                    output.extend("  ")
                    index += 2
                elif source.startswith("*/", index):
                    depth -= 1
                    output.extend("  ")
                    index += 2
                else:
                    output.append("\n" if source[index] == "\n" else " ")
                    index += 1
            require(depth == 0, "candidateTestInventory")
        elif source[index] == '"':
            quote = '"""' if source.startswith('"""', index) else '"'
            output.extend(" " * len(quote))
            index += len(quote)
            while index < length:
                if source[index] == "\\":
                    output.extend("  ")
                    index += 2
                elif source.startswith(quote, index):
                    output.extend(" " * len(quote))
                    index += len(quote)
                    break
                else:
                    output.append("\n" if source[index] == "\n" else " ")
                    index += 1
        else:
            output.append(source[index])
            index += 1
    return "".join(output)


def declared_test_method(path, method):
    """Reject helpers and comments masquerading as an actual test declaration."""
    source = Path(path).read_text()
    if path.suffix == ".swift":
        code = swift_declarations(source)
        pattern = re.compile(r"\bfunc\s+" + re.escape(method) + r"\s*\(")
        for match in pattern.finditer(code):
            previous = list(re.finditer(r"\bfunc\b", code[:match.start()]))
            start = previous[-1].end() if previous else 0
            if "@Test" in code[start:match.start()]:
                return True
        return False
    if path.suffix == ".py":
        module = ast.parse(source)
        return any(isinstance(node, ast.ClassDef) and
                   any(isinstance(base, ast.Attribute) and base.attr == "TestCase" or
                       isinstance(base, ast.Name) and base.id == "TestCase"
                       for base in node.bases) and
                   any(isinstance(child, ast.FunctionDef) and child.name == method
                       for child in node.body) for node in module.body)
    if path.suffix in {".js", ".mjs", ".cjs"}:
        code = re.sub(r"/\*.*?\*/|//[^\n]*", "", source, flags=re.DOTALL)
        return bool(re.search(r"\btest\s*\(\s*['\"]" + re.escape(method) +
                              r"['\"]", code))
    return False


def checked_negative_control(row, tested, status):
    """Validate one finding's ledger rejection or explicit unavailable control."""
    control = row.get("negativeControl")
    require(isinstance(control, dict), "candidateNegativeControl")
    if status == "unverified" and control.get("disposition") == "explicit_unavailable":
        require(isinstance(control.get("reason"), str) and
                control["reason"].strip() and
                control.get("receiptIDs") == [], "candidateNegativeControl")
        return None
    require(control.get("disposition") in
            {"observed_ledger_rejection", "observed_characterization"},
            "candidateNegativeControl")
    control_ids = receipt_ids(control.get("receiptIDs"),
                              "candidateNegativeControl")
    require(len(control_ids) == 1 and
            isinstance(control.get("witnessID"), str) and
            control["witnessID"].strip() and
            control.get("findingID") == row["id"] and
            control.get("mutationID") == row["id"] + ":withhold-negative-control" and
            control.get("testedCommit") == tested and
            control.get("expectedRejection") == "candidateNegativeControl" and
            control.get("observedOutcome") ==
                ("rejected" if control["disposition"] ==
                 "observed_ledger_rejection" else "characterized"),
            "candidateNegativeControl")
    return (next(iter(control_ids)), control)


def checked_non_test_verification(identifier, verification, block):
    """Bind non-test findings to their reviewed receipt type and exact historic proof."""
    require(block.get("nonTestReceiptTypes", {}).get(identifier) ==
            verification.get("receiptType"), "candidateNonTest")
    if identifier == "P4-D2":
        require(verification.get("receiptIDs") == [PHASE4_DOC_REVIEW_ID],
                "candidateNonTest")


def validate_phase4_documentation_receipt(receipt):
    """Accept only the byte-exact independent Phase 4 review that resolved P4-D2."""
    require(digest(receipt) == PHASE4_DOC_REVIEW_SHA256, "candidateNonTest")


def negative_matrix(rows, tested, run_id):
    """Execute each one-row withheld-control mutation against the same validator."""
    results = []
    for original in rows:
        mutated = copy.deepcopy(original)
        control = mutated.get("negativeControl")
        require(isinstance(control, dict), "candidateNegativeMatrix")
        if control.get("disposition") == "explicit_unavailable":
            mutated.pop("negativeControl")
        else:
            control["receiptIDs"] = []
        try:
            checked_negative_control(mutated, tested, mutated["status"])
        except ValueError as error:
            require(str(error) == "candidateNegativeControl",
                    "candidateNegativeMatrix")
        else:
            raise ValueError("candidateNegativeMatrix")
        results.append({"findingID": original["id"],
                        "mutationID": original["id"] +
                            ":withhold-negative-control",
                        "expectedRejection": "candidateNegativeControl",
                        "observedRejection": "candidateNegativeControl"})
    return {"schemaVersion": 1, "runID": run_id,
            "testedCommit": tested,
            "results": sorted(results, key=lambda item: item["findingID"])}


def validate_structure(repository, report, policy):
    """Validate each local finding, observed control and required test before sealing."""
    block = policy_block(policy)
    audit = report.get("candidateAudit")
    require(isinstance(audit, dict), "candidateAudit")
    require(audit.get("runID") == block["runID"] and
            audit.get("approvedBase") == block["approvedBase"] and
            audit.get("sealKind") == "external", "candidateIdentity")
    tested = hex_field(audit.get("testedProductCommit"), 40, "candidateIdentity")
    tree = hex_field(audit.get("testedProductTree"), 40, "candidateIdentity")
    require(isinstance(audit.get("reportPath"), str) and audit["reportPath"],
            "candidateIdentity")

    api = audit.get("apiDecision")
    require(isinstance(api, dict), "candidateAPI")
    require(api.get("candidateCommit") == tested, "candidateIdentity")
    require(api.get("requiredIncrement") == "major" and
            isinstance(api.get("baselineTag"), str) and api["baselineTag"], "candidateAPI")
    line = read_json(evidence_file(repository, api.get("line"), "candidateAPI"))
    require(isinstance(line, dict) and
            line.get("candidate", {}).get("stableBase") == "2.0.0" and
            line.get("migration", {}).get("requiredIncrement") == "major" and
            line.get("previous", {}).get("tag") == api["baselineTag"], "candidateAPI")
    review = read_json(evidence_file(repository, api.get("review"), "candidateAPI"))
    require(isinstance(review, dict) and review.get("schemaVersion") == 1 and
            review.get("testedProductCommit") == tested and
            review.get("releaseVersion") == "2.0.0" and
            review.get("lineSHA256") == api["line"]["sha256"] and
            review.get("scope") == "local_swift_6_4_2" and
            review.get("baseline", {}).get("status") == "local_anchor_only" and
            review.get("baseline", {}).get("tag") == api["baselineTag"] and
            review.get("baseline", {}).get("revision") ==
                line.get("previous", {}).get("revision") and
            review.get("toolchain") == line.get("toolchain") and
            "Swift version 6.4.2" in review["toolchain"].get("compiler", "") and
            isinstance(review["toolchain"].get("sdk"), str) and
            isinstance(review["toolchain"].get("target"), str) and
            review.get("hostedSwift641", {}).get("status") ==
                "unverified", "candidateAPI")
    hosted = review["hostedSwift641"]
    require(hosted.get("exclusion") == "hosted-swift-6.4.1-api" and
            hosted["exclusion"] in report.get("globalExclusions", []) and
            not any(claim.get("id") == "hosted-swift-6.4.1-api" for claim in
                    report.get("claims", [])), "candidateAPI")
    receipts = receipt_ids([api.get("receiptID")], "candidateAPI")
    api_receipt_id = next(iter(receipts))
    check_receipts, check_paths = {}, set()
    for check in report.get("checks", []):
        if check["status"] != "passed":
            continue
        bound = []
        for reference in check["evidence"]:
            if set(reference) == {"receiptID"}:
                receipt = next(iter(receipt_ids(
                    [reference["receiptID"]], "candidateCheckEvidence")))
                require(receipt not in check_receipts,
                        "candidateCheckEvidence")
                check_receipts[receipt] = check["id"]
                receipts.add(receipt)
                bound.append(receipt)
            else:
                check_paths.add(reference["path"])
        require(bound, "candidateCheckEvidence")

    ledger = read_json(evidence_file(repository, audit.get("coverageLedger"),
                                     "candidateLedger"))
    require(isinstance(ledger, dict) and ledger.get("schemaVersion") == 1 and
            ledger.get("runID") == block["runID"] and
            ledger.get("testedProductCommit") == tested, "candidateLedger")
    rows = ledger.get("findings")
    require(isinstance(rows, list) and all(isinstance(row, dict) for row in rows),
            "candidateFindings")
    ids = [row.get("id") for row in rows]
    require(len(ids) == len(set(ids)) and
            set(ids) == set(block["requiredFindingIDs"]), "candidateFindings")
    aggregate_id = receipt_ids([audit.get("aggregateMutationReceiptID")],
                               "candidateNegativeMatrix")
    receipts.update(aggregate_id)
    correction_id = None
    if CORRECTION_TESTS:
        correction_id = next(iter(receipt_ids(
            [audit.get("correctionAuditReceiptID")], "candidateCorrections")))
        receipts.add(correction_id)

    inventory = read_json(evidence_file(repository, audit.get("testInventory"),
                                        "candidateTestInventory"))
    require(isinstance(inventory, dict) and inventory.get("schemaVersion") == 1 and
            inventory.get("testedProductCommit") == tested, "candidateTestInventory")
    discovered = unique_strings(inventory.get("discoveredTestIDs"), "candidateTestInventory")
    passed = unique_strings(inventory.get("passedTestIDs"), "candidateTestInventory")
    excluded = unique_strings(inventory.get("excludedTestIDs"), "candidateTestInventory")
    exclusion_reasons = inventory.get("exclusionReasons")
    allowed_exclusions = {**block["allowedTestExclusions"],
                          **block["allowedDiagnosticTestExclusions"]}
    require(isinstance(exclusion_reasons, dict) and
            exclusion_reasons == allowed_exclusions and
            set(exclusion_reasons) == excluded,
            "candidateTestInventory")
    required_tests = set(block["requiredTestIDs"])
    for test in required_tests:
        path, name = test.split("::", 1)
        source = safe_file(repository, path, "candidateTestInventory")
        require(declared_test_method(source, name), "candidateTestInventory")
    require(required_tests.issubset(discovered) and passed.issubset(discovered) and
            excluded.issubset(discovered) and not passed.intersection(excluded) and
            required_tests.issubset(passed.union(excluded)) and
            required_tests.intersection(excluded) ==
                set(block["allowedTestExclusions"]) and
            excluded.difference(required_tests) ==
                set(block["allowedDiagnosticTestExclusions"]) and
            excluded.issubset(set(report.get("globalExclusions", []))),
            "candidateTestInventory")
    jobs = inventory.get("jobs")
    require(isinstance(jobs, list) and jobs and len(jobs) <= 128 and
            all(isinstance(job, dict) for job in jobs), "candidateTestInventory")
    job_ids, assigned, assigned_passed, assigned_skipped = (
        set(), set(), set(), set())
    job_receipts = {}
    for job in jobs:
        name = job.get("id")
        require(isinstance(name, str) and name and name not in job_ids and
                job.get("status") == "passed", "candidateTestInventory")
        job_ids.add(name)
        selected = unique_strings(job.get("selectedTestIDs"),
                                  "candidateTestInventory")
        successful = unique_strings(job.get("passedTestIDs"),
                                    "candidateTestInventory")
        skipped = unique_strings(job.get("skippedTestIDs"),
                                 "candidateTestInventory")
        reasons = job.get("skipReasons")
        require(selected and successful and
                successful.isdisjoint(skipped) and
                selected == successful.union(skipped) and
                isinstance(reasons, dict) and
                reasons == {test: exclusion_reasons[test] for test in skipped} and
                not selected.intersection(assigned),
                "candidateTestInventory")
        assigned.update(selected)
        assigned_passed.update(successful)
        assigned_skipped.update(skipped)
        receipt = receipt_ids([job.get("receiptID")], "candidateTestInventory")
        receipts.update(receipt)
        receipt_id = next(iter(receipt))
        require(receipt_id not in job_receipts, "candidateTestInventory")
        job_receipts[receipt_id] = job
    require(assigned == discovered and assigned_passed == passed and
            assigned_skipped == excluded, "candidateTestInventory")
    if REQUIRE_STRUCTURED_SWIFT:
        for job in jobs:
            swift = [test for test in job["selectedTestIDs"] if
                     test.split("::", 1)[0].endswith(".swift")]
            if swift:
                require(len(swift) == len(job["selectedTestIDs"]) and
                        job.get("runner") in {"swift-structured-gate",
                                              "swift-structured-job"},
                        "candidateTestInventory")
    if REQUIRE_STRUCTURED_ROOT:
        root_methods = {test for test in discovered if test.startswith("Tests/")}
        structured = [job for job in jobs if job.get("runner") ==
                      "swift-structured-gate"]
        require(len(structured) == 1 and
                structured[0]["id"] == "root-native" and
                set(structured[0]["selectedTestIDs"]) == root_methods and
                set(structured[0]["skippedTestIDs"]) ==
                    root_methods.intersection(excluded),
                "candidateTestInventory")
    receipts.update(receipt_ids(inventory.get("receiptIDs"), "candidateTestInventory"))
    gate_jobs = inventory.get("candidateGateJobs")
    require(isinstance(gate_jobs, list) and len(gate_jobs) ==
            len(REQUIRED_CANDIDATE_GATES) and
            all(isinstance(gate, dict) for gate in gate_jobs),
            "candidateNativeGate")
    gate_by_id, gate_receipts = {}, {}
    for gate in gate_jobs:
        identifier = gate.get("id")
        kind = gate.get("kind")
        require(identifier not in gate_by_id and
                block["requiredCandidateGateJobs"].get(identifier) == kind,
                "candidateNativeGate")
        gate_by_id[identifier] = gate
        selected = unique_strings(gate.get("testIDs", []), "candidateNativeGate")
        require((not selected if kind == "build" else
                 bool(selected) and selected.issubset(passed.union(excluded))),
                "candidateNativeGate")
        receipt = receipt_ids([gate.get("receiptID")], "candidateNativeGate")
        receipt_id = next(iter(receipt))
        require(receipt_id not in gate_receipts and
                receipt_id not in job_receipts, "candidateNativeGate")
        gate_receipts[receipt_id] = gate
        receipts.add(receipt_id)
    require(set(gate_by_id) == set(block["requiredCandidateGateJobs"]) and
            set(gate_by_id["root-native-list"]["testIDs"]) ==
                set(gate_by_id["root-native-test"]["testIDs"]),
            "candidateNativeGate")
    root_methods = {test for test in discovered if test.startswith("Tests/")}
    require(set(block["allowedTestExclusions"]).issubset(root_methods) and
            all(set(gate_by_id[identifier]["testIDs"]) == root_methods
                for identifier in ("root-default-test", "root-native-list",
                                   "root-native-test")),
            "candidateNativeGate")
    scratch = {gate_by_id[identifier].get("scratchPath") for identifier in
               ("root-native-build", "root-native-list", "root-native-test")}
    require(len(scratch) == 1 and isinstance(next(iter(scratch)), str) and
            Path(next(iter(scratch))).is_absolute() and
            next(iter(scratch)).endswith("/scratch/native-root"),
            "candidateNativeGate")

    bound_tests, unverified, corrective_commits, controls = set(), [], set(), {}
    documentation_paths = set()
    correction_row = None
    for row in rows:
        identifier = row["id"]
        if identifier == "AC-V03":
            correction_row = row
        status = row.get("status")
        require(status in {"passed", "unverified"} and
                (status == "passed" or identifier in
                 block.get("allowedUnverifiedFindingIDs", [])), "candidateFindingStatus")
        expected_resolution = ({"resolved", "characterized_nondefect"}
                               if status == "passed" and
                               identifier.startswith("AC-V") else
                               {"resolved"} if status == "passed" else
                               {"pending_external"})
        require(row.get("resolutionStatus") in expected_resolution and
                row.get("pendingLocalDefect") is False,
                "candidateFindingStatus")
        require(row.get("testedCommit") == tested and
                not row.get("missingFields"), "candidateIdentity")
        verification = row.get("verification")
        require(isinstance(verification, dict), "candidateVerification")
        kind = verification.get("kind")
        verification_receipts = receipt_ids(verification.get("receiptIDs"),
                                            "candidateVerification")
        row_excluded = set()
        if kind == "test":
            names = unique_strings(verification.get("testIDs"), "candidateVerification")
            require(names == set(block["findingTestBindings"].get(identifier, [])) and
                    names.issubset(passed.union(excluded)) and
                    (status != "passed" or bool(names.intersection(passed))),
                    "candidateVerification")
            require(verification_receipts and all(
                receipt in job_receipts and
                names.intersection(job_receipts[receipt]["selectedTestIDs"])
                for receipt in verification_receipts) and
                names.issubset(set().union(*(
                    set(job_receipts[receipt]["selectedTestIDs"])
                    for receipt in verification_receipts))),
                "candidateVerification")
            row_excluded = names.intersection(excluded)
            bound_tests.update(names)
        elif kind == "non_test":
            checked_non_test_verification(identifier, verification, block)
        else:
            raise ValueError("candidateVerification")
        receipts.update(verification_receipts)

        checked = checked_negative_control(row, tested, status)
        if checked is not None:
            control_id, control = checked
            receipts.add(control_id)
            require(control_id not in controls, "candidateNegativeControl")
            controls[control_id] = control
        disposition = row.get("correctiveDisposition")
        commits = row.get("correctiveCommits")
        require(disposition in {"committed", "characterized_no_change"} and
                isinstance(commits, list), "candidateCorrectiveCommit")
        if disposition == "committed":
            require(row.get("resolutionStatus") == "resolved" and
                    commits and all(isinstance(value, str) and
                    re.fullmatch("[0-9a-f]{40}", value) for value in commits),
                    "candidateCorrectiveCommit")
            corrective_commits.update(commits)
        else:
            require((status == "unverified" or
                     row.get("resolutionStatus") == "characterized_nondefect") and
                    not commits and
                    isinstance(row.get("noChangeReason"), str) and
                    row["noChangeReason"].strip(), "candidateCorrectiveCommit")
        guides = row.get("documentation")
        require(isinstance(guides, list) and guides and
                all(isinstance(value, str) and value for value in guides),
                "candidateDocumentation")
        for guide in guides:
            safe_file(repository, guide, "candidateDocumentation")
            documentation_paths.add(guide)
        limits = row.get("exclusions")
        require(isinstance(limits, dict) and
                limits.get("disposition") in {"explicit_none", "listed"} and
                isinstance(limits.get("claims"), list), "candidateExclusions")
        claims = limits["claims"]
        if limits["disposition"] == "explicit_none":
            require(not claims, "candidateExclusions")
        else:
            require(claims and all(isinstance(value, str) and value for value in claims) and
                    isinstance(limits.get("reason"), str) and limits["reason"].strip(),
                    "candidateExclusions")
        if status == "unverified":
            require(limits["disposition"] == "listed" and identifier in claims,
                    "candidateExclusions")
            unverified.append(identifier)
        if row_excluded:
            require(limits["disposition"] == "listed" and
                    row_excluded.issubset(claims), "candidateExclusions")
    require(bound_tests == required_tests.difference(VALIDATOR_TEST_IDS),
            "candidateTestBindings")
    if CORRECTION_TESTS:
        require(correction_row is not None and
                CORRECTION_TABLE in correction_row.get("documentation", []) and
                set(CORRECTION_GUIDES.values()).issubset(
                    correction_row.get("documentation", [])) and
                correction_id in correction_row.get("verification", {}).get(
                    "receiptIDs", []), "candidateCorrections")
    require(not set(unverified).intersection(claim.get("id") for claim in
                report.get("claims", [])), "candidateExclusions")
    return {"findings": len(rows), "requiredTests": len(required_tests),
            "passedTests": len(required_tests.intersection(passed)),
            "excludedTests": sorted(excluded),
            "exclusionReasons": exclusion_reasons,
            "validatorTests": len(VALIDATOR_TEST_IDS),
            "unverifiedFindings": sorted(unverified),
            "receiptIDs": sorted(receipts),
            "correctiveCommits": sorted(corrective_commits),
            "negativeControls": controls,
            "aggregateMutationReceiptID": next(iter(aggregate_id)),
            "negativeMatrix": negative_matrix(rows, tested, block["runID"]),
            "jobReceipts": job_receipts,
            "passedTestIDs": sorted(passed),
            "correctionAuditReceiptID": correction_id,
            "correctionCommits": correction_row.get("correctiveCommits", []) if correction_row else [],
            "gateReceipts": gate_receipts,
            "documentationPaths": sorted(documentation_paths),
            "testedProductCommit": tested, "testedProductTree": tree,
            "ledgerSHA256": audit["coverageLedger"]["sha256"],
            "testInventorySHA256": audit["testInventory"]["sha256"],
            "apiLineSHA256": api["line"]["sha256"],
            "apiReviewSHA256": api["review"]["sha256"],
            "apiReceiptID": api_receipt_id,
            "checkReceipts": check_receipts,
            "checkPaths": sorted(check_paths),
            "apiReceiptExpected": {"testedCommit": tested,
                                   "baselineTag": api["baselineTag"],
                                   "previousRevision": line["previous"]["revision"],
                                   "toolchain": line["toolchain"]},
            "policySHA256": policy_digest(policy)}


def git_value(repository, *arguments):
    """Read one bounded local Git identity without a shell or network."""
    try:
        result = subprocess.run(["git", "-C", str(repository), *arguments],
                                capture_output=True, text=True, check=True, timeout=10)
    except (OSError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        raise ValueError("candidateSealIdentity") from error
    require(len(result.stdout.encode("utf-8")) <= 1_048_576,
            "candidateSealIdentity")
    return result.stdout.strip()


def external_file(root, item, reason):
    """Verify a portable sidecar artifact beneath the selected evidence root."""
    require(isinstance(item, dict), reason)
    path = safe_file(root, item.get("path"), reason)
    expected = hex_field(item.get("sha256"), 64, reason)
    size = item.get("bytes")
    require(isinstance(size, int) and not isinstance(size, bool) and
            0 <= size <= 1_073_741_824 and path.stat().st_size == size and
            digest(path) == expected, reason)
    return path


def tracked_blob(repository, candidate, relative):
    """Require on-disk regular evidence bytes to equal one tracked HEAD blob."""
    path = safe_file(repository, relative, "candidateSealTrackedEvidence")
    require(not (Path(repository) / relative).is_symlink(),
            "candidateSealTrackedEvidence")
    entry = git_value(repository, "ls-tree", candidate, "--", relative)
    match = re.fullmatch(r"(100644|100755) blob ([0-9a-f]{40})\t" +
                         re.escape(relative), entry)
    require(match is not None and
            git_value(repository, "hash-object", "--", relative) ==
                match.group(2) and path.is_file(),
            "candidateSealTrackedEvidence")
    return path


def validate_local_git_seal(repository, seal, structure, evidence_root=None):
    """Bind HEAD to tested ancestry and exact reviewed documentation paths."""
    candidate = hex_field(seal.get("candidateCommit"), 40, "candidateSealIdentity")
    tree = hex_field(seal.get("candidateTree"), 40, "candidateSealIdentity")
    require(git_value(repository, "rev-parse", "HEAD") == candidate and
            git_value(repository, "rev-parse", "HEAD^{tree}") == tree and
            git_value(repository, "rev-parse",
                      structure["testedProductCommit"] + "^{tree}") ==
                structure["testedProductTree"] and
            not git_value(repository, "status", "--porcelain", "--untracked-files=all"),
            "candidateSealIdentity")
    core = [seal[key] for key in ("reportPath", "ledgerPath",
                                 "testInventoryPath", "apiLinePath",
                                 "apiReviewPath")]
    require(core[0] == "Docs/Release/release-2.0.0-report.json" and
            core[1].startswith("Docs/Tasks/LOCAL-2/") and
            core[1].endswith(".json") and
            core[2] == "Docs/Release/test-inventory.json" and
            core[3] == "Docs/Release/release-line.json" and
            core[4].startswith("Docs/Release/api-decision") and
            core[4].endswith(".json"), "candidateSealTrackedEvidence")
    for relative in set(core + structure["documentationPaths"] +
                        structure["checkPaths"] +
                        ["Tools/DiscordKitTools/release-policy.json",
                         "Tools/ci/test_results.py"]):
        tracked_blob(repository, candidate, relative)
    canonical_policy = read_json(tracked_blob(
        repository, candidate, "Tools/DiscordKitTools/release-policy.json"))
    require(policy_digest(canonical_policy) == structure["policySHA256"],
            "candidateSealPolicy")
    ancestors = ([seal["approvedBase"], structure["testedProductCommit"]] +
                 structure["correctiveCommits"])
    for ancestor in ancestors:
        try:
            require(git_value(repository, "cat-file", "-t", ancestor) == "commit",
                    "candidateSealAncestry")
            subprocess.run(["git", "-C", str(repository), "merge-base", "--is-ancestor",
                            ancestor, structure["testedProductCommit"]],
                           capture_output=True, check=True, timeout=10)
        except (ValueError, OSError, subprocess.CalledProcessError,
                subprocess.TimeoutExpired) as error:
            raise ValueError("candidateSealAncestry") from error
    try:
        subprocess.run(["git", "-C", str(repository), "merge-base", "--is-ancestor",
                        structure["testedProductCommit"], candidate],
                       capture_output=True, check=True, timeout=10)
    except (OSError, subprocess.CalledProcessError, subprocess.TimeoutExpired) as error:
        raise ValueError("candidateSealAncestry") from error
    changed = git_value(repository, "diff", "--name-only",
                        structure["testedProductCommit"], candidate).splitlines()
    manifest = seal.get("documentationDiff")
    require(changed and isinstance(manifest, dict) and
            set(changed) == set(manifest), "candidateSealDocumentation:paths")
    for relative in changed:
        path = Path(relative)
        reviewed_json = {seal["reportPath"], seal["ledgerPath"],
                         seal["testInventoryPath"], seal["apiReviewPath"]}
        allowed = (
            relative not in {"Docs/Release/release-line.json",
                             "Docs/Release/maintenance.json"} and
            (relative in {"README.md", "CHANGELOG.md"} or
             relative.startswith("Docs/") and path.suffix == ".md" or
             relative in reviewed_json and path.suffix == ".json" or
             relative.startswith("Tools/") and path.name == "README.md" or
             relative.startswith("Examples/") and path.suffix == ".md" or
             relative.startswith("Sources/") and ".docc/" in relative and
                 path.suffix == ".md")
        )
        require(allowed, "candidateSealDocumentation:" + relative)
        require(digest(tracked_blob(repository, candidate, relative)) ==
                manifest[relative],
                "candidateSealDocumentation:" + relative)
    if candidate != structure["testedProductCommit"]:
        validate_final_documentation(seal, structure, evidence_root)


def validate_final_documentation(seal, structure, evidence_root):
    """Bind final-SHA T26, T27, cold DocC and links to the sealed docs diff."""
    require(evidence_root is not None, "candidateFinalDocumentation")
    receipt = read_json(external_file(
        evidence_root, seal.get("finalDocumentationReceipt"),
        "candidateFinalDocumentation"))
    require(isinstance(receipt, dict) and receipt.get("schemaVersion") == 1 and
            receipt.get("status") == "passed" and
            receipt.get("testedProductCommit") == structure["testedProductCommit"] and
            receipt.get("candidateCommit") == seal["candidateCommit"] and
            receipt.get("candidateTree") == seal["candidateTree"] and
            receipt.get("documentationDiff") == seal["documentationDiff"] and
            isinstance(receipt.get("checks"), dict) and
            set(receipt["checks"]) == set(FINAL_DOC_CHECKS),
            "candidateFinalDocumentation")
    for identifier in FINAL_DOC_CHECKS:
        check = receipt["checks"][identifier]
        require(isinstance(check, dict) and check.get("status") == "passed" and
                check.get("exitCode") == 0 and
                isinstance(check.get("command"), str) and
                check["command"].strip(), "candidateFinalDocumentation")
        raw = external_file(evidence_root, check.get("rawLog"),
                            "candidateFinalDocumentation")
        require(raw.stat().st_size <= 67_108_864,
                "candidateFinalDocumentation")
        lines = raw.read_text().splitlines()
        require("candidateCommit=" + seal["candidateCommit"] in lines and
                "checkID=" + identifier in lines and
                "result=passed" in lines, "candidateFinalDocumentation")
        if identifier == "cold-docc":
            require(check.get("coldInputs") is True and
                    "coldInputs=true" in lines,
                    "candidateFinalDocumentation")
        if identifier == "links":
            count = check.get("checkedLinks")
            require(type(count) is int and count > 0 and
                    "checkedLinks=" + str(count) in lines,
                    "candidateFinalDocumentation")


def validate_provider_seal(repository, seal, evidence_root, structure):
    """Bind a portable archive and recorded TeamCity read-back to exact bytes."""
    certificate_path = external_file(evidence_root,
                                     seal.get("certificationReceipt"),
                                     "candidateSealProvider")
    certification = read_json(certificate_path)
    require(isinstance(certification, dict) and
            set(certification) == {"schemaVersion", "status", "buildId", "revision",
                                   "documentationArchiveSHA256", "prerequisites",
                                   "apiCompatibility"} and
            certification.get("schemaVersion") == 2 and
            certification.get("status") == "passed" and
            isinstance(certification.get("buildId"), str) and
            re.fullmatch("[1-9][0-9]*", certification["buildId"]) and
            certification.get("revision") == seal.get("candidateCommit") and
            re.fullmatch("[0-9a-f]{64}",
                         certification.get("documentationArchiveSHA256", "")) and
            isinstance(certification.get("prerequisites"), dict) and
            certification["prerequisites"] and
            len(set(certification["prerequisites"].values())) ==
                len(certification["prerequisites"]) and
            isinstance(certification.get("apiCompatibility"), dict) and
            certification["apiCompatibility"].get("status") == "passed" and
            certification["apiCompatibility"].get("decision", {}).get(
                "stableBase") == "2.0.0" and
            certification["apiCompatibility"].get("decision", {}).get(
                "candidateCommit") == seal.get("candidateCommit"),
            "candidateSealProvider")
    readback = read_json(external_file(evidence_root,
                                       seal.get("providerReadBack"),
                                       "candidateSealProvider"))
    require(isinstance(readback, dict) and readback.get("provider") == "teamcity" and
            readback.get("buildTypeId") == "DiscordKit_Certification" and
            readback.get("defaultBranch") is True and
            readback.get("status") == "SUCCESS" and
            readback.get("buildId") == certification["buildId"] and
            readback.get("revision") == seal.get("candidateCommit") and
            readback.get("certificationSHA256") == digest(certificate_path) and
            isinstance(readback.get("buildNumber"), str) and
            re.fullmatch("[1-9][0-9]*", readback["buildNumber"]),
            "candidateSealProvider")
    archive = external_file(evidence_root, seal.get("sourceArchive"),
                            "candidateSealProvider")
    manifest_path = external_file(evidence_root, seal.get("archiveManifest"),
                                  "candidateSealProvider")
    manifest = read_json(manifest_path)
    require(isinstance(manifest, dict) and
            manifest.get("sourceCommit") == seal.get("candidateCommit") and
            manifest.get("sourceTree") == seal.get("candidateTree") and
            manifest.get("archiveSHA256") == digest(archive) and
            manifest.get("certificationBuildID") == certification["buildId"] and
            readback.get("sourceArchiveSHA256") == digest(archive) and
            isinstance(manifest.get("files"), dict), "candidateSealProvider")
    for name in ("reportPath",):
        relative = seal.get(name)
        require(isinstance(relative, str), "candidateSealProvider")
    required = {seal["reportPath"]: seal["reportSHA256"],
                seal["ledgerPath"]: structure["ledgerSHA256"],
                seal["testInventoryPath"]: structure["testInventorySHA256"],
                seal["apiLinePath"]: structure["apiLineSHA256"],
                seal["apiReviewPath"]: structure["apiReviewSHA256"]}
    actual = archive_file_digests(archive)
    require(actual == manifest["files"] and
            all(actual.get(relative) == expected for relative, expected in
                required.items()), "candidateSealProvider")
    for relative, expected in actual.items():
        require(digest(safe_file(repository, relative,
                                 "candidateSealProvider")) == expected,
                "candidateSealProvider")
    if (Path(repository) / ".git").exists():
        try:
            result = subprocess.run(
                ["git", "-C", str(repository), "ls-tree", "-r", "--name-only",
                 seal["candidateCommit"]], capture_output=True, text=True,
                check=True, timeout=20)
        except (OSError, subprocess.CalledProcessError,
                subprocess.TimeoutExpired) as error:
            raise ValueError("candidateSealProvider") from error
        tracked = result.stdout.splitlines()
        require(len(tracked) <= 100_000 and set(tracked) == set(actual),
                "candidateSealProvider")


def archive_file_digests(archive):
    """Hash every regular file in a bounded one-root source tar or ZIP archive."""
    observed = {}
    total = 0
    prefix = None

    def accept(name, size, reader):
        """Bind one root-prefixed regular member without extracting it to disk."""
        nonlocal total, prefix
        pieces = name.split("/", 1)
        require(len(pieces) == 2 and pieces[0] and pieces[1] and
                ".." not in Path(pieces[1]).parts and
                not Path(pieces[1]).is_absolute(), "candidateSealProvider")
        if prefix is None:
            prefix = pieces[0]
        require(pieces[0] == prefix, "candidateSealProvider")
        relative = pieces[1]
        require(relative not in observed and size <= 268_435_456 and
                total + size <= 1_073_741_824,
                "candidateSealProvider")
        total += size
        remaining, checksum = size, hashlib.sha256()
        while remaining:
            data = reader.read(min(remaining, 1_048_576))
            require(data, "candidateSealProvider")
            checksum.update(data)
            remaining -= len(data)
        observed[relative] = checksum.hexdigest()

    try:
        if zipfile.is_zipfile(archive):
            with zipfile.ZipFile(archive) as source:
                members = source.infolist()
                require(len(members) <= 100_000, "candidateSealProvider")
                for member in members:
                    if not member.is_dir():
                        with source.open(member) as reader:
                            accept(member.filename, member.file_size, reader)
        else:
            with tarfile.open(archive, mode="r:*") as source:
                members = source.getmembers()
                require(len(members) <= 100_000, "candidateSealProvider")
                for member in members:
                    if member.isfile():
                        reader = source.extractfile(member)
                        require(reader is not None, "candidateSealProvider")
                        with reader:
                            accept(member.name, member.size, reader)
                    elif not member.isdir():
                        raise ValueError("candidateSealProvider")
    except (OSError, tarfile.TarError, zipfile.BadZipFile,
            RuntimeError, EOFError) as error:
        raise ValueError("candidateSealProvider") from error
    return observed


def validate_job_receipt(path, job, tested, evidence_root):
    """Reconcile one job's passed and predeclared skipped test leaves."""
    record = read_json(path)
    expected = set(job["selectedTestIDs"])
    successful = set(job["passedTestIDs"])
    exclusions = job["skipReasons"]
    require(isinstance(exclusions, dict) and
            set(exclusions) == set(job["skippedTestIDs"]) and
            successful.union(exclusions) == expected and
            successful.isdisjoint(exclusions),
            "candidateTestInventory")
    require(isinstance(record, dict) and record.get("schemaVersion") == 1 and
            record.get("jobID") == job["id"] and
            record.get("testedCommit") == tested and
            record.get("status") == "passed" and
            record.get("exitCode") == 0 and
            record.get("runner") in {"swift-testing", "python-unittest", "node-test"} and
            isinstance(record.get("command"), str) and record["command"].strip() and
            unique_strings(record.get("discoveredTestIDs"),
                           "candidateTestInventory") == expected and
            unique_strings(record.get("passedTestIDs"),
                           "candidateTestInventory") == successful and
            unique_strings(record.get("excludedTestIDs"),
                           "candidateTestInventory") == set(exclusions) and
            record.get("exclusionReasons") == exclusions,
            "candidateTestInventory")
    leaves = record.get("leaves")
    require(isinstance(leaves, list) and leaves and len(leaves) <= 10_000 and
            all(isinstance(leaf, dict) for leaf in leaves),
            "candidateTestInventory")
    leaf_ids, methods = set(), set()
    raw_item = record.get("rawLog")
    raw = external_file(evidence_root, raw_item, "candidateTestInventory")
    require(raw.stat().st_size <= 16_777_216, "candidateTestInventory")
    lines = raw.read_text().splitlines()
    require("testedCommit=" + tested in lines, "candidateTestInventory")
    for leaf in leaves:
        identity, method, display = (leaf.get("leafID"), leaf.get("methodID"),
                                     leaf.get("displayName"))
        require(isinstance(identity, str) and identity and
                identity not in leaf_ids and method in expected and
                identity.startswith(method + "#") and
                isinstance(display, str) and display and
                leaf.get("status") == ("skipped" if method in exclusions else
                                       "passed") and
                (method not in exclusions or leaf.get("reason") ==
                 exclusions[method]), "candidateTestInventory")
        leaf_ids.add(identity)
        methods.add(method)
        if record["runner"] == "swift-testing":
            started = "◇ Test " + display + " started."
            skipped = "➜ Test " + display + " skipped."
            if method in exclusions:
                observed = any(skipped in line for line in lines) and not any(
                    swift_pass_cases(line, display) is not None for line in lines)
            else:
                observed = any(started in line for line in lines) and any(
                    swift_pass_cases(line, display) is not None for line in lines) and not any(
                    skipped in line for line in lines)
        elif record["runner"] == "python-unittest":
            path, name = method.split("::", 1)
            require(display.startswith(name + " (" + Path(path).stem + "."),
                    "candidateTestInventory")
            outcome = unittest_outcome(lines, display)
            observed = (outcome == ("skipped", exclusions[method]) if
                        method in exclusions else outcome == ("passed", None))
        else:
            observed = method not in exclusions and any(
                re.fullmatch(r"ok [1-9][0-9]* - " +
                                         re.escape(display), line.strip())
                           for line in lines)
        require(observed, "candidateTestInventory")
    require(methods == expected, "candidateTestInventory")
    if record["runner"] == "swift-testing":
        by_display = {}
        for leaf in leaves:
            display = leaf["displayName"]
            tally = by_display.setdefault(display, {"passed": 0, "skipped": 0})
            tally[leaf["status"]] += 1
        for display, tally in by_display.items():
            require(not (tally["passed"] and tally["skipped"]),
                    "candidateTestInventory")
            started = sum(line.startswith("◇ Test " + display + " started.")
                          for line in lines)
            prefixed = [line for line in lines if line.startswith(
                "✔ Test " + display)]
            passed_cases = [swift_pass_cases(line, display) for line in prefixed]
            require(all(count is not None for count in passed_cases),
                    "candidateTestInventory")
            passed_count = len(passed_cases)
            skipped_count = sum(line.startswith("➜ Test " + display + " skipped.")
                                for line in lines)
            require(started == tally["passed"] and
                    passed_count == tally["passed"] and
                    skipped_count == tally["skipped"],
                    "candidateTestInventory")
        counts = re.findall(r"Test run with ([0-9]+) tests? in [0-9]+ suites? passed",
                            "\n".join(lines))
    elif record["runner"] == "python-unittest":
        headers = [line for line in lines if re.match(
            r"^test_[A-Za-z0-9_]+ \(test_[A-Za-z0-9_]+\.", line)]
        footer = [line for line in lines if re.fullmatch(
            r"OK(?: \(skipped=[0-9]+\))?|FAILED \(.*\)", line)]
        expected_footer = ("OK (skipped=" + str(len(exclusions)) + ")"
                           if exclusions else "OK")
        require(len(headers) == len(leaves) and
                footer == [expected_footer] and
                not any(re.match(r"^(?:FAIL|ERROR): ", line) for line in lines),
                "candidateTestInventory")
        counts = re.findall(r"^Ran ([0-9]+) tests? in ", "\n".join(lines),
                            flags=re.MULTILINE)
    else:
        require(record["command"].startswith(
            "node --test --test-reporter=tap "),
            "candidateTestInventory")
        validate_tap_summary(lines, leaves)
        counts = re.findall(r"^# tests ([0-9]+)$", "\n".join(lines),
                            flags=re.MULTILINE)
    require(counts and all(int(value) > 0 for value in counts) and
            sum(int(value) for value in counts) == len(leaves),
            "candidateTestInventory")
    return leaf_ids


def swift_pass_cases(line, display):
    """Parse one exact Swift Testing success line and positive case count."""
    base = "✔ Test " + display
    if re.fullmatch(re.escape(base) + r" passed after .+\.", line):
        return 1
    match = re.fullmatch(re.escape(base) +
                         r" with ([0-9]+) test case(s?) passed after .+\.", line)
    if match is None:
        return None
    count = int(match.group(1))
    if count == 0 or (count == 1 and match.group(2) == "s") or (
            count > 1 and match.group(2) != "s"):
        return None
    return count


def unittest_outcome(lines, display):
    """Read one unique verbose unittest header and its exact terminal line."""
    headers = [index for index, line in enumerate(lines)
               if line.startswith(display) and
               (len(line) == len(display) or line[len(display)] == " ")]
    if len(headers) != 1:
        return None
    start = headers[0]
    terminal = []
    for offset, line in enumerate(lines[start:]):
        if offset > 0 and re.match(
                r"^test_[A-Za-z0-9_]+ \(test_[A-Za-z0-9_]+\.", line):
            break
        if re.match(r"^Ran [0-9]+ tests? in ", line):
            break
        if line in {"FAIL", "ERROR"} or re.search(
                r"\.\.\. (?:FAIL|ERROR)$", line):
            return None
        if re.search(r"\.\.\. ok$", line) or line == "ok":
            terminal.append(("passed", None))
        else:
            match = re.search(r"\.\.\. skipped '([^']+)'$", line)
            if match:
                terminal.append(("skipped", match.group(1)))
    return terminal[0] if len(terminal) == 1 else None


def validate_tap_summary(lines, leaves):
    """Require one flat complete TAP population with no failed or skipped test."""
    ok = [re.fullmatch(r"ok ([1-9][0-9]*) - (.+)", line)
          for line in lines if line.startswith("ok ")]
    summary = [line for line in lines if re.match(
        r"^# (?:tests|pass|fail|cancelled|skipped|todo)(?:\s|$)", line)]
    expected_summary = ["# tests " + str(len(leaves)),
                        "# pass " + str(len(leaves)), "# fail 0",
                        "# cancelled 0", "# skipped 0", "# todo 0"]
    plans = [line for line in lines if line.startswith("1..")]
    require(len(ok) == len(leaves) and all(item is not None for item in ok) and
            [int(item.group(1)) for item in ok] == list(range(1, len(leaves) + 1)) and
            sorted(item.group(2) for item in ok) ==
                sorted(leaf["displayName"] for leaf in leaves) and
            not any(line.startswith("not ok ") for line in lines) and
            plans == ["1.." + str(len(leaves))] and
            summary == expected_summary,
            "candidateTestInventory")


def validate_root_leaf_sets(native_list, native_test, default_test):
    """Require both complete root executions to match native discovery."""
    require(native_list and native_test and default_test and
            native_list["leaves"] and
            native_list["leaves"] == native_test["leaves"] ==
            default_test["leaves"] and
            native_test["caseCounts"] == default_test["caseCounts"] and
            case_map_sha256(native_test["caseCounts"]) ==
                EXPECTED_ROOT_CASE_MAP_SHA256,
            "candidateNativeGate")


def case_map_sha256(counts):
    """Hash one exact source-bound function population without receipt prose."""
    require(isinstance(counts, dict) and counts and
            all(isinstance(key, str) and key and
                type(value) is int and value > 0 for key, value in
                counts.items()), "candidateTestInventory")
    return hashlib.sha256(json.dumps(counts, sort_keys=True,
                                     separators=(",", ":")).encode()).hexdigest()


def structured_results(repository):
    """Load the repository's pinned Swift event reconciler for native receipts."""
    source = safe_file(repository, "Tools/ci/test_results.py",
                       "candidateNativeGate")
    spec = importlib.util.spec_from_file_location("discordkit_test_results", source)
    require(spec is not None and spec.loader is not None,
            "candidateNativeGate")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def native_source_locations(repository, events, expected):
    """Bind canonical Swift leaf IDs to actual event definition source files."""
    canonical = structured_results(repository).canonical_id
    locations = {}
    with Path(events).open("rb") as stream:
        for raw in stream:
            require(len(raw) <= 1_048_576, "candidateNativeGate")
            try:
                record = json.loads(raw)
            except (ValueError, UnicodeError) as error:
                raise ValueError("candidateNativeGate") from error
            if record.get("kind") != "test":
                continue
            payload = record.get("payload")
            if not isinstance(payload, dict) or payload.get("kind") != "function":
                continue
            identity = canonical(payload.get("id"))
            source = payload.get("sourceLocation")
            require(identity not in locations and isinstance(source, dict) and
                    isinstance(source.get("filePath"), str),
                    "candidateNativeGate")
            locations[identity] = source["filePath"].replace("\\", "/")
    require(set(locations) == expected, "candidateNativeGate")
    return locations


def producer_list(raw, record, gate):
    """Reconcile one complete SwiftPM list output with source-method bindings."""
    leaves = unique_strings(record.get("expectedLeaves"),
                            "candidateNativeGate")
    lines = Path(raw).read_text().splitlines()
    discovered = [line.strip() for line in lines if re.fullmatch(
        r"[A-Za-z_][A-Za-z0-9_]*[./]\S.*", line.strip())]
    bindings = record.get("methodBindings")
    require(leaves and sorted(discovered) == sorted(leaves) and
            len(discovered) == len(set(discovered)) and
            isinstance(bindings, dict) and
            set(bindings) == set(gate["testIDs"]) and
            record.get("discoveredTestIDs") == sorted(gate["testIDs"]) and
            record.get("executedTestIDs") == [],
            "candidateNativeGate")
    for method_id, names in bindings.items():
        selected = unique_strings(names, "candidateNativeGate")
        method = method_id.split("::", 1)[1]
        require(selected and selected.issubset(leaves) and
                all(name.rsplit("/", 1)[-1].startswith(method + "(")
                    for name in selected), "candidateNativeGate")
    bound_leaves = [leaf for names in bindings.values() for leaf in names]
    require(len(bound_leaves) == len(set(bound_leaves)) and
            set(bound_leaves) == leaves, "candidateNativeGate")
    return {"leaves": leaves, "bindings": bindings}


def validate_gate_receipt(repository, path, gate, tested, evidence_root,
                          exclusion_reasons):
    """Verify exact default/native argv, producer leaves and structured execution."""
    record = read_json(path)
    require(isinstance(record, dict), "candidateNativeGate")
    identifier = gate["id"]
    expected_argv = shlex.split(GATE_COMMANDS[identifier])
    if identifier.startswith("root-native-"):
        scratch = gate["scratchPath"]
        require(record.get("scratchPath") == scratch, "candidateNativeGate")
        expected_argv += ["--scratch-path", scratch]
    else:
        require(record.get("scratchPath") is None, "candidateNativeGate")
    if identifier in {"root-default-test", "root-native-test"}:
        event_path = record.get("eventStreamPath")
        require(isinstance(event_path, str) and Path(event_path).is_absolute(),
                "candidateNativeGate")
        expected_argv += ["--event-stream-version", "6.4",
                          "--event-stream-output-path", event_path]
    require(isinstance(record, dict) and record.get("schemaVersion") == 1 and
            record.get("jobID") == identifier and
            record.get("kind") == gate["kind"] and
            record.get("testedCommit") == tested and
            record.get("status") == "passed" and
            record.get("exitCode") == 0 and
            record.get("argv") == expected_argv and
            record.get("command") == shlex.join(expected_argv),
            "candidateNativeGate")
    raw = external_file(evidence_root, record.get("rawLog"),
                        "candidateNativeGate")
    require(raw.stat().st_size <= 16_777_216, "candidateNativeGate")
    lines = raw.read_text().splitlines()
    require("testedCommit=" + tested in lines and
            "jobID=" + identifier in lines and "result=passed" in lines,
            "candidateNativeGate")
    producer_info = None
    if identifier == "root-default-test":
        producer = record.get("producer")
        require(isinstance(producer, dict) and
                producer.get("testedCommit") == tested and
                producer.get("status") == "passed" and
                producer.get("exitCode") == 0 and
                producer.get("argv") == shlex.split(DEFAULT_LIST_COMMAND) and
                producer.get("command") == DEFAULT_LIST_COMMAND,
                "candidateNativeGate")
        producer_raw = external_file(evidence_root,
                                     producer.get("rawLog"),
                                     "candidateNativeGate")
        require(producer_raw.stat().st_size <= 16_777_216,
                "candidateNativeGate")
        producer_lines = producer_raw.read_text().splitlines()
        require("testedCommit=" + tested in producer_lines and
                "jobID=root-default-list" in producer_lines,
                "candidateNativeGate")
        producer_info = producer_list(producer_raw, producer, gate)
    if gate["kind"] == "build":
        require(not record.get("discoveredTestIDs") and
                not record.get("executedTestIDs") and
                any("Build complete!" in line for line in lines),
                "candidateNativeGate")
        return {"leaves": set()}
    if gate["kind"] == "list":
        return producer_list(raw, record, gate)
    require(gate["kind"] == "test" and
            record.get("discoveredTestIDs") == sorted(gate["testIDs"]),
            "candidateNativeGate")
    events = external_file(evidence_root, record.get("eventStream"),
                           "candidateNativeGate")
    require(record.get("eventStreamPath") == str(events.resolve()),
            "candidateNativeGate")
    result_path = external_file(evidence_root, record.get("structuredResult"),
                                "candidateNativeGate")
    expected = unique_strings(record.get("expectedLeaves"),
                              "candidateNativeGate")
    if producer_info is not None:
        require(expected == producer_info["leaves"],
                "candidateNativeGate")
    excluded_leaves = record.get("excludedLeaves")
    require(isinstance(excluded_leaves, dict) and
            set(excluded_leaves).issubset(expected) and
            all(isinstance(reason, str) and reason in
                exclusion_reasons.values() for reason in
                excluded_leaves.values()), "candidateNativeGate")
    require(expected, "candidateNativeGate")
    try:
        reconciled = structured_results(repository).reconcile(
            sorted(expected), events, exclusions=excluded_leaves)
    except ValueError as error:
        raise ValueError("candidateNativeGate") from error
    require(read_json(result_path) == reconciled and
            reconciled["counts"]["executed"] > 0,
            "candidateNativeGate")
    if producer_info is not None:
        counts = re.findall(
            r"Test run with ([0-9]+) tests? in [0-9]+ suites? passed",
            "\n".join(lines))
        require(counts and all(int(value) > 0 for value in counts) and
                sum(int(value) for value in counts) == len(expected) and
                sum(line.startswith("➜ Test ") and line.endswith(" skipped.")
                    for line in lines) == len(excluded_leaves),
                "candidateNativeGate")
    return {"leaves": expected, "excluded": excluded_leaves,
            "executed": set(reconciled["executedLeaves"]),
            "caseCounts": {leaf: item["caseCount"] for leaf, item in
                           reconciled["leaves"].items()},
            "rawLog": record["rawLog"],
            "structuredResult": record["structuredResult"],
            "bindings": producer_info["bindings"] if producer_info else None,
            "sourceLocations": native_source_locations(
                repository, events, expected)}


def validate_structured_root_job(path, job, tested, gate_receipt_id,
                                 gate_receipt_item, gate, producer):
    """Assign native source methods only after the same-chain event gate passed."""
    record = read_json(path)
    selected = set(job["selectedTestIDs"])
    passed = set(job["passedTestIDs"])
    skipped = set(job["skippedTestIDs"])
    require(job["id"] == "root-native" and
            job.get("runner") == "swift-structured-gate" and
            isinstance(record, dict) and record.get("schemaVersion") == 1 and
            record.get("runner") == "swift-structured-gate" and
            record.get("jobID") == job["id"] and
            record.get("testedCommit") == tested and
            record.get("status") == "passed" and
            record.get("exitCode") == 0 and
            record.get("gateReceiptID") == gate_receipt_id and
            record.get("gateReceiptSHA256") == gate_receipt_item["sha256"] and
            unique_strings(record.get("selectedTestIDs"),
                           "candidateTestInventory") == selected and
            unique_strings(record.get("passedTestIDs"),
                           "candidateTestInventory") == passed and
            unique_strings(record.get("excludedTestIDs"),
                           "candidateTestInventory") == skipped and
            record.get("exclusionReasons") == job["skipReasons"] and
            record.get("rawLog") == gate["rawLog"] and
            record.get("structuredResult") == gate["structuredResult"],
            "candidateTestInventory")
    bindings = producer["bindings"]
    require(selected == set(bindings) and
            all(isinstance(names, list) and len(names) == 1 for names in
                bindings.values()), "candidateTestInventory")
    executed = {method for method, names in bindings.items()
                if names[0] in gate["executed"]}
    excluded = {method for method, names in bindings.items()
                if names[0] in gate["excluded"]}
    require(executed == passed and excluded == skipped and
            selected == executed.union(excluded),
            "candidateTestInventory")
    return gate["leaves"]


def validate_structured_swift_job(repository, path, job, tested, evidence_root):
    """Bind a downstream Swift job to its own full producer and 6.4 event run."""
    record = read_json(path)
    package = job.get("packagePath")
    selected = set(job["selectedTestIDs"])
    require(isinstance(package, str) and
            package.startswith(("Tools/", "Packages/", "Examples/")) and
            ".." not in Path(package).parts and
            all(test.split("::", 1)[0].startswith(package + "/Tests/")
                for test in selected) and
            job.get("runner") == "swift-structured-job" and
            not job["skippedTestIDs"] and job["skipReasons"] == {} and
            set(job["passedTestIDs"]) == selected and
            isinstance(record, dict) and record.get("schemaVersion") == 1 and
            record.get("runner") == "swift-structured-job" and
            record.get("jobID") == job["id"] and
            record.get("packagePath") == package and
            record.get("testedCommit") == tested and
            record.get("status") == "passed" and record.get("exitCode") == 0 and
            unique_strings(record.get("discoveredTestIDs"),
                           "candidateTestInventory") == selected and
            unique_strings(record.get("passedTestIDs"),
                           "candidateTestInventory") == selected and
            record.get("excludedTestIDs") == [] and
            record.get("exclusionReasons") == {},
            "candidateTestInventory")
    events = external_file(evidence_root, record.get("eventStream"),
                           "candidateTestInventory")
    result_path = external_file(evidence_root,
                                record.get("structuredResult"),
                                "candidateTestInventory")
    raw = external_file(evidence_root, record.get("rawLog"),
                        "candidateTestInventory")
    require(record.get("eventStreamPath") == str(events.resolve()) and
            raw.stat().st_size <= 16_777_216 and
            record.get("argv") == [
                "swift", "test", "--package-path", package,
                "--force-resolved-versions", "--jobs", "2", "--no-parallel",
                "--event-stream-version", "6.4",
                "--event-stream-output-path", str(events.resolve())] and
            record.get("command") == shlex.join(record["argv"]),
            "candidateTestInventory")
    lines = raw.read_text().splitlines()
    require("testedCommit=" + tested in lines and
            "jobID=" + job["id"] in lines and "result=passed" in lines,
            "candidateTestInventory")
    producer = record.get("producer")
    require(isinstance(producer, dict) and
            producer.get("testedCommit") == tested and
            producer.get("status") == "passed" and
            producer.get("exitCode") == 0 and
            producer.get("argv") == [
                "swift", "test", "list", "--package-path", package,
                "--force-resolved-versions", "--jobs", "2", "--skip-build"] and
            producer.get("command") == shlex.join(producer["argv"]),
            "candidateTestInventory")
    producer_raw = external_file(evidence_root, producer.get("rawLog"),
                                 "candidateTestInventory")
    require(producer_raw.stat().st_size <= 16_777_216 and
            "testedCommit=" + tested in producer_raw.read_text().splitlines(),
            "candidateTestInventory")
    listed = producer_list(producer_raw, producer,
                           {"testIDs": job["selectedTestIDs"]})
    expected = listed["leaves"]
    require(unique_strings(record.get("expectedLeaves"),
                           "candidateTestInventory") == expected,
            "candidateTestInventory")
    try:
        reconciled = structured_results(repository).reconcile(
            sorted(expected), events, exclusions={})
    except ValueError as error:
        raise ValueError("candidateTestInventory") from error
    require(read_json(result_path) == reconciled and
            reconciled["counts"]["executed"] == len(expected),
            "candidateTestInventory")
    case_counts = {method: sum(reconciled["leaves"][leaf]["caseCount"]
                               for leaf in leaves)
                   for method, leaves in listed["bindings"].items()}
    require(case_map_sha256(case_counts) ==
            EXPECTED_SWIFT_CASE_MAP_SHA256.get(package),
            "candidateTestInventory")
    locations = native_source_locations(repository, events, expected)
    for method, leaves in listed["bindings"].items():
        source = method.split("::", 1)[0]
        require(all(locations.get(leaf, "").endswith("/" + source)
                    for leaf in leaves), "candidateTestInventory")
    counts = re.findall(r"Test run with ([0-9]+) tests? in [0-9]+ suites? passed",
                        "\n".join(lines))
    require(counts and sum(int(value) for value in counts) == len(expected),
            "candidateTestInventory")
    return expected


def validate_api_receipt(path, expected, evidence_root):
    """Bind the local same-toolchain T26 decision to a measured comparison log."""
    record = read_json(path)
    require(isinstance(record, dict) and record.get("schemaVersion") == 1 and
            record.get("status") == "passed" and
            record.get("testedCommit") == expected["testedCommit"] and
            record.get("baselineTag") == expected["baselineTag"] and
            record.get("previousRevision") == expected["previousRevision"] and
            record.get("toolchain") == expected["toolchain"] and
            record.get("requiredIncrement") == "major" and
            isinstance(record.get("command"), str) and record["command"].strip(),
            "candidateAPIReceipt")
    raw = external_file(evidence_root, record.get("rawLog"),
                        "candidateAPIReceipt")
    require(raw.stat().st_size <= 16_777_216, "candidateAPIReceipt")
    lines = raw.read_text().splitlines()
    require("testedCommit=" + expected["testedCommit"] in lines and
            "apiComparison=major" in lines, "candidateAPIReceipt")


def validate_check_receipt(path, check_id, tested, tree, repository,
                           evidence_root):
    """Bind a passed local gate to a separate measured command log and SHA."""
    record = read_json(path)
    require(isinstance(record, dict) and record.get("schemaVersion") == 1 and
            record.get("checkID") == check_id and
            record.get("testedCommit") == tested and
            record.get("status") == "passed" and
            record.get("exitCode") == 0 and
            isinstance(record.get("command"), str) and
            record["command"].strip(), "candidateCheckEvidence")
    raw = external_file(evidence_root, record.get("rawLog"),
                        "candidateCheckEvidence")
    require(raw.stat().st_size <= 16_777_216,
            "candidateCheckEvidence")
    lines = raw.read_text().splitlines()
    require("testedCommit=" + tested in lines and
            "checkID=" + check_id in lines and
            "result=passed" in lines, "candidateCheckEvidence")
    if check_id == "local-load":
        validate_local_load_receipt(record, tested, tree, repository,
                                    evidence_root)


def validate_local_load_receipt(record, tested, tree, repository,
                                evidence_root):
    """Reject a stale or hollow finite 40,961-round local qualification."""
    report_path = external_file(evidence_root, record.get("reliabilityReport"),
                                "candidateLocalLoad")
    stdout_path = external_file(evidence_root, record.get("stdout"),
                                "candidateLocalLoad")
    manifest_path = external_file(evidence_root, record.get("manifest"),
                                  "candidateLocalLoad")
    executable = external_file(evidence_root, record.get("executable"),
                               "candidateLocalLoad")
    verifier = external_file(evidence_root, record.get("verifierLog"),
                             "candidateLocalLoad")
    verifier_script = external_file(evidence_root,
                                    record.get("verifierScript"),
                                    "candidateLocalLoad")
    report, manifest = read_json(report_path), read_json(manifest_path)
    identity = report.get("identity") if isinstance(report, dict) else None
    require(digest(stdout_path) == digest(report_path) and
            stdout_path.stat().st_size == report_path.stat().st_size and
            isinstance(identity, dict) and report.get("schemaVersion") == 1 and
            report.get("status") == "complete" and
            report.get("processExitCode") == 0 and
            report.get("requestedRounds") == 40_961 and
            report.get("seed") == 29 and
            report.get("finalOwners") == 0 and
            identity.get("sourceCommit") == tested and
            identity.get("sourceTree") == tree and
            identity.get("lockSHA256") == digest(safe_file(
                repository, "Tools/DiscordKitLoadTests/Package.resolved",
                "candidateLocalLoad")) and
            identity.get("executableSHA256") == digest(executable) and
            record.get("executableSHA256") == identity["executableSHA256"] and
            record.get("lockSHA256") == identity["lockSHA256"] and
            "Swift version 6.4.2" in identity.get("compiler", "") and
            isinstance(manifest, dict) and
            manifest.get("sourceCommit") == tested and
            manifest.get("sourceTree") == tree and
            manifest.get("lockSHA256") == identity["lockSHA256"] and
            manifest.get("requestedRoundsPerArm") == 40_961 and
            manifest.get("seed") == 29 and
            manifest.get("roundsQuiescenceSeconds") == 2 and
            manifest.get("verifierSHA256") == digest(verifier_script) ==
                RELIABILITY_VERIFIER_SHA256 and
            manifest.get("armOrder") == list(RELIABILITY_ARMS) and
            manifest.get("faultSchedule") == list(RELIABILITY_FAULTS) and
            manifest.get("virtualWeekPair") ==
                {"commandsPerArm": 5040, "scheduledACKsPerArm": 20160},
            "candidateLocalLoad")
    argv = manifest.get("argv")
    suffix = ["run", "--package-path", "Tools/DiscordKitLoadTests",
              "--force-resolved-versions", "--jobs", "2", "-c", "release",
              "DiscordKitLoadTests", "--scenario", "reliability", "--rounds",
              "40961", "--report-path", manifest.get("reportPath")]
    require(isinstance(argv, list) and len(argv) == len(suffix) + 1 and
            isinstance(argv[0], str) and Path(argv[0]).is_absolute() and
            argv[0] == manifest.get("compilerPath") and
            isinstance(manifest.get("reportPath"), str) and
            Path(manifest["reportPath"]).is_absolute() and
            argv[1:] == suffix and
            "Swift version 6.4.2" in manifest.get("compilerVersion", "") and
            record.get("command") == shlex.join(argv),
            "candidateLocalLoad")
    arms = report.get("arms")
    require(isinstance(arms, list) and len(arms) == len(RELIABILITY_ARMS) and
            [arm.get("id") for arm in arms] == list(RELIABILITY_ARMS),
            "candidateLocalLoad")
    for arm in arms:
        require(all(arm.get(key) == 40_961 for key in
                    ("configuredRounds", "eligible", "confirmed")) and
                arm.get("peerSends") ==
                    40_961 * RELIABILITY_ARM_SENDS[arm["id"]] and
                arm.get("sendsPerEligible") ==
                    RELIABILITY_ARM_SENDS[arm["id"]] and
                all(arm.get(key) == 0 for key in
                    ("deliberatelyBlocked", "definiteRejection", "definitelyUnsent", "uncertain",
                     "expired", "duplicateEffects", "earlySends",
                     "expiredSends", "ownersAfterStop")),
                "candidateLocalLoad")
    weeks = report.get("weeks")
    require(isinstance(weeks, list) and len(weeks) == 2 and
            [week.get("learnedHeaders") for week in weeks] ==
                [False, True] and
            all(week.get("eligibleCommands") == 5040 and
                week.get("confirmedCommands") == 5040 and
                week.get("dailyConfirmed") == [720] * 7 and
                week.get("scheduledHeartbeats") == 20160 and
                week.get("heartbeatACKs") == 20160 and
                week.get("finalGeneration") == 1 and
                week.get("ownersAfterStop") == 0 for week in weeks),
            "candidateLocalLoad")
    faults = report.get("faults")
    require(isinstance(faults, list) and
            [fault.get("id") for fault in faults] == list(RELIABILITY_FAULTS),
            "candidateLocalLoad")
    for fault in faults:
        terminals = (fault.get("deliberatelyBlocked"),
                     fault.get("eligibleReceipts"),
                     fault.get("terminalConfirmed"),
                     fault.get("terminalRejected"),
                     fault.get("terminalUncertain"),
                     fault.get("outcomeReason"))
        require(fault.get("expected") == fault.get("observed") and
                fault.get("expected", 0) > 0 and
                fault.get("eligibleReceipts") == sum(fault.get(key, 0) for key in
                    ("terminalConfirmed", "terminalRejected", "terminalUnsent",
                     "terminalExpired", "terminalUncertain")) and
                fault.get("logicalReceipts") == fault.get("eligibleReceipts") +
                    fault.get("deliberatelyBlocked", -1) and
                fault.get("firstEligibleProbeSucceeded") is True and
                fault.get("peerSends") ==
                    RELIABILITY_FAULT_SENDS[fault["id"]] and
                terminals == RELIABILITY_FAULT_TERMINALS[fault["id"]] and
                all(fault.get(key) == 0 for key in
                    ("duplicateEffects", "earlySends", "expiredSends")),
                "candidateLocalLoad")
    checkpoints = report.get("checkpoints")
    phases = (["start"] + ["steady"] * 7 + ["quiescence"] * 2 +
              ["recovery"] * 3 + ["final"])
    counts = ([0] + [index * 40_961 for index in range(1, 8)] +
              [7 * 40_961] * 2 +
              [index * 40_961 for index in range(8, 11)] + [409_610])
    require(isinstance(checkpoints, list) and len(checkpoints) == 14 and
            [row.get("phase") for row in checkpoints] == phases and
            [row.get("completedEligibleOperations") for row in checkpoints] == counts and
            all(type(row.get("activeOwners")) is int and row["activeOwners"] == 0 and
                type(row.get("queued")) is int and row["queued"] == 0
                for row in checkpoints) and
            checkpoints[8].get("completedEligibleOperations") ==
                checkpoints[9].get("completedEligibleOperations") and
            checkpoints[9].get("wallSeconds", 0) -
                checkpoints[8].get("wallSeconds", 0) >= 2 and
            report.get("resourcePlateau", {}).get("rss") == "withinPolicy",
            "candidateLocalLoad")
    lines = verifier.read_text().splitlines()
    require("sourceCommit=" + tested in lines and
            "sourceTree=" + tree in lines and
            "reportSHA256=" + digest(report_path) in lines and
            "result=passed" in lines,
            "candidateLocalLoad")


def validate_aggregate_receipt(path, expected, evidence_root):
    """Read the exact 77-row observed mutation log and compare local replay."""
    record = read_json(path)
    require(isinstance(record, dict) and record.get("schemaVersion") == 1 and
            record.get("testedCommit") == expected["testedCommit"] and
            record.get("runID") == expected["runID"] and
            record.get("status") == "passed" and
            record.get("exitCode") == 0 and
            record.get("command") == NEGATIVE_MATRIX_COMMAND,
            "candidateNegativeMatrix")
    raw_item = record.get("rawLog")
    raw = external_file(evidence_root, raw_item, "candidateNegativeMatrix")
    require(raw.stat().st_size <= 4_194_304 and read_json(raw) == expected,
            "candidateNegativeMatrix")
    return record


def validate_correction_receipt(repository, path, structure, candidate, index,
                                evidence_root):
    """Bind each subordinate local correction to source and raw evidence."""
    record = read_json(path)
    tested, tree = structure["testedProductCommit"], structure["testedProductTree"]
    require(isinstance(record, dict) and set(record) == {
        "schemaVersion", "runID", "status", "testedCommit", "testedTree",
        "table", "entries"} and
        record["schemaVersion"] == 1 and record["runID"] == RUN_ID and
        record["status"] == "passed" and record["testedCommit"] == tested and
        record["testedTree"] == tree, "candidateCorrections")
    table = record["table"]
    require(isinstance(table, dict) and set(table) == {"path", "sha256"} and
            table["path"] == CORRECTION_TABLE and
            CORRECTION_TABLE in structure["documentationPaths"],
            "candidateCorrections")
    table_path = tracked_blob(repository, candidate, CORRECTION_TABLE)
    table_text = table_path.read_text()
    disposition_lines = [line for line in table_text.splitlines()
                         if line.startswith("Local candidate disposition: ")]
    require(hex_field(table["sha256"], 64, "candidateCorrections") ==
            digest(table_path) and
            disposition_lines == [CORRECTION_TABLE_COMPLETE] and
            not re.search(r"\bpending\b", table_text, re.IGNORECASE) and
            all("| " + identifier + " |" in table_text
                for identifier in CORRECTION_TESTS), "candidateCorrections")
    entries = record["entries"]
    require(isinstance(entries, list) and len(entries) == len(CORRECTION_TESTS) and
            all(isinstance(entry, dict) for entry in entries) and
            {entry.get("id") for entry in entries} == set(CORRECTION_TESTS),
            "candidateCorrections")
    owned_tests = set()
    for entry in entries:
        require(set(entry) == {"id", "status", "testedCommit", "testedTree",
                              "correctiveCommits", "testID", "greenJobReceiptID",
                              "greenReceiptSHA256", "greenCheckReceiptIDs",
                              "generatedFiles", "negative", "guide",
                              "exclusions", "pendingLocalDefect"} and
                entry["status"] == "passed" and entry["testedCommit"] == tested and
                entry["testedTree"] == tree and
                entry["pendingLocalDefect"] is False,
                "candidateCorrections")
        identifier = entry["id"]
        commits = entry["correctiveCommits"]
        expected_commits = CORRECTION_COMMITS[identifier]
        require(isinstance(commits, list) and commits and
                (tuple(commits) == expected_commits if expected_commits else
                 all(isinstance(value, str) and re.fullmatch("[0-9a-f]{40}", value)
                     for value in commits)) and
                set(commits).issubset(structure["correctionCommits"]),
                "candidateCorrections")
        for commit in commits:
            try:
                require(git_value(repository, "cat-file", "-t", commit) == "commit",
                        "candidateCorrections")
                subprocess.run(["git", "-C", str(repository), "merge-base",
                                "--is-ancestor", commit, tested],
                               capture_output=True, check=True, timeout=10)
            except (OSError, subprocess.CalledProcessError,
                    subprocess.TimeoutExpired) as error:
                raise ValueError("candidateCorrections") from error
        if not expected_commits:
            changed = set()
            for commit in commits:
                require(commit != CORRECTION_DYNAMIC_BASE,
                        "candidateCorrections")
                try:
                    subprocess.run(["git", "-C", str(repository), "merge-base",
                                    "--is-ancestor",
                                    CORRECTION_DYNAMIC_BASE,
                                    commit], capture_output=True, check=True,
                                   timeout=10)
                except (OSError, subprocess.CalledProcessError,
                        subprocess.TimeoutExpired) as error:
                    raise ValueError("candidateCorrections") from error
                changed.update(git_value(repository, "diff-tree", "--no-commit-id",
                                         "--name-only", "-r", commit).splitlines())
            require(set(CORRECTION_DYNAMIC_PATHS[identifier]).issubset(changed),
                    "candidateCorrections")
        test = entry["testID"]
        job_id = entry["greenJobReceiptID"]
        if identifier == "T30-C08":
            checks = entry["greenCheckReceiptIDs"]
            generated = entry["generatedFiles"]
            require(test is None and job_id is None and
                    entry["greenReceiptSHA256"] is None and
                    isinstance(checks, dict) and set(checks) == {
                        "declaration-docs", "inventory", "generation", "parity"} and
                    len(set(checks.values())) == 4 and
                    all(structure["checkReceipts"].get(receipt) == check and
                        receipt in index for check, receipt in checks.items()) and
                    isinstance(generated, dict) and
                    set(generated) == set(CORRECTION_GENERATED_FILES) and
                    all(hex_field(value, 64, "candidateCorrections") ==
                        digest(tracked_blob(repository, candidate, path))
                        for path, value in generated.items()),
                    "candidateCorrections")
        else:
            require(entry["greenCheckReceiptIDs"] == {} and
                    entry["generatedFiles"] == {} and
                    test == CORRECTION_TESTS[identifier] and
                    test not in owned_tests and test in structure["passedTestIDs"],
                    "candidateCorrections")
            owned_tests.add(test)
            source, method = test.split("::", 1)
            require(declared_test_method(safe_file(repository, source,
                                                   "candidateCorrections"), method),
                    "candidateCorrections")
            job = structure["jobReceipts"].get(job_id)
            require(job is not None and job_id in index and
                    test in job["passedTestIDs"] and
                    hex_field(entry["greenReceiptSHA256"], 64,
                              "candidateCorrections") == index[job_id]["sha256"],
                    "candidateCorrections")
        guide = entry["guide"]
        require(guide == CORRECTION_GUIDES[identifier] and
                guide in structure["documentationPaths"], "candidateCorrections")
        tracked_blob(repository, candidate, guide)
        require(entry["exclusions"] == {"disposition": "explicit_none",
                                         "claims": []}, "candidateCorrections")
        negative = entry["negative"]
        fields = {
            "kind", "sourceMode", "sourceCommit", "sourceTree", "overlay",
            "rawLog", "exitCode"}
        if identifier in {"T30-C08", "T30-C10", "T30-C11"}:
            fields.update({"secondaryRawLog", "secondaryExitCode"})
        require(isinstance(negative, dict) and set(negative) == fields,
                "candidateCorrections")
        expected_kind = ("characterized_rejection" if identifier in
                         {"T30-C05", "T30-C06", "T30-C07", "T30-C09"}
                         else "failed_predecessor")
        require(negative["kind"] == expected_kind and
                negative["sourceMode"] == "committed" and
                isinstance(negative["exitCode"], int) and
                not isinstance(negative["exitCode"], bool) and
                (negative["exitCode"] == 0 if expected_kind ==
                 "characterized_rejection" else
                 negative["exitCode"] != 0), "candidateCorrections")
        source_commit = hex_field(negative["sourceCommit"], 40,
                                  "candidateCorrections")
        source_tree = hex_field(negative["sourceTree"], 40,
                                "candidateCorrections")
        require(git_value(repository, "rev-parse", source_commit + "^{tree}") ==
                source_tree, "candidateCorrections")
        require(source_commit == (CORRECTION_NEGATIVE_SOURCES[identifier] or tested),
                "candidateCorrections")
        require(negative["overlay"] is None, "candidateCorrections")
        if expected_kind == "characterized_rejection":
            require(source_commit == tested and source_tree == tree,
                    "candidateCorrections")
        else:
            require(source_commit != tested, "candidateCorrections")
        raw = external_file(evidence_root, negative["rawLog"],
                            "candidateCorrections")
        require(raw.stat().st_size <= 16_777_216, "candidateCorrections")
        expected_hash = CORRECTION_NEGATIVE_HASHES[identifier]
        require(expected_hash is None or digest(raw) == expected_hash,
                "candidateCorrections")
        observed = raw.read_text(errors="replace")
        marker = CORRECTION_NEGATIVE_MARKERS[identifier]
        if expected_kind == "failed_predecessor":
            if identifier == "T30-C08":
                secondary = external_file(evidence_root,
                                          negative["secondaryRawLog"],
                                          "candidateCorrections")
                require(isinstance(negative["secondaryExitCode"], int) and
                        not isinstance(negative["secondaryExitCode"], bool) and
                        negative["secondaryExitCode"] != 0 and
                        secondary.stat().st_size <= 16_777_216 and
                        digest(secondary) == CORRECTION_SECONDARY_NEGATIVE_HASHES[
                            identifier] and
                        marker in observed and
                        "Unresolved Swift Testing test evidence" in
                            secondary.read_text(errors="replace"),
                        "candidateCorrections")
            elif identifier == "T30-C10":
                secondary = external_file(evidence_root,
                                          negative["secondaryRawLog"],
                                          "candidateCorrections")
                require(negative["secondaryExitCode"] == 0 and
                        secondary.stat().st_size <= 16_777_216 and
                        digest(secondary) == CORRECTION_SECONDARY_NEGATIVE_HASHES[
                            identifier] and
                        "owningTest=" + marker in observed and
                        "preFixCommit=" + source_commit in observed and
                        "selected=3 passed=1 skipped=2" in observed and
                        "observedRejection=candidateTestInventory" in observed and
                        "Ran 774 tests in" in secondary.read_text(errors="replace") and
                        "OK (skipped=8)" in secondary.read_text(errors="replace"),
                        "candidateCorrections")
            elif identifier == "T30-C11":
                secondary = external_file(evidence_root,
                                          negative["secondaryRawLog"],
                                          "candidateCorrections")
                manifest = read_json(secondary)
                require(negative["exitCode"] == 1 and
                        negative["secondaryExitCode"] == 1 and
                        digest(secondary) == CORRECTION_SECONDARY_NEGATIVE_HASHES[
                            identifier] and
                        isinstance(manifest, dict) and
                        manifest.get("schemaVersion") == 1 and
                        manifest.get("runID") == RUN_ID and
                        manifest.get("stage") ==
                            "phase8-t30-root-default-2a-failed" and
                        manifest.get("sourceCommit") == source_commit and
                        manifest.get("sourceTree") == source_tree and
                        manifest.get("status") == "failed_not_qualified" and
                        manifest.get("failedTest") ==
                            "VoiceSessionTests.pcmPlaybackSurvivesMediaReauthorization(socketLoss:true)" and
                        manifest.get("failure") ==
                            "Swift Testing 60-second time limit exceeded; default root command exit 1" and
                        any(isinstance(item, dict) and
                            item.get("path") ==
                                "logs/root-default-test-stdout.log" and
                            item.get("sha256") == expected_hash and
                            item.get("bytes") == raw.stat().st_size
                            for item in manifest.get("files", [])) and
                        re.search(r"(?m)^✘ Test " + re.escape(marker) +
                                  r"\b.*Time limit was exceeded: 60\.000 seconds",
                                  observed) is not None and
                        re.search(r"Test run with [0-9]+ tests? in [0-9]+ suites? failed",
                                  observed) is not None,
                        "candidateCorrections")
            else:
                # SwiftPM omits the run summary after the pinned LoadTests target
                # times out; keep its exact failing method and target footer bound.
                swiftpm_target_footer = (
                    identifier in {"T30-C03", "T30-C04"} and
                    expected_hash is not None and digest(raw) == expected_hash and
                    re.search(
                        r"(?m)^Note: Some test targets reported failures:\n"
                        r"  - DiscordKitLoadTestsTests \(Swift Testing\)\s*\Z",
                        observed) is not None)
                require((re.search(r"(?m)^✘ Test " + re.escape(marker) + r"\b", observed) or
                         re.search(r"(?m)^(?:FAIL|ERROR): " + re.escape(marker) +
                                   r"\b", observed)) and
                        ("FAILED (" in observed or
                         re.search(r"Test run with [0-9]+ tests? in [0-9]+ suites? failed",
                                   observed) or swiftpm_target_footer),
                        "candidateCorrections")
        else:
            green = read_json(external_file(evidence_root, index[job_id],
                                            "candidateCorrections"))
            green_raw = green.get("rawLog") if isinstance(green, dict) else None
            require(isinstance(green_raw, dict) and
                    negative["rawLog"]["sha256"] == green_raw.get("sha256") and
                    (re.search(r"(?m)^✔ Test " + re.escape(marker) + r"\b.*passed",
                               observed) or
                     (re.search(r"(?m)^" + re.escape(marker) + r"\b", observed) and
                      re.search(r"(?m)^OK(?: \(skipped=[0-9]+\))?$", observed))),
                    "candidateCorrections")
    return {"corrections": len(entries), "tableSHA256": table["sha256"]}


def validate_seal(repository, report, structure, seal, evidence_root):
    """Verify the post-commit sidecar without putting final SHA inside the report."""
    require(isinstance(seal, dict) and
            seal.get("schemaVersion") == 1 and
            seal.get("kind") in {"local_git", "provider_archive"},
            "candidateSeal")
    audit = report["candidateAudit"]
    require(seal.get("runID") == audit["runID"] and
            seal.get("approvedBase") == audit["approvedBase"] and
            seal.get("testedProductCommit") == structure["testedProductCommit"] and
            seal.get("testedProductTree") == structure["testedProductTree"],
            "candidateSealIdentity")
    report_path = safe_file(repository, audit["reportPath"], "candidateSeal")
    require(read_json(report_path) == report, "candidateSealDigest")
    expected_paths = {
        "reportPath": audit["reportPath"],
        "ledgerPath": audit["coverageLedger"]["path"],
        "testInventoryPath": audit["testInventory"]["path"],
        "apiLinePath": audit["apiDecision"]["line"]["path"],
        "apiReviewPath": audit["apiDecision"]["review"]["path"],
    }
    for key, value in expected_paths.items():
        require(seal.get(key) == value, "candidateSealIdentity")
    require(seal.get("reportSHA256") == digest(report_path) and
            seal.get("ledgerSHA256") == structure["ledgerSHA256"] and
            seal.get("testInventorySHA256") == structure["testInventorySHA256"] and
            seal.get("apiLineSHA256") == structure["apiLineSHA256"] and
            seal.get("apiReviewSHA256") == structure["apiReviewSHA256"],
            "candidateSealDigest")
    require(seal.get("policySHA256") == structure["policySHA256"],
            "candidateSealPolicy")
    require(evidence_root is not None, "candidateSealReceipts")
    index = seal.get("receiptIndex")
    require(isinstance(index, dict) and
            set(index) == set(structure["receiptIDs"]), "candidateSealReceipts")
    aggregate = validate_aggregate_receipt(
        external_file(evidence_root,
                      index[structure["aggregateMutationReceiptID"]],
                      "candidateNegativeMatrix"),
        structure["negativeMatrix"], evidence_root)
    if structure["correctionAuditReceiptID"] is not None:
        validate_correction_receipt(
            repository,
            external_file(evidence_root,
                          index[structure["correctionAuditReceiptID"]],
                          "candidateCorrections"),
            structure, seal["candidateCommit"], index, evidence_root)
    all_leaves = set()
    structured_jobs = []
    gate_leaves = {}
    for name, entry in index.items():
        require(isinstance(name, str) and
                re.fullmatch("[A-Za-z0-9][A-Za-z0-9._-]{0,127}", name),
                "candidateSealReceipts")
        receipt = external_file(evidence_root, entry, "candidateSealReceipts")
        if name == PHASE4_DOC_REVIEW_ID:
            validate_phase4_documentation_receipt(receipt)
        if name == structure["apiReceiptID"]:
            validate_api_receipt(receipt, structure["apiReceiptExpected"],
                                 evidence_root)
        check_id = structure["checkReceipts"].get(name)
        if check_id is not None:
            validate_check_receipt(receipt, check_id,
                                   structure["testedProductCommit"],
                                   structure["testedProductTree"],
                                   repository,
                                   evidence_root)
        job = structure["jobReceipts"].get(name)
        if job is not None:
            if job.get("runner") == "swift-structured-gate":
                structured_jobs.append((receipt, job))
            elif job.get("runner") == "swift-structured-job":
                leaves = validate_structured_swift_job(
                    repository, receipt, job,
                    structure["testedProductCommit"], evidence_root)
                require(not all_leaves.intersection(leaves),
                        "candidateTestInventory")
                all_leaves.update(leaves)
            else:
                leaves = validate_job_receipt(receipt, job,
                                              structure["testedProductCommit"],
                                              evidence_root)
                require(not all_leaves.intersection(leaves),
                        "candidateTestInventory")
                all_leaves.update(leaves)
        gate = structure["gateReceipts"].get(name)
        if gate is not None:
            gate_leaves[gate["id"]] = validate_gate_receipt(
                repository, receipt, gate, structure["testedProductCommit"],
                evidence_root, structure["exclusionReasons"])
        control = structure["negativeControls"].get(name)
        if control is not None:
            try:
                observation = read_json(receipt)
            except (ValueError, OSError) as error:
                raise ValueError("candidateNegativeControl") from error
            require(isinstance(observation, dict) and
                    observation.get("schemaVersion") == 1 and
                    observation.get("findingID") == control["findingID"] and
                    observation.get("mutationID") == control["mutationID"] and
                    observation.get("expectedRejection") ==
                        control["expectedRejection"] and
                    observation.get("observedRejection") ==
                        "candidateNegativeControl" and
                    observation.get("witnessID") == control["witnessID"] and
                    observation.get("testedCommit") == control["testedCommit"] and
                    observation.get("observedOutcome") ==
                        control["observedOutcome"] and
                    observation.get("command") == aggregate["command"] and
                    observation.get("exitCode") == 0 and
                    observation.get("rawLog") == aggregate["rawLog"],
                    "candidateNegativeControl")
    native_list = gate_leaves.get("root-native-list")
    native_test = gate_leaves.get("root-native-test")
    default_test = gate_leaves.get("root-default-test")
    validate_root_leaf_sets(native_list, native_test, default_test)
    # The eight CI Python diagnostic skips belong to their disjoint job, never
    # to either root Swift test execution.
    root_exclusions = dict(ALLOWED_TEST_EXCLUSIONS)
    require(all(structure["exclusionReasons"].get(method) == reason
                for method, reason in root_exclusions.items()),
            "candidateNativeGate")
    for producer, execution in ((native_list, native_test),
                                (default_test, default_test)):
        expected_exclusions = {}
        for method, reason in root_exclusions.items():
            names = producer["bindings"].get(method)
            require(isinstance(names, list) and len(names) == 1,
                    "candidateNativeGate")
            expected_exclusions[names[0]] = reason
        require(execution["excluded"] == expected_exclusions,
                "candidateNativeGate")
        for method, names in producer["bindings"].items():
            source = method.split("::", 1)[0]
            require(all(execution["sourceLocations"].get(name, "").endswith(
                "/" + source) for name in names), "candidateNativeGate")
    require(len(structured_jobs) <= 1, "candidateTestInventory")
    for receipt, job in structured_jobs:
        gate_id = structure["gateReceipts"]
        selected_gate = next((name for name, value in gate_id.items()
                              if value["id"] == "root-native-test"), None)
        require(selected_gate is not None, "candidateTestInventory")
        leaves = validate_structured_root_job(
            receipt, job, structure["testedProductCommit"], selected_gate,
            index[selected_gate], native_test, native_list)
        require(not all_leaves.intersection(leaves),
                "candidateTestInventory")
        all_leaves.update(leaves)
    if seal["kind"] == "local_git":
        validate_local_git_seal(repository, seal, structure, evidence_root)
    else:
        validate_provider_seal(repository, seal, evidence_root, structure)
    return {"kind": seal["kind"], "candidateCommit": seal["candidateCommit"],
            "candidateTree": seal["candidateTree"],
            "verificationScope": ("local_git_ancestry_and_evidence" if
                                  seal["kind"] == "local_git" else
                                  "portable_bytes_and_recorded_provider_readback"),
            "verifiedReceipts": len(index)}


def validate_candidate(repository, report, policy, seal, evidence_root):
    """Require structure and a separate exact seal for a 2.0.0 local candidate."""
    require(seal is not None, "candidateSeal")
    require(isinstance(seal, dict) and seal.get("kind") == "local_git",
            "candidatePortableNotQualified")
    structure = validate_structure(repository, report, policy)
    sealed = validate_seal(repository, report, structure, seal, evidence_root)
    return {"findings": structure["findings"],
            "requiredTests": structure["requiredTests"],
            "passedTests": structure["passedTests"],
            "excludedTests": structure["excludedTests"],
            "exclusionReasons": structure["exclusionReasons"],
            "negativeMutations": len(structure["negativeMatrix"]["results"]),
            "unverifiedFindings": structure["unverifiedFindings"],
            "seal": sealed}


def default_seal_path(repository, run_id):
    """Locate a local Git-common seal; an archive must pass an explicit portable seal."""
    require(isinstance(run_id, str) and run_id == RUN_ID and
            re.fullmatch("[0-9]{8}T[0-9]{6}Z", run_id), "candidateSeal")
    try:
        common = git_value(repository, "rev-parse", "--git-common-dir")
    except ValueError as error:
        raise ValueError("candidateSeal") from error
    root = Path(common)
    if not root.is_absolute():
        root = Path(repository) / root
    common_root = root.resolve()
    target = (common_root / "air-workflow" / "handoffs" / "LOCAL-2" /
              (run_id + "-phase8-t30-seal.json")).resolve()
    require(target.is_relative_to(common_root), "candidateSeal")
    return target
