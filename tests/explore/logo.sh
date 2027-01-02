#!/usr/bin/env bash
# Retain the original grammar and compare the classroom runtime separately.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
root=$PWD
export WVL_STDLIB="$root/stdlib" WVL_REFERENCE="$tmp/none"
cp examples/languages/logo*.rs.wvl stdlib/parsing/grammar{,_source}.rs.wvl "$tmp"
cd "$tmp"
"$wvl" exec LittleLogoChecks.main *.rs.wvl | grep -x 42

cd "$root"
runtime=(stdlib/languages/{logo,turtle,logo_api}.rs.wvl)
"$wvl" format --check "${runtime[@]}"
"$wvl" web LogoAPI stdlib/browser/browser.rs.wvl \
    stdlib/parsing/grammar{,_source}.rs.wvl "${runtime[@]}" -o "$tmp/logo.mjs"
node tests/explore/logo/compare.mjs "$tmp/logo.mjs"
