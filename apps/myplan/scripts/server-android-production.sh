#!/usr/bin/env bash
# Build one Play upload bundle on the server. ship.sh sends it to Google Play.
set -euo pipefail
umask 077
repo=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
releases=${MYPLAN_RELEASE_ROOT:-/srv/gkbj-group/.myplan-releases}
releases=$(cd "$releases" && pwd -P)
commit=${1:-${MYPLAN_COMMIT:-$(readlink "$releases/verified")}}
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] && [[ "$(git -C "$repo" rev-parse --verify "$commit^{commit}")" = "$commit" ]] || exit 2
kit="$releases/$commit"
[[ -f "$kit/rehearsal.json" ]] || { echo "Prepare this myPlan release before building." >&2; exit 2; }
echo "1/4  Taking verified myPlan ${commit:0:8} from Git"
if [[ -n "${2:-}" ]]; then
  out=$2
  mkdir -p "$out"
else
  out="$kit/android/production"
  mkdir -p "$out"
fi
out=$(cd "$out" && pwd -P)
profile=${MYPLAN_BUILD_PROFILE:-production}
[[ "$profile" == production ]] || { echo "myPlan only builds the production profile." >&2; exit 2; }
target="$out/myPlan-$commit.aab"
[[ ! -e "$target" && ! -L "$target" && ! -e "$target.json" && ! -L "$target.json" ]] || { echo "This build already exists. Run ship.sh to send it." >&2; exit 2; }
echo "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/app"
git -C "$repo" archive "$commit:apps/myplan" | tar -x -C "$tmp/app"
cp "$repo"/apps/myplan/{google-services.json,expo-owner} "$tmp/app/" # not in git
cd "$tmp/app"
node -e 'require("node:assert/strict")(require("./google-services.json").client.some(c => c.client_info.android_client_info.package_name === "org.gkbj.myplan"))'
unset MYPLAN_LOCAL_TEST MYPLAN_TEST_UPDATES EAS_LOCAL_BUILD_SKIP_CLEANUP EAS_LOCAL_BUILD_SKIP_NATIVE_BUILD
export EXPO_NO_DOTENV=1 EXPO_NO_TELEMETRY=1 SENTRY_DISABLE_AUTO_UPLOAD=true
export ANDROID_HOME=${ANDROID_HOME:-/opt/android-sdk} ANDROID_SDK_ROOT=${ANDROID_HOME:-/opt/android-sdk}
export EAS_NO_VCS=1 EAS_PROJECT_ROOT="$PWD" EAS_LOCAL_BUILD_WORKINGDIR="$tmp/runner"
printf 'node_modules/\nandroid/\nios/\n.expo/\ndist/\n' > .easignore
echo "2/4  Checking dependencies, update channel and app identities"
test "$(pnpm --version)" = "$(node -p 'require("./package.json").packageManager.split("@")[1]')"
pnpm install --frozen-lockfile --prod=false
NODE_ENV=production pnpm exec expo config --type public --json > "$tmp/app-config"
NODE_ENV=production node scripts/runtime.mjs > "$tmp/runtime"
node --input-type=module - "$kit" "$commit" <<'JS'
import assert from 'node:assert/strict';
import {digest,read} from './scripts/report.mjs';
import {checkCandidate,checkConfig} from './scripts/release.mjs';
import {channels} from './scripts/release-eas.mjs';
const [kit,commit]=process.argv.slice(2), config=read('../app-config'), m=read(kit+'/manifest.json');
assert.equal(digest(kit+'/manifest.json'),read(kit+'/rehearsal.json').fingerprint);
assert.equal(m.identity.commit,commit);
assert.equal(m.identity.version,read('package.json').version);
assert.equal(config.owner,require('node:fs').readFileSync('expo-owner','utf8').trim());
checkConfig(config,m.identity.version,m.project);
checkCandidate(kit,m.identity,{
  project:config.extra.eas.projectId,title:config.web.name,local:false
});
const eas=read('eas.json');
assert.equal(eas.cli.appVersionSource,'remote');
assert.equal(eas.build.production.channel,channels.production);
assert.equal(eas.build.production.autoIncrement,true);
assert.equal(eas.build.production.android.buildType,'app-bundle');
assert.equal(m.runtimes.android,read('../runtime').android,'Use the verified native runtime');
JS
echo "3/4  Building Android $profile on this server"
# EAS supplies the myPlan upload key and the version code. Gradle runs here.
npx --yes eas-cli@27.11.0 build --platform android --profile "$profile" --local \
  --non-interactive --output "$tmp/myPlan.aab"
echo "4/4  Checking the signed aab"
unzip -tqq "$tmp/myPlan.aab"
LC_ALL=C jarsigner -J-Duser.language=en -verify "$tmp/myPlan.aab" > "$tmp/signature"
grep -Fxq 'jar verified.' "$tmp/signature"
if grep -qi 'unsigned entries' "$tmp/signature"; then exit 1; fi
# Inspect the actual bundle. Its native update channel is supplied by EAS
# after Expo prebuild, so checking app.config.ts alone is insufficient.
tool=${MYPLAN_BUNDLETOOL:-$tmp/bundletool.jar}
if [[ ! -f "$tool" && -z "${MYPLAN_BUNDLETOOL:-}" ]]; then
  curl -fsSL --retry 2 https://github.com/google/bundletool/releases/download/1.18.3/bundletool-all-1.18.3.jar -o "$tool"
fi
echo "a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29  $tool" | sha256sum --check -
java -jar "$tool" validate --bundle="$tmp/myPlan.aab" > "$tmp/validation"
java -jar "$tool" dump config --bundle="$tmp/myPlan.aab" > "$tmp/config"
java -jar "$tool" dump manifest --bundle="$tmp/myPlan.aab" > "$tmp/manifest"
python3 -I - "$tmp" "$commit" "$profile" <<'PY'
import hashlib, json, sys, zipfile
from pathlib import Path
from xml.etree import ElementTree

root = Path(sys.argv[1])
def data(name):
    return json.loads((root / name).read_text())

bundle = root / "myPlan.aab"
app = data("app-config")
project = app["extra"]["eas"]["projectId"]
android = "{http://schemas.android.com/apk/res/android}"
manifest = ElementTree.parse(root / "manifest").getroot()
main = manifest.find("application")
assert manifest.get("package") == "org.gkbj.myplan" == app["android"]["package"]
assert manifest.get(android+"versionName") == app["version"]
assert main.get(android+"allowBackup") == "false" and main.get(android+"usesCleartextTraffic") == "false"
assert main.get(android+"debuggable", "false") == "false"
assert "PAGE_ALIGNMENT_16K" in (root / "config").read_text()
meta = {m.get(android+"name"): m.get(android+"value") for m in main.findall("meta-data")}
assert meta["expo.modules.updates.EXPO_UPDATE_URL"] == "https://u.expo.dev/" + project
assert meta["expo.modules.updates.EXPO_UPDATES_CHECK_ON_LAUNCH"] == "ERROR_RECOVERY_ONLY"
headers = json.loads(meta["expo.modules.updates.UPDATES_CONFIGURATION_REQUEST_HEADERS_KEY"])
assert headers["expo-channel-name"] == "myplan-production"
with zipfile.ZipFile(bundle) as z:
    runtime = z.read("base/assets/fingerprint").decode().strip()
    clients = data("app/google-services.json")["client"]
    app_id = next(c["client_info"]["mobilesdk_app_id"] for c in clients
                  if c["client_info"]["android_client_info"]["package_name"] == manifest.get("package"))
    resources = z.read("base/resources.pb")
    assert app_id.encode() in resources or app_id.encode("utf-16le") in resources, "Missing myPlan Firebase application ID"
assert runtime == data("runtime")["android"]
receipt = dict(application=manifest.get("package"), project=project, channel=headers["expo-channel-name"],
               platform="android", commit=sys.argv[2], version=app["version"],
               build=manifest.get(android+"versionCode"), runtime=runtime,
               sha256=hashlib.sha256(bundle.read_bytes()).hexdigest())
(root / "receipt").write_text(json.dumps(receipt, indent=2) + "\n")
PY
install -m 600 "$tmp/myPlan.aab" "$target"
install -m 600 "$tmp/receipt" "$target.json"
sha256sum "$target"
echo "Android $profile siap di $target. Belum diunggah ke Play."
