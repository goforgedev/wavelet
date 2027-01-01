#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
src=stdlib/encoding/binary_hex.rs.wvl
view=stdlib/encoding/byte_view.rs.wvl
receipt=${2:-"$tmp/check.cjs"}
if [[ -z ${2:-} ]]; then
    "$wvl" compile AffineReceipt.main stdlib/compiler/{bytes,tokens}.rs.wvl \
        compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
        tests/verify/affine_receipt.rs.wvl -o "$receipt"
fi
check() {
    local actual
    actual=$({ printf %s "$1"; cat "$2"; } | node --stack-size=4000 "$receipt")
    [[ $actual == "$3" ]] || { echo "$2 replayed as $actual"; exit 1; }
}
check Q "$src" 42
"$wvl" verify --entry BinaryHex.invalidDigit "$src"
"$wvl" web HexProbe "$view" "$src" tests/library/encoding/binary_hex.rs.wvl -o "$tmp/probe.mjs"
"$wvl" web BinaryHex "$view" "$src" -o "$tmp/hex.mjs"
(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {explain, offset, invalid} from './probe.mjs'
import {nibble} from './hex.mjs'
const digit = x => x>=48 && x<=57 ? x-48 :
  x>=65 && x<=70 ? x-55 : x>=97 && x<=102 ? x-87 : -1
for(const x of [-(2n**63n), -1n, 256n, 2n**63n-1n]) assert.equal(nibble(x),-1n)
for(let x=0;x<256;++x){
    assert.equal(nibble(BigInt(x)),BigInt(digit(x)))
    for(let y=0;y<256;++y){
        const xs=Uint8Array.of(0,x,y,0)
        const at=digit(x)<0 ? 0 : digit(y)<0 ? 1 : -1
        assert.equal(explain(xs,1n), at<0 ? '' : 'invalid byte')
        assert.equal(offset(xs,1n),BigInt(at))
        if(at>=0) assert.equal(invalid(xs,1n),BigInt(xs[at+1]))
    }
}
JS
)
# Changing the caller comparison or one end of a declared range breaks
# the link. Changing a digit while preserving its sign must also fail.
reject() {
    local name=$1 file="$tmp/$1.rs.wvl"
    sed "$2" "$src" >"$file"
    if cmp -s "$src" "$file"; then echo "empty change $name"; exit 1; fi
    if "$wvl" web BinaryHex "$view" "$file" -o "$tmp/bad.mjs" >"$tmp/log" 2>&1; then
        echo "unexpected success on $name"; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq "$3" "$tmp/log" || { cat "$tmp/log"; exit 1; }
    check Q "$file" 1
}
reject limit 's/b > 70/b >= 70/' 'proof failed for b=70'
reject zero 's/nibble(b) < 0/nibble(b) <= 0/' 'unsupported proof fragment'
reject offset 's/nibble(b) < 0/nibble(b + 1) < 0/' 'unsupported proof fragment'
reject value 's/^            b - 55$/            b - 56/' 'proof failed for b=65'
reject tail 's/b < 48 || b > 57/b < 0 || b > 57/' 'unsupported proof fragment'
# Another classifier uses different binders, a single range and
# declaration order opposite to the library.
cat > "$tmp/octal.rs.wvl" <<'WVL'
module BinaryHex
export invalidDigit
fn invalidDigit(c:Int)->Bool
    proves{result==(c<48 || c>55)}
{ readOctal(c)<0 }
fn readOctal(code:Int)->Int
    proves{result==(if code>47 && code<56 {code-48} else {-1})}
{ if code>=48 && code<=55 {code-48} else {-1} }
WVL
"$wvl" web BinaryHex "$tmp/octal.rs.wvl" -o "$tmp/octal.mjs"
check Q "$tmp/octal.rs.wvl" 42

# A second, valid decoder changes its digit values without changing
# the sign of any result. Its caller needs a new proof as well.
sed 's/b - 55/b - 56/g' "$src" >"$tmp/changed.rs.wvl"
check N "$tmp/changed.rs.wvl" 42
check Q "$tmp/changed.rs.wvl" 42
if "$wvl" verify --entry BinaryHex.invalidDigit "$src" --against "$tmp/changed.rs.wvl" \
    >"$tmp/log" 2>&1; then echo 'old proof reused for altered digit'; exit 1; fi
grep -q 'kernel replay rejected' "$tmp/log" || { cat "$tmp/log"; exit 1; }
echo 'BinaryHex caller checked 65,536 input pairs, five mutations and changed digits'
