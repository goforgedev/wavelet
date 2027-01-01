#!/usr/bin/env bash
# Only the selected entry and transitively reachable procedures may ship.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
export WVL_STDLIB=$PWD/stdlib
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE=$tmp/missing
cat >"$tmp/source.rs.wvl" <<'WVL'
module Cost
export quote

fn base(n:Int)->Int { n + 3 }
fn fee(n:Int)->Int { base(n) + 2 }
fn net(n:Int)->Int { if n <= 0 { base(0) } else { net(n - 1) + 1 } }
fn quote(n:Int)->Int { net(n) + fee(n) }
WVL
# Changed declaration order, helper spelling and unrelated private cost.
cat >"$tmp/more.rs.wvl" <<'WVL'
module Cost
export quote, internalOnly

fn quote(n:Int)->Int { total(n) + fee(n) }
fn unrelated()->Int { 7123456789 }
fn total(n:Int)->Int { if n <= 0 { base(0) } else { total(n - 1) + 1 } }
fn base(n:Int)->Int { n + 3 }
fn internalOnly()->Int { unrelated() }
fn fee(n:Int)->Int { base(n) + 2 }
WVL
sed 's/n + 3/n + 4/' "$tmp/more.rs.wvl" >"$tmp/changed.rs.wvl"
for v in source more changed; do
    mkdir "$tmp/$v"
    "$wvl" build --target live --entry Cost.quote "$tmp/$v.rs.wvl" \
        -o "$tmp/$v/price"
    node tools/targets/verify-live.mjs "$tmp/$v/price" "$tmp/$v/price/manifest.json"
done
diff -r "$tmp/source/price" "$tmp/more/price"
if grep -F 7123456789 "$tmp/more/price/price.erl"; then exit 1;fi
test "$(grep -c '^f[0-9].* ->' "$tmp/more/price/price.erl")" -eq 4
cd "$tmp"
node --input-type=module <<'JS'
import {verifiedCalculation} from './source/price/public/scalar.mjs'
import assert from 'node:assert/strict'
import fs from 'node:fs'
const read = folder => fs.readFileSync(folder + '/price/public/price.wasm')
const manifest = JSON.parse(fs.readFileSync('source/price/manifest.json'))
const digest = manifest.files.find(f => f.file.endsWith('.wasm')).sha256
const load = folder => verifiedCalculation(read(folder), digest, 'Cost.quote', 'Int Int')
const call = await load('more')
assert.equal(call(17n),42n)
assert.equal(call(-1n),7n)
await assert.rejects(load('changed'), /digest/)
JS
for v in more changed; do
    expected=42
    if [[ $v == changed ]]; then expected=44; fi
    (cd "$v/price"; erlc -Werror price.erl
     erl -noshell -pa . -eval "$expected = price:call(17),halt().")
done
echo 'Only reachable Wavelet procedures shipped, including recursion and a shared helper'
