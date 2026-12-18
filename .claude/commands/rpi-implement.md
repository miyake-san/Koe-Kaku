---
description: Run RPI Phase 3 (Implement) phase-by-phase against plan.md, verifying gates and updating GitHub Issue tasks.
argument-hint: "<issue-number> [phase-number]"
---

Execute **Phase 3: Implement** of the RPI workflow for `$ARGUMENTS`.

## Steps

1. **Parse arguments & load artifacts:**
   - First token of `$ARGUMENTS` is `<issue_number>` (strip `#` if present); optional second token is `[phase_number]`.
   - Locate and read `.rpi/<issue_number>-*/plan.md` (and `research.md` for reference). If `plan.md` is missing, stop and instruct the user to run `/rpi-plan <issue_number>`.
   - Inspect current checklist state:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py tasks-list <issue_number>
     ```

2. **Ensure a feature branch & update board status:**
   - Check `git branch --show-current` and `git status --short`.
   - If currently on `main`, create a feature branch before editing code (e.g., `git checkout -b issue-<issue_number>-<slug>`).
   - Move the project card to `in_progress`:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py move <issue_number> --stage in_progress
     ```

3. **Execute phase by phase with verification gates:**
   - Work through unchecked phases in order (or only `[phase_number]` if specified).
   - Follow `.claude/rules/` (automatically loaded for App Store, Plugins, and `TypeWhisper/` files) and `REVIEW.md`.
   - After each phase:
     - Run that phase's verification gate (build/unit test/script) and confirm it passes.
     - Check off the corresponding task on the GitHub Issue:
       ```bash
       python3 .claude/skills/github-projects/scripts/gh_project.py tasks-check <issue_number> <task-index>
       ```
   - If a phase gate fails twice or exposes a design conflict with `plan.md`, stop and report the blocker instead of guessing.

4. **Run repo-level verification:**
   - Run the verification commands specified in `plan.md` (at minimum `bash scripts/ci-checks.sh`, plus `bash scripts/pr-preflight.sh` and relevant Swift tests / App Store checks when applicable).
   - Summarize modified files, exact test/build results observed, remaining tasks (if single-phase run), and suggest `/rpi-ship <issue_number>` once all tasks are done.
