#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
parts=(stdlib/compiler/bytes.rs.wvl compiler/parser/*.rs.wvl
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl
    tests/verify/conditional_receipt.rs.wvl)
"$wvl" compile BranchReceipt.main "${parts[@]}" -o "$tmp/replay.cjs"
"$wvl" compile BranchReceipt.observe "${parts[@]}" -o "$tmp/observe.cjs"
cp tests/verify/conditional.rs.wvl "$tmp/source.rs.wvl"
cd "$tmp"
# Three digits for insert, selectRows and nested. 2 means independently
# verified, 1 rejected. An unexpected trust or replay answer gives 0.
kernel() {
    local actual
    actual=$(node replay.cjs < "$1")
    test "$actual" = "$2" || { echo "$1 got $actual, expected $2" >&2; exit 1; }
}
deny() {
    if "$wvl" web PickLength "$1" -o refused.mjs >log 2>&1; then
        echo "unexpected acceptance of $1" >&2; exit 1
    fi
    test ! -e refused.mjs
    grep -Fq "$2" log || { echo "$1"; cat log; exit 1; }
}
reject() {
    deny "$1" "$3"
    kernel "$1" "$2"
}
for type in Text Char Bool Int UInt; do
    sed "s/Text/$type/g" source.rs.wvl > "$type.rs.wvl"
    kernel "$type.rs.wvl" 222
    if test "$type" = UInt; then
        sed 's/^    insert,/    main, insert,/' UInt.rs.wvl > main.rs.wvl
        cat >>main.rs.wvl <<'WVL'
fn main()->Int{
    let x=to_uint(9223372036854775807);
    let a=Rows_empty();
    let b=insert(a,true,x);
    if Rows_len(insert(b,false,x))==1 && Rows_len(selectRows(a,b,true,false))==0
        && Rows_len(selectRows(a,b,false,true))==1
        && Rows_len(nested(a,b,false,x,true))==0
        && Rows_get(nested(a,b,true,x,true),0)==x {42} else {0}
}
WVL
        test "$("$wvl" run main.rs.wvl)" = 42
    else
        "$wvl" web PickLength "$type.rs.wvl" -o "$type.mjs"
    fi
done
sed 's/if first/if extra/g' source.rs.wvl > changed.rs.wvl
"$wvl" web PickLength changed.rs.wvl -o changed.mjs
kernel changed.rs.wvl 222
test "$({ cat source.rs.wvl; printf '\0'; cat changed.rs.wvl; } | node observe.cjs)" = 42
length='vector length proof failed'
selector='vector proof needs the same Boolean index selector'
sed 's/Rows_len(xs) + 1/Rows_len(xs) + 2/' source.rs.wvl > off.rs.wvl
reject off.rs.wvl 122 "$length"
sed 's/Rows_push(xs, x)/xs/' source.rs.wvl > missing.rs.wvl
reject missing.rs.wvl 122 "$length"
sed 's/^        xs$/        Rows_push(xs,x)/' source.rs.wvl > extra.rs.wvl
reject extra.rs.wvl 122 "$length"
sed 's/^    if first$/    if extra/' source.rs.wvl > wrong.rs.wvl
reject wrong.rs.wvl 212 "$selector"
sed 's/^            if first$/            if extra/' source.rs.wvl > wrong-claim.rs.wvl
reject wrong-claim.rs.wvl 212 "$selector"
sed 's/^        b$/        a/' source.rs.wvl > origin.rs.wvl
reject origin.rs.wvl 212 "$length"
sed 's/if first/if true/g' source.rs.wvl > constant.rs.wvl
reject constant.rs.wvl 212 "$selector"
sed 's/^        if inner$/        if outer/' source.rs.wvl > mixed.rs.wvl
reject mixed.rs.wvl 221 "$selector"
sed 's/let added = Rows_push(a, x)/let added = Rows_push(b, x)/' source.rs.wvl > lost.rs.wvl
reject lost.rs.wvl 221 "$length"
sed 's/^        Rows_empty()$/        a/' source.rs.wvl > not-empty.rs.wvl
reject not-empty.rs.wvl 221 "$length"
sed 's/if add/if testing(add)/g' source.rs.wvl > call.rs.wvl
echo 'fn testing(b:Bool)->Bool {b}' >>call.rs.wvl
reject call.rs.wvl 122 "$selector"
sed 's/Rows_len(xs) + 1/Rows_len(result) + 1/' source.rs.wvl > self.rs.wvl
reject self.rs.wvl 122 'unsupported vector proof fragment'
mkdir samples
cp source.rs.wvl wrong.rs.wvl samples/
for view in rs py ex ml lisp law logo; do
    "$wvl" convert samples --to "$view" -o "$view" >log
    "$wvl" web PickLength "$view/source.$view.wvl" -o "$view.mjs"
    cmp "$view.mjs" Text.mjs
    deny "$view/wrong.$view.wvl" "$selector"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
const cases={Text:['שלום','🦭'],Int:[-(2n**63n),2n**63n-1n],
             Char:['🦭','Ω'],Bool:[true,false]}
for (const [type,[x,y]] of Object.entries(cases)) {
    const {insert,selectRows,nested}=await import('./'+type+'.mjs')
    for (const [a,b] of [[[],[x]],[[x,y],[]],[Array(4096).fill(y),[x,y]]]) {
        for (const p of [false,true]) for (const q of [false,true]) {
            assert.deepEqual(insert(a,p,x), p?[...a,x]:a)
            assert.deepEqual(selectRows(a,b,p,q),p?a:b)
            assert.deepEqual(nested(a,b,p,x,q),p?(q?[...a,x]:b):[])
        }
    }
}
JS
echo 'Dependent branch lengths checked, specialized, replayed and mutated'

# Independently derive the index and the vector from a compound guard.
# The seven views must carry the same operators and binder ordering.
sed 's/if first/if first \&\& !extra/g' source.rs.wvl > compound.rs.wvl
sed 's/if first/if first || !extra/g' source.rs.wvl > either.rs.wvl
kernel compound.rs.wvl 222
kernel either.rs.wvl 222
test "$({ cat compound.rs.wvl; printf '\0'; cat either.rs.wvl; } | node observe.cjs)" = 42
sed 's/^    if first && !extra/    if first || !extra/' compound.rs.wvl > drift.rs.wvl
reject drift.rs.wvl 212 "$selector"
sed 's/!extra/true/g' compound.rs.wvl > constant-operand.rs.wvl
reject constant-operand.rs.wvl 212 "$selector"
sed 's/!extra/!other(extra)/g' compound.rs.wvl > impure.rs.wvl
echo 'fn other(b:Bool)->Bool {b}' >>impure.rs.wvl
reject impure.rs.wvl 212 "$selector"
for module in compound either; do
    "$wvl" web PickLength "$module.rs.wvl" -o "$module.mjs"
    for view in rs py ex ml lisp law logo; do
        "$wvl" convert "$module.rs.wvl" --to "$view" -o "$module-$view"
        "$wvl" verify --vector Rows --entry PickLength.selectRows \
            "$module-$view/$module.$view.wvl"
    done
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {selectRows as and} from './compound.mjs'
import {selectRows as or} from './either.mjs'
for(const p of [true,false])for(const q of [true,false]){
  for(const a of [[],['L'],['X','Y']])for(const b of [[],['R']]){
    assert.deepEqual(and(a,b,p,q), p&&!q?a:b)
    assert.deepEqual(or(a,b,p,q), p||!q?a:b)
  }
}
JS
echo 'Boolean combinations in dependent result indices passed.'
