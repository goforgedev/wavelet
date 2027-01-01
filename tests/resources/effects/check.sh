#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
base=tests/resources/effects
"$wvl" format --check "$base"
node "$base/local.mjs" "$wvl" "$work"

mkdir -p "$work/node_modules/wavelet-node"
"$wvl" run stdlib/node/workers.rs.wvl >"$work/workers.mjs"
"$wvl" exec NodeWorkers.workerEntry stdlib/node/workers.rs.wvl >"$work/entry.mjs"
"$wvl" exec NodeWorkers.workerSource stdlib/node/workers.rs.wvl \
    >"$work/node_modules/wavelet-node/worker-data.mjs"
"$wvl" web DeliveryGate stdlib/resources/delivery_gate.rs.wvl -o "$work/gate.mjs"
"$wvl" web ResourcePool stdlib/resources/pool{_protocol,}.rs.wvl -o "$work/pool.mjs"
"$wvl" web WorkerGrants stdlib/resources/worker_grants.rs.wvl -o "$work/grants.mjs"
if "$wvl" web Requests "$base/worker.rs.wvl" -o "$work/invalid.mjs" >"$work/log" 2>&1; then
    echo 'Worker compiled without foreign input' >&2
    exit 1
fi
grep -Fq 'unknown module' "$work/log" || { cat "$work/log"; exit 1; }
test ! -e "$work/invalid.mjs"
"$wvl" web Requests stdlib/node/worker_data.rs.wvl "$base/worker.rs.wvl" -o "$work/task.mjs"
node "$base/worker.mjs" "$work/workers.mjs"
