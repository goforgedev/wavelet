#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_REFERENCE="$tmp/disabled" WVL_STDLIB="$PWD/stdlib"
bash tests/targets/live/closure.sh "$wvl"
scalar=tests/targets/wasm_library/scalar.rs.wvl
bundle=$tmp/symbols
build() {
    "$wvl" build --target live --entry Symbols.choose "$1" -o "$2"
}
reject() {
    if "$@" >"$tmp/log" 2>&1; then
        echo "unexpected success: $*" >&2
        exit 1
    fi
    test -s "$tmp/log"
}
build "$scalar" "$bundle"
cp "$bundle/manifest.json" "$tmp/original"
verify=(node tools/targets/verify-live.mjs "$bundle" "$tmp/original")
"${verify[@]}"
reject build "$scalar" "$bundle"
grep -F 'already exists' "$tmp/log"
reject build "$scalar" "$tmp/Upper"
reject "$wvl" run --target live --entry Symbols.choose "$scalar"
mkdir "$tmp/empty"
reject build "$scalar" "$tmp/empty"
test -z "$(ls -A "$tmp/empty")"
for entry in show hidden effect; do
    reject "$wvl" build --target live --entry "Value.$entry" \
        tests/targets/beam_library/value.rs.wvl -o "$tmp/refused"
    test ! -e "$tmp/refused"
done
for file in symbols.erl public/symbols.wasm public/scalar.mjs manifest.json; do
    cp "$bundle/$file" "$tmp/save"
    printf x >> "$bundle/$file"
    reject "${verify[@]}"
    mv "$tmp/save" "$bundle/$file"
done
cp "$bundle/symbols.erl" "$bundle/public/leak"
reject "${verify[@]}"
rm "$bundle/public/leak"
"${verify[@]}"
for form in py ml ex law lisp logo; do
    "$wvl" convert "$scalar" --to "$form" -o "$tmp/$form"
    build "$tmp/$form/scalar.$form.wvl" "$tmp/$form/symbols"
    diff -r "$bundle" "$tmp/$form/symbols"
done
test -z "$(find "$tmp" -name '.wavelet-live-*')"
cd "$bundle"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {calculation, verifiedCalculation, calculationSet} from './public/scalar.mjs'
const bytes = fs.readFileSync('./public/symbols.wasm')
const mod = new WebAssembly.Module(bytes)
const record = JSON.parse(fs.readFileSync('../original'))
const digest = record.files.find(x => x.file === 'public/symbols.wasm').sha256
const options = ['Symbols.choose', 'Char Bool Char Char']
const changed = Buffer.from(bytes)
const compiled = verifiedCalculation(changed, digest, ...options)
changed.fill(0)
assert.equal((await compiled)(true, '🐢', 'β'), '🐢')
await assert.rejects(verifiedCalculation(changed, digest, ...options), /digest/)
await assert.rejects(verifiedCalculation(bytes, '', ...options), /SHA-256/)
await assert.rejects(verifiedCalculation(bytes, digest, 'Wrong.name',
  options[1]), /export/)
await assert.rejects(verifiedCalculation(bytes, digest, options[0],
  'Int Bool Int Int'), /signature/)
const item = {expected: digest, name: options[0], signature: options[1], bytes}
const find = await calculationSet([item])
assert.equal(find('0'.repeat(64)), undefined)
assert.equal(find(options[0]), undefined)
find(digest).bytes.fill(0)
assert.deepEqual(Buffer.from(find(digest).bytes), bytes)
assert.equal(find(digest).call(true, 'β', 'b'), 'β')
const {codec} = find(digest)
assert.equal(codec.resultTag, 2)
assert.equal(codec.encode('🐢'), 0x1f422n)
assert.throws(() => codec.encode(0x1f422n))
const raw = Buffer.alloc(32).subarray(4)
raw[0] = 2
for (const [i, [tag, value]] of [[1,1n],[2,0x1f422n],[2,0x3b2n]].entries()) {
  raw[1 + 9*i] = tag
  raw.writeBigInt64BE(value, 2 + 9*i)
}
const tags = (a,b) => a === b
assert.deepEqual(codec.decode(raw,tags), [true,'🐢','β'])
assert.equal(codec.decode(raw, () => false), undefined)
assert.equal(codec.decode(raw.subarray(0,27),tags), undefined)
assert.equal(codec.decode(Buffer.concat([raw,Buffer.from([0])]),tags), undefined)
for (const i of [0,1,10,19]) {
  const bad = Buffer.from(raw)
  bad[i] = 0
  assert.equal(codec.decode(bad, () => true), undefined)
}
await assert.rejects(calculationSet([item, item]), /duplicate/)
await assert.rejects(calculationSet([{...item, bytes: changed}]), /digest/)
await assert.rejects(calculationSet([{...item, signature: 'Int'}]), /signature/)
const choose = calculation(mod, 'Symbols.choose', 'Char Bool Char Char')
assert.equal(choose(true, '🐢', 'β'), '🐢')
assert.equal(choose(false, '🐢', 'β'), 'β')
assert.throws(() => choose(1, '🐢', 'β'))
JS
erlc -Werror -o .. symbols.erl
erl -noshell -pa .. -eval '
    <<"🐢"/utf8>> = symbols:call(true,<<"🐢"/utf8>>,<<"β"/utf8>>),
    <<"β"/utf8>> = symbols:call(false,<<"🐢"/utf8>>,<<"β"/utf8>>),
    {'\''EXIT'\'',_} = (catch symbols:call(1,<<"x">>,<<"y">>)),
    halt().'
echo 'Seven identical live builds, BEAM and Wasm scalar calls passed'
