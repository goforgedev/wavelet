#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
compiler=$(command -v "${1:?pass the compiler executable}")
shift
if (( $# == 0 )); then
    set -- js ts go beam jvm clr wasm arm64-macos x86_64-linux
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/absent"
base=tests/resources/portable
dispatch_api=(stdlib/resources/pool_protocol.rs.wvl)
pool=stdlib/resources/pool.rs.wvl
source "$base/relay.sh"
# Preserve the actual receipt transitions at the end of each chain.
sed '/^fn main(/,/^}$/s/, held)/, relay32)/' "$base/manual.rs.wvl" >"$work/large.rs.wvl"
for ((i=1; i<=32; i++)); do
    next=relay$((i-1))
    if ((i==1)); then next=held; fi
    echo "fn relay$i(o:Owner,r:Report)->Int needs {State}{inspectState(o,$next)}" >>"$work/large.rs.wvl"
done
sed 's/generation(first) \* 100 + generation(t)/generation(t) * 100 + generation(first)/' \
    "$work/manual-long.rs.wvl" >"$work/invert.rs.wvl"
sed 's/{inspectState(o,two)}/requires {Report_held(r)==0} {inspectState(o,two)}/' \
    "$work/manual-long.rs.wvl" >"$work/guard.rs.wvl"
run() {
    "$compiler" run --target "$target" --entry ManualReference.main \
        "${dispatch_api[0]}" "$pool" "$work/$1.rs.wvl"
}
for target in "$@"; do
    test "$(run manual-long)" = 102
    test "$(run invert)" = 201
    if run guard >"$work/out" 2>&1; then exit 1; fi
    grep -Eiq 'requires|precondition|unreachable|Wavelet[ _]trap' "$work/out" ||
        { cat "$work/out"; exit 1; }
    if [[ $target == js ]]; then
        test "$(run large)" = 102
    else
        if run large >"$work/out" 2>&1; then exit 1; fi
        grep -Eiq 'unsupported|invalid (H19 )?block' "$work/out" ||
            { cat "$work/out"; exit 1; }
    fi
    echo "$target receiver chain, two generations, guard and budget passed"
done
