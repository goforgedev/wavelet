#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/no-reference"
test "$("$wvl" exec EvidenceChecks.main compiler/kernel/{term,infer,replay,reduce}.rs.wvl \
    compiler/types/flow.rs.wvl tests/resources/kernel.rs.wvl)" = 42
test "$("$wvl" prove-spec UnaryProofs.main stdlib/parsing/*.wvl \
    stdlib/lawspec/{reader,portable,finite,finite_reader,solver_smt,solver}.rs.wvl \
    tests/lawspec/{unary,solver_unary}.rs.wvl)" = true
"$wvl" spec prove examples/lawspec/model.rs.wvl > "$tmp/proofs"
grep -F 'stableLevel — proved' "$tmp/proofs"
grep -F 'toggleTwice — proved' "$tmp/proofs"
reject() {
    local expected=$1
    shift
    if "$@" >"$tmp/output" 2>&1; then
        echo "expected rejection for $expected" >&2
        exit 1
    fi
    grep -Fq "$expected" "$tmp/output" || { cat "$tmp/output"; exit 1; }
}
probe() {
    printf 'module Probe\nexport main\nfn main() -> Int { %s }\n' "$1" >"$tmp/input.rs.wvl"
}
probe 'let x = linear(42); consume(x)'
test "$("$wvl" run "$tmp/input.rs.wvl")" = 42
"$wvl" web Probe "$tmp/input.rs.wvl" -o "$tmp/one.mjs"
test "$(node --input-type=module -e 'import(process.argv[1]).then(m=>console.log(String(m.main())))' "$tmp/one.mjs")" = 42
for item in 'duplicate linear use|let x = linear(21); consume(x) + consume(x)' \
    'unconsumed linear values|let x = linear(42); 42' \
    'branches consume different linear values|let x = linear(42); if true {consume(x)} else {0}' \
    'short circuit consumes linear value|let x = linear(42); if true || consume(x) == 0 {42} else {1}'; do
    probe "${item#*|}"
    reject "${item%%|*}" "$wvl" run "$tmp/input.rs.wvl"
    reject "${item%%|*}" "$wvl" web Probe "$tmp/input.rs.wvl" -o "$tmp/bad.mjs"
    test ! -e "$tmp/bad.mjs"
done
cat >"$tmp/input.rs.wvl" <<'WVL'
module Probe
export main
fn positive(n: Int) -> Int requires { n > 0 } { n }
fn main() -> Int { positive(0) }
WVL
reject 'requires failed' "$wvl" run "$tmp/input.rs.wvl"
mkdir -p "$tmp/node_modules/wavelet-node"
host="$tmp/node_modules/wavelet-node/host.mjs"
"$wvl" run stdlib/node/host.rs.wvl > "$host"
inputs=(stdlib/node/sql_host.rs.wvl stdlib/node/rows.rs.wvl)
"$wvl" web ScopedRows "${inputs[@]}" tests/resources/sql.rs.wvl -o "$tmp/service.mjs"
test "$(node "$host" "$tmp/service.mjs" --request GET /)" = true
bad_view() {
    printf 'module Bad\nimport SqlRows (RowView,size)\nexport main\n%s\nfn main()->Int {42}\n' "$2" > "$tmp/escape.rs.wvl"
    reject "$1" "$wvl" web Bad "${inputs[@]}" "$tmp/escape.rs.wvl" -o "$tmp/escape.mjs"
    test ! -e "$tmp/escape.mjs"
}
bad_view 'invalid or cyclic signature bad' 'fn bad(rows: RowView)->RowView {rows}'
bad_view 'invalid or cyclic signature Leak_view' 'struct Leak {view: RowView}'
bad_view 'escaping borrow or mutable capture' 'type Ret = fn(Int) -> Int
fn remember(v: RowView, n: Int)->Int {size(v)+n}
fn bad(rows: RowView) -> Ret {remember(rows)}'
bash tests/resources/rows/check.sh "$wvl"
echo 'Kernel, flow, ownership, contracts, solver and SQL checks passed'
