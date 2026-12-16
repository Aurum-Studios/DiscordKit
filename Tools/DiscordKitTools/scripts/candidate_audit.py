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
TEST_SET_SHA256 = "19ef54a3c28ff8b5310de691ce0631e8764cba9575191ec98db52d29433a4a39"
CHECK_SET_SHA256 = "67c1d9d78fb1adb5e910b584869afe14618b385b5c5c600df40367330b8e3429"
BINDING_MAP_SHA256 = "264b17c09e68313f8f25be4261cb75f19ceb413ff5feb4eddbdb4b5cb7df000a"
FINDING_COUNT = 77
TEST_COUNT = 129
CHECK_COUNT = 31
ALLOWED_UNVERIFIED = frozenset({"AC-V04"})
NON_TEST_RECEIPTS = (("AC-V03", "candidate-aggregate"),
                     ("AC-V04", "hosted-handoff"),
                     ("P4-D1", "selector-provenance"),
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
GATE_COMMANDS = {
    "root-default-build": "swift build --force-resolved-versions --jobs 2",
    "root-default-test": "swift test --force-resolved-versions --jobs 2 --no-parallel",
    "root-native-build": "swift build --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --build-tests",
    "root-native-list": "swift test list --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build",
    "root-native-test": "swift test --force-resolved-versions --build-system native --disable-experimental-prebuilts --jobs 2 --skip-build --no-parallel",
}
NEGATIVE_MATRIX_COMMAND = (
    "python3 Tools/DiscordKitTools/scripts/release_check.py negative-matrix "
    "--repository . --report Docs/Release/release-2.0.0-report.json"
)
FINAL_DOC_CHECKS = ("t26-api", "t27-documentation", "cold-docc", "links")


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
    skipped = unique_strings(block.get("allowedTestExclusions", []), "candidatePolicy")
    require(allowed == ALLOWED_UNVERIFIED and not skipped,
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
    """Validate one finding's observed or explicit unavailable control."""
    control = row.get("negativeControl")
    require(isinstance(control, dict), "candidateNegativeControl")
    if status == "unverified" and control.get("disposition") == "explicit_unavailable":
        require(isinstance(control.get("reason"), str) and
                control["reason"].strip() and
                control.get("receiptIDs") == [], "candidateNegativeControl")
        return None
    require(control.get("disposition") in
            {"observed_rejected_behavior", "observed_characterization"},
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
                 "observed_rejected_behavior" else "characterized"),
            "candidateNegativeControl")
    return (next(iter(control_ids)), control)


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

    inventory = read_json(evidence_file(repository, audit.get("testInventory"),
                                        "candidateTestInventory"))
    require(isinstance(inventory, dict) and inventory.get("schemaVersion") == 1 and
            inventory.get("testedProductCommit") == tested, "candidateTestInventory")
    discovered = unique_strings(inventory.get("discoveredTestIDs"), "candidateTestInventory")
    passed = unique_strings(inventory.get("passedTestIDs"), "candidateTestInventory")
    excluded = unique_strings(inventory.get("excludedTestIDs"), "candidateTestInventory")
    required_tests = set(block["requiredTestIDs"])
    for test in required_tests:
        path, name = test.split("::", 1)
        source = safe_file(repository, path, "candidateTestInventory")
        require(declared_test_method(source, name), "candidateTestInventory")
    require(required_tests.issubset(discovered) and passed.issubset(discovered) and
            excluded.issubset(discovered) and not passed.intersection(excluded) and
            required_tests.issubset(passed.union(excluded)) and
            required_tests.intersection(excluded).issubset(
                block.get("allowedTestExclusions", [])), "candidateTestInventory")
    jobs = inventory.get("jobs")
    require(isinstance(jobs, list) and jobs and len(jobs) <= 128 and
            all(isinstance(job, dict) for job in jobs), "candidateTestInventory")
    job_ids, assigned, job_receipts = set(), set(), {}
    for job in jobs:
        name = job.get("id")
        require(isinstance(name, str) and name and name not in job_ids and
                job.get("status") == "passed", "candidateTestInventory")
        job_ids.add(name)
        selected = unique_strings(job.get("testIDs"), "candidateTestInventory")
        require(selected and not selected.intersection(assigned),
                "candidateTestInventory")
        assigned.update(selected)
        receipt = receipt_ids([job.get("receiptID")], "candidateTestInventory")
        receipts.update(receipt)
        receipt_id = next(iter(receipt))
        require(receipt_id not in job_receipts, "candidateTestInventory")
        job_receipts[receipt_id] = job
    require(assigned == passed, "candidateTestInventory")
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
                 bool(selected) and selected.issubset(passed)),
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
    scratch = {gate_by_id[identifier].get("scratchPath") for identifier in
               ("root-native-build", "root-native-list", "root-native-test")}
    require(len(scratch) == 1 and isinstance(next(iter(scratch)), str) and
            Path(next(iter(scratch))).is_absolute() and
            next(iter(scratch)).endswith("/scratch/native-root"),
            "candidateNativeGate")

    bound_tests, unverified, corrective_commits, controls = set(), [], set(), {}
    documentation_paths = set()
    for row in rows:
        identifier = row["id"]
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
        if kind == "test":
            names = unique_strings(verification.get("testIDs"), "candidateVerification")
            require(names == set(block["findingTestBindings"].get(identifier, [])) and
                    names.issubset(passed if status == "passed" else excluded),
                    "candidateVerification")
            bound_tests.update(names)
        elif kind == "non_test":
            require(block.get("nonTestReceiptTypes", {}).get(identifier) ==
                    verification.get("receiptType"), "candidateNonTest")
        else:
            raise ValueError("candidateVerification")
        receipts.update(receipt_ids(verification.get("receiptIDs"), "candidateVerification"))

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
    require(bound_tests == required_tests, "candidateTestBindings")
    require(not set(unverified).intersection(claim.get("id") for claim in
                report.get("claims", [])), "candidateExclusions")
    return {"findings": len(rows), "requiredTests": len(required_tests),
            "passedTests": len(required_tests.intersection(passed)),
            "unverifiedFindings": sorted(unverified),
            "receiptIDs": sorted(receipts),
            "correctiveCommits": sorted(corrective_commits),
            "negativeControls": controls,
            "aggregateMutationReceiptID": next(iter(aggregate_id)),
            "negativeMatrix": negative_matrix(rows, tested, block["runID"]),
            "jobReceipts": job_receipts,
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
            set(changed) == set(manifest), "candidateSealDocumentation")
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
        require(allowed and digest(safe_file(repository, relative,
                                              "candidateSealDocumentation")) ==
                manifest[relative], "candidateSealDocumentation")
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
    """Reconcile one disjoint job's tested SHA, leaves and native raw pass lines."""
    record = read_json(path)
    expected = set(job["testIDs"])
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
                           "candidateTestInventory") == expected and
            record.get("excludedTestIDs") == [], "candidateTestInventory")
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
                leaf.get("status") == "passed", "candidateTestInventory")
        leaf_ids.add(identity)
        methods.add(method)
        if record["runner"] == "swift-testing":
            started = "◇ Test " + display + " started."
            passed = "✔ Test " + display + " passed"
            observed = any(started in line for line in lines) and any(
                passed in line for line in lines)
        elif record["runner"] == "python-unittest":
            observed = any(line.startswith(display) and line.rstrip().endswith("... ok")
                           for line in lines)
        else:
            observed = any(re.fullmatch(r"ok [1-9][0-9]* - " +
                                         re.escape(display), line.strip())
                           for line in lines)
        require(observed, "candidateTestInventory")
    require(methods == expected, "candidateTestInventory")
    if record["runner"] == "swift-testing":
        counts = re.findall(r"Test run with ([0-9]+) tests? in [0-9]+ suites? passed",
                            "\n".join(lines))
    elif record["runner"] == "python-unittest":
        counts = re.findall(r"^Ran ([0-9]+) tests? in ", "\n".join(lines),
                            flags=re.MULTILINE)
    else:
        counts = re.findall(r"^# tests ([0-9]+)$", "\n".join(lines),
                            flags=re.MULTILINE)
    require(len(counts) == 1 and int(counts[0]) == len(leaves),
            "candidateTestInventory")
    return leaf_ids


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


def validate_gate_receipt(repository, path, gate, tested, evidence_root):
    """Verify exact default/native argv, producer leaves and structured execution."""
    record = read_json(path)
    require(isinstance(record, dict), "candidateNativeGate")
    identifier = gate["id"]
    expected_argv = shlex.split(GATE_COMMANDS[identifier])
    if identifier.startswith("root-native-"):
        scratch = gate["scratchPath"]
        require(record.get("scratchPath") == scratch, "candidateNativeGate")
        expected_argv += ["--scratch-path", scratch]
        if identifier == "root-native-test":
            event_path = record.get("eventStreamPath")
            require(isinstance(event_path, str) and Path(event_path).is_absolute(),
                    "candidateNativeGate")
            expected_argv += ["--event-stream-version", "6.4",
                              "--event-stream-output-path", event_path]
    else:
        require(record.get("scratchPath") is None, "candidateNativeGate")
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
    if identifier == "root-default-test":
        return validate_job_receipt(path, {"id": gate["id"],
                                           "testIDs": gate["testIDs"]},
                                    tested, evidence_root)
    if gate["kind"] == "build":
        require(not record.get("discoveredTestIDs") and
                not record.get("executedTestIDs") and
                any("Build complete!" in line for line in lines),
                "candidateNativeGate")
        return set()
    if gate["kind"] == "list":
        leaves = unique_strings(record.get("expectedLeaves"),
                                "candidateNativeGate")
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
        return leaves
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
    require(expected, "candidateNativeGate")
    try:
        reconciled = structured_results(repository).reconcile(
            sorted(expected), events, exclusions={})
    except ValueError as error:
        raise ValueError("candidateNativeGate") from error
    require(read_json(result_path) == reconciled and
            reconciled["counts"]["executed"] > 0,
            "candidateNativeGate")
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


def validate_check_receipt(path, check_id, tested, evidence_root):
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
    all_leaves = set()
    gate_leaves = {}
    for name, entry in index.items():
        require(isinstance(name, str) and
                re.fullmatch("[A-Za-z0-9][A-Za-z0-9._-]{0,127}", name),
                "candidateSealReceipts")
        receipt = external_file(evidence_root, entry, "candidateSealReceipts")
        if name == structure["apiReceiptID"]:
            validate_api_receipt(receipt, structure["apiReceiptExpected"],
                                 evidence_root)
        check_id = structure["checkReceipts"].get(name)
        if check_id is not None:
            validate_check_receipt(receipt, check_id,
                                   structure["testedProductCommit"],
                                   evidence_root)
        job = structure["jobReceipts"].get(name)
        if job is not None:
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
                evidence_root)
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
    require(gate_leaves.get("root-native-list") and
            gate_leaves["root-native-list"] ==
                gate_leaves.get("root-native-test") and
            gate_leaves.get("root-default-test"), "candidateNativeGate")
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
