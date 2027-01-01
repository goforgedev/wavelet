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
    cp "$2" "$src"
else
    "$wvl" spec generate tests/lawspec/units/applications.lawspec \
        --target wavelet -o "$src"
fi
any=lawList_any_model_0_matches
all=lawList_all_model_0_matches
member=lawMember_Switch
"$wvl" compile PredicateEvidence.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/{paired,predicate}.rs.wvl -o "$tmp/decision.cjs"
# Each outcome has its own digit. 2 = checked including fold reductions,
# 1 = refused, 0 = inconsistent. Change just one helper per mutation.
check() {
    local got
    got=$({ printf %s "${3:-S}"; cat "$1"; printf '\0'; cat "$dep"; } | node --stack-size=4000 "$tmp/decision.cjs")
    test "$got" = "$2" || { echo "Replay $got on $1"; exit 1; }
}
unit=tests/verify/member.lawspec
"$wvl" spec fmt --check "$unit"
"$wvl" spec check "$unit"
"$wvl" spec generate "$unit" --target wavelet -o "$tmp/text.rs.wvl"
"$wvl" spec test "$unit" --target js --count 64 --seed 951
"$wvl" verify --entry LawModel.lawMember_Text --vector List_Text \
    "$tmp/text.rs.wvl" --provider "$dep"
check "$tmp/text.rs.wvl" 21 T
sed -n '/^fn lawMember_UInt64(/,/^}/p' "$tmp/text.rs.wvl" > "$tmp/exact"
grep -q compareExact "$tmp/exact"
if grep -q proves "$tmp/exact"; then echo 'unexpected Exact proof'; exit 1; fi
sed '/^fn lawMember_Text(/,/^}/s/item == List_Text_get/item != List_Text_get/' \
    "$tmp/text.rs.wvl" > "$tmp/unequal.rs.wvl"
check "$tmp/unequal.rs.wvl" 11 T
if "$wvl" web LawModel "$dep" "$tmp/unequal.rs.wvl" -o "$tmp/bad.mjs" > "$tmp/log" 2>&1; then
    echo 'altered direct comparison accepted'; exit 1
fi
grep -q 'unsupported proof fragment' "$tmp/log" || { cat "$tmp/log"; exit 1; }
check "$src" 222
# Explicit content postconditions are legal too. Use a scratch copy
# because runtime checking would otherwise call the user's predicate
# again at each position. Neither function body changes.
strong="$tmp/explicit.rs.wvl"
sed -e '/^fn lawList_any_/,/^}/s/!result || i < List_Switch_len(xs)/if i == List_Switch_len(xs) { !result } else { !model_0_matches(arg0, List_Switch_get(xs, i)) || result }/' \
    -e '/^fn lawList_all_/,/^}/s/result || i < List_Switch_len(xs)/if i == List_Switch_len(xs) { result } else { !result || model_0_matches(arg0, List_Switch_get(xs, i)) }/' \
    "$src" > "$strong"
if cmp -s "$src" "$strong"; then echo 'missing generated claims'; exit 1; fi
"$wvl" format "$strong"
check "$strong" 222
for f in "$any" "$all"; do
    cmd=(verify --entry "LawModel.$f" --vector List_Switch --provider "$dep")
    "$wvl" "${cmd[@]}" "$strong"
    if "$wvl" "${cmd[@]}" "$src" --against "$strong" > "$tmp/log" 2>&1; then
        echo 'replayed against a different theorem'; exit 1
    fi
    grep -Fq 'kernel replay rejected' "$tmp/log" || { cat "$tmp/log"; exit 1; }
done
for view in rs py ml ex law lisp logo; do
    "$wvl" convert "$tmp/in" --to "$view" -o "$tmp/$view" > "$tmp/log"
    for f in "$any" "$all" "$member"; do
        "$wvl" verify --entry "LawModel.$f" --vector List_Switch "$src" --provider "$dep" \
            --against "$tmp/$view/model.$view.wvl" --against-provider "$tmp/$view/numbers.$view.wvl" |
            grep -Fq 'kernel-checked and replayed'
    done
done
sed -e 's/model_0_matches/compareItems/g' -e "s/lawList_any_compareItems/$any/g" \
    -e "s/lawList_all_compareItems/$all/g" "$src" > "$tmp/renamed.rs.wvl"
check "$tmp/renamed.rs.wvl" 222

reject() {
    local file="$tmp/$1.rs.wvl" expected=122 input=${4:-$src}
    if [[ $2 == "$all" ]]; then expected=212; fi
    if [[ $2 == "$member" ]]; then expected=221; fi
    sed "/^fn $2(/,/^}/ {
        $3
    }" "$input" > "$file"
    if cmp -s "$input" "$file"; then echo "empty mutation $1"; exit 1; fi
    if "$wvl" web LawModel "$dep" "$file" -o "$tmp/bad.mjs" > "$tmp/log" 2>&1; then
        echo "Unexpected compiler success for $1"; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq 'proof' "$tmp/log" || { cat "$tmp/log"; exit 1; }
    check "$file" "$expected"
}
reject unbounded "$any" '/^    requires$/,/^    }$/d'
reject low "$all" 's/0 <= i/-1 <= i/'
reject high "$any" 's/i <= List_Switch_len(xs)/i <= List_Switch_len(xs) + 1/'
reject last "$all" 's/^    if i ==/    if i !=/'
reject empty "$any" 's/^        false$/        true/'
reject terminal "$any" 's/!result || i </result || i </'
reject strict "$all" 's/result || i </result || i >/'
reject conclusion "$all" 's/^            result$/            !result/' "$strong"
reject altered "$any" 's/!model_0_matches/!lawEqual_Switch/' "$strong"
reject captured "$all" 's/^        model_0_matches(arg0/        model_0_matches(Tag_Off()/'
reject claimCursor "$any" '/!model_0_matches/s/_get(xs, i)/_get(xs, 0)/' "$strong"
reject itemCursor "$all" '/^        model_0_matches/s/_get(xs, i)/_get(xs, i + 1)/'
reject op "$any" 's/^            ||/            \&\&/'
reject rest "$all" 's/arg0, xs, i + 1/Tag_Off(), xs, i + 1/'
reject destination "$any" 's/arg0, xs, i + 1/arg0, List_Switch_empty(), i + 1/'
reject recurse "$all" 's/_all_model_0_matches(arg0, xs/_any_model_0_matches(arg0, xs/'
reject increment "$any" 's/i + 1/i + 2/'

reject past "$member" 's/^    i < /    i <= /'
reject guard "$member" 's/^        &&/        ||/'
reject arg "$member" 's/lawEqual_Switch(item,/lawEqual_Switch(Tag_Off(),/'
reject read "$member" 's/_get(xs, i)/_get(xs, i + 1)/'
reject stop "$member" 's/^            ||/            \&\&/'
reject changed "$member" 's/item, xs, i + 1/Tag_On(), xs, i + 1/'
reject skip "$member" 's/i + 1/i + 2/'

# Expose private helpers solely to observe runtime reads. Short
# circuiting must also prevent a second read in the postcondition.
sed "/^export$/a\\
    $any,\\
    $all,\\
    $member,
" "$src" > "$tmp/run.rs.wvl"
"$wvl" web LawModel "$dep" "$tmp/run.rs.wvl" -o "$tmp/model.mjs"
(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as m from './model.mjs'
const [off,on]=[m.Tag_Off(),m.Tag_On()]
const some=m.lawList_any_model_0_matches, every=m.lawList_all_model_0_matches, member=m.lawMember_Switch
let calls=0
for(let n=0;n<=6;n++)for(let bits=0;bits<1<<n;bits++){
  const xs=Array.from({length:n},(_,j)=>bits>>j&1?on:off)
  for(const item of [off,on])for(let cursor=0;cursor<=n;cursor++){
    for(const f of [some,every,member]){
      const actual=[], expected=[]
      const tracked=new Proxy(xs,{get(target,key){
        if(typeof key==='string'&&/^\d+$/.test(key)) actual.push(Number(key))
        return target[key]
      }})
      const visit=(v,i)=>{expected.push(cursor+i);return v===item}
      const suffix=xs.slice(cursor)
      const want=f===every?suffix.every(visit):suffix.some(visit)
      assert.equal(f(item,tracked,BigInt(cursor)),want)
      assert.deepEqual(actual,expected)
      calls++
    }
  }
}
for(const f of [some,every,member])for(const i of [-1n,2n,(1n<<63n)-1n])
  assert.throws(()=>f(on,[off],i),/requires failed/)
console.log('Compared results and read order of',calls,'predicate calls')
JS
)
echo 'Checked three generated predicate folds across seven views and 25 altered declarations'
