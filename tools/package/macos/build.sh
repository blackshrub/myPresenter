#!/bin/bash
# Run from a trusted checkout on the release Mac. Nothing is published.
set -euo pipefail
cd "$(dirname "$0")/../../.."
[[ $(uname -sm) == 'Darwin arm64' ]] || { echo 'Use an Apple silicon build host' >&2; exit 1; }
: "${MAC_BUILD_DIR:?Absolute private build directory}" "${VERSION:?}" "${CHANNEL:?}"
output=${1:?New artifact folder}
[[ $MAC_BUILD_DIR == /* && $MAC_BUILD_DIR != / && $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]
[[ $CHANNEL == stable || $CHANNEL == beta ]]
export MAC_DISTRIBUTION=${MAC_DISTRIBUTION:-0}
export MAC_EXTERNAL_SEAL=${MAC_EXTERNAL_SEAL:-0}
if [[ $MAC_EXTERNAL_SEAL != 0 ]]; then
  [[ $MAC_EXTERNAL_SEAL == 1 && $MAC_DISTRIBUTION == 1 && $CHANNEL == stable && -z ${MAC_UPDATE_KEY:-} ]] ||
    { echo 'External sealing requires a stable distribution and no local seed' >&2; exit 1; }
fi
export MACOSX_DEPLOYMENT_TARGET=13.0 FLUTTER_MACOS_ARM64_ONLY=false
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$MAC_BUILD_DIR/target"}
export CARGO_PROFILE_RELEASE_STRIP=none DOTNET_CLI_TELEMETRY_OPTOUT=1
export FFMPEG_DIR="$MAC_BUILD_DIR/ffmpeg" FFMPEG_INTEL="$MAC_BUILD_DIR/ffmpeg-intel"
export PDFIUM_DIR="$MAC_BUILD_DIR/pdfium" YOUTUBE_DIR="$MAC_BUILD_DIR/youtube" PKG_CONFIG_PATH="$FFMPEG_DIR/lib/pkgconfig"
mkdir -p "$MAC_BUILD_DIR"
case "$MAC_DISTRIBUTION" in
  1)
    : "${MYPRESENTER_UPDATE_FEED:?}"
    if [[ $MAC_EXTERNAL_SEAL != 1 ]]; then [[ -f ${MAC_UPDATE_KEY:?Use the persistent signing seed} ]]; fi
    if [[ $CHANNEL == stable ]]; then
      [[ $VERSION != *-* && $MYPRESENTER_UPDATE_FEED == https://mypresenter.gkbj.org/download/ ]] ||
        { echo 'Stable requires a stable version and the public download feed' >&2; exit 1; }
    fi
    : "${NDI_DYLIB:?Supply the approved Universal NDI SDK library}" "${NDI_NOTICES:?Use the matching third-party notices}"
    [[ -s $NDI_DYLIB && -s $NDI_NOTICES ]]
    [[ $GITHUB_SHA == "$(git rev-parse HEAD)" && -z $(git status --porcelain --untracked-files=no) ]]
    ;;
  0|trial)
    [[ -z ${MYPRESENTER_UPDATE_FEED:-} ]] || { echo 'Tests use a local update folder' >&2; exit 1; }
    export MAC_UPDATE_KEY=${MAC_UPDATE_KEY:-"$MAC_BUILD_DIR/test-update.key"}
    ;;
  *) exit 1 ;;
esac
if [[ $MAC_DISTRIBUTION != 0 ]]; then
  : "${MAC_NOTARY_PROFILE:?Use a notarytool Keychain profile}"
  source tools/package/macos/identities.sh
fi
rustup target list --installed | grep -qx x86_64-apple-darwin || {
  echo 'Add the Intel target with rustup target add x86_64-apple-darwin' >&2
  exit 1
}
# every release carries yt-dlp's newest release (owner, 18 Dec 2026)
if [[ $MAC_DISTRIBUTION == 1 ]]; then tools/package/yt-dlp.sh check; fi
tools/package/macos/dependencies.sh "$MAC_BUILD_DIR"
cargo build --locked --release --manifest-path core/Cargo.toml --bin mypresenter-seal
# An arm64 execution profile cannot train the cross-compiled Intel slice.
rustc --edition 2024 tools/package/pgo.rs -o "$MAC_BUILD_DIR/pgo"
DYLD_LIBRARY_PATH="$FFMPEG_DIR/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}" "$MAC_BUILD_DIR/pgo"
if [[ $MAC_DISTRIBUTION != 1 && ! -e $MAC_UPDATE_KEY ]]; then
  "$CARGO_TARGET_DIR/release/mypresenter-seal" create "$MAC_UPDATE_KEY"
fi
FFMPEG_DIR="$FFMPEG_INTEL" PKG_CONFIG_PATH="$FFMPEG_INTEL/lib/pkgconfig" PKG_CONFIG_ALLOW_CROSS=1 \
  cargo build --locked --release --target x86_64-apple-darwin --manifest-path core/Cargo.toml --bin mypresenter
(
  cd ui
  flutter pub get --enforce-lockfile
  flutter build macos --release --no-pub --build-name "${VERSION%%-*}" --build-number "${GITHUB_RUN_NUMBER:-1}"
)
tools/package/macos/package.sh "$output"
