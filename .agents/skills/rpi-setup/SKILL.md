---
name: rpi-setup
description: >-
  Verify GitHub CLI project scopes and connect .agents/github-project.json to an
  existing or newly created GitHub Project v2 board. Use when initializing or
  reconfiguring the RPI ticket integration.
argument-hint: "[project-number | --create \"Board Title\"]"
---

# RPI Setup

Connect Koe-Kaku's RPI workflow to a GitHub Project v2 board using the `github-projects` skill ([gh_project.py](../github-projects/scripts/gh_project.py)).

Input arguments or user request: `$ARGUMENTS`

## Steps

1. **Check GitHub CLI authentication and scopes:**
   ```bash
   python3 .agents/skills/github-projects/scripts/gh_project.py check-auth
   ```
   - If `ready` is `false` or authentication fails, stop and ask the user to run locally:
     ```bash
     gh auth refresh -s project,read:project
     ```
     Wait until they confirm auth is updated before continuing.

2. **Connect or create the GitHub Project board:**
   - If `--create` is requested in arguments or natural language:
     Extract the board title (default `"Koe-Kaku Development"`) and run:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py setup --create --title "<Board Title>"
     ```
   - Else if a numeric project number `<N>` is provided:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py setup --project <N>
     ```
   - Else:
     Run `discover` to list available boards:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py discover
     ```
     Present the discovered projects and ask the user whether to connect an existing number or create a new board (`setup --create --title "..."`). Once answered, run `setup`.

3. **Review saved stage mapping & next step:**
   - Report the saved config path, `available_options`, and `resolved_stages`.
   - Note that `.agents/github-project.json` stores team defaults (`--local` saves to gitignored `.agents/github-project.local.json`).
   - Optionally offer to run `create-ticket` or start `rpi-research` on an existing issue.
