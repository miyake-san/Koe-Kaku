#!/usr/bin/env bash
# Sync upstream/main into origin/main (ff-only) and prepare a safe PR branch into custom.
#
# Usage:
#   bash scripts/sync-upstream.sh [--no-push-main] [--branch NAME]
#
# Never commits directly to main. Uses a true merge commit (--no-ff) onto custom
# so git preserves merge-base history and future upstream syncs do not repeat conflicts.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
push_main=true
branch_name="chore/sync-upstream-$(date -u +%Y%m%d)"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --no-push-main) push_main=false; shift ;;
    --branch) branch_name="${2:-}"; shift 2 ;;
    -h|--help)
      sed -n '2,10p' "$0"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

cd "$repo_root"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "error: working tree is not clean. Commit or stash changes first." >&2
  exit 1
fi

# Activate .gitattributes merge=ours protection for Koe-Kaku brand assets.
git config merge.ours.driver true

echo "[sync-upstream] Fetching origin and upstream..."
git fetch origin
git fetch upstream

echo "[sync-upstream] Fast-forwarding local main to upstream/main..."
git fetch upstream main:main 2>/dev/null || {
  current_branch="$(git rev-parse --abbrev-ref HEAD)"
  git checkout main
  git merge --ff-only upstream/main
  git checkout "$current_branch"
}

if [[ "$push_main" == "true" ]]; then
  echo "[sync-upstream] Pushing clean mirror main to origin/main..."
  git push origin main
fi

echo "[sync-upstream] Updating local custom to origin/custom..."
git checkout custom
git merge --ff-only origin/custom

behind_count="$(git rev-list --count custom..main)"
if [[ "$behind_count" -eq 0 ]]; then
  echo "[sync-upstream] custom already contains all commits from main."
  exit 0
fi

echo "[sync-upstream] Creating sync branch '$branch_name' ($behind_count upstream commits)..."
git checkout -b "$branch_name" custom

set +e
git merge --no-ff --no-edit main
merge_status=$?
set -e

if [[ "$merge_status" -ne 0 ]]; then
  echo ""
  echo "[sync-upstream] Merge paused with conflicts in:"
  git diff --name-only --diff-filter=U
  echo ""
  echo "Resolve conflicts keeping Koe-Kaku overrides intact, then run:"
  echo "  python3 scripts/check_koe_kaku_fork.py"
  echo "  bash scripts/ci-checks.sh"
  echo "  git commit"
  echo "  git push -u origin $branch_name"
  echo "  gh pr create --base custom --head $branch_name --title \"(chore) Sync upstream main into custom\""
  echo ""
  echo "IMPORTANT: Always merge the PR into custom using 'Create a merge commit' (never Squash or Rebase)."
  exit 1
fi

echo "[sync-upstream] Verifying Koe-Kaku fork guardrails..."
python3 scripts/check_koe_kaku_fork.py
bash scripts/ci-checks.sh

echo ""
echo "[sync-upstream] Merge succeeded and all guardrails passed!"
echo "Next steps:"
echo "  git push -u origin $branch_name"
echo "  gh pr create --base custom --head $branch_name --title \"(chore) Sync upstream main into custom\""
echo "  # Merge using 'Create a merge commit' (never Squash or Rebase)."
