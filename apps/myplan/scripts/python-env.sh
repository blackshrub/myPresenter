# Sourced by ci.sh and ship.sh from apps/myplan. One Python environment per set of
# requirements, kept between runs. The checks and the release rehearsal start the gateway with it.
needs=(../../gateway/requirements.txt tests/requirements.txt)
venv=${XDG_CACHE_HOME:-$HOME/.cache}/myplan-ci/$(cat "${needs[@]}" | sha256sum | cut -c1-16)
if [[ ! -f "$venv/ready" ]]; then
  python3 -m venv "$venv"
  "$venv/bin/pip" install --quiet -r "${needs[0]}" -r "${needs[1]}"
  touch "$venv/ready"
fi
export PATH="$venv/bin:$PATH"
