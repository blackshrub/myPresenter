#!/usr/bin/env bash
# myPlan CI on our own server. The pre-push hook runs it before code reaches GitHub.
#
#   scripts/ci.sh        types, lint, unit, gateway and contract checks, side by side
#   scripts/ci.sh full   before a release: also Flutter parity, the real booth and Chromium
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-quick}
[[ "$mode" == quick || "$mode" == full ]] || { echo 'Use ci.sh or ci.sh full.' >&2; exit 2; }
# The release gate already covered this exact commit.
if [[ "$mode" == quick && -z "$(git status --porcelain)" &&
  "$(node -p "try{require('./artifacts/reports/web.json').identity.commit}catch{''}")" == "$(git rev-parse HEAD)" ]]; then
  echo 'ok    checked in full before'
  exit 0
fi
export PYTHONDONTWRITEBYTECODE=1 EXPO_NO_TELEMETRY=1 EXPO_NO_DOTENV=1 SENTRY_DISABLE_AUTO_UPLOAD=true
unset MYPLAN_LOCAL_TEST MYPLAN_TEST_UPDATES

work=$(mktemp -d)
declare -A names=()
stop() {
  if [[ ${#names[@]} -gt 0 ]]; then kill "${!names[@]}" 2>/dev/null || true; fi
  rm -rf "$work"
}
trap stop EXIT
run() {
  local name=$1
  shift
  "$@" >"$work/$name.log" 2>&1 &
  names[$!]=$name
}
finish() { # report each check as it ends, and stop at the first failure
  local pid status name
  while [[ ${#names[@]} -gt 0 ]]; do
    status=0
    wait -n -p pid "${!names[@]}" || status=$?
    name=${names[$pid]}
    unset "names[$pid]"
    if [[ $status -ne 0 ]]; then
      echo "FAIL  $name"
      tail -n 40 "$work/$name.log"
      exit 1
    fi
    echo "ok    $name"
  done
}

. scripts/python-env.sh
pnpm install --frozen-lockfile --silent

run types pnpm types
run lint pnpm lint
mkdir -p artifacts
run unit pnpm test --json --outputFile=artifacts/components.json
run release pnpm test:release
run openapi pnpm exec openapi-typescript ../../contracts/myplan/openapi.yaml -o src/services/api/contract.ts --check
run generated python scripts/contract.py --check
run wire python tests/wire_contract.py
run contract python tests/check-contract.py --port 0
for file in ../../gateway/test_*.py; do
  run "gateway-$(basename "$file" .py)" python -m unittest discover -s ../../gateway -p "$(basename "$file")"
done
if [[ "$mode" == full ]]; then run web pnpm build:web; fi
finish
[[ "$mode" == full ]] || exit 0

# Flutter and FFmpeg: set FLUTTER_ROOT and FFMPEG_DIR, or let tools/own-server.sh name this server's.
[[ -f ../../tools/own-server.sh ]] && . ../../tools/own-server.sh
export PATH="${FLUTTER_ROOT:+$FLUTTER_ROOT/bin:}$PATH"
: "${FFMPEG_DIR:?set FFMPEG_DIR to an FFmpeg 8.1 with its headers and shared libraries}"
export PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH=${PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH:-/opt/google/chrome/chrome}
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$(git rev-parse --show-toplevel)/target}
export CARGO_BUILD_JOBS=${CARGO_BUILD_JOBS:-20}
# bindgen needs a libclang. Outside an LLVM install it also needs the compiler's own headers.
if [[ -z "${LIBCLANG_PATH:-}" ]] && ! ldconfig -p | grep -q 'libclang[-.0-9]*\.so'; then
  python -c 'import clang.native' 2>/dev/null || pip install --quiet libclang
  LIBCLANG_PATH=$(python -c 'import clang.native as n; print(n.__path__[0])')
  export LIBCLANG_PATH BINDGEN_EXTRA_CLANG_ARGS="-isystem $(gcc -print-file-name=include)"
fi
flutter_parity() {
  cd ../../ui
  flutter pub get --enforce-lockfile
  ../tools/own-network.sh flutter test --no-pub test/myplan_parity_test.dart test/lyric_languages_test.dart test/operator_contract_test.dart
}
run flutter flutter_parity
run updates pnpm test:updates
run booth nice -n 10 bash scripts/check-booth.sh
finish
# Chromium alone, so a busy machine cannot turn a timeout into a failure.
run browser env MYPLAN_TEST_UPDATES=1 pnpm exec playwright test --workers=6
finish
# The receipt ship.sh needs to release this commit.
run report node scripts/report.mjs web
finish
