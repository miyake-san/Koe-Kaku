## Koe-Kaku Fork & Upstream Sync Guidelines

- `custom` is the **default branch** on GitHub (`miyake-san/Koe-Kaku`); all fork-specific changes and feature PRs target `custom`.
- `main` must remain an **untouched mirror of `upstream/main`** (never commit fork changes to `main`).
- Upstream GitHub Actions workflows (`.github/workflows/release.yml`, `appstore-testflight.yml`, `codeql.yml`, `update-plugin-downloads.yml`, `build.yml`, `pr-guard.yml`, etc.) stay **disabled** on GitHub; fork CI runs exclusively via `.github/workflows/koe-kaku-ci.yml` on PRs and pushes to `custom`.

### Upstream Sync Workflow (PR `main` → `custom`)

One-time remote and merge driver setup (already configured locally, shared across worktrees):

```bash
git remote add upstream https://github.com/TypeWhisper/typewhisper-mac.git
git remote set-url --push upstream DISABLE
git config merge.ours.driver true
```

To pull new commits from `TypeWhisper/typewhisper-mac` into `custom` via a validated PR without breaking Koe-Kaku branding, assets, or telemetry/Sparkle neutralization:

```bash
bash scripts/sync-upstream.sh
```

What `scripts/sync-upstream.sh` does:
1. Fetches `upstream` and `origin`, fast-forwards `main` (`--ff-only`) to `upstream/main`, and pushes `origin main`.
2. Creates a sync branch `chore/sync-upstream-YYYYMMDD` from `custom` and merges `main` with `--no-ff` (while `.gitattributes` `merge=ours` preserves Koe-Kaku icon/brand assets).
3. Runs `python3 scripts/check_koe_kaku_fork.py` and `bash scripts/ci-checks.sh` so any regression in branding, asset SHA-256 hashes, Sparkle feed/key neutralization, or `KoeKakuForkPolicy` wiring fails immediately.
4. Push the sync branch and open a PR targeting `custom`. **Always merge upstream sync PRs into `custom` using "Create a merge commit"** (never Squash or Rebase) so Git preserves the merge-base with `main` and future syncs do not repeat conflicts.

For new features or fixes, branch from `custom` (`git checkout -b feat/<name> custom`) and open a PR back into `custom` — never commit directly to `main`.

### Fork Policy, Updates & Telemetry Guardrails

- **Sparkle updates are disabled by default** via `KOE_KAKU_SPARKLE_FEED_URL =` and `KOE_KAKU_SPARKLE_PUBLIC_ED_KEY =` in `CodeSigning.xcconfig`, `SUEnableAutomaticChecks = false` and `SUSendProfileInfo = false` in `Info.plist`, and `KoeKakuForkPolicy.isSparkleUpdaterEnabled()`. To enable fork-owned Sparkle updates later, set both build settings to your own HTTPS appcast and EdDSA public key (upstream `typewhisper.github.io` / `typewhisper.com` feeds and the upstream key are rejected defensively).
- **Upstream commercial/account/telemetry endpoints are blocked by default** (`KOE_KAKU_ENABLE_UPSTREAM_SERVICES = NO`): Polar licensing (`api.polar.sh` / UTM checkout links), Discord claim (`community.typewhisper.com`), and upstream account sync (`app.typewhisper.com`) are guarded by `TypeWhisper/App/KoeKakuForkPolicy.swift`, while community plugin and term-pack catalogs remain available.
- **Brand asset integrity** is pinned in `assets/koe-kaku-assets.sha256.json` and enforced by `scripts/check_koe_kaku_fork.py` (which also runs inside `bash scripts/ci-checks.sh` via `scripts/test_check_koe_kaku_fork.py`). After intentional Koe-Kaku icon changes, refresh the manifest with `python3 scripts/check_koe_kaku_fork.py --update-asset-manifest`.

### Minimize Conflict Surface

- **Isolate signing, Bundle ID, and Sparkle overrides in `CodeSigning.local.xcconfig`** (already ignored by `.gitignore`). Never commit personal `DEVELOPMENT_TEAM`, `CODE_SIGN_IDENTITY`, or machine-specific signing overrides to `project.pbxproj` or `CodeSigning.xcconfig`.
- **Implement new functionality as plugins using `TypeWhisperPluginSDK`** (for example, `FolderExportPlugin` or post-processing pipelines) or in dedicated `KoeKaku*.swift` files instead of scattering edits across upstream files under `TypeWhisper/`.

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
