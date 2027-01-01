#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$PWD/.disabled"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
"$wvl" compile ReceiptTest.main stdlib/compiler/bytes.rs.wvl \
    compiler/parser/*.rs.wvl \
    compiler/kernel/{term,reduce,infer,replay,affine,boolean}.rs.wvl \
    tests/verify/receipt.rs.wvl -o "$tmp/replay.cjs"
check() {
    local result
    result=$(node "$tmp/replay.cjs")
    test "$result" = "$1" || { echo "$1 expected, got $result" >&2; exit 1; }
}
src=tests/verify/flag.rs.wvl
check 42 < "$src"
sed 's/!denied/denied/' "$src" | check 1
sed 's/left || right/left \&\& !left/' "$src" | check 1
sed 's/result ==/result !=/' "$src" | check 1
printf 'module CheckedFlag\nfn pick(x: Bool) -> Bool proves { result == x } { x }\n' | check 42
printf 'module CheckedFlag\nfn pick(x: Bool) -> Bool proves { result == x } { true }\n' | check 1
echo 'Kernel replay passed source, guard, claim, witness, identity and budget checks'
