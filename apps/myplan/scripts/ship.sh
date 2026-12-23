#!/usr/bin/env bash
# One command from a commit on main to every user of myPlan.
#
#   bash scripts/ship.sh          check, then release the gateway, Web and the OTA
#   bash scripts/ship.sh check    check and prepare, release nothing
#
# When the app needs a new native build, it stops after preparing and names the two build
# commands. Run it again when both archives are in the kit: it sends them to the stores first.
# Web and both phone updates go back by themselves when one of them fails.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-release}
[[ "$mode" == release || "$mode" == check ]] || { echo 'Use ship.sh or ship.sh check.' >&2; exit 2; }
export MYPLAN_RELEASE_ROOT=${MYPLAN_RELEASE_ROOT:-/srv/gkbj-group/.myplan-releases}
export MP_PLAN_EXPO_DIR=${MP_PLAN_EXPO_DIR:-/srv/gkbj-group/mypresenter-web/myplan/current}
export MYPLAN_STORE_CONFIG=${MYPLAN_STORE_CONFIG:-/srv/gkbj-group/FaithTracker_Church-Pastoral-Care-System/mobile/eas.json}
start=$SECONDS
say() { printf '%4ss  %s\n' "$((SECONDS - start))" "$*"; }
die() { say "STOP  $*" >&2; exit 1; }

exec 9>"$MYPLAN_RELEASE_ROOT/.lock"
flock -n 9 || die 'another myPlan release is running'
sha=$(git rev-parse HEAD)
[[ -z "$(git status --porcelain)" ]] || die 'commit your changes first'
git fetch -q origin main
git merge-base --is-ancestor "$sha" origin/main || die 'push this commit to main first'
kit="$MYPLAN_RELEASE_ROOT/$sha"
. scripts/python-env.sh

passed() { [[ "$(node -p "try{require('./artifacts/reports/web.json').identity.commit}catch{''}")" == "$sha" ]]; }
if [[ -f "$kit/rehearsal.json" ]]; then
  say "${sha:0:8} is checked and prepared"
else
  passed || bash scripts/ci.sh full || die 'the checks failed, nothing was released'
  # The Web build in dist is the one the checks used.
  pnpm -s release prepare >/dev/null || die 'the release could not be prepared'
  say "checked and prepared ${sha:0:8}"
fi
[[ "$mode" == release ]] || exit 0

path=$(pnpm -s release plan | node -p 'JSON.parse(require("fs").readFileSync(0)).path')
if [[ "$path" == native ]]; then
  ln -sfn "$sha" "$MYPLAN_RELEASE_ROOT/verified"
  if [[ ! -f "$kit/ios/production/myPlan-$sha.ipa.json" || ! -f "$kit/android/production/myPlan-$sha.aab.json" ]]; then
    say 'this version needs a new native build. Run both, then ship.sh again:'
    echo '  server: bash apps/myplan/scripts/server-android-production.sh'
    echo "  Mac:    bash <(ssh -n vm101 'git -C /srv/gkbj-group/mypresenter show $sha:apps/myplan/scripts/mac-production.sh')"
    exit 3
  fi
  sent=$(pnpm -s release submit "$sha") || die 'the stores did not confirm both builds'
  say 'Google Play has the new version in production'
  if [[ "$sent" == *'"review"'* ]]; then
    say "Apple did not take this version for review: $(node -p 'JSON.parse(process.argv[1].slice(process.argv[1].indexOf("{"))).review' "$sent")"
    echo "  Again: MYPLAN_STORE_CONFIG=$MYPLAN_STORE_CONFIG MYPLAN_RELEASE_ROOT=$MYPLAN_RELEASE_ROOT pnpm release submit $sha"
  else
    say 'Apple has the new version for review and publishes it after approval'
  fi
fi
bash ../../gateway/deploy.sh || die 'the gateway release before is live, Web and the phones are unchanged'
pnpm -s release promote "$sha" || die 'Web and both phone updates are back on the release before'
say 'Web and both phone updates are live'
python3 scripts/ota-ready.py /var/lib/private/mypresenter-web/gateway.sqlite ||
  say 'the silent push did not go out. Phones take the update when myPlan opens'
say "myPlan ${sha:0:8} is live"
