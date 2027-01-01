#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile PayloadReceiptTest.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl \
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/payload_receipt.rs.wvl -o "$tmp/replay.cjs"
src="$PWD/tests/verify/vector_values.rs.wvl"
cd "$tmp"
build() {
    if test "$type" = UInt; then
        "$wvl" compile Payload.main "$1" -o "$2.cjs"
    else
        "$wvl" web Payload "$1" -o "$2.mjs"
    fi
}
reject() {
    if build "$1" wrong >log 2>&1; then
        echo "unexpected acceptance of $1" >&2
        exit 1
    fi
    test ! -e wrong.mjs && test ! -e wrong.cjs
    grep -F "$2" log >/dev/null || { cat log; exit 1; }
    local answer
    answer=$(node replay.cjs < "$1")
    case "$answer" in 1|2|3) ;; *) echo "unexpected kernel answer $answer" >&2; exit 1;; esac
}
for type in Text Char Int UInt Bool; do
    sed "s/Text/$type/g" "$src" > values.rs.wvl
    if test "$type" = UInt; then
        # The browser profile deliberately has no UInt. Exercise the CLI.
        sed 's/^    keep,/    main, keep,/' values.rs.wvl > uint.rs.wvl
        cat >>uint.rs.wvl <<'WVL'
fn main()->Int {
    let top=to_uint(9223372036854775807);
    let zero=to_uint(0);
    let xs=keep(top,Items_empty(),zero);
    if Items_get(xs,0)==top && Items_get(xs,1)==zero
        && Items_get(choose(xs,false,zero,top),2)==top
        && Items_get(preserve(xs,1,top,zero),1)==zero {42} else {0}
}
WVL
        mv uint.rs.wvl values.rs.wvl
    fi
    build values.rs.wvl "$type"
    if test "$type" = UInt; then test "$(node UInt.cjs)" = 42; fi
    test "$(node replay.cjs < values.rs.wvl)" = 42
    sed 's/Items_push(xs, x);/Items_push(xs, y);/' values.rs.wvl > wrong.rs.wvl
    reject wrong.rs.wvl 'vector element proof failed'
    sed 's/Items_get(result, 0)/Items_get(result, 1)/' values.rs.wvl >past.rs.wvl
    reject past.rs.wvl 'vector proof needs an in-bounds suffix index'
    sed 's/Items_len(result) == 1/Items_len(result) == 2/' values.rs.wvl >long.rs.wvl
    reject long.rs.wvl 'vector length proof failed'
    sed 's/i < Items_len(xs)/i <= Items_len(xs)/' values.rs.wvl > weak.rs.wvl
    reject weak.rs.wvl 'unsupported proof fragment'
    sed 's/i >= 0/i >= -1/' values.rs.wvl > negative.rs.wvl
    reject negative.rs.wvl 'unsupported proof fragment'
    sed 's/Items_get(result, i)/Items_get(result, i+1)/' values.rs.wvl > shift.rs.wvl
    reject shift.rs.wvl 'vector proof needs the guarded input prefix and index'
    sed '/fn preserve/,/^}/s/Items_push(xs, x)/Items_push(Items_empty(), x)/' values.rs.wvl > erase.rs.wvl
    reject erase.rs.wvl 'vector length proof failed'
    sed 's/i >= 0/i >= 0 \&\& false/' values.rs.wvl > empty.rs.wvl
    reject empty.rs.wvl 'unsupported proof fragment'
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
const samples = {
  Text: ['שלום', 'Ω🐢'], Char: ['🐢', 'Ω'], Bool: [true,false],
  Int: [-(2n**63n),2n**63n-1n]
}
for (const [kind,[x,y]] of Object.entries(samples)) {
  const {keep, singleton, choose, preserve} = await import('./'+kind+'.mjs')
  for (const xs of [[],[x,y],Array(4096).fill(y)]) {
    assert.deepEqual(keep(x,xs,y), [...xs,x,y])
    for (const i of [-1n, BigInt(xs.length)]) {
      assert.throws(() => preserve(xs,i,x,y), /requires failed/)
    }
    if (xs.length) {
      assert.deepEqual(preserve(xs,0n,x,y), [...xs,x,y])
      assert.deepEqual(preserve(xs,BigInt(xs.length-1),x,y), [...xs,x,y])
    }
    assert.deepEqual(singleton(x), [x])
    assert.deepEqual(choose(xs,true,x,y), [...xs,x])
    assert.deepEqual(choose(xs,false,x,y), [...xs,y])
  }
}
JS
echo 'Vector element proofs passed over Text, Char, Int, UInt and Bool'
