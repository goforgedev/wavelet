#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
receipt=${2:-"$tmp/receipt.cjs"}
if [[ -z ${2:-} ]]; then
    "$wvl" compile AffineReceipt.main stdlib/compiler/{bytes,tokens}.rs.wvl \
        compiler/parser/*.rs.wvl compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
        tests/verify/affine_receipt.rs.wvl -o "$receipt"
fi
src=stdlib/encoding/byte_view.rs.wvl
check() {
    local got
    got=$({ printf V; cat "$1"; } | node --stack-size=4000 "$receipt")
    [[ $got == "$2" ]] || { echo "Replay $got on $1"; exit 1; }
}
check "$src" 42
"$wvl" verify --entry ByteView.window "$src"
"$wvl" web ByteView "$src" -o "$tmp/shipped.mjs"
mkdir "$tmp/in"
cp "$src" "$tmp/in/"
for view in rs py ml ex law lisp logo; do
    "$wvl" convert "$tmp/in" --to "$view" -o "$tmp/$view" > "$tmp/log"
    file="$tmp/$view/byte_view.$view.wvl"
    "$wvl" verify --entry ByteView.window "$src" --against "$file" > "$tmp/log"
    "$wvl" web ByteView "$file" -o "$tmp/$view.mjs"
    cmp "$tmp/shipped.mjs" "$tmp/$view.mjs"
done

# Struct, fields and helpers are identified by their roles. The
# independent reader accepts renames but checks the precise field order.
{
    printf 'module ByteView\n\nexport Frame, window\n\n'
    sed -n '/^struct View$/,/^}/p;/^fn valid(/,/^fn octet(/{ /^fn octet(/!p; }' "$src" |
        sed 's/View/Frame/g;s/bytes/data/g;s/start/base/g;s/length/span/g;s/valid/stored/g;s/available/fits/g'
} > "$tmp/other.rs.wvl"
"$wvl" web ByteView "$tmp/other.rs.wvl" -o "$tmp/other.mjs"
check "$tmp/other.rs.wvl" 42
# Offer an ambiguous field reference directly to independent replay.
# Compilation also rejects the duplicate generated accessor.
cp "$tmp/other.rs.wvl" "$tmp/duplicate.rs.wvl"
printf '\nfn Frame_span(f: Frame) -> Int { 0 }\n' >> "$tmp/duplicate.rs.wvl"
check "$tmp/duplicate.rs.wvl" 1
"$wvl" verify --entry ByteView.window "$src" --against "$tmp/other.rs.wvl"
sed 's/base: Int,/span: Int,/;s/span: Int$/base: Int/' "$tmp/other.rs.wvl" > "$tmp/swapped.rs.wvl"
check "$tmp/swapped.rs.wvl" 1
if "$wvl" verify --entry ByteView.window "$src" --against "$tmp/swapped.rs.wvl" \
    > "$tmp/log" 2>&1; then echo 'Old receipt reused for a different layout'; exit 1; fi
grep -Fq 'unsupported proof fragment' "$tmp/log" || { cat "$tmp/log"; exit 1; }

(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as w from './shipped.mjs'
const points=[-(1n<<63n),-1n,0n,1n,2n,3n,4n,5n,(1n<<63n)-1n]
for(const n of [0,4]){
  const bytes=Uint8Array.from({length:n},(_,i)=>i+10)
  for(const start of points) for(const length of points){
    const v=w.View(bytes,start,length)
    const inside=0n<=start && 0n<=length && start+length<=BigInt(n)
    assert.equal(w.valid(v),inside)
    for(const pos of points) for(const size of points){
      const ok=inside && 0n<=pos && 0n<=size && pos+size<=length
      const r=w.window(v,pos,size)
      assert.equal(w.available(v,pos,size),ok)
      assert.equal(w.valid(r),ok)
      assert.equal(w.View_bytes(r),bytes)
      assert.equal(w.View_start(r),ok ? start+pos : 0n)
      assert.equal(w.View_length(r),ok ? size : -1n)
    }
  }
}
JS
)
reject() {
    local file="$tmp/$1.rs.wvl"
    sed "/^fn $2(/,/^}/ {
        $3
    }" "$src" > "$file"
    if cmp -s "$file" "$src"; then echo "empty mutation $1"; exit 1; fi
    if "$wvl" web ByteView "$file" -o "$tmp/bad.mjs" > "$tmp/log" 2>&1; then
        echo "unexpected success on $1"; exit 1
    fi
    test ! -e "$tmp/bad.mjs"
    grep -Fq 'unsupported proof fragment' "$tmp/log" || { echo "$1"; cat "$tmp/log"; exit 1; }
    check "$file" 1
}
reject storage valid 's/byte_len(View_bytes(v))/byte_len(b"aaa")/'
reject underflow valid 's/View_start(v) >= 0/View_length(v) >= 0/'
reject height valid 's/n - View_start(v)/n/'
reject missing available 's/valid(v) \&\& //'
reject position available 's/pos >= 0/size >= 0/'
reject upper available 's/pos <= View_length(v) - size/pos <= View_length(v)/'
reject order available 's/size >= 0/size <= View_length(v)/;s/pos <= View_length(v) - size/pos <= View_length(v) - size \&\& size >= 0/'
reject swap window 's/if available(v, pos, size)/if available(v, size, pos)/'
reject backing window 's/View(View_bytes(v), View_start(v)/View(b"", View_start(v)/'
reject offset window 's/View_start(v) + pos, size/View_start(v) + size, size/'
reject size window 's/+ pos, size)/+ pos, pos)/'
reject marker window 's/0, -1)/0, 0)/'
reject claim window 's/View_length(result) == size/View_length(result) == pos/'
reject absence window 's/!available(v, pos, size)/!available(v, size, pos)/'
echo 'Checked ByteView windows in seven views, two layouts, 13122 input tuples and fourteen altered programs'
