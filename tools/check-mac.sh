#!/bin/bash
# Compiles the engine for the Mac on Linux, up to the point where the Mac's own linker would start. It finds
# errors in code that only the Mac compiles, also in third_party/, before the Mac build of a release does.
# Nothing here runs: the bindings to FFmpeg come from the headers of this computer, and C code is skipped.
set -euo pipefail
cd "$(dirname "$0")/.."
target=aarch64-apple-darwin
channel=$(sed -nE 's/^channel = "(.*)"/\1/p' rust-toolchain.toml)
rustup target list --installed --toolchain "$channel" | grep -qx "$target" || rustup target add --toolchain "$channel" "$target"
stub=$(mktemp -d); trap 'rm -rf "$stub"' EXIT
# In place of a C compiler and ar: they make the file that they are asked for, empty.
cat >"$stub/cc" <<'END'
#!/bin/bash
while (($#)); do case $1 in -o) : >"$2"; shift;; -o?*) : >"${1#-o}";; esac; shift; done
END
cat >"$stub/ar" <<'END'
#!/bin/bash
for a; do [[ $a == *.a ]] && { printf '!<arch>\n' >"$a"; break; }; done; exit 0
END
chmod +x "$stub"/*
export CC_aarch64_apple_darwin=$stub/cc CXX_aarch64_apple_darwin=$stub/cc AR_aarch64_apple_darwin=$stub/ar RANLIB_aarch64_apple_darwin=/bin/true
export BINDGEN_EXTRA_CLANG_ARGS_aarch64_apple_darwin="--target=$(uname -m)-unknown-linux-gnu ${BINDGEN_EXTRA_CLANG_ARGS:-}"
cargo check --locked --target $target --manifest-path core/Cargo.toml --bins
cargo check --locked --target $target --manifest-path display/Cargo.toml --all-targets
