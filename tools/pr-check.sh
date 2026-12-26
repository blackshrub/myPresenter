#!/bin/bash
# Check a pull request on our own server and show the result on its page.
#   tools/pr-check.sh <number>                    what it changes. Read every line before the next step.
#   tools/pr-check.sh <number> <commit> [parts]   run the checks for the commit that you read, merged into main
# The checks execute code that somebody else wrote. So they run without our files, keys and accounts (bwrap): first the
# downloads, then the checks without any network. That is the second guard. The first one is the person who reads.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd) repo=blackshrub/myPresenter
number=${1:?number of the pull request} read=${2:-}
[[ $number =~ ^[0-9]+$ ]] || { sed -n 2,7p "$0"; exit 2; }
head=$(gh pr view "$number" -R $repo --json headRefOid --jq .headRefOid)
if [[ -z $read ]]; then
  gh pr view "$number" -R $repo --json title,author,commits --jq '"\(.title), by \(.author.login), \(.commits|length) commits"'
  gh pr diff "$number" -R $repo
  echo "Read it, then: tools/pr-check.sh $number $head"
  exit
fi
[[ ${#read} -ge 12 && $head == "$read"* ]] || { echo "The pull request is at $head now, and you read $read." >&2; exit 1; }

if [[ " ${*:3} " == *" qa "* ]]; then echo 'The part qa needs our own song library, which stays out of the sandbox. After you read the change, run tools/check.sh qa in a worktree of it.' >&2; exit 2; fi

work=$(mktemp -d "${PR_WORK:-/scratch/work}/pr-$number.XXXXXX"); chmod 755 "$work"; echo "$work"
trap 'rm -rf "$work"' EXIT
src=$work/src
git clone -q "https://github.com/$repo.git" "$src"
git -C "$src" config user.name "$(git -C "$here" config user.name)"; git -C "$src" config user.email "$(git -C "$here" config user.email)"
git -C "$src" fetch -q origin "pull/$number/head"
[[ $(git -C "$src" rev-parse FETCH_HEAD) == "$head" ]] || { echo 'The pull request changed just now.' >&2; exit 1; }
git -C "$src" merge -q --no-ff --no-edit "$head" || { echo 'It does not merge into main: ask for a rebase.' >&2; exit 1; }
files=$(git -C "$src" diff --name-only HEAD^1 HEAD)
touched() { grep -qE "^($1)" <<<"$files"; }

parts=${*:3}
if [[ -z $parts ]]; then
  parts=release
  if touched 'core/|engine/|renderer/|api/|audio/|display/|background/|third_party/|data/|assets/|contracts/|docs/guide/|tools/lyricref/|rust-toolchain'; then parts+=' rust mac'; fi
  if touched 'ui/|api/proto/|contracts/'; then parts+=' ui'; fi
  if touched 'gateway/'; then parts+=' gateway'; fi
  if touched 'apps/myplan/|contracts/myplan/|gateway/|api/proto/'; then parts+=' myplan'; fi
  if touched 'apps/remote/|gateway/'; then parts+=' remote'; fi
  if touched 'apps/companion/|api/proto/'; then parts+=' companion'; fi
fi
echo "parts: $parts"
report() { for p in $parts; do echo "$p $1 ${2:-0}"; done >"$work/results"; "$here/tools/status.sh" "$head" "$work/results"; }

# The tools of this server, read-only. Flutter writes in its own folder, so it gets a layer that is thrown away.
# The home folder is empty, and the environment has no key in it.
[[ -f $here/tools/own-server.sh ]] && . "$here/tools/own-server.sh"
rustup=${RUSTUP_HOME:-$HOME/.rustup} flutter=$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")
mkdir -p "$work/home/.cargo/registry" "$work/home/.pub-cache"
# A copy of the downloads that we have already. Cargo and pub compare each one with the checksum in the lock file.
[[ -d ${CARGO_HOME:-$HOME/.cargo}/registry/cache ]] && cp -a "${CARGO_HOME:-$HOME/.cargo}"/registry/{cache,index} "$work/home/.cargo/registry/"
[[ -d ${PUB_CACHE:-$HOME/.pub-cache}/hosted ]] && cp -a "${PUB_CACHE:-$HOME/.pub-cache}"/hosted* "$work/home/.pub-cache/"
box() { # online or offline, then the command
  local net=(); [[ $1 == online ]] && net=(--share-net --ro-bind-try /run/systemd/resolve /run/systemd/resolve); shift
  bwrap --unshare-all "${net[@]}" --die-with-parent --new-session --clearenv \
    --ro-bind /usr /usr --symlink usr/bin /bin --symlink usr/sbin /sbin --symlink usr/lib /lib --symlink usr/lib64 /lib64 \
    --ro-bind /etc/alternatives /etc/alternatives --ro-bind /etc/ssl /etc/ssl --ro-bind /etc/resolv.conf /etc/resolv.conf \
    --ro-bind /etc/passwd /etc/passwd --ro-bind /etc/group /etc/group --ro-bind /etc/nsswitch.conf /etc/nsswitch.conf \
    --ro-bind /etc/fonts /etc/fonts --ro-bind /etc/ld.so.cache /etc/ld.so.cache --ro-bind-try /opt /opt \
    --proc /proc --dev /dev --tmpfs /tmp --bind "$work" "$work" \
    --ro-bind "$rustup" "$rustup" --ro-bind "$HOME/.cargo/bin" /cargo-bin \
    --overlay-src "$flutter" --tmp-overlay "$flutter" \
    ${FFMPEG_DIR:+--ro-bind "$FFMPEG_DIR" "$FFMPEG_DIR"} ${LIBCLANG_PATH:+--ro-bind "$LIBCLANG_PATH" "$LIBCLANG_PATH"} \
    --setenv HOME "$work/home" --setenv RUSTUP_HOME "$rustup" --setenv PUB_CACHE "$work/home/.pub-cache" \
    --setenv PATH "$flutter/bin:/cargo-bin:/usr/local/bin:/usr/bin:/bin" --setenv LANG C.UTF-8 --setenv CI 1 \
    --setenv npm_config_store_dir "$work/home/pnpm" --setenv COREPACK_HOME "$work/home/corepack" --setenv COREPACK_ENABLE_DOWNLOAD_PROMPT 0 \
    ${FFMPEG_DIR:+--setenv FFMPEG_DIR "$FFMPEG_DIR"} ${LIBCLANG_PATH:+--setenv LIBCLANG_PATH "$LIBCLANG_PATH"} \
    ${BINDGEN_EXTRA_CLANG_ARGS:+--setenv BINDGEN_EXTRA_CLANG_ARGS "$BINDGEN_EXTRA_CLANG_ARGS"} \
    --chdir "$src" "$@"
}
report pending
started=$SECONDS
if ! box online tools/check.sh --fetch $parts; then report failure $((SECONDS - started)); exit 1; fi
bad=0; box offline tools/check.sh $parts || bad=$?
result=$src/target/check/results-$(git -C "$src" rev-parse HEAD)
if [[ -s $result ]]; then "$here/tools/status.sh" "$head" "$result"; else report failure $((SECONDS - started)); bad=1; fi
if ((bad)); then trap - EXIT; echo "The logs are in $src/target/check. Say in the pull request what failed, then remove $work."; fi
exit $bad
