#!/bin/sh
# Publishes a stable release on this server: Windows, Mac and the paired Web bundle go to the public download page
# and presenter.gkbj.org together (tools/package/staged.py publish, docs/install/README.md "Making a release").
# The Windows build and its installer test ran on the Windows VM (tools/package/vm-build.sh); their records in
# /var/lib/mypresenter-build/runs are the evidence. myPresenter has stable releases only (owner, 18 Dec 2026).
# Usage: tools/package/publish.sh --staged <sealed folder> <installer run>
set -eu
[ "${1:-}" = --staged ] && [ "$#" -eq 3 ] || { echo 'Usage: publish.sh --staged <sealed folder> <installer run>' >&2; exit 1; }
exec 9</srv/gkbj-group/mypresenter/site
flock -x 9
exec python3 -IB "$(dirname "$0")/staged.py" publish "$2" "$3"
