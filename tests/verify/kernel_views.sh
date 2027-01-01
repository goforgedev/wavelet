#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
"$wvl" compile ViewReplayTest.main stdlib/compiler/{bytes,tokens,types,java}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/scanner/{tree,lex}.rs.wvl \
    compiler/views/{stream,infix,decl,prefix,logo,lisp,extra,unit}.rs.wvl \
    compiler/symbols/table.rs.wvl compiler/resolve/{scope,imports}.rs.wvl \
    compiler/driver/{files,links,run,flat}.rs.wvl compiler/format/*.rs.wvl \
    compiler/convert/*.rs.wvl compiler/kernel/{term,reduce,infer,replay}.rs.wvl \
    compiler/kernel/{affine,boolean,vector,views,boolean_views,vector_views}.rs.wvl \
    tests/verify/kernel_views.rs.wvl -o "$tmp/check.cjs"
mkdir "$tmp/src"
cp tests/verify/{flag,vector_values,other_index}.rs.wvl "$tmp/src/"
# Use the same checked Octets.at declaration as the runtime gate.
{
    echo 'module Octets'
    echo 'export at'
    sed -n '/^fn at(/,/^}/p' stdlib/compiler/bytes.rs.wvl |
        awk -f tests/verify/octets.awk
} > "$tmp/src/octet.rs.wvl"
"$wvl" format "$tmp/src/octet.rs.wvl"
sed 's/i < byte_len/i <= byte_len/' "$tmp/src/octet.rs.wvl" > "$tmp/src/overrun.rs.wvl"
sed 's/result == -1/result == 0/' "$tmp/src/octet.rs.wvl" > "$tmp/src/wrongmissing.rs.wvl"
# The endpoint theorem quantifies over arbitrary decisions, but
# its receipt still identifies which predicate the caller used.
awk -f tests/verify/scan.awk stdlib/lawspec/dialects.rs.wvl >"$tmp/src/first.rs.wvl"
"$wvl" format "$tmp/src/first.rs.wvl"
sed 's/i < limit/i <= limit/' "$tmp/src/first.rs.wvl" >"$tmp/src/unsafeend.rs.wvl"
sed 's/== 32/== 31/' "$tmp/src/first.rs.wvl" >"$tmp/src/newcode.rs.wvl"
awk -f tests/verify/ascii.awk compiler/interfaces/literals.rs.wvl >"$tmp/src/ascii.rs.wvl"
{
    sed 's/^export asciiEnd$/export asciiEnd, escapeWindow/' "$tmp/src/ascii.rs.wvl"
    awk -f tests/verify/window.awk compiler/interfaces/literals.rs.wvl
} >"$tmp/src/window.rs.wvl"
{
    sed 's/^export asciiEnd$/export asciiEnd, escapeWindow/' "$tmp/src/ascii.rs.wvl"
    awk -v strict=1 -f tests/verify/window.awk compiler/interfaces/literals.rs.wvl
} >"$tmp/src/progress.rs.wvl"
"$wvl" format "$tmp/src/"{ascii,window,progress}.rs.wvl
{
    echo 'module InterfaceLiterals'
    echo 'export paddedOctets'
    awk -f tests/verify/padded.awk compiler/interfaces/literals.rs.wvl
} >"$tmp/src/padded.rs.wvl"
"$wvl" format "$tmp/src/padded.rs.wvl"
sed 's/" "/""/' "$tmp/src/padded.rs.wvl" > "$tmp/src/unpadded.rs.wvl"
sed 's/<= 10/<= 9/' "$tmp/src/padded.rs.wvl" > "$tmp/src/shortpad.rs.wvl"
bash tests/verify/prepared.sh >"$tmp/src/prepared.rs.wvl"
"$wvl" format "$tmp/src/prepared.rs.wvl"
sed '/^fn escapeWindow(/,/^}/s/== 92/== 91/' "$tmp/src/prepared.rs.wvl" > "$tmp/src/premise.rs.wvl"
sed '/^fn paddedOctets(/,/^}/s/<= 10/<= 9/' "$tmp/src/prepared.rs.wvl" > "$tmp/src/narrower.rs.wvl"
sed 's/== 92/== 91/' "$tmp/src/prepared.rs.wvl" > "$tmp/src/newstart.rs.wvl"
sed '/^fn paddedOctets(/,/^}/s/<= 10/<= 11/' "$tmp/src/prepared.rs.wvl" > "$tmp/src/room.rs.wvl"
sed 's/> 127/> 91/' "$tmp/src/progress.rs.wvl" > "$tmp/src/stopped.rs.wvl"
sed 's/== 92/== 91/' "$tmp/src/progress.rs.wvl" > "$tmp/src/newfirst.rs.wvl"
sed 's/9223372036854775807 - 10/9223372036854775807 - 9/' "$tmp/src/window.rs.wvl" > "$tmp/src/overflow.rs.wvl"
sed 's/> 127/> 126/' "$tmp/src/window.rs.wvl" > "$tmp/src/othercut.rs.wvl"
sed 's/i >= byte_len(src) || //' "$tmp/src/ascii.rs.wvl" >"$tmp/src/unclipped.rs.wvl"
sed 's/> 127/> 126/' "$tmp/src/ascii.rs.wvl" >"$tmp/src/newcut.rs.wvl"
# The first change preserves the classified set. The second is wrong
# only below the byte range. The third is a different valid classifier.
{
    echo 'module Octets'
    echo 'export digit'
    sed -n '/^fn digit(/,/^}/p' stdlib/compiler/bytes.rs.wvl |
        awk -f tests/verify/classifiers.awk
} > "$tmp/src/digit.rs.wvl"
"$wvl" format "$tmp/src/digit.rs.wvl"
sed 's/b >= 48/b > 47/' "$tmp/src/digit.rs.wvl" > "$tmp/src/openbound.rs.wvl"
sed 's/b <= 57/b <= 57 || b < 0/' "$tmp/src/digit.rs.wvl" > "$tmp/src/negative.rs.wvl"
sed 's/b <= 57/b <= 56/;s/b < 58/b < 57/' "$tmp/src/digit.rs.wvl" > "$tmp/src/narrow.rs.wvl"
if cmp -s "$tmp/src/digit.rs.wvl" "$tmp/src/openbound.rs.wvl"; then
    echo "unchanged open-bound candidate" >&2; exit 1
fi
# A shifted operator claim fails. Shifting both sides or permuting
# the parameter order must produce a different, valid receipt.
{
    echo 'module Octets'
    echo 'export op_pair, comment'
    sed -n '/^fn op_pair(/,/^}/p; /^fn comment(/,/^}/p' stdlib/compiler/bytes.rs.wvl |
        awk -f tests/verify/classifiers.awk
} >"$tmp/src/markers.rs.wvl"
"$wvl" format "$tmp/src/markers.rs.wvl"
sed 's/a == 45 || a == 124/a == 45 || a == 125/' "$tmp/src/markers.rs.wvl" >"$tmp/src/shifted.rs.wvl"
sed 's/124/125/g' "$tmp/src/markers.rs.wvl" >"$tmp/src/both.rs.wvl"
sed 's/op_pair(a: Int, b: Int)/op_pair(b: Int, a: Int)/' "$tmp/src/markers.rs.wvl" >"$tmp/src/reordered.rs.wvl"
sed 's/style == 2 || style == 5/style == 2 || style == 2/' "$tmp/src/markers.rs.wvl" >"$tmp/src/omitted.rs.wvl"
# The binder name, vector alias and helper bodies stay fixed. Vary the
# layout without changing the abstract proof or its expected type.
"$wvl" spec generate tests/lawspec/units/applications.lawspec --target wavelet \
    -o "$tmp/apps.rs.wvl"
{
    echo 'module LawModel'
    echo 'export lawSlice_takeList_Switch'
    sed -n '/^enum Data_Switch$/,/^}/p' "$tmp/apps.rs.wvl"
    grep '^type List_Switch = ' "$tmp/apps.rs.wvl"
    for op in lawCopy_List lawSlice_takeList; do
        sed -n "/^fn ${op}_Switch(/,/^}/p" "$tmp/apps.rs.wvl"
    done
} >"$tmp/src/payload.rs.wvl"
sed 's/Tag_On/Tag_Renamed/' "$tmp/src/payload.rs.wvl" > "$tmp/src/renamedcase.rs.wvl"
sed '/^enum Data_Switch$/,/^}/c\
struct Data_Switch { ordinal: Int, on: Bool }
' "$tmp/src/payload.rs.wvl" >"$tmp/src/record.rs.wvl"
sed 's/ordinal: Int/ordinal: Text/' "$tmp/src/record.rs.wvl" >"$tmp/src/retyped.rs.wvl"
# Express all three checked recursive loops under the very same
# module, operation, vector alias and element type. Each proves a
# different length law, so the kernel must refuse a swapped receipt.
{
    printf 'module Lexer\nexport trim\ntype Levels = Vec<Int>\n'
    sed -n '/^fn trim(/,/^}/p' compiler/scanner/lex.rs.wvl | awk '
        {print}
        NR==1 {
            print "requires {Levels_len(acc)<=depth && depth<=Levels_len(old)}"
            print "proves {Levels_len(result)==depth}"
        }'
} >"$tmp/src/trim.rs.wvl"
{
    printf 'module Lexer\nexport trim\ntype Levels = Vec<Int>\n'
    sed -n '/^fn concatValues(/,/^}/p' stdlib/parsing/grammar.rs.wvl |
        sed 's/concatValues/trim/g;s/Values/Levels/g' | awk '
        {print}
        NR==1 {
            print "requires {0<=i && i<=Levels_len(right)}"
            print "proves {Levels_len(result)==Levels_len(left)+(Levels_len(right)-i)}"
        }'
} >"$tmp/src/concat.rs.wvl"
sed 's/Levels_get(old, Levels_len(acc))/Levels_get(old, depth)/' \
    "$tmp/src/trim.rs.wvl" > "$tmp/src/past.rs.wvl"
"$wvl" spec generate tests/verify/projection.lawspec --target wavelet \
    -o "$tmp/model.rs.wvl"
{
    printf 'module Lexer\nexport trim\ntype Levels = Vec<Int>\n'
    sed -n '/^fn lawCopy_List_Int32(/,/^}/p' "$tmp/model.rs.wvl" |
        sed 's/lawCopy_List_Int32/trim/g;s/List_Int32/Levels/g'
} > "$tmp/src/range.rs.wvl"
sed 's/stop - i/i - stop/' "$tmp/src/range.rs.wvl" > "$tmp/src/backward.rs.wvl"
# Callers use the same operation label, vector alias and signature.
# The converted module must include its actual proof-bearing callee.
for op in take drop; do
    {
        printf 'module Lexer\nexport trim\ntype Levels = Vec<Int>\n'
        sed -n '/^fn lawCopy_List_Int32(/,/^}/p' "$tmp/model.rs.wvl" |
            sed 's/lawCopy_List_Int32/part/g;s/List_Int32/Levels/g'
        sed -n "/^fn lawSlice_${op}List_Int32(/,/^}/p" "$tmp/model.rs.wvl" |
            sed "s/lawSlice_${op}List_Int32/trim/g;s/lawCopy_List_Int32/part/g;s/List_Int32/Levels/g"
    } > "$tmp/src/$op.rs.wvl"
done
sed 's/part(/slicePart(/g' "$tmp/src/take.rs.wvl" > "$tmp/src/rename.rs.wvl"
sed 's/let n = if count < 0/let n = if count < 2/' \
    "$tmp/src/take.rs.wvl" > "$tmp/src/modified.rs.wvl"
sed '/^fn part(/,/^}/d' "$tmp/src/take.rs.wvl" > "$tmp/src/stub.rs.wvl"
echo 'fn part(xs:Levels,i:Int,stop:Int,out:Levels)->Levels {out}' >> "$tmp/src/stub.rs.wvl"
cd "$tmp"
sed 's/!denied/denied/' src/flag.rs.wvl >src/false.rs.wvl
sed 's/result == (left && !right)/result == left/;s/!denied/left/' src/flag.rs.wvl >src/changed.rs.wvl
sed 's/Items_set(xs, i, x)/Items_set(xs, i, y)/' src/vector_values.rs.wvl >src/wrong.rs.wvl
sed 's/Items_set(xs, i, x)/Items_set(xs, i, y)/;s/Items_get(result, i) == x/Items_get(result, i) == y/' src/vector_values.rs.wvl >src/other.rs.wvl
# The first variant reads the wrong position. The second is a valid
# restriction to one order, which must change the proof.
sed 's/Items_set(xs, i, x), j/Items_set(xs, i, x), i/' src/other_index.rs.wvl >src/touched.rs.wvl
sed 's/i != j/i < j/' src/other_index.rs.wvl >src/ordered.rs.wvl
echo '{"version":1,"readers":{"input":"pair"}}' >allow.json
check() {
    local base=flag result
    if [[ $1 == C ]]; then base=${5:-trim}; fi
    if [[ $1 == P || $1 == M ]]; then base=markers; fi
    if [[ $1 == D ]]; then base=digit; fi
    if [[ $1 == S ]]; then base=${5:-payload}; fi
    if [[ $1 == E ]]; then base=${5:-window}; fi
    if [[ $1 == J ]]; then base=padded; fi
    if [[ $1 == K ]]; then base=prepared; fi
    if [[ $1 == A ]]; then base=ascii; fi
    if [[ $1 == W ]]; then base=first; fi
    if [[ $1 == O ]]; then base=octet; fi
    if [[ $1 == V ]]; then base=vector_values; fi
    if [[ $1 == R ]]; then base=other_index; fi
    { printf '%s%s\0' "$1" "$2"; cat "src/$base.rs.wvl"; printf '\0'; cat "$3"; } >pair
    result=$(node --stack-size=4000 check.cjs --grants allow.json)
    test "$result" = "$4" || { echo "view $2 source $3 got $result expected $4" >&2; exit 1; }
}
# A real library module can exceed the JS recursion limit. Force an
# exact midpoint inside a scalar in a comment, then corrupt either
# side and the final byte. No malformed source may acquire evidence.
node --input-type=module <<'JS'
import fs from 'node:fs'
const source=Buffer.alloc(65536,32)
const flag=fs.readFileSync('src/flag.rs.wvl')
flag.copy(source)
for(let i=512;i<source.length;i+=64){
    source.write('//',i)
    source[i+63]=10
}
const mid=source.length/2
source.write('🐢π日',mid-1)
fs.writeFileSync('large',source)
for(const [name,pos,bytes] of [
    ['overlong',1026,[192,128]],
    ['surrogate',mid+3,[237,160,128]],
    ['continuation',mid,[192]],
    ['outofrange',mid-1,[244,144,128,128]],
    ['truncated',source.length-1,[225]]
]){
    const invalid=Buffer.from(source)
    invalid.set(bytes,pos)
    fs.writeFileSync(name,invalid)
}
JS
check B rs large 42
for input in overlong surrogate continuation outofrange truncated; do
    check B rs "$input" 1
done
echo 'Checked a 64 KiB module across a split scalar and five invalid UTF-8 controls'
for view in rs py ml ex lisp law logo canonical java; do
    suffix=.$view
    if test "$view" = canonical; then suffix=; fi
    "$wvl" convert src --to "$view" -o "$view" >log
    check B "$view" "$view/flag${suffix}.wvl" 42
    check D "$view" "$view/digit${suffix}.wvl" 42
    check D "$view" "$view/openbound${suffix}.wvl" 42
    check D "$view" "$view/negative${suffix}.wvl" 1
    check D "$view" "$view/narrow${suffix}.wvl" 2
    check P "$view" "$view/markers${suffix}.wvl" 42
    check P "$view" "$view/shifted${suffix}.wvl" 1
    check P "$view" "$view/both${suffix}.wvl" 2
    check P "$view" "$view/reordered${suffix}.wvl" 2
    check M "$view" "$view/markers${suffix}.wvl" 42
    check M "$view" "$view/omitted${suffix}.wvl" 1
    check V "$view" "$view/vector_values${suffix}.wvl" 42
    check B "$view" "$view/false${suffix}.wvl" 1
    check V "$view" "$view/wrong${suffix}.wvl" 1
    check B "$view" "$view/changed${suffix}.wvl" 2
    check V "$view" "$view/other${suffix}.wvl" 2
    check S "$view" "$view/payload${suffix}.wvl" 42
    check S "$view" "$view/renamedcase${suffix}.wvl" 2
    check S "$view" "$view/record${suffix}.wvl" 42 record
    check S "$view" "$view/retyped${suffix}.wvl" 2 record
    check E "$view" "$view/window${suffix}.wvl" 42
    check E "$view" "$view/overflow${suffix}.wvl" 1
    check E "$view" "$view/othercut${suffix}.wvl" 2
    check E "$view" "$view/progress${suffix}.wvl" 42 progress
    check E "$view" "$view/stopped${suffix}.wvl" 1 progress
    check E "$view" "$view/newfirst${suffix}.wvl" 2 progress
    check J "$view" "$view/padded${suffix}.wvl" 42
    check J "$view" "$view/unpadded${suffix}.wvl" 1
    check J "$view" "$view/shortpad${suffix}.wvl" 2
    check K "$view" "$view/prepared${suffix}.wvl" 42
    check K "$view" "$view/premise${suffix}.wvl" 1
    check K "$view" "$view/narrower${suffix}.wvl" 1
    check K "$view" "$view/newstart${suffix}.wvl" 2
    check K "$view" "$view/room${suffix}.wvl" 2
    check A "$view" "$view/ascii${suffix}.wvl" 42
    check A "$view" "$view/unclipped${suffix}.wvl" 1
    check A "$view" "$view/newcut${suffix}.wvl" 2
    check W "$view" "$view/first${suffix}.wvl" 42
    check W "$view" "$view/unsafeend${suffix}.wvl" 1
    check W "$view" "$view/newcode${suffix}.wvl" 2
    check O "$view" "$view/octet${suffix}.wvl" 42
    check O "$view" "$view/overrun${suffix}.wvl" 1
    check O "$view" "$view/wrongmissing${suffix}.wvl" 1
    check R "$view" "$view/other_index${suffix}.wvl" 42
    check R "$view" "$view/touched${suffix}.wvl" 1
    check R "$view" "$view/ordered${suffix}.wvl" 2
    check C "$view" "$view/trim${suffix}.wvl" 42
    check C "$view" "$view/past${suffix}.wvl" 1
    check C "$view" "$view/concat${suffix}.wvl" 2
    check C "$view" "$view/range${suffix}.wvl" 42 range
    check C "$view" "$view/backward${suffix}.wvl" 1 range
    check C "$view" "$view/trim${suffix}.wvl" 2 range
    check C "$view" "$view/concat${suffix}.wvl" 2 range
    check C "$view" "$view/take${suffix}.wvl" 42 take
    check C "$view" "$view/drop${suffix}.wvl" 42 drop
    check C "$view" "$view/drop${suffix}.wvl" 2 take
    check C "$view" "$view/rename${suffix}.wvl" 42 take
    check C "$view" "$view/modified${suffix}.wvl" 1 take
    check C "$view" "$view/stub${suffix}.wvl" 1 take
    echo "$view replayed Boolean, digit, marker, byte, scan, payload, vector, scalar and copy claims, caught errors and drift"
done
check B unknown src/flag.rs.wvl 1
check V unknown src/vector_values.rs.wvl 1
check B py src/flag.rs.wvl 1
check V rs py/vector_values.py.wvl 1
{ printf '#\377\n'; cat py/flag.py.wvl; } >invalid
check B py invalid 1
