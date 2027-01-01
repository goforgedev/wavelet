#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
src=stdlib/encoding/byte_view.rs.wvl
"$wvl" web ByteView "$src" -o "$tmp/words.mjs"
# The signed inverse is proved. Demote just that contract in scratch
# to confirm a runtime assertion would still detect the same mistake.
sed '/^fn restoreSign(/,/^}/ {
    s/proves/ensures/
    s/-1 - acc/-acc/
}' "$src" > "$tmp/changed.rs.wvl"
sed 's/255 - byte_at(v, i)/256 - byte_at(v, i)/' "$src" > "$tmp/unsafe.rs.wvl"
sed 's/if !available(v, i, n)/if false/' "$src" > "$tmp/unbounded.rs.wvl"
"$wvl" web ByteView "$tmp/unbounded.rs.wvl" -o "$tmp/unbounded.mjs"
"$wvl" web ByteView "$tmp/changed.rs.wvl" -o "$tmp/changed.mjs"
"$wvl" web ByteView "$tmp/unsafe.rs.wvl" -o "$tmp/unsafe.mjs"
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as w from './words.mjs'
import * as changed from './changed.mjs'
import * as unsafe from './unsafe.mjs'
import * as unbounded from './unbounded.mjs'
const buf = new Uint8Array(14)
const input = new DataView(buf.buffer, 3, 8)
function read(n, value, le) {
    const suf = le ? 'le' : 'be'
    const bits = n*8
    if (n===8) input.setBigUint64(0, value, le)
    else input['setUint'+bits](0, Number(value), le)
    const part = w.window(w.view(buf), 2n, BigInt(n+1))
    const signed = w['i'+bits+suf](part, 1n)
    const unsigned = w['u'+bits+suf](part, 1n)
    assert.equal(w.Word_error(signed), '')
    assert.equal(w.Word_value(signed), BigInt.asIntN(bits,value))
    if (n===8) {
        assert.equal(w.Wide_error(unsigned), '')
        assert.equal(w.Wide_high(unsigned), value>>32n)
        assert.equal(w.Wide_low(unsigned), value&0xffffffffn)
    } else {
        assert.equal(w.Word_error(unsigned), '')
        assert.equal(w.Word_value(unsigned), value)
    }
}
for (const le of [false,true]) {
    for (let i=0n; i<65536n; i++) read(2,i,le)
    for (const n of [4,8]) {
        const sign = 1n << BigInt(n*8-1)
        for (const value of [0n,1n,sign-2n,sign-1n,sign,sign+1n,2n*sign-2n,2n*sign-1n])
            read(n,value,le)
        for (let i=0; i<n; i++) {
            for (let b=0n; b<256n; b++) {
                const x = b << BigInt(i*8)
                read(n,x,le)
                read(n,2n*sign-1n-x,le)
            }
        }
        const suf = le ? 'le' : 'be'
        const short = w.window(w.view(buf), 3n, BigInt(n-1))
        const err = w['i'+n*8+suf](short, 0n)
        assert.notEqual(w.Word_error(err), '')
    }
    input.setBigInt64(0, -(2n**63n), le)
    const fn = le ? 'i64le' : 'i64be'
    assert.throws(()=>changed[fn](changed.view(buf),3n),/ensures failed/)
    const part=unbounded.window(unbounded.view(buf),3n,7n)
    assert.throws(()=>unbounded[fn](part,0n), /requires failed/)
    assert.throws(()=>unsafe[fn](unsafe.view(buf),3n),/requires failed/)
}
console.log('Signed and unsigned reads passed in both byte orders with three caller mutations rejected')
JS
