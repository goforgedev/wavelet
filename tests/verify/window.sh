#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
src=compiler/interfaces/literals.rs.wvl
grep -Fq 'let text = paddedOctets(escapeWindow(src, i), 0);' "$src"
{
    echo 'module InterfaceLiterals'
    echo 'export paddedOctets'
    awk -f tests/verify/padded.awk "$src"
} > "$tmp/padded.rs.wvl"
bash tests/verify/prepared.sh > "$tmp/prepared.rs.wvl"
{
    awk -f tests/verify/ascii.awk "$src" |
        sed 's/^export asciiEnd$/export asciiEnd, escapeWindow/'
    awk -f tests/verify/window.awk "$src"
} > "$tmp/window.rs.wvl"
# Capture the actual decode, padding and second scalar lookup. Check
# readScalar still dispatches to escaped on the required backslash.
sed -n '/^fn readScalar(/,/^}/p' "$src" > "$tmp/dispatch"
grep -Fq 'let c = byte_at(src, i);' "$tmp/dispatch"
grep -Fq 'if c == 92' "$tmp/dispatch"
grep -Fq 'escaped(src, i, bytes)' "$tmp/dispatch"
{
    awk -f tests/verify/ascii.awk "$src" |
        sed 's/^export asciiEnd$/export asciiEnd, escapeWindow, probe/'
    awk -v strict=1 -f tests/verify/window.awk "$src"
    sed -n '/^fn paddedOctets(/,/^}/p' "$src"
    sed -n '/^fn byte(/,/^}/p' "$src"
    echo 'fn probe(src: Bytes, i: Int) -> Int {'
    sed -n '/^fn escaped(/,/^}/ {
        /let text = paddedOctets(/p
        s/.*escape(text, 2, \(byte(text, 1)\), bytes);/    \1/p
    }' "$src"
    echo '}'
} > "$tmp/progress.rs.wvl"
"$wvl" compile WindowReceipt.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/window_receipt.rs.wvl -o "$tmp/check.cjs"
cp tests/verify/literal_probe.rs.wvl "$tmp/"
cd "$tmp"
"$wvl" web LiteralProbe literal_probe.rs.wvl -o literals.mjs
"$wvl" web InterfaceLiterals window.rs.wvl -o window.mjs
kernel() {
    local got
    got=$({ printf %s "${3:-W}"; cat "$1"; } | node --stack-size=4000 check.cjs)
    test "$got" = "$2" || { echo "$1 replayed as $got, expected $2" >&2; exit 1; }
}
kernel window.rs.wvl 42 T
refuse() {
    if "$wvl" web InterfaceLiterals "$1" -o bad.mjs >log 2>&1; then
        echo "accepted $1" >&2; exit 1
    fi
    test ! -e bad.mjs
    grep -Fq "${2:-unsupported proof fragment}" log || { echo "$1"; cat log; exit 1; }
}
reject() {
    sed "$2" "${3:-window}.rs.wvl" > "$1.rs.wvl"
    refuse "$1.rs.wvl"
    kernel "$1.rs.wvl" 1 "${4:-W}"
}
reject missing 's/ \&\& i <= 9223372036854775807 - 10//'
reject reserve 's/9223372036854775807 - 10/9223372036854775807 - 9/'
reject grow 's/i + 10/i + 11/'
reject negative 's/i + 10/i + (-1)/'
reject start 's/0 <= i \&\& i <= byte_len(src)/-1 <= i \&\& i <= byte_len(src)/'
reject extent 's/i <= byte_len(src) \&\& i <=/i <= byte_len(src) + 1 \&\& i <=/'
reject width 's/byte_len(result) <= 10/byte_len(result) <= 9/'
reject suffix 's/byte_len(src) - i/byte_len(src) - i - 1/'
reject wrong 's/byte_slice(src, i, end)/byte_slice(src, 0, end)/'
reject longer 's/byte_slice(src, i, end)/byte_slice(src, i, end + 1)/'
reject other 's/byte_slice(src, i, end)/byte_slice(utf8(""), i, end)/'
reject callstart 's/asciiEnd(src, i, i + 10)/asciiEnd(src, 0, i + 10)/'
reject noscan '/^fn asciiEnd(/,/^}/ {
    /^    proves$/,/^    }$/d
}'
reject past 's/i >= byte_len(src) || //'
reject unchecked 's/i + 1, limit/i + 2, limit/'
reject large 's/10/65/g'
for k in 0 1 64; do
    sed "s/10/$k/g" window.rs.wvl > "width$k.rs.wvl"
    "$wvl" web InterfaceLiterals "width$k.rs.wvl" -o "width$k.mjs"
    kernel "width$k.rs.wvl" 42
done
# The stricter proof rules out immediate stopping. Mutate the callee
# independently of the caller and require both checkers to reject it.
"$wvl" web InterfaceLiterals progress.rs.wvl -o progress.mjs
kernel progress.rs.wvl 42 P
reject stopped 's/> 127/> 91/' progress
reject nonascii 's/== 92/== 128/' progress
reject notascii 's/> 127/> 128/' progress
reject allowempty 's/i < byte_len(src)/i <= byte_len(src)/' progress
reject ahead 's/byte_at(src, i) == 92/byte_at(src, i + 1) == 92/' progress
reject absent '/== 92/d' progress
reject zero 's/10/0/g' progress
reject two 's/1 <= byte_len(result)/2 <= byte_len(result)/' progress
reject uncheckedmax 's/ \&\& i <= 9223372036854775807 - 10//' progress
reject wrongbyte 's/== 92/!= 92/' progress
reject before 's/0 <= i \&\& i </byte_at(src, i) == 92 \&\& 0 <= i \&\& i </;/^ *\&\& byte_at(src, i) == 92$/d' progress
for k in 1 64; do
    sed "s/10/$k/g" progress.rs.wvl > "strict$k.rs.wvl"
    "$wvl" web InterfaceLiterals "strict$k.rs.wvl" -o "strict$k.mjs"
    kernel "strict$k.rs.wvl" 42
done
# The boundary byte itself advances under the strict greater-than test.
for cut in 0 92 127; do
    sed "s/> 127/> $cut/;s/== 92/== $cut/" progress.rs.wvl > "cut$cut.rs.wvl"
    "$wvl" web InterfaceLiterals "cut$cut.rs.wvl" -o "cut$cut.mjs"
    kernel "cut$cut.rs.wvl" 42
done
# Execute the unguarded lookup when these premises are false.
for input in progress stopped zero; do
    sed '/^fn escapeWindow(/,/^}/ {
        /^    requires$/,/^    }$/d
        /^    proves$/,/^    }$/d
    }' "$input.rs.wvl" > "raw$input.rs.wvl"
    "$wvl" web InterfaceLiterals "raw$input.rs.wvl" -o "raw$input.mjs"
done
# Cover the actual scalar conversion and its terminal space.
"$wvl" web InterfaceLiterals padded.rs.wvl -o padded.mjs
kernel padded.rs.wvl 42 J
reject unpadded 's/" "/""/' padded J
reject alteredpad 's/" "/"!"/' padded J
reject doublepad 's/" "/"  "/' padded J
reject skipbyte 's/i + 1)/i + 2)/' padded J
reject outside 's/byte_at(src, i)/byte_at(src, i + 1)/' padded J
reject bypass 's/char_of(byte_at(src, i))/char_of(0)/' padded J
reject padlength 's/byte_len(src) - i + 1/byte_len(src) - i + 2/' padded J
reject padend 's/i >= byte_len(src)/i > byte_len(src)/' padded J
reject padguard 's/ \&\& byte_len(src) <= 10//' padded J
reject padwidth 's/<= 10/<= 65/' padded J
reject padstart 's/0 <= i/-1 <= i/' padded J
reject padextent 's/i <= byte_len(src)/i <= byte_len(src) + 1/' padded J
sed 's/src/char_of/g' padded.rs.wvl > padbinder.rs.wvl
refuse padbinder.rs.wvl 'expected function'
kernel padbinder.rs.wvl 1 J
# Both helpers may check by themselves while violating the call contract.
"$wvl" web InterfaceLiterals prepared.rs.wvl -o prepared.mjs
kernel prepared.rs.wvl 42 K
reject premise '/^fn escapeWindow(/,/^}/s/== 92/== 91/' prepared K
reject changedword '/^fn prepared(/,/^}/s/== 92/== 91/' prepared K
reject short '/^fn paddedOctets(/,/^}/s/<= 10/<= 9/' prepared K
reject weaker '/^fn prepared(/,/^}/s/ - 10/ - 9/' prepared K
reject offset '/^fn prepared(/,/^}/s/, 0)/, 1)/' prepared K
reject caller '/^fn prepared(/,/^}/s/src, i)/src, i + 1)/' prepared K
reject triple 's/2 <= text_len(result)/3 <= text_len(result)/' prepared K
reject badcut 's/> 127/> 91/' prepared K
reject misspad '/^fn paddedOctets(/,/^}/ {
    /^    proves$/,/^    }$/d
}' prepared K
# Preserve the valid original and append a second valid helper that
# only accepts up to 9 bytes. Route the exact same call to that helper.
{
    sed '/^fn prepared(/,/^}/s/paddedOctets/narrow/' prepared.rs.wvl
    sed -n '/^fn paddedOctets(/,/^}/p' short.rs.wvl | sed 's/paddedOctets/narrow/g'
} > alternate.rs.wvl
refuse alternate.rs.wvl
kernel alternate.rs.wvl 1 K
for change in short alternate premise offset; do
    sed '/^fn prepared(/,/^}/ {
        /^    proves$/,/^    }$/d
    }' "$change.rs.wvl" > "without$change.rs.wvl"
    "$wvl" web InterfaceLiterals "without$change.rs.wvl" -o "$change.mjs"
done
sed '/^fn paddedOctets(/,/^}/s/<= 10/<= 11/' prepared.rs.wvl > room.rs.wvl
"$wvl" web InterfaceLiterals room.rs.wvl -o room.mjs
kernel room.rs.wvl 42 K
# Isolate the signed endpoint expression to reach the integer boundary
# without creating a fictitious oversized buffer.
guard=$(sed -n 's/^.*\&\& \(i <= 9223372036854775807 - 10\)$/\1/p' window.rs.wvl)
expr=$(sed -n 's/^.*asciiEnd(src, i, \(i + 10\));$/\1/p' missing.rs.wvl)
test -n "$guard" && test -n "$expr"
{
    echo 'module Cursor'
    echo 'export checked, raw'
    echo "fn checked(i:Int)->Int requires {0<=i && $guard} {$expr}"
    echo "fn raw(i:Int)->Int {$expr}"
} > cursor.rs.wvl
"$wvl" web Cursor cursor.rs.wvl -o cursor.mjs
mkdir src
cp window.rs.wvl missing.rs.wvl noscan.rs.wvl progress.rs.wvl stopped.rs.wvl src/
cp padded.rs.wvl unpadded.rs.wvl prepared.rs.wvl short.rs.wvl premise.rs.wvl src/
for view in rs py ml ex logo lisp law; do
    "$wvl" convert src --to "$view" -o "$view" >log
    "$wvl" web InterfaceLiterals "$view/window.$view.wvl" -o "$view.mjs"
    cmp window.mjs "$view.mjs"
    "$wvl" web InterfaceLiterals "$view/progress.$view.wvl" -o "p$view.mjs"
    cmp progress.mjs "p$view.mjs"
    refuse "$view/stopped.$view.wvl"
    "$wvl" web InterfaceLiterals "$view/padded.$view.wvl" -o "j$view.mjs"
    cmp padded.mjs "j$view.mjs"
    refuse "$view/unpadded.$view.wvl"
    "$wvl" web InterfaceLiterals "$view/prepared.$view.wvl" -o "k$view.mjs"
    cmp prepared.mjs "k$view.mjs"
    refuse "$view/short.$view.wvl"
    refuse "$view/premise.$view.wvl"
    refuse "$view/missing.$view.wvl"
    refuse "$view/noscan.$view.wvl"
done
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import { checked, raw } from './cursor.mjs'
import { textValue, character, byteValue } from './literals.mjs'
import { escapeWindow } from './window.mjs'
import { escapeWindow as empty } from './width0.mjs'
import { escapeWindow as single } from './width1.mjs'
import { escapeWindow as wide } from './width64.mjs'
import { probe, escapeWindow as strict } from './progress.mjs'
import { probe as unguarded } from './rawprogress.mjs'
import { probe as stopped } from './rawstopped.mjs'
import { probe as zero } from './rawzero.mjs'
import { paddedOctets } from './padded.mjs'
for(const [len,i] of [[0,-1n],[1,2n],[11,0n]]){
    assert.throws(()=>paddedOctets(new Uint8Array(len),i),/requires failed/)
}
import { prepared } from './prepared.mjs'
import { prepared as smaller } from './short.mjs'
import { prepared as swapped } from './alternate.mjs'
import { prepared as wrongFirst } from './premise.mjs'
import { prepared as advanced } from './offset.mjs'
const full=Uint8Array.of(92,65,66,67,68,69,70,71,72,73)
assert.equal(prepared(full,0n).length,11)
assert.equal(advanced(full.slice(0,1),0n).length,1)
for(const fn of [smaller,swapped,wrongFirst]){
    assert.throws(()=>fn(full,0n),/requires failed/)
}
let checkedPrefixes=0
const decoder=new TextDecoder('utf-8',{fatal:true,ignoreBOM:true})
for(let n=0;n<=12;n++)for(let k=0;k<=n;k++)for(let v=0;v<256;v++){
    const b=Uint8Array.from({length:n},(_,i)=>i===k?v:i+65)
    for(let i=0;i<=n;i++){
        const w=escapeWindow(b,BigInt(i))
        assert.equal(paddedOctets(w,0n),decoder.decode(w)+' ')
        if(n<=10)assert.equal(paddedOctets(b,BigInt(i)),String.fromCharCode(...b.slice(i))+' ')
        checkedPrefixes++
    }
}
console.log(checkedPrefixes,'ASCII prefixes match UTF-8 decoding and padding')
let lookups=0
for(let i=0;i<4;i++) for(let next=-1;next<256;next++){
    const src=Uint8Array.from([...Array(i).fill(255),92,...(next<0?[]:[next,65])])
    const window=strict(src,BigInt(i))
    assert.equal(window.length,next<0 || next>127 ? 1 : 3)
    assert.equal(window[0],92)
    assert.ok(window.every(x=>x<=127))
    const text=prepared(src,BigInt(i))
    assert.equal(text,decoder.decode(window)+' ')
    assert.ok(text.length>=2)
    assert.equal(probe(src,BigInt(i)),BigInt(next<0 || next>127 ? 32 : next))
    lookups++
}
for(const [src,i] of [[[],0n],[[92],1n],[[128],0n],[[91],0n],[[92],-1n]]){
    assert.throws(()=>probe(Uint8Array.from(src),i),/requires failed/)
    assert.throws(()=>prepared(Uint8Array.from(src),i),/requires failed/)
}
for(const bytes of [[],[128]]){
    assert.throws(()=>unguarded(Uint8Array.from(bytes),0n),/index/)
}
for(const fn of [stopped,zero]) assert.throws(()=>fn(Uint8Array.of(92),0n),/index/)
console.log(lookups,'padded lookups passed, four unguarded index failures reproduced')
const max=2n**63n-1n
assert.equal(checked(max-10n),max)
assert.equal(raw(max-10n),max)
for(let i=max-9n;i<=max;i++){
    assert.throws(()=>checked(i),/requires failed/)
    assert.throws(()=>raw(i),/Int overflow/)
}
assert.equal(textValue(),'\nπAβ🐢\t"\\"0123456789\r')
assert.equal(character(),946n)
assert.deepEqual(byteValue(),Uint8Array.of(0,65,255,10))
let cases=0
for(let len=0;len<=24;len++) for(let split=0;split<=len;split++){
    const b=Uint8Array.from({length:len},(_,i)=>i===split ? 128 : 32+i)
    for(let i=0;i<=len;i++) for(const [size,fn] of [[10,escapeWindow],[0,empty],[1,single],[64,wide]]){
        const end=Math.min(len,i+size,split>=i?split:len)
        assert.deepEqual(fn(b,BigInt(i)),b.slice(i,end))
        cases++
    }
}
for(const i of [-1n,1n,max]) assert.throws(()=>escapeWindow(new Uint8Array(),i),/requires failed/)
console.log(cases,'escape windows passed, signed limit and missing-guard overflow checked')
JS
