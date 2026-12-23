#!/bin/bash
# Build the App Store IPA on the owner's Mac and put it in the release folder on the
# server. ship.sh prints the command to run here and sends the IPA to Apple afterwards.
set -euo pipefail
umask 077
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
export EXPO_NO_TELEMETRY=1 EXPO_NO_DOTENV=1 SENTRY_DISABLE_AUTO_UPLOAD=true
unset MYPLAN_LOCAL_TEST MYPLAN_TEST_UPDATES EAS_LOCAL_BUILD_SKIP_CLEANUP EAS_LOCAL_BUILD_SKIP_NATIVE_BUILD
profile=${MYPLAN_BUILD_PROFILE:-production}
[[ "$profile" == production ]] || { echo "myPlan only builds the production profile." >&2; exit 2; }
prefix=myPlan
server=vm101
repo=/srv/gkbj-group/mypresenter
releases=/srv/gkbj-group/.myplan-releases
# Older shortcuts pass --team-key. The local EAS build uses the team key by default.
if [[ "${1:-}" == --team-key ]]; then shift; fi
mode=${1:-archive}
case "$mode" in archive|--open|--verify|--resume) ;; *) echo 'Use archive, --open, --verify or --resume DIRECTORY.' >&2; exit 2 ;; esac
for tool in node npm xcodebuild; do
  command -v "$tool" >/dev/null || { echo "Install $tool on this Mac." >&2; exit 1; }
done

private=$(mktemp -d)
trap 'rm -rf "$private"' EXIT
trap 'exit 130' HUP INT TERM
# The pnpm 12 placeholder has no shebang. Apple's direct spawn in the
# EAS worker cannot use the fallback that an interactive shell uses.
if ! node -e 'process.exit(Number(process.versions.node.split(".")[0]) < 24 ? 1 : 0)'; then
  export PATH="$(npx --yes --package=node@26.13.1 -c 'node -p process.env.PATH')"
fi
tools="$private/tools"
mkdir -p "$tools/bin"
npm install --prefix "$tools" --no-fund --no-audit --ignore-scripts pnpm@12.23.0
ln -s "$(node -p process.execPath)" "$tools/bin/node"
cat > "$tools/bin/pnpm" <<'PNPM'
#!/bin/sh
bin=${0%/*}
exec "$bin/node" "$bin/../node_modules/pnpm/bin/pnpm.mjs" "$@"
PNPM
chmod 700 "$tools/bin/pnpm"
export PATH="$tools/bin:$PATH"
node -e 'const v=require("node:child_process").execFileSync("pnpm",["--version"],{encoding:"utf8"}).trim();
if(v!=="12.23.0")throw Error("Expected pnpm 12.23.0, got "+v)'

pl_value() { /usr/libexec/PlistBuddy -c "Print :$2" "$1"; }
verify_myplan_ipa() {
  local check="$private/ipa" product component id build
  [[ -s "$ipa" && ! -L "$ipa" ]] || { echo "Missing IPA in $root" >&2; exit 1; }
  unzip -tqq "$ipa"
  mkdir "$check"
  ditto -x -k "$ipa" "$check"
  product="$check/Payload/myPlan.app"
  codesign --verify --deep --strict "$product"
  build=$(pl_value "$product/Info.plist" CFBundleVersion)
  [[ "$build" =~ ^[1-9][0-9]{0,3}(\.[0-9]{1,2}){0,2}$ ]]
  local extensions=("$product"/PlugIns/*.appex)
  [[ ${#extensions[@]} -eq 1 && -d "${extensions[0]}" ]]
  for component in "$product" "${extensions[0]}"; do
    id=org.gkbj.myplan
    if [[ "$component" != "$product" ]]; then id="$id.expo-sharing-extension"; fi
    test "$(pl_value "$component/Info.plist" CFBundleIdentifier)" = "$id"
    test "$(pl_value "$component/Info.plist" CFBundleVersion)" = "$build"
    test "$(pl_value "$component/Info.plist" CFBundleShortVersionString)" = "$(node -p 'require("./package.json").version')"
    # Without --xml, current codesign prints a human-readable [Dict] dump.
    codesign -d --entitlements - --xml "$component" > "$check/access.plist"
    test "$(pl_value "$check/access.plist" com.apple.security.application-groups:0)" = group.org.gkbj.myplan.share
    test "$(pl_value "$check/access.plist" com.apple.developer.team-identifier)" = 86XUK5ULQ2
    [[ "$(pl_value "$check/access.plist" get-task-allow 2>/dev/null || true)" != true ]]
    security cms -D -i "$component/embedded.mobileprovision" > "$check/profile.plist"
    test "$(pl_value "$check/profile.plist" Entitlements:application-identifier)" = "86XUK5ULQ2.$id"
    test "$(pl_value "$check/profile.plist" Entitlements:com.apple.security.application-groups:0)" = group.org.gkbj.myplan.share
    if [[ "$id" == org.gkbj.myplan ]]; then
      test "$(pl_value "$check/access.plist" aps-environment)" = production
      test "$(pl_value "$check/profile.plist" Entitlements:aps-environment)" = production
    fi
    [[ "$(pl_value "$check/profile.plist" ProvisionsAllDevices 2>/dev/null || true)" != true ]]
    if pl_value "$check/profile.plist" ProvisionedDevices >/dev/null 2>&1; then
      echo "Expected an App Store distribution profile for $id." >&2
      exit 1
    fi
  done
  test "$(pl_value "$product/Info.plist" CFBundleDisplayName)" = myPlan
  test "$(pl_value "$product/Expo.plist" EXUpdatesRequestHeaders:expo-channel-name)" = "myplan-$profile"
  test "$(pl_value "$product/Expo.plist" EXUpdatesURL)" = "https://u.expo.dev/$(node -p 'require("../manifest.json").project')"
  test "$(pl_value "$product/Expo.plist" EXUpdatesCheckOnLaunch)" = ERROR_RECOVERY_ONLY
  test "$(cat "$product/EXUpdates.bundle/fingerprint")" = "$(node -p 'require("../manifest.json").runtimes.ios')"
  lipo -verify_arch arm64 "$product/myPlan"
  node --input-type=module - "$ipa" "$build" "$commit" "$profile" <<'JS'
import assert from 'node:assert/strict';
import {existsSync,writeFileSync} from 'node:fs';
import {digest,read} from './scripts/report.mjs';
import {application,channels} from './scripts/release-eas.mjs';
const [ipa,build,commit,profile]=process.argv.slice(2), m=read('../manifest.json');
assert.equal(digest('../manifest.json'),read('../rehearsal.json').fingerprint);
assert.equal(m.identity.commit,commit);
assert.equal(m.identity.version,read('package.json').version);
assert.equal(m.local,false);
const receipt={application,project:m.project,channel:channels[profile],platform:'ios',
    commit,version:m.identity.version,build,runtime:m.runtimes.ios,sha256:digest(ipa)};
const file=ipa+'.json';
if (existsSync(file)) {
  const prior=read(file);
  assert.deepEqual({...prior,build:prior.build??build},receipt,'Existing IPA receipt differs');
} else writeFileSync(file,JSON.stringify(receipt,null,2)+'\n',{flag:'wx',mode:0o600});
console.log('myPlan',receipt.version,'build',build,'SHA-256',receipt.sha256);
JS
  ssh -n "$server" "mkdir -p -m 700 $releases/$commit/ios/production"
  scp -q "$ipa" "$ipa.json" "$server:$releases/$commit/ios/production/"
  echo "IPA siap di $ipa dan di folder rilis server. Jalankan ship.sh di server untuk mengirimnya."
}

# A finished IPA can be checked again without a new certificate, build number
# or archive. An interrupted build restarts from its original, clean commit.
if [[ "$mode" == --resume ]]; then
  root=$(cd "${2:?Supply the existing myPlan build directory}" && pwd -P)
  cd "$root/app"
  commit=$(node -p 'require("../manifest.json").identity.commit')
  [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || exit 2
  ssh "$server" "cat $releases/$commit/rehearsal.json" | cmp - ../rehearsal.json
  ipa="$root/$prefix-$commit.ipa"
  if [[ -e "$ipa" ]]; then
    verify_myplan_ipa
    exit 0
  fi
else
  commit=${MYPLAN_COMMIT:-$(ssh "$server" "readlink $releases/verified")}
fi
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || { echo 'Select a verified myPlan commit.' >&2; exit 1; }
echo "1/4  Taking verified myPlan ${commit:0:8} from $server"
base=${MYPLAN_BUILD_DIR:-$HOME/myPlan-builds}
mkdir -p "$base"
root=$(mktemp -d "$base/${commit:0:8}-XXXXXX")
echo "$root"
mkdir "$root/app"
cd "$root/app"
for file in manifest.json rehearsal.json verification.json; do
  scp -q "$server:$releases/$commit/$file" "$root/$file"
done
ssh "$server" "git -C $repo archive --format=tar $commit:apps/myplan" | tar -xf -
ssh "$server" "tar -C $repo/apps/myplan -cf - google-services.json expo-owner" | tar -xf - # not in git
printf 'node_modules/\nandroid/\nios/\n.expo/\ndist/\n' > .easignore
export EAS_NO_VCS=1 EAS_PROJECT_ROOT="$PWD"
echo "2/4  Checking dependencies, update channel and app identities"
pnpm install --frozen-lockfile --prod=false
export NODE_ENV=production
pnpm exec expo config --type public --json > "$private/config.json"
node --input-type=module - "$commit" "$private/config.json" <<'JS'
import assert from 'node:assert/strict';
import {digest,read} from './scripts/report.mjs';
import {checkConfig,checkReport} from './scripts/release.mjs';
import {application,channels} from './scripts/release-eas.mjs';
import {runtimes} from './scripts/runtime.mjs';
const [commit,path]=process.argv.slice(2), m=read('../manifest.json'), config=read(path);
assert.equal(digest('../manifest.json'),read('../rehearsal.json').fingerprint);
assert.equal(m.identity.commit,commit);
assert.equal(m.identity.version,read('package.json').version);
assert.equal(m.local,false);
assert.equal(m.launcher,'myPlan');
assert.equal(digest('../verification.json'),m.report);
checkReport(read('../verification.json'),m.identity,{
  project:m.project,title:config.web.name,local:false
});
assert.equal(config.owner,require('node:fs').readFileSync('expo-owner','utf8').trim());
checkConfig(config,m.identity.version,m.project);
const eas=read('eas.json');
assert.equal(eas.cli.appVersionSource,'remote');
assert.equal(eas.build.production.channel,channels.production);
assert.equal(eas.build.production.autoIncrement,true);
const groups='com.apple.security.application-groups', expected=['group.'+application+'.share'];
const ext=config.extra.eas.build.experimental.ios.appExtensions;
assert.equal(ext.length,1);
assert.equal(ext[0].targetName,'expo-sharing-extension');
assert.equal(ext[0].bundleIdentifier,application+'.expo-sharing-extension');
assert.deepEqual(config.ios.entitlements[groups],expected);
assert.deepEqual(ext[0].entitlements[groups],expected);
assert.equal(m.runtimes.ios,runtimes().ios,'Use the verified native runtime');
JS
command -v pod >/dev/null || { echo 'Install CocoaPods on this Mac.' >&2; exit 1; }
# Every new build installs its locked dependencies in a clean workspace.
# A cache eviction cannot leave a link to a previous build's Sentry SDK.
export SENTRY_XCFRAMEWORK_CACHE_DIR="$root/sentry-xcframeworks"
if [[ "$mode" == --verify || "$mode" == --open ]]; then
  if [[ "$mode" == --verify ]]; then
    bash scripts/verify-ios.sh production
  else
    pnpm exec expo prebuild --no-install --platform ios
    (cd ios && pod install)
    open "$PWD/ios/myPlan.xcworkspace"
  fi
  exit 0
fi
command -v fastlane >/dev/null || { echo 'Install fastlane on this Mac with brew install fastlane.' >&2; exit 1; }
echo "3/4  Preparing local signing for myPlan"
eas_myplan() { npx --yes eas-cli@27.11.0 "$@"; }
# Use this Mac's own Expo session. Never replace another project's login.
owner=$(eas_myplan whoami 2>/dev/null | sed -n '1p' || true)
if [[ -z "$owner" || "$owner" == "Not logged in" ]]; then
  eas_myplan login
  owner=$(eas_myplan whoami | sed -n '1p')
fi
[[ "$owner" == "$(cat expo-owner)" ]] || { echo "Use the Expo account $(cat expo-owner) for myPlan." >&2; exit 1; }
# Keep the Apple key outside the sources, the archive and the EAS workspace.
ssh -T "$server" 'cd /srv/gkbj-group/FaithFlow_Enterprise-Grade-Church-Management-System/mobile && node -' > "$private/apple" <<'NODE'
const fs=require('node:fs');
const {ascApiKeyId:id,ascApiKeyIssuerId:issuer,ascApiKeyPath:path}=require('./eas.json').submit.production.ios;
if(!/^[A-Z0-9]{10}$/.test(id)||!/^[a-f0-9-]{36}$/i.test(issuer))process.exit(1);
const key=fs.readFileSync(path,'utf8');
if(!key.startsWith('-----BEGIN PRIVATE KEY-----'))process.exit(1);
process.stdout.write(id+' '+issuer+'\n'+key);
NODE
read -r key_id issuer < "$private/apple"
tail -n +2 "$private/apple" > "$private/AuthKey.p8"
rm "$private/apple"
export EXPO_ASC_API_KEY_PATH="$private/AuthKey.p8" EXPO_ASC_KEY_ID="$key_id" EXPO_ASC_ISSUER_ID="$issuer"
export EXPO_APPLE_TEAM_ID=86XUK5ULQ2 EXPO_APPLE_TEAM_TYPE=COMPANY_OR_ORGANIZATION
# Both App IDs and the shared group are already configured on Apple.
unset NODE_ENV
export EXPO_NO_CAPABILITY_SYNC=1 EAS_LOCAL_BUILD_WORKINGDIR="$private/runner"
export SENTRY_XCFRAMEWORK_CACHE_DIR="$private/sentry-xcframeworks"
echo "4/4  Building and verifying the IPA on this Mac"
ipa="$root/$prefix-$commit.ipa"
eas_myplan build --platform ios --profile "$profile" --local --output "$private/myPlan.ipa"
mv "$private/myPlan.ipa" "$ipa"
verify_myplan_ipa
open -R "$ipa"
