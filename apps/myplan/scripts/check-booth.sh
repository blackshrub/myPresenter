#!/usr/bin/env bash
# Exercise the production booth protocol against a fresh database and no outputs.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -z "${FFMPEG_DIR:-}" ]]; then
  : "${RUNNER_TEMP:?Set FFMPEG_DIR to a shared FFmpeg 8.1 distribution}"
  export FFMPEG_DIR="$RUNNER_TEMP/ffmpeg-n8.1-latest-linux64-gpl-shared-8.1"
  (
    cd "$RUNNER_TEMP"
    archive="$(basename "$FFMPEG_DIR").tar.xz"
    origin=https://github.com/BtbN/FFmpeg-Builds/releases/download/latest
    curl -fsSL --retry 3 "$origin/$archive" -o "$archive"
    curl -fsSL --retry 3 "$origin/checksums.sha256" -o checksums.sha256
    awk -v name="$archive" '$2 == name {print}' checksums.sha256 | sha256sum --check -
    tar -xf "$archive"
  )
fi
export PKG_CONFIG_PATH="$FFMPEG_DIR/lib/pkgconfig"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/build/core}"
export CARGO_PROFILE_DEV_DEBUG=0 CARGO_INCREMENTAL=0
cargo build --locked --manifest-path ../../core/Cargo.toml --bin mypresenter --bin pptx_check
export MYPLAN_BOOTH_BIN="$CARGO_TARGET_DIR/debug/mypresenter"
pdfium=$(python3 -c 'from pathlib import Path; import pypdfium2_raw; print(Path(pypdfium2_raw.__file__).with_name("libpdfium.so"))')
test -f "$pdfium"
if [[ ! -f "$CARGO_TARGET_DIR/debug/libpdfium.so" ]]; then
  ln -s "$pdfium" "$CARGO_TARGET_DIR/debug/libpdfium.so"
fi
export LD_LIBRARY_PATH="$FFMPEG_DIR/lib:/opt/google/chrome${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export WGPU_BACKEND=vulkan
if [[ -f /opt/google/chrome/vk_swiftshader_icd.json ]]; then
  export VK_DRIVER_FILES=/opt/google/chrome/vk_swiftshader_icd.json
fi
cargo test --locked --manifest-path ../../core/Cargo.toml --lib remote::plan_preview
python3 tests/check-contract.py --port 0 --core "$MYPLAN_BOOTH_BIN"
if [[ "${1:-}" == --contract-only ]]; then exit 0; fi
pnpm test:web e2e/pic.spec.ts
mv artifacts/browser.json artifacts/booth.json
