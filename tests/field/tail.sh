#!/usr/bin/env bash
# Check each selected target even when another target fails.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
if (( $# )); then shift; fi
if (( ! $# )); then set -- js wasm go; fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$(dirname "$0")/loop.rs.wvl" "$tmp/"
cd "$tmp"
export WVL_REFERENCE="$tmp/disabled"
ulimit -c 0
# Both arguments must see the pre-call values. The odd number of swaps
# distinguishes simultaneous rebinding from two sequential assignments.
cat >swap.rs.wvl <<'SRC'
module Swap
export main
fn spin(n: Int, a: Int, b: Int) -> Int {
    if n == 0 { a * 10 + b } else { spin(n - 1, b, a) }
}
fn main() -> Int { spin(100001, 2, 4) }
SRC
failed=0
for target in "$@"; do
    for file in loop swap; do
        want=100000
        if [[ $file == swap ]]; then want=42; fi
        if actual=$("$wvl" run --target "$target" "$file.rs.wvl") &&
           [[ $actual == "$want" ]]; then
            echo "$target $file passed ($actual)"
        else
            echo "$target $file failed, expected $want, got '$actual'" >&2
            failed=1
        fi
    done
done
exit "$failed"
