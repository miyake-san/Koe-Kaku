---
name: rpi-ship
description: >-
  Run RPI Phase 4 (Ship): run an independent REVIEW.md and AGENTS.md audit,
  execute PR preflight checks, open or update the PR with required evidence,
  and move the GitHub Project card to in_review.
argument-hint: "<issue-number>"
---

# RPI Phase 4: Ship

Execute **Phase 4: Ship** of the RPI workflow for the issue specified in `$ARGUMENTS` or the user's request.

## Steps

1. **Check task completion & branch state:**
   - Extract `<issue_number>` (strip `#` if present).
   - Verify no open unchecked RPI tasks remain (unless intentionally deferred and confirmed by the user):
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py tasks-list <issue_number>
     python3 .agents/skills/github-projects/scripts/gh_project.py fetch <issue_number>
     ```
   - Confirm you are on a feature branch (not `main`) with clean or intended changes.

2. **Run independent code review:**
   - Read `REVIEW.md` and `AGENTS.md`.
   - If the active harness supports reviewer subagents, delegate the audit of `git diff origin/main...HEAD` (or current branch diff) to a read-only reviewer (`rpi-reviewer` in Claude Code, or a read-only review subagent in Antigravity/Codex/Cursor). Otherwise perform a dedicated review pass over the full diff and callers without editing files.
   - **Gate check:** If the review returns `NEEDS CHANGES`, report all findings (`file:line`, trigger, consequence) and **stop** without creating the PR.

3. **Run PR preflight checks:**
   - Execute:
     ```bash
     bash scripts/pr-preflight.sh
     ```
   - Also verify any issue-specific Swift tests or `scripts/appstore/build-dev.sh --run` required by `plan.md` / `AGENTS.md`.

4. **Prepare PR metadata per `AGENTS.md`:**
   - **Title:** Must start with `(feature)`, `(bug)`, `(perf)`, or `(chore)` followed by sentence-style title.
   - **Body:** Based on `.github/pull_request_template.md`, including:
     - Issue context + `Closes #<issue_number>`
     - Screenshots section: either `- [x] No visible UI change`, or English screenshots (`--attach ./shot.png`) and silent 5–20s MP4 clip (<10 MB, `--attach ./clip.mp4`) for motion changes; never commit media assets to the repository
     - Exact Test Plan commands run and observed results (plus measurement table if `(perf)`)
     - Preserve any `<!-- launch-benchmark -->` block if updating an existing PR

5. **Open/update PR & update GitHub Project:**
   - Confirm with the user before pushing or creating the PR if the branch has not been pushed yet.
   - Create/update PR with `gh pr create --title "..." --body-file ...` (with `--attach ...` if UI media exists).
   - Move the issue card to `in_review`:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py move <issue_number> --stage in_review
     ```
   - Report the PR URL, preflight summary, and updated board status.
