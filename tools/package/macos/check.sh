#!/bin/bash
# Check the expanded per-user payload without installing, registering a
# LaunchAgent, opening a window, or changing the operator's library.
set -euo pipefail
dir=$(cd "${1:?Package folder}" && pwd)
cd "$(dirname "$0")/../../.."
: "${MAC_BUILD_DIR:?}" "${VERSION:?}" "${CHANNEL:?}" "${GITHUB_SHA:?}"
temp=$(mktemp -d "$MAC_BUILD_DIR/verify.XXXXXXXX")
trap 'find "$temp" -depth -delete' EXIT
manifest="$dir/manifest.txt"
grep -Fx "commit $GITHUB_SHA" "$manifest"
grep -Fx "version $VERSION" "$manifest"
grep -Fx "channel osx-universal-$CHANNEL" "$manifest"
grep -Fx "distribution ${MAC_DISTRIBUTION:-0}" "$manifest"
grep -Fx "$(shasum -a 256 api/proto/mypresenter/api/v1/api.proto)" "$manifest"
(cd "$dir" && grep -E '^[0-9a-f]{64}  \./' manifest.txt | shasum -a 256 -c -)
pkgutil --expand-full "$dir/"*.pkg "$temp/expanded"
app="$temp/expanded/app.pkg/Payload/myPresenter.app"
codesign --verify --strict --deep "$app"
# The songs of segment music need yt-dlp and QuickJS to start under the hardened runtime.
[[ $("$app/Contents/Helpers/yt-dlp" --ignore-config --version) == "$(awk '$1 == "version" {print $2}' tools/package/yt-dlp.txt)" ]]
[[ $("$app/Contents/Helpers/qjs" -e 'print(6*7)') == 42 ]]
package="$dir/org.gkbj.mypresenter-$VERSION-osx-universal-$CHANNEL-full.nupkg"
[[ $(stat -f %z "$package.sig") == 64 ]]
grep -Fx "$(shasum -a 256 "$package.sig" | cut -d' ' -f1)  ./$(basename "$package.sig")" "$manifest"
for file in Helpers/mypresenter-core MacOS/myPresenter MacOS/UpdateMac Resources/sq.version Resources/update.pub; do
  unzip -p "$package" "lib/app/Contents/$file" | cmp - "$app/Contents/$file"
done
diff -r assets/backgrounds/objects "$app/Contents/Resources/data/backgrounds" # every object of the lyric backgrounds
if [[ ${MAC_DISTRIBUTION:-0} == 1 || -f "$app/Contents/Frameworks/libndi.dylib" ]]; then
  for file in Frameworks/libndi.dylib Resources/licenses/NDI.txt Resources/licenses/NDI-third-party.txt; do
    [[ -s "$app/Contents/$file" ]]
    unzip -p "$package" "lib/app/Contents/$file" | cmp - "$app/Contents/$file"
  done
fi
if [[ ${MAC_DISTRIBUTION:-0} != 0 ]]; then
  xcrun stapler validate "$dir/"*.pkg
  spctl --assess --type install "$dir/"*.pkg
  spctl --assess --type execute "$app"
fi
export MYPRESENTER_CORE="$app/Contents/Helpers/mypresenter-core"
export MYPRESENTER_LIBRARY="$PWD/core/tests/data/church-autolook.json"
export MYPRESENTER_TEST_PROFILE="$temp/test" MYPRESENTER_BIBLES="$app/Contents/Resources/data/bibles"
export WGPU_BACKEND=metal
(cd ui && flutter analyze --no-pub)
tools/booth-tests.sh --concurrency=1
if [[ ${MAC_DISTRIBUTION:-0} == 1 && $CHANNEL == stable ]]; then
  (cd "$dir" && shasum -a 256 manifest.txt > verified.sha256)
fi
