#!/bin/bash
# Show on GitHub what tools/check.sh found on this server, next to the commit. GitHub Actions is off here (owner,
# 17 Dec 2026), and without this a visitor cannot see that a commit was checked.
#   tools/status.sh [commit]              after a push: the results of tools/check.sh for that commit (HEAD)
#   tools/status.sh <commit> <results>    another file with results, for a pull request (tools/pr-check.sh)
# A line of a results file: part, success or failure, seconds. The last line of a part counts.
set -euo pipefail
cd "$(dirname "$0")/.."
commit=$(git rev-parse "${1:-HEAD}") results=${2:-target/check/results-$(git rev-parse "${1:-HEAD}")}
repo=${STATUS_REPO:-blackshrub/myPresenter}
[[ -s $results ]] || { echo "no results for $commit: run tools/check.sh on the committed files first" >&2; exit 1; }
tac "$results" | awk '!seen[$1]++' | tac | while read -r part state seconds; do
  [[ $part =~ ^[a-z]+$ && $state =~ ^(success|failure|pending)$ && $seconds =~ ^[0-9]+$ ]] || { echo "not a result: $part $state $seconds" >&2; exit 1; }
  took=$((seconds < 90 ? seconds : seconds / 60)) unit=$([[ $seconds -lt 90 ]] && echo s || echo min)
  case $state in
    success) text="Passed in $took $unit on the project's server" ;;
    failure) text="Failed on the project's server. A maintainer explains it below" ;;
    pending) text="Running on the project's server" ;;
  esac
  gh api -X POST "repos/$repo/statuses/$commit" -f state="$state" -f context="check / $part" -f description="$text" --jq '"\(.context): \(.state)"'
done
