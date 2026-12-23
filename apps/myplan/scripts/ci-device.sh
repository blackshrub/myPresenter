#!/usr/bin/env bash
# The job creates a single disposable runner device. Never select by "booted".
set -euo pipefail
cd "$(dirname "$0")/.."
target=${1:?ios or android}
device=${2:?UDID or emulator serial}
port=$(node -p "require('./tests/service.json').updatesPort")
[[ "$port" =~ ^[0-9]{4,5}$ ]]
export MYPLAN_FIXTURE_PORT="$port"
case "$target" in
  ios)
    MYPLAN_SIMULATOR="$device" bash scripts/verify-ios.sh install
    ;;
  android)
    [[ "$device" =~ ^emulator-[0-9]+$ ]]
    adb -s "$device" reverse "tcp:$port" "tcp:$port"
    adb -s "$device" install "${MYPLAN_APK:-android/app/build/outputs/apk/release/app-release.apk}"
    ;;
  *) exit 2 ;;
esac

mkdir -p artifacts
python3 -u tests/server.py --port "$port" --sources --updates dist/ota > artifacts/gateway.log 2>&1 &
server=$!
trap 'kill -TERM "$server" 2>/dev/null || true; wait "$server" || true' EXIT
for ((i=0; i<60; i++)); do
  if ! kill -0 "$server" 2>/dev/null; then tail -20 artifacts/gateway.log; exit 1; fi
  if curl -fs "http://127.0.0.1:$port/__updates/$target" >/dev/null; then break; fi
  sleep 1
done
node scripts/test-updates.mjs "$target" "$device" "$port"
python3 tests/check-radius.py | tee artifacts/measurements.txt
bash scripts/verify-device.sh "$target" "$device"
node scripts/report.mjs "$target"
