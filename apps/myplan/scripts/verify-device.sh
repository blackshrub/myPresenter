#!/usr/bin/env bash
# Requires a dedicated emulator or simulator and a disposable seeded booth.
set -euo pipefail
cd "$(dirname "$0")/.."
platform=${1:?android or ios}
device=${2:?select the dedicated test device}
export MAESTRO_CLI_NO_ANALYTICS=1
mkdir -p artifacts
read_example() { node -p "require('./tests/service.json')['$1']"; }
flow() {
  maestro --device "$device" test --test-output-dir artifacts --debug-output artifacts/maestro \
    -e LABEL="$(read_example label)" -e INVALID="$(read_example invalidPhone)" \
    -e NATIONAL="$(node -p "require('./tests/service.json').phone.slice(1)")" -e OTP="$(read_example otp)" -e CARD="$(read_example card)" \
    -e TITLE_SUFFIX="$(node -p "const x=require('./tests/service.json');x.newTitle.slice(x.card.length)")" \
    -e NAME="$(read_example name)" -e NEW_TITLE="$(read_example newTitle)" \
    -e DRIVE_LINK="$(read_example driveLink)" -e DRIVE_FILE="$(read_example driveFile)" \
    -e CANVA_EDIT="$(read_example canvaEditLink)" -e ITEM="$(read_example item)" \
    -e SOURCES="$(read_example sourcesLabel)" \
    -e FILE="$(read_example file)" -e RECEIPT="$(read_example receipt)" "e2e/$1.yaml"
}
if [[ "$platform" == ios ]]; then
  [[ "$device" =~ ^[a-fA-F0-9-]{36}$ ]]
elif [[ "$platform" == android ]]; then
  [[ "$device" =~ ^emulator-[0-9]+$ ]]
else
  exit 2
fi
if ! command -v maestro >/dev/null; then
  mkdir -p build
  if ! [[ -x build/maestro/bin/maestro ]]; then
    curl -fL --retry 2 https://github.com/mobile-dev-inc/Maestro/releases/download/cli-2.6.1/maestro.zip -o build/maestro.zip
    echo '3440825f514f537c6a96bcf5de995780c2a4a7f83a43208fdc95d4f1fecfad3b  build/maestro.zip' | shasum -a 256 -c -
    unzip -qo build/maestro.zip -d build
  fi
  export PATH="$PWD/build/maestro/bin:$PATH"
fi
if [[ "${MYPLAN_FLOW:-all}" != share ]]; then flow pic; fi
if [[ "$platform" == ios ]]; then
  app="$PWD/build/sender.app"
  mkdir -p "$app"
  cp tests/renungan.pdf "$app/"
  cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>sender</string>
<key>CFBundleIdentifier</key><string>org.gkbj.myplan.test.sender</string>
<key>CFBundleDisplayName</key><string>PDF fixture</string>
<key>CFBundleName</key><string>sender</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
PLIST
  xcrun --sdk iphonesimulator swiftc -parse-as-library -target "$(uname -m)-apple-ios18.0-simulator" \
    -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" tests/share-pdf.swift -o "$app/sender"
  codesign -s - --force "$app"
  xcrun simctl install "$device" "$app"
  trap 'xcrun simctl uninstall "$device" org.gkbj.myplan.test.sender' EXIT
else
  serial_adb() { adb -s "$device" "$@"; }
  shelf=content://media/external/downloads
  target=/sdcard/Download/renungan.pdf
  if serial_adb shell test -e "$target"; then
    serial_adb exec-out cat "$target" | cmp - tests/renungan.pdf
  else
    serial_adb shell content insert --uri "$shelf" --bind _display_name:s:renungan.pdf --bind mime_type:s:application/pdf
    id=$(serial_adb shell content query --uri "$shelf" --projection _id --where "\"_display_name='renungan.pdf'\"" | sed -n 's/.*_id=\([0-9]*\).*/\1/p' | tail -1)
    test -n "$id"
    serial_adb shell content write --uri "$shelf/$id" < tests/renungan.pdf
  fi
  # DocumentsUI grants a real transient read permission via the share sheet.
  # Clear the previous selection in this emulator's Downloads task. A hot
  # task otherwise adds yesterday's file to the new share.
  serial_adb shell am start -W -f 0x10008000 -a android.intent.action.VIEW_DOWNLOADS
fi
flow share
# Capture actual gateway observations from the same session as the screenshots.
port=${MYPLAN_FIXTURE_PORT:-18745}
[[ "$port" =~ ^[0-9]{1,5}$ ]]
curl -fsS "http://127.0.0.1:$port/fixture/evidence" > artifacts/journey.json
