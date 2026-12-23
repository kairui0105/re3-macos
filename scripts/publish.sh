#!/usr/bin/env bash
# One-shot: create a GitHub repo from this folder, push, and trigger a
# release build. Requires an authenticated `gh` CLI (gh auth login).
#   usage: scripts/publish.sh <owner>/<repo> [--public]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="${1:?usage: publish.sh <owner>/<repo> [--public]}"
VISIBILITY="--private"
[ "${2:-}" = "--public" ] && VISIBILITY="--public"
TAG="${TAG:-v1.0.0}"

command -v gh >/dev/null || { echo "gh CLI not installed" >&2; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "run: gh auth login" >&2; exit 1; }

cd "$ROOT"
if [ ! -d .git ]; then
  git init -q
  git branch -M main
fi
git add -A
git commit -qm "re3 macOS universal build pipeline" || true

if ! gh repo view "$REPO" >/dev/null 2>&1; then
  gh repo create "$REPO" "$VISIBILITY" --source . --push
else
  git remote remove origin 2>/dev/null || true
  git remote add origin "https://github.com/$REPO.git"
  git push -u origin main
fi

echo ">> pushing tag $TAG to trigger the release workflow"
git tag -f "$TAG"
git push -f origin "$TAG"

echo ">> done. Build progress:"
echo "   https://github.com/$REPO/actions"
echo ">> once green, the public download link will be:"
echo "   https://github.com/$REPO/releases/latest"
