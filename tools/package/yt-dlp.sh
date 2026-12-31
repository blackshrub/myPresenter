#!/bin/bash
# Every release carries yt-dlp's newest release: YouTube changes often and an old yt-dlp stops working.
#   yt-dlp.sh check    exit 1 when tools/package/yt-dlp.txt names an older version than yt-dlp's latest release
#   yt-dlp.sh update   writes the latest version and its SHA-256 checksums from the release into yt-dlp.txt
# vm-build.sh --stage and tools/package/macos/build.sh (stable) run the check before they build.
set -euo pipefail
pin="$(cd "$(dirname "$0")" && pwd)/yt-dlp.txt"
releases=https://github.com/yt-dlp/yt-dlp/releases
# The page of the latest release leads to its tag. api.github.com answers only 60 questions an hour for all programs behind one
# address, and then stops a release with 403.
latest=$(curl -fsS --retry 5 --retry-all-errors --connect-timeout 20 -o /dev/null -w '%{redirect_url}' "$releases/latest")
latest=${latest##*/tag/}
[[ $latest =~ ^[0-9]{4}\.[0-9]{2}\.[0-9]{2}(\.[0-9]+)?$ ]] || { echo "Could not read yt-dlp's latest release" >&2; exit 1; }
current=$(awk '$1 == "version" {print $2}' "$pin")
case ${1:-check} in
  check)
    if [[ $current == "$latest" ]]; then echo "yt-dlp $current is the latest release"; exit 0; fi
    echo "yt-dlp $latest is out, but tools/package/yt-dlp.txt names $current." >&2
    echo "Run tools/package/yt-dlp.sh update, commit the change, and build again." >&2
    exit 1 ;;
  update)
    sums=$(curl -fsSL --retry 5 --retry-all-errors --connect-timeout 20 "$releases/download/$latest/SHA2-256SUMS")
    sum() { awk -v f="$1" '$2 == f {print $1}' <<<"$sums" | grep -E '^[0-9a-f]{64}$'; }
    exe=$(sum yt-dlp.exe) mac=$(sum yt-dlp_macos)
    { grep '^#' "$pin"; echo "version $latest"; echo "yt-dlp.exe $exe"; echo "yt-dlp_macos $mac"; } > "$pin.new"
    mv "$pin.new" "$pin"
    echo "tools/package/yt-dlp.txt: yt-dlp $current -> $latest" ;;
  *) echo 'usage: yt-dlp.sh check|update' >&2; exit 2 ;;
esac
