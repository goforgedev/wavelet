#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$PWD/.disabled"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
src=tests/verify/vector.rs.wvl
test "$("$wvl" run "$src")" = 42
"$wvl" compile VectorReceiptTest.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl \
    compiler/kernel/{term,reduce,infer,replay,vector}.rs.wvl \
    tests/verify/vector_receipt.rs.wvl -o "$tmp/replay.cjs"
check() {
    local answer
    answer=$(node "$tmp/replay.cjs")
    test "$answer" = "$1" || { echo "expected $1, got $answer" >&2; exit 1; }
}
check 42 < "$src"
sed '/fn keepFirst/,/^}/s/Bits_push(xs, first)/Bits_push(xs, second)/' "$src" | check 1
sed '/fn keepFirst/,/^}/s/Bits_get(result, Bits_len(xs))/Bits_get(result, Bits_len(xs)+1)/' "$src" | check 1
sed '/fn keepFirst/,/^}/s/Bits_get(result, Bits_len(xs))/Bits_get(result, 0)/' "$src" | check 1
sed '/fn keepFirst/,/^}/s/Bits_len(xs) + 2/Bits_len(xs) + 3/;s/Bits_push(written, second)/Bits_push(Bits_push(written,second),true)/' "$src" | check 42
sed '/fn checkedPush/,/^}/s/Bits_len(xs) + 1/Bits_len(xs) + 2/' "$src" | check 1
sed 's/Bits_get(result, Bits_len(xs))/Bits_get(result, Bits_len(xs) + 1)/' "$src" | check 1
sed '/fn checkedPush/,/^}/s/Bits_push(xs, bit)/Bits_push(xs, false)/' "$src" | check 1
sed 's/Bits_get(result, Bits_len(xs)) == bit/Bits_get(result, Bits_len(xs)) == true/' "$src" | check 1
sed 's/Bits_len(xs) + 1/Bits_len(xs) + 2/' "$src" | check 1
sed 's/Bits_push(xs, bit)/xs/' "$src" | check 1
sed 's/if bit/if true/;s/Bits_push(once, true)/once/' "$src" | check 1
sed 's/let once = Bits_push(xs, bit);/let once = Bits_empty();/' "$src" | check 1
sed 's/Bits_len(result) == 0/Bits_len(result) == 1/' "$src" | check 1
sed 's/Vec<Bool>/Vec<Int>/' "$src" | check 1
sed 's/CheckedVector/AnotherModule/' "$src" | check 1
sed 's/proves/ensures/g' "$src" | check 1
sed 's/Bits_len(xs) + 2/Bits_len(xs) + 999999999/' "$src" | check 1
sed 's/fn extend(xs: Bits,/fn extend(xs: Bits, ys: Bits,/;s/Bits_len(xs) + 1/Bits_len(ys) + 1/' "$src" | check 1
{ cat "$src"; echo 'fn Bits_push(xs: Bits, b: Bool) -> Bits { xs }'; } | check 1
{ cat "$src"; echo 'type Bits = Vec<Bool>'; } | check 1
echo 'Kernel verified dependent vector declarations and rejected changed evidence'
