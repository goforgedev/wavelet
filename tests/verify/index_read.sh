#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile ReadReceipt.main stdlib/compiler/bytes.rs.wvl compiler/parser/*.rs.wvl \
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/read_receipt.rs.wvl -o "$tmp/replay.cjs"
cp tests/verify/index_read.rs.wvl "$tmp/base.rs.wvl"
cd "$tmp"
kernel() {
    local actual
    actual=$(node replay.cjs < "$1")
    test "$actual" = "$2" || { echo "$1 replayed $actual, expected $2" >&2; exit 1; }
}
reject() {
    if "$wvl" web ReadIndex "$1" -o refused.mjs >log 2>&1; then
        echo "unexpected acceptance of $1" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq "$3" log || { echo "$1"; cat log; exit 1; }
    kernel "$1" "$2"
}
for type in Text Int Char Bool UInt; do
    sed "s/Text/$type/g" base.rs.wvl > "$type.rs.wvl"
    kernel "$type.rs.wvl" 22
    if test "$type" = UInt; then
        sed 's/^    at,/    main, at,/' UInt.rs.wvl > entry.rs.wvl
        cat >>entry.rs.wvl <<'WVL'
fn main()->Int {
    let x=to_uint(9223372036854775807);
    let y=to_uint(0);
    let xs=Items_push(Items_push(Items_empty(),x),y);
    if at(xs,0)==x && at(xs,1)==y && installed(1,x,xs)==x
        && at(xs,1)==y {42} else {0}
}
WVL
        test "$("$wvl" run entry.rs.wvl)" = 42
    else
        "$wvl" web ReadIndex "$type.rs.wvl" -o "$type.mjs"
    fi
done
# A second same-typed parameter is permitted. The bound receiver and
# index in the proof and in the body still have to be the same bindings.
sed 's/xs: Items/ys: Items, xs: Items/g;s/result == Items_get(xs, i)/Items_get(xs, i) == result/;s/result == x/x == result/' base.rs.wvl > reversed.rs.wvl
"$wvl" web ReadIndex reversed.rs.wvl -o reversed.mjs
kernel reversed.rs.wvl 22
wrong='vector read must use the guarded input and index'
bad='unsupported proof fragment'
sed 's/Items_len(xs)/Items_len(ys)/g' reversed.rs.wvl > receiver.rs.wvl
reject receiver.rs.wvl 11 "$wrong"
sed 's/Items_get(xs, i) == result/Items_get(ys, i) == result/' reversed.rs.wvl > claim.rs.wvl
reject claim.rs.wvl 12 "$wrong"
sed 's/^    Items_get(xs, i)$/    Items_get(xs, i+1)/' base.rs.wvl > shifted.rs.wvl
reject shifted.rs.wvl 12 "$wrong"
sed 's/Items_set(xs, i, x)/Items_set(xs, i+1, x)/' base.rs.wvl > stale.rs.wvl
reject stale.rs.wvl 21 'vector replacement proof failed'
sed 's/Items_set(xs, i, x), i)/Items_set(xs, i, x), i+1)/' base.rs.wvl > advanced.rs.wvl
reject advanced.rs.wvl 21 "$wrong"
sed 's/i < Items_len(xs)/i <= Items_len(xs)/' base.rs.wvl > past.rs.wvl
reject past.rs.wvl 12 "$bad"
sed 's/0 <= i \&\& //' base.rs.wvl > low.rs.wvl
reject low.rs.wvl 12 "$bad"
sed 's/Items_len(xs) > i \&\& //' base.rs.wvl > high.rs.wvl
reject high.rs.wvl 21 "$bad"
sed 's/0 <= i/false \&\& 0 <= i/' base.rs.wvl > vacuous.rs.wvl
reject vacuous.rs.wvl 12 "$bad"
sed 's/i: Int/j: Int, i: Int/g;s/Items_get(xs, i)/Items_get(xs, j)/g' Int.rs.wvl > outside.rs.wvl
reject outside.rs.wvl 12 "$wrong"
sed 's/i: Int/j: Int, i: Int/g;s/0 <= i/0 <= j/' Int.rs.wvl > mixed.rs.wvl
reject mixed.rs.wvl 12 "$bad"
sed 's/x: Text/y: Text, x: Text/g;s/Items_set(xs, i, x)/Items_set(xs, i, y)/' base.rs.wvl > changed.rs.wvl
reject changed.rs.wvl 21 'vector replacement proof failed'
# Use a callable shadow so the ordinary typechecker reaches the proof.
sed 's/x: Text/x: Text, Items_get: ReaderFn/;s/type Items = Vec<Text>/type Items = Vec<Text>\
type ReaderFn = fn(Items, Int) -> Text/' base.rs.wvl > shadow.rs.wvl
reject shadow.rs.wvl 11 "$bad"
sed 's/0 <= i \&\& i < Items_len(xs)/0 <= j \&\& j < Items_len(xs)/' base.rs.wvl > unknown.rs.wvl
if "$wvl" web ReadIndex unknown.rs.wvl -o refused.mjs >log 2>&1; then exit 1; fi
test ! -e refused.mjs
grep -Fq 'unknown' log || { cat log; exit 1; }
kernel unknown.rs.wvl 12
# Match the generated declaration and arity, even if an unrelated
# helper has a plausible name, signature and body.
sed 's/^    Items_get(xs, i)$/    Items_get(xs, i, i)/' base.rs.wvl > extra.rs.wvl
reject extra.rs.wvl 12 'too many arguments'
sed 's/Items_set(xs, i, x)/Items_set(xs, i)/' base.rs.wvl > short.rs.wvl
reject short.rs.wvl 21 'expected ReadIndex.Items'
sed 's/0 <= i \&\& i < Items_len(xs)/0 <= i \&\& i < Items_len(xs, i)/' base.rs.wvl > arity.rs.wvl
reject arity.rs.wvl 12 'too many arguments'
sed 's/Items_get(xs, i)/Items_getMore(xs, i)/g' base.rs.wvl > name.rs.wvl
echo 'fn Items_getMore(xs:Items,i:Int)->Text {Items_get(xs,i)}' >>name.rs.wvl
reject name.rs.wvl 12 "$wrong"
sed 's/Items_set(xs, i, x)/Items_setMore(xs, i, x)/' base.rs.wvl > setter.rs.wvl
echo 'fn Items_setMore(xs:Items,i:Int,x:Text)->Items {xs}' >>setter.rs.wvl
reject setter.rs.wvl 21 "$wrong"
cp base.rs.wvl duplicate.rs.wvl
echo 'fn Items_get(xs:Items,i:Int)->Text {"unrelated"}' >>duplicate.rs.wvl
reject duplicate.rs.wvl 11 'duplicate'
sed '/^export$/i\
import Spoof(Items_get)
' base.rs.wvl > imported.rs.wvl
printf 'module Spoof\nexport Items_get\nfn Items_get(xs:Text,i:Int)->Text {xs}\n' > spoof.rs.wvl
if "$wvl" web ReadIndex imported.rs.wvl spoof.rs.wvl -o refused.mjs >log 2>&1; then exit 1; fi
test ! -e refused.mjs
grep -Fq 'ambiguous' log || { cat log; exit 1; }
kernel imported.rs.wvl 11
mkdir samples
cp base.rs.wvl shifted.rs.wvl samples/
for view in rs py ml ex lisp law logo; do
    "$wvl" convert samples --to "$view" -o "$view" >log
    "$wvl" web ReadIndex "$view/base.$view.wvl" -o "$view.mjs"
    cmp Text.mjs "$view.mjs"
    if "$wvl" web ReadIndex "$view/shifted.$view.wvl" -o refused.mjs >log 2>&1; then exit 1; fi
    grep -Fq "$wrong" log || { cat log; exit 1; }
    test ! -e refused.mjs
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
const cases={Text:['שלום','🦭'],Int:[-(2n**63n),2n**63n-1n],
             Char:['🦭','Ω'],Bool:[true,false]}
for (const [kind,[a,b]] of Object.entries(cases)) {
    const {at,installed}=await import('./'+kind+'.mjs')
    for(const n of [0,1,2,4096]) {
        const xs=Array(n).fill(a)
        for (const i of [-(2n**63n),-1n,BigInt(n),2n**63n-1n]) {
            assert.throws(()=>at(xs,i),/requires failed/)
            assert.throws(()=>installed(i,b,xs),/requires failed/)
        }
        if (n) for (const i of [0n,BigInt(n>>1),BigInt(n-1)]) {
            assert.equal(at(xs,i),a)
            assert.equal(installed(i,b,xs),b)
            assert.equal(at(xs,i),a)
        }
    }
}
JS
echo 'Guarded scalar reads and immediate read-back checked with scoped indices'
