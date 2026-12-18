## Koe-Kaku Fork & Upstream Sync Guidelines

`main` must remain an untouched mirror of `upstream/main`. All fork-specific changes live on the `custom` branch.

### Upstream Sync Workflow (Git & Worktrees)

One-time remote setup (already configured locally, shared across worktrees):

```bash
git remote add upstream https://github.com/TypeWhisper/typewhisper-mac.git
git remote set-url --push upstream DISABLE
```

Pulling new commits from `TypeWhisper/typewhisper-mac` without breaking `main`:

```bash
# 1. Fetch upstream updates
git fetch upstream

# 2. Fast-forward main (ff-only — fails if any local commit accidentally landed on main)
# If working in a linked worktree where main is checked out elsewhere:
git -C /Volumes/miyake-san-data/projects/Koe-Kaku merge --ff-only upstream/main
# Or from a single-checkout repo:
# git checkout main && git merge --ff-only upstream/main

git push origin main

# 3. Rebase custom on top of the updated main
git rebase main
git push --force-with-lease origin custom
```

For new features or experiments, branch from `custom` (`git checkout -b feat/<name> custom`) and merge back into `custom` — never commit directly to `main`.

### Minimize Conflict Surface

- **Isolate signing and Bundle ID in `CodeSigning.local.xcconfig`** (already ignored by `.gitignore`). Never commit personal `DEVELOPMENT_TEAM`, `CODE_SIGN_IDENTITY`, or machine-specific signing overrides to `project.pbxproj` or `CodeSigning.xcconfig`.
- **Implement new functionality as plugins using `TypeWhisperPluginSDK`** (for example, custom harness integrations or post-processing pipelines) instead of editing core application files under `TypeWhisper/`.
- **Keep rebranding grouped in 1 clean commit at the start of `custom`** (app name, icon/assets, bundle metadata). Keeping all branding changes in a single base commit makes resolving future rebase conflicts in `Info.plist` or `project.pbxproj` trivial.

### Local Development Builds (Slimmed)

- The Mac App Store edition lives in a separate generated project (`TypeWhisperAppStore.xcodeproj`) and is not built by `TypeWhisper.xcodeproj`.
- Use the shared `Koe-Kaku-Local` scheme (`TypeWhisper.xcodeproj/xcshareddata/xcschemes/Koe-Kaku-Local.xcscheme`) for day-to-day local app builds without running tests or App Store targets.
- Set `TYPEWHISPER_ICLOUD_ENABLED = NO` in `CodeSigning.local.xcconfig` to disable iCloud bridge usage locally; `TypeWhisperICloudBridge` and `TypeWhisperSafariExtension` are not required for local dictation development (keep their target definitions untouched in `project.pbxproj` to avoid upstream merge conflicts, and use the `TypeWhisper` scheme when running the full upstream test suite).

## Pull Requests

Start every pull request title with its category in parentheses, followed by the usual sentence-style title:

- `(feature)` new or changed functionality that users notice
- `(bug)` fixes for wrong behaviour
- `(perf)` measured speed, CPU, memory or energy improvements without a behaviour change
- `(chore)` everything else: build, CI, release notes, documentation, dependencies, refactoring

Example: `(perf) Skip indicator screen refreshes on clicks and app switches while no indicator is visible`. With squash merges the prefix also becomes part of the commit message on `main`.

When a pull request fixes or implements a GitHub issue, always:
- include the issue context in the PR body
- include an auto-close reference such as `Closes #123`
- include a short test plan with the exact verification command(s)

For visible UI changes, always capture screenshots of the final interface in English:

- include the screenshots in the user handoff, with PNG files ready to attach to a pull request
- include the relevant screenshots in the pull request description when creating or updating the PR
- upload them with GitHub CLI 2.103 or later (`--attach` is not in older versions): `gh pr create --body-file body.md --attach ./shot.png` or `gh pr edit <number> --body-file body.md --attach ./shot.png` (`![alt](./shot.png)` in the body becomes a GitHub attachment URL); never commit screenshots to the repository

When a change shows in motion (a flow, an animation, live updates, text inserted into another app), also record a short silent clip of the final behaviour in English:

- record only the app's window, 5–20 seconds, as an MP4 under 10 MB
- attach it like a screenshot (GitHub CLI 2.103 or later), `gh pr edit <number> --body-file body.md --attach ./<name>.mp4` (a `![](./<name>.mp4)` reference becomes a video player), and include it in the user handoff; never commit clips to the repository
- static changes (texts, layout, settings) keep screenshots only

## Checks on Pull Requests

- The `PR description` check enforces the title prefix, screenshots or a clip for visible changes (or the template's `- [x] No visible UI change`) and a measurement table in `(perf)` descriptions. Editing the description runs it again.
- The `release-build` job compares the launch time, CPU time and memory of the pull request's Release build with its base and writes the table into the description, between the `launch-benchmark` markers. Keep that block when you rewrite the description; CI replaces it after every push.
- A launch regression fails CI. Find and fix the cause first; the folded launch phases show where the time goes. If the cost is intended, explain why in the description, add the `perf-regression-accepted` label and re-run the `release-build` job. Details: `docs/launch-performance.md`.

## Mac App Store Edition

- `APPSTORE` code must keep the direct-distribution app unchanged; verify both builds when touching shared files.
- Build and launch the sandboxed edition with `scripts/appstore/build-dev.sh --run`; run `scripts/appstore/release-audit.sh` before App Store releases.
- See `docs/appstore/README.md` for decisions, the bundled plugin list and the release workflow.

## RPI + GitHub Projects Workflow

- Portable Agent Skills live in `.agents/skills/` (`rpi-setup`, `rpi-research`, `rpi-plan`, `rpi-implement`, `rpi-ship`, and `github-projects`) and are usable across Antigravity (Agy), Claude Code, Codex, Cursor, Gemini CLI, and other compatible harnesses.
- Path-scoped domain rules live in `.agents/rules/` (`appstore.md`, `plugins.md`, `audio-concurrency.md`), and the code review checklist lives in `REVIEW.md`.
- GitHub Project v2 board settings live in `.agents/github-project.json` (with gitignored local overrides in `.agents/github-project.local.json`), while intermediate RPI artifacts live in `.rpi/` (gitignored) and durable summaries/checklists are posted to GitHub Issues via `.agents/skills/github-projects/scripts/gh_project.py`.
- Key verification commands: `bash scripts/pr-preflight.sh`, `bash scripts/ci-checks.sh`, `swift test --package-path TypeWhisperPluginSDK`, and `scripts/appstore/build-dev.sh --run`.
