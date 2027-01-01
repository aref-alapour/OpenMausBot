#!/usr/bin/env bash
# Brings this personal build up to date with upstream and with the branches in FEATURES, rebuilds its installer, and
# installs it for this user. Run it from anywhere; it works on the worktree that holds this branch.
#
#   bash personal/update-and-build.sh               merge, build, install, push
#   bash personal/update-and-build.sh --no-install  merge and build only (the installer lands in release/)
#   bash personal/update-and-build.sh --no-main     leave upstream's main alone (while its new driver cannot be downloaded)
#
# Nothing is forced: a merge that conflicts, or a build that fails, stops the run and says where. pnpm has to be on PATH,
# or in the folder $PNPM_BIN names.
set -euo pipefail

cd "$(dirname "$0")/.."
branch=$(git rev-parse --abbrev-ref HEAD)
[ "$branch" = "personal/win-build-next" ] || { echo "STOP: this worktree is on '$branch', not on personal/win-build-next."; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "STOP: the worktree has changes; commit or stash them first."; git status --short; exit 1; }
[ -z "${PNPM_BIN:-}" ] || export PATH="$PNPM_BIN:$PATH"
command -v pnpm > /dev/null || { echo "STOP: pnpm is not on PATH. Set PNPM_BIN to the folder that holds it."; exit 1; }

install=yes
take_main=yes
for arg in "$@"; do
  case "$arg" in
    --no-install) install=no ;;
    --no-main) take_main=no ;;
    *) echo "STOP: unknown argument '$arg'."; exit 1 ;;
  esac
done

retry() { for _ in 1 2 3 4 5; do "$@" && return 0; sleep 5; done; return 1; }
git fetch -q upstream main || retry git fetch -q upstream main
git fetch -q origin || retry git fetch -q origin

merge() {
  local ref=$1
  if ! git merge --no-edit "$ref" > /dev/null 2>&1; then
    git merge --abort
    echo "STOP: merging $ref conflicts. By hand: git merge $ref, resolve, commit, then run this again."
    exit 1
  fi
}
[ "$take_main" = yes ] && merge upstream/main
while read -r line; do
  case "$line" in '' | '#'*) ;; *) merge "origin/$line" ;; esac
done < <(tr -d '\r' < personal/FEATURES)
echo "personal/win-build-next is at $(git rev-parse --short HEAD): $(git log -1 --format=%s)"

mkdir -p .omb-scratch
stamp=.omb-scratch/installed-lock.sha1
lock=$(sha1sum pnpm-lock.yaml | cut -c1-40)
if [ "$lock" != "$(cat "$stamp" 2> /dev/null)" ]; then
  echo "the lockfile changed since the last install: installing"
  CI=true pnpm install --frozen-lockfile --fetch-retries=10
  echo "$lock" > "$stamp"
fi

version=$(node -p "require('./package.json').version")
echo "building $version from $(git rev-parse --short HEAD): about half an hour"
OMB_PERSONAL_COMMIT=$(git rev-parse HEAD) pnpm package:win
# The build rewrites this file's line endings only.
git checkout -- electron/vendor/electron-updater.cjs 2> /dev/null || true
installer="release/OpenMausBot-$version-setup.exe"
[ -f "$installer" ] || { echo "STOP: $installer was not built."; exit 1; }
if [ -f release/win-unpacked/resources/app-update.yml ]; then echo "STOP: the build carries app-update.yml, so its updater would be on."; exit 1; fi
echo "built $installer ($(stat -c %s "$installer") bytes)"

if [ "$install" = yes ]; then
  powershell -NoProfile -ExecutionPolicy Bypass -File personal/install.ps1 \
    -Installer "$(cygpath -w "$PWD/$installer")" -Version "$version" \
    -BackupRoot "$(cygpath -w "${OMB_BACKUP_ROOT:-$PWD/../omb-backups}")"
  marker="$LOCALAPPDATA/Programs/openmausbot/resources/personal-build.json"
  [ -f "$marker" ] && echo "installed: $(tr -d '\n' < "$marker")"
fi

git push -q origin personal/win-build-next 2> /dev/null \
  || echo "NOT pushed to origin (the token may lack the workflow scope when main moved .github/workflows); the branch is safe in this worktree"
