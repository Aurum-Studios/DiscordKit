# copyright:begin
# File: Tools/ci/test_youtrack_knowledge_base.py
# Created by Carson Rau.
# Copyright (c) 2026 Aurum Studios.
# https://aurum-studios.com
# copyright:end

"""Exercise offline Knowledge Base migrations against committed Git fixtures."""

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parents[2] / "Scripts"
PLAN = "Docs/Plans/DKIT-7.md"
RUN = "Docs/Tasks/DKIT-7/run-1"
INITIALIZATION = "Docs/Repository-Initialization.md"
LEGACY_INITIALIZATION = "Docs/Plans/Repository-Initialization.md"
NAMESPACE = "b467fa11-3125-59c2-86af-f22bd630eaf4"
HISTORY = "group:project-history"
HISTORY_URL = "https://issues.example.invalid/articles/DKIT-A-1"


class KnowledgeBaseMigrationTests(unittest.TestCase):
    """Check approval paths and retained article identities without connector calls."""

    def setUp(self):
        """Configure a disposable Git repository and an approved guide inventory."""
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        self.git("init", "-q", "--template=")
        self.home = self.root / ".git/air-workflow/youtrack-kb-v1"
        self.configuration = {
            "identity": {"uuid": NAMESPACE},
            "tracker": {"mode": "youtrack", "project_key": "DKIT"},
            "knowledge_base": {"enabled": True, "layout": "project", "root_title": "Documentation",
                               "permitted_groups": ["DiscordKit Team"], "permitted_users": []},
        }
        self.write(".air/project.json", json.dumps(self.configuration))
        self.write("README.md", "# Guide\n")
        self.set_guides({"path": "README.md", "section": "guides", "title": "Guide"})

    def write(self, filename, contents):
        """Write UTF-8 fixture content and create any owning fixture directories."""
        path = self.root / filename
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(contents, encoding="utf-8")

    def git(self, *args):
        """Run a bounded Git command against the disposable repository only."""
        return subprocess.check_output(["git", *args], cwd=self.root, text=True, timeout=15).strip()

    def commit(self):
        """Commit a fixture checkpoint and return its full revision."""
        self.git("add", ".")
        self.git("-c", "user.name=CI", "-c", "user.email=ci@example.invalid",
                 "-c", "commit.gpgsign=false", "commit", "-qm", "Fixture checkpoint")
        return self.git("rev-parse", "HEAD")

    def cli(self, script, command, *args):
        """Invoke the normal offline helper entry point against the fixture root."""
        return subprocess.run([sys.executable, str(SCRIPTS / script), command, "--root",
                               str(self.root), *args], capture_output=True, text=True, timeout=30)

    def set_guides(self, *sources):
        """Select which fixture pages are eligible for project publication."""
        self.write(".air/youtrack/project-guides.json", json.dumps({"version": 1, "sources": sources}))

    def set_baseline(self, articles, urls):
        """Seed a verified local publication receipt without sending anything to YouTrack."""
        binding = {"project": "DKIT", "namespace_uuid": NAMESPACE, "layout": "project",
                   "permitted_groups": ["DiscordKit Team"], "permitted_users": []}
        history = {"id": "DKIT-A-1", "summary": "Project History", "parent": None}
        baseline = {"binding": binding, "articles": {HISTORY: history, **articles},
                    "urls": {HISTORY: HISTORY_URL, **urls}, "files": {}}
        self.write(self.home.relative_to(self.root) / "baseline.json", json.dumps(baseline))

    def prepare_task(self, approved, candidate):
        """Read the plan approved for a specific task from committed Git content."""
        payload = {"issueId": "DKIT-7", "runId": "run-1", "approvedPlanCommit": approved,
                   "candidateCommit": candidate, "stage": "Implementation", "progress": "Candidate checkpoint"}
        return self.cli("youtrack_kb_task.py", "prepare", "--issue", "DKIT-7", "--payload", json.dumps(payload))

    def test_approved_plan_reads_the_committed_path_for_each_marker(self):
        """Select canonical and historical plans even when both exist or the checkout has edits."""
        self.set_baseline({}, {})
        self.write(PLAN, "# Canonical plan\n")
        self.write(RUN + "/PLAN.md", "# Historical plan\n")
        approved = self.commit()
        for suffix, expected in ((" " + PLAN, "# Canonical plan\n"), ("", "# Historical plan\n")):
            with self.subTest(suffix=suffix):
                self.write(RUN + "/STATE.md", f"Knowledge Base plan approval: {approved}{suffix}\n")
                candidate = self.commit()
                self.write(PLAN, "Uncommitted replacement\n")
                result = self.prepare_task(approved, candidate)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual(json.loads(result.stdout)["plan"], expected)

    def test_rejects_unbound_or_unavailable_canonical_approval(self):
        """Refuse a different or duplicate marker and require the named source in the approved commit."""
        self.set_baseline({}, {})
        self.write(RUN + "/PLAN.md", "# Historical plan\n")
        approved = self.commit()
        marker = f"Knowledge Base plan approval: {approved}"
        for receipt, expected in (
                (marker + " Docs/Plans/DKIT-8.md\n", "exact committed plan approval"),
                (f"{marker} {PLAN}\n{marker}\n", "exact committed plan approval"),
                (f"{marker} {PLAN}\n", "Missing committed regular task file: " + PLAN)):
            with self.subTest(receipt=receipt):
                self.write(RUN + "/STATE.md", receipt)
                self.write(PLAN, "# Added after approval\n")
                result = self.prepare_task(approved, self.commit())
                self.assertEqual(result.returncode, 1)
                self.assertIn(expected, result.stderr)

    def test_curated_initialization_move_reuses_article_and_rewrites_links(self):
        """Plan the moved source under its verified remote ID and use that URL in render output."""
        guide = {"path": "README.md", "section": "guides", "title": "Guide"}
        initialization = {"path": INITIALIZATION, "section": "project-history", "title": "Repository Initialization"}
        self.set_guides(guide, initialization)
        self.write(INITIALIZATION, "# Repository Initialization\n")
        self.write("README.md", f"# Guide\n\n[Initialization]({INITIALIZATION})\n")
        self.commit()
        stable_key = "file:" + LEGACY_INITIALIZATION
        remote = "https://issues.example.invalid/articles/DKIT-A-2"
        self.set_baseline({stable_key: {"id": "DKIT-A-2", "summary": initialization["title"],
                                        "parent": HISTORY}}, {stable_key: remote})
        prepared = self.cli("youtrack_knowledge_base.py", "prepare")
        self.assertEqual(prepared.returncode, 0, prepared.stderr)
        run = json.loads(prepared.stdout)["run"]
        article = self.cli("youtrack_knowledge_base.py", "plan", "--run", run, "--key", stable_key)
        self.assertEqual(article.returncode, 0, article.stderr)
        planned = json.loads(article.stdout)
        self.assertEqual((planned["id"], planned["path"]), ("DKIT-A-2", INITIALIZATION))
        guide_article = self.cli("youtrack_knowledge_base.py", "plan", "--run", run, "--key", "file:README.md")
        self.assertEqual(guide_article.returncode, 0, guide_article.stderr)
        self.assertIn(f"[Initialization]({remote})", json.loads(guide_article.stdout)["content"])

    def test_curated_paths_cannot_share_an_article_key(self):
        """Reject duplicate curated identities while allowing separate paths in repository layout."""
        self.set_guides({"path": INITIALIZATION, "section": "project-history", "title": "New"},
                        {"path": LEGACY_INITIALIZATION, "section": "project-history", "title": "Original"})
        self.write(INITIALIZATION, "# New\n")
        self.write(LEGACY_INITIALIZATION, "# Original\n")
        self.commit()
        duplicate = self.cli("youtrack_knowledge_base.py", "verify")
        self.assertEqual(duplicate.returncode, 1)
        self.assertIn("duplicates an article identity", duplicate.stderr)
        self.configuration["knowledge_base"]["layout"] = "repository"
        self.write(".air/project.json", json.dumps(self.configuration))
        self.commit()
        prepared = self.cli("youtrack_knowledge_base.py", "prepare")
        self.assertEqual(prepared.returncode, 0, prepared.stderr)
        catalog = self.cli("youtrack_knowledge_base.py", "catalog", "--run", json.loads(prepared.stdout)["run"])
        self.assertEqual(catalog.returncode, 0, catalog.stderr)
        keys = {item["key"] for item in json.loads(catalog.stdout)["articles"]}
        self.assertTrue({"file:" + INITIALIZATION, "file:" + LEGACY_INITIALIZATION}.issubset(keys))
