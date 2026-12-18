# Koe-Kaku Agent Guide

This repository uses an RPI (Research → Plan → Implement → Ship) workflow integrated with GitHub Issues and GitHub Projects v2.

## Core References

- [AGENTS.md](AGENTS.md) — PR title prefixes (`(feature)`, `(bug)`, `(perf)`, `(chore)`), issue context + `Closes #<n>`, English screenshots/clips for visible UI changes, CI checks, and Mac App Store parity rules.
- [REVIEW.md](REVIEW.md) — Review standards for audio/dictation lifecycle, Swift concurrency, plugins/dependencies, and deterministic regression tests.
- Path-scoped conventions load automatically from `.claude/rules/` when touching App Store, Plugin SDK, or core app/test files.

## RPI + GitHub Projects Workflow

Use `/clear` between major phases to keep context focused. Intermediate artifacts live in `.rpi/<issue>-<slug>/` (gitignored), while durable summaries and checklists live on the GitHub Issue and Project board.

- `/rpi-setup [project-number | --create "Board Title"]` — Verify `gh` scopes and connect `.claude/github-project.json` to a GitHub Project board.
- `/rpi-research <issue# | new "title">` — Run read-only exploration (`rpi-researcher`), produce `.rpi/<issue>-<slug>/research.md` with a `GO / NO-GO` verdict, post a summary comment, and move the card to `research`.
- `/rpi-plan <issue#>` — Draft phased `.rpi/<issue>-<slug>/plan.md`, sync the task checklist onto the Issue body, comment on the Issue, and move the card to `planned`.
- `/rpi-implement <issue#> [phase]` — Move the card to `in_progress`, execute phases incrementally against verification gates, and check off completed tasks on the Issue.
- `/rpi-ship <issue#>` — Run `rpi-reviewer` (`REVIEW.md` + `AGENTS.md`), execute preflight checks, open/update the PR, and move the card to `in_review`.

## Verification Commands

- `bash scripts/ci-checks.sh` — Fast cross-platform lint, Python tests, version sync, plugin manifest, and localization checks.
- `bash scripts/pr-preflight.sh` — Full PR preflight including `TypeWhisperPluginSDK` Swift tests.
- `swift test --package-path TypeWhisperPluginSDK` — Plugin SDK tests.
- `scripts/appstore/build-dev.sh --run` — Sandboxed Mac App Store build check when touching shared or `APPSTORE` code.
