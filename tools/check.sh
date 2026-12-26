#!/bin/bash
# Every check before a push, on our own server: GitHub runs none (owner, 17 Dec 2026).
#   tools/check.sh                       everything
#   tools/check.sh ui gateway            some parts: release gateway ui rust mac myplan remote booth companion
#   tools/check.sh android               both phone apps on Android, when the change needs it
#   tools/check.sh qa                    common tasks on the Web build with a real core, when a change touches a flow
#   tools/check.sh --fetch [parts]       only the downloads, so that the parts can run without a network after it
# Logs: target/check/*.log. For a commit without open changes it also keeps the results: tools/status.sh shows them on GitHub. Timing tests of the core run after the builds, alone, in their own network.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
root=$PWD logs=$PWD/target/check
mkdir -p "$logs"
fetch=; [[ ${1:-} == --fetch ]] && { fetch=1; shift; }
parts=${*:-release gateway ui rust mac myplan remote booth companion}
for p in $parts; do [[ " release gateway ui rust mac myplan remote booth companion android qa " == *" $p "* ]] || { echo "unknown part: $p" >&2; exit 2; }; done
want() { [[ " $parts " == *" $1 "* ]]; }

if want rust || want myplan; then
  tools/api-codegen/check-compat.sh || exit 1
fi
if want rust; then node tools/wgpu.mjs || exit 1; fi
if want release; then node tools/vulnerabilities.mjs || exit 1; fi

# FFmpeg and Flutter: CONTRIBUTING.md says what to install. Our own server names its copies in this file.
[[ -f tools/own-server.sh ]] && . tools/own-server.sh
if [[ -n ${FFMPEG_DIR:-} ]]; then
  export PKG_CONFIG_PATH=$FFMPEG_DIR/lib/pkgconfig LD_LIBRARY_PATH=$FFMPEG_DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
fi
if ! command -v flutter >/dev/null && { want ui || want booth || want qa; }; then echo 'flutter is not on PATH' >&2; exit 1; fi
export CARGO_TARGET_DIR=$root/target CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0 PYTHONDONTWRITEBYTECODE=1 WGPU_BACKEND=vulkan
[[ -f /opt/google/chrome/vk_swiftshader_icd.json ]] && export VK_DRIVER_FILES=/opt/google/chrome/vk_swiftshader_icd.json

# Python packages of the gateway and the parity test, installed again when either list changes
venv=$logs/venv
if want gateway || want rust || want myplan || want remote || want booth; then
  lists="gateway/requirements.txt apps/myplan/tests/requirements.txt"
  if ! cat $lists | cmp -s - "$venv/installed"; then
    python3 -m venv --clear "$venv" && "$venv/bin/pip" install -q -r gateway/requirements.txt -r apps/myplan/tests/requirements.txt >"$logs/venv.log" 2>&1 &&
      cat $lists >"$venv/installed" || { tail -5 "$logs/venv.log"; exit 1; }
  fi
  export PATH=$venv/bin:$PATH
  MYPRESENTER_PDFIUM=$(dirname "$(find "$venv" -name libpdfium.so | head -1)"); export MYPRESENTER_PDFIUM
fi

if [[ -n $fetch ]]; then
  if want rust || want mac || want myplan || want booth || want companion; then
    for c in background engine api audio display renderer core tools/api-codegen; do cargo fetch --locked --manifest-path $c/Cargo.toml || exit 1; done
  fi
  if want ui || want booth; then (cd ui && flutter pub get --enforce-lockfile) || exit 1; fi
  for a in myplan remote; do want $a && { (cd apps/$a && pnpm install --frozen-lockfile) || exit 1; }; done
  if want companion; then (cd apps/companion && corepack yarn install --immutable) || exit 1; fi
  exit 0
fi

release() {
  node tools/public/english.mjs || return 1
  (cd tools/package && /usr/bin/python3 -B -m unittest test_publish_stable)
}
gateway() {
  node --test gateway/test_qr.mjs || return 1
  (cd gateway && ls test_*.py | sed 's/\.py$//' |
    xargs -P 6 -I{} sh -c 'python -m unittest {} >"$0/gateway-{}.log" 2>&1 || { echo "{} failed"; tail -25 "$0/gateway-{}.log"; exit 1; }' "$logs")
}
ui() {
  cd ui || return 1
  flutter pub get --enforce-lockfile || return 1
  flutter analyze --no-pub || return 1
  # The test the Windows release runs in Chrome (tools/package/test-web-windows.ps1), so it cannot fail there first.
  local chrome web; chrome=$(command -v google-chrome || command -v chromium) || { echo 'Chrome is missing'; return 1; }
  printf '#!/bin/sh\nexec %s --no-sandbox "$@"\n' "$chrome" >"$logs/chrome" && chmod +x "$logs/chrome"
  CHROME_EXECUTABLE=$logs/chrome ../tools/own-network.sh flutter test --no-pub --platform chrome --reporter expanded \
    test/state_test.dart --name 'Live video progress' >"$logs/ui-chrome.log" 2>&1 & web=$!
  ui_tests || { wait $web; return 1; }
  wait $web || { tail -20 "$logs/ui-chrome.log"; return 1; }
}
ui_tests() {
  ../tools/own-network.sh flutter test --no-pub -j 12 --reporter expanded >"$logs/ui-tests.log" 2>&1 && return 0
  # A loaded server can drop a test process. A file counts as failed when it fails alone too.
  again=$(grep -E '\[E\]$' "$logs/ui-tests.log" | grep -oE 'ui/test/[A-Za-z0-9_/]+\.dart' | sed 's#^ui/##' | sort -u)
  [[ -n $again ]] || { tail -20 "$logs/ui-tests.log"; return 1; }
  echo "again, alone: $again"
  ../tools/own-network.sh flutter test --no-pub -j 2 --reporter expanded $again
}
cargo_test() { # crate, then arguments for cargo test; no NDI or OMT sender leaves this network namespace
  local crate=$1; shift
  tools/own-network.sh cargo test --locked --offline --no-fail-fast --manifest-path "$crate/Cargo.toml" "$@"
}
rust() {
  local c pids=() bad=0
  for c in background engine api audio display renderer core; do
    nice cargo test --locked -j 16 --no-run --manifest-path $c/Cargo.toml || return 1
  done
  for c in background engine api audio display renderer; do cargo_test $c >"$logs/rust-$c.log" 2>&1 & pids+=("$c:$!"); done
  for c in "${pids[@]}"; do wait "${c#*:}" || { bad=1; echo "${c%:*} failed"; grep -E 'FAILED|panicked' -A4 "$logs/rust-${c%:*}.log"; }; done
  wait_for_others
  cargo_test core || bad=1
  cargo_test core --lib -- --ignored import:: --skip canva || bad=1
  return $bad
}
# The engine's code for the Mac: the Mac build of a release is the only other place that compiles it.
mac() { tools/check-mac.sh; }

# the same booth, gateway and clients as before, without building or testing a phone app
myplan() {
  cd apps/myplan && pnpm install --frozen-lockfile && pnpm lint && pnpm test:release && pnpm test && pnpm test:parity
}

# the speaker's remote: types, protocol tests, the portal and both phones' bundles
remote() {
  cd apps/remote && pnpm install --frozen-lockfile && pnpm build
}

# The app against a real core: the list that also ends the Mac release, so it cannot fail there first.
booth() {
  # Measure the live frame clock on the server GPU when available.
  if [[ -c /dev/nvidia0 && -f /usr/share/vulkan/icd.d/nvidia_icd.json ]]; then
    export VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json
  fi
  cargo build --locked --offline -j 16 --manifest-path core/Cargo.toml --bin mypresenter || return 1
  (cd ui && flutter pub get --enforce-lockfile) || return 1
  MYPRESENTER_CORE=$CARGO_TARGET_DIR/debug/mypresenter MYPRESENTER_LIBRARY=$root/core/tests/data/church-autolook.json \
    MYPRESENTER_BIBLES=$root/data/bibles MYPRESENTER_TEST_PROFILE=$logs/booth-profile \
    tools/own-network.sh tools/booth-tests.sh -j 4
}

# The module for Bitfocus Companion against a real core, and its package. Bitfocus lists only modules with MIT source and
# a yarn.lock, so this folder has its own licence and its own package manager.
companion() {
  export COREPACK_ENABLE_DOWNLOAD_PROMPT=0
  (cd apps/companion && corepack yarn install --immutable && corepack yarn types && corepack yarn companion-module-check) || return 1
  cargo build --locked --offline -j 16 --manifest-path core/Cargo.toml --bin mypresenter || return 1
  # An address that is not loopback: only then the core asks for the token.
  (cd apps/companion && MYPRESENTER_CORE=$CARGO_TARGET_DIR/debug/mypresenter MYPRESENTER_LAN=192.0.2.1 \
    ../../tools/own-network.sh sh -c 'ip addr add 192.0.2.1/32 dev lo; exec node --test --test-timeout=60000 tests/*.test.ts') || return 1
  (cd apps/companion && corepack yarn package)
}

android() { bash tools/check-android.sh; }

# the steps and times of common tasks (tools/qa/tasks.mjs), on the Web build the server ships
qa() {
  [[ -x tools/qa/run ]] || { echo 'tools/qa/run is not in the public copy: it needs our own song library. Use tools/demo/run.'; return 1; }
  (cd apps/myplan && pnpm install --frozen-lockfile) || return 1 # the browser driver
  local web
  (cd ui && flutter pub get --enforce-lockfile && flutter build web --release --no-pub --wasm --no-web-resources-cdn --base-href /) & web=$!
  cargo build --locked --offline --release -j 16 --manifest-path core/Cargo.toml --bin mypresenter || { wait $web; return 1; }
  wait $web || return 1
  tools/qa/run
}

declare -A pid
# The result of a part counts for the commit only when the files are exactly those of the commit.
commit=$(git rev-parse HEAD)
unchanged() { [[ -z $(git status --porcelain --untracked-files=no) && $(git rev-parse HEAD) == "$commit" ]]; }
unchanged || commit=
keep() { if [[ -n $commit ]] && unchanged; then echo "$1 $2 $(<"$logs/$1.seconds")" >>"$logs/results-$commit"; fi; }
run() { echo "$1 ..."; ( began=$SECONDS; "$1"; code=$?; echo $((SECONDS - began)) >"$logs/$1.seconds"; exit $code ) >"$logs/$1.log" 2>&1 & pid[$1]=$!; }
wait_for_others() { while [[ ! -e $logs/quiet ]]; do sleep 1; done; }
failed=()
finish() { wait "${pid[$1]}" && { echo "$1 ok"; keep "$1" success; } || { failed+=("$1"); keep "$1" failure; echo "$1 FAILED, $logs/$1.log:"; grep -E '\[E\]$|FAILED|panicked|^error|failed$|^(FAIL|ERROR):' "$logs/$1.log" | head -20; tail -5 "$logs/$1.log"; }; }
rm -f "$logs/quiet"
for p in release gateway ui rust mac remote; do want $p && run $p; done
for p in release gateway ui mac remote; do want $p && finish $p; done
touch "$logs/quiet"
want rust && finish rust
if want myplan; then run myplan; finish myplan; fi # it builds and starts the same core
if want booth; then run booth; finish booth; fi # so does this one
if want companion; then run companion; finish companion; fi # and this one
if want android; then run android; finish android; fi
if want qa; then run qa; finish qa; fi # after myplan: both start a core
if ((${#failed[@]})); then echo "NOT ready to push: ${failed[*]}"; exit 1; fi
echo 'ready to push'
