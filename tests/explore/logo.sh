#!/usr/bin/env bash
# Check the existing grammar and turtle example before extending the language.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/none"
cp examples/languages/logo*.rs.wvl stdlib/parsing/grammar{,_source}.rs.wvl "$tmp"
cd "$tmp"
"$wvl" exec LittleLogoChecks.main *.rs.wvl | grep -x 42
