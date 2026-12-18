---
description: Guardrails for Mac App Store edition parity, sandboxed builds, and version sync.
paths:
  - "AppStore/**/*"
  - "appstore-project.yml"
  - "scripts/appstore/**/*"
  - "docs/appstore/**/*"
---

# Mac App Store Edition Rules

- Keep the direct-distribution app unchanged whenever modifying `APPSTORE`-gated code.
- When touching shared files between direct-distribution and App Store targets, verify both builds.
- Build and launch the sandboxed edition with `scripts/appstore/build-dev.sh --run`.
- Run `scripts/appstore/release-audit.sh` before App Store releases.
- Consult `docs/appstore/README.md` for architecture decisions, the bundled plugin list, and the release workflow.
- Ensure version consistency between direct and App Store editions (`python3 scripts/check_app_version_sync.py`).
