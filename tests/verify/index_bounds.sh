#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
parts=(stdlib/compiler/bytes.rs.wvl compiler/parser/*.rs.wvl
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl)
"$wvl" compile DistinctReceipt.main "${parts[@]}" \
    tests/verify/distinct_receipt.rs.wvl -o "$tmp/replay.cjs"
"$wvl" compile PayloadReceiptTest.main "${parts[@]}" \
    tests/verify/payload_receipt.rs.wvl -o "$tmp/single.cjs"
cp tests/verify/vector_{values,distinct}.rs.wvl "$tmp/"
cd "$tmp"
# Use the complete source, with two functions that update opposite sides.
makeGuard() {
    awk -v guard="$1" '/i >= 0 && i < j/ {print "        "guard; next} {print}' \
        vector_distinct.rs.wvl > "$2.rs.wvl"
}
# 44 denotes successful bidirectional replay for both declarations,
# 33 two new valid proofs that cannot replace the old proofs.
prove() {
    makeGuard "$2" "$1"
    "$wvl" web Distinct "$1.rs.wvl" -o "$1.mjs"
    local actual
    actual=$({ cat "$3.rs.wvl"; printf '\0'; cat "$1.rs.wvl"; } | node replay.cjs)
    test "$actual" = "$4" || { echo "$1 got $actual, expected $4" >&2; exit 1; }
}
reject() {
    if "$wvl" web Distinct "$1.rs.wvl" -o refused.mjs >log 2>&1; then
        echo "unsafe index accepted for $1" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Eq 'unsupported (vector )?proof fragment|vector proof needs distinct' log ||
        { echo "$1"; cat log; exit 1; }
    local actual
    actual=$(node replay.cjs < "$1.rs.wvl")
    test "$actual" = "${2:-11}" || { echo "$1 got $actual"; exit 1; }
}
deny() { makeGuard "$2" "$1"; reject "$1"; }
full='i >= 0 && j >= 0 && i < Items_len(xs) && j < Items_len(xs)'
prove flipped 'Items_len(xs) > j && (j > i && 0 <= i)' vector_distinct 44
prove ordered "$full && i < j && j != i" vector_distinct 44
prove reverse 'j >= 0 && i > j && i < Items_len(xs)' vector_distinct 33
prove reverse2 'Items_len(xs) > i && (j < i && 0 <= j)' reverse 44
prove apart "$full && i != j" vector_distinct 33
prove separate '!(j == i) && (0 <= i && Items_len(xs) > j) && (j >= 0 && i < Items_len(xs))' apart 44
prove grouped '(j != i && 0 <= i) && ((0 <= j && j < Items_len(xs)) && Items_len(xs) > i)' apart 44
deny noLowerI  '0 <= j && i < Items_len(xs) && j < Items_len(xs) && i != j'
deny noUpperI  '0 <= j && 0 <= i && j < Items_len(xs) && i != j'
deny noLowerJ  '0 <= i && i < Items_len(xs) && j < Items_len(xs) && i != j'
deny noUpperJ  '0 <= i && 0 <= j && i < Items_len(xs) && i != j'
deny badPair   "$full && i != i"
deny equal     "$full && i == j"
deny noPair    "$full"
deny additional "$full && i != j && false"
deny opposite  "$full && i < j && j < i"
deny weak      '0 <= j && 0 <= i && i != j && Items_len(xs) >= j && i < Items_len(xs)'
deny disjoint  "$full || i != j"
deny unrelated "$full && !(i == i)"
deny shifted   "$full && i != j + 1"
deny noOrder   'i >= 0 && i != j && j < Items_len(xs)'
sed 's/xs: Items/ys: Items, xs: Items/;s/j < Items_len(xs)/j < Items_len(ys)/' apart.rs.wvl > mixed.rs.wvl
reject mixed
sed 's/j: Int/k: Int, j: Int/;s/i != j/i != k/' apart.rs.wvl > third.rs.wvl
reject third
sed 's/Items_set(xs, j, x)/Items_set(xs, i, x)/' apart.rs.wvl > touched.rs.wvl
reject touched 12
sed 's/Items_set(xs, i, x)/Items_set(xs, j, x)/' apart.rs.wvl > touched2.rs.wvl
reject touched2 21
sed 's/i >= 0 \&\& i < Items_len(xs)/Items_len(xs) > i \&\& 0 <= i/' vector_values.rs.wvl > single.rs.wvl
"$wvl" web Payload single.rs.wvl -o single.mjs
test "$(node single.cjs < single.rs.wvl)" = 42
sed 's/Items_len(xs) > i/Items_len(xs) >= i/' single.rs.wvl > tooFar.rs.wvl
if "$wvl" web Payload tooFar.rs.wvl -o refused.mjs >log 2>&1; then exit 1; fi
test ! -e refused.mjs
grep -Fq 'unsupported proof fragment' log
test "$(node single.cjs < tooFar.rs.wvl)" = 1
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
for(const name of ['flipped','ordered','reverse','reverse2','apart','separate','grouped']) {
  const {before,after}=await import('./'+name+'.mjs')
  for(let n=0;n<=5;n++) {
    const xs=Array.from({length:n},(_,i)=>String(i))
    for(let i=-1;i<=n;i++) for(let j=-1;j<=n;j++) {
      const ok=i>=0 && j>=0 && i<n && j<n &&
        (name.startsWith('reverse') ? j<i : ['flipped','ordered'].includes(name) ? i<j : i!==j)
      const right=()=>before(xs,BigInt(i),BigInt(j),'x')
      const left=()=>after(BigInt(j),'x',xs,BigInt(i))
      if (!ok) {
        assert.throws(left,/requires failed/)
        assert.throws(right,/requires failed/)
      } else {
        const a=[...xs], b=[...xs]
        a[j]='x'; b[i]='x'
        assert.deepEqual(right(),a); assert.deepEqual(left(),b)
      }
    }
  }
}
JS
echo 'Index forms, symmetric evidence, guard drift and invalid domains checked'
