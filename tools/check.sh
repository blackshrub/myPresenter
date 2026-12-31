#!/bin/bash
# Every check before a push, on our own server: GitHub runs none (owner, 17 Dec 2026).
#   tools/check.sh                       everything
#   tools/check.sh ui gateway            some parts: release gateway ui rust mac myplan remote booth companion
#   tools/check.sh android               both phone apps on Android, when the change needs it
#   tools/check.sh qa                    common tasks on the Web build with a real core, when a change touches a flow
#   tools/check.sh --fetch [parts]       only the downloads, so that the parts can run without a network after it
#   tools/check.sh --missing [parts]     without the parts that passed before for this same commit, as a release does
# Logs: target/check/*.log. For a commit without open changes it also keeps the results: tools/status.sh shows them on GitHub.
# What measures time runs last, alone: the tests of audio and the core, then myplan, booth, companion and qa. What these need
# is built and tested before, beside the first parts.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
root=$PWD logs=$PWD/target/check
mkdir -p "$logs"
fetch= missing=
case ${1:-} in --fetch) fetch=1; shift ;; --missing) missing=1; shift ;; esac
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
# The result of a part counts for the commit only when the files are exactly those of the commit. Our own server keeps
# the results in a folder that outlives a worktree (CHECK_RESULTS).
commit=$(git rev-parse HEAD) results=${CHECK_RESULTS:-$logs}
unchanged() { [[ -z $(git status --porcelain --untracked-files=no) && $(git rev-parse HEAD) == "$commit" ]]; }
unchanged || commit=
mkdir -p "$results" && before= || exit 1
if [[ -n $missing ]]; then
  [[ -n $commit ]] || { echo '--missing needs a commit without open changes' >&2; exit 2; }
  # `release` runs each time: it takes seconds, and what the world knows about our libraries changes without a commit.
  for p in $parts; do
    [[ $p != release && $(tac "$results/results-$commit" 2>/dev/null | awk -v p="$p" '$1 == p {print $2; exit}') == success ]] && before+=" $p"
  done
  parts=$(echo $(for p in $parts; do [[ " $before " == *" $p "* ]] || echo "$p"; done))
  echo "passed before for ${commit:0:8}:${before:- nothing}"
  [[ -n $parts ]] || { echo 'ready to push'; exit 0; }
fi
if [[ -n ${FFMPEG_DIR:-} ]]; then
  export PKG_CONFIG_PATH=$FFMPEG_DIR/lib/pkgconfig LD_LIBRARY_PATH=$FFMPEG_DIR/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
fi
if ! command -v flutter >/dev/null && { want ui || want booth || want qa; }; then echo 'flutter is not on PATH' >&2; exit 1; fi
export CARGO_TARGET_DIR=$root/target CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0 PYTHONDONTWRITEBYTECODE=1 WGPU_BACKEND=vulkan
[[ -f /opt/google/chrome/vk_swiftshader_icd.json ]] && export VK_DRIVER_FILES=/opt/google/chrome/vk_swiftshader_icd.json
export RUSTC_WRAPPER=nice # the compiler gives way to the tests that run beside it
on_card() { # a command that draws on the graphics card of the server, when it has one
  local icd=/usr/share/vulkan/icd.d/nvidia_icd.json
  if [[ -c /dev/nvidia0 && -f $icd ]]; then VK_DRIVER_FILES=$icd "$@"; else "$@"; fi
}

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
  node tools/languages.mjs --check || return 1
  (cd tools/package && /usr/bin/python3 -B -m unittest test_publish_stable test_texts)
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
  # The one test in a real browser. A release needs this part for its commit: web.sh only builds. It uses no assets:
  # in a new folder it would delete the ones that the other tests are writing.
  local chrome web; chrome=$(command -v google-chrome || command -v chromium) || { echo 'Chrome is missing'; return 1; }
  printf '#!/bin/sh\nexec %s --no-sandbox "$@"\n' "$chrome" >"$logs/chrome" && chmod +x "$logs/chrome"
  CHROME_EXECUTABLE=$logs/chrome ../tools/own-network.sh flutter test --no-pub --no-test-assets --platform chrome --reporter expanded \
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
  tools/own-network.sh cargo test --locked --offline -j 16 --no-fail-fast --manifest-path "$crate/Cargo.toml" "$@"
}
rust() {
  local c bad=0
  local -A pids=()
  for c in background engine api audio display renderer core; do cargo fetch --locked --manifest-path $c/Cargo.toml || return 1; done
  cargo run --release --locked -j 16 --manifest-path tools/scene/Cargo.toml -- "$logs/scene" >"$logs/rust-scene.log" 2>&1 & pids[scene]=$! # the engine for the browser
  # Cargo builds one crate at a time. The tests of each run beside the next build.
  for c in background engine api display renderer; do cargo_test $c >"$logs/rust-$c.log" 2>&1 & pids[$c]=$!; done
  # The sync test consumes audio faster than real time. Run it with the other clock tests after the builds.
  cargo_test audio --no-run >"$logs/rust-audio-build.log" 2>&1 & pids[audio-build]=$!
  { cargo_test core --no-run && on_card cargo_test core --lib -- web_scene::; } >"$logs/rust-draws.log" 2>&1 & pids[draws]=$! # minutes without a card
  for c in "${!pids[@]}"; do wait "${pids[$c]}" || { bad=1; echo "$c failed"; grep -E '^error|FAILED|panicked' -A4 "$logs/rust-$c.log"; }; done
  wait_for_others
  cargo_test audio || bad=1
  cargo_test core -- --skip web_scene:: || bad=1
  cargo_test core --lib -- --ignored import:: --skip canva || bad=1
  return $bad
}
# The engine's code for the Mac: the Mac build of a release is the only other place that compiles it.
mac() { tools/check-mac.sh; }

# the same booth, gateway and clients as before, without building or testing a phone app
myplan_packages() { cd apps/myplan && flock "$logs/myplan.lock" pnpm install --frozen-lockfile; }
myplan_app() { myplan_packages && pnpm lint && pnpm test:release && pnpm test; }
myplan() { ready myplan_app && cd apps/myplan && pnpm test:parity; }

# the speaker's remote: types, protocol tests, the portal and both phones' bundles
remote() {
  cd apps/remote && pnpm install --frozen-lockfile && pnpm build
}

# The app against a real core: the list that also ends the Mac release, so it cannot fail there first.
booth() {
  cargo build --locked --offline -j 16 --manifest-path core/Cargo.toml --bin mypresenter || return 1
  (cd ui && flutter pub get --enforce-lockfile) || return 1
  tools/bibles/free.sh "$logs/bibles" || return 1
  ln -sfn "$root/data/spelling" "$logs/spelling" || return 1   # the core looks for it beside the Bibles
  MYPRESENTER_CORE=$CARGO_TARGET_DIR/debug/mypresenter MYPRESENTER_LIBRARY=$root/core/tests/data/church-autolook.json \
    MYPRESENTER_BIBLES=$logs/bibles MYPRESENTER_TEST_PROFILE=$logs/booth-profile \
    on_card tools/own-network.sh tools/booth-tests.sh -j 4 # the live frame clock too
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
qa_programs() {
  [[ -x tools/qa/run ]] || { echo 'tools/qa/run is not in the public copy: it needs our own song library. Use tools/demo/run.'; return 1; }
  local web=
  (myplan_packages) || return 1 # the browser driver
  if [[ -z ${WEB:-} ]]; then # a release names the folder of its own Web app
    cargo run --release --locked -j 16 --manifest-path tools/scene/Cargo.toml || return 1
    (cd ui && flutter pub get --enforce-lockfile && flutter build web --release --no-pub --wasm --no-web-resources-cdn --base-href /) & web=$!
  fi
  cargo build --locked --release -j 16 --manifest-path core/Cargo.toml --bin mypresenter || { [[ -z $web ]] || wait $web; return 1; }
  [[ -z $web ]] || wait $web
}
qa() {
  ready qa_programs || return 1
  if [[ -n ${WEB:-} ]]; then
    for _ in {1..600}; do [[ -e $WEB/build-info.json ]] && break; sleep 1; done
    grep -qF "\"commit\":\"$(git rev-parse HEAD)\"" "$WEB/build-info.json" || { echo "$WEB is not the Web app of this commit"; return 1; }
  fi
  CORE_API=${QA_API:-127.0.0.1:4790} tools/qa/run
}

declare -A pid
keep() { if [[ -n $commit ]] && unchanged; then echo "$1 $2 $(<"$logs/$1.seconds")" >>"$results/results-$commit"; fi; }
run() { echo "$1 ..."; ( began=$SECONDS; "$1"; code=$?; echo $((SECONDS - began)) >"$logs/$1.seconds"; exit $code ) >"$logs/$1.log" 2>&1 & pid[$1]=$!; }
wait_for_others() { while [[ ! -e $logs/quiet ]]; do sleep 1; done; }
# Work of a later part that may run beside the first ones, and the question whether it went well
early=()
ahead() { rm -f "$logs/$1.exit"; ( "$1"; echo $? >"$logs/$1.exit" ) >"$logs/$1.log" 2>&1 & early+=($!); }
ready() { [[ $(cat "$logs/$1.exit") == 0 ]] || { tail -20 "$logs/$1.log"; return 1; }; }
failed=()
finish() { wait "${pid[$1]}" && { echo "$1 ok"; keep "$1" success; } || { failed+=("$1"); keep "$1" failure; echo "$1 FAILED, $logs/$1.log:"; grep -E '\[E\]$|FAILED|panicked|^error|failed$|^(FAIL|ERROR):' "$logs/$1.log" | head -20; tail -5 "$logs/$1.log"; }; }
rm -f "$logs/quiet"
for p in release gateway ui rust mac remote; do want $p && run $p; done
want myplan && ahead myplan_app
want qa && ahead qa_programs
for p in release gateway ui mac remote; do want $p && finish $p; done
((${#early[@]})) && wait "${early[@]}"
# A release compiles its Windows programs on this server at the same time (tools/package/rust-windows.sh).
windows=${WINDOWS_TOOLS:-/var/lib/mypresenter-build/windows}/lock
[[ -e $windows ]] && flock -w 1800 "$windows" true
touch "$logs/quiet"
want rust && finish rust
if want myplan; then run myplan; finish myplan; fi # it builds and starts the same core
if want booth; then run booth; finish booth; fi # so does this one
if want companion; then run companion; finish companion; fi # and this one
if want android; then run android; finish android; fi
if want qa; then run qa; finish qa; fi
if ((${#failed[@]})); then echo "NOT ready to push: ${failed[*]}"; exit 1; fi
echo 'ready to push'
