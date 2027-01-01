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
entry=lawEqual_$alias
walk=${entry}_at
# Attach only the requested theorem. Check every other byte of the
# generated module, including the caller, comparator and both bodies.
echo "    proves { !result || ${alias}_len(x) == ${alias}_len(y) }" > "$tmp/post"
sed "/^fn $entry(/,/^}/{
/^) -> Bool$/r $tmp/post
}" "$tmp/full.rs.wvl" > "$src"
"$wvl" format "$src"
sed "/^fn $entry(/,/^}/{
/^    proves$/,/^    }$/d
}" "$src" > "$tmp/restored"
cmp "$tmp/full.rs.wvl" "$tmp/restored"

"$wvl" compile PairedEvidence.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/paired.rs.wvl -o "$tmp/paired.cjs"
check() {
    local got
    got=$({ cat "$1"; printf '\0'; cat "$dep"; } | node --stack-size=4000 "$tmp/paired.cjs")
    test "$got" = "$2" || { echo "Replay $got on $1"; exit 1; }
}
check "$src" 42
verify() {
    "$wvl" verify --entry "LawModel.$entry" --vector "$alias" "$src" --provider "$dep" "$@"
}
verify
for view in rs py ml ex law lisp logo; do
    "$wvl" convert "$tmp/in" --to "$view" -o "$tmp/$view" > "$tmp/log"
    verify --against "$tmp/$view/model.$view.wvl" --against-provider "$tmp/$view/numbers.$view.wvl" |
        grep -Fq 'kernel-checked and replayed'
done
sed -e "s/$walk/traverse/g" -e 's/lawEqual_Pair_6_UInt16_UInt64/testPair/g' "$src" > "$tmp/other.rs.wvl"
verify --against "$tmp/other.rs.wvl"
check "$tmp/other.rs.wvl" 42

reject() {
    local file="$tmp/$1.rs.wvl"
    sed "/^fn $2(/,/^}/ {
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
reject claim "$entry" 's/!result/result/'
reject guard "$entry" 's/_len(y)$/_len(x)/'
reject rejectEqual "$entry" '/^    List_/s/==/!=/'
reject disjunction "$entry" 's/^        &&/        ||/'
reject unguarded "$entry" '/^    List_/d;s/^        && /    /'
reject eager "$entry" "/^    List_/s/.*/    $walk(x, y, 0)/;/^        &&/s/.*/        \&\& ${alias}_len(x) == ${alias}_len(y)/"
reject start "$entry" 's/(x, y, 0)/(x, y, 1)/'
reject duplicate "$entry" 's/(x, y, 0)/(x, x, 0)/'
reject halt "$walk" 's/i ==/i !=/'
reject continued "$walk" 's/^        ||/        \&\&/'
reject left "$walk" 's/_get(x, i)/_get(y, i)/'
reject right "$walk" 's/_get(y, i)/_get(x, i)/'
reject shifted "$walk" 's/_get(y, i)/_get(y, i + 1)/'
reject swapped "$walk" 's/(x, y, i + 1)/(y, x, i + 1)/'
reject comparison "$walk" 's/) && /) || /'
reject advance "$walk" 's/i + 1/i + 2/'
reject repeated "$walk" 's/i + 1/i/'
reject wrongResult "$walk" 's/-> Bool/-> Bool ensures { result }/'

# Expose the private operation in the runtime probe only.
sed "/^export$/a\\
    $entry,
" "$src" > "$tmp/run.rs.wvl"
"$wvl" web LawModel "$tmp/run.rs.wvl" "$dep" -o "$tmp/model.mjs"
# The eager mutation still implies equal lengths whenever it returns.
# Its evaluation order alone makes a real read fail before the guard.
sed "/^fn $entry(/,/^}/s/proves/ensures/; /^export$/a\\
    $entry,
" "$tmp/eager.rs.wvl" > "$tmp/unchecked.rs.wvl"
"$wvl" web LawModel "$tmp/unchecked.rs.wvl" "$dep" -o "$tmp/eager.mjs"
"$wvl" web LawNumbers "$dep" -o "$tmp/numbers.mjs"
(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as m from './model.mjs'
import {lawEqual_List_Pair_6_UInt16_UInt64 as eager} from './eager.mjs'
import {exact} from './numbers.mjs'
const compare=m.lawEqual_List_Pair_6_UInt16_UInt64
const pair=(x,y)=>m.Pair_6_UInt16_UInt64(x,exact(false,String((1n<<64n)-1n-y)))
const values=Array.from({length:32},(_,i)=>pair(BigInt(i),BigInt(i)))
assert.throws(()=>eager(values,[]),/vector index out of range/)
for(let n=0;n<=values.length;n++){
  const xs=Object.freeze(values.slice(0,n))
  assert.deepEqual(m.lawCase3(xs),m.LawHolds())
  assert.equal(compare(xs,xs.slice()),true)
  for(let i=0;i<n;i++){
    assert.equal(compare(xs,xs.slice(0,i)),false)
    assert.equal(compare(xs.slice(0,i),xs),false)
    const ys=xs.slice(), j=BigInt(i)
    ys[i]=pair(j+1n,j)
    assert.equal(compare(xs,ys),false)
    ys[i]=pair(j,j+1n)
    assert.equal(compare(xs,ys),false)
  }
}
JS
)
echo 'Checked paired reads in seven views, 2145 list comparisons and 18 altered programs'
