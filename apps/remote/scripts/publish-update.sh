#!/usr/bin/env bash
# Only compatible native runtimes receive this JavaScript update.
set -euo pipefail
cd "$(dirname "$0")/.."
test -n "${1:-}" || { echo 'Supply an update message.'; exit 2; }
git fetch origin main
test "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)"
test -z "$(git status --porcelain -- . ../../gateway)"
export EAS_BUILD_PROFILE=production EXPO_NO_TELEMETRY=1
pnpm build
npx --yes eas-cli@27.11.0 update --channel production --environment production --message "$1" --non-interactive
