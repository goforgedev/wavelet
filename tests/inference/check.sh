#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
mkdir "$tmp/use"
cp tests/inference/{ops,use}.rs.wvl "$tmp/use"
cd "$tmp"
for view in rs py ml logo ex lisp law; do
    "$wvl" convert use --to "$view" -o "$view"
    test "$("$wvl" run --entry Demo.main "$view")" = 42
done
for target in js ts go beam jvm clr arm64-macos x86_64-linux wasm; do
    test "$("$wvl" run --target "$target" --entry Demo.main use)" = 42
done
reject() {
    if "$wvl" build --target js bad.rs.wvl -o out >log 2>&1; then
        echo 'Unexpectedly generated code' >&2
        cat bad.rs.wvl >&2
        exit 1
    fi
    test ! -e out
    grep -Eq "$1" log || { cat log >&2; exit 1; }
}
invalid() {
    printf 'module Bad\nexport main\n%s\nfn main()->Int{%s}\n' "$1" "$2" >bad.rs.wvl
    reject "$3"
}
id='fn id<T>(x:T)->T{x}'
infer='cannot infer scalar type argument'
invalid "$id" 'let f=id;let f=2;f' "$infer|shadowed"
invalid "$id" 'let f=id;f(false)' 'expected Int'
invalid "$id" 'let x=id;let f=x;x' "$infer"
invalid "$id" 'let invoke=id;invoke(42)' "$infer|reserved"
invalid 'fn tag<T>(n:Int)->Int{n}' 'let f=tag;f(42)' "$infer"
invalid 'fn readIt<T>(x:T)->T needs {Console}{x}' 'let f=readIt;f(42)' "$infer"
invalid 'fn choose<T>(x:T,y:T)->T{x}' 'let f=choose;f(42,true)' 'expected Int'
invalid 'fn choose<T>(x:T,y:T)->T{x}' 'let f=choose;let g=f(1);g(42)' "$infer"
invalid "$id" 'let f=id;f(f)' "$infer"
invalid "$id" 'let f=id;let t=linear(42);let a=f(42);let b=consume(t);a+b+consume(t)' 'duplicate linear use'
echo 'Independently specialized local schemes passed seven views, nine targets and ten refusals.'
