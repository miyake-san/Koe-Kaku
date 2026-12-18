---
description: Run RPI Phase 1 (Research) for a GitHub Issue or new ticket, producing .rpi/<issue>-<slug>/research.md and a GO/NO-GO gate.
argument-hint: "<issue-number | new \"ticket title\">"
---

Execute **Phase 1: Research** of the RPI workflow for `$ARGUMENTS` using the `github-projects` skill. Do **not** edit repository source code during this phase.

## Steps

1. **Resolve the GitHub Issue & board item:**
   - If `$ARGUMENTS` starts with `new`:
     Ask brief clarifying details only if the title is too vague to describe the problem, or create the ticket immediately with:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py create-ticket --title "<title>" --body "<initial context>" --stage research
     ```
     Capture the created `issue_number`.
   - Otherwise, parse `<issue_number>` (strip leading `#` if present) and fetch the ticket:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py fetch <issue_number>
     ```
     Then move the card to the `research` stage:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py move <issue_number> --stage research
     ```

2. **Investigate the codebase with `rpi-researcher`:**
   - Delegate exploration to the `rpi-researcher` subagent, passing the issue title, body, labels, and comments.
   - Wait for its structured findings and `GO / NO-GO` verdict.

3. **Write local research artifact:**
   - Compute a short kebab-case `<slug>` from the issue title and create `.rpi/<issue_number>-<slug>/research.md` containing:
     - **Issue Context** (`#<issue_number>`, URL, summary of requirements)
     - **Findings & Affected Code** (exact `file:line` references from `rpi-researcher`)
     - **Risks & Constraints** (`REVIEW.md`, `AGENTS.md`, `APPSTORE`, concurrency, SDK, launch perf)
     - **Open Questions**
     - **Verdict: GO** or **Verdict: NO-GO**

4. **Post concise summary comment to the GitHub Issue:**
   - Write a short summary file (e.g. `.rpi/<issue_number>-<slug>/research-comment.md`) with the verdict, affected files, and key risks, then post it:
     ```bash
     python3 .claude/skills/github-projects/scripts/gh_project.py comment <issue_number> --body-file .rpi/<issue_number>-<slug>/research-comment.md
     ```

5. **Validation Gate (Stop here):**
   - Report the research path, GitHub board status, and `GO / NO-GO` verdict.
   - If `NO-GO`, explain why and stop.
   - If `GO`, recommend running `/clear` followed by `/rpi-plan <issue_number>`.
