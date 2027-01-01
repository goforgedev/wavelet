#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
base=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cd "$work"
reject() {
    if "$wvl" web CheckedVector "$1" -o refused.mjs >log 2>&1; then
        echo "unexpected proof acceptance for $1" >&2
        exit 1
    fi
    test ! -e refused.mjs
    grep -Fq "$2" log || { cat log; exit 1; }
}
cp "$base/vector.rs.wvl" .
test "$("$wvl" run vector.rs.wvl)" = 42
"$wvl" web CheckedVector vector.rs.wvl -o vector.mjs
node --input-type=module <<'JS'
import {extend, checkedPush, pair} from "./vector.mjs"
import assert from "node:assert/strict"
const xs = Array(4096).fill(false)
assert.deepEqual(extend(xs, true), [...xs, true])
for (const b of [true,false]) {
    assert.deepEqual(checkedPush(xs,b), [...xs,b])
    assert.deepEqual(pair(xs,b), [...xs,b,!b])
}
JS
sed 's/Bits_len(xs) + 1/Bits_len(xs) + 2/' vector.rs.wvl > wrong.rs.wvl
reject wrong.rs.wvl 'vector length proof failed'
for view in rs py ex ml lisp law logo; do
    "$wvl" convert vector.rs.wvl --to "$view" -o "good-$view" >log
    "$wvl" convert wrong.rs.wvl --to "$view" -o "bad-$view" >log
    test "$("$wvl" run "good-$view")" = 42
    if "$wvl" run "bad-$view" >log 2>&1; then exit 1; fi
    grep -Fq 'vector length proof failed' log || { cat log; exit 1; }
done
sed 's/Bits_get(result, Bits_len(xs))/Bits_get(result, Bits_len(xs) + 1)/' vector.rs.wvl > past.rs.wvl
reject past.rs.wvl 'vector proof needs the final in-bounds index'
sed 's/Bits_push(xs, bit)/Bits_push(xs, false)/g' vector.rs.wvl > payload.rs.wvl
reject payload.rs.wvl 'vector element proof failed'
sed 's/Bits_get(result, Bits_len(xs)) == bit/Bits_get(result, Bits_len(xs)) == true/' vector.rs.wvl > want.rs.wvl
reject want.rs.wvl 'vector element proof failed'
sed '/fn checkedPush/,/^}/s/Bits_push(xs, bit)/if bit {Bits_push(xs,bit)} else {Bits_push(xs,true)}/' vector.rs.wvl > join.rs.wvl
reject join.rs.wvl 'vector element proof failed'
sed 's/Bits_push(once, true)/once/' vector.rs.wvl > branch.rs.wvl
reject branch.rs.wvl 'unsupported vector proof fragment'
sed 's/Bits_push(once, true)/pair(once, false)/' vector.rs.wvl > call.rs.wvl
reject call.rs.wvl 'unsupported vector proof fragment'
sed 's/Bits_len(result) == 0/Bits_len(result) == 1/' vector.rs.wvl > zero.rs.wvl
reject zero.rs.wvl 'vector length proof failed'
cat > cross.rs.wvl <<'WVL'
module CheckedVector
export example
type Bits = Vec<Bool>
fn example(a: Bits,b: Bits)-> Bits
    proves { Bits_len(result)==Bits_len(a)+1 }
{ Bits_push(b,false) }
WVL
reject cross.rs.wvl 'vector length proof failed'
cat > forged.rs.wvl <<'WVL'
module CheckedVector
export example
struct Bits { x: Bool }
fn Bits_len(unused: Bits)-> Int { 0 }
fn Bits_push(xs: Bits, unused: Bool)-> Bits { xs }
fn example(xs: Bits)-> Bits
    proves { Bits_len(result)==Bits_len(xs)+1 }
{ Bits_push(xs,false) }
WVL
reject forged.rs.wvl 'unsupported proof fragment'
echo 'Verified symbolic vector lengths and rejected altered proofs'
