#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/absent
cp -R examples/constrained "$tmp/good"
cd "$tmp"
for d in rs py ml ex law lisp logo; do
    "$wvl" convert good --to "$d" -o "$d"
    "$wvl" format --check "$d"
    test "$("$wvl" run --entry Shop.main "$d")" = 42
    "$wvl" convert "$d" --to rs -o "back-$d"
    diff -qr back-rs "back-$d"
done
for t in js ts go jvm clr beam arm64-macos x86_64-linux wasm; do
    test "$("$wvl" run --target "$t" --entry Shop.main good)" = 42
    echo "Constrained record and linear calls passed on $t"
done
cp -R good bad
reject(){
    local file=$1 pattern=$2 expected=$3
    sed "$pattern" "good/$file.rs.wvl" >"bad/$file.rs.wvl"
    if "$wvl" build --target go --entry Shop.main bad -o artifact >log 2>&1; then
        echo "unexpected success $pattern"
        exit 1
    fi
    grep -Ei "$expected" log || { cat log; exit 1; }
    test ! -e artifact
    cp "good/$file.rs.wvl" "bad/$file.rs.wvl"
}
reject main 's/redeem(a) +/redeem(a) + redeem(move(a)) +/' 'duplicate linear use'
reject main 's/redeem(a) +/20 +/' 'unconsumed linear'
reject main 's/pass::<Goods>/pass::<Part>/' 'expected .*Part'
reject main 's/pass::<Goods>/pass::<Int>/' 'unknown value'
reject choices 's/Part or Goods/Part or Part/' 'distinct concrete'
reject choices 's/Amount or Token/Amount or Missing/' 'unknown type|unresolved type'
reject choices 's/pass<T: Part or Goods>(x: T) -> T/pass<T: Part or Goods>(x: T) -> Part/' 'expected .*Part'
reject choices 's/fn move<T: Amount or Token>(x: T)/fn move<T: Amount or Token>(x: T, dropped: T)/' 'unconsumed linear'
# A phantom parameter cannot be guessed from the fixed input.
echo 'fn phantom<T: Part or Goods>(x:Int)->Int{x}' >> bad/choices.rs.wvl
echo 'fn invalid()->Int{phantom(42)}' >> bad/choices.rs.wvl
if "$wvl" check bad >log 2>&1; then exit 1; fi
grep -Ei 'unknown value|cannot infer' log
echo 'Constrained type, inference and ownership controls passed'
