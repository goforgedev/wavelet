#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
mkdir "$tmp/in"
src="$tmp/in/model.rs.wvl"
dep="$tmp/in/numbers.rs.wvl"
cp stdlib/lawspec/numbers.rs.wvl "$dep"
if [[ -n ${2:-} ]]; then
    cp "$2" "$tmp/full.rs.wvl"
else
    "$wvl" spec generate tests/lawspec/units/collections.lawspec \
        --target wavelet -o "$tmp/full.rs.wvl"
fi
alias=List_Pair_6_UInt16_UInt64
# The original law compares this expression to v_items. Generalize
# just its two identical split literals to the same signed parameter.
sed -n '/^fn lawCase3(/,/^}/p' "$tmp/full.rs.wvl" |
    sed -n '/^        lawAppend_/,/^        ),$/p' > "$tmp/expression"
test "$(grep -c '(2, v_items),' "$tmp/expression")" = 2
{
    cat "$tmp/full.rs.wvl"
    printf '\nfn rejoin(split: Int,v_items: %s) -> %s\n' "$alias" "$alias"
    printf '    proves { %s_len(result) == %s_len(v_items) }\n{\n' "$alias" "$alias"
    sed -e 's/(2, v_items)/(split, v_items)/g' -e '$s/),$/)/' "$tmp/expression"
    printf '}\n'
} > "$src"
"$wvl" format "$src"
sed '/^fn rejoin(/,$d' "$src" | sed '$d' > "$tmp/prefix"
cmp "$tmp/full.rs.wvl" "$tmp/prefix"

"$wvl" compile RejoinEvidence.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/rejoin.rs.wvl -o "$tmp/rejoin.cjs"
check() {
    local got
    got=$({ cat "$1"; printf '\0'; cat "$dep"; } | node --stack-size=4000 "$tmp/rejoin.cjs")
    test "$got" = "$2" || { echo "Replay $got on $1"; exit 1; }
}
check "$src" 42
verify() {
    "$wvl" verify --entry LawModel.rejoin --vector "$alias" "$src" --provider "$dep" "$@"
}
verify
for view in rs py ml ex law lisp logo; do
    "$wvl" convert "$tmp/in" --to "$view" -o "$tmp/$view" > "$tmp/log"
    verify --against "$tmp/$view/model.$view.wvl" --against-provider "$tmp/$view/numbers.$view.wvl" |
        grep -Fq 'kernel-checked and replayed'
done
# Source identity follows the resolved roles and layouts, not spelling.
sed -e 's/lawCopy_/forward_/g' -e 's/lawAppend_/combine_/g' \
    -e 's/lawSlice_take/front_/g' -e 's/lawSlice_drop/back_/g' "$src" > "$tmp/other.rs.wvl"
verify --against "$tmp/other.rs.wvl"
check "$tmp/other.rs.wvl" 42

# The same rule works on an ordinary local vector. Bool uses the
# concrete kernel type, Int and Text quantify over an arbitrary type.
for payload in Bool Int Text; do
    {
        echo 'module Split'
        echo 'export Items,rejoin'
        echo "type Items = Vec<$payload>"
        for helper in lawAppend_List lawCopy_List lawSlice_takeList lawSlice_dropList rejoin; do
            sed -n "/^fn $helper/,/^}/p" "$src" | sed "s/$alias/Items/g"
        done
    } > "$tmp/$payload.rs.wvl"
    "$wvl" format "$tmp/$payload.rs.wvl"
    "$wvl" verify --entry Split.rejoin --vector Items "$tmp/$payload.rs.wvl"
done

reject() {
    local file="$tmp/$1.rs.wvl"
    sed "/^fn $2/,/^}/ {
        $3
    }" "$src" > "$file"
    if cmp -s "$src" "$file"; then echo "empty mutation $1"; exit 1; fi
    if "$wvl" web LawModel "$dep" "$file" -o "$tmp/bad.mjs" > "$tmp/log" 2>&1; then
        echo "Unexpected compiler success for $1"; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq 'proof' "$tmp/log" || { cat "$tmp/log"; exit 1; }
    check "$file" 1
}
reject split rejoin '/lawSlice_drop/s/(split,/(2,/'
reject source rejoin "/lawSlice_drop/s/, v_items)/, ${alias}_empty())/"
reject twice rejoin 's/lawSlice_drop/lawSlice_take/'
reject reversed rejoin 's/lawSlice_drop/placeholder/;s/lawSlice_take/lawSlice_drop/;s/placeholder/lawSlice_take/'
reject cursor rejoin 's/^        0$/        1/'
reject claim rejoin 's/== List_/!= List_/'
reject late lawSlice_take 's/count > size/count < size/'
reject copy lawCopy_ 's/i + 1/i + 2/'
reject append lawAppend_ 's/i + 1/i + 2/'
for fn in lawCopy_ lawAppend_ lawSlice_take lawSlice_drop; do
    reject "missing-$fn" "$fn" '/^    proves$/,/^    }$/d'
done

# Export only the wrapper in the temporary runtime module.
expose() {
    sed '/^export$/a\
    rejoin,
' "$1" > "$tmp/run.rs.wvl"
    "$wvl" web LawModel "$tmp/run.rs.wvl" "$dep" -o "$tmp/$2.mjs"
}
expose "$src" model
sed '/^fn rejoin(/,/^}/s/proves/ensures/' "$tmp/split.rs.wvl" > "$tmp/assert.rs.wvl"
expose "$tmp/assert.rs.wvl" wrong
"$wvl" web LawNumbers "$dep" -o "$tmp/numbers.mjs"
(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as m from './model.mjs'
import {exact} from './numbers.mjs'
import {rejoin as wrong} from './wrong.mjs'
const values=Array.from({length:48},(_,i)=>m.Pair_6_UInt16_UInt64(
    BigInt(i*1367),exact(false,String((1n<<64n)-1n-BigInt(i)))))
for(let n=0;n<=values.length;n++){
  const xs=Object.freeze(values.slice(0,n))
  assert.deepEqual(m.lawCase3(xs),m.LawHolds())
  const k=BigInt(n)
  for(const split of [-(1n<<63n),-1n,0n,1n,2n,3n,k-1n,k,k+1n,(1n<<63n)-1n])
    assert.deepEqual(m.rejoin(split,xs),xs)
}
assert.throws(()=>wrong(0n,values),/ensures failed/)
JS
)
echo 'Checked split reconstruction lengths in seven views, 490 runtime splits and thirteen altered programs'
