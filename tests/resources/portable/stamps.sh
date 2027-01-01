#!/usr/bin/env bash
set -euo pipefail
compiler=$(command -v "${1:?pass the compiler executable}")
shift
if (( $# == 0 )); then
    set -- js ts go beam jvm clr wasm arm64-macos x86_64-linux
fi
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
lib=stdlib/resources/stamps.rs.wvl
src=tests/resources/portable/composite.rs.wvl
"$compiler" format --check "$lib" "$src"
# Adjacent keys straddling the first pool boundary collide with a wrong
# stride. Keep the maximum-address check independent of the mutation.
sed 's/2147483648 +/2147483647 +/' "$lib" > "$work/collision.rs.wvl"
sed 's/4611686018427387903/4611686016279904256/' "$src" > "$work/wrong.rs.wvl"
sed 's/Key(1, 0)/Key(-1, 0)/' "$src" > "$work/negative.rs.wvl"
sed 's/Key(0, 2147483647)/Key(0, 2147483648)/' "$src" > "$work/tooBig.rs.wvl"
run() {
    "$compiler" run --target "$target" --entry StampHistory.main "$@"
}
for target in "$@"; do
    test "$(run "$lib" "$src")" = 42
    test "$(run "$work/collision.rs.wvl" "$work/wrong.rs.wvl")" = 43
    for bad in negative tooBig; do
        if run "$lib" "$work/$bad.rs.wvl" >"$work/reject" 2>&1; then
            echo "$target admitted an invalid pool key"
            exit 1
        fi
        grep -Eiq 'requires|precondition|unreachable|Wavelet[ _]trap' "$work/reject" ||
            { cat "$work/reject"; exit 1; }
    done
    echo "$target checked composite keys, snapshots, collisions and bounds"
done
