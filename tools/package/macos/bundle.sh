#!/bin/bash
# Assemble a Universal 2 app. The default is an ad-hoc local test.
set -euo pipefail
[[ $(uname -sm) == "Darwin arm64" ]] || exit 1
cd "$(dirname "$0")/../../.."
: "${FFMPEG_DIR:?}" "${FFMPEG_INTEL:?}" "${PDFIUM_DIR:?}" "${YOUTUBE_DIR:?}" "${CARGO_TARGET_DIR:?}"
output=${1:?Pass an empty output directory}
mkdir -p "$output"
output=$(cd "$output" && pwd)
app="$output/myPresenter.app"
[[ ! -e $app ]] || { echo "Destination already contains myPresenter.app" >&2; exit 1; }
ditto ui/build/macos/Build/Products/Release/myPresenter.app "$app"
c="$app/Contents"
core="$c/Helpers/mypresenter-core"
lib="$c/Frameworks"
notices="$c/Resources/licenses"
mkdir -p "$c/Helpers" "$notices" "$c/Resources/data"
lipo -create "$CARGO_TARGET_DIR/release/mypresenter" \
  "$CARGO_TARGET_DIR/x86_64-apple-darwin/release/mypresenter" -output "$core"
mkdir -p "$c/Library/LaunchAgents"
cp tools/package/macos/org.gkbj.mypresenter.sync.plist "$c/Library/LaunchAgents/"
plutil -lint "$c/Library/LaunchAgents/"*.plist
cp docs/brand/final/mark-ui-16.svg "$c/Resources/Sync.svg"
if [[ ${MAC_EXTERNAL_SEAL:-0} == 1 ]]; then
  [[ ${MAC_DISTRIBUTION:-0} == 1 && ${CHANNEL:-} == stable ]]
  plutil -extract public.macos raw -o - tools/package/update-key-fingerprints.json | base64 -D > "$c/Resources/update.pub"
else
  "$CARGO_TARGET_DIR/release/mypresenter-seal" public "${MAC_UPDATE_KEY:?}" "$c/Resources/update.pub"
fi
if [[ ${MAC_DISTRIBUTION:-0} == 1 && ${CHANNEL:-} == stable ]]; then
  pin=$(plutil -extract macos raw -o - tools/package/update-key-fingerprints.json)
  [[ $(shasum -a 256 "$c/Resources/update.pub" | cut -d' ' -f1) == "$pin" ]] ||
    { echo 'Unrecognized macOS update key' >&2; exit 1; }
fi
install_name_tool -add_rpath @executable_path/../Frameworks "$core"
for name in avcodec.62 avdevice.62 avformat.62 avutil.60 swresample.6 swscale.9; do
  lipo -create "$FFMPEG_DIR/lib/lib$name.dylib" "$FFMPEG_INTEL/lib/lib$name.dylib" \
    -output "$lib/lib$name.dylib"
done
cp -L "$PDFIUM_DIR/lib/libpdfium.dylib" "$lib/"
jpeg="$MAC_BUILD_DIR/libjpeg-turbo-3.2.2"
cp "$jpeg/libturbojpeg.dylib" "$lib/"
install_name_tool -id @rpath/libturbojpeg.dylib "$lib/libturbojpeg.dylib"
mkdir "$notices/libjpeg-turbo"
cp "$jpeg"/{LICENSE.md,README.ijg} "$notices/libjpeg-turbo/"
echo 'libjpeg-turbo 3.2.2. This software is based in part on the work of the Independent JPEG Group.' > "$notices/libjpeg-turbo/NOTICE.txt"
cp LICENSE LICENSE-EXCEPTION.md NOTICE "$notices/"
cp "$PDFIUM_DIR/LICENSE" "$notices/pdfium-LICENSE"
cp "$PDFIUM_DIR/VERSION" "$notices/pdfium-VERSION"
cp -R "$PDFIUM_DIR/licenses" "$notices/pdfium"
# yt-dlp and QuickJS sit beside the core, which looks for them there (core/src/music.rs).
cp "$YOUTUBE_DIR/yt-dlp" "$YOUTUBE_DIR/qjs" "$c/Helpers/"
echo "yt-dlp $(cat "$YOUTUBE_DIR/VERSION") from https://github.com/yt-dlp/yt-dlp/releases, released into the public domain (The Unlicense)." > "$notices/yt-dlp.txt"
{ echo 'QuickJS-ng 0.18.0 from https://github.com/quickjs-ng/quickjs, built from source.'; cat "$YOUTUBE_DIR/quickjs-ng-LICENSE"; } > "$notices/quickjs-ng.txt"
cp "$FFMPEG_DIR/COPYING.LGPLv2.1" "$notices/FFmpeg-LICENSE.txt"
cp tools/package/macos/dependencies.sh "$notices/FFmpeg-build.txt"
echo 'FFmpeg 8.1.4 LGPL shared libraries. Source https://ffmpeg.org/releases/ffmpeg-8.1.4.tar.xz' > "$notices/FFmpeg-SOURCE.txt"
cp assets/fonts/OFL.txt "$notices/NotoSans.txt"
# The fonts myPresenter brings ship inside the Flutter assets; the core reads them from there.
for f in ui/assets/fonts/curated/OFL-*.txt; do cp "$f" "$notices/${f##*/OFL-}"; done
[[ -s "$lib/App.framework/Resources/flutter_assets/assets/fonts/curated/fonts.json" ]]
cp -R data/bibles data/spelling "$c/Resources/data/"
# The objects of the lyric backgrounds stay in the package (owner, 22 Dec 2026): renderer/src/background.rs reads them here.
cp -R assets/backgrounds/objects "$c/Resources/data/backgrounds"
diff -r assets/backgrounds/objects "$c/Resources/data/backgrounds"
# A local build can run without broadcast hardware or the NDI SDK.
if [[ ${MAC_DISTRIBUTION:-0} == 1 && -z ${NDI_DYLIB:-} ]]; then
  echo 'The distribution package needs NDI' >&2
  exit 1
fi
if [[ -n ${NDI_DYLIB:-} ]]; then
  codesign --verify --strict --all-architectures "$NDI_DYLIB"
  codesign -dv "$NDI_DYLIB" 2>&1 | grep -Fx 'TeamIdentifier=W8U66ET244' >/dev/null
  [[ -s ${NDI_NOTICES:?Supply the corresponding SDK notices} ]]
  cp -L "$NDI_DYLIB" "$lib/libndi.dylib"
  sed -e 's/Processing.NDI.Lib.x64.dll/libndi.dylib/' \
      -e 's/NDI-Processing.NDI.Lib.Licenses.txt/NDI-third-party.txt/' \
      assets/licenses/NDI.txt > "$notices/NDI.txt"
  cp "$NDI_NOTICES" "$notices/NDI-third-party.txt"
fi

identity=${MAC_SIGN_IDENTITY:--}
sign=(--force --sign "$identity" --options runtime)
if [[ $identity == - ]]; then
  sign+=(--timestamp=none)
else
  [[ $identity == "Developer ID Application: "* ]] || exit 1
  if [[ ${MAC_DISTRIBUTION:-0} == 1 ]]; then
    plutil -insert MPRegisterSync -bool true "$c/Info.plist"
  fi
  sign+=(--timestamp)
fi
for binary in "$lib"/*.dylib "$core" "$c/MacOS/myPresenter" "$lib/App.framework/App" "$lib/FlutterMacOS.framework/FlutterMacOS"; do
  for arch in arm64 x86_64; do
    lipo -verify_arch "$arch" "$binary"
    while read -r dependency; do
      case "$dependency" in
        /usr/lib/*|/System/Library/*) ;;
        @rpath/*) [[ -e "$lib/${dependency#@rpath/}" ]] || { echo "Missing $dependency" >&2; exit 1; } ;;
        *) echo "Unexpected $arch dependency $dependency in $binary" >&2; exit 1 ;;
      esac
    done < <(otool -arch "$arch" -L "$binary" | tail -n +2 | awk '{print $1}')
  done
done
for nested in "$lib"/*.dylib "$lib"/*.framework "$c/Helpers/qjs"; do
  codesign "${sign[@]}" "$nested"
done
# The core opens a camera behind the lyrics (core/src/cameras.rs). macOS asks in the name of the app, so both carry the right.
# It also loads the driver of an SDI card (core/src/sdi/decklink.rs), which carries Blackmagic's signature, not ours.
codesign "${sign[@]}" --entitlements tools/package/macos/core.entitlements "$core"
# yt-dlp is a PyInstaller program: it unpacks Python's libraries, which carry yt-dlp's signature, not ours.
codesign "${sign[@]}" --entitlements tools/package/macos/yt-dlp.entitlements "$c/Helpers/yt-dlp"
codesign "${sign[@]}" --entitlements ui/macos/Runner/Release.entitlements "$app"
codesign --verify --strict --deep --verbose=2 "$app"
[[ -s "$c/Resources/data/bibles/KJV.json" && -s "$c/Resources/data/spelling/house.json" ]]
version=$(plutil -extract CFBundleShortVersionString raw "$c/Info.plist")
[[ $version == "${VERSION%%-*}" ]] || { echo "Wrong app version $version" >&2; exit 1; }
