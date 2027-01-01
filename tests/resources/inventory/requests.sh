#!/usr/bin/env bash
set -euo pipefail
wvl=$1
tmp=$2
d=tests/resources/inventory
mkdir -p "$tmp/node_modules/wavelet-node"
host="$tmp/node_modules/wavelet-node/host.mjs"
"$wvl" run stdlib/node/host.rs.wvl >"$host"
inputs=()
for part in file http sql; do
    inputs+=("stdlib/node/${part}_host.rs.wvl")
done
for skip in 0 1 2; do
    partial=("${inputs[@]}")
    unset "partial[$skip]"
    if "$wvl" web InventoryRequests "${partial[@]}" "$d/requests.rs.wvl" \
        -o "$tmp/invalid.mjs" >"$tmp/rejection" 2>&1; then
        echo "Compiled without ${inputs[$skip]}" >&2
        exit 1
    fi
    grep -Fq 'unknown module' "$tmp/rejection"
    test ! -e "$tmp/invalid.mjs"
done
"$wvl" web InventoryRequests "${inputs[@]}" "$d/requests.rs.wvl" -o "$tmp/request.mjs"
node "$d/requests.mjs" "$tmp" "$host" "$tmp/request.mjs"
