#!/usr/bin/env bash
# Build an App Store IPA on the owner's Mac, leaving the simulator and Metro intact.
set -euo pipefail
umask 077
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
server=vm101
root=${MPR_ROOT:-/scratch/work/mypresenter-remote-dev}
[[ "$root" =~ ^/[a-zA-Z0-9._/-]+$ ]] || exit 2
team=/srv/gkbj-group/FaithTracker_Church-Pastoral-Care-System/mobile
base=$(mktemp -d "$HOME/.mpr-ios.XXXXXXXX")
out="$HOME/myPresenter-Remote-builds"
trap 'rm -rf "$base"' EXIT
mkdir -p "$base/app" "$out"
for tool in xcodebuild pod node; do command -v "$tool" >/dev/null || { echo "Missing $tool"; exit 1; }; done
command -v fastlane >/dev/null || brew install fastlane
sha=$(ssh -n "$server" "git -C '$root' rev-parse HEAD")
[[ "$sha" =~ ^[a-f0-9]{40}$ ]]
ssh -n "$server" "git -C '$root' archive '$sha:apps/remote'" | tar -xf - -C "$base/app"
ssh -n "$server" "cat '$root/apps/remote/expo-owner'" > "$base/app/expo-owner" # not in git
cd "$base/app"
if ! node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 24 ? 1 : 0)'; then
  export PATH="$(npx --yes --package=node@26.13.1 -c 'node -p process.env.PATH')"
fi
npm install --prefix "$base/tools" --no-audit --no-fund pnpm@12.23.0 eas-cli@27.11.0
# npm can leave the pnpm 12 shell placeholder. Node on macOS cannot spawn it.
node "$base/tools/node_modules/pnpm/install.js"
export PATH="$base/tools/node_modules/.bin:$PATH"
node -e 'const version = require("node:child_process").execFileSync("pnpm", ["--version"], {encoding:"utf8"}).trim();
  if (version !== "12.23.0") throw new Error("Expected native pnpm 12.23.0"); console.log("pnpm ready", version)'
export EAS_PROJECT_ROOT="$PWD" EAS_NO_VCS=1 EXPO_NO_TELEMETRY=1 EAS_BUILD_PROFILE=production
printf 'node_modules/\nandroid/\nios/\n.expo/\ndist/\nfastlane/\n' >.easignore
pnpm install --frozen-lockfile
pnpm types
pnpm test
# Signing inputs stay outside the project archive. Restore any previous Expo session.
if [ "$(eas whoami 2>/dev/null | head -1)" != "$(cat expo-owner)" ]; then
  mkdir -p "$HOME/.expo"
  state="$HOME/.expo/state.json"
  if [ -f "$state" ]; then cp "$state" "$base/original"; fi
  restore() {
    if [ -f "$base/original" ]; then mv "$base/original" "$state"; else rm -f "$state"; fi
    rm -rf "$base"
  }
  trap restore EXIT
  ssh -n "$server" 'cat /root/.expo/state.json' > "$base/session"
  mv "$base/session" "$state"
fi
ssh -n "$server" "cd $team && node -p 'JSON.stringify(require(\"./eas.json\").submit.production.ios)'" >"$base/apple.json"
apple() { node -e 'process.stdout.write(require(process.argv[1])[process.argv[2]])' "$base/apple.json" "$1"; }
export EXPO_ASC_KEY_ID="$(apple ascApiKeyId)" EXPO_ASC_ISSUER_ID="$(apple ascApiKeyIssuerId)"
export EXPO_APPLE_TEAM_ID="$(apple appleTeamId)" EXPO_APPLE_TEAM_TYPE=COMPANY_OR_ORGANIZATION
export EXPO_ASC_API_KEY_PATH="$base/key.p8"
[[ "$EXPO_ASC_KEY_ID" =~ ^[A-Z0-9]+$ ]]
ssh -n "$server" "cat $team/../secrets/AuthKey_$EXPO_ASC_KEY_ID.p8" > "$EXPO_ASC_API_KEY_PATH"
name="myPresenter-Remote-$(node -p 'require("./package.json").version')-${sha:0:12}-$(date -u +%Y%m%dT%H%M%SZ).ipa"
echo "Building myPresenter Remote $sha"
eas build --local --profile production --platform ios --output "$out/$name"
unzip -q "$out/$name" -d "$base/unpacked"
apps=("$base"/unpacked/Payload/*.app)
[[ ${#apps[@]} == 1 ]]
app=${apps[0]}
codesign --verify --deep --strict "$app"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" == org.gkbj.presenter.remote ]]
codesign -d --entitlements :- "$app" >"$base/entitlements.plist" 2>/dev/null
[[ "$(plutil -extract aps-environment raw "$base/entitlements.plist")" == production ]]
scp -q "$out/$name" "$server:/var/lib/mypresenter-remote-qa/builds/$name"
shasum -a 256 "$out/$name"
echo 'IPA verified and copied to vm101. No store upload.'
