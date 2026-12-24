#!/bin/bash
# Package a local candidate or an explicitly authorized distribution build.
# Never publish from the signing machine.
set -euo pipefail
cd "$(dirname "$0")/../../.."
: "${VERSION:?}" "${CHANNEL:?}" "${MAC_BUILD_DIR:?}"
[[ $CHANNEL == stable || $CHANNEL == beta ]] || exit 1
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] || exit 1
[[ $MAC_BUILD_DIR == /* ]] || exit 1
if [[ ${MAC_EXTERNAL_SEAL:-0} == 1 ]]; then
  [[ ${MAC_DISTRIBUTION:-0} == 1 && $CHANNEL == stable && -z ${MAC_UPDATE_KEY:-} ]] || exit 1
else
  [[ ${MAC_UPDATE_KEY:?} == /* && -f $MAC_UPDATE_KEY ]] || exit 1
fi
: "${GITHUB_SHA:=$(git rev-parse HEAD)}"
output=${1:?Specify a new output directory}
mkdir -p "$output"
output=$(cd "$output" && pwd)
[[ -z $(ls -A "$output") ]] || { echo 'Only an empty destination is safe' >&2; exit 1; }
channel=osx-universal-$CHANNEL
id=org.gkbj.mypresenter
staging=$(mktemp -d "$MAC_BUILD_DIR/pack.XXXXXXXX")
trap 'find "$staging" -depth -delete' EXIT
export MAC_DISTRIBUTION=${MAC_DISTRIBUTION:-0}
identity=-
if [[ $MAC_DISTRIBUTION == 1 || $MAC_DISTRIBUTION == trial ]]; then
  : "${MAC_NOTARY_PROFILE:?}"
  source tools/package/macos/identities.sh
  identity=$MAC_SIGN_IDENTITY
  if [[ $MAC_DISTRIBUTION == trial ]]; then
    [[ $CHANNEL == beta && -z ${MYPRESENTER_UPDATE_FEED:-} ]] || exit 1
    pkg="$output/myPresenter-notary-test.pkg"
  else
    : "${MYPRESENTER_UPDATE_FEED:?}"
    pkg="$output/myPresenter.pkg"
  fi
else
  [[ $MAC_DISTRIBUTION == 0 ]] || exit 1
  export MAC_SIGN_IDENTITY=-
  pkg="$output/myPresenter-local-test.pkg"
fi
tools/package/macos/bundle.sh "$staging/input"
# Use a private vpk copy so neither a global tool nor its default .NET
# entitlements are required. The core has its own (core.entitlements).
runtime="$MAC_BUILD_DIR/runtime/dotnet"
vpk="$MAC_BUILD_DIR/vpk"
cp ui/macos/Runner/Release.entitlements "$vpk/vendor/Velopack.entitlements"
set -- "$runtime" "$vpk/tools/net10.0/any/vpk.dll" pack \
  --packId "$id" --packVersion "$VERSION" --packTitle myPresenter \
  --packAuthors 'GKBJ Taman Kencana' --mainExe myPresenter --bundleId "$id" \
  --packDir "$staging/input/myPresenter.app" --channel "$channel" \
  --noInst --delta None --signDisableDeep --signAppIdentity="$identity" \
  --signEntitlements "$PWD/ui/macos/Runner/Release.entitlements" -o "$staging/release"
if [[ $MAC_DISTRIBUTION != 0 ]]; then set -- "$@" --notaryProfile "$MAC_NOTARY_PROFILE"; fi
"$@"

# The .pkg contains that exact Velopack app, including UpdateMac and sq.version.
ditto -x -k "$staging/release/"*-Portable.zip "$staging/payload"
app="$staging/payload/myPresenter.app"
contents="$app/Contents"
codesign --verify --strict --deep --verbose=2 "$app"
for arch in arm64 x86_64; do lipo -verify_arch "$arch" "$contents/MacOS/UpdateMac"; done
for binary in "$app" "$contents/Helpers/mypresenter-core" "$contents/MacOS/UpdateMac"; do
  codesign -dv --verbose=4 "$binary" 2>&1 | grep 'flags=.*runtime' > /dev/null
  if [[ $MAC_DISTRIBUTION != 0 ]]; then
    codesign -dv --verbose=4 "$binary" 2>&1 | grep -F -x "Authority=$identity" >/dev/null
    codesign -dv --verbose=4 "$binary" 2>&1 | grep '^Timestamp=' >/dev/null
  fi
  codesign -d --entitlements - "$binary" > "$staging/entitlements" 2>/dev/null
  allowed='com\.apple\.security\.device\.camera'
  if [[ $binary == */mypresenter-core ]]; then
    allowed+='|com\.apple\.security\.cs\.disable-library-validation'
    grep -q 'disable-library-validation' "$staging/entitlements" || { echo "The core cannot load the driver of an SDI card" >&2; exit 1; }
  fi
  if grep 'com\.apple\.' "$staging/entitlements" | grep -vE "$allowed"; then echo "Unexpected entitlement $binary" >&2; exit 1; fi
  [[ $binary == */UpdateMac ]] || grep -q 'com\.apple\.security\.device\.camera' "$staging/entitlements" || { echo "No camera entitlement $binary" >&2; exit 1; }
done
if [[ $MAC_DISTRIBUTION != 0 ]]; then
  xcrun stapler validate "$app"
  spctl --assess --type execute "$app"
fi
grep -Fq "<version>$VERSION</version>" "$contents/Resources/sq.version"
grep -Fq "<channel>$channel</channel>" "$contents/Resources/sq.version"
cmp "$contents/Resources/update.pub" "$staging/input/myPresenter.app/Contents/Resources/update.pub"
tools/package/macos/installer.sh "$staging" "$pkg"
name="$id-$VERSION-$channel-full.nupkg"
cp "$staging/release/$name" "$staging/release/releases.$channel.json" "$output/"
manifest=manifest.txt
if [[ ${MAC_EXTERNAL_SEAL:-0} == 1 ]]; then
  manifest=pending.txt
else
  "$CARGO_TARGET_DIR/release/mypresenter-seal" sign "$MAC_UPDATE_KEY" "$output/$name"
fi
{
  echo "commit $GITHUB_SHA"
  echo "version $VERSION"
  echo "channel $channel"
  echo "distribution $MAC_DISTRIBUTION"
  echo "architectures arm64 x86_64"
  grep '^pub const PROTOCOL_' api/src/lib.rs
  shasum -a 256 api/proto/mypresenter/api/v1/api.proto
  (cd "$output" && shopt -s nullglob && shasum -a 256 ./*.pkg ./*.nupkg ./*.sig ./*.json)
} | tee "$output/$manifest"
