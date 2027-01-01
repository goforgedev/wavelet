#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
bytes=stdlib/encoding/byte_view.rs.wvl
json=stdlib/encoding/json_stream.rs.wvl
zip=stdlib/encoding/archive.rs.wvl

# Build the ordinary callers directly against the checked library.
# No extracted definitions or additional clauses on the positive path.
test "$("$wvl" exec EncodingCalls.main "$bytes" "$json" "$zip" \
    tests/verify/encoding.rs.wvl)" = 42
"$wvl" compile ClassifierCheck.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
    tests/verify/classifiers_receipt.rs.wvl -o "$tmp/receipt.cjs"
check() {
    local got
    got=$({ printf %s "$1"; cat "$2"; } | node --stack-size=4000 "$tmp/receipt.cjs")
    test "$got" = "$3" || { echo "Unexpected result $got for $2" >&2; exit 1; }
}
check U "$bytes" 42
check W "$bytes" 42
check F "$bytes" 42
check J "$json" 42
check H "$json" 42
check R "$json" 42
check S "$json" 42
check Z "$zip" 42

# For a changed declaration check the diagnostic,
# the absence of an artifact and the independent kernel verdict.
reject() {
    local tag=$1 owner=$2 key=$3 src=$4 change=$5 diagnostic=$6
    shift 6
    sed "/^fn $key(/,/^}/$change" "$src" > "$tmp/changed.rs.wvl"
    if "$wvl" web "$owner" "$@" "$tmp/changed.rs.wvl" -o "$tmp/bad.mjs" \
        > "$tmp/log" 2>&1; then
        echo "accepted $owner.$key mutation" >&2; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq "$diagnostic" "$tmp/log" || { cat "$tmp/log"; exit 1; }
    check "$tag" "$tmp/changed.rs.wvl" 1
}
stripped() {
    local tag=$1 key=$2 src=$3
    sed "/^fn $key(/,/^}/ {
        /^    proves\$/,/^    }\$/d
    }" "$src" > "$tmp/stripped.rs.wvl"
    check "$tag" "$tmp/stripped.rs.wvl" 1
}
reject U ByteView continuation "$bytes" 's/b < 192/b <= 192/' "proof failed for b=192"
reject J JsonStream digit "$json" 's/b <= 57/b <= 58/' "proof failed for b=58" "$bytes"
reject Z Archive safe "$zip" 's/c == 95 || c == 45/c == 94 || c == 45/' "proof failed for c=94" "$bytes"
stripped U continuation "$bytes"
stripped F appendPayload "$bytes"
reject F ByteView appendPayload "$bytes" 's/2097151/2097150/' \
    'proof failed for prefix=32767, payload=63'
stripped W appendByte "$bytes"
reject W ByteView appendByte "$bytes" 's/5807/5806/' \
    'proof failed for acc=36028797018963967, b=255'
reject W ByteView appendByte "$bytes" 's/36028797018963967/72057594037927935/' \
    'signed overflow for acc=72057594037927935, b=255'
stripped J digit "$json"
stripped Z safe "$zip"
stripped H hex "$json"
reject H JsonStream hex "$json" 's/^            b - 55$/            b - 56/' \
    'proof failed for b=65' "$bytes"
reject H JsonStream hex "$json" 's/b >= 97/b >= 98/' \
    'proof failed for b=97' "$bytes"
reject H JsonStream hex "$json" 's/^                -1$/                0/' \
    'proof failed for b=0' "$bytes"
# Some of these changes affect BOTH the body and the claim. Agreement
# on bounded representatives is insufficient if signed arithmetic may
# occur on the tails, or if a branch exceeds the declared digit family.
for change in 's/^ *-1$/                b - 1/' \
    's/b >= 97 && b <= 102/b >= 97/' \
    's/^ *-1$/                -2/' \
    's/b - 55/b - 54/' \
    's/b - 55/b * 55/'; do
    reject H JsonStream hex "$json" "$change" \
        'proof needs lower and upper Int bounds' "$bytes"
done

# The off-by-one and one-bit-short maxima have different refusal paths
# in the kernel. The latter still describes a well-formed bit vector.
stripped R appendHex "$json"
for max in 65534 32767; do
    reject R JsonStream appendHex "$json" "s/65535/$max/" \
        'proof failed for v=4095, digit=15' "$bytes"
done
for change in 's/v \* 16/v * 17/' 's/0 <= v/-1 <= v/' \
    's/v \* 16 + digit/digit * 16 + v/' 's/0 <= digit/0 <= v/'; do
    reject R JsonStream appendHex "$json" "$change" \
        'proof needs lower and upper Int bounds' "$bytes"
done

# Scale the same high field to the exact signed ceiling. The raw
# control intentionally omits both clauses to observe trap behavior.
{
    echo 'module JsonStream'
    echo 'export appendHex, raw'
    sed -n '/^fn appendHex(/,/^}/p' "$json" |
        sed 's/4095/576460752303423487/;s/65535/9223372036854775807/'
    echo 'fn raw(v:Int,digit:Int)->Int { v * 16 + digit }'
} > "$tmp/large.rs.wvl"
"$wvl" web JsonStream "$tmp/large.rs.wvl" -o "$tmp/large.mjs"
check L "$tmp/large.rs.wvl" 42
reject L JsonStream appendHex "$tmp/large.rs.wvl" \
    's/576460752303423487/1152921504606846975/' \
    'signed overflow for v=1152921504606846975, digit=15'
(
    cd "$tmp"
    node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {appendHex,raw} from './large.mjs'
const min = -(2n**63n), max = -min-1n, hi = max/16n
assert.equal(appendHex(hi,15n), max)
assert.equal(appendHex(hi,14n), max-1n)
assert.equal(raw(min/16n,0n), min)
assert.equal(raw(min/16n,1n), min+1n)
assert.throws(()=>raw(hi+1n,0n), /Int overflow/)
assert.throws(()=>raw(min/16n-1n,15n), /Int overflow/)
for (const v of [min, min+1n, min/16n, -1n, hi+1n, max])
    assert.throws(()=>appendHex(v,0n), /requires failed/)
for (const d of [min, -1n, 16n, max])
    assert.throws(()=>appendHex(hi,d), /requires failed/)
JS
)
# Compare the very same private body with an independent decoder on
# the complete permitted domain. Only this scratch module exports it.
{
    echo 'module JsonStream'
    echo 'export pairCode'
    sed -n '/^fn pairCode(/,/^}/p' "$json"
} > "$tmp/pairs.rs.wvl"
"$wvl" web JsonStream "$tmp/pairs.rs.wvl" -o "$tmp/pairs.mjs"
(
    cd "$tmp"
    node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {pairCode} from './pairs.mjs'
for (let h=0xd800; h<0xdc00; h++) {
    for (let l=0xdc00; l<0xe000; l++) {
        const expected = String.fromCharCode(h,l).codePointAt(0)
        assert.equal(pairCode(BigInt(h),BigInt(l)), BigInt(expected))
    }
}
JS
)
echo 'All 1,048,576 legal pairs matched codePointAt'
stripped S pairCode "$json"
reject S JsonStream pairCode "$json" 's/1114111/1114110/' \
    'proof failed for high=56319, low=57343' "$bytes"
for change in 's/high - 55296/high - 55295/' 's/low - 56320/low - 56321/' \
    's/+ 65536/+ 65535/' 's/low <= 57343/low <= 57344/' \
    's/\* 1024/* 1023/' 's/low - 56320/high - 56320/'; do
    reject S JsonStream pairCode "$json" "$change" \
        'proof needs lower and upper Int bounds' "$bytes"
done
# The two caller checks are runtime obligations. Admitting one
# additional high or low unit must trip the helper precondition.
for change in 's/x >= 56320/x >= 56321/' 's/b < 56320/b < 56319/'; do
    sed "$change" "$json" > "$tmp/caller.rs.wvl"
    if "$wvl" exec EncodingCalls.main "$bytes" "$tmp/caller.rs.wvl" "$zip" \
        tests/verify/encoding.rs.wvl > "$tmp/log" 2>&1; then
        echo "accepted a surrogate outside the guarded pair" >&2
        exit 1
    fi
    grep -Fq 'requires failed' "$tmp/log" || { cat "$tmp/log"; exit 1; }
done
echo '1,280 public byte cases, 1,024 table entries and 2,048 valid surrogate pairs passed'
echo '36 negative proof controls and two broken caller guards rejected'
bash tests/verify/words.sh "$wvl"
bash tests/verify/utf8.sh "$wvl"
bash tests/verify/affine.sh "$wvl"
