#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
d=tests/targets/wasm_library
"$wvl" format --check "$d"
cp tools/targets/{scalar,isolate}.mjs "$d"/*.mjs "$tmp/"
for op in choose same scale; do
    "$wvl" build --target wasm-lib --entry "Symbols.$op" \
        "$d/scalar.rs.wvl" -o "$tmp/$op.wasm"
done
cat >"$tmp/console.rs.wvl" <<'WVL'
module ConsoleApp
export main, plain
fn plain(x: Int) -> Int {x}
fn main()->Int needs {Console} {let a=print(99);42}
WVL
"$wvl" build --target wasm --entry ConsoleApp.main "$tmp/console.rs.wvl" \
    -o "$tmp/ambient.wasm"
reject() {
    if "$wvl" build --target wasm-lib --entry "$1" "$2" -o "$tmp/no.wasm" \
        >"$tmp/fail" 2>&1; then echo "accepted $1"; exit 1; fi
    test ! -e "$tmp/no.wasm"
    grep -F "$3" "$tmp/fail" || { cat "$tmp/fail"; exit 1; }
}
reject ConsoleApp.main "$tmp/console.rs.wvl" 'exported pure scalar'
reject ConsoleApp.plain "$tmp/console.rs.wvl" 'import-free'
for op in holder key identity; do
    reject Mixed.$op tests/targets/beam_library/mixed.rs.wvl 'exported pure scalar'
done
reject Value.hidden tests/targets/beam_library/value.rs.wvl 'exported pure scalar'
if "$wvl" run --target wasm-lib --entry Symbols.scale "$d/scalar.rs.wvl" \
    >"$tmp/fail" 2>&1; then exit 1; fi
grep -F 'use build --target wasm-lib' "$tmp/fail"
"$wvl" run stdlib/node/workers.rs.wvl >"$tmp/workers.mjs"
"$wvl" exec NodeWorkers.workerSource stdlib/node/workers.rs.wvl >"$tmp/source.mjs"
"$wvl" web DeliveryGate stdlib/resources/delivery_gate.rs.wvl -o "$tmp/gate.mjs"
"$wvl" web WorkerGrants stdlib/resources/worker_grants.rs.wvl -o "$tmp/grants.mjs"
"$wvl" web ResourcePool stdlib/resources/{pool_protocol,pool}.rs.wvl -o "$tmp/pool.mjs"
node "$tmp/test.mjs"
node "$tmp/isolated.mjs"
node "$tmp/isolated.mjs" --probe
for form in py ml ex law lisp logo; do
    "$wvl" convert "$d/scalar.rs.wvl" --to "$form" -o "$tmp/$form"
    "$wvl" build --target wasm-lib --entry Symbols.choose \
        "$tmp/$form/scalar.$form.wvl" -o "$tmp/$form.wasm"
    cmp "$tmp/choose.wasm" "$tmp/$form.wasm"
done
echo 'All seven syntax views emitted identical Wasm library bytes'
