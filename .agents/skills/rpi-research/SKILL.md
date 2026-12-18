---
name: rpi-research
description: >-
  Run RPI Phase 1 (Research) for a GitHub Issue or new ticket, exploring the
  codebase read-only, writing .rpi/<issue>-<slug>/research.md with a GO/NO-GO
  verdict, commenting on the issue, and moving the board card to research.
argument-hint: "<issue-number | new \"ticket title\">"
---

# RPI Phase 1: Research

Execute **Phase 1: Research** of the RPI workflow for the issue or new ticket specified in `$ARGUMENTS` (or the user's natural-language request). Do **not** edit repository source code during this phase.

## Steps

1. **Resolve the GitHub Issue & board item:**
   - If creating a new ticket (`new "<title>"` or natural-language request for a new ticket):
     Clarify only if the request is too vague to describe the goal, then create the ticket and add it to the board:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py create-ticket --title "<title>" --body "<initial context>" --stage research
     ```
     Capture the created `issue_number`.
   - Otherwise, extract `<issue_number>` (strip leading `#` if present), fetch details, and move the card to `research`:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py fetch <issue_number>
     python3 .agents/skills/github-projects/scripts/gh_project.py move <issue_number> --stage research
     ```

2. **Investigate the codebase (read-only):**
   - Check `AGENTS.md`, `REVIEW.md`, and relevant `.agents/rules/*.md` for domain constraints (audio/dictation lifecycle, Swift concurrency, `APPSTORE` parity, Plugin SDK compatibility, launch performance).
   - If the active harness supports read-only subagents, delegate exploration with the issue context (`rpi-researcher` in Claude Code, `research` in Antigravity/Agy, or a read-only worker in Codex/Cursor); otherwise perform read-only exploration directly without modifying repository files.
   - Trace entry points, callers, existing safeguards, and tests with exact `file:line` references, ending with an explicit `Verdict: GO` or `Verdict: NO-GO`.

3. **Write local research artifact:**
   - Compute a short kebab-case `<slug>` from the issue title and write `.rpi/<issue_number>-<slug>/research.md` containing:
     - **Issue Context** (`#<issue_number>`, URL, summary of requirements)
     - **Findings & Affected Code** (exact `file:line` references and symbols)
     - **Risks & Constraints** (`REVIEW.md`, `AGENTS.md`, `APPSTORE`, concurrency, SDK, launch perf)
     - **Open Questions**
     - **Verdict: GO** or **Verdict: NO-GO**

4. **Post concise summary comment to the GitHub Issue:**
   - Write `.rpi/<issue_number>-<slug>/research-comment.md` with the verdict, affected files, and key risks, then post it:
     ```bash
     python3 .agents/skills/github-projects/scripts/gh_project.py comment <issue_number> --body-file .rpi/<issue_number>-<slug>/research-comment.md
     ```

5. **Validation Gate (Stop here):**
   - Report the research path, GitHub board status, and `GO / NO-GO` verdict.
   - If `NO-GO`, explain why and stop.
   - If `GO`, recommend starting a fresh context/session (e.g., `/clear`, `/compact`, or a new session) before running `rpi-plan` for `<issue_number>`.
