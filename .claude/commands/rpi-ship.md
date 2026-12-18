---
description: Run RPI Phase 4 (Ship): independent REVIEW.md review, preflight checks, PR creation per AGENTS.md, and board move to in_review.
argument-hint: "<issue-number>"
---

Execute **Phase 4: Ship** of the RPI workflow for issue `$ARGUMENTS`.

## Steps

1. **Check task completion & branch state:**
   - Parse `<issue_number>` from `$ARGUMENTS` (strip `#` if present).
   - Verify no open unchecked RPI tasks remain (unless intentionally deferred and confirmed by the user):
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py tasks-list <issue_number>
     python3 .claude/skills/github-projects/scripts/gh_project.py fetch <issue_number>
     ```
   - Confirm you are on a feature branch (not `main`) with clean or intended changes.

2. **Run independent review (`rpi-reviewer`):**
   - Invoke the `rpi-reviewer` subagent to audit the branch diff against `REVIEW.md` and `AGENTS.md`.
   - **Gate check:** If `rpi-reviewer` returns `NEEDS CHANGES`, report all findings and **stop** without creating the PR.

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
     python3 .claude/skills/github-projects/scripts/gh_project.py move <issue_number> --stage in_review
     ```
   - Report the PR URL, preflight summary, and updated board status.
