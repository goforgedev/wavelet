#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
kernelInputs=(stdlib/compiler/bytes.rs.wvl compiler/parser/*.rs.wvl
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl
    tests/verify/distinct_receipt.rs.wvl)
"$wvl" compile DistinctReceipt.main "${kernelInputs[@]}" -o "$tmp/Distinct.cjs"
"$wvl" compile DistinctReceipt.scalar "${kernelInputs[@]}" -o "$tmp/ReadOther.cjs"
cp tests/verify/vector_distinct.rs.wvl "$tmp/input.rs.wvl"
cp tests/verify/other_index.rs.wvl "$tmp/scalar.rs.wvl"
module=Distinct
cd "$tmp"
# The kernel returns one digit per declaration. 2 means certified and
# replayed, 1 rejected, 0 is an unexpected trust or evidence outcome.
kernel() {
    local actual
    actual=$(node "$module.cjs" < "$1")
    test "$actual" = "$2" || { echo "$1 kernel $actual, expected $2" >&2; exit 1; }
}
reject() {
    if "$wvl" web "$module" "$1" -o refused.mjs >log 2>&1; then
        echo "accepted $1" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq "$3" log || { echo "$1"; cat log; exit 1; }
    kernel "$1" "$2"
}
for type in Text Bool Char Int UInt; do
    sed "s/Text/$type/g" input.rs.wvl > "$type.rs.wvl"
    if test "$type" = UInt; then
        sed 's/^    before,/    main, before,/' UInt.rs.wvl > entry.rs.wvl
        cat >>entry.rs.wvl <<'WVL'
fn main()->Int{
    let n=to_uint(9223372036854775807);
    let z=to_uint(0);
    let xs=Items_push(Items_push(Items_empty(),n),z);
    let a=before(xs,0,1,n);
    let b=after(1,z,xs,0);
    if Items_get(a,0)==n && Items_get(a,1)==n
        && Items_get(b,0)==z && Items_get(b,1)==z
        && Items_get(xs,0)==n && Items_get(xs,1)==z {42} else {0}
}
WVL
        test "$("$wvl" run entry.rs.wvl)" = 42
    else
        "$wvl" web Distinct "$type.rs.wvl" -o "$type.mjs"
    fi
    kernel "$type.rs.wvl" 22
done
different='vector proof needs distinct guarded positions'
unsupported='unsupported proof fragment'
sed 's/Items_set(xs, j, x)/Items_set(xs, i, x)/' input.rs.wvl > left.rs.wvl
reject left.rs.wvl 12 "$different"
sed 's/Items_set(xs, i, x)/Items_set(xs, j, x)/' input.rs.wvl > right.rs.wvl
reject right.rs.wvl 21 "$different"
sed 's/Items_get(result, j)/Items_get(result, i)/' input.rs.wvl > cross.rs.wvl
reject cross.rs.wvl 21 "$different"
sed 's/Items_get(xs, i)/Items_get(xs, j)/' input.rs.wvl > source.rs.wvl
reject source.rs.wvl 12 "$different"
sed 's/Items_len(result) == Items_len(xs)/& + 1/' input.rs.wvl > length.rs.wvl
reject length.rs.wvl 11 "$different"
sed 's/i < j/i <= j/' input.rs.wvl > equal.rs.wvl
reject equal.rs.wvl 11 "$unsupported"
sed 's/j < Items_len/j <= Items_len/' input.rs.wvl > bound.rs.wvl
reject bound.rs.wvl 11 "$unsupported"
sed 's/i >= 0/i >= -1/' input.rs.wvl > lower.rs.wvl
reject lower.rs.wvl 11 "$unsupported"
sed 's/i < j \&\& j </i < i \&\& i </' input.rs.wvl > empty.rs.wvl
reject empty.rs.wvl 11 "$unsupported"
sed 's/i < j/j < i/' input.rs.wvl > reversed.rs.wvl
reject reversed.rs.wvl 11 "$unsupported"
sed 's/xs: Items/ys: Items, xs: Items/;s/Items_set(xs/Items_set(ys/' input.rs.wvl > other.rs.wvl
reject other.rs.wvl 11 "$different"
sed 's/Items_set(xs, j, x)/Items_set(xs, j, ignore(x))/' input.rs.wvl > helper.rs.wvl
echo 'fn ignore(x:Text)->Text {x}' >>helper.rs.wvl
reject helper.rs.wvl 12 "$different"
# A focused proof uses the write index as a length parameter. It must
# never leak either index as a payload in this fragment, even for Int.
sed 's/Items_set(xs, j, x)/Items_set(xs, j, i)/' Int.rs.wvl > leak.rs.wvl
reject leak.rs.wvl 12 "$different"
module=ReadOther
for type in Text Bool Char Int UInt; do
    sed "s/Text/$type/g" scalar.rs.wvl > "scalar-$type.rs.wvl"
    kernel "scalar-$type.rs.wvl" 22
    if test "$type" = UInt; then
        sed 's/^    before,/    main, before,/' scalar-UInt.rs.wvl > entry-scalar.rs.wvl
        cat >>entry-scalar.rs.wvl <<'WVL'
fn main()->Int {
    let n=to_uint(9223372036854775807);
    let z=to_uint(0);
    let xs=Items_push(Items_push(Items_empty(),n),z);
    if before(xs,0,1,z)==n && after(1,n,xs,0)==z && after(0,z,xs,1)==n
        && Items_get(xs,0)==n && Items_get(xs,1)==z {42} else {0}
}
WVL
        test "$("$wvl" run entry-scalar.rs.wvl)" = 42
    else
        "$wvl" web ReadOther "scalar-$type.rs.wvl" -o "scalar-$type.mjs"
    fi
done
sed 's/Items_set(xs, j, x)/Items_set(xs, i, x)/' scalar.rs.wvl > touched.rs.wvl
reject touched.rs.wvl 12 "$different"
sed 's/Items_set(xs, i, x), j/Items_set(xs, i, x), i/' scalar.rs.wvl > observed.rs.wvl
reject observed.rs.wvl 21 "$different"
sed 's/Items_get(xs, j) == result/Items_get(xs, i) == result/' scalar.rs.wvl > wrong-source.rs.wvl
reject wrong-source.rs.wvl 21 "$different"
sed 's/ \&\& i != j//' scalar.rs.wvl > overlapping.rs.wvl
reject overlapping.rs.wvl 21 "$unsupported"
sed 's/0 <= j \&\& //' scalar.rs.wvl > underflow.rs.wvl
reject underflow.rs.wvl 21 "$unsupported"
sed 's/xs: Items/ys: Items, xs: Items/g;s/Items_set(xs/Items_set(ys/g' scalar.rs.wvl > changed-vector.rs.wvl
reject changed-vector.rs.wvl 11 "$different"
sed 's/Items_set(xs, j, x)/Items_set(xs, j, j)/' scalar-Int.rs.wvl > invalid-payload.rs.wvl
reject invalid-payload.rs.wvl 12 "$different"
sed 's/Items_set(xs, j, x)/Items_set(xs, j, unread(x))/' scalar.rs.wvl > wrong-value.rs.wvl
echo 'fn unread(x:Text)->Text {x}' >>wrong-value.rs.wvl
reject wrong-value.rs.wvl 12 "$different"
mkdir samples
cp input.rs.wvl left.rs.wvl scalar.rs.wvl touched.rs.wvl samples/
for view in rs py ex ml lisp law logo; do
    "$wvl" convert samples --to "$view" -o "$view" >log
    "$wvl" web Distinct "$view/input.$view.wvl" -o "$view.mjs"
    cmp Text.mjs "$view.mjs"
    "$wvl" web ReadOther "$view/scalar.$view.wvl" -o "scalar-$view.mjs"
    cmp scalar-Text.mjs "scalar-$view.mjs"
    if "$wvl" web ReadOther "$view/touched.$view.wvl" -o refused.mjs >log 2>&1; then
        echo "read of changed position passed in $view" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq "$different" log || { cat log; exit 1; }
    if "$wvl" web Distinct "$view/left.$view.wvl" -o refused.mjs >log 2>&1; then
        echo "same-position update passed in $view" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq "$different" log || { cat log; exit 1; }
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
const samples = { Text:['α','שלום','🐳'], Int:[-(2n**63n),0n,2n**63n-1n],
    Char:['A','Ω','🦭'], Bool:[false,true,true] }
for (const [name,[a,b,x]] of Object.entries(samples)) {
    const {before, after} = await import('./'+name+'.mjs')
    const scalar = await import('./scalar-'+name+'.mjs')
    for (const n of [0,1,2,9,4096]) {
        const xs = Array.from({length:n},(_,k)=>k%2 ? a : b)
        const copy = [...xs]
        for (const [i,j] of [[-1,0],[0,0],[1,0],[0,n]]) {
            assert.throws(()=>scalar.before(xs,BigInt(i),BigInt(j),x),/requires failed/)
            if (i===j || i<0 || i>=n || j<0 || j>=n)
                assert.throws(()=>scalar.after(BigInt(j),x,xs,BigInt(i)),/requires failed/)
            assert.throws(()=>before(xs,BigInt(i),BigInt(j),x),/requires failed/)
            assert.throws(()=>after(BigInt(j),x,xs,BigInt(i)),/requires failed/)
        }
        if (n>=2) {
            const pairs = n===4096 ? [[0,4095],[3,10],[2047,2048]]
              : xs.flatMap((_,j)=>xs.slice(0,j).map((_,i)=>[i,j]))
            for (const [i,j] of pairs) {
                const left = [...copy], right = [...copy]
                right[j] = x
                left[i] = x
                assert.deepEqual(before(xs,BigInt(i),BigInt(j),x),right)
                assert.deepEqual(after(BigInt(j),x,xs,BigInt(i)),left)
                assert.equal(scalar.before(xs,BigInt(i),BigInt(j),x),copy[i])
                assert.equal(scalar.after(BigInt(j),x,xs,BigInt(i)),copy[j])
                assert.equal(scalar.after(BigInt(i),x,xs,BigInt(j)),copy[i])
                assert.deepEqual(xs,copy)
            }
        }
    }
}
JS
echo 'Distinct updates and scalar observations checked in both orders'
