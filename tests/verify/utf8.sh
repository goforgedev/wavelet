#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
src=stdlib/encoding/byte_view.rs.wvl
"$wvl" web ByteView "$src" -o "$tmp/reader.mjs"
# Corrupt callers while leaving the actual proven operation unchanged.
sed 's/byte_at(v, i) - 128/byte_at(v, i) - 127/' "$src" > "$tmp/digit.rs.wvl"
sed -e 's/a == 224 \&\& b < 160/a == 224 \&\& b < 159/' \
    -e 's/a == 237 \&\& b >= 160/a == 237 \&\& b > 160/' \
    -e 's/a == 244 \&\& b >= 144/a == 244 \&\& b > 144/' \
    "$src" > "$tmp/leads.rs.wvl"
"$wvl" web ByteView "$tmp/digit.rs.wvl" -o "$tmp/digit.mjs"
"$wvl" web ByteView "$tmp/leads.rs.wvl" -o "$tmp/leads.mjs"
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as w from './reader.mjs'

function read(b){
    const bytes=new Uint8Array(b.length+2)
    bytes.set(b,1)
    return w.scalar(w.cursor(w.window(w.view(bytes),1n,BigInt(b.length))))
}
const encoder=new TextEncoder()
const bytes=new Uint8Array(4)
let count=0
for(let n=0;n<=0x10ffff;n++){
    if(n>=0xd800 && n<=0xdfff) continue
    const len=encoder.encodeInto(String.fromCodePoint(n),bytes).written
    const cursor=w.cursor(w.view(bytes.subarray(0,len)))
    assert.equal(w.scalar(cursor),BigInt(n))
    count++
}
assert.equal(read([]),-1n)
assert.equal(w.scalar(w.cursor(w.window(w.view(bytes),-1n,1n))),-2n)
function first(b){
    const decoder=new TextDecoder('utf-8',{fatal:true,ignoreBOM:true})
    for (let i=0;i<b.length;i++){
        const text=decoder.decode(b.subarray(i,i+1),{stream:i+1<b.length})
        if(text.length) return text.codePointAt(0)
    }
    throw Error("expected at least one byte")
}
let invalid=0
for(const n of [0x80,0x7ff,0x800,0xd7ff,0xe000,0xffff,0x10000,0x10ffff]){
    const sequence=encoder.encode(String.fromCodePoint(n))
    for(let i=0;i<sequence.length;i++){
        if(i>0)assert.equal(read(sequence.slice(0,i)),-2n)
        for(let b=0;b<256;b++){
            const changed=sequence.slice()
            changed[i]=b
            let code
            try { code=first(changed) }
            catch { code=-2; invalid++ }
            assert.equal(read(changed),BigInt(code))
        }
    }
}
console.log(count,'Unicode scalars and',invalid,'malformed byte sequences passed')
import * as digit from './digit.mjs'
import * as leads from './leads.mjs'
function decode(reader, data){
    return reader.scalar(reader.cursor(reader.view(Uint8Array.from(data))))
}
assert.throws(()=>decode(digit,[0xc2,0xbf]),/requires failed/)
for(const invalid of [[0xe0,0x9f,0xbf],[0xed,0xa0,0x80],[0xf4,0x90,0x80,0x80]]){
    assert.equal(decode(w,invalid),-2n)
    assert.throws(()=>decode(leads,invalid), /ensures failed/)
}
JS
