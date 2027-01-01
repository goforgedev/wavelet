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

# Check both the synthetic wrapper and the underlying foreign primitive.
data=stdlib/node/worker_data.rs.wvl
reject_worker() {
    local expected=$1 module=$2 provider=$3 client=$4
    if "$wvl" web "$module" "$provider" "$client" -o "$work/bad.mjs" >"$work/log" 2>&1; then
        echo "Unexpected worker compilation: $module" >&2
        exit 1
    fi
    test ! -e "$work/bad.mjs"
    grep -Fq "$expected" "$work/log" || { cat "$work/log" >&2; exit 1; }
}
for caller in deliver run; do
    sed "/^fn $caller(/s/ needs { TaskData }//" "$base/worker.rs.wvl" >"$work/client.rs.wvl"
    reject_worker 'undeclared effects' Requests "$data" "$work/client.rs.wvl"
done
sed -e 's/read(name/external_0_read(name/' -e 's/ needs { TaskData }//' \
    tests/resources/workers/read.rs.wvl >"$work/primitive.rs.wvl"
reject_worker 'undeclared effects' ReadSource "$data" "$work/primitive.rs.wvl"

# Partial application carries the effect into the function type.
mkdir "$work/callback"
cp "$work/entry.mjs" "$work/callback/"
"$wvl" web RequestCallback "$data" "$base/callback.rs.wvl" -o "$work/callback/task.mjs"
node --input-type=module - "$work/workers.mjs" <<'JS'
import {pathToFileURL} from 'node:url'
import assert from 'node:assert/strict'
const uri = pathToFileURL(process.argv[2])
const {createSource,runWorker} = await import(uri)
const entry = new URL('callback/entry.mjs',uri)
const sources = new Map([['title',createSource('Κείμενο')]])
assert.equal(await runWorker(entry,'title',{sources}),'Κείμενο')
assert.equal(await runWorker(entry,'title'),'missing')
JS
sed '/^fn invokeLookup(/s/ needs { TaskData }//' "$base/callback.rs.wvl" >"$work/client.rs.wvl"
reject_worker 'undeclared effects' RequestCallback "$data" "$work/client.rs.wvl"
sed 's/ needs TaskData$//' "$base/callback.rs.wvl" >"$work/client.rs.wvl"
reject_worker 'expected' RequestCallback "$data" "$work/client.rs.wvl"

for mutation in 's/ needs { TaskData }//' 's/-> Text/-> Int/' 's/Text, Text/Text/' \
    's/read(/other(/' 's/worker-data/host/' 's/WorkerData/Fake/' \
    's/TaskData }/TaskData } fn extra() -> Text/'; do
    sed "$mutation" "$data" >"$work/forged.rs.wvl"
    reject_worker 'invalid WorkerData binding' Requests "$work/forged.rs.wvl" "$base/worker.rs.wvl"
done
for path in 'wavelet-node/./worker-data.mjs' 'wavelet-node//worker-data.mjs' \
    'wavelet-node/bin/../worker-data.mjs' 'WAVELET-NODE/worker-DATA.mjs' \
    'other/../wavelet-node/worker-data.mjs'; do
    sed -e "s|wavelet-node/worker-data.mjs|$path|" -e 's/ needs { TaskData }//' \
        -e 's/WorkerData/Fake/' "$data" >"$work/forged.rs.wvl"
    reject_worker 'invalid WorkerData binding' Requests "$work/forged.rs.wvl" "$base/worker.rs.wvl"
done
echo 'TaskData direct, primitive, indirect, callback and forged foreign controls passed'
