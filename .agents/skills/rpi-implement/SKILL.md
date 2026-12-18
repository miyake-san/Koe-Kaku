---
name: rpi-implement
description: >-
  Run RPI Phase 3 (Implement) phase-by-phase against plan.md, verifying phase
  gates, creating a feature branch if on main, moving the board card to
  in_progress, and checking off completed tasks on the GitHub Issue.
argument-hint: "<issue-number> [phase-number]"
---

# RPI Phase 3: Implement

Execute **Phase 3: Implement** of the RPI workflow for the issue (and optional phase) specified in `$ARGUMENTS` or the user's request.

## Steps

1. **Parse arguments & load artifacts:**
   - Extract `<issue_number>` (strip `#` if present) and optional `[phase_number]`.
   - Locate and read `.rpi/<issue_number>-*/plan.md` (and `research.md` for reference). If `plan.md` is missing, stop and instruct the user to run `rpi-plan` for `<issue_number>` first.
   - Inspect current checklist state:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py tasks-list <issue_number>
     ```

2. **Ensure a feature branch & update board status:**
   - Check `git branch --show-current` and `git status --short`.
   - If currently on `main`, create a feature branch before editing code (e.g., `git checkout -b issue-<issue_number>-<slug>`).
   - Move the project card to `in_progress`:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py move <issue_number> --stage in_progress
     ```

3. **Execute phase by phase with verification gates:**
   - Work through unchecked phases in order (or only `[phase_number]` if specified).
   - Follow the applicable rules in `.agents/rules/` (`appstore.md`, `plugins.md`, `audio-concurrency.md`) and `REVIEW.md`.
   - After each phase:
     - Run that phase's verification gate (build/unit test/script) and confirm it passes.
     - Check off the corresponding task on the GitHub Issue:
       ```bash
       python3 .agents/skills/github-projects/scripts/gh_project.py tasks-check <issue_number> <task-index>
       ```
   - If a phase gate fails twice or exposes a design conflict with `plan.md`, stop and report the blocker instead of guessing.

4. **Run repo-level verification:**
   - Run the verification commands specified in `plan.md` (e.g., `bash scripts/ci-checks.sh`, `bash scripts/pr-preflight.sh`, targeted Swift tests, and App Store checks when touching shared or `APPSTORE` code).
   - Summarize modified files, exact test/build results observed, remaining tasks (if single-phase run), and suggest running `rpi-ship` for `<issue_number>` once all tasks are done.
