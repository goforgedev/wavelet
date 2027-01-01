#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
receipt=${2:-"$tmp/replay.cjs"}
if [[ -z ${2:-} ]]; then
    "$wvl" compile AffineReceipt.main stdlib/compiler/{bytes,tokens}.rs.wvl \
        compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
        tests/verify/affine_receipt.rs.wvl -o "$receipt"
fi
src=stdlib/io/bufio.rs.wvl
recheck() {
    local result
    result=$({ printf %s "$1"; cat "$2"; } | node --stack-size=4000 "$receipt")
    test "$result" = "$3" || { echo "replay returned $result on $2"; exit 1; }
}
recheck T "$src" 42
"$wvl" web Bufio "$src" -o "$tmp/bufio.mjs"
reject() {
    local name=$1 spec=$2
    local file="$tmp/$name.rs.wvl"
    sed "$spec" "$src" > "$file"
    if cmp -s "$src" "$file"; then echo "empty mutation $name"; exit 1; fi
    if "$wvl" web Bufio "$file" -o "$tmp/bad.mjs" >"$tmp/log" 2>&1; then
        echo "surviving mutation $name"; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -q 'unsupported proof fragment' "$tmp/log" || { cat "$tmp/log"; exit 1; }
    recheck T "$file" 1
}
reject lost '/^fn dropCR(/,/^}/s/n > 0 && prefixLast/prefixLast/'
reject late '/^fn dropCR(/,/^}/s/n > 0 && prefixLast(data, n) == 13/prefixLast(data, n) == 13 \&\& n > 0/'
reject empty '/^fn dropCR(/,/^}/s/n > 0 && prefixLast/n >= 0 \&\& prefixLast/'
reject wrongLength '/^fn dropCR(/,/^}/s/let n = byte_len(data)/let n = byte_len(b"x")/'
reject other '/^fn dropCR(/,/^}/s/prefixLast(data, n)/prefixLast(b"", n)/'
reject offset '/^fn dropCR(/,/^}/s/prefixLast(data, n)/prefixLast(data, n + 1)/'
reject literal 's/prefixLast(data, n) == 13/prefixLast(data, n) == 14/'
reject slice 's/byte_slice(data, 0, n - 1)/byte_slice(data, 0, n - 2)/'
reject sliceSource 's/byte_slice(data, 0, n - 1)/byte_slice(b"", 0, n - 1)/'
reject contract 's/byte_len(result) == byte_len(data) - 1/byte_len(result) == byte_len(data) - 2/'
reject unchanged 's/byte_len(result) == byte_len(data)$/byte_len(result) == byte_len(data) - 1/'
reject postByte 's/byte_at(data, byte_len(data) - 1) == 13/byte_at(data, byte_len(data) - 1) == 14/'
# The callee alone still passes. Its stricter premise no longer
# follows from the caller, so both ordinary and independent checks fail.
reject stronger 's/n > 0 && n <= byte_len(data)/n > 1 \&\& n <= byte_len(data)/'
recheck B "$tmp/stronger.rs.wvl" 42
# Changing both literals preserves the new function's claim but
# invalidates its predecessor's certificate.
sed '/^fn dropCR(/,/^}/s/== 13/== 14/g' "$src" > "$tmp/changed.rs.wvl"
recheck T "$tmp/changed.rs.wvl" 42
if "$wvl" verify --entry Bufio.dropCR "$src" --against "$tmp/changed.rs.wvl" \
    >"$tmp/log" 2>&1; then
    echo 'Old receipt validated a different byte'; exit 1
fi
grep -q 'kernel replay rejected' "$tmp/log" || { cat "$tmp/log"; exit 1; }
# A different callee name, threshold, byte and inspection position.
cat >"$tmp/line.rs.wvl" <<'WVL'
module Line
export apply
fn beforeLast(bs:Bytes,k:Int)->Int
    requires{k>=2 && k<=byte_len(bs)}
    proves{result==byte_at(bs,k-2)}
{byte_at(bs,k-2)}
fn apply(src:Bytes)->Bytes
    proves{if byte_len(src)>=2 && byte_at(src,byte_len(src)-2)==90
        {byte_len(result)==byte_len(src)-1}else{byte_len(result)==byte_len(src)}}
{
    let count=byte_len(src);
    if count>1 && beforeLast(src,count)==90
    {byte_slice(src,0,count-1)}else{src}
}
WVL
"$wvl" web Line "$tmp/line.rs.wvl" -o "$tmp/second.mjs"
recheck A "$tmp/line.rs.wvl" 42
(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {dropCR} from './bufio.mjs'
import {apply} from './second.mjs'
const empty=new Uint8Array()
assert.deepEqual(dropCR(empty),empty)
assert.deepEqual(apply(empty),empty)
for (let x=0; x<256; ++x) {
    const one=Uint8Array.of(x)
    assert.deepEqual(dropCR(one),x===13 ? empty : one)
    assert.deepEqual(apply(one),one)
    for (let y=0; y<256; ++y) {
        const two=Uint8Array.of(x,y)
        assert.deepEqual(dropCR(two),y===13 ? one : two)
        assert.deepEqual(apply(two),x===90 ? one : two)
    }
}
JS
)
echo 'Prefix call and result lengths passed on 65,793 buffers per caller and 13 mutations'
