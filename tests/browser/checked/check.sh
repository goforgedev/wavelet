#!/usr/bin/env bash
# Check the public JavaScript boundary after resolving the real module graph.
set -euo pipefail
wvl=$(command -v "${1:?pass the compiler path}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl ;; esac
cd "$(dirname "$0")/../../.."
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$out/disabled"
cp -R examples/browser/checked "$out/source"
for view in rs py ml ex law logo lisp; do
    "$wvl" convert "$out/source" --to "$view" -o "$out/$view"
    "$wvl" web bundle --checked "$out/$view/"*."$view".wvl \
        -o "$out/$view.mjs"
    node tests/browser/checked/values.mjs "$out/$view.mjs"
    node tests/browser/checked/transfer.mjs "$out/$view.mjs" "$out/rs.mjs"
done
cd "$out"
"$wvl" web Catalog source/catalog.rs.wvl --checked -o catalog.mjs
"$wvl" web Catalog source/catalog.rs.wvl -o raw.mjs
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as catalog from './catalog.mjs'
import * as raw from './raw.mjs'
assert.deepEqual(raw.Part(42n, true), [0,42n,true])
assert.equal(catalog.read(catalog.Part(42n,true)), 42n)
assert.throws(() => catalog.read(raw.Part(42n,true)), /expected Wavelet/)
JS
reject() {
    local reason=$1
    shift
    if "$wvl" web "$@" -o unsafe.mjs > report 2>&1; then
        echo "unexpected checked export $*" >&2
        exit 1
    fi
    grep -qF "$reason" report || { cat report; exit 1; }
    test ! -e unsafe.mjs
}
reject 'expected --checked once' Catalog --checked --checked source/catalog.rs.wvl
reject 'missing public module' Missing --checked source/catalog.rs.wvl
cat > bad.rs.wvl <<'WVL'
module Unsupported
export main
type Values = Vec<Int>
fn main(x:Values) -> Values {x}
WVL
"$wvl" web Unsupported bad.rs.wvl -o regular.mjs
reject 'unsupported checked web signature' Unsupported --checked bad.rs.wvl
reject 'unsupported checked web signature' bundle --checked bad.rs.wvl source/*.wvl
cat > hidden.rs.wvl <<'WVL'
module Hidden
export Rows
struct Private { id: Int }
type Rows = Vec<Private>
WVL
reject 'unsupported checked web signature' Hidden --checked hidden.rs.wvl
sed 's/Vec<Private>/Map<Int,Private>/' hidden.rs.wvl > private.rs.wvl
reject 'unsupported checked web signature' Hidden --checked private.rs.wvl
echo 'Qualified types, checked arguments and unchanged raw API passed'
