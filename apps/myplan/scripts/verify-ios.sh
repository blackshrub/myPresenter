#!/usr/bin/env bash
# Xcode never signs for a physical device or contacts a store.
set -euo pipefail
cd "$(dirname "$0")/.."
phase=${1:-test}
export CI=1 EXPO_NO_TELEMETRY=1 SENTRY_DISABLE_AUTO_UPLOAD=true
if [[ "$phase" == production ]]; then
  unset MYPLAN_LOCAL_TEST MYPLAN_TEST_UPDATES
  export EXPO_NO_DOTENV=1
else
  : "${MYPLAN_SIMULATOR:?Select the test simulator by UDID}"
  export MYPLAN_LOCAL_TEST=1 MYPLAN_TEST_UPDATES=1
fi
export MAESTRO_CLI_NO_ANALYTICS=1
mkdir -p artifacts
sim=${MYPLAN_SIMULATOR:-}
bundle=org.gkbj.myplan.test
if [[ "$phase" != production && ! "$sim" =~ ^[a-fA-F0-9-]{36}$ ]]; then exit 2; fi
app=build/ios/Build/Products/Release-iphonesimulator/myPlan.app
# Let Xcode prepare simulator entitlements, including the keychain and
# shared app group. A device distribution identity is never selected.
install_simulator() {
  test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" = "$bundle"
  test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$app/Info.plist")" = "myPlan"
  xcrun simctl bootstatus "$sim" -b
  xcrun simctl install "$sim" "$app"
}
# Never select the first booted device. Only use the designated simulator.
if [[ "$phase" != production ]]; then xcrun simctl list devices available | grep -F "($sim)"; fi
case "$phase" in
  prepare|build|production)
    if ! node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 24 ? 1 : 0)' ||
       [[ "$(pnpm --version 2>/dev/null || true)" != 12.23.0 ]]; then
      tools_path=$(npx --yes --package=node@26.13.1 --package=pnpm@12.23.0 -c 'node -p process.env.PATH')
      export PATH="$tools_path"
    fi
    node -v
    pnpm -v
    pnpm install --frozen-lockfile --prod=false
    export NODE_ENV=production
    pnpm exec expo prebuild --platform ios --no-install --clean
    (cd ios && pod install)
    if [[ "$phase" == prepare ]]; then exit 0; fi
    if [[ "$phase" == production ]]; then
      # Build for the device SDK without a provisioning profile, an Apple
      # account, a connected phone, or any submission or signing step.
      xcodebuild -workspace ios/myPlan.xcworkspace -scheme myPlan -configuration Release \
        -destination "generic/platform=iOS" -derivedDataPath build/ios-product \
        -quiet -jobs 4 CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO COMPILER_INDEX_STORE_ENABLE=NO build
      app=build/ios-product/Build/Products/Release-iphoneos/myPlan.app
      test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")" = "org.gkbj.myplan"
      test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleDisplayName' "$app/Info.plist")" = "myPlan"
      test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app"/PlugIns/*.appex/Info.plist)" = "org.gkbj.myplan.expo-sharing-extension"
      update_url=$(pnpm exec expo config --type public --json | node -pe 'JSON.parse(require("fs").readFileSync(0)).updates.url')
      [[ "$update_url" == https://u.expo.dev/* ]]
      test "$(/usr/libexec/PlistBuddy -c 'Print :EXUpdatesURL' "$app/Expo.plist")" = "$update_url"
      lipo -verify_arch arm64 "$app/myPlan"
      echo "Checked unsigned iOS arm64 app, myPlan launcher, sharing extension and update endpoint"
      exit 0
    fi
    xcodebuild -workspace ios/myPlan.xcworkspace -scheme myPlan -configuration Release \
      -destination "platform=iOS Simulator,id=$sim" -derivedDataPath build/ios \
      -quiet -jobs 4 CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- ONLY_ACTIVE_ARCH=YES COMPILER_INDEX_STORE_ENABLE=NO build
    # Clear stale cached launch artwork only for the disposable test bundle.
    if xcrun simctl get_app_container "$sim" "$bundle" app >/dev/null 2>&1; then
      xcrun simctl uninstall "$sim" "$bundle"
    fi
    install_simulator
    xcrun simctl launch --terminate-running-process "$sim" "$bundle"
    # Inspect the handoff from the iOS launch image to the in-app mark.
    for frame in {1..12}; do
      sleep 0.12
      xcrun simctl io "$sim" screenshot "artifacts/opening-$frame.png"
    done
    sleep 2
    xcrun simctl io "$sim" screenshot artifacts/launch.png
    sips -Z 700 artifacts/opening-*.png > /dev/null
    ;;
  install)
    install_simulator
    ;;
  test)
    install_simulator
    bash scripts/verify-device.sh ios "$sim"
    ;;
  capture)
    xcrun simctl io "$sim" screenshot artifacts/simulator.png
    ;;
  *) exit 2;;
esac
