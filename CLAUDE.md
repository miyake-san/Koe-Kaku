# Koe-Kaku Claude Code Adapter

Shared repository instructions, PR rules, App Store parity rules, and verification commands live in [AGENTS.md](AGENTS.md) and [REVIEW.md](REVIEW.md).

## Cross-Harness Layout

- `.claude/skills` → `../.agents/skills` (exposes `/rpi-setup`, `/rpi-research`, `/rpi-plan`, `/rpi-implement`, `/rpi-ship`, and `/github-projects` as native slash commands)
- `.claude/rules` → `../.agents/rules` (path-scoped rules for App Store, Plugins/SDK, and Audio/Concurrency)
- `.claude/agents/` provides `rpi-researcher` and `rpi-reviewer` read-only subagents used during Research and Ship.
- Board config lives in `.agents/github-project.json` (`.agents/github-project.local.json` for local overrides) and intermediate artifacts live in `.rpi/` (gitignored).

## Quick Workflow

Run `/clear` between major phases:
1. `/rpi-setup` — verify `gh` scopes and bind the GitHub Project v2 board
2. `/rpi-research <issue# | new "title">` — read-only investigation + `GO / NO-GO` gate
3. `/rpi-plan <issue#>` — phased plan + synced Issue checklist
4. `/rpi-implement <issue#> [phase]` — phase-by-phase build + task checkoff
5. `/rpi-ship <issue#>` — `REVIEW.md` review + `scripts/pr-preflight.sh` + PR + board move
