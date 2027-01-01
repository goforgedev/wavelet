#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled" WVL_STDLIB="$PWD/stdlib"
p=stdlib/resources
"$wvl" web Duration stdlib/time/duration.rs.wvl -o "$work/duration.mjs"
"$wvl" web DurationText stdlib/text/strconv.rs.wvl \
    stdlib/time/{duration,duration_text}.rs.wvl -o "$work/text.mjs"
"$wvl" web ResourcePool "$p/pool_protocol.rs.wvl" "$p/pool.rs.wvl" -o "$work/pool.mjs"
"$wvl" web DeliveryGate "$p/delivery_gate.rs.wvl" -o "$work/gate.mjs"
"$wvl" web WorkerGrants "$p/worker_grants.rs.wvl" -o "$work/grants.mjs"
"$wvl" run stdlib/node/workers.rs.wvl >"$work/workers.mjs"
node tests/library/time/worker.mjs "$work"
