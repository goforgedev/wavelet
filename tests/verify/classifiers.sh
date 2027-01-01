#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"

# Keep the bootstrap library intact. The consumer is the real parser
# compiled with the original bodies and five inserted contracts.
awk -f tests/verify/classifiers.awk stdlib/compiler/bytes.rs.wvl >"$tmp/full.rs.wvl"
"$wvl" compile ClassifierCheck.main "$tmp/full.rs.wvl" stdlib/compiler/tokens.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,boolean}.rs.wvl \
    tests/verify/classifiers_receipt.rs.wvl -o "$tmp/check.cjs"
cd "$tmp"
kernel() {
    local got
    got=$(node --stack-size=4000 check.cjs < "$1")
    test "$got" = "$2" || { echo "$1 replayed as $got, expected $2"; exit 1; }
}
kernel full.rs.wvl 42
{
    echo 'module Octets'
    echo 'export digit, cont, blank, alpha, punctuation'
    for fn in digit cont blank alpha punctuation; do
        sed -n "/^fn $fn(/,/^}/p" full.rs.wvl
    done
} >classes.rs.wvl
"$wvl" web Octets classes.rs.wvl -o checked.mjs
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import { digit, cont, blank, alpha, punctuation } from './checked.mjs'
const marks=new Set([33,34,37,40,41,42,43,44,45,47,58,59,60,61,62,91,93,123,125])
for (const n of [-(2n**63n),2n**63n-1n,
    ...Array.from({length:258},(_,i)=>BigInt(i-1))]){
    const c=n>=0 && n<=255 ? String.fromCharCode(Number(n)) : ''
    assert.equal(digit(n),/^[0-9]$/.test(c))
    assert.equal(alpha(n),/^[A-Za-z_]$/.test(c))
    assert.equal(blank(n),c===' ' || c==='\t')
    assert.equal(cont(n),n>=0 && n<=255 && (n & 192n)===128n)
    assert.equal(punctuation(n),marks.has(Number(n)))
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
    kernel "$file" 1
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
mkdir inputs
cp classes.rs.wvl negative.rs.wvl inputs/
for view in rs py ml ex law logo lisp; do
    "$wvl" convert inputs --to "$view" -o "$view" >log
    "$wvl" web Octets "$view/classes.$view.wvl" -o "$view.mjs"
    cmp checked.mjs "$view.mjs"
    refuse "$view/negative.$view.wvl"
done
echo 'Checked five signed Octets classifiers in seven views and replayed byte boundaries'
