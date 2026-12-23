#!/usr/bin/env bash
# Draws the small pictures of the background library and its maker again: ready backgrounds, styles,
# symbols, patterns, objects and filters. A picture whose background left the catalogue goes away.
# Run it after a change to ui/assets/backgrounds/catalog.json, assets/backgrounds or renderer/src/background, and
# commit the result. With a part of a name (for example symbol/), only those are drawn.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cargo run --release --manifest-path renderer/Cargo.toml --example background_tiles -- "$work" "${1:-}"
rm -f "$work/pattern/gambar.png"
( cd "$work" && find . -name '*.png' -printf '%P\n' ) | sort >"$work/drawn"
(cd "$work" && find . -mindepth 1 -type d -printf '%P\n') | sed 's|^|ui/assets/backgrounds/|' | xargs mkdir -p
xargs -P 8 -I{} sh -c 'case $2 in symbol/*) size="-lossless" ;; *) size="-q 78 -resize 320 180" ;; esac
  cwebp -quiet -m 6 $size "$1/$2" -o "ui/assets/backgrounds/${2%.png}.webp"' _ "$work" {} <"$work/drawn"
if [[ -z ${1:-} ]]; then
  find ui/assets/backgrounds -mindepth 2 -name '*.webp' -printf '%P\n' | sed 's/webp$/png/' | sort | comm -23 - "$work/drawn" |
    while read -r gone; do rm "ui/assets/backgrounds/${gone%.png}.webp"; done
fi
du -sh ui/assets/backgrounds
