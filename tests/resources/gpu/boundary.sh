#!/usr/bin/env bash
# Compile the raw provider separately so a high-level wrapper cannot mask
# aliasing, stale keys or cleanup errors in the host.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
"$wvl" page BrowserAuthority tests/resources/inventory/browser.rs.wvl -o "$work/host.html"
"$wvl" test-page "$work/host.html" --offline --expect "Absent and retired handles passed"
node tests/resources/gpu/boundary.mjs "$work/host.html"
"$wvl" test-page "$work/host.html" --offline --expect "GPU cleanup passed."
