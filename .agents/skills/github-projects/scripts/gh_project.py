#!/usr/bin/env python3
"""Manage GitHub Issues, RPI task checklists, and GitHub Projects v2 via gh CLI."""

from __future__ import annotations

import argparse
import copy
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

TASK_START = "<!-- rpi-tasks:start -->"
TASK_END = "<!-- rpi-tasks:end -->"
DEFAULT_CONFIG_PATH = Path(".agents/github-project.json")
LOCAL_CONFIG_PATH = Path(".agents/github-project.local.json")
LEGACY_CONFIG_PATH = Path(".claude/github-project.json")
LEGACY_LOCAL_CONFIG_PATH = Path(".claude/github-project.local.json")

STAGE_FALLBACKS: dict[str, list[str]] = {
    "backlog": ["Backlog", "Todo", "To Do", "Ready"],
    "research": ["Research", "Discovery", "In Progress", "Todo", "To Do"],
    "planned": ["Planned", "Ready", "Todo", "To Do", "In Progress"],
    "in_progress": ["In Progress", "Doing", "Active"],
    "blocked": ["Blocked", "On Hold", "Waiting", "In Progress"],
    "in_review": ["In Review", "Review", "In Progress"],
    "qa": ["QA / Testing", "QA", "Testing", "In Review", "In Progress"],
    "done": ["Done", "Completed", "Closed"],
}

CARD_TYPES: dict[str, tuple[str, str]] = {
    "epic": ("Epic", "epic"),
    "feature": ("Feature", "feature"),
    "bug": ("Bug", "bug"),
    "spike": ("Spike", "spike"),
    "adr": ("ADR", "adr"),
    "rfc": ("RFC", "rfc"),
    "chore": ("Chore", "chore"),
}

CHECKBOX_RE = re.compile(r"^\s*[-*]\s+\[([ xX])\]\s+(.+?)\s*$")
BULLET_OR_NUM_RE = re.compile(r"^\s*(?:[-*]|\d+[.)])\s+(.+?)\s*$")
HEADING_LINE_RE = re.compile(r"^\s*(#{1,6}\s+.+?)\s*$")
ISSUE_URL_RE = re.compile(r"/issues/(\d+)(?:[/?#].*)?$")


class GhError(RuntimeError):
    """Raised when configuration, input validation, or gh CLI execution fails."""


def find_repo_root(start: Path | None = None) -> Path:
    """Locate the repository root containing .agents/github-project.json, legacy config, or .git."""
    origin = (start or Path.cwd()).resolve()
    for candidate in (origin, *origin.parents):
        if (
            (candidate / DEFAULT_CONFIG_PATH).exists()
            or (candidate / LEGACY_CONFIG_PATH).exists()
            or (candidate / ".git").exists()
        ):
            return candidate
    return Path(__file__).resolve().parents[4]


def _merge_config_file(config: dict[str, Any], path: Path) -> None:
    if not path.exists():
        return
    with path.open("r", encoding="utf-8") as fh:
        override: dict[str, Any] = json.load(fh)
    base_stages = dict(config.get("stages") or {})
    override_stages = override.get("stages")
    for key, value in override.items():
        if key == "stages" and isinstance(value, dict):
            base_stages.update(value)
        else:
            config[key] = value
    if isinstance(override_stages, dict) or base_stages:
        config["stages"] = base_stages


def load_config(repo_root: Path) -> dict[str, Any]:
    """Load base GitHub Project config and deep-merge local overrides if present."""
    base_path = repo_root / DEFAULT_CONFIG_PATH
    if not base_path.exists():
        legacy_path = repo_root / LEGACY_CONFIG_PATH
        if legacy_path.exists():
            base_path = legacy_path
        else:
            raise GhError(f"Missing config file: {base_path}")

    with base_path.open("r", encoding="utf-8") as fh:
        config: dict[str, Any] = json.load(fh)

    _merge_config_file(config, repo_root / LEGACY_LOCAL_CONFIG_PATH)
    _merge_config_file(config, repo_root / LOCAL_CONFIG_PATH)

    return config


def save_config(repo_root: Path, config: dict[str, Any], local: bool = False) -> Path:
    """Persist project configuration to base or local JSON file."""
    target = repo_root / (LOCAL_CONFIG_PATH if local else DEFAULT_CONFIG_PATH)
    target.parent.mkdir(parents=True, exist_ok=True)
    with target.open("w", encoding="utf-8") as fh:
        json.dump(config, fh, indent=2)
        fh.write("\n")
    return target


def require_repo(config: dict[str, Any]) -> str:
    """Validate and return configured owner/repo string."""
    repo = config.get("repo")
    if not isinstance(repo, str) or not repo.strip() or "/" not in repo:
        raise GhError("Missing or invalid 'repo' in .agents/github-project.json.")
    return repo.strip()


def require_configured_project(config: dict[str, Any]) -> tuple[str, str, int]:
    """Validate owner, repo, and configured project_number."""
    owner = config.get("owner")
    repo = require_repo(config)
    project_number = config.get("project_number")
    if not isinstance(owner, str) or not owner.strip():
        raise GhError("Missing 'owner' in .agents/github-project.json. Run rpi-setup.")
    if isinstance(project_number, bool) or not isinstance(project_number, int) or project_number <= 0:
        raise GhError(
            "GitHub Project is not configured yet (project_number is null). "
            "Run rpi-setup or `gh_project.py setup --project <number>` first."
        )
    return owner.strip(), repo, project_number


def resolve_stage_mapping(
    available_options: list[str], existing_stages: dict[str, str] | None = None
) -> dict[str, str]:
    """Map canonical RPI stages onto actual single-select option names on the board."""
    if not available_options:
        raise GhError("Target status field has no single-select options.")

    by_lower: dict[str, str] = {}
    for opt in available_options:
        by_lower.setdefault(opt.lower(), opt)

    existing = existing_stages or {}
    resolved: dict[str, str] = {}

    for stage, fallbacks in STAGE_FALLBACKS.items():
        chosen: str | None = None
        existing_name = existing.get(stage)
        if isinstance(existing_name, str) and existing_name.lower() in by_lower:
            chosen = by_lower[existing_name.lower()]
        else:
            for candidate in fallbacks:
                if candidate.lower() in by_lower:
                    chosen = by_lower[candidate.lower()]
                    break
        if chosen is None:
            chosen = available_options[0]
        resolved[stage] = chosen

    return resolved


def find_status_field(fields: list[dict[str, Any]], preferred_name: str = "Status") -> dict[str, Any]:
    """Locate the single-select status field and its options."""
    single_select_fields = [
        field
        for field in fields
        if isinstance(field.get("options"), list) and len(field.get("options", [])) > 0
    ]
    preferred_lower = preferred_name.strip().lower()

    for field in single_select_fields:
        if str(field.get("name", "")).strip().lower() == preferred_lower:
            return field

    if preferred_lower != "status":
        for field in single_select_fields:
            if str(field.get("name", "")).strip().lower() == "status":
                return field

    available_names = [str(f.get("name", "")) for f in single_select_fields]
    raise GhError(
        f"Single-select field '{preferred_name}' not found. Available single-select fields: {available_names}"
    )


def find_project_item(
    items: list[dict[str, Any]], issue_number: int, repo: str
) -> dict[str, Any] | None:
    """Find the project board item corresponding to issue_number in repo."""
    repo_lower = repo.strip().lower()
    url_suffix = f"/{repo_lower}/issues/{issue_number}"

    for item in items:
        content = item.get("content")
        if not isinstance(content, dict):
            continue
        if content.get("type") == "DraftIssue":
            continue
        if content.get("number") != issue_number:
            continue
        item_repo = str(content.get("repository") or "").strip().lower()
        item_url = str(content.get("url") or "").strip().lower()
        if item_repo == repo_lower or item_url.endswith(url_suffix):
            return item
    return None


def _extract_block_bounds(body: str) -> tuple[int, int] | None:
    start_idx = body.find(TASK_START)
    if start_idx == -1:
        return None
    end_idx = body.find(TASK_END, start_idx + len(TASK_START))
    if end_idx == -1:
        return None
    return start_idx, end_idx + len(TASK_END)


def parse_task_block(body: str) -> list[dict[str, Any]]:
    """Parse managed RPI checklist items between TASK_START and TASK_END markers."""
    bounds = _extract_block_bounds(body or "")
    if bounds is None:
        return []
    start_idx, end_idx = bounds
    inner = body[start_idx + len(TASK_START) : end_idx - len(TASK_END)]
    tasks: list[dict[str, Any]] = []
    for line in inner.splitlines():
        match = CHECKBOX_RE.match(line)
        if not match:
            continue
        done = match.group(1).lower() == "x"
        text = match.group(2).strip()
        tasks.append({"index": len(tasks) + 1, "text": text, "done": done})
    return tasks


def upsert_task_block(
    body: str, tasks: list[tuple[str, bool]], heading: str = "## RPI Tasks"
) -> str:
    """Insert or replace the managed RPI task checklist block in an issue body."""
    lines = [TASK_START, heading, ""]
    for text, done in tasks:
        mark = "x" if done else " "
        lines.append(f"- [{mark}] {text.strip()}")
    lines.append(TASK_END)
    block = "\n".join(lines)

    current = body or ""
    bounds = _extract_block_bounds(current)
    if bounds is not None:
        start_idx, end_idx = bounds
        prefix = current[:start_idx]
        suffix = current[end_idx:]
        return f"{prefix}{block}{suffix}"

    stripped = current.rstrip()
    if not stripped:
        return f"{block}\n"
    return f"{stripped}\n\n{block}\n"


def _detect_existing_heading(body: str, default: str = "## RPI Tasks") -> str:
    bounds = _extract_block_bounds(body or "")
    if bounds is None:
        return default
    start_idx, end_idx = bounds
    inner = body[start_idx + len(TASK_START) : end_idx - len(TASK_END)]
    for line in inner.splitlines():
        m = HEADING_LINE_RE.match(line)
        if m:
            return m.group(1)
    return default


def set_task_checked(
    body: str, selector: str, done: bool
) -> tuple[str, dict[str, Any]]:
    """Toggle a checklist item by 1-based index or unique case-insensitive substring."""
    tasks = parse_task_block(body)
    if not tasks:
        raise GhError("No RPI task checklist found in issue body. Run `tasks-set` first.")

    needle = selector.strip()
    if not needle:
        raise GhError("Task selector cannot be empty.")

    matched: dict[str, Any] | None = None
    if needle.isdigit():
        idx = int(needle)
        if idx < 1 or idx > len(tasks):
            raise GhError(f"Task index {idx} out of range (1..{len(tasks)}).")
        matched = tasks[idx - 1]
    else:
        needle_lower = needle.lower()
        candidates = [t for t in tasks if needle_lower in t["text"].lower()]
        if not candidates:
            raise GhError(f"No task matching '{selector}'.")
        if len(candidates) > 1:
            matches_preview = ", ".join(f"#{t['index']}: {t['text']}" for t in candidates)
            raise GhError(f"Task selector '{selector}' is ambiguous ({matches_preview}).")
        matched = candidates[0]

    new_pairs: list[tuple[str, bool]] = []
    updated_task: dict[str, Any] = {}
    for task in tasks:
        is_target = task["index"] == matched["index"]
        new_done = done if is_target else bool(task["done"])
        new_pairs.append((str(task["text"]), new_done))
        if is_target:
            updated_task = {"index": task["index"], "text": task["text"], "done": new_done}

    heading = _detect_existing_heading(body)
    updated_body = upsert_task_block(body, new_pairs, heading=heading)
    return updated_body, updated_task


def parse_tasks_input(raw_lines: list[str]) -> list[tuple[str, bool]]:
    """Normalize plain text lines or Markdown checklist lines into (text, done) tuples."""
    parsed: list[tuple[str, bool]] = []
    for raw in raw_lines:
        line = raw.strip()
        if not line or line.startswith("#") or line.startswith("<!--"):
            continue
        cb_match = CHECKBOX_RE.match(line)
        if cb_match:
            parsed.append((cb_match.group(2).strip(), cb_match.group(1).lower() == "x"))
            continue
        bullet_match = BULLET_OR_NUM_RE.match(line)
        if bullet_match:
            parsed.append((bullet_match.group(1).strip(), False))
            continue
        parsed.append((line, False))
    return parsed


def _format_gh_error(args: list[str], stderr: str, stdout: str, returncode: int) -> str:
    details = (stderr or stdout or "").strip()
    hint = ""
    lowered = details.lower()
    if any(
        marker in lowered
        for marker in (
            "read:project",
            "missing required scope",
            "insufficient",
            "scope",
            "forbidden",
            "authentication",
        )
    ):
        hint = " Hint: run `gh auth refresh -s project,read:project`."
    cmd_str = "gh " + " ".join(args)
    return f"`{cmd_str}` failed (exit {returncode}): {details}{hint}".strip()


def run_gh(
    args: list[str], expect_json: bool = True, input_text: str | None = None
) -> Any:
    """Execute a gh CLI command and optionally decode its JSON output."""
    try:
        proc = subprocess.run(
            ["gh", *args],
            input=input_text,
            text=True,
            capture_output=True,
            check=False,
        )
    except FileNotFoundError as exc:
        raise GhError("`gh` CLI was not found in PATH.") from exc

    if proc.returncode != 0:
        raise GhError(_format_gh_error(args, proc.stderr, proc.stdout, proc.returncode))

    if not expect_json:
        return proc.stdout

    raw = proc.stdout.strip()
    if not raw:
        raise GhError(f"`gh {' '.join(args)}` returned empty output where JSON was expected.")
    try:
        return json.loads(raw)
    except json.JSONDecodeError as exc:
        raise GhError(f"Failed to parse JSON from `gh {' '.join(args)}`: {exc}") from exc


def _extract_item_status(item: dict[str, Any], status_field_name: str) -> str | None:
    if isinstance(item.get("status"), str):
        return item["status"]
    target_key = status_field_name.strip().lower()
    for key, val in item.items():
        if key.strip().lower() == target_key:
            if isinstance(val, str):
                return val
            if isinstance(val, dict) and isinstance(val.get("name"), str):
                return val["name"]
    return None


def _resolve_option_by_name(
    field: dict[str, Any], target_status: str
) -> tuple[str, str]:
    target_lower = target_status.strip().lower()
    options = field.get("options") or []
    for opt in options:
        name = str(opt.get("name", ""))
        if name.strip().lower() == target_lower:
            return str(opt["id"]), name
    available = [str(opt.get("name", "")) for opt in options]
    raise GhError(
        f"Status '{target_status}' not found in field '{field.get('name')}'. "
        f"Available options: {available}"
    )


def _move_issue_on_board(
    config: dict[str, Any], issue_number: int, target_status: str
) -> dict[str, Any]:
    owner, repo, project_number = require_configured_project(config)
    status_field_name = str(config.get("status_field") or "Status")

    project = run_gh(
        ["project", "view", str(project_number), "--owner", owner, "--format", "json"]
    )
    project_id = str(project["id"])

    fields_data = run_gh(
        ["project", "field-list", str(project_number), "--owner", owner, "--format", "json"]
    )
    field = find_status_field(fields_data.get("fields", []), status_field_name)
    option_id, option_name = _resolve_option_by_name(field, target_status)

    items_data = run_gh(
        [
            "project",
            "item-list",
            str(project_number),
            "--owner",
            owner,
            "--limit",
            "200",
            "--format",
            "json",
        ]
    )
    item = find_project_item(items_data.get("items", []), issue_number, repo)
    added_to_project = False
    if item is None:
        issue = run_gh(["issue", "view", str(issue_number), "--repo", repo, "--json", "url"])
        issue_url = str(issue["url"])
        added = run_gh(
            [
                "project",
                "item-add",
                str(project_number),
                "--owner",
                owner,
                "--url",
                issue_url,
                "--format",
                "json",
            ]
        )
        item_id = str(added["id"])
        added_to_project = True
    else:
        item_id = str(item["id"])

    run_gh(
        [
            "project",
            "item-edit",
            "--id",
            item_id,
            "--project-id",
            project_id,
            "--field-id",
            str(field["id"]),
            "--single-select-option-id",
            option_id,
            "--format",
            "json",
        ]
    )
    return {
        "issue_number": issue_number,
        "item_id": item_id,
        "status": option_name,
        "added_to_project": added_to_project,
    }


def _resolve_card_type(raw_type: str) -> tuple[str, str]:
    key = raw_type.strip().lower()
    if key not in CARD_TYPES:
        raise GhError(f"Unknown card type '{raw_type}'. Valid types: {sorted(CARD_TYPES.keys())}")
    return CARD_TYPES[key]


def _set_card_type_on_board(
    config: dict[str, Any], issue_number: int, raw_type: str, item_id: str | None = None
) -> dict[str, Any]:
    owner, repo, project_number = require_configured_project(config)
    display_name, label_name = _resolve_card_type(raw_type)
    type_field_name = str(config.get("type_field") or "Card Type")

    run_gh(
        ["issue", "edit", str(issue_number), "--repo", repo, "--add-label", label_name],
        expect_json=False,
    )

    project = run_gh(
        ["project", "view", str(project_number), "--owner", owner, "--format", "json"]
    )
    project_id = str(project["id"])
    fields_data = run_gh(
        ["project", "field-list", str(project_number), "--owner", owner, "--format", "json"]
    )
    type_field = next(
        (
            f
            for f in fields_data.get("fields", [])
            if str(f.get("name", "")).strip().lower() == type_field_name.strip().lower()
            and isinstance(f.get("options"), list)
        ),
        None,
    )
    if type_field is None:
        return {
            "issue_number": issue_number,
            "card_type": display_name,
            "label": label_name,
            "board_field_updated": False,
        }

    option_id, option_name = _resolve_option_by_name(type_field, display_name)
    resolved_item_id = item_id
    if resolved_item_id is None:
        items_data = run_gh(
            [
                "project",
                "item-list",
                str(project_number),
                "--owner",
                owner,
                "--limit",
                "200",
                "--format",
                "json",
            ]
        )
        item = find_project_item(items_data.get("items", []), issue_number, repo)
        if item is None:
            issue = run_gh(["issue", "view", str(issue_number), "--repo", repo, "--json", "url"])
            added = run_gh(
                [
                    "project",
                    "item-add",
                    str(project_number),
                    "--owner",
                    owner,
                    "--url",
                    str(issue["url"]),
                    "--format",
                    "json",
                ]
            )
            resolved_item_id = str(added["id"])
        else:
            resolved_item_id = str(item["id"])

    run_gh(
        [
            "project",
            "item-edit",
            "--id",
            resolved_item_id,
            "--project-id",
            project_id,
            "--field-id",
            str(type_field["id"]),
            "--single-select-option-id",
            option_id,
            "--format",
            "json",
        ]
    )
    return {
        "issue_number": issue_number,
        "item_id": resolved_item_id,
        "card_type": option_name,
        "label": label_name,
        "board_field_updated": True,
    }


def _link_subissue(repo: str, parent_number: int, child_number: int) -> dict[str, Any]:
    child = run_gh(["api", f"repos/{repo}/issues/{child_number}"])
    child_id = child.get("id")
    if not isinstance(child_id, int):
        raise GhError(f"Could not resolve numeric issue ID for #{child_number}.")
    run_gh(
        [
            "api",
            "-X",
            "POST",
            f"repos/{repo}/issues/{parent_number}/sub_issues",
            "-F",
            f"sub_issue_id={child_id}",
        ]
    )
    return {
        "parent_issue": parent_number,
        "child_issue": child_number,
        "child_id": child_id,
    }


def cmd_check_auth(_: argparse.Namespace, __: Path) -> dict[str, Any]:
    """Check gh authentication and project scopes."""
    try:
        proc = subprocess.run(
            ["gh", "auth", "status"],
            text=True,
            capture_output=True,
            check=False,
        )
    except FileNotFoundError as exc:
        raise GhError("`gh` CLI was not found in PATH.") from exc

    combined = "\n".join(part for part in (proc.stdout, proc.stderr) if part).strip()
    scopes: list[str] = []
    for line in combined.splitlines():
        if "token scopes:" in line.lower():
            _, _, rhs = line.partition(":")
            scopes.extend(
                s.strip().strip("'\"") for s in rhs.split(",") if s.strip().strip("'\"")
            )

    has_project = "project" in scopes
    has_read_project = "read:project" in scopes or has_project
    authenticated = proc.returncode == 0
    return {
        "authenticated": authenticated,
        "scopes": scopes,
        "has_project_scope": has_project,
        "has_read_project_scope": has_read_project,
        "ready": authenticated and has_project and has_read_project,
        "remediation": (
            None
            if (authenticated and has_project and has_read_project)
            else "gh auth refresh -s project,read:project"
        ),
        "raw": combined,
    }


def cmd_discover(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """List GitHub Projects available under owner."""
    config = load_config(repo_root)
    owner = args.owner or config.get("owner") or "@me"
    data = run_gh(["project", "list", "--owner", str(owner), "--format", "json"])
    projects = data.get("projects", data) if isinstance(data, dict) else data
    return {"owner": owner, "projects": projects}


def cmd_setup(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Configure or create and link a GitHub Project v2 board."""
    config = copy.deepcopy(load_config(repo_root))
    owner = str(args.owner or config.get("owner") or "@me").strip()
    repo = str(args.repo or config.get("repo") or "").strip()
    if not repo or "/" not in repo:
        raise GhError("Missing valid owner/repo. Pass --repo <owner/repo>.")
    status_field_pref = str(args.status_field or config.get("status_field") or "Status").strip()

    if args.create:
        title = str(args.title or f"{repo.split('/')[-1]} Roadmap").strip()
        created = run_gh(
            ["project", "create", "--owner", owner, "--title", title, "--format", "json"]
        )
        project_number = int(created["number"])
        project_title = str(created.get("title") or title)
        try:
            run_gh(
                [
                    "project",
                    "link",
                    str(project_number),
                    "--owner",
                    owner,
                    "--repo",
                    repo,
                ],
                expect_json=False,
            )
        except GhError as exc:
            if "already linked" not in str(exc).lower():
                raise
    else:
        raw_project = args.project if args.project is not None else config.get("project_number")
        if raw_project is None:
            raise GhError("Provide --project <number> or --create --title <title>.")
        project_number = int(raw_project)
        if project_number <= 0:
            raise GhError("Project number must be a positive integer.")
        viewed = run_gh(
            ["project", "view", str(project_number), "--owner", owner, "--format", "json"]
        )
        project_title = str(viewed.get("title") or f"Project #{project_number}")

    fields_data = run_gh(
        ["project", "field-list", str(project_number), "--owner", owner, "--format", "json"]
    )
    field = find_status_field(fields_data.get("fields", []), status_field_pref)
    available_options = [str(opt["name"]) for opt in field.get("options", [])]
    resolved_stages = resolve_stage_mapping(available_options, config.get("stages"))

    updated_config: dict[str, Any] = {
        "owner": owner,
        "repo": repo,
        "project_number": project_number,
        "status_field": str(field.get("name") or status_field_pref),
        "stages": resolved_stages,
    }
    saved_path = save_config(repo_root, updated_config, local=bool(args.local))

    return {
        "config_path": str(saved_path),
        "project_title": project_title,
        "available_options": available_options,
        "resolved_stages": resolved_stages,
        "config": updated_config,
    }


def cmd_board(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """List items on the configured GitHub Project board."""
    config = load_config(repo_root)
    owner, _, project_number = require_configured_project(config)
    data = run_gh(
        [
            "project",
            "item-list",
            str(project_number),
            "--owner",
            owner,
            "--limit",
            str(args.limit),
            "--format",
            "json",
        ]
    )
    items = data.get("items", [])
    status_field_name = str(config.get("status_field") or "Status")
    normalized: list[dict[str, Any]] = []
    for item in items:
        content = item.get("content") or {}
        status_val = _extract_item_status(item, status_field_name)
        if args.status and str(status_val or "").strip().lower() != args.status.strip().lower():
            continue
        normalized.append(
            {
                "id": item.get("id"),
                "status": status_val,
                "title": item.get("title") or content.get("title"),
                "type": content.get("type"),
                "number": content.get("number"),
                "repository": content.get("repository"),
                "url": content.get("url"),
            }
        )

    return {
        "owner": owner,
        "project_number": project_number,
        "count": len(normalized),
        "items": normalized,
    }


def cmd_fetch(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Fetch issue details, parsed RPI tasks, and current board status."""
    config = load_config(repo_root)
    owner, repo, project_number = require_configured_project(config)
    issue = run_gh(
        [
            "issue",
            "view",
            str(args.issue_number),
            "--repo",
            repo,
            "--json",
            "number,title,body,state,labels,url,comments",
        ]
    )
    items_data = run_gh(
        [
            "project",
            "item-list",
            str(project_number),
            "--owner",
            owner,
            "--limit",
            "200",
            "--format",
            "json",
        ]
    )
    item = find_project_item(items_data.get("items", []), args.issue_number, repo)
    status_field_name = str(config.get("status_field") or "Status")
    board_item = (
        {"id": item.get("id"), "status": _extract_item_status(item, status_field_name)}
        if item is not None
        else None
    )
    tasks = parse_task_block(str(issue.get("body") or ""))
    return {
        "issue": issue,
        "board_item": board_item,
        "tasks": tasks,
    }


def cmd_create_ticket(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Create a GitHub issue, add it to the project board, and set initial stage."""
    config = load_config(repo_root)
    owner, repo, project_number = require_configured_project(config)

    gh_args = ["issue", "create", "--repo", repo, "--title", args.title]
    input_text: str | None = None
    if args.body_file:
        gh_args.extend(["--body-file", args.body_file])
    elif args.body is not None:
        gh_args.extend(["--body-file", "-"])
        input_text = args.body
    else:
        gh_args.extend(["--body", ""])

    labels = list(args.label or [])
    card_type_arg = getattr(args, "card_type", None)
    if card_type_arg:
        _, type_label = _resolve_card_type(card_type_arg)
        if type_label not in labels:
            labels.append(type_label)

    for label in labels:
        gh_args.extend(["--label", label])

    raw_url = str(run_gh(gh_args, expect_json=False, input_text=input_text)).strip()
    match = ISSUE_URL_RE.search(raw_url)
    if not match:
        raise GhError(f"Could not extract issue number from `gh issue create` output: {raw_url}")
    issue_number = int(match.group(1))

    added = run_gh(
        [
            "project",
            "item-add",
            str(project_number),
            "--owner",
            owner,
            "--url",
            raw_url,
            "--format",
            "json",
        ]
    )
    item_id = str(added["id"])
    status_name: str | None = None
    if args.stage and args.stage.lower() != "none":
        stages = config.get("stages") or {}
        if args.stage not in stages:
            raise GhError(f"Unknown stage '{args.stage}'. Valid stages: {sorted(stages.keys())}")
        moved = _move_issue_on_board(config, issue_number, str(stages[args.stage]))
        status_name = str(moved["status"])

    card_type_name: str | None = None
    if card_type_arg:
        typed = _set_card_type_on_board(config, issue_number, card_type_arg, item_id=item_id)
        card_type_name = str(typed["card_type"])

    parent_issue = getattr(args, "parent", None)
    if parent_issue:
        _link_subissue(repo, int(parent_issue), issue_number)

    return {
        "issue_number": issue_number,
        "url": raw_url,
        "item_id": item_id,
        "status": status_name,
        "card_type": card_type_name,
        "parent_issue": parent_issue,
    }


def cmd_set_type(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Set the Card Type label and project board field for an existing issue."""
    config = load_config(repo_root)
    return _set_card_type_on_board(config, args.issue_number, args.card_type)


def cmd_link_subissue(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Attach an existing child issue as a native GitHub sub-issue of a parent issue."""
    config = load_config(repo_root)
    repo = require_repo(config)
    return _link_subissue(repo, args.parent_issue, args.child_issue)


def cmd_subissues(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """List native GitHub sub-issues for a parent issue."""
    config = load_config(repo_root)
    repo = require_repo(config)
    raw = run_gh(["api", f"repos/{repo}/issues/{args.parent_issue}/sub_issues"])
    items = raw if isinstance(raw, list) else []
    return {
        "parent_issue": args.parent_issue,
        "count": len(items),
        "subissues": [
            {
                "number": item.get("number"),
                "title": item.get("title"),
                "state": item.get("state"),
                "url": item.get("html_url"),
            }
            for item in items
            if isinstance(item, dict)
        ],
    }


def cmd_move(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Move an issue to a target stage or explicit status column on the board."""
    config = load_config(repo_root)
    if args.stage:
        stages = config.get("stages") or {}
        if args.stage not in stages:
            raise GhError(f"Unknown stage '{args.stage}'. Valid stages: {sorted(stages.keys())}")
        target_status = str(stages[args.stage])
    else:
        target_status = str(args.status)

    return _move_issue_on_board(config, args.issue_number, target_status)


def cmd_comment(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Post a comment on a GitHub Issue."""
    config = load_config(repo_root)
    repo = require_repo(config)
    gh_args = ["issue", "comment", str(args.issue_number), "--repo", repo]
    input_text: str | None = None
    if args.body_file:
        gh_args.extend(["--body-file", args.body_file])
    else:
        gh_args.extend(["--body-file", "-"])
        input_text = args.body

    output = str(run_gh(gh_args, expect_json=False, input_text=input_text)).strip()
    return {"issue_number": args.issue_number, "comment_url": output or None}


def cmd_tasks_list(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """List parsed RPI tasks from an issue body."""
    config = load_config(repo_root)
    repo = require_repo(config)
    issue = run_gh(
        ["issue", "view", str(args.issue_number), "--repo", repo, "--json", "number,title,body,url"]
    )
    tasks = parse_task_block(str(issue.get("body") or ""))
    done_count = sum(1 for t in tasks if t["done"])
    return {
        "issue_number": args.issue_number,
        "title": issue.get("title"),
        "url": issue.get("url"),
        "total": len(tasks),
        "done": done_count,
        "tasks": tasks,
    }


def cmd_tasks_set(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Replace or insert the managed RPI task checklist on an issue."""
    config = load_config(repo_root)
    repo = require_repo(config)

    if args.file:
        raw_lines = Path(args.file).read_text(encoding="utf-8").splitlines()
    else:
        raw_lines = list(args.task or [])

    parsed = parse_tasks_input(raw_lines)
    if not parsed:
        raise GhError("No tasks found in input.")

    issue = run_gh(["issue", "view", str(args.issue_number), "--repo", repo, "--json", "body"])
    new_body = upsert_task_block(str(issue.get("body") or ""), parsed)
    run_gh(
        ["issue", "edit", str(args.issue_number), "--repo", repo, "--body-file", "-"],
        expect_json=False,
        input_text=new_body,
    )
    return {
        "issue_number": args.issue_number,
        "tasks": parse_task_block(new_body),
    }


def cmd_tasks_check(args: argparse.Namespace, repo_root: Path) -> dict[str, Any]:
    """Check or uncheck a task in the issue's managed RPI checklist."""
    config = load_config(repo_root)
    repo = require_repo(config)
    issue = run_gh(["issue", "view", str(args.issue_number), "--repo", repo, "--json", "body"])
    new_body, matched = set_task_checked(
        str(issue.get("body") or ""), args.selector, done=not args.undo
    )
    run_gh(
        ["issue", "edit", str(args.issue_number), "--repo", repo, "--body-file", "-"],
        expect_json=False,
        input_text=new_body,
    )
    return {
        "issue_number": args.issue_number,
        "updated": matched,
        "tasks": parse_task_block(new_body),
    }


def build_parser() -> argparse.ArgumentParser:
    """Create the CLI argument parser."""
    parser = argparse.ArgumentParser(
        description="GitHub Issues & Projects v2 helper for the Koe-Kaku RPI workflow."
    )
    parser.add_argument(
        "--repo-root",
        type=Path,
        default=None,
        help="Repository root path (auto-detected by default).",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_auth = sub.add_parser("check-auth", help="Verify gh authentication and project scopes.")
    p_auth.set_defaults(handler=cmd_check_auth)

    p_disc = sub.add_parser("discover", help="List GitHub Projects owned by an account/org.")
    p_disc.add_argument("--owner", help="GitHub owner login (defaults to config owner).")
    p_disc.set_defaults(handler=cmd_discover)

    p_setup = sub.add_parser("setup", help="Connect an existing board or create a new one.")
    p_setup.add_argument("--owner", help="GitHub owner login (defaults to config owner).")
    p_setup.add_argument("--repo", help="Repository in owner/name format.")
    p_setup.add_argument("--project", type=int, help="Existing GitHub Project number.")
    p_setup.add_argument("--create", action="store_true", help="Create and link a new board.")
    p_setup.add_argument("--title", help="Title when creating a new board.")
    p_setup.add_argument("--status-field", help="Single-select field name (default: Status).")
    p_setup.add_argument(
        "--local",
        action="store_true",
        help="Save to gitignored .agents/github-project.local.json.",
    )
    p_setup.set_defaults(handler=cmd_setup)

    p_board = sub.add_parser("board", help="List items on the configured GitHub Project board.")
    p_board.add_argument("--status", help="Filter items by status column name.")
    p_board.add_argument("--limit", type=int, default=200, help="Max items to fetch (default: 200).")
    p_board.set_defaults(handler=cmd_board)

    p_fetch = sub.add_parser("fetch", help="Fetch issue details, board status, and RPI tasks.")
    p_fetch.add_argument("issue_number", type=int, help="GitHub Issue number.")
    p_fetch.set_defaults(handler=cmd_fetch)

    p_create = sub.add_parser("create-ticket", help="Create an issue and add it to the board.")
    p_create.add_argument("--title", required=True, help="Issue title.")
    body_grp = p_create.add_mutually_exclusive_group()
    body_grp.add_argument("--body", help="Issue body text.")
    body_grp.add_argument("--body-file", help="Path to file containing issue body.")
    p_create.add_argument("--label", action="append", help="Label to apply (repeatable).")
    p_create.add_argument(
        "--type",
        dest="card_type",
        choices=sorted(CARD_TYPES.keys()),
        help="Card type (epic, feature, bug, spike, adr, rfc, chore).",
    )
    p_create.add_argument(
        "--parent",
        type=int,
        help="Optional parent issue number to link this ticket as a native sub-issue (subcard).",
    )
    p_create.add_argument(
        "--stage",
        default="backlog",
        help="Initial canonical stage (default: backlog; pass 'none' to leave unset).",
    )
    p_create.set_defaults(handler=cmd_create_ticket)

    p_type = sub.add_parser("set-type", help="Set Card Type label and board field on an existing issue.")
    p_type.add_argument("issue_number", type=int, help="GitHub Issue number.")
    p_type.add_argument(
        "card_type",
        choices=sorted(CARD_TYPES.keys()),
        help="Card type (epic, feature, bug, spike, adr, rfc, chore).",
    )
    p_type.set_defaults(handler=cmd_set_type)

    p_link = sub.add_parser("link-subissue", help="Link an existing child issue as a native sub-issue.")
    p_link.add_argument("parent_issue", type=int, help="Parent GitHub Issue number (e.g. Epic).")
    p_link.add_argument("child_issue", type=int, help="Child GitHub Issue number (subcard).")
    p_link.set_defaults(handler=cmd_link_subissue)

    p_subs = sub.add_parser("subissues", help="List native sub-issues linked to a parent issue.")
    p_subs.add_argument("parent_issue", type=int, help="Parent GitHub Issue number.")
    p_subs.set_defaults(handler=cmd_subissues)

    p_move = sub.add_parser("move", help="Move an issue to a stage or status column.")
    p_move.add_argument("issue_number", type=int, help="GitHub Issue number.")
    move_grp = p_move.add_mutually_exclusive_group(required=True)
    move_grp.add_argument("--stage", help="Canonical stage (backlog/research/planned/in_progress/blocked/in_review/qa/done).")
    move_grp.add_argument("--status", help="Explicit Status column name on the board.")
    p_move.set_defaults(handler=cmd_move)

    p_comment = sub.add_parser("comment", help="Post a comment on an issue.")
    p_comment.add_argument("issue_number", type=int, help="GitHub Issue number.")
    cmt_grp = p_comment.add_mutually_exclusive_group(required=True)
    cmt_grp.add_argument("--body", help="Comment body text.")
    cmt_grp.add_argument("--body-file", help="Path to file containing comment body.")
    p_comment.set_defaults(handler=cmd_comment)

    p_tlist = sub.add_parser("tasks-list", help="List managed RPI tasks in an issue body.")
    p_tlist.add_argument("issue_number", type=int, help="GitHub Issue number.")
    p_tlist.set_defaults(handler=cmd_tasks_list)

    p_tset = sub.add_parser("tasks-set", help="Write or replace the RPI task checklist in an issue.")
    p_tset.add_argument("issue_number", type=int, help="GitHub Issue number.")
    tset_grp = p_tset.add_mutually_exclusive_group(required=True)
    tset_grp.add_argument("--file", help="File with one task (or markdown checkbox) per line.")
    tset_grp.add_argument("--task", action="append", help="Task text (repeatable).")
    p_tset.set_defaults(handler=cmd_tasks_set)

    p_tcheck = sub.add_parser("tasks-check", help="Mark a task done or undone in an issue.")
    p_tcheck.add_argument("issue_number", type=int, help="GitHub Issue number.")
    p_tcheck.add_argument("selector", help="1-based task index or unique substring match.")
    p_tcheck.add_argument("--undo", action="store_true", help="Mark the task unchecked instead.")
    p_tcheck.set_defaults(handler=cmd_tasks_check)

    return parser


def main(argv: list[str] | None = None) -> int:
    """CLI entrypoint."""
    parser = build_parser()
    args = parser.parse_args(argv)
    repo_root = find_repo_root(args.repo_root)
    try:
        result = args.handler(args, repo_root)
    except GhError as exc:
        print(json.dumps({"error": str(exc)}, ensure_ascii=False), file=sys.stderr)
        return 1
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    sys.exit(main())
