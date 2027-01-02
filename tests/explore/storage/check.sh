#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$work/disabled
src=lessons/explore
browser=$src/browser
spec=$src/specifications/storage
draft=$browser/draft.py.wvl
json=(stdlib/encoding/{byte_view,json_stream,json_object,json_write}.rs.wvl)
"$wvl" format --check "$browser" "$spec.py.wvl"
for unit in "$spec.py.lawspec" "$spec-replay.py.lawspec"; do
    "$wvl" spec fmt --check "$unit"
done
"$wvl" web ExploreStorage "$src/course.rs.wvl" "$browser"/*.wvl \
    "${json[@]}" -o "$work/storage.mjs"
cp "$browser/raw-storage.mjs" "$work/"
node tests/explore/storage/browser.cjs "$work"

args=(--bindings "$spec.py.wvl" --seed 42)
for f in "${json[@]}"; do args+=(--bindings "$f"); done
trial() {
    "$wvl" spec test "$1" "${args[@]}" --bindings "$2" \
        --engine standalone --count 128
}
reject() {
    if trial "$1" "$work/mutant.py.wvl" >"$work/log" 2>&1; then
        echo "Accepted corrupted draft" >&2
        exit 1
    fi
    cat "$work/log"
    grep -Fq "failed law $2" "$work/log"
}
sed 's/quote(Draft_code(draft))/quote("fixed")/' "$draft" >"$work/mutant.py.wvl"
trial "$spec.py.lawspec" "$draft"
"$wvl" spec test "$spec.py.lawspec" "${args[@]}" --bindings "$draft" \
    --target browser --count 64
reject "$spec.py.lawspec" "Opening a saved lesson restores the exact code"
trial "$spec-replay.py.lawspec" "$draft"
reject "$spec-replay.py.lawspec" "A deliberately blank Flower draft stays blank"

# Simulate the old unconditional overwrite. The failure must come from the
# stale-save law, not from malformed code or a type error.
sed 's/return current == base or next == current/return True/' "$draft" >"$work/mutant.py.wvl"
reject "$spec.py.lawspec" "A stale page cannot replace another edit"
