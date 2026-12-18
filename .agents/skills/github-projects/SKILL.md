---
name: github-projects
description: >-
  Manage GitHub Issues, managed Markdown task checklists, and GitHub Projects v2
  board columns for the Koe-Kaku RPI workflow. Use when fetching tickets,
  moving board cards, posting RPI summaries, or syncing issue checklists.
---

# GitHub Projects Skill

Use [gh_project.py](./scripts/gh_project.py) to synchronize GitHub Issues, managed task checklists (`<!-- rpi-tasks:start -->` ... `<!-- rpi-tasks:end -->`), and GitHub Projects v2 board columns.

## Prerequisites & Configuration

- Required GitHub CLI scopes:
  ```bash
  gh auth refresh -s project,read:project
  ```
- Team config: `.agents/github-project.json`
- Personal override (gitignored): `.agents/github-project.local.json`

Canonical stages (`backlog`, `research`, `planned`, `in_progress`, `in_review`, `done`) map to board columns under `stages`. Both 6-column boards and default 3-column boards (`Todo`, `In Progress`, `Done`) are supported automatically via `setup`.

## Commands

Run from the repository root with `python3 .agents/skills/github-projects/scripts/gh_project.py`:

- **Verify auth and scopes:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py check-auth
  ```
- **List existing boards:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py discover
  ```
- **Connect an existing board or create & link a new one:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py setup --project 1
  python3 .agents/skills/github-projects/scripts/gh_project.py setup --create --title "Koe-Kaku Roadmap"
  ```
- **View board items (optionally filter by column):**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py board
  python3 .agents/skills/github-projects/scripts/gh_project.py board --status "In Progress"
  ```
- **Create a new ticket and add it to the board:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py create-ticket --title "Support XYZ" --body-file .rpi/draft.md --stage backlog
  ```
- **Fetch issue body, comments, parsed tasks, and board status:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py fetch 123
  ```
- **Move an issue to a stage or explicit status column (auto-adds if missing from board):**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py move 123 --stage in_progress
  python3 .agents/skills/github-projects/scripts/gh_project.py move 123 --status "In Review"
  ```
- **Post a summary comment on an issue:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py comment 123 --body-file .rpi/123-slug/research-comment.md
  ```
- **Manage the issue's RPI task checklist:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py tasks-list 123
  python3 .agents/skills/github-projects/scripts/gh_project.py tasks-set 123 --file .rpi/123-slug/tasks.txt
  python3 .agents/skills/github-projects/scripts/gh_project.py tasks-check 123 1
  python3 .agents/skills/github-projects/scripts/gh_project.py tasks-check 123 "Add unit tests"
  python3 .agents/skills/github-projects/scripts/gh_project.py tasks-check 123 1 --undo
  ```
