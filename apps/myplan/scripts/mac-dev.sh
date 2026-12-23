#!/usr/bin/env bash
# Run on the Mac. The shared device controller keeps its own connection.
set -euo pipefail
umask 077
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
project=/srv/gkbj-group/mypresenter/apps/myplan
bundle=org.gkbj.myplan.test
cache="$HOME/Library/Caches/$bundle"
mkdir -p "$cache"
cd "$cache"

sim=$(xcrun simctl list devices available -j | node -e '
  const { devices } = JSON.parse(require("fs").readFileSync(0));
  const matches = Object.entries(devices).filter(([runtime]) => runtime.includes(".iOS-"))
    .flatMap(([, list]) => list).filter(d => d.name === "myPlan");
  if (matches.length !== 1) {
    console.error("Perlu tepat satu simulator iOS bernama myPlan.");
    process.exit(1);
  }
  console.log(matches[0].udid);
')
[[ "$sim" =~ ^[a-fA-F0-9-]{36}$ ]] || exit 2
echo "myPlan • $sim"
check_target() {
  ssh -n vm101 "/var/lib/myplan-mobile-qa/check-target.sh '$sim'"
}
check_target
xcrun simctl bootstatus "$sim" -b

# A JS edit never invalidates the installed client. Detect a replaced app
# (including a Release QA install with the same bundle ID) by container path.
inputs='package.json pnpm-lock.yaml pnpm-workspace.yaml .pnpmfile.cjs patches/*.patch app.config.ts assets/icon.png assets/foreground.png'
manifest=$(ssh -n vm101 "set -e; /var/lib/myplan-mobile-qa/serve.sh >&2; cd '$project'; sha256sum $inputs")
fingerprint=$(printf '%s\n' "$manifest" "$(xcodebuild -version)" "$(uname -m)" | shasum -a 256)
installed=$(xcrun simctl get_app_container "$sim" "$bundle" app 2>/dev/null || true)
receipt="$cache/$sim.debug"
app="$cache/derived/Build/Products/Debug-iphonesimulator/myPlan.app"
# A simulator build for this Mac can be installed on another compatible
# simulator. Older sessions stored the fingerprint in the device receipt.
built=$(cat "$cache/built" 2>/dev/null || true)
if [[ -z "$built" ]]; then
  for previous in "$cache"/*.debug; do
    if [[ -f "$previous" && "$(cat "$previous")" == "$fingerprint "* ]]; then
      built=$fingerprint
      break
    fi
  done
fi
if [[ -n "$installed" && "$(cat "$receipt" 2>/dev/null || true)" == "$fingerprint $installed" ]]; then
  echo "Memakai development build yang sudah terpasang."
else
  if [[ ! -d "$app" || "$built" != "$fingerprint" ]]; then
    echo "Menyiapkan development build myPlan…"
    mkdir -p project
    cd project
    ssh -n vm101 "cd '$project' && tar -czf - $inputs metro.config.js tsconfig.json src" | tar -xzf -
    printf '%s\n' "$manifest" | shasum -a 256 -c - >/dev/null
    if ! node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 24 ? 1 : 0)' ||
       [[ "$(pnpm --version 2>/dev/null || true)" != 12.23.0 ]]; then
      tools_path=$(npx --yes --package=node@26.13.1 --package=pnpm@12.23.0 -c 'node -p process.env.PATH')
      export PATH="$tools_path"
    fi
    export CI=1 EXPO_NO_TELEMETRY=1 EXPO_NO_DOTENV=1 SENTRY_DISABLE_AUTO_UPLOAD=true
    export MYPLAN_LOCAL_TEST=1 MYPLAN_TEST_UPDATES=0 NODE_ENV=development
    export RCT_NO_LAUNCH_PACKAGER=1 SKIP_BUNDLING=1
    pnpm install --frozen-lockfile --prod=false
    pnpm exec expo prebuild --platform ios --no-install --clean
    (cd ios && pod install)
    echo "Xcode sedang membangun myPlan untuk simulator…"
    xcodebuild -workspace ios/myPlan.xcworkspace -scheme myPlan -configuration Debug \
      -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$cache/derived" \
      -quiet -jobs 4 CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- ONLY_ACTIVE_ARCH=YES \
      COMPILER_INDEX_STORE_ENABLE=NO build
    printf '%s\n' "$fingerprint" > "$cache/built"
  fi
  check_target
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" == "$bundle" ]]
  xcrun simctl install "$sim" "$app"
  installed=$(xcrun simctl get_app_container "$sim" "$bundle" app)
  printf '%s\n' "$fingerprint $installed" > "$receipt"
fi

# Keep this connection independent from the shared agent-device bridge.
tunnel=
trap 'if [[ -n "$tunnel" ]]; then kill "$tunnel" 2>/dev/null || true; fi' EXIT
trap 'exit 0' INT TERM HUP
started=false
failures=0
while (( failures < 5 )); do
  ssh -nNT -o ControlMaster=no -o ControlPath=none -o ExitOnForwardFailure=yes \
    -o ConnectTimeout=10 -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
    -L 127.0.0.1:8297:127.0.0.1:8297 -L 127.0.0.1:18745:127.0.0.1:18745 vm101 &
  tunnel=$!
  ready=false
  for attempt in {1..30}; do
    sleep 1
    kill -0 "$tunnel" 2>/dev/null || break
    if curl -fs --max-time 2 http://127.0.0.1:8297/status | grep -q 'packager-status:running' &&
       curl -fs --max-time 2 -o /dev/null -H 'Content-Type: application/json' -d '{}' http://127.0.0.1:18745/fixture; then
      ready=true
      break
    fi
  done
  if $ready; then
    if ! $started; then
      xcrun simctl openurl "$sim" 'myplan-test://expo-development-client/?url=http%3A%2F%2F127.0.0.1%3A8297&__expo_disable_fab=1'
      started=true
    fi
    echo "Metro dan API uji terhubung. Biarkan Terminal terbuka. Tekan Control-C untuk memutus sambungan myPlan."
    failures=0
    if wait "$tunnel"; then exit 0; fi
  else
    kill "$tunnel" 2>/dev/null || true
    wait "$tunnel" 2>/dev/null || true
    if ! $started; then break; fi
  fi
  tunnel=
  failures=$((failures + 1))
  echo "Koneksi terputus. Menyambungkan kembali myPlan…"
  sleep 3
done
echo "Sambungan myPlan gagal. Periksa koneksi vm101 dan port 8297 serta 18745 di Mac." >&2
exit 1
