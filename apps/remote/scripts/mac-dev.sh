#!/bin/bash
# Run on the Mac. Build once, then use "serve" to reconnect without installing.
# Metro watches apps/remote in the server worktree. The SSH tunnel stays open.
set -euo pipefail
umask 077
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
server=${MPR_SERVER:-vm101}
root=${MPR_ROOT:-/scratch/work/mypresenter-remote-dev}
mode=${1:-auto}
port=18098
app=org.gkbj.presenter.remote
base="$HOME/Library/Caches/myPresenter-Remote"
[[ "$root" =~ ^/[a-zA-Z0-9._/-]+$ ]] || exit 2
[[ "$mode" == auto || "$mode" == build || "$mode" == serve ]] || { echo "Use build or serve."; exit 2; }
sim=$(xcrun simctl list devices available -j | node -e '
 const data=JSON.parse(require("fs").readFileSync(0,"utf8"));
 const candidates=Object.entries(data.devices).filter(([os])=>os.includes("SimRuntime.iOS-"))
   .flatMap(([,devices])=>devices).filter(d=>d.name==="myGKBJ Explainer");
 const running=candidates.filter(d=>d.state==="Booted");
 if(candidates.length!==1 && running.length!==1)process.exit(1);
 console.log((running[0]||candidates[0]).udid)') || { echo "Cannot identify the myGKBJ Explainer simulator."; exit 1; }
xcrun simctl bootstatus "$sim" -b
mkdir -p "$base"
status() {
  printf '%s\n' "$1"
  printf '%s\n' "$1" | ssh -T "$server" "umask 077; mkdir -p '$root/apps/remote/.expo'; cat > '$root/apps/remote/.expo/ios-status'"
}
# A JS change only needs Metro. A different native build or a replacement of
# the installed bundle invalidates the simulator receipt, never its user data.
commit=$(ssh -nT "$server" "git -C '$root' rev-parse HEAD")
[[ "$commit" =~ ^[0-9a-f]{40}$ ]]
native=$(ssh -nT "$server" "git -C '$root' ls-tree '$commit:apps/remote' app.config.ts package.json pnpm-lock.yaml pnpm-workspace.yaml patches icon.png splash.png" | shasum -a 256 | cut -d' ' -f1)
receipt="$base/$sim.native"
installed=$(xcrun simctl get_app_container "$sim" "$app" app 2>/dev/null || true)
if [[ "$mode" == auto ]]; then
  mode=build
  if [[ -n "$installed" && -f "$receipt" && "$(cat "$receipt")" == "$native $installed" ]]; then
    mode=serve
  fi
fi
bundle="$base/build/Build/Products/Debug-iphonesimulator/myPresenterRemote.app"
# A new simulator on the same Mac can use the existing compatible Debug bundle.
if [[ "$mode" == build && "${1:-auto}" == auto && -d "$bundle" &&
      -f "$base/build.native" && "$(<"$base/build.native")" == "$native" ]]; then
  mode=install
fi
if [[ "$mode" == build ]]; then
  status "Preparing the Expo development build for myGKBJ Explainer"
  : > "$base/build.native"
  if ! node -e 'process.exit(+process.versions.node.split(".")[0] < 24 ? 1 : 0)'; then
    export PATH="$(npx --yes --package=node@26.13.1 -c 'node -p process.env.PATH')"
  fi
  if [[ ! -x "$base/tools/node_modules/.bin/pnpm" ]]; then
    npm install --prefix "$base/tools" --no-audit --no-fund pnpm@12.23.0
  fi
  export PATH="$base/tools/node_modules/.bin:$PATH" EXPO_NO_TELEMETRY=1 EXPO_NO_DOTENV=1
  mkdir -p "$base/app"
  cd "$base/app"
  ssh -nT "$server" "git -C '$root' archive '$commit:apps/remote'" | tar xzf -
  pnpm install --frozen-lockfile --prod=false
  pnpm exec expo prebuild --platform ios --no-install --clean
  status "Installing iOS pods"
  if ! (cd ios && pod install) 2>&1 | tee "$base/pods.log"; then
    status "CocoaPods failed. See $base/pods.log"
    exit 1
  fi
  status "Compiling Debug for myGKBJ Explainer"
  export RCT_NO_LAUNCH_PACKAGER=1 SKIP_BUNDLING=1
  if ! xcodebuild -workspace ios/myPresenterRemote.xcworkspace -scheme myPresenterRemote \
    -configuration Debug -destination "platform=iOS Simulator,id=$sim" -derivedDataPath "$base/build" \
    -jobs 4 -quiet COMPILER_INDEX_STORE_ENABLE=NO build >"$base/xcode.log" 2>&1; then
    status "The Debug build failed"
    tail -30 "$base/xcode.log"
    exit 1
  fi
fi
if [[ "$mode" == build || "$mode" == install ]]; then
  status "Installing myPresenter Remote on myGKBJ Explainer"
  test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$bundle/Info.plist")" = "$app"
  xcrun simctl terminate "$sim" "$app" >/dev/null 2>&1 || true
  xcrun simctl install "$sim" "$bundle"
  printf '%s\n' "$native" > "$base/build.native"
fi
installed=$(xcrun simctl get_app_container "$sim" "$app" app)
/usr/libexec/PlistBuddy -c 'Print :CFBundleURLTypes' "$installed/Info.plist" | grep -q 'exp+mypresenter-remote' || {
  echo "Run build to install the Expo development client."; exit 1;
}
if [[ "$mode" != serve ]]; then printf '%s %s\n' "$native" "$installed" > "$receipt"; fi
# A second terminal can update native modules while the original tunnel stays open.
if curl -fsS --max-time 2 "http://127.0.0.1:$port/status" 2>/dev/null | grep -q packager-status:running; then
  xcrun simctl openurl "$sim" "exp+mypresenter-remote://expo-development-client/?url=http%3A%2F%2F127.0.0.1%3A$port"
  status "Expo connected to myGKBJ Explainer. Keep the original tunnel open for Fast Refresh."
  exit
fi
status "Connecting myGKBJ Explainer to Expo"
ssh -nNT -o ExitOnForwardFailure=yes -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
  -L "127.0.0.1:$port:127.0.0.1:$port" "$server" &
tunnel=$!
trap 'kill "$tunnel" 2>/dev/null || true' EXIT
for i in {1..45}; do
  kill -0 "$tunnel" || exit 1
  if curl -fsS --max-time 2 "http://127.0.0.1:$port/status" 2>/dev/null | grep -q packager-status:running; then
    xcrun simctl openurl "$sim" "exp+mypresenter-remote://expo-development-client/?url=http%3A%2F%2F127.0.0.1%3A$port"
    status "Expo connected to myGKBJ Explainer. Keep Terminal open for Fast Refresh."
    wait "$tunnel"
    exit
  fi
  sleep 1
done
status "Metro did not respond on port $port"
exit 1
