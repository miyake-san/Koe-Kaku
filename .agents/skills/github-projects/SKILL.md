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

Canonical stages (`backlog`, `research`, `planned`, `in_progress`, `blocked`, `in_review`, `qa`, `done`) map to board columns under `stages`. Card types (`epic`, `feature`, `bug`, `spike`, `adr`, `rfc`, `chore`) map to both repository labels and the `Card Type` board field, and native GitHub Sub-Issues provide parent/subcard hierarchy.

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
- **Create a new ticket (with optional type and parent Epic/issue) and add it to the board:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py create-ticket --title "Epic: ..." --type epic --stage backlog
  python3 .agents/skills/github-projects/scripts/gh_project.py create-ticket --title "Spike: ..." --type spike --parent 4 --stage research
  python3 .agents/skills/github-projects/scripts/gh_project.py create-ticket --title "ADR: ..." --type adr --parent 4 --stage research
  python3 .agents/skills/github-projects/scripts/gh_project.py create-ticket --title "RFC: ..." --type rfc --parent 4 --stage research
  ```
- **Set Card Type or manage native subcards (sub-issues):**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py set-type 1 feature
  python3 .agents/skills/github-projects/scripts/gh_project.py link-subissue 4 1
  python3 .agents/skills/github-projects/scripts/gh_project.py subissues 4
  ```
- **Move an issue to blocked or any canonical stage:**
  ```bash
  python3 .agents/skills/github-projects/scripts/gh_project.py move 1 --stage blocked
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
