#!/usr/bin/env bash
# Run on a fixed source snapshot of the Atlas Wavelet application.
set -euo pipefail
wvl=${1:?Pass an installed compiler}
atlas=${2:?Pass a snapshot of the Atlas wavelet directory}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
buildClassic() {
    if test -f "$atlas/parity/map/legacy.mjs"; then
        "$wvl" project "$1" classic --out "$2" --dependency "legacy-camera=$(cd "$atlas" && pwd)/parity/map/legacy.mjs"
    else
        "$wvl" project "$1" classic --out "$2"
    fi
    test -s "$2/classic.html"
}
for view in rs logo py ml ex lisp law; do
    "$wvl" convert "$atlas" --to "$view" -o "$work/$view"
    if test "$view" = rs; then
        buildClassic "$work/rs" "$work/reference"
    else
        "$wvl" convert "$work/$view" --to rs -o "$work/back-$view"
        diff -qr "$work/rs" "$work/back-$view"
        buildClassic "$work/$view" "$work/site-$view"
        cmp "$work/reference/classic.html" "$work/site-$view/classic.html"
    fi
done
