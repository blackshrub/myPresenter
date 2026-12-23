#!/usr/bin/env bash
# Both phone apps on Android, on our own server, when the change needs it (tools/check.sh android).
# Not part of a push or a release: the owner keeps device tests inside development (AGENTS.md).
#
#   tools/check-android.sh            myPlan on an emulator, and the Remote APK
#   tools/check-android.sh myplan     the PIC journey, the PDF share, an OTA, its rollback and its return
#   tools/check-android.sh remote     the Remote APK for phones and emulators
#
# myPlan is tested as committed. The emulator is made for this run and removed after it. The test app is
# built again only when the native side changes; its code comes over the air, as on a phone.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD sha=$(git rev-parse HEAD)
parts=${*:-myplan remote}
for p in $parts; do [[ "$p" == myplan || "$p" == remote ]] || { echo "unknown part: $p" >&2; exit 2; }; done
want() { [[ " $parts " == *" $1 "* ]]; }
logs=$root/target/check
mkdir -p "$logs"
work=$(mktemp -d)
emulator=
cleanup() {
  trap - EXIT
  kill $(jobs -p) 2>/dev/null || true
  if [[ -n "$emulator" ]]; then wait "$emulator" 2>/dev/null || true; fi
  rm -rf "${work:?}"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

export ANDROID_HOME=${ANDROID_HOME:-/opt/android-sdk} NODE_ENV=production CI=1
export ANDROID_SDK_ROOT=$ANDROID_HOME EXPO_NO_TELEMETRY=1 EXPO_NO_DOTENV=1 SENTRY_DISABLE_AUTO_UPLOAD=true PYTHONDONTWRITEBYTECODE=1
export PATH=$PATH:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/cmdline-tools/latest/bin:$HOME/.maestro/bin
port=${MYPLAN_EMULATOR_PORT:-5592} device=emulator-${MYPLAN_EMULATOR_PORT:-5592}

apk() { # app, ABIs: its release APK, built outside the checkout
  mkdir -p "$work/$1"
  git archive "$sha:apps/$1" | tar -x -C "$work/$1"
  cd "$work/$1"
  if [[ "$1" == remote ]]; then # the Firebase file of the Remote is kept outside Git
    install -m600 "${REMOTE_FIREBASE_FILE:-/var/lib/mypresenter-remote-qa/google-services.json}" google-services.json
  else
    export MYPLAN_LOCAL_TEST=1 MYPLAN_TEST_UPDATES=1
  fi
  pnpm install --frozen-lockfile --prefer-offline --prod=false
  pnpm exec expo prebuild --platform android --no-install
  # ninja starts a compiler for every core it may use, and this server also runs production
  (cd android && nice -n 10 taskset -c 0-15 ./gradlew --no-daemon --max-workers=4 "-PreactNativeArchitectures=$2" :app:assembleRelease)
  test -s android/app/build/outputs/apk/release/app-release.apk
}
boot() { # until Android answers, as long as the emulator lives
  for ((i = 0; i < 300; i++)); do
    kill -0 "$emulator" || { tail -20 "$logs/android-emulator.log"; return 1; }
    if [[ "$(adb -s "$device" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" == 1 ]] &&
      [[ "$(adb -s "$device" shell pm path android 2>/dev/null)" == package:* ]]; then
      adb -s "$device" shell wm dismiss-keyguard
      return 0
    fi
    sleep 1
  done
  echo 'the emulator did not start within five minutes' >&2
  return 1
}

declare -A names=()
run() { local name=$1; shift; echo "$name ..."; ( "$@" ) >"$logs/android-$name.log" 2>&1 & names[$!]=$name; }
finish() {
  local pid status
  while ((${#names[@]})); do
    status=0
    wait -n -p pid "${!names[@]}" || status=$?
    if ((status)); then echo "${names[$pid]} FAILED"; tail -40 "$logs/android-${names[$pid]}.log"; exit 1; fi
    echo "${names[$pid]} ok"
    unset "names[$pid]"
  done
}

if want myplan; then
  command -v maestro >/dev/null || { echo 'Install Maestro 2.6.1 first.' >&2; exit 1; }
  if adb devices | cut -f1 | grep -Fx "$device" >/dev/null; then echo "$device is in use. Set MYPLAN_EMULATOR_PORT." >&2; exit 1; fi
  export ANDROID_AVD_HOME=$work/avd
  mkdir -p "$ANDROID_AVD_HOME"
  echo no | avdmanager create avd -n myPlanCheck -k 'system-images;android-35;google_apis;x86_64' --device pixel_7 >/dev/null
  emulator -avd myPlanCheck -port "$port" -no-window -no-audio -no-snapshot -no-boot-anim -gpu swiftshader_indirect \
    >"$logs/android-emulator.log" 2>&1 &
  emulator=$!
  (cd apps/myplan && pnpm install --frozen-lockfile --silent)
  runtime=$(cd apps/myplan && MYPLAN_LOCAL_TEST=1 MYPLAN_TEST_UPDATES=1 node scripts/runtime.mjs |
    node -p 'JSON.parse(require("fs").readFileSync(0, "utf8")).android')
  [[ "$runtime" =~ ^[a-f0-9]{40}$ ]]
  export MYPLAN_APK=${XDG_CACHE_HOME:-$HOME/.cache}/myplan-ci/apk/$runtime.apk
  run updates bash -c 'cd apps/myplan && pnpm test:updates'
  if [[ -s "$MYPLAN_APK" ]]; then touch "$MYPLAN_APK"; echo "myplan ok, built before for this native version"; else run myplan apk myplan x86_64; fi
  run emulator boot
fi
if want remote; then run remote apk remote arm64-v8a,x86_64; fi
finish

if want myplan; then
  cd apps/myplan
  . scripts/python-env.sh
  if [[ ! -s "$MYPLAN_APK" ]]; then
    mkdir -p "$(dirname "$MYPLAN_APK")"
    cp "$work/myplan/android/app/build/outputs/apk/release/app-release.apk" "$MYPLAN_APK.new"
    mv "$MYPLAN_APK.new" "$MYPLAN_APK"
  fi
  find "$(dirname "$MYPLAN_APK")" -name '*.apk' -mtime +30 -delete
  # Alone on the machine, so a busy build cannot turn a timeout into a failure.
  run device bash scripts/ci-device.sh android "$device"
  finish
fi
