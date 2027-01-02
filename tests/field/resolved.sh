#!/usr/bin/env bash
# Recheck the formatted replay and two-argument structural recursion reports.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/disabled"
# Run autoformat only on scratch copies.
cp -R compiler stdlib tests examples "$tmp/"
cd "$tmp"
export WVL_STDLIB="$tmp/stdlib"
"$wvl" project compiler/lawspec formatted | grep -x 42
cd tests/field
run() {
    "$wvl" spec test "$1" --target js --seed 42 --count 512
}
run two.lawspec | grep -F 'js seed=42 count=512 passed'
sed 's/when Nil then b/when Nil then [1]/' two.lawspec >wrong.lawspec
if run wrong.lawspec >log 2>&1; then exit 1; fi
grep -F 'failed law Empty on the right changes nothing' log
sed 's/joinTo r b/joinTo a b/' two.lawspec >bad.lawspec
if "$wvl" spec check bad.lawspec >log 2>&1; then exit 1; fi
grep -F 'expected the unmodified list tail' log
