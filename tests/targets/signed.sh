#!/usr/bin/env bash
# Exercise the grammar directly in each view, independently of how the
# converter prints a normalized signed minimum.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/absent
cd "$tmp"

cat > n.rs.wvl <<'WVL'
fn main() -> Int
{
    -9223372036854775807
}
WVL

reject() {
    if "$wvl" run "$1" > log 2>&1; then
        echo "unexpected success for $(cat "$1")" >&2
        exit 1
    fi
    grep -Eq 'integer overflow|invalid token|integer literal too large' log ||
        { cat log >&2; exit 1; }
}
for view in rs py ml ex lisp law logo; do
    "$wvl" convert n.rs.wvl --to "$view" -o "$view"
    src="$view/n.$view.wvl"
    sed 's/9223372036854775807/9223372036854775808/g' "$src" > "low.$view.wvl"
    test "$("$wvl" run "low.$view.wvl")" = -9223372036854775808
    "$wvl" format --check "low.$view.wvl"
    sed 's/9223372036854775807/9223372036854775809/g' "$src" > "bad.$view.wvl"
    reject "bad.$view.wvl"
    rm "bad.$view.wvl"
    "$wvl" convert "low.$view.wvl" --to rs -o "$view-back"
    test "$("$wvl" run "$view-back/low.rs.wvl")" = -9223372036854775808
done
for expr in 9223372036854775808 '0-9223372036854775808' \
    '-(-9223372036854775808)' -92233720368547758080; do
    printf 'fn main()->Int{%s}\n' "$expr" > bad.rs.wvl
    reject bad.rs.wvl
    rm bad.rs.wvl
done
echo 'Signed minimum in seven grammars, round trips and overflow controls passed'

mkdir isolated
cp low.rs.wvl isolated/
cd isolated
for target in js ts go wasm beam jvm clr arm64-macos x86_64-linux; do
    test "$("$wvl" run --target "$target" low.rs.wvl)" = -9223372036854775808
    echo "$target signed minimum passed"
done
