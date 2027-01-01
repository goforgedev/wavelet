#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
# Keep the actual signature and body. Isolate the helper because
# ordinary bootstrap and independent replay use different module scopes.
awk -f tests/verify/scan.awk stdlib/lawspec/dialects.rs.wvl > "$tmp/first.rs.wvl"
"$wvl" compile ScanReceipt.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/scan_receipt.rs.wvl -o "$tmp/check.cjs"
cd "$tmp"
kernel() {
    local got
    got=$(node --stack-size=4000 check.cjs < "$1")
    test "$got" = "$2" || { echo "$1 replayed as $got, expected $2" >&2; exit 1; }
}
"$wvl" web LawDialects first.rs.wvl -o checked.mjs
kernel first.rs.wvl 42
refuse() {
    if "$wvl" web LawDialects "$1" -o bad.mjs >log 2>&1; then
        echo "accepted $1" >&2; exit 1
    fi
    test ! -e bad.mjs
    grep -Fq 'unsupported proof fragment' log || { echo "$1"; cat log; exit 1; }
}
reject() {
    sed "$2" first.rs.wvl > "$1.rs.wvl"
    refuse "$1.rs.wvl"
    kernel "$1.rs.wvl" 1
}
reject negative 's/0 <= i/-1 <= i/'
reject reversed 's/i <= limit/i >= limit/'
reject extent 's/limit <= byte_len(b)/limit <= byte_len(b) + 1/'
reject endpoint 's/i < limit/i <= limit/'
reject eager 's/i < limit \&\&/i < limit ||/'
reject order 's/i < limit \&\& (byte_at(b, i) == 32 || byte_at(b, i) == 9)/(byte_at(b, i) == 32 || byte_at(b, i) == 9) \&\& i < limit/'
reject past 's/byte_at(b, i) == 9/byte_at(b, i + 1) == 9/'
reject foreign 's/byte_at(b, i) == 32/byte_at(utf8(" "), i) == 32/'
reject skip 's/i + 1/i + 2/'
reject loop 's/i + 1/i/'
reject other 's/first(b, i + 1/first(utf8(""), i + 1/'
reject changed 's/i + 1, limit/i + 1, limit + 1/'
reject stop 's/^        i$/        0/'
reject strict 's/result <= limit/result < limit/'
reject lower 's/i <= result/limit <= result/'
reject literal 's/== 9/== 256/'
reject helper 's/first(b, i + 1/wrong(b, i + 1/
    $a\
fn wrong(b: Bytes,i: Int,limit: Int)->Int {0}
'
sed '/^    proves$/,/^    }$/d' first.rs.wvl > ordinary.rs.wvl
"$wvl" web LawDialects ordinary.rs.wvl -o ordinary.mjs
kernel ordinary.rs.wvl 1
# Even a parseable invalid program must not earn a kernel receipt
# by putting one of the primitive names in a parameter slot.
for name in byte_at byte_len; do
    sed "s/limit/$name/g" first.rs.wvl > "$name.rs.wvl"
    if "$wvl" web LawDialects "$name.rs.wvl" -o bad.mjs >log 2>&1; then
        echo "accepted parameter $name" >&2; exit 1
    fi
    test ! -e bad.mjs
    grep -Fq 'expected function' log || { cat log; exit 1; }
    kernel "$name.rs.wvl" 1
done
mkdir src
cp first.rs.wvl endpoint.rs.wvl skip.rs.wvl src/
for view in rs py ml ex logo lisp law; do
    "$wvl" convert src --to "$view" -o "$view" >log
    "$wvl" web LawDialects "$view/first.$view.wvl" -o "$view.mjs"
    cmp checked.mjs "$view.mjs"
    refuse "$view/endpoint.$view.wvl"
    refuse "$view/skip.$view.wvl"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import { first } from './checked.mjs'
let count=0
function run(xs){
    const b=Uint8Array.from(xs)
    for(let i=0;i<=b.length;i++) for(let end=i;end<=b.length;end++){
        let expected=i
        while(expected<end && (b[expected]===9 || b[expected]===32)) expected++
        assert.equal(first(b,BigInt(i),BigInt(end)),BigInt(expected))
        count++
    }
    if(xs.length<4) for(const c of [0,9,32,65,255]) run([...xs,c])
}
run([])
const b=new Uint8Array(128).fill(32)
assert.equal(first(b,0n,128n),128n)
for(const [i,end] of [[-1n,0n],[1n,0n],[0n,129n],[-(2n**63n),128n],[0n,2n**63n-1n]]){
    assert.throws(()=>first(b,i,end),/requires failed/)
}
console.log(count,'bounded byte windows passed')
JS
