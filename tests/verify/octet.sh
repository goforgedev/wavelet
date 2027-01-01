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
shipped=stdlib/encoding/byte_view.rs.wvl
mkdir "$tmp/in"
src="$tmp/in/byte_view.rs.wvl"
# Attach only the theorem. Removing these exact lines must recover the
# complete shipped module, including every helper and the original body.
cat > "$tmp/claim" <<'CLAIM'
    proves
    {
        if !valid(v) || i < 0 || i >= View_length(v)
        {
            result == -1
        }
        else
        {
            result == byte_at(View_bytes(v), View_start(v) + i) && 0 <= result
                && result <= 255
        }
    }
CLAIM
sed "/^fn octet(v: View, i: Int) -> Int$/r $tmp/claim" "$shipped" > "$src"
awk 'NR==FNR{a[NR]=$0; n=NR; next}
    /^fn octet\(/{seen++; print; for(i=1;i<=n;i++) if(getline<=0 || $0!=a[i]) exit 1; next}
    {print} END{if(seen!=1) exit 1}' "$tmp/claim" "$src" > "$tmp/stripped"
cmp "$tmp/stripped" "$shipped"
check() {
    local got
    got=$({ printf O; cat "$1"; } | node --stack-size=4000 "$receipt")
    [[ $got == "$2" ]] || { echo "Replay $got on $1"; exit 1; }
}
check "$shipped" 1
check "$src" 42
"$wvl" format --check "$src"
"$wvl" verify --entry ByteView.octet "$src"
"$wvl" web ByteView "$shipped" -o "$tmp/shipped.mjs"
"$wvl" web ByteView "$src" -o "$tmp/checked.mjs"
for view in rs py ml ex law lisp logo; do
    "$wvl" convert "$tmp/in" --to "$view" -o "$tmp/$view" > "$tmp/log"
    file="$tmp/$view/byte_view.$view.wvl"
    "$wvl" verify --entry ByteView.octet "$src" --against "$file" > "$tmp/log"
    "$wvl" web ByteView "$file" -o "$tmp/$view.mjs"
    cmp "$tmp/checked.mjs" "$tmp/$view.mjs"
done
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
reject full valid 's/n - View_start(v)/n/'
reject record available 's/valid(v) \&\& //'
reject last available 's/View_length(v) - size/View_length(v)/'
reject zero octet 's/available(v, i, 1)/available(v, i, 0)/'
reject more octet 's/available(v, i, 1)/available(v, i, 2)/'
reject guard octet 's/available(v, i, 1)/available(v, 0, 1)/'
reject offset octet 's/^        byte_at(View_bytes(v), View_start(v) + i)/        byte_at(View_bytes(v), i)/'
reject backing octet 's/^        byte_at(View_bytes(v),/        byte_at(b"xxxx",/'
reject marker octet 's/^        -1$/        0/'
reject overrun octet 's/i >= View_length(v)/i > View_length(v)/'
reject invalid octet 's/!valid(v) || //'
reject sentinel octet 's/result == -1/result == 0/'
reject selection octet 's/result == byte_at(View_bytes(v), View_start(v) + i)/result == byte_at(View_bytes(v), i)/'
reject changedBoth octet 's/View_start(v) + i/i/g'
reject upper octet 's/result <= 255/result <= 254/'

# On otherwise identical scratch sources, use a runtime assertion to
# demonstrate the observable errors made by three body mutations.
for variant in offset backing marker; do
    sed '/^fn octet(/,/^}/s/proves/ensures/' "$tmp/$variant.rs.wvl" > "$tmp/run.rs.wvl"
    "$wvl" web ByteView "$tmp/run.rs.wvl" -o "$tmp/$variant.mjs"
done
(
cd "$tmp"
node --input-type=module <<'JS'
import assert from 'node:assert/strict'
import * as shipped from './shipped.mjs'
import * as checked from './checked.mjs'
const points=[-(1n<<63n),-2n,-1n,0n,1n,2n,3n,4n,5n,(1n<<63n)-1n]
for(const w of [shipped,checked]) {
  for(const b of [new Uint8Array(),Uint8Array.of(7,255,0,94)]){
    for(const start of points) for(const length of points){
      const v=w.View(b,start,length)
      for(const i of points){
        const hit=start>=0n && length>=0n && start+length<=BigInt(b.length)
          && i>=0n && i<length
        assert.equal(w.octet(v,i),hit ? BigInt(b[Number(start+i)]) : -1n)
      }
    }
  }
  const b=Uint8Array.from({length:256},(_,i)=>i)
  const v=w.window(w.view(b),1n,255n)
  for(let i=0n;i<255n;i++) assert.equal(w.octet(v,i),i+1n)
  assert.equal(w.octet(w.view(b),0n),0n)
}
for(const variant of ['offset','backing','marker']){
  const w=await import('./'+variant+'.mjs')
  const v=w.View(Uint8Array.of(7,255,0,94),1n,2n)
  assert.throws(()=>w.octet(v,variant==='marker'?2n:0n),/ensures failed/)
}
JS
)
echo 'Checked exact octets in seven views, 2000 input tuples per module, all byte values and fifteen altered programs'
