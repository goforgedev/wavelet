#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
base=tests/resources/rows
inputs=(stdlib/node/{sql_host,rows}.rs.wvl)
"$wvl" format --check "${inputs[@]}" "$base"
mkdir -p "$work/node_modules/wavelet-node"
host="$work/node_modules/wavelet-node/host.mjs"
"$wvl" run stdlib/node/host.rs.wvl >"$host"
"$wvl" web RowLifecycle "${inputs[@]}" "$base/service.rs.wvl" -o "$work/service.mjs"
node "$base/live.mjs" "$work" "$host" "$work/service.mjs"

# Omit each release separately. Even if both exits claim success the next
# capacity probe must detect the leak on the same request.
for exit in finish discard; do
    if [[ $exit == finish ]]; then
        sed 's/releaseRows(Ticket_handle(consume(owner)))/Ticket_handle(consume(owner)) > 0/' \
            "${inputs[1]}" >"$work/mutant.rs.wvl"
    else
        sed 's/releaseRows(invoke(owner, RedeemRows()))/invoke(owner, RedeemRows()) > 0/' \
            "${inputs[1]}" >"$work/mutant.rs.wvl"
    fi
    "$wvl" web RowLifecycle "${inputs[0]}" "$work/mutant.rs.wvl" "$base/service.rs.wvl" \
        -o "$work/$exit.mjs"
    test "$(node "$host" "$work/$exit.mjs" --db "demo=$work/data.sqlite" --request GET /)" = false
done

reject() {
    cat >"$work/bad.rs.wvl" <<WVL
module RejectRows
import SqlRows (RowView,RowOwner,size,finishRows,discardRows)
export bad
$2
WVL
    if "$wvl" web RejectRows "${inputs[@]}" "$work/bad.rs.wvl" -o "$work/bad.mjs" \
        >"$work/log" 2>&1; then
        echo "accepted $2" >&2
        exit 1
    fi
    grep -Fq "$1" "$work/log" || { cat "$work/log"; exit 1; }
    test ! -e "$work/bad.mjs"
}
reject 'duplicate linear use' 'fn bad(owner:RowOwner)->Bool needs {State} {
    let done = discardRows(owner);
    discardRows(owner)
}'
reject 'duplicate linear use' 'fn show(v:RowView)->Text { "ok" }
fn bad(owner:RowOwner)->Text needs {State} {
    let done = discardRows(owner);
    finishRows(owner,show,"bad")
}'
reject 'unconsumed linear values' 'fn bad(owner:RowOwner)->Bool {true}'
reject 'branches consume different linear values' \
    'fn bad(owner:RowOwner,b:Bool)->Bool needs {State} {
        if b {discardRows(owner)} else {false}
    }'
reject 'undeclared effects' 'fn bad(owner:RowOwner)->Bool {discardRows(owner)}'
reject 'unknown value' 'fn bad(owner:RowOwner)->Int {invoke(owner,RedeemRows())}'
reject 'borrowed, mutable or linear field' 'struct Saved { x: RowOwner }
fn bad()->Bool {true}'
reject 'invalid or cyclic signature bad' 'fn bad(v:RowView)->RowView {v}'
reject 'escaping borrow or mutable capture' 'type Later = fn(Int) -> Int
fn remembered(v:RowView,i:Int)->Int{size(v)+i}
fn bad(v:RowView)-> Later {bind(remembered,v)}'
echo 'Both missing-release controls and nine SQL ownership rejections passed.'
