#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
receipt=${2:-"$tmp/receipt.cjs"}
if [[ -z ${2:-} ]]; then
    "$wvl" compile AffineReceipt.main stdlib/compiler/{bytes,tokens}.rs.wvl \
        compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
        tests/verify/affine_receipt.rs.wvl -o "$receipt"
fi
# Insert one postcondition in a test copy. The executable function
# comes verbatim from the shipped parser.
{
    echo "module BinaryHex"
    echo "export decodedLen"
    sed -n '/^fn decodedLen(/,/^}/p' stdlib/encoding/binary_hex.rs.wvl | awk '
    {print}
    NR==1 {
        print "    proves"
        print "    {"
        print "        if n < 0"
        print "        {"
        print "            result == -1"
        print "        }"
        print "        else"
        print "        {"
        print "            0 <= result && result * 2 <= n && n <= result * 2 + 1"
        print "        }"
        print "    }"
    }'
} >"$tmp/length.rs.wvl"
src="$tmp/length.rs.wvl"
grep -q '^fn decodedLen(n: Int)' "$src"
check() {
    local got
    got=$({ printf L; cat "$1"; } | node --stack-size=4000 "$receipt")
    [[ $got == "$2" ]] || { echo "Replay $got on $1"; exit 1; }
}
check "$src" 42
"$wvl" web BinaryHex stdlib/encoding/{byte_view,binary_hex}.rs.wvl -o "$tmp/shipped.mjs"
"$wvl" verify --entry BinaryHex.decodedLen "$src"
for view in rs py ml ex law lisp logo; do
    "$wvl" convert "$src" --to "$view" -o "$tmp/$view" > "$tmp/log"
    file="$tmp/$view/length.$view.wvl"
    "$wvl" verify --entry BinaryHex.decodedLen "$src" --against "$file" > "$tmp/log"
    "$wvl" web BinaryHex "$file" -o "$tmp/$view.mjs"
    cmp "$tmp/rs.mjs" "$tmp/$view.mjs"
done
for d in 2 4 8 16 32 64 128 256; do
    sed "s|n / 2|n / $d|;s/result \* 2/result * $d/g;s/+ 1/+ $((d-1))/" "$src" > "$tmp/$d.rs.wvl"
    "$wvl" web BinaryHex "$tmp/$d.rs.wvl" -o "$tmp/$d.mjs"
    check "$tmp/$d.rs.wvl" 42
done
if "$wvl" verify --entry BinaryHex.decodedLen "$src" --against "$tmp/4.rs.wvl" \
    > "$tmp/log" 2>&1; then echo 'Old receipt reused for a different divisor'; exit 1; fi
grep -Fq 'kernel replay rejected' "$tmp/log" || { cat "$tmp/log"; exit 1; }
(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {decodedLen as actual} from './shipped.mjs'
const min=-(1n<<63n), max=(1n<<63n)-1n
const points=[min,min+1n,-1n,0n,1n,max-1n,max]
for(let i=0n;i<1024n;i++) points.push(min+i,-i,i,max-i)
for(let k=1n;k<=8n;k++){
  const d=1n<<k
  const {decodedLen}=await import('./'+d+'.mjs')
  for(const n of points){
    assert.equal(decodedLen(n), n<0n ? -1n : n>>k)
    if(d===2n) assert.equal(decodedLen(n),actual(n))
  }
}
JS
)
reject() {
    local file="$tmp/$1.rs.wvl"
    sed "$2" "$src" > "$file"
    if cmp -s "$file" "$src"; then echo "empty mutation $1"; exit 1; fi
    if "$wvl" web BinaryHex "$file" -o "$tmp/bad.mjs" > "$tmp/log" 2>&1; then
        echo "unexpected success on $1"; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq "$3" "$tmp/log" || { echo "$1"; cat "$tmp/log"; exit 1; }
    check "$file" 1
}
reject guard 's/^    if n < 0/    if n <= 0/' 'unsupported proof fragment'
reject sentinel 's/^        -1$/        0/' 'proof failed for n=-9223372036854775808'
reject divisor 's|n / 2|n / 4|' 'proof failed for n=3'
# Each changed comparison is false on precisely one corner. In
# particular both signed endpoints pass the odd and high mutations.
reject low 's/0 <= result .*/0 < n/' 'proof failed for n=0'
reject odd 's/0 <= result .*/n - 2 * result <= result/' 'proof failed for n=1'
reject high 's/0 <= result .*/result < 4611686018427387903 + (n - result * 2)/' \
    'proof failed for n=9223372036854775806'
reject max 's/0 <= result .*/n < 9223372036854775807/' \
    'proof failed for n=9223372036854775807'
reject overflow 's/+ 1/+ 2/' 'signed overflow in proof for n=9223372036854775806'
reject lowOverflow 's/^        -1$/        n - 1/' 'signed overflow for n=-9223372036854775808'
reject zero 's|n / 2|n / 0|' 'unsupported proof fragment'
reject remainder 's|n / 2|n / 3|;s/result \* 2/result * 3/g;s/+ 1/+ 2/' 'unsupported proof fragment'
reject shifted 's|n / 2|(n + 1) / 2|' 'unsupported proof fragment'
echo 'Checked BinaryHex decoded length in seven views, eight divisors and twelve altered programs'
