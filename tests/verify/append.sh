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
"$wvl" spec generate tests/verify/projection.lawspec --target wavelet \
    > "$tmp/projection.rs.wvl"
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
        grep -E "^type $alias = Vec<(Text|Int)>$" "$types"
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
# Replay production contracts without rewriting either the implementation
# or its clauses. The independent reader needs one local alias at a time.
existing() {
    local id=$1 owner=$2 file=$3 name=$4 alias=$5
    {
        echo "module $owner"
        echo "export"
        echo "    $name"
        grep -E "^type $alias = Vec<(Text|Int|Bool)>$" "$file"
        sed -n "/^fn $name(/,/^}/p" "$file"
    } >"$name.rs.wvl"
    kernel "$id" "$name.rs.wvl" 42
    "$wvl" web "$owner" "$name.rs.wvl" -o "$name.mjs"
}
existing 4 LawModel lists.rs.wvl lawAppend_List_Text List_Text
existing i LawModel projection.rs.wvl lawAppend_List_Int32 List_Int32
existing u LawModel projection.rs.wvl lawAppend_List_UInt32 List_UInt32
existing b LawModel projection.rs.wvl lawAppend_List_Bool List_Bool
existing T LawModel lists.rs.wvl lawCopy_List_Text List_Text
existing I LawModel projection.rs.wvl lawCopy_List_Int32 List_Int32
existing U LawModel projection.rs.wvl lawCopy_List_UInt32 List_UInt32
existing B LawModel projection.rs.wvl lawCopy_List_Bool List_Bool
existing 5 SMT "$smt" combine Words
"$wvl" web SMT "$smt" -o full.mjs
grammar="$root/stdlib/parsing/grammar.rs.wvl"
excerpt 7 "$grammar" concatValues "$grammar" Values left right

# The scanner uses the accumulator length as cursor and a target
# depth as bound. Exercise trim directly and through close_layout.
lexer="$root/compiler/scanner/lex.rs.wvl"
contract() {
    awk '{print}
        /^fn trim\(/ {
            print "    requires {Levels_len(acc) <= depth && depth <= Levels_len(old)}"
            print "    proves {Levels_len(result) == depth}"
        }'
}
{
    echo 'module Lexer'
    echo 'export trim'
    grep '^type Levels = Vec<Int>$' "$lexer"
    sed -n '/^fn trim(/,/^}/p' "$lexer" | contract
} >trim.rs.wvl
"$wvl" web Lexer trim.rs.wvl -o trim.mjs
kernel 8 trim.rs.wvl 42
awk '{print}
     /^export$/ {print "    main,"}
     /^import Symbols/ {print "    empty_table,"}
     /^import Octets/ {print "    read_source,"}' "$lexer" | contract >lex.rs.wvl
cat >>lex.rs.wvl <<'WVL'
fn main()->Int needs {Input,State} {
    let blank=Levels_push(Levels_empty(),0);
    let stack=Levels_push(Levels_push(Levels_push(blank,2),4),6);
    let row=StateRow(0,1,stack,empty_table());
    let tokens=close_layout(row,read_source(buffer_new()));
    if Tokens_len(tokens)==4 && Token_kind(Tokens_get(tokens,0))==6
    && Token_kind(Tokens_get(tokens,2))==6 && Token_kind(Tokens_get(tokens,3))==7
    {42} else {0}
}
WVL
"$wvl" compile Lexer.main "$root"/stdlib/compiler/bytes.rs.wvl \
    "$root"/compiler/parser/*.rs.wvl "$root"/compiler/scanner/tree.rs.wvl \
    "$root"/compiler/symbols/table.rs.wvl lex.rs.wvl -o lexer.cjs
test "$(node lexer.cjs </dev/null)" = 42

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
    if "$wvl" web "${2:-SMT}" "$1" -o refused.mjs >log 2>&1; then
        echo "unexpected acceptance of $1" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq 'unsupported proof fragment' log || { echo "$1"; cat log; exit 1; }
}
# The actual LawSpec partial-application helper has both a record
# payload and an end parameter before its cursor.
{
    echo 'module LawTerms'
    echo 'export leading'
    sed -n '/^struct Field$/,/^}/p' "$root/stdlib/lawspec/structured/unit.rs.wvl"
    grep '^type Fields = Vec<Field>$' "$root/stdlib/lawspec/structured/unit.rs.wvl"
    sed -n '/^fn leading(/,/^}/p' "$root/stdlib/lawspec/structured/terms.rs.wvl" |
    awk '{ print }
        NR==1 {
            print "    requires {(0 <= i && i <= n) && n <= Fields_len(fs)}"
            print "    proves {Fields_len(result) == Fields_len(out) + (n - i)}"
        }'
} > leading.rs.wvl
"$wvl" web LawTerms leading.rs.wvl -o leading.mjs
kernel 9 leading.rs.wvl 42
rejectLeading() {
    sed "$2" leading.rs.wvl > "$1.rs.wvl"
    deny "$1.rs.wvl" LawTerms
    kernel 9 "$1.rs.wvl" 1
}
rejectLeading reverse 's/leading(fs, n, i + 1,/leading(fs, i + 1, n,/'
rejectLeading header 's/n: Int, i: Int/i: Int, n: Int/'
rejectLeading changeEnd 's/leading(fs, n,/leading(fs, n + 1,/'
rejectLeading wrongRead 's/Fields_get(fs, i)/Fields_get(fs, n)/'
rejectLeading changeStart 's/0 <= i/0 <= n/'
rejectLeading wrongDelta 's/n - i/i - n/'
reject() {
    sed "$2" combine.rs.wvl > "$1.rs.wvl"
    if test "$1" = indirect; then
        echo 'fn other(a:Words,b:Words,i:Int)->Words {a}' >> indirect.rs.wvl
    fi
    deny "$1.rs.wvl"
    kernel 5 "$1.rs.wvl" 1
}
reject lower 's/0 <= i/-1 <= i/'
reject upper 's/i <= Words_len(b)/i <= Words_len(a)/'
reject empty 's/0 <= i/i < 0/'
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
badDepth() {
    sed "$2" trim.rs.wvl > "$1.rs.wvl"
    deny "$1.rs.wvl" Lexer
    kernel 8 "$1.rs.wvl" 1
}
badDepth missing 's/Levels_len(acc) <=/0 <=/'
badDepth maximum 's/depth <= Levels_len(old)/depth <= Levels_len(acc)/'
badDepth wrong 's/Levels_len(result) == depth/Levels_len(result) == depth + 1/'
badDepth done 's/if Levels_len(acc)/if Levels_len(old)/'
badDepth original 's/^        acc$/        old/'
badDepth change 's/trim(old, depth,/trim(old, depth+1,/'
badDepth replaced 's/trim(old, depth,/trim(acc, depth,/'
badDepth old 's/Levels_push(acc/Levels_push(old/'
badDepth from 's/Levels_get(old/Levels_get(acc/'
badDepth end 's/Levels_get(old, Levels_len(acc))/Levels_get(old, depth)/'
badSlice() {
    sed "$2" lawCopy_List_Int32.rs.wvl > "$1.rs.wvl"
    deny "$1.rs.wvl" LawModel
    kernel I "$1.rs.wvl" 1
}
badSlice first 's/0 <= i/0 <= stop/'
badSlice order 's/i <= stop/stop <= i/'
badSlice past 's/stop <= List_Int32_len(xs)/stop <= List_Int32_len(out)/'
badSlice negative 's/0 <= i/-1 <= i/'
badSlice swapped 's/stop - i/i - stop/'
badSlice initial 's/List_Int32_len(out) +/List_Int32_len(xs) +/'
badSlice tooLate 's/if i >= stop/if i > stop/'
badSlice prefix 's/^        out$/        xs/'
badSlice restarted 's/^            xs,$/            out,/'
badSlice jumped 's/i + 1/i + 2/'
badSlice shrink 's/^            stop,$/            stop-1,/'
badSlice dest 's/List_Int32_push(out/List_Int32_push(xs/'
badSlice origin 's/List_Int32_get(xs/List_Int32_get(out/'
badSlice endpoint 's/List_Int32_get(xs, i)/List_Int32_get(xs, stop)/'
mkdir samples
cp leading.rs.wvl reverse.rs.wvl samples/
cp combine.rs.wvl skip.rs.wvl trim.rs.wvl end.rs.wvl samples/
cp lawCopy_List_Int32.rs.wvl endpoint.rs.wvl samples/
for view in rs py ex ml lisp law logo; do
    "$wvl" convert samples --to "$view" -o "$view" >log
    "$wvl" web SMT "$view/combine.$view.wvl" -o "$view.mjs"
    cmp "$view.mjs" combine.mjs
    deny "$view/skip.$view.wvl"
    "$wvl" web Lexer "$view/trim.$view.wvl" -o "$view-trim.mjs"
    cmp "$view-trim.mjs" trim.mjs
    deny "$view/end.$view.wvl" Lexer
    "$wvl" web LawModel "$view/lawCopy_List_Int32.$view.wvl" -o "$view-range.mjs"
    cmp "$view-range.mjs" lawCopy_List_Int32.mjs
    "$wvl" web LawTerms "$view/leading.$view.wvl" -o "$view-leading.mjs"
    cmp "$view-leading.mjs" leading.mjs
    deny "$view/reverse.$view.wvl" LawTerms
    deny "$view/endpoint.$view.wvl" LawModel
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {trim} from './trim.mjs'
import {leading} from './leading.mjs'
for(let length=0;length<=8;length++){
    const fields=Object.freeze(Array.from({length},(_,i)=>Object.freeze([String(i),'Text'])))
    const out=Object.freeze([Object.freeze(['start','Bool'])])
    for(let stop=-1;stop<=length+1;stop++)for(let i=-1;i<=length+1;i++){
        const call=()=>leading(fields,BigInt(stop),BigInt(i),out)
        if(0<=i && i<=stop && stop<=length)assert.deepEqual(call(),[...out,...fields.slice(i,stop)])
        else assert.throws(call,/requires failed/)
    }
}
for (let n=0;n<=12;n++) {
    const old=Object.freeze(Array.from({length:n},(_,i)=>BigInt(i)))
    for (let k=0;k<=n+1;k++) {
        const acc=Object.freeze(Array(k).fill(-1n))
        for (let depth=-1;depth<=n+1;depth++) {
            if (k<=depth && depth<=n) {
                assert.deepEqual(trim(old,BigInt(depth),acc),
                                 [...acc,...old.slice(k,depth)])
            } else {
                assert.throws(()=>trim(old,BigInt(depth),acc),/requires failed/)
            }
        }
    }
}
for (const [type,val] of [['Int32',-9n],['UInt32',13n],['Bool',false],['Text','א']]) {
    const name='lawCopy_List_'+type
    const run=(await import('./'+name+'.mjs'))[name]
    for (let n=0;n<=6;n++) {
        const xs=Object.freeze(Array.from({length:n},(_,i)=>type==='Text'?String(i)
            :type==='Bool'?!!(i%2):BigInt(i)))
        for (const out of [[],[val,val],xs]) {
            Object.freeze(out)
            for (let i=-1;i<=n+1;i++) for (let stop=-1;stop<=n+1;stop++) {
                const call=()=>run(xs,BigInt(i),BigInt(stop),out)
                if(i<0||i>stop||stop>n) assert.throws(call,/requires failed/)
                else assert.deepEqual(call(),[...out,...xs.slice(i,stop)])
            }
        }
    }
}
const cases={Int:[-(2n**63n),2n**63n-1n],Char:['🦭','Ω'],Bool:[true,false]}
for (const mod of ['append','bindSources','appendNames','lawAppend_List_Text',
                   'combine','full','concatValues',...Object.keys(cases)]) {
    const run=(await import('./'+mod+'.mjs'))[mod==='full'||mod in cases?'combine':mod]
    const [x,y]=mod==='concatValues'?cases.Int:cases[mod]??['שלום','🦭']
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
echo 'Compiler, Grammar and LawSpec copy lengths checked by induction and replayed'
