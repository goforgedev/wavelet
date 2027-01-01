#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
bash tests/verify/encoding.sh "$wvl"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"

# Keep the bootstrap library intact. The consumer is the real parser
# compiled with the original bodies and seven inserted contracts.
awk -f tests/verify/classifiers.awk stdlib/compiler/bytes.rs.wvl >"$tmp/full.rs.wvl"
"$wvl" compile ClassifierCheck.main "$tmp/full.rs.wvl" stdlib/compiler/tokens.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
    tests/verify/classifiers_receipt.rs.wvl -o "$tmp/check.cjs"
cd "$tmp"
kernel() {
    local got
    got=$({ printf %s "${3:-D}"; cat "$1"; } | node --stack-size=4000 check.cjs)
    test "$got" = "$2" || { echo "$1 replayed as $got, expected $2"; exit 1; }
}
kernel full.rs.wvl 42
{
    echo 'module Octets'
    echo 'export digit, cont, blank, alpha, punctuation, op_pair, comment'
    for fn in digit cont blank alpha punctuation op_pair comment; do
        sed -n "/^fn $fn(/,/^}/p" full.rs.wvl
    done
} >classes.rs.wvl
"$wvl" web Octets classes.rs.wvl -o checked.mjs
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import { digit, cont, blank, alpha, punctuation, op_pair, comment } from './checked.mjs'
const marks=new Set([33,34,37,40,41,42,43,44,45,47,58,59,60,61,62,91,93,123,125])
const values=[-(2n**63n),2n**63n-1n,
    ...Array.from({length:258},(_,i)=>BigInt(i-1))]
for (const n of values){
    const c=n>=0 && n<=255 ? String.fromCharCode(Number(n)) : ''
    assert.equal(digit(n),/^[0-9]$/.test(c))
    assert.equal(alpha(n),/^[A-Za-z_]$/.test(c))
    assert.equal(blank(n),c===' ' || c==='\t')
    assert.equal(cont(n),n>=0 && n<=255 && (n & 192n)===128n)
    assert.equal(punctuation(n),marks.has(Number(n)))
}
const pairs=new Set(['->','==','!=','<=','>=','&&','||','|>'])
const char=n=>n>=0 && n<=255 ? String.fromCharCode(Number(n)) : '?'
const signs=['','//','#','--',';','#',';','--']
for(const a of values) for(const b of values) {
    const s=char(a)+char(b)
    assert.equal(op_pair(a,b),pairs.has(s))
    for(const style of [values[0],-1n,0n,1n,2n,3n,4n,5n,6n,7n,8n,values[1]]){
        assert.equal(comment(style,a,b),style>=1 && style<=7 && s.startsWith(signs[style]))
    }
}
JS
refuse() {
    local file=$1
    if "$wvl" web Octets "$file" -o bad.mjs >log 2>&1; then
        echo "accepted $file" >&2; exit 1
    fi
    test ! -e bad.mjs
    grep -Fq "${2:-proof needs lower and upper Int bounds}" log ||
        { echo "$file"; cat log; exit 1; }
}
reject() {
    local file="$1.rs.wvl"
    sed "$2" classes.rs.wvl >"$file"
    refuse "$file" "${3:-}"
    kernel "$file" 1 "${4:-D}"
}
reject body 's/b <= 57/b < 57/' 'proof failed for b=57'
reject claim 's/b > 47/b > 48/' 'proof failed for b=48'
reject overlap 's/b >= 48 \&\&/b >= 48 ||/' 'proof failed for b=0'
# All four would pass if the 256 representatives were just test data.
reject negative 's/b <= 57/b <= 57 || b < 0/'
reject positive 's/b <= 57/b <= 57 || b > 255/'
reject lowclaim 's/b < 58/b < 58 || b < 0/'
reject highclaim 's/b < 58/b < 58 || b > 255/'
reject arithmetic 's/b <= 57/b <= 57 || b - 1 > 254/'
reject dead 's/b <= 57/b <= 57 || (b == 3 \&\& b > 255)/'
reject shifted 's/a == 45 \&\& b == 62/a == 45 \&\& b == 63/' 'proof failed for a=45, b=62' P
reject swapped 's/a == 45 \&\& b == 62/b == 45 \&\& a == 62/' 'proof failed for a=45, b=62' P
reject added 's/a == 45 \&\& b == 62/a == 45 \&\& b == 62 || a == 20 \&\& b == 23/' 'proof failed for a=20, b=23' P
reject broad 's/a == 45 \&\& b == 62/a == 45 \&\& b >= 62/' '' P
reject omitted 's/style == 2 || style == 5/style == 2 || style == 2/' 'proof failed for style=5, a=35, b=0' C
reject foreign 's/style == 1 \&\& a == 47 \&\& b == 47/style == 1 \&\& a == 47 \&\& a == 47/' 'proof failed for style=1, a=47, b=0' C
# The unmatched class counts once per parameter. Check 16*16 and 17*16.
node --input-type=module <<'JS'
import fs from 'node:fs'
for (const width of [15,16]){
    const list=(k,n)=>Array.from({length:n},(_,i)=>k+' != '+(i+1)).join(' && ')
    const a=list('a',width), b=list('b',15)
    fs.writeFileSync('limits'+width+'.rs.wvl',
        'module Octets\nexport op_pair\nfn op_pair(a:Int,b:Int)->Bool '+
        'proves { result == ('+a+' && '+b+') } { '+b+' && '+a+' }\n')
}
JS
"$wvl" web Octets limits15.rs.wvl -o limits.mjs
kernel limits15.rs.wvl 42 P
refuse limits16.rs.wvl 'proof domain exceeds 256 cases'
kernel limits16.rs.wvl 1 P
mkdir inputs
cp classes.rs.wvl negative.rs.wvl shifted.rs.wvl omitted.rs.wvl inputs/
for view in rs py ml ex law logo lisp; do
    "$wvl" convert inputs --to "$view" -o "$view" >log
    "$wvl" web Octets "$view/classes.$view.wvl" -o "$view.mjs"
    cmp checked.mjs "$view.mjs"
    refuse "$view/negative.$view.wvl"
    refuse "$view/shifted.$view.wvl" 'proof failed for a=45, b=62'
    refuse "$view/omitted.$view.wvl" 'proof failed for style=5, a=35, b=0'
done
echo 'Checked seven signed Octets classifiers in seven views and replayed byte boundaries'
