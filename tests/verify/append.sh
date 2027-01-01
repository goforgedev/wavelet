#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
root="$PWD"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile AppendReceipt.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/append_receipt.rs.wvl -o "$tmp/replay.cjs"
"$wvl" spec generate tests/lawspec/units/lists.lawspec --target wavelet \
    > "$tmp/lists.rs.wvl"
cd "$tmp"
kernel() {
    local actual
    actual=$({ printf '%s' "$1"; cat "$2"; } | node replay.cjs)
    test "$actual" = "$3" || { echo "$2 got $actual, expected $3" >&2; exit 1; }
}
# Preserve each real signature and copy its body verbatim. Add only the
# two contract clauses, the module header and the original vector alias.
excerpt() {
    local id=$1 file=$2 name=$3 types=$4 alias=$5 dst=$6 src=$7
    local owner
    owner=$(awk 'NR==1 {print $2}' "$file")
    {
        echo "module $owner"
        echo "export"
        echo "    $name"
        grep "^type $alias = Vec<Text>$" "$types"
        sed -n "/^fn $name(/,/^}/p" "$file" | awk -v v="$alias" -v a="$dst" -v b="$src" '
            {print}
            NR==1 {
                print "    requires { i >= 0 && i <= " v "_len(" b ") }"
                print "    proves { " v "_len(result) == " v "_len(" a ") + (" v "_len(" b ") - i) }"
            }'
    } > "$name.rs.wvl"
    "$wvl" web "$owner" "$name.rs.wvl" -o "$name.mjs"
    kernel "$id" "$name.rs.wvl" 42
}
names="$root/stdlib/compiler/types.rs.wvl"
smt="$root/compiler/verify/smt.rs.wvl"
excerpt 1 "$root/compiler/driver/run.rs.wvl" append "$names" Names args files
excerpt 2 "$root/compiler/driver/kit.rs.wvl" bindSources "$names" Names paths inputs
excerpt 3 "$root/compiler/types/state.rs.wvl" appendNames "$names" Names out more
excerpt 4 lists.rs.wvl lawAppend_List_Text lists.rs.wvl List_Text xs ys
excerpt 5 "$smt" combine "$smt" Words a b
# Also exercise the whole SMT module, retaining the other declarations.
awk '/^export$/ {print; print "    main,"; next}
     /^fn combine\(/ {print; print "    requires {0 <= i && i <= Words_len(b)}"
        print "    proves {Words_len(result)==Words_len(a)+(Words_len(b)-i)}";next}
     {print}' "$smt" > full.rs.wvl
cat >>full.rs.wvl <<'WVL'
fn main()->Int {
    let a=Words_push(Words_empty(),"A");
    let b=Words_push(a,"B");
    let c=combine(a,b,1);
    if Words_len(c)==2 && Words_get(c,1)=="B" {42} else {0}
}
WVL
test "$("$wvl" run full.rs.wvl)" = 42
for type in Int Bool UInt Char; do
    sed "s/Text/$type/g" combine.rs.wvl > "$type.rs.wvl"
    kernel 6 "$type.rs.wvl" 42
    if test "$type" = UInt; then
        sed 's/^    combine$/    main,combine/' UInt.rs.wvl > main.rs.wvl
        cat >>main.rs.wvl <<'WVL'
fn main()->Int {
    let v=to_uint(9223372036854775807);
    let a=Words_push(Words_empty(),v);
    let b=Words_push(a,to_uint(0));
    let c=combine(a,b,1);
    if Words_len(c)==2 && Words_get(c,0)==v && Words_get(c,1)==to_uint(0)
    {42} else {0}
}
WVL
        test "$("$wvl" run main.rs.wvl)" = 42
    else
        "$wvl" web SMT "$type.rs.wvl" -o "$type.mjs"
    fi
done
deny() {
    if "$wvl" web SMT "$1" -o refused.mjs >log 2>&1; then
        echo "unexpected acceptance of $1" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq 'unsupported proof fragment' log || { echo "$1"; cat log; exit 1; }
}
reject() {
    sed "$2" combine.rs.wvl > "$1.rs.wvl"
    if test "$1" = indirect; then
        echo 'fn other(a:Words,b:Words,i:Int)->Words {a}' >> indirect.rs.wvl
    fi
    deny "$1.rs.wvl"
    kernel 5 "$1.rs.wvl" 1
}
reject lower 's/i >= 0/i >= -1/'
reject upper 's/i <= Words_len(b)/i <= Words_len(a)/'
reject empty 's/i >= 0/i < 0/'
reject delta 's/Words_len(b) - i/Words_len(b) + i/'
reject sum 's/Words_len(a) +/Words_len(b) +/'
reject base 's/^        a$/        b/'
reject stop 's/if i ==/if i >/'
reject receiver 's/Words_push(a/Words_push(b/'
reject read 's/Words_get(b/Words_get(a/'
reject position 's/Words_get(b, i)/Words_get(b, i+1)/'
reject source 's/)), b, i/)), a, i/'
reject stuck 's/i + 1/i/'
reject skip 's/i + 1/i + 2/'
reject indirect 's/combine(Words_push/other(Words_push/'
mkdir samples
cp combine.rs.wvl skip.rs.wvl samples/
for view in rs py ex ml lisp law logo; do
    "$wvl" convert samples --to "$view" -o "$view" >log
    "$wvl" web SMT "$view/combine.$view.wvl" -o "$view.mjs"
    cmp "$view.mjs" combine.mjs
    deny "$view/skip.$view.wvl"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
const cases={Int:[-(2n**63n),2n**63n-1n],Char:['🦭','Ω'],Bool:[true,false]}
for (const mod of ['append','bindSources','appendNames','lawAppend_List_Text',
                   'combine',...Object.keys(cases)]) {
    const run=(await import('./'+mod+'.mjs'))[mod in cases?'combine':mod]
    const [x,y]=cases[mod]??['שלום','🦭']
    for (const n of [0,1,3,8,64]) {
        const b=Object.freeze(Array.from({length:n},(_,j)=>j%3?x:y))
        for (const a of [[],[x,y],b]) {
            Object.freeze(a)
            for (let i=0;i<=n;i++) {
                assert.deepEqual(run(a,b,BigInt(i)),[...a,...b.slice(i)])
            }
            for (const i of [-1n,BigInt(n+1)]) {
                assert.throws(()=>run(a,b,i),/requires failed/)
            }
        }
    }
}
JS
echo 'Compiler and LawSpec append lengths checked by induction and replayed'
