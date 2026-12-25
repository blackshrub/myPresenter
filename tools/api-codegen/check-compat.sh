#!/usr/bin/env bash
# The booth API promises additive changes throughout a major version.
set -euo pipefail
cd "$(dirname "$0")/../.."
base=${1:-$(git merge-base HEAD origin/main)}
if git diff --quiet "$base" -- api/proto && [[ -z $(git ls-files --others --exclude-standard -- api/proto) ]]; then
  exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git archive "$base:api/proto" | tar -x -C "$tmp"

# Only the development server needs to bootstrap Buf. Never send the schema to a registry.
version=1.76.0
if [[ $(uname -sm) == 'Linux x86_64' ]]; then
  sha=a5207dc47826c273d84ce310b803e802c44d5de7d00e999ab3f240905696a0b8
  cache=${XDG_CACHE_HOME:-$HOME/.cache}/mypresenter
  buf=$cache/buf-$version
  verified() { echo "$sha  $1" | sha256sum --check --status; }
  if [[ ! -x $buf ]] || ! verified "$buf"; then
    mkdir -p "$cache"
    curl -fsSL --retry 5 --retry-all-errors --max-time 90 -o "$tmp/buf" \
      "https://github.com/bufbuild/buf/releases/download/v$version/buf-Linux-x86_64"
    verified "$tmp/buf" || { echo "Buf checksum mismatch" >&2; exit 1; }
    install -m 755 "$tmp/buf" "$buf.$$"
    mv -f "$buf.$$" "$buf"
  fi
else
  buf=buf
  [[ $(buf --version) == "$version" ]] || { echo "Install Buf $version" >&2; exit 1; }
fi

# PACKAGE also rejects deletions with a reserved name and number. WIRE_JSON allows them.
cd api/proto
"$buf" breaking . --against "$tmp" --config '{"version":"v2","breaking":{"use":["PACKAGE"]}}'
