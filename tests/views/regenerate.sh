#!/usr/bin/env bash
# Bootstrap the actual parser, formatters and printers through all seven
# views. No generated source may be supplied by the previous checkout.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl ;; esac
cd "$(dirname "$0")/../.."
root=$PWD
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
mkdir "$work/src" "$work/stage"
cp -R compiler stdlib "$work/stage/"
cd "$work/stage"
export WVL_STDLIB="$PWD/stdlib"
"$wvl" rebuild -o "$work/baseline"
for part in parser views format convert; do
    mv "compiler/$part" "$work/src/"
done
for d in rs py ml ex lisp law logo; do
    "$work/baseline" convert "$work/src" --to "$d" -o "$work/$d"
    "$work/baseline" format --check "$work/$d"
    "$work/baseline" convert "$work/$d" --to rs -o "$work/back-$d"
    diff -qr "$work/rs" "$work/back-$d"
done
# Every regenerated source tree is identical, so one bootstrap suffices.
cp -R "$work/back-logo/"* compiler/
"$work/baseline" rebuild -o "$work/rebuilt"
cmp "$work/baseline" "$work/rebuilt"
"$work/rebuilt" rebuild -o "$work/again"
cmp "$work/rebuilt" "$work/again"
bash "$root/tests/views/check.sh" "$work/again"
bash "$root/tests/convert/check.sh" "$work/again"
echo 'Seven regenerated trees, identical compiler and 49 conversions passed'
