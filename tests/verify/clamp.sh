#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile ClampReceipt.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/clamp_receipt.rs.wvl -o "$tmp/replay.cjs"
"$wvl" spec fmt --check tests/verify/clamp.lawspec
"$wvl" spec test tests/verify/clamp.lawspec --engine standalone --count 128 --seed 7331
for unit in clamp projection; do
    "$wvl" spec generate "tests/verify/$unit.lawspec" --target wavelet \
        -o "$tmp/$unit.rs.wvl"
done
numbers="$tmp/numbers.rs.wvl"
cp stdlib/lawspec/numbers.rs.wvl "$numbers"
for unit in applications collections; do
    "$wvl" spec generate "tests/lawspec/units/$unit.lawspec" --target wavelet \
        -o "$tmp/$unit.rs.wvl"
done
bash tests/verify/rejoin.sh "$wvl" "$tmp/collections.rs.wvl"
bash tests/verify/paired.sh "$wvl" "$tmp"
bash tests/verify/predicate.sh "$wvl" "$tmp/applications.rs.wvl"
# A handle is supplied by the binding author. Reuse the signed law
# with an opaque Counter payload and check the unannotated fallback.
{
    echo 'unit verify.handles'
    grep '^handle Counter$' tests/lawspec/units/counter.lawspec
    sed -n '/^law /,/^end law/p' tests/verify/clamp.lawspec |
        sed 's/List Text/List Counter/' | sed '/^end law/q'
    echo 'end unit'
} > "$tmp/handles.lawspec"
"$wvl" spec generate "$tmp/handles.lawspec" --target wavelet -o "$tmp/handles.rs.wvl"
grep -q '^fn lawCopy_List_Counter(' "$tmp/handles.rs.wvl"
if grep -q 'proves' "$tmp/handles.rs.wvl"; then
    echo 'Abstract handle assumed a concrete representation' >&2
    exit 1
fi
cd "$tmp"
# A 2 in each slot means that the kernel checked the actual helper
# application and normalized a concrete instance. A 1 means rejection.
kernel() {
    local got
    got=$({ printf '%s' "$1"; cat "$2"; } | node replay.cjs)
    test "$got" = "$3" || { echo "$2 replayed as $got, expected $3"; exit 1; }
}
for kind in Int32 UInt32 Bool Text; do
    model=projection.rs.wvl
    if [[ $kind == Text ]]; then model=clamp.rs.wvl; fi
    {
        echo "module LawModel"
        echo "export lawSlice_takeList_$kind,lawSlice_dropList_$kind"
        grep "^type List_$kind = " "$model"
        for name in lawCopy_List lawSlice_takeList lawSlice_dropList; do
            sed -n "/^fn ${name}_$kind(/,/^}/p" "$model"
        done
    } > "$kind.rs.wvl"
    "$wvl" web LawModel "$kind.rs.wvl" -o "$kind.mjs"
    kernel "${kind:0:1}" "$kind.rs.wvl" 22
done
# Naming is immaterial. The callee may be declared below its callers.
sed '/^fn lawCopy_/,/^}/d' Int32.rs.wvl > callers.rs.wvl
sed -n '/^fn lawCopy_/,/^}/p' Int32.rs.wvl > helper.rs.wvl
cat callers.rs.wvl helper.rs.wvl | sed 's/lawCopy_List_Int32/another/g' > later.rs.wvl
"$wvl" web LawModel later.rs.wvl -o later.mjs
kernel I later.rs.wvl 22
deny() {
    if "$wvl" web LawModel "$1" -o bad.mjs >log 2>&1; then
        echo "unexpected acceptance of $1" >&2
        exit 1
    fi
    test ! -e bad.mjs
    grep -q 'proof fragment' log || { echo "$1"; cat log; exit 1; }
}
# Existing LawSpec consumers. The application uses a local enum, the
# collections suite a local pair with a nested imported Exact value.
# The checker never needs to compare any of the elements.
for kind in Switch Pair_6_UInt16_UInt64; do
    source=applications.rs.wvl
    args=("$kind.rs.wvl")
    if [[ $kind == Pair* ]]; then
        source=collections.rs.wvl
        args=("$numbers" "$kind.rs.wvl")
    fi
    {
        echo 'module LawModel'
        if [[ $kind == Pair* ]]; then echo 'import LawNumbers (Exact)'; fi
        echo "export lawSlice_takeList_$kind,lawSlice_dropList_$kind"
        if [[ $kind == Switch ]]; then
            sed -n '/^enum Data_Switch$/,/^}/p' "$source"
        else
            sed -n "/^struct $kind$/,/^}/p" "$source"
        fi
        grep "^type List_$kind = " "$source"
        for name in lawAppend_List lawCopy_List lawSlice_takeList lawSlice_dropList; do
            sed -n "/^fn ${name}_$kind(/,/^}/p" "$source" > part
            grep -q '^    proves' part || { echo "$name $kind unverified"; exit 1; }
            cat part
        done
    } > "$kind.rs.wvl"
    "$wvl" web LawModel "${args[@]}" -o "$kind.mjs"
done
# Replay the actual pair helpers against a complete second source.
pair=Pair_6_UInt16_UInt64.rs.wvl
linked() {
    local got
    got=$({ printf P; cat "$1"; printf '\0'; cat "$2"; } | node replay.cjs)
    test "$got" = "$3" || { echo "$1 with $2 replayed as $got, expected $3"; exit 1; }
}
layout() {
    local got
    "$wvl" web LawModel "$2" "$1" -o "$4.mjs"
    got=$({ printf D; cat "$pair"; printf '\0'; cat "$numbers"
           printf '\0'; cat "$1"; printf '\0'; cat "$2"; } | node replay.cjs)
    test "$got" = "$3" || { echo "layout $4 got $got expected $3"; exit 1; }
}
linked "$pair" "$numbers" 22
# Both sides still prove the same abstract statement. A layout or
# module change must invalidate the old receipt, a comment must not.
sed 's/digits/numerals/g' "$numbers" > digits.rs.wvl
sed 's/second: Exact/tail: Exact/' "$pair" > second.rs.wvl
sed 's/module LawNumbers/module Decimal/' "$numbers" > decimal.rs.wvl
sed 's/import LawNumbers/import Decimal/' "$pair" > another.rs.wvl
{ echo '// Presentation only.'; cat "$numbers"; } > notes.rs.wvl
layout "$pair" digits.rs.wvl 42 digits
layout second.rs.wvl "$numbers" 42 second
layout another.rs.wvl decimal.rs.wvl 42 origin
layout "$pair" notes.rs.wvl 21 notes
linked "$pair" decimal.rs.wvl 11
linked another.rs.wvl "$numbers" 11
sed '/^    Exact,$/d' "$numbers" > private.rs.wvl
linked "$pair" private.rs.wvl 11
sed '/^    Exact,$/p' "$numbers" > dup-export.rs.wvl
linked "$pair" dup-export.rs.wvl 11
sed 's/digits: Text/negative: Bool/' "$numbers" > dup-field.rs.wvl
linked "$pair" dup-field.rs.wvl 11
sed 's/digits: Text/digits: Float64/' "$numbers" > unsupported-field.rs.wvl
linked "$pair" unsupported-field.rs.wvl 11
sed 's/second: Exact/second: Int/' "$pair" > unused.rs.wvl
linked unused.rs.wvl "$numbers" 11
sed 's/second: Exact/second: Missing/' "$pair" > missing.rs.wvl
linked missing.rs.wvl "$numbers" 11
sed '/^    Exact$/s/Exact/Exact, exact/' "$pair" > extra.rs.wvl
# An explicitly exported, unambiguous function may accompany the
# imported record. It cannot supply any operation in the proof.
linked extra.rs.wvl "$numbers" 22
linked collections.rs.wvl "$numbers" 22
ambiguous() {
    local file="ambiguous-$1.rs.wvl"
    sed "$2" collections.rs.wvl > "$file"
    if cmp -s collections.rs.wvl "$file"; then echo "empty mutation $1"; exit 1; fi
    linked "$file" "$numbers" 11
}
ambiguous dup-import '/^    exact,$/p'
ambiguous private 's/^    exact,$/    trim,/'
ambiguous missing 's/^    exact,$/    noSuchFunction,/'
ambiguous case 's/^    LawFails,$/    lawCopy_List_Pair_6_UInt16_UInt64,/'
ambiguous operation 's/^    LawFails,$/    List_Pair_6_UInt16_UInt64_get,/'
ambiguous provider 's/^    LawFails,$/    Exact_digits,/'
ambiguous constructor 's/^    LawFails,$/    Pair_6_UInt16_UInt64,/'
ambiguous matcher 's/^    LawFails,$/    match_Data_Key,/'
ambiguous setter 's/^    LawFails,$/    with_Data_Key_index,/'
ambiguous alias '/^type List_Pair_6_UInt16_UInt64 =/p'
ambiguous helper '/^fn lawCopy_List_Pair_6_UInt16_UInt64(/,/^}/H;$G'
ambiguous record '/^struct Pair_6_UInt16_UInt64$/,/^}/H;/^enum LawVerdict$/{x;p;x;}'

cp "$pair" collision.rs.wvl
echo 'fn Exact_digits(x: Int) -> Int {x}' >> collision.rs.wvl
linked collision.rs.wvl "$numbers" 11
sed '/^fn lawCopy_/,/^}/s/i + 1/i + 2/' "$pair" > linked-skip.rs.wvl
linked linked-skip.rs.wvl "$numbers" 11
sed '/^fn lawSlice_take/,/^}/s/count > size/count < size/' "$pair" > bad-split.rs.wvl
linked bad-split.rs.wvl "$numbers" 12
kernel S Switch.rs.wvl 22
# Use the very same local copy routine over a simple closed record.
sed '/^enum Data_Switch$/,/^}/c\
struct Data_Switch { ordinal: Int, on: Bool }
' Switch.rs.wvl > record.rs.wvl
"$wvl" web LawModel record.rs.wvl -o record.mjs
kernel S record.rs.wvl 22
# A renamed layout must still compile and produce the same abstract
# terms. Check receipt substitution in both directions on all four
# helpers. N preserves the layout. L changes it.
localPair() {
    local got
    "$wvl" web LawModel "$2" -o "$2.mjs"
    got=$({ printf %s "$3"; cat "$1"; printf '\0'; cat "$2"; } | node replay.cjs)
    test "$got" = 42 || { echo "layout $1 and $2 replayed as $got"; exit 1; }
}
localPair Switch.rs.wvl record.rs.wvl L
sed 's/Tag_On/Tag_Renamed/' Switch.rs.wvl > renamed-case.rs.wvl
localPair Switch.rs.wvl renamed-case.rs.wvl L
sed 's/Tag_On/Temp/;s/Tag_Off/Tag_On/;s/Temp/Tag_Off/' Switch.rs.wvl > case-order.rs.wvl
localPair Switch.rs.wvl case-order.rs.wvl L
sed 's/ordinal:/number:/' record.rs.wvl > renamed-field.rs.wvl
localPair record.rs.wvl renamed-field.rs.wvl L
sed 's/ordinal: Int/ordinal: Text/' record.rs.wvl > retyped.rs.wvl
localPair record.rs.wvl retyped.rs.wvl L
sed 's/ordinal: Int/Temp/;s/on: Bool/ordinal: Int/;s/Temp/on: Bool/' record.rs.wvl > field-order.rs.wvl
localPair record.rs.wvl field-order.rs.wvl L
awk '
    /^type List_Switch =/ {next}
    /^enum Data_Switch$/ {print "type List_Switch = Vec<Data_Switch>"}
    {print}
' Switch.rs.wvl > alias-first.rs.wvl
localPair Switch.rs.wvl alias-first.rs.wvl N
{ echo '// layout unchanged'; cat record.rs.wvl; } > noted-local.rs.wvl
localPair record.rs.wvl noted-local.rs.wvl N
# Same length but fabricated payload. Ordinary execution is well typed.
sed '/^fn lawCopy_List_Switch(/,/^}/s/List_Switch_get(xs, i)/Tag_Off()/' \
    Switch.rs.wvl > fabricate.rs.wvl
sed '/^    proves$/,/^    }$/d' fabricate.rs.wvl > ordinary.rs.wvl
"$wvl" web LawModel ordinary.rs.wvl -o ordinary.mjs
deny fabricate.rs.wvl
kernel S fabricate.rs.wvl 11
# Require the real local payload, and reject constructor collisions.
sed '/^enum Data_Switch$/,/^}/d' Switch.rs.wvl > absent.rs.wvl
kernel S absent.rs.wvl 11
for shadow in List_Switch_len List_Switch_concat lawCopy_List_Switch Tag_On; do
    sed "s/Tag_Off/$shadow/" Switch.rs.wvl > conflict.rs.wvl
    kernel S conflict.rs.wvl 11
done
# No general extension to arbitrary functions over enum vectors.
sed '/^fn lawSlice_takeList_Switch(/,/^}/d' Switch.rs.wvl > direct.rs.wvl
cat >>direct.rs.wvl <<'WVL'
fn lawSlice_takeList_Switch(xs:List_Switch)->List_Switch
    proves {List_Switch_len(result)==List_Switch_len(xs)} {xs}
WVL
deny direct.rs.wvl
kernel S direct.rs.wvl 12
# An adapter may export both declarations. Imported declarations are
# checked by the compiler only. Single-source replay stays closed.
{
    echo 'module Payload'
    echo 'export Data_Switch,List_Switch'
    sed -n '/^enum Data_Switch$/,/^}/p' Switch.rs.wvl
    grep '^type List_Switch = ' Switch.rs.wvl
} > payload.rs.wvl
sed '/^module LawModel/a\
import Payload (Data_Switch,List_Switch)
    /^type List_Switch = /d
' absent.rs.wvl > remote.rs.wvl
# Importing only the vector gives the ordinary calls their types, but
# the proof rule cannot recover the element layout.
sed 's/Payload (Data_Switch,List_Switch)/Payload (List_Switch)/' \
    remote.rs.wvl > no-layout.rs.wvl
grep -q '^import Payload (List_Switch)$' no-layout.rs.wvl
"$wvl" web LawModel payload.rs.wvl remote.rs.wvl -o remote.mjs
kernel S remote.rs.wvl 11
sed '/^    proves$/,/^    }$/d' no-layout.rs.wvl > no-proof.rs.wvl
"$wvl" web LawModel payload.rs.wvl no-proof.rs.wvl -o no-proof.mjs
if "$wvl" web LawModel payload.rs.wvl no-layout.rs.wvl -o unsupported.mjs >log 2>&1; then
    echo 'Missing element layout supplied a proof' >&2
    exit 1
fi
grep -q 'proof fragment' log || { cat log; exit 1; }
test ! -e unsupported.mjs
reject() {
    sed "$3" Int32.rs.wvl > "$1.rs.wvl"
    deny "$1.rs.wvl"
    kernel I "$1.rs.wvl" "$2"
}
reject lower 11 's/let n = if count < 0/let n = if count < -1/'
reject upper 11 's/if count > size/if count < size/'
reject swap 11 's/^            size$/            count/'
reject sign 11 's/^        0$/        1/'
reject input 11 's/let size = List_Int32_len(xs)/let size = 1/'
reject below 11 's/^                0$/                1/'
reject over 11 's/count > List_Int32_len(xs)/count < List_Int32_len(xs)/'
reject endpoint 12 's/xs, 0, n,/xs, 0, size,/'
reject bypass 12 's/xs, 0, n,/xs, 0, count,/'
reject origin 12 's/xs, 0, n,/List_Int32_empty(), 0, n,/'
reject backwards 21 's/xs, n, size,/xs, size, n,/'
reject receiver 21 's/xs, n, size, List_Int32_empty()/xs, n, size, xs/'
reject subtraction 21 's/List_Int32_len(xs) - (/List_Int32_len(xs) + (/'
reject step 11 's/i + 1/i + 2/'
reject badcopy 11 's/stop - i/i - stop/'
# Standalone bounds may use either formal order. These callers still
# pass the cursor before the end. Flipping the helper's convention
# alone must invalidate both claims even though the helper is correct.
awk '
    /i: Int, stop: Int/ {sub("i: Int, stop: Int", "stop: Int, i: Int")}
    /^            i \+ 1,$/ { print "            stop,"; next }
    /^            stop,$/ { print "            i + 1,"; next }
    {print}
' helper.rs.wvl > reordered.rs.wvl
{
    echo 'module LawModel'
    echo 'export lawCopy_List_Int32'
    grep '^type List_Int32 =' Int32.rs.wvl
    cat reordered.rs.wvl
} > order.rs.wvl
"$wvl" web LawModel order.rs.wvl -o order.mjs
cat callers.rs.wvl reordered.rs.wvl > mismatched.rs.wvl
deny mismatched.rs.wvl
kernel I mismatched.rs.wvl 11
# Same signature and spelling, no proof, no copy. Neither path may
# trust an otherwise well-typed call to this replacement.
cp callers.rs.wvl fake.rs.wvl
cat >>fake.rs.wvl <<'WVL'
fn lawCopy_List_Int32(xs:List_Int32,i:Int,stop:Int,out:List_Int32)->List_Int32 {
    out
}
WVL
deny fake.rs.wvl
kernel I fake.rs.wvl 11
kernel I callers.rs.wvl 11
# Imported helpers are outside this rule. Ordinary compilation succeeds
# without the callers' claims, using the same imported, valid implementation.
{
    printf 'module Separate\nexport List_Int32,lawCopy_List_Int32\n'
    grep '^type List_Int32 =' Int32.rs.wvl
    cat helper.rs.wvl
} >separate.rs.wvl
{
    printf 'module LawModel\nimport Separate (List_Int32,lawCopy_List_Int32)\n'
    printf 'export lawSlice_takeList_Int32,lawSlice_dropList_Int32\n'
    sed -n '/^fn lawSlice_/,/^}/p' callers.rs.wvl
} >imports.rs.wvl
sed '/^    proves$/,/^    }$/d' imports.rs.wvl > stripped.rs.wvl
"$wvl" web LawModel separate.rs.wvl stripped.rs.wvl -o external.mjs
if "$wvl" web LawModel separate.rs.wvl imports.rs.wvl -o imported.mjs >log 2>&1; then
    echo 'Imported helper unexpectedly supplied a proof' >&2
    exit 1
fi
test ! -e imported.mjs
grep -q 'proof fragment' log || { cat log; exit 1; }
kernel I imports.rs.wvl 11
mkdir samples
cp Int32.rs.wvl fake.rs.wvl endpoint.rs.wvl samples/
for v in rs py ml ex lisp law logo; do
    "$wvl" convert samples --to "$v" -o "$v" >log
    "$wvl" web LawModel "$v/Int32.$v.wvl" -o "$v.mjs"
    cmp "$v.mjs" Int32.mjs
    deny "$v/fake.$v.wvl"
    deny "$v/endpoint.$v.wvl"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
for (const kind of ['Int32','UInt32','Bool','Text']) {
    const m=await import('./'+kind+'.mjs')
    const take=m['lawSlice_takeList_'+kind],drop=m['lawSlice_dropList_'+kind]
    for(let size=0;size<10;size++) {
        const xs=Object.freeze(Array.from({length:size},(_,i)=>
            kind==='Text'?String(i):kind==='Bool'?!!(i%2):BigInt(i)))
        const counts=[-(2n**63n),2n**63n-1n,...Array.from(
            {length:size+3},(_,i)=>BigInt(i-1))]
        for(const count of counts) {
            const split=count<0n?0:count>size?size:Number(count)
            assert.deepEqual(take(count,xs),xs.slice(0,split))
            assert.deepEqual(drop(count,xs),xs.slice(split))
        }
    }
}
JS
echo 'Clamped callers and actual copy proofs checked across scalar and local data projections'
