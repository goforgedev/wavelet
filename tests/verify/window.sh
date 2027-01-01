#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
src=compiler/interfaces/literals.rs.wvl
grep -Fq 'cat(decode_utf8(escapeWindow(src, i)), " ")' "$src"
{
    awk -f tests/verify/ascii.awk "$src" |
        sed 's/^export asciiEnd$/export asciiEnd, escapeWindow/'
    awk -f tests/verify/window.awk "$src"
} > "$tmp/window.rs.wvl"
"$wvl" compile WindowReceipt.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/window_receipt.rs.wvl -o "$tmp/check.cjs"
cp tests/verify/literal_probe.rs.wvl "$tmp/"
cd "$tmp"
"$wvl" web LiteralProbe literal_probe.rs.wvl -o literals.mjs
"$wvl" web InterfaceLiterals window.rs.wvl -o window.mjs
kernel() {
    local got
    got=$({ printf %s "${3:-W}"; cat "$1"; } | node --stack-size=4000 check.cjs)
    test "$got" = "$2" || { echo "$1 replayed as $got, expected $2" >&2; exit 1; }
}
kernel window.rs.wvl 42 T
refuse() {
    if "$wvl" web InterfaceLiterals "$1" -o bad.mjs >log 2>&1; then
        echo "accepted $1" >&2; exit 1
    fi
    test ! -e bad.mjs
    grep -Fq 'unsupported proof fragment' log || { echo "$1"; cat log; exit 1; }
}
reject() {
    sed "$2" window.rs.wvl > "$1.rs.wvl"
    refuse "$1.rs.wvl"
    kernel "$1.rs.wvl" 1
}
reject missing 's/ \&\& i <= 9223372036854775807 - 10//'
reject reserve 's/9223372036854775807 - 10/9223372036854775807 - 9/'
reject grow 's/i + 10/i + 11/'
reject negative 's/i + 10/i + (-1)/'
reject start 's/0 <= i \&\& i <= byte_len(src)/-1 <= i \&\& i <= byte_len(src)/'
reject extent 's/i <= byte_len(src) \&\& i <=/i <= byte_len(src) + 1 \&\& i <=/'
reject width 's/byte_len(result) <= 10/byte_len(result) <= 9/'
reject suffix 's/byte_len(src) - i/byte_len(src) - i - 1/'
reject wrong 's/byte_slice(src, i, end)/byte_slice(src, 0, end)/'
reject longer 's/byte_slice(src, i, end)/byte_slice(src, i, end + 1)/'
reject other 's/byte_slice(src, i, end)/byte_slice(utf8(""), i, end)/'
reject callstart 's/asciiEnd(src, i, i + 10)/asciiEnd(src, 0, i + 10)/'
reject noscan '/^fn asciiEnd(/,/^}/ {
    /^    proves$/,/^    }$/d
}'
reject past 's/i >= byte_len(src) || //'
reject unchecked 's/i + 1, limit/i + 2, limit/'
reject large 's/10/65/g'
for k in 0 1 64; do
    sed "s/10/$k/g" window.rs.wvl > "width$k.rs.wvl"
    "$wvl" web InterfaceLiterals "width$k.rs.wvl" -o "width$k.mjs"
    kernel "width$k.rs.wvl" 42
done
# Isolate the signed endpoint expression to reach the integer boundary
# without creating a fictitious oversized buffer.
guard=$(sed -n 's/^.*\&\& \(i <= 9223372036854775807 - 10\)$/\1/p' window.rs.wvl)
expr=$(sed -n 's/^.*asciiEnd(src, i, \(i + 10\));$/\1/p' missing.rs.wvl)
test -n "$guard" && test -n "$expr"
{
    echo 'module Cursor'
    echo 'export checked, raw'
    echo "fn checked(i:Int)->Int requires {0<=i && $guard} {$expr}"
    echo "fn raw(i:Int)->Int {$expr}"
} > cursor.rs.wvl
"$wvl" web Cursor cursor.rs.wvl -o cursor.mjs
mkdir src
cp window.rs.wvl missing.rs.wvl noscan.rs.wvl src/
for view in rs py ml ex logo lisp law; do
    "$wvl" convert src --to "$view" -o "$view" >log
    "$wvl" web InterfaceLiterals "$view/window.$view.wvl" -o "$view.mjs"
    cmp window.mjs "$view.mjs"
    refuse "$view/missing.$view.wvl"
    refuse "$view/noscan.$view.wvl"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import { checked, raw } from './cursor.mjs'
import { textValue, character, byteValue } from './literals.mjs'
import { escapeWindow } from './window.mjs'
import { escapeWindow as empty } from './width0.mjs'
import { escapeWindow as single } from './width1.mjs'
import { escapeWindow as wide } from './width64.mjs'
const max=2n**63n-1n
assert.equal(checked(max-10n),max)
assert.equal(raw(max-10n),max)
for(let i=max-9n;i<=max;i++){
    assert.throws(()=>checked(i),/requires failed/)
    assert.throws(()=>raw(i),/Int overflow/)
}
assert.equal(textValue(),'\nπAβ🐢\t"\\"0123456789\r')
assert.equal(character(),946n)
assert.deepEqual(byteValue(),Uint8Array.of(0,65,255,10))
let cases=0
for(let len=0;len<=24;len++) for(let split=0;split<=len;split++){
    const b=Uint8Array.from({length:len},(_,i)=>i===split ? 128 : 32+i)
    for(let i=0;i<=len;i++) for(const [size,fn] of [[10,escapeWindow],[0,empty],[1,single],[64,wide]]){
        const end=Math.min(len,i+size,split>=i?split:len)
        assert.deepEqual(fn(b,BigInt(i)),b.slice(i,end))
        cases++
    }
}
for(const i of [-1n,1n,max]) assert.throws(()=>escapeWindow(new Uint8Array(),i),/requires failed/)
console.log(cases,'escape windows passed, signed limit and missing-guard overflow checked')
JS
