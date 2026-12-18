---
description: Run RPI Phase 2 (Plan) for a researched GitHub Issue, syncing tasks to the Issue body and moving the card to planned.
argument-hint: "<issue-number>"
---

Execute **Phase 2: Plan** of the RPI workflow for issue `$ARGUMENTS`. Do **not** implement code during this phase.

## Steps

1. **Load research and current issue state:**
   - Parse `<issue_number>` from `$ARGUMENTS` (strip leading `#` if present).
   - Fetch the latest issue context and comments:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py fetch <issue_number>
     ```
   - Locate `.rpi/<issue_number>-*/research.md` and read it completely.
   - **Gate check:** If `research.md` is missing, stop and tell the user to run `/rpi-research <issue_number>` first. If its verdict is `NO-GO`, stop unless the user explicitly instructed to override it.

2. **Draft `.rpi/<issue_number>-<slug>/plan.md`:**
   Include:
   - **Goal** (one-sentence outcome aligned with issue `#<issue_number>`)
   - **Scope & Non-Goals**
   - **Ordered Phases** (each phase must specify exact files/symbols to edit and a concrete verification gate before moving on)
   - **Koe-Kaku Verification Plan**:
     - `bash scripts/pr-preflight.sh` (or `bash scripts/ci-checks.sh` + relevant `xcodebuild`/`swift test` commands)
     - App Store parity build (`scripts/appstore/build-dev.sh --run`) if touching `APPSTORE` or shared files
     - UI screenshot / silent MP4 plan per `AGENTS.md` if visible UI changes, or confirm `- [x] No visible UI change`
   - **Risks & Rollback**

3. **Sync phase checklist onto the GitHub Issue:**
   - Write one concise task per phase into `.rpi/<issue_number>-<slug>/tasks.txt` (e.g., `Phase 1: ...`, `Phase 2: ...`, `Phase 3: Verify & regression tests`).
   - Update the managed checklist in the Issue body:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py tasks-set <issue_number> --file .rpi/<issue_number>-<slug>/tasks.txt
     ```

4. **Comment and move board card:**
   - Write `.rpi/<issue_number>-<slug>/plan-comment.md` summarizing the phases and verification commands, then post:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py comment <issue_number> --body-file .rpi/<issue_number>-<slug>/plan-comment.md
     ```
   - Move the card to `planned`:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py move <issue_number> --stage planned
     ```

5. **Approval Gate (Stop here):**
   - Present the plan path, synced checklist tasks, and board status to the user.
   - Recommend reviewing the plan and running `/clear` followed by `/rpi-implement <issue_number>`.
