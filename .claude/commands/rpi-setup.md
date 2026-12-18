---
description: Verify gh auth scopes and connect .claude/github-project.json to an existing or newly created GitHub Project v2 board.
argument-hint: "[project-number | --create \"Board Title\"]"
---

Connect Koe-Kaku's RPI workflow to a GitHub Project v2 board using the `github-projects` skill (`.claude/skills/github-projects/scripts/gh_project.py`).

Arguments provided: `$ARGUMENTS`

## Steps

1. **Check GitHub CLI authentication and scopes:**
   ```bash
   python3 .claude/skills/github-projects/scripts/gh_project.py check-auth
   ```
   - If `ready` is `false` or authentication fails, stop and show the user the exact command to run locally:
     ```bash
     gh auth refresh -s project,read:project
     ```
     Wait until they confirm auth is updated before continuing.

2. **Connect or create the GitHub Project board:**
   - If `$ARGUMENTS` contains `--create`:
     Extract the board title (or default to `"Koe-Kaku Development"`) and run:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py setup --create --title "<Board Title>"
     ```
   - Else if `$ARGUMENTS` includes a numeric project number `<N>`:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py setup --project <N>
     ```
   - Else (no arguments):
     Run `discover` to show available boards:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py discover
     ```
     Present the discovered projects and ask the user whether to connect one of those project numbers or create a new board (`setup --create --title "..."`). Once answered, run `setup`.

3. **Review saved stage mapping & offer smoke test:**
   - Show the saved config path, `available_options`, and `resolved_stages` returned by `setup`.
   - Note that `.claude/github-project.json` stores team defaults (`--local` saves to gitignored `.claude/github-project.local.json`).
   - Optionally ask if the user wants to create a test ticket (`create-ticket`) or immediately run `/rpi-research <issue#>` on an existing issue.
