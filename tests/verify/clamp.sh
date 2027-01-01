#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile ClampReceipt.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/clamp_receipt.rs.wvl -o "$tmp/replay.cjs"
"$wvl" spec fmt --check tests/verify/clamp.lawspec
"$wvl" spec test tests/verify/clamp.lawspec --engine standalone --count 128 --seed 7331
for unit in clamp projection; do
    "$wvl" spec generate "tests/verify/$unit.lawspec" --target wavelet \
        -o "$tmp/$unit.rs.wvl"
done
cd "$tmp"
# A 2 in each slot means that the kernel checked the actual helper
# application and normalized a concrete instance. A 1 means rejection.
kernel() {
    local got
    got=$({ printf '%s' "$1"; cat "$2"; } | node replay.cjs)
    test "$got" = "$3" || { echo "$2 replayed as $got, expected $3"; exit 1; }
}
for kind in Int32 UInt32 Bool Text; do
    model=projection.rs.wvl
    if [[ $kind == Text ]]; then model=clamp.rs.wvl; fi
    {
        echo "module LawModel"
        echo "export lawSlice_takeList_$kind,lawSlice_dropList_$kind"
        grep "^type List_$kind = " "$model"
        for name in lawCopy_List lawSlice_takeList lawSlice_dropList; do
            sed -n "/^fn ${name}_$kind(/,/^}/p" "$model"
        done
    } > "$kind.rs.wvl"
    "$wvl" web LawModel "$kind.rs.wvl" -o "$kind.mjs"
    kernel "${kind:0:1}" "$kind.rs.wvl" 22
done
# Naming is immaterial. The callee may be declared below its callers.
sed '/^fn lawCopy_/,/^}/d' Int32.rs.wvl > callers.rs.wvl
sed -n '/^fn lawCopy_/,/^}/p' Int32.rs.wvl > helper.rs.wvl
cat callers.rs.wvl helper.rs.wvl | sed 's/lawCopy_List_Int32/another/g' > later.rs.wvl
"$wvl" web LawModel later.rs.wvl -o later.mjs
kernel I later.rs.wvl 22
deny() {
    if "$wvl" web LawModel "$1" -o bad.mjs >log 2>&1; then
        echo "unexpected acceptance of $1" >&2
        exit 1
    fi
    test ! -e bad.mjs
    grep -q 'proof fragment' log || { echo "$1"; cat log; exit 1; }
}
reject() {
    sed "$3" Int32.rs.wvl > "$1.rs.wvl"
    deny "$1.rs.wvl"
    kernel I "$1.rs.wvl" "$2"
}
reject lower 11 's/let n = if count < 0/let n = if count < -1/'
reject upper 11 's/if count > size/if count < size/'
reject swap 11 's/^            size$/            count/'
reject sign 11 's/^        0$/        1/'
reject input 11 's/let size = List_Int32_len(xs)/let size = 1/'
reject below 11 's/^                0$/                1/'
reject over 11 's/count > List_Int32_len(xs)/count < List_Int32_len(xs)/'
reject endpoint 12 's/xs, 0, n,/xs, 0, size,/'
reject bypass 12 's/xs, 0, n,/xs, 0, count,/'
reject origin 12 's/xs, 0, n,/List_Int32_empty(), 0, n,/'
reject backwards 21 's/xs, n, size,/xs, size, n,/'
reject receiver 21 's/xs, n, size, List_Int32_empty()/xs, n, size, xs/'
reject subtraction 21 's/List_Int32_len(xs) - (/List_Int32_len(xs) + (/'
reject step 11 's/i + 1/i + 2/'
reject badcopy 11 's/stop - i/i - stop/'
# Same signature and spelling, no proof, no copy. Neither path may
# trust an otherwise well-typed call to this replacement.
cp callers.rs.wvl fake.rs.wvl
cat >>fake.rs.wvl <<'WVL'
fn lawCopy_List_Int32(xs:List_Int32,i:Int,stop:Int,out:List_Int32)->List_Int32 {
    out
}
WVL
deny fake.rs.wvl
kernel I fake.rs.wvl 11
kernel I callers.rs.wvl 11
# Imported helpers are outside this rule. Ordinary compilation succeeds
# without the callers' claims, using the same imported, valid implementation.
{
    printf 'module Separate\nexport List_Int32,lawCopy_List_Int32\n'
    grep '^type List_Int32 =' Int32.rs.wvl
    cat helper.rs.wvl
} >separate.rs.wvl
{
    printf 'module LawModel\nimport Separate (List_Int32,lawCopy_List_Int32)\n'
    printf 'export lawSlice_takeList_Int32,lawSlice_dropList_Int32\n'
    sed -n '/^fn lawSlice_/,/^}/p' callers.rs.wvl
} >imports.rs.wvl
sed '/^    proves$/,/^    }$/d' imports.rs.wvl > stripped.rs.wvl
"$wvl" web LawModel separate.rs.wvl stripped.rs.wvl -o external.mjs
if "$wvl" web LawModel separate.rs.wvl imports.rs.wvl -o imported.mjs >log 2>&1; then
    echo 'Imported helper unexpectedly supplied a proof' >&2
    exit 1
fi
test ! -e imported.mjs
grep -q 'proof fragment' log || { cat log; exit 1; }
kernel I imports.rs.wvl 11
mkdir samples
cp Int32.rs.wvl fake.rs.wvl endpoint.rs.wvl samples/
for v in rs py ml ex lisp law logo; do
    "$wvl" convert samples --to "$v" -o "$v" >log
    "$wvl" web LawModel "$v/Int32.$v.wvl" -o "$v.mjs"
    cmp "$v.mjs" Int32.mjs
    deny "$v/fake.$v.wvl"
    deny "$v/endpoint.$v.wvl"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
for (const kind of ['Int32','UInt32','Bool','Text']) {
    const m=await import('./'+kind+'.mjs')
    const take=m['lawSlice_takeList_'+kind],drop=m['lawSlice_dropList_'+kind]
    for(let size=0;size<10;size++) {
        const xs=Object.freeze(Array.from({length:size},(_,i)=>
            kind==='Text'?String(i):kind==='Bool'?!!(i%2):BigInt(i)))
        const counts=[-(2n**63n),2n**63n-1n,...Array.from(
            {length:size+3},(_,i)=>BigInt(i-1))]
        for(const count of counts) {
            const split=count<0n?0:count>size?size:Number(count)
            assert.deepEqual(take(count,xs),xs.slice(0,split))
            assert.deepEqual(drop(count,xs),xs.slice(split))
        }
    }
}
JS
echo 'Clamped callers and actual copy proofs checked across four projections'
