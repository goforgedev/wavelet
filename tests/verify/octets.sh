#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
# The bootstrap reader predates this proof rule. Insert only the
# contract into the real library, then use it as the parser's reader.
awk '{print}
    /^fn at\(src: Bytes, i: Int\)/ {
        print "    proves { if i < 0 || i >= byte_len(src) { result == -1 }"
        print "        else { result == byte_at(src, i) } }"
    }' stdlib/compiler/bytes.rs.wvl > "$tmp/full.rs.wvl"
"$wvl" compile OctetCheck.main "$tmp/full.rs.wvl" stdlib/compiler/tokens.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/octets_receipt.rs.wvl -o "$tmp/check.cjs"
cd "$tmp"
kernel() {
    local got
    got=$(node --stack-size=4000 check.cjs < "$1")
    test "$got" = "$2" || { echo "$1 replayed as $got, expected $2"; exit 1; }
}
kernel full.rs.wvl 42
# Only the byte accessor is needed for the web module.
{
    echo 'module Octets'
    echo 'export at'
    sed -n '/^fn at(/,/^}/p' full.rs.wvl
} > at.rs.wvl
"$wvl" web Octets at.rs.wvl -o checked.mjs
kernel at.rs.wvl 42
refuse() {
    if "$wvl" web Octets "$1" -o refused.mjs >log 2>&1; then
        echo "unexpected acceptance of $1" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq 'unsupported proof fragment' log || { echo "$1"; cat log; exit 1; }
}
reject() {
    sed "$2" at.rs.wvl > "$1.rs.wvl"
    refuse "$1.rs.wvl"
    kernel "$1.rs.wvl" 1
}
reject past 's/i < byte_len/i <= byte_len/'
reject missing 's/if i >= 0 && i/if i/'
reject first 's/if i >= 0/if i > 0/'
reject either 's/if i >= 0 && i/if i >= 0 || i/'
reject index 's/^        byte_at(src, i)$/        byte_at(src, i+1)/'
reject invalid 's/^        -1$/        -2/'
reject zero 's/^        byte_at(src, i)$/        -1/'
reject different 's/byte_at(src, i)/byte_at(src, 0)/g'
reject wrongSize 's/byte_len(src)/byte_len(utf8(""))/g'
reject claim 's/result == -1/result == 0/'
reject equality 's/i >= byte_len/i > byte_len/'
reject valid 's/i < 0 ||/i <= 0 ||/'
reject shadow 's/^    if i >= 0/    let byte_at = wrong; if i >= 0/
    $a\
fn wrong(src:Bytes,i:Int)->Int{0}
'
# A same-name global may be refused earlier by resolution.
cp at.rs.wvl global.rs.wvl
echo 'fn byte_len(src:Bytes)->Int {1}' >>global.rs.wvl
if "$wvl" web Octets global.rs.wvl -o hidden.mjs >log 2>&1; then
    echo 'shadowed operation compiled' >&2; exit 1
fi
test ! -e hidden.mjs
kernel global.rs.wvl 1
mkdir samples
cp at.rs.wvl past.rs.wvl samples/
for view in rs py ex ml lisp law logo; do
    "$wvl" convert samples --to "$view" -o "$view" >log
    "$wvl" web Octets "$view/at.$view.wvl" -o "$view.mjs"
    cmp checked.mjs "$view.mjs"
    refuse "$view/past.$view.wvl"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import { at } from './checked.mjs'
for (const length of [0,1,2,17,256]) {
    const bytes=Uint8Array.from({length}, (_,i)=>i)
    const indices=[-(2n**63n), 2n**63n-1n,
        ...Array.from({length:length+4},(_,i)=>BigInt(i-2))]
    for(const i of indices){
        const expected=i<0n || i>=length ? -1n : BigInt(bytes[Number(i)])
        assert.equal(at(bytes,i),expected)
    }
}
JS
echo 'Checked full Octets reader, three signed regions and all 256 byte values'
