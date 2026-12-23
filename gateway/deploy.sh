#!/usr/bin/env bash
# Put the committed gateway live on this server, and go back by itself if it does not come up.
#   bash gateway/deploy.sh          from a clean checkout
# The Flutter Web build and the Python packages of the live release are carried over.
set -euo pipefail
cd "$(dirname "$0")"
live=${MP_WEB_ROOT:-/srv/gkbj-group/mypresenter-web}
service=mypresenter-web
[[ -z "$(git status --porcelain -- .)" ]] || { echo 'Commit the gateway first.' >&2; exit 1; }
sha=$(git rev-parse --short=10 HEAD)
before=$(readlink -f "$live/current")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git archive HEAD . ':!test_*' ':!.gitignore' ':!deploy.sh' | tar -x -C "$work"
if diff -rq -x __pycache__ "$before/gateway" "$work" >/dev/null; then
  echo "The gateway of $sha is live already."
  exit 0
fi
# A service in progress keeps its connection. Sunday services run from 06:00 to 13:00 WIB.
read -r day hour < <(TZ=Asia/Jakarta date '+%u %-H')
if [[ $day -eq 7 && $hour -ge 6 && $hour -lt 13 ]]; then
  echo 'Wait until 13:00 WIB. The gateway does not restart during Sunday services.' >&2
  exit 1
fi
# The TURN server that a laptop on another network relays through, in place before the gateway names it.
bash turn.sh

next="$live/releases/$(date -u +%Y%m%dT%H%MZ)-gateway-$sha"
mkdir "$next"
cp -a "$before/presenter" "$next/presenter"
cp -a "$work" "$next/gateway"
chmod -R u=rwX,go=rX "$next/gateway"
chmod 755 "$next" "$next/gateway"
if cmp -s "$before/gateway/requirements.txt" "$next/gateway/requirements.txt"; then
  cp -a "$before/deps" "$next/deps"
else
  /usr/bin/python3 -m pip install --quiet --target "$next/deps" -r "$next/gateway/requirements.txt"
fi
# Every module must load with the packages of this release before anything is switched.
(cd "$next/gateway" && PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$next/deps" /usr/bin/python3 -c 'import access, myplan')
(cd "$next" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum >SHA256SUMS)

switch() {
  ln -sfn "$1" "$live/current.next"
  mv -T "$live/current.next" "$live/current"
  systemctl restart "$service"
}
healthy() {
  local since=$1 try
  for try in $(seq 1 60); do
    if systemctl is-active --quiet "$service" &&
       [[ "$(curl -s -o /dev/null -m 2 -w '%{http_code}' -H 'Host: plan.gkbj.org' http://127.0.0.1:8074/)" == 200 ]] &&
       [[ "$(curl -s -o /dev/null -m 2 -w '%{http_code}' -H 'Host: plan.gkbj.org' http://127.0.0.1:8074/plan/api/me)" == 401 ]] &&
       [[ "$(curl -s -o /dev/null -m 2 -w '%{http_code}' -H 'Host: presenter.gkbj.org' http://127.0.0.1:8074/)" == 200 ]]; then
      ! journalctl -u "$service" --since "$since" --no-pager | grep -q 'Traceback'
      return
    fi
    sleep 0.5
  done
  return 1
}
since=$(date '+%Y-%m-%d %H:%M:%S')
switch "$next"
if healthy "$since"; then
  echo "Gateway $sha is live. The release before is $(basename "$before")."
else
  journalctl -u "$service" --since "$since" --no-pager | tail -n 20 >&2
  switch "$before"
  healthy "$(date '+%Y-%m-%d %H:%M:%S')" && echo "Gateway $sha did not come up. $(basename "$before") is live again." >&2
  exit 1
fi
