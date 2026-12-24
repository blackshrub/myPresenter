#!/bin/bash
# Build the redistributable shared libraries in a private prefix on Apple silicon.
set -euo pipefail
[[ $(uname -sm) == "Darwin arm64" ]] || exit 1
pin="$(cd "$(dirname "$0")/.." && pwd)/yt-dlp.txt"
mkdir -p "${1:?Specify a private build directory}"
cd "$1"
root=$PWD
export MACOSX_DEPLOYMENT_TARGET=${MACOSX_DEPLOYMENT_TARGET:-13.0}

download() {
  local url=$1 file=${3:-${1##*/}} digest=$2
  if [[ ! -f $file ]]; then
    curl -fLsS --connect-timeout 20 --retry 5 --retry-all-errors "$url" -o "$file.part"
    mv "$file.part" "$file"
  fi
  printf '%s  %s\n' "$digest" "$file" | shasum -a 256 -c -
}
download https://builds.dotnet.microsoft.com/dotnet/Runtime/10.0.16/dotnet-runtime-10.0.16-osx-arm64.tar.gz \
  fa832935df78a4fc7888645bc7adf7fa6ec402acb94b3b032e32d74904409b52 runtime.tgz
download https://api.nuget.org/v3-flatcontainer/vpk/1.2.161/vpk.1.2.161.nupkg \
  ac9be73846d9a7a76483f8684abd1503cd50703b992727429dcdc045589c5e08 vpk.nupkg
mkdir -p runtime vpk
tar -xzf runtime.tgz -C runtime
unzip -qo vpk.nupkg 'tools/net10.0/*' 'vendor/*' -d vpk

download https://github.com/bblanchon/pdfium-binaries/releases/download/chromium/8206/pdfium-mac-univ.tgz \
  e10ba3e47c70dbd9d16f087d132568d543d3bc8bf243136e66aa853323318bbf
mkdir -p pdfium
tar -xzf pdfium-mac-univ.tgz -C pdfium
for arch in arm64 x86_64; do lipo -verify_arch "$arch" pdfium/lib/libpdfium.dylib; done

# Extract the signed universal TurboJPEG binary and notices without installing the package.
download https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.2.2/libjpeg-turbo-3.2.2.dmg \
  e5b131d22a9efc6c7460086d85844376c5c923576ed512b51848ee1c1639ea6c
jpeg="$root/libjpeg-turbo-3.2.2"
if [[ ! -s "$jpeg/libturbojpeg.dylib" ]]; then
  (
    tmp=$(mktemp -d "$root/turbojpeg.XXXXXX")
    mkdir "$tmp/disk" "$tmp/jpeg"
    hdiutil attach -readonly -nobrowse -mountpoint "$tmp/disk" "$root/libjpeg-turbo-3.2.2.dmg"
    trap 'hdiutil detach "$tmp/disk" && rm -rf "$tmp"' EXIT
    pkgutil --expand-full "$tmp/disk/libjpeg-turbo.pkg" "$tmp/pkg"
    cp "$tmp"/pkg/*/Payload/opt/libjpeg-turbo/lib/libturbojpeg.0.5.0.dylib "$tmp/jpeg/libturbojpeg.dylib"
    cp "$tmp"/pkg/*/Payload/Library/Documentation/libjpeg-turbo/{LICENSE.md,README.ijg} "$tmp/jpeg/"
    mv "$tmp/jpeg" "$jpeg"
  )
fi
for arch in arm64 x86_64; do lipo -verify_arch "$arch" "$jpeg/libturbojpeg.dylib"; done

# yt-dlp downloads the YouTube songs of segment music (core/src/music.rs), the version in tools/package/yt-dlp.txt.
# QuickJS runs YouTube's JavaScript for it. QuickJS-ng's own Mac builds need macOS 26, so build it for our target.
ytdlp=$(awk '$1 == "version" {print $2}' "$pin")
download "https://github.com/yt-dlp/yt-dlp/releases/download/$ytdlp/yt-dlp_macos" \
  "$(awk '$1 == "yt-dlp_macos" {print $2}' "$pin")" "yt-dlp_macos-$ytdlp"
download https://github.com/quickjs-ng/quickjs/archive/refs/tags/v0.18.0.tar.gz \
  28bcd89aa3683fd2a946537e5ce3f11cc46b5cbf3383c7561aaef3df5ff9f1dd quickjs-ng-0.18.0.tar.gz
mkdir -p youtube
cp "yt-dlp_macos-$ytdlp" youtube/yt-dlp
echo "$ytdlp" > youtube/VERSION
if [[ ! -x youtube/qjs ]]; then
  tar -xzf quickjs-ng-0.18.0.tar.gz
  (cd quickjs-0.18.0 && cc -O2 -D_GNU_SOURCE -arch arm64 -arch x86_64 -mmacosx-version-min="$MACOSX_DEPLOYMENT_TARGET" \
    -o "$root/youtube/qjs" qjs.c gen/repl.c gen/standalone.c quickjs-libc.c dtoa.c libregexp.c libunicode.c quickjs.c -lm)
  cp quickjs-0.18.0/LICENSE youtube/quickjs-ng-LICENSE
fi
chmod +x youtube/yt-dlp youtube/qjs
for arch in arm64 x86_64; do lipo -verify_arch "$arch" youtube/yt-dlp; lipo -verify_arch "$arch" youtube/qjs; done
[[ $(youtube/qjs -e 'print(6*7)') == 42 ]]

download https://ffmpeg.org/releases/ffmpeg-8.1.4.tar.xz \
  8155bdaf6640bfcec206d543a152832d1737a225eb64edf7d9e4f912f0f04bac
# The x86_64 decoder needs NASM for SIMD. Build the tool locally, without
# changing the Mac's system or Homebrew installation.
if [[ ! -x nasm-3.02/nasm ]]; then
  download https://www.nasm.us/pub/nasm/releasebuilds/3.02/nasm-3.02.tar.xz \
    87336eba53b4acfe917424ab5d500d2b0054d9f5148d35c2273ccf2cfb712f0d
  tar xf nasm-3.02.tar.xz
  (cd nasm-3.02 && ./configure --prefix="$root/nasm" && make -j"${CARGO_BUILD_JOBS:-4}" nasm)
fi
export PATH="$root/nasm-3.02:$PATH"

build_ffmpeg() (
  local arch=$1 prefix=$2
  shift 2
  # avfoundation: the cameras of a Mac. lavfi: a test picture in place of a camera, as on Windows.
  local options=(--disable-indevs --enable-avfoundation --enable-indev=avfoundation --enable-indev=lavfi --disable-outdevs)
  if [[ -s "$prefix/COPYING.LGPLv2.1" && "$(cat "$prefix/options" 2>/dev/null)" == "${options[*]}" ]] && lipo -verify_arch "$arch" "$prefix/lib/libavcodec.dylib"; then
    exit 0
  fi
  rm -rf "build-$arch" "$prefix"
  mkdir -p "build-$arch"
  cd "build-$arch"
  tar -xf "$root/ffmpeg-8.1.4.tar.xz"
  cd ffmpeg-8.1.4
  # No autodetected Homebrew dependencies. Keep FFmpeg replaceable and LGPL.
  ./configure --prefix="$prefix" --install-name-dir=@rpath --arch="$arch" "$@" \
    --enable-shared --disable-static --disable-programs --disable-doc \
    --disable-debug --disable-autodetect --enable-zlib --enable-bzlib \
    --enable-iconv --extra-libs=-liconv --enable-videotoolbox --enable-audiotoolbox \
    "${options[@]}" \
    --extra-cflags="-arch $arch -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET" \
    --extra-ldflags="-arch $arch -mmacosx-version-min=$MACOSX_DEPLOYMENT_TARGET"
  make -j"${CARGO_BUILD_JOBS:-4}"
  make install
  cp COPYING.LGPLv2.1 "$prefix/"
  echo "${options[*]}" > "$prefix/options"
)
build_ffmpeg arm64 "$root/ffmpeg"
build_ffmpeg x86_64 "$root/ffmpeg-intel" --enable-cross-compile --target-os=darwin
