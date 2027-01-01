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
replay N "$hex" 42
sed '/^fn nibble(/,/^}/s/b <= 70/b < 70/' "$hex" > "$tmp/upper.rs.wvl"
reject N BinaryHex "$tmp/upper.rs.wvl" 'proof failed for b=70' "$bytes"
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
# Prefix evidence names a formal Bytes slot. Supplying the same
# runtime data twice must not make different slots interchangeable.
bufio=stdlib/io/bufio.rs.wvl
replay B "$bufio" 42
"$wvl" web Bufio "$bufio" -o "$tmp/bufio.mjs"
sed 's/n > 0 && n <= byte_len/n >= 0 \&\& n <= byte_len/' "$bufio" > "$tmp/empty.rs.wvl"
reject B Bufio "$tmp/empty.rs.wvl" 'byte index out of bounds for n=0'
sed 's/byte_at(data, n - 1)/byte_at(data, n)/' "$bufio" > "$tmp/end.rs.wvl"
reject B Bufio "$tmp/end.rs.wvl" 'byte index out of bounds for n='

prefixLine() {
    cat > "$tmp/prefix.rs.wvl" <<WVL
module Line
export apply
fn apply(a:Bytes,b:Bytes,n:Int)->Int
    requires{$1}
    proves{result==byte_at($2)}
{byte_at($3)}
WVL
}
prefixValid() {
    prefixLine "$2" "$3" "$3"
    "$wvl" web Line "$tmp/prefix.rs.wvl" -o "$tmp/$1.mjs"
    replay A "$tmp/prefix.rs.wvl" 42
}
prefixInvalid() {
    prefixLine "$2" "$3" "$4"
    reject A Line "$tmp/prefix.rs.wvl" "$1"
}
a='n>0 && n<=byte_len(a)'
b='n>0 && n<=byte_len(b)'
prefixValid headA "$a" 'a,n-1'
cp "$tmp/prefix.rs.wvl" "$tmp/saved.rs.wvl"
prefixValid headB "$b" 'b,n-1'
if "$wvl" verify --entry Line.apply "$tmp/saved.rs.wvl" \
    --against "$tmp/prefix.rs.wvl" >"$tmp/log" 2>&1; then
    echo 'Replayed the first parameter receipt for the second' >&2; exit 1
fi
grep -Fq 'kernel replay rejected' "$tmp/log" || { cat "$tmp/log"; exit 1; }
prefixValid back 'byte_len(b)>=n && n>=2' 'b,n-2'
prefixValid descending '(n>=3 && n<=5) && n<=byte_len(a)' 'a,5-n'
prefixValid upper 'n>=9223372036854775806 && n<=byte_len(a)' 'a,n-1'
why='same Bytes input'
prefixInvalid "$why" "$b" 'a,n-1' 'a,n-1'
prefixInvalid "$why" "$a" 'a,n-1' 'b,n-1'
prefixInvalid "$why" "$a" 'b,n-1' 'a,n-1'
prefixInvalid "$why" "$a" 'a,n-2' 'a,n-1'
prefixInvalid "$why" 'n>0 && n>=byte_len(a)' 'a,n-1' 'a,n-1'
prefixInvalid "$why" 'n>0 && n<10' 'a,n-1' 'a,n-1'
prefixInvalid 'proof requires a nonempty domain' \
    '(n>0 && n<0) && n<=byte_len(a)' 'a,n-1' 'a,n-1'
prefixInvalid 'byte index out of bounds for n=1' "$a" 'a,n-2' 'a,n-2'
prefixInvalid 'signed overflow in byte index for n=9223372036854775807' \
    "$a" 'a,(n+1)-2' 'a,(n+1)-2'
sed 's/b: Bytes/a: Bytes/' "$tmp/saved.rs.wvl" > "$tmp/duplicate.rs.wvl"
reject A Line "$tmp/duplicate.rs.wvl" 'shadowed'
prefixLine "$a" 'a,n-1' 'a,n-1'
echo 'fn byte_len(data:Bytes)->Int {3}' >> "$tmp/prefix.rs.wvl"
reject A Line "$tmp/prefix.rs.wvl" 'ambiguous'
sed '2i\
import Override (byte_len)
' "$tmp/saved.rs.wvl" > "$tmp/length.rs.wvl"
replay A "$tmp/length.rs.wvl" 1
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
import {dropCR} from './bufio.mjs'
import {apply as headA} from './headA.mjs'
import {apply as headB} from './headB.mjs'
import {apply as back} from './back.mjs'
import {apply as descending} from './descending.mjs'
const left=Uint8Array.of(20,21,22,23,13)
const right=Uint8Array.of(30,31,32)
const empty=new Uint8Array()
assert.deepEqual(dropCR(left),left.slice(0,-1))
assert.deepEqual(dropCR(right),right)
assert.deepEqual(dropCR(empty),empty)
assert.deepEqual(dropCR(Uint8Array.of(13)),empty)
assert.equal(headA(left,empty,5n),13n)
assert.equal(headB(empty,right,3n),32n)
assert.equal(back(empty,right,2n),30n)
assert.equal(descending(left,empty,3n),22n)
for (const n of [-1n,0n,6n,9223372036854775807n]) {
    assert.throws(()=>headA(left,right,n),/requires failed/)
}
assert.throws(()=>headB(left,right,4n),/requires failed/)
assert.throws(()=>back(left,right,1n),/requires failed/)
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
echo 'Signed affine bounds, six shipped functions, 41 refused declarations and stale replay passed'
bash tests/verify/trim.sh "$wvl" "$tmp/replay.cjs"
bash tests/verify/nibble.sh "$wvl" "$tmp/replay.cjs"
bash tests/verify/quotient.sh "$wvl" "$tmp/replay.cjs"
bash tests/verify/subrange.sh "$wvl" "$tmp/replay.cjs"
bash tests/verify/octet.sh "$wvl" "$tmp/replay.cjs"
# Keep the test injectors outside the production module. Attribute
# rejection to the kernel, not to the ordinary proof checker.
sed 's/^    affineGoal$/    affineGoal, Grid, Span, Cells, Thresholds, build, adjacent, addSafe, exactSum, exactDouble, multiplySafe, divisionRange, subviewCorner, oneCorner, fromWord/' \
    compiler/kernel/affine.rs.wvl > "$tmp/partition.rs.wvl"
test "$("$wvl" exec PartitionTest.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer}.rs.wvl \
    "$tmp/partition.rs.wvl" tests/verify/partition.rs.wvl)" = 42
echo 'Kernel rejected eight broken partitions and checked successor edges, 48 signed arithmetic cases, eight quotient cases, eight subrange cases and eight one-byte reads'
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
