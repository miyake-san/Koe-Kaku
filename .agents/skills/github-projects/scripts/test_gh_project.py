#!/usr/bin/env python3
"""Unit tests for gh_project.py (Python 3.9+ compatible, no live network calls)."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import gh_project as gp  # noqa: E402


class ConfigTests(unittest.TestCase):
    def test_load_config_merges_local_stages(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            agents_dir = root / ".agents"
            agents_dir.mkdir(parents=True)
            (agents_dir / "github-project.json").write_text(
                json.dumps(
                    {
                        "owner": "miyake-san",
                        "repo": "miyake-san/Koe-Kaku",
                        "project_number": None,
                        "status_field": "Status",
                        "stages": {
                            "backlog": "Todo",
                            "research": "Research",
                            "in_progress": "In Progress",
                        },
                    }
                ),
                encoding="utf-8",
            )
            (agents_dir / "github-project.local.json").write_text(
                json.dumps(
                    {
                        "project_number": 7,
                        "stages": {"research": "In Progress"},
                    }
                ),
                encoding="utf-8",
            )

            cfg = gp.load_config(root)
            self.assertEqual(cfg["project_number"], 7)
            self.assertEqual(cfg["stages"]["backlog"], "Todo")
            self.assertEqual(cfg["stages"]["research"], "In Progress")
            self.assertEqual(cfg["stages"]["in_progress"], "In Progress")

    def test_load_config_legacy_fallback_and_agents_precedence(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            claude_dir = root / ".claude"
            claude_dir.mkdir(parents=True)
            (claude_dir / "github-project.json").write_text(
                json.dumps(
                    {
                        "owner": "legacy-owner",
                        "repo": "miyake-san/Koe-Kaku",
                        "project_number": 3,
                        "status_field": "Status",
                        "stages": {
                            "backlog": "Todo",
                            "research": "Research",
                        },
                    }
                ),
                encoding="utf-8",
            )
            (claude_dir / "github-project.local.json").write_text(
                json.dumps({"project_number": 4, "stages": {"research": "Discovery"}}),
                encoding="utf-8",
            )
            agents_dir = root / ".agents"
            agents_dir.mkdir(parents=True)
            (agents_dir / "github-project.local.json").write_text(
                json.dumps({"project_number": 8, "stages": {"research": "In Progress"}}),
                encoding="utf-8",
            )

            cfg = gp.load_config(root)
            self.assertEqual(cfg["owner"], "legacy-owner")
            self.assertEqual(cfg["project_number"], 8)
            self.assertEqual(cfg["stages"]["backlog"], "Todo")
            self.assertEqual(cfg["stages"]["research"], "In Progress")

    def test_require_configured_project_raises_when_null(self) -> None:
        with self.assertRaises(gp.GhError) as ctx:
            gp.require_configured_project(
                {"owner": "miyake-san", "repo": "miyake-san/Koe-Kaku", "project_number": None}
            )
        self.assertIn("rpi-setup", str(ctx.exception))


class StageAndItemTests(unittest.TestCase):
    def test_resolve_stage_mapping_six_column_board(self) -> None:
        options = ["Backlog", "Research", "Planned", "In Progress", "In Review", "Done"]
        resolved = gp.resolve_stage_mapping(options)
        self.assertEqual(
            resolved,
            {
                "backlog": "Backlog",
                "research": "Research",
                "planned": "Planned",
                "in_progress": "In Progress",
                "blocked": "In Progress",
                "in_review": "In Review",
                "qa": "In Review",
                "done": "Done",
            },
        )

    def test_resolve_stage_mapping_eight_column_board_with_blocked_and_qa(self) -> None:
        options = [
            "Backlog",
            "Research",
            "Planned",
            "In Progress",
            "Blocked",
            "In Review",
            "QA / Testing",
            "Done",
        ]
        resolved = gp.resolve_stage_mapping(options)
        self.assertEqual(
            resolved,
            {
                "backlog": "Backlog",
                "research": "Research",
                "planned": "Planned",
                "in_progress": "In Progress",
                "blocked": "Blocked",
                "in_review": "In Review",
                "qa": "QA / Testing",
                "done": "Done",
            },
        )

    def test_resolve_stage_mapping_default_three_column_board(self) -> None:
        options = ["Todo", "In Progress", "Done"]
        resolved = gp.resolve_stage_mapping(
            options,
            existing_stages={"research": "Research", "in_review": "In Review"},
        )
        self.assertEqual(
            resolved,
            {
                "backlog": "Todo",
                "research": "In Progress",
                "planned": "Todo",
                "in_progress": "In Progress",
                "blocked": "In Progress",
                "in_review": "In Progress",
                "qa": "In Progress",
                "done": "Done",
            },
        )

    def test_find_project_item_filters_repo_and_ignores_drafts(self) -> None:
        items = [
            {
                "id": "PVTI_draft",
                "content": {"type": "DraftIssue", "title": "Draft", "number": 42},
            },
            {
                "id": "PVTI_other_repo",
                "content": {
                    "type": "Issue",
                    "number": 42,
                    "repository": "other/repo",
                    "url": "https://github.com/other/repo/issues/42",
                },
            },
            {
                "id": "PVTI_match_case",
                "content": {
                    "type": "Issue",
                    "number": 42,
                    "repository": "Miyake-San/koe-kaku",
                },
            },
            {
                "id": "PVTI_url_fallback",
                "content": {
                    "type": "Issue",
                    "number": 99,
                    "url": "https://github.com/miyake-san/Koe-Kaku/issues/99",
                },
            },
        ]

        found_42 = gp.find_project_item(items, 42, "miyake-san/Koe-Kaku")
        self.assertIsNotNone(found_42)
        self.assertEqual(found_42["id"], "PVTI_match_case")

        found_99 = gp.find_project_item(items, 99, "miyake-san/Koe-Kaku")
        self.assertIsNotNone(found_99)
        self.assertEqual(found_99["id"], "PVTI_url_fallback")

        self.assertIsNone(gp.find_project_item(items, 100, "miyake-san/Koe-Kaku"))


class TaskChecklistTests(unittest.TestCase):
    def test_parse_tasks_input_normalizes_formats(self) -> None:
        raw = [
            "# Heading ignored",
            "",
            "- [ ] Phase 1: Add config",
            "- [x] Phase 2: Add CLI",
            "* Phase 3: Add tests",
            "4. Phase 4: Ship PR",
            "Plain task line",
        ]
        self.assertEqual(
            gp.parse_tasks_input(raw),
            [
                ("Phase 1: Add config", False),
                ("Phase 2: Add CLI", True),
                ("Phase 3: Add tests", False),
                ("Phase 4: Ship PR", False),
                ("Plain task line", False),
            ],
        )

    def test_upsert_parse_and_toggle_tasks(self) -> None:
        original_body = "## Problem\nNeed better dictation retry.\n\n## Notes\nKeep parity."
        tasks = [
            ("Phase 1: Add state guard", False),
            ("Phase 2: Add regression test", False),
            ("Phase 3: Verify App Store build", False),
        ]

        with_block = gp.upsert_task_block(original_body, tasks)
        self.assertIn("## Problem", with_block)
        self.assertIn("## Notes", with_block)
        self.assertIn(gp.TASK_START, with_block)
        self.assertIn(gp.TASK_END, with_block)

        parsed = gp.parse_task_block(with_block)
        self.assertEqual(len(parsed), 3)
        self.assertFalse(parsed[0]["done"])

        # Replace existing block preserves surrounding text
        replaced = gp.upsert_task_block(with_block, [("Only task", True)])
        self.assertEqual(replaced.count(gp.TASK_START), 1)
        self.assertIn("## Notes\nKeep parity.", replaced)
        self.assertEqual(gp.parse_task_block(replaced), [{"index": 1, "text": "Only task", "done": True}])

        # Check by 1-based index
        body1, matched1 = gp.set_task_checked(with_block, "1", done=True)
        self.assertTrue(matched1["done"])
        self.assertTrue(gp.parse_task_block(body1)[0]["done"])

        # Check by unique substring
        body2, matched2 = gp.set_task_checked(body1, "regression test", done=True)
        self.assertEqual(matched2["index"], 2)
        self.assertTrue(gp.parse_task_block(body2)[1]["done"])

        # Undo by index
        body3, matched3 = gp.set_task_checked(body2, "1", done=False)
        self.assertFalse(matched3["done"])
        self.assertFalse(gp.parse_task_block(body3)[0]["done"])

        # Ambiguous and missing errors
        with self.assertRaises(gp.GhError):
            gp.set_task_checked(with_block, "Phase", done=True)
        with self.assertRaises(gp.GhError):
            gp.set_task_checked(with_block, "nonexistent", done=True)
        with self.assertRaises(gp.GhError):
            gp.set_task_checked(with_block, "99", done=True)


class MockedCommandTests(unittest.TestCase):
    def _write_base_config(self, root: Path, project_number: int | None = 5) -> None:
        agents_dir = root / ".agents"
        agents_dir.mkdir(parents=True, exist_ok=True)
        (agents_dir / "github-project.json").write_text(
            json.dumps(
                {
                    "owner": "miyake-san",
                    "repo": "miyake-san/Koe-Kaku",
                    "project_number": project_number,
                    "status_field": "Status",
                    "stages": {
                        "backlog": "Todo",
                        "research": "Research",
                        "planned": "Planned",
                        "in_progress": "In Progress",
                        "in_review": "In Review",
                        "done": "Done",
                    },
                }
            ),
            encoding="utf-8",
        )

    def test_cmd_setup_existing_board(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write_base_config(root, project_number=None)

            def fake_run_gh(args, expect_json=True, input_text=None):
                if args[:2] == ["project", "view"]:
                    return {"id": "PVT_5", "number": 5, "title": "Koe-Kaku Board"}
                if args[:2] == ["project", "field-list"]:
                    return {
                        "fields": [
                            {
                                "id": "PVTF_status",
                                "name": "Status",
                                "options": [
                                    {"id": "opt1", "name": "Todo"},
                                    {"id": "opt2", "name": "In Progress"},
                                    {"id": "opt3", "name": "Done"},
                                ],
                            }
                        ]
                    }
                raise AssertionError(f"Unexpected gh call: {args}")

            ns = SimpleNamespace(
                owner=None,
                repo=None,
                project=5,
                create=False,
                title=None,
                status_field=None,
                local=False,
            )
            with patch.object(gp, "run_gh", side_effect=fake_run_gh):
                res = gp.cmd_setup(ns, root)

            self.assertEqual(res["project_title"], "Koe-Kaku Board")
            self.assertEqual(res["resolved_stages"]["research"], "In Progress")
            saved = gp.load_config(root)
            self.assertEqual(saved["project_number"], 5)

    def test_cmd_setup_create_board(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write_base_config(root, project_number=None)
            calls = []

            def fake_run_gh(args, expect_json=True, input_text=None):
                calls.append(args)
                if args[:2] == ["project", "create"]:
                    return {"id": "PVT_9", "number": 9, "title": "New RPI Board"}
                if args[:2] == ["project", "link"]:
                    return ""
                if args[:2] == ["project", "field-list"]:
                    return {
                        "fields": [
                            {
                                "id": "PVTF_status",
                                "name": "Status",
                                "options": [
                                    {"id": "opt1", "name": "Todo"},
                                    {"id": "opt2", "name": "In Progress"},
                                    {"id": "opt3", "name": "Done"},
                                ],
                            }
                        ]
                    }
                raise AssertionError(f"Unexpected gh call: {args}")

            ns = SimpleNamespace(
                owner=None,
                repo=None,
                project=None,
                create=True,
                title="New RPI Board",
                status_field=None,
                local=True,
            )
            with patch.object(gp, "run_gh", side_effect=fake_run_gh):
                res = gp.cmd_setup(ns, root)

            self.assertEqual(res["config"]["project_number"], 9)
            self.assertTrue((root / ".agents/github-project.local.json").exists())
            self.assertTrue(any(c[:2] == ["project", "link"] for c in calls))

    def test_cmd_move_existing_and_autoadd_and_unknown_status(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write_base_config(root, project_number=5)

            # 1. Existing item
            calls_existing = []

            def fake_existing(args, expect_json=True, input_text=None):
                calls_existing.append(args)
                if args[:2] == ["project", "view"]:
                    return {"id": "PVT_5"}
                if args[:2] == ["project", "field-list"]:
                    return {
                        "fields": [
                            {
                                "id": "PVTF_status",
                                "name": "Status",
                                "options": [
                                    {"id": "opt_todo", "name": "Todo"},
                                    {"id": "opt_prog", "name": "In Progress"},
                                ],
                            }
                        ]
                    }
                if args[:2] == ["project", "item-list"]:
                    return {
                        "items": [
                            {
                                "id": "PVTI_12",
                                "status": "Todo",
                                "content": {
                                    "type": "Issue",
                                    "number": 12,
                                    "repository": "miyake-san/Koe-Kaku",
                                },
                            }
                        ]
                    }
                if args[:2] == ["project", "item-edit"]:
                    return {"id": "PVTI_12"}
                raise AssertionError(f"Unexpected gh call: {args}")

            with patch.object(gp, "run_gh", side_effect=fake_existing):
                res = gp.cmd_move(SimpleNamespace(issue_number=12, stage="in_progress", status=None), root)
            self.assertEqual(res["status"], "In Progress")
            self.assertFalse(res["added_to_project"])

            # 2. Missing item -> auto-adds via item-add
            def fake_autoadd(args, expect_json=True, input_text=None):
                if args[:2] == ["project", "view"]:
                    return {"id": "PVT_5"}
                if args[:2] == ["project", "field-list"]:
                    return {
                        "fields": [
                            {
                                "id": "PVTF_status",
                                "name": "Status",
                                "options": [{"id": "opt_todo", "name": "Todo"}],
                            }
                        ]
                    }
                if args[:2] == ["project", "item-list"]:
                    return {"items": []}
                if args[:2] == ["issue", "view"]:
                    return {"url": "https://github.com/miyake-san/Koe-Kaku/issues/77"}
                if args[:2] == ["project", "item-add"]:
                    return {"id": "PVTI_77"}
                if args[:2] == ["project", "item-edit"]:
                    return {"id": "PVTI_77"}
                raise AssertionError(f"Unexpected gh call: {args}")

            with patch.object(gp, "run_gh", side_effect=fake_autoadd):
                res2 = gp.cmd_move(SimpleNamespace(issue_number=77, stage=None, status="Todo"), root)
            self.assertTrue(res2["added_to_project"])
            self.assertEqual(res2["item_id"], "PVTI_77")

            # 3. Unknown status raises GhError
            with patch.object(gp, "run_gh", side_effect=fake_existing):
                with self.assertRaises(gp.GhError):
                    gp.cmd_move(SimpleNamespace(issue_number=12, stage=None, status="Nonexistent"), root)

    def test_cmd_tasks_set_and_check_pass_body_via_stdin(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._write_base_config(root, project_number=5)
            stored_body = "Initial description"
            edit_inputs = []

            def fake_run_gh(args, expect_json=True, input_text=None):
                nonlocal stored_body
                if args[:2] == ["issue", "view"]:
                    return {"body": stored_body}
                if args[:2] == ["issue", "edit"]:
                    self.assertIn("--body-file", args)
                    self.assertEqual(args[args.index("--body-file") + 1], "-")
                    self.assertIsNotNone(input_text)
                    edit_inputs.append(input_text)
                    stored_body = input_text
                    return ""
                raise AssertionError(f"Unexpected gh call: {args}")

            with patch.object(gp, "run_gh", side_effect=fake_run_gh):
                res_set = gp.cmd_tasks_set(
                    SimpleNamespace(
                        issue_number=15,
                        file=None,
                        task=["Phase 1: Research", "Phase 2: Implement"],
                    ),
                    root,
                )
                self.assertEqual(len(res_set["tasks"]), 2)
                self.assertIn("Initial description", stored_body)

                res_check = gp.cmd_tasks_check(
                    SimpleNamespace(issue_number=15, selector="2", undo=False), root
                )
                self.assertTrue(res_check["updated"]["done"])
                self.assertTrue(res_check["tasks"][1]["done"])
                self.assertEqual(len(edit_inputs), 2)


if __name__ == "__main__":
    unittest.main()
