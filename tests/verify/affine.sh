#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
bytes=stdlib/encoding/byte_view.rs.wvl
hex=stdlib/encoding/binary_hex.rs.wvl
shp=stdlib/encoding/shapefile.rs.wvl
"$wvl" compile AffineReceipt.main stdlib/compiler/{bytes,tokens}.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
    tests/verify/affine_receipt.rs.wvl -o "$tmp/replay.cjs"
# Run the independent source translation even when ordinary compilation
# refused the input. A compiler rejection cannot mask a bad receipt.
replay() {
    local got
    got=$({ printf %s "$1"; cat "$2"; } | node --stack-size=4000 "$tmp/replay.cjs")
    test "$got" = "$3" || { echo "Got $got, expected $3 for $2"; cat "$2"; exit 1; }
}
reject() {
    local tag=$1 owner=$2 src=$3 why=$4
    shift 4
    if "$wvl" web "$owner" "$@" "$src" -o "$tmp/bad.mjs" >"$tmp/log" 2>&1; then
        echo "Accepted invalid declaration $src" >&2; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq "$why" "$tmp/log" || { cat "$tmp/log"; exit 1; }
    replay "$tag" "$src" 1
}
replay S "$bytes" 42
replay H "$hex" 42
replay D "$hex" 42
sed '/^fn digit(/,/^}/s/n > 15/n > 16/g' "$hex" > "$tmp/high.rs.wvl"
reject D BinaryHex "$tmp/high.rs.wvl" 'byte index out of bounds for n=16' "$bytes"
sed '/^fn digit(/,/^}/s/n < 0/n < -1/g' "$hex" > "$tmp/low.rs.wvl"
reject D BinaryHex "$tmp/low.rs.wvl" 'byte index out of bounds for n=-1' "$bytes"
sed '/^        byte_at(/s/0123456789abcdef/01234X6789abcdef/' "$hex" > "$tmp/letter.rs.wvl"
reject D BinaryHex "$tmp/letter.rs.wvl" 'unmatched byte lookup for n=0' "$bytes"
replay P "$shp" 42
sed '/^fn order(/,/^}/s/^        (-9223372036854775807 - 1) - bits$/        -9223372036854775807 - bits/' \
    "$shp" > "$tmp/negative.rs.wvl"
reject P Shapefile "$tmp/negative.rs.wvl" \
    'proof failed for bits=-9223372036854775808' "$bytes"
sed '/^fn order(/,/^}/s/^    if bits < 0$/    if bits <= 0/' "$shp" > "$tmp/zero.rs.wvl"
reject P Shapefile "$tmp/zero.rs.wvl" 'proof failed for bits=0' "$bytes"
"$wvl" web Shapefile "$bytes" "$shp" -o "$tmp/shp.mjs"
# The outer ring begins at byte 160. Alternate only the sign bit of
# its first x. A nonzero subnormal must still break ring closure.
sed 's/if good \&\&/if !bad(replace(167, 128)) \&\& bad(replace(160, 1)) \&\& good \&\&/' \
    tests/encoding/shapefile.rs.wvl > "$tmp/ring.rs.wvl"
grep -Fq '!bad(replace(167, 128))' "$tmp/ring.rs.wvl"
test "$("$wvl" exec ShapefileChecks.main "$bytes" "$shp" "$tmp/ring.rs.wvl")" = 42
sed 's/-1 - acc/-acc/' "$bytes" > "$tmp/sign.rs.wvl"
reject S ByteView "$tmp/sign.rs.wvl" \
    'proof failed for acc=9223372036854775807, negative=true'
sed 's/4611686018427387903/4611686018427387904/g' "$hex" > "$tmp/size.rs.wvl"
reject H BinaryHex "$tmp/size.rs.wvl" 'signed overflow for n=4611686018427387904' "$bytes"
sed 's/^        2 \* n$/        2 * n - 1/' "$hex" > "$tmp/short.rs.wvl"
reject H BinaryHex "$tmp/short.rs.wvl" 'proof failed for n=0' "$bytes"
"$wvl" web BinaryHex "$bytes" "$hex" -o "$tmp/hex.mjs"

line() {
    printf 'module Line\nexport apply\nfn apply(x:Int)->Int %s\n' "$1" > "$tmp/line.rs.wvl"
}
valid() {
    line "$1"
    "$wvl" web Line "$tmp/line.rs.wvl" -o "$tmp/$2.mjs"
    replay A "$tmp/line.rs.wvl" 42
}
invalid() {
    line "$1"
    reject A Line "$tmp/line.rs.wvl" "$2"
}
valid 'requires{x>= -2305843009213693952 && x<=2305843009213693951}
    proves{result>= -9223372036854775805 && result<=9223372036854775807
        && result == x+x+x+x+3} {4*x+3}' scale
valid 'requires{x>=0 && x<=1}
    proves{result<=0} {(-9223372036854775807-1)*x}' wide
valid 'requires{x>= -1 && x<=1}
    proves{result==-2147483648*x} {x*(-2147483648)}' minus
valid 'proves{result==x} {x}' identity
invalid 'proves{result==x} {(x+1)-1}' 'signed overflow for x=9223372036854775807'
invalid 'proves{result==x} {(x-1)+1}' 'signed overflow for x=-9223372036854775808'
invalid 'proves{result==0} {x*2-x-x}' 'signed overflow'
invalid 'proves{result<=0} {-x}' 'signed overflow for x=-9223372036854775808'
invalid 'requires{x>=0 && x<=2} proves{result>=0}
    {4611686018427387904*x}' 'signed overflow for x=2'
invalid 'requires{x>=0 && x<=2} proves{result<=0}
    {(-9223372036854775807-1)*x}' 'signed overflow for x=2'
invalid 'proves{result+1>x} {x}' 'signed overflow in proof for x=9223372036854775807'
invalid 'requires{x>=5 && x<5} proves{result>=0} {x}' 'proof requires a nonempty domain'
invalid 'proves{if x==41 {result==42} else {result==x}} {x}' 'proof failed for x=41'
invalid 'proves{result==x} {if x==41 {42} else {x}}' 'proof failed for x=41'
invalid 'proves{result>=0} {x*x}' 'proof needs lower and upper Int bounds'
invalid 'proves{result!=0} {x}' 'proof needs lower and upper Int bounds'
# The index expression may be affine. Endpoint reads themselves
# do not suffice to compare tables that differ only in the middle.
valid 'requires{x>=65 && x<69}
    proves{result==byte_at(b"abcd",x-65)} {byte_at(b"abcd",x-65)}' offset
cp "$tmp/line.rs.wvl" "$tmp/offset.rs.wvl"
valid 'requires{x>=65 && x<69}
    proves{result==byte_at(b"aZcd",x-65)} {byte_at(b"aZcd",x-65)}' other
if "$wvl" verify --entry Line.apply "$tmp/offset.rs.wvl" \
    --against "$tmp/line.rs.wvl" >"$tmp/log" 2>&1; then
    echo 'Accepted a receipt for a changed byte table' >&2; exit 1
fi
grep -Fq 'kernel replay rejected' "$tmp/log" || { cat "$tmp/log"; exit 1; }
valid 'requires{x>=0 && x<=3}
    proves{result==byte_at(b"a1b2c3d4",2*x+1)} {byte_at(b"a1b2c3d4",2*x+1)}' stride
valid 'requires{x>=65 && x<69}
    proves{result==byte_at(b"abcd",68-x)} {byte_at(b"abcd",68-x)}' reverse
invalid 'requires{x>=65 && x<69}
    proves{result==byte_at(b"abcd",x-64)} {byte_at(b"abcd",x-65)}' \
    'unmatched byte lookup for x=65'
invalid 'requires{x>=9223372036854775805}
    proves{result==byte_at(b"abcd",x+3)} {byte_at(b"abcd",x+3)}' \
    'signed overflow in byte index for x=9223372036854775807'
invalid 'requires{x>=0 && x<=3}
    proves{result==byte_at(b"ab\x63d",x)} {byte_at(b"ab\x63d",x)}' \
    'unsupported proof fragment'
line 'requires{x>=0 && x<=3}
    proves{result==byte_at(b"abcd",x)} {byte_at(b"abcd",x)}'
echo 'fn byte_at(a:Bytes,i:Int)->Int {7}' >> "$tmp/line.rs.wvl"
reject A Line "$tmp/line.rs.wvl" 'ambiguous'
sed '2i\
import Override (byte_at)
' "$tmp/offset.rs.wvl" > "$tmp/override.rs.wvl"
replay A "$tmp/override.rs.wvl" 1
sed '2i\
struct byte { at: Int }
' "$tmp/offset.rs.wvl" > "$tmp/accessor.rs.wvl"
reject A Line "$tmp/accessor.rs.wvl" 'ambiguous'
sed 's/apply(x:/apply(byte_at:/;s/x >=/byte_at >=/g;s/x </byte_at </g;s/x - 65/byte_at - 65/g' \
    "$tmp/offset.rs.wvl" > "$tmp/local.rs.wvl"
reject A Line "$tmp/local.rs.wvl" 'expected function'
table=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
valid "requires{x>=0 && x<=63}
    proves{result==byte_at(b\"$table\",x)} {byte_at(b\"$table\",x)}" edge
invalid "requires{x>=0 && x<=63}
    proves{result==byte_at(b\"${table}a\",x)} {byte_at(b\"${table}a\",x)}" \
    'unsupported proof fragment'
valid 'requires{x>=1} proves{result>0} {1}' first
cp "$tmp/line.rs.wvl" "$tmp/first.rs.wvl"
valid 'requires{x>=2} proves{result>0} {1}' second
if "$wvl" verify --entry Line.apply "$tmp/first.rs.wvl" \
    --against "$tmp/line.rs.wvl" >"$tmp/log" 2>&1; then
    echo 'Accepted a receipt for a moved domain' >&2; exit 1
fi
grep -Fq 'kernel replay rejected' "$tmp/log" || { cat "$tmp/log"; exit 1; }
(
    cd "$tmp"
    node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import {microdegrees} from './shp.mjs'
import {encodedLen,digit} from './hex.mjs'
import {apply as offset} from './offset.mjs'
import {apply as reverse} from './reverse.mjs'
import {apply as stride} from './stride.mjs'
import {apply as scale} from './scale.mjs'
import {apply as wide} from './wide.mjs'
import {apply as minus} from './minus.mjs'
import {apply as identity} from './identity.mjs'
const min=-(2n**63n), max=-min-1n
for (const n of [min,min+1n,-1n,0n,1n,max/2n,max/2n+1n,max]) {
    assert.equal(identity(n),n)
    assert.equal(encodedLen(n),n<0n||n>max/2n ? -1n : 2n*n)
}
for (let n=-1n; n<=16n; n++) {
    const expected = '0123456789abcdef'[Number(n)]
    assert.equal(digit(n),expected ? BigInt(expected.charCodeAt(0)) : -1n)
}
assert.equal(digit(min),-1n)
assert.equal(digit(max),-1n)
for (let i=0n; i<4n; i++) {
    assert.equal(offset(65n+i),97n+i)
    assert.equal(reverse(65n+i),100n-i)
    assert.equal(stride(i),49n+i)
}
assert.throws(()=>offset(64n),/requires failed/)
assert.throws(()=>offset(69n),/requires failed/)
const b=new DataView(new ArrayBuffer(8))
for (const x of [-180,-90.5,-1,-0,0,1,90.5,180]) {
    b.setFloat64(0,x)
    assert.equal(microdegrees(b.getBigInt64(0)),BigInt(x*1e6))
}
assert.equal(wide(1n),min)
assert.equal(wide(0n),0n)
assert.equal(minus(-1n),2147483648n)
assert.equal(scale(min/4n),min+3n)
assert.equal(scale(max/4n),max)
assert.throws(()=>scale(max/4n+1n),/requires failed/)
assert.throws(()=>scale(min/4n-1n),/requires failed/)
JS
)
echo 'Signed affine bounds, four shipped functions, 27 refused declarations and stale replay passed'
# Keep the test injectors outside the production module. Attribute
# rejection to the kernel, not to the ordinary proof checker.
sed 's/^    affineGoal$/    affineGoal, Grid, Span, Cells, Thresholds, build, adjacent, addSafe, exactSum, exactDouble, multiplySafe, fromWord/' \
    compiler/kernel/affine.rs.wvl > "$tmp/partition.rs.wvl"
test "$("$wvl" exec PartitionTest.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer}.rs.wvl \
    "$tmp/partition.rs.wvl" tests/verify/partition.rs.wvl)" = 42
echo 'Kernel rejected eight broken partitions and checked successor edges and 48 signed arithmetic cases'
# In a scratch copy, move only the decision at x=0, or invert the flag.
# Also offer 5 in place of 4 on unrelated arithmetic without zero guards.
sed -e 's/^fn merge(/fn originalMerge(/' \
    -e 's/^fn binary(/fn originalBinary(/' \
    -e 's/^fn cmp(/fn originalCmp(/' \
    -e '/^fn active(/,/^}/s/^        Trial_flag(t)$/        !Trial_flag(t)/' \
    "$tmp/partition.rs.wvl" > "$tmp/decisions.rs.wvl"
cat >>"$tmp/decisions.rs.wvl" <<'WVL'
fn cmp(k: Text, x: Int, y: Int) -> Bool
{
    originalCmp(k, x, y) == (x != 0 || y != 0)
}

// Change the first shift in 4*4 from 8 to 9, and the first
// shift-plus-factor step in 7*7 from 21 to 22.
fn merge(a: Num, b: Num, k: Int) -> Num
{
    let v = originalMerge(a, b, k);
    if k == 1 && (word(v) == 8 || word(v) == 21)
    {
        fromWord(word(v) + 1)
    }
    else
    {
        v
    }
}

fn binary(t: Trial, op: Text, a: Node, b: Node) -> Num
{
    let v = originalBinary(t, op, a, b);
    if word(v) == 4
    {
        fromWord(5)
    }
    else
    {
        v
    }
}
WVL
test "$("$wvl" exec PartitionTest.mutant stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer}.rs.wvl \
    "$tmp/decisions.rs.wvl" tests/verify/partition.rs.wvl)" = 42
echo 'Kernel rejected seven incorrect guard decisions and four altered limb results'
# Keep Python optional for installed compiler users.
if [[ "${2:-}" = --oracle ]]; then
    python3 tests/verify/arithmetic_oracle.py > "$tmp/batch.rs.wvl"
    test "$("$wvl" exec PartitionTest.main stdlib/compiler/bytes.rs.wvl \
        compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer}.rs.wvl \
        "$tmp/partition.rs.wvl" "$tmp/batch.rs.wvl")" = 42
    echo '680 signed kernel operations matched the Python integer oracle'
fi
