#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
base=tests/resources/page
export WVL_STDLIB="$PWD/stdlib"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
"$wvl" format --check "$base"
"$wvl" page PageLifecycle "$base/lifecycle.rs.wvl" -o "$work/page.html"
node "$base/observe.mjs" "$work/page.html"
"$wvl" test-page "$work/page.html" --offline --expect "Page lifetimes passed."
