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
for kind in clamp projection applications collections; do
    if [[ -n ${2:-} ]]; then
        cp "$2/$kind.rs.wvl" "$tmp/"
    else
        unit=tests/verify/$kind.lawspec
        if [[ ! -f "$unit" ]]; then unit=tests/lawspec/units/$kind.lawspec; fi
        "$wvl" spec generate "$unit" --target wavelet -o "$tmp/$kind.rs.wvl"
    fi
done
# When Bindings owns the record, its comparison does not have a local
# payload layout. Keep the helper body and all leading dependencies.
segments=tests/lawspec/examples/segments
"$wvl" spec generate "$segments.lawspec" --target wavelet -o "$tmp/segments.rs.wvl"
"$wvl" web LawModel "$tmp/segments.rs.wvl" "$segments.rs.wvl" -o "$tmp/segments.mjs"
"$wvl" spec test "$segments.lawspec" --count 12 --seed 42 --bindings "$segments.rs.wvl"
sed -n '/^fn lawEqual_List_Segment(/,/^}/p' "$tmp/segments.rs.wvl" > "$tmp/foreign"
grep -q 'lawEqual_List_Segment_at' "$tmp/foreign"
if grep -q proves "$tmp/foreign"; then echo 'imported record proof'; exit 1; fi
# A final external declaration moves the previously generated data into
# Bindings too. Compare the four helpers after removing the local claims.
sed 's/^end unit$/unrelated :: Text -> Bool\
end unit/' tests/lawspec/units/applications.lawspec > "$tmp/late.lawspec"
"$wvl" spec generate "$tmp/late.lawspec" --target wavelet -o "$tmp/late.rs.wvl"
for fn in lawEqual_List_Switch lawList_any_model_0_matches \
    lawList_all_model_0_matches lawMember_Switch; do
    sed -n "/^fn $fn(/,/^}/p" "$tmp/applications.rs.wvl" > "$tmp/local"
    sed -n "/^fn $fn(/,/^}/p" "$tmp/late.rs.wvl" > "$tmp/foreign"
    grep -q proves "$tmp/local"
    if grep -Eq 'requires|proves' "$tmp/foreign"; then echo "late proof $fn"; exit 1; fi
    sed -n '/^{/,$p' "$tmp/local" > "$tmp/first"
    sed -n '/^{/,$p' "$tmp/foreign" > "$tmp/second"
    grep -q '_len(' "$tmp/first"
    cmp "$tmp/first" "$tmp/second"
done
alias=List_Pair_6_UInt16_UInt64
entry=lawEqual_$alias
walk=${entry}_at
# Both the contract and both bodies come straight from the generator.
cp "$tmp/collections.rs.wvl" "$src"
sed -n "/^fn $entry(/,/^}/p" "$src" | grep -q '^    proves$'

"$wvl" compile PairedEvidence.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/paired.rs.wvl -o "$tmp/paired.cjs"
check() {
    local got
    got=$({ printf '%s\0' "${3:-$alias}"; cat "$1"; printf '\0'; cat "${4:-$dep}"; } |
        node --stack-size=4000 "$tmp/paired.cjs")
    test "$got" = "$2" || { echo "Replay $got on $1"; exit 1; }
}
# Unmodified scalar models retain the verdict enum. Projection and
# applications import LawNumbers and declare sibling types.
for kind in Text Bool Int32 UInt32 Switch; do
    model="$tmp/projection.rs.wvl"
    provider=$dep
    if [[ $kind == Text ]]; then model="$tmp/clamp.rs.wvl"; provider=/dev/null; fi
    if [[ $kind == Switch ]]; then model="$tmp/applications.rs.wvl"; fi
    target="lawEqual_List_$kind"
    sed -n "/^fn $target(/,/^}/p" "$model" | grep -q '^    proves$'
    cmd=(verify --entry "LawModel.$target" --vector "List_$kind" "$model")
    if [[ $kind != Text ]]; then cmd+=(--provider "$dep"); fi
    "$wvl" "${cmd[@]}"
    check "$model" 42 "List_$kind" "$provider"
    bad="$tmp/skip-$kind.rs.wvl"
    sed "/^fn ${target}_at(/,/^}/s/_get(y, i)/_get(y, i + 1)/" "$model" > "$bad"
    if cmp -s "$bad" "$model"; then echo "missing read in $kind"; exit 1; fi
    check "$bad" 1 "List_$kind" "$provider"
    cmd=(web LawModel "$bad" -o "$tmp/wrong.mjs")
    if [[ $kind != Text ]]; then cmd=(web LawModel "$bad" "$dep" -o "$tmp/wrong.mjs"); fi
    if "$wvl" "${cmd[@]}" > "$tmp/log" 2>&1; then echo "offset read accepted"; exit 1; fi
    grep -Fq 'unsupported proof fragment' "$tmp/log" || { cat "$tmp/log"; exit 1; }
done
sed -n '/^fn lawEqual_List_UInt64(/,/^}/p' "$tmp/projection.rs.wvl" > "$tmp/exact"
grep -q 'lawEqual_List_UInt64_at' "$tmp/exact"
if grep -q 'proves' "$tmp/exact"; then
    echo 'Exact comparison received the direct equality proof' >&2
    exit 1
fi
check "$tmp/projection.rs.wvl" 1 List_UInt64
sed 's/^    LawFails,$/    List_Text_get,/' "$tmp/clamp.rs.wvl" > "$tmp/collision.rs.wvl"
check "$tmp/collision.rs.wvl" 1 List_Text /dev/null
sed 's/^    LawFails,$/    Exact_digits,/' "$tmp/projection.rs.wvl" > "$tmp/collision.rs.wvl"
check "$tmp/collision.rs.wvl" 1 List_Bool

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
echo 'Checked paired reads in seven views, 2145 list comparisons and 25 altered programs'
