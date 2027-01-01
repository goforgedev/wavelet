#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB=$PWD/stdlib
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
export WVL_REFERENCE=$out/disabled
mkdir -p "$out/node_modules/wavelet-node"
host="$out/node_modules/wavelet-node/host.mjs"
"$wvl" format --check tests/node/methods.rs.wvl stdlib/node
"$wvl" run stdlib/node/host.rs.wvl > "$host"
"$wvl" web RequestChecks stdlib/node/http_host.rs.wvl \
    tests/node/methods.rs.wvl -o "$out/service.mjs"
node tests/node/methods.mjs "$host" "$out/service.mjs"
