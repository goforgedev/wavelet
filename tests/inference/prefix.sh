#!/usr/bin/env bash
# A second captured scalar shares its type and its one evaluation.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
if (( $# )); then shift; fi
if (( ! $# )); then set -- js wasm go; fi
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
cp -R tests/inference/prefix "$tmp/"
cd "$tmp"
defs=prefix/ops.rs.wvl
"$wvl" check "$defs"
"$wvl" check prefix/main.rs.wvl "$defs"
printf '1\n2\n3\n4\n42\n' >expected
for target in "$@"; do
    test "$("$wvl" run --target "$target" --entry PrefixUse.main prefix)" = 42
    "$wvl" run --target "$target" --entry PrefixUse.trace prefix >actual
    diff -u expected actual
    echo "$target preserved capture order and evaluation count"
done
for d in canonical law java rs py ml logo lisp ex; do
    "$wvl" convert prefix --to "$d" -o "$d"
    test "$("$wvl" run --entry PrefixUse.main "$d")" = 42
done
client() {
    printf 'module Client\nimport PrefixOps(route,select)\nexport main\n%s\nfn main()->Int{%s}\n' \
        "$1" "$2" >client.rs.wvl
}
accept() {
    client "$1" "$2"
    test "$("$wvl" run --entry Client.main client.rs.wvl "$defs")" = 42
}
bad() {
    client "$1" "$2"
    if "$wvl" build --target js --entry Client.main client.rs.wvl "$defs" \
        -o output >log 2>&1; then
        echo "unexpected acceptance" >&2
        cat client.rs.wvl >&2
        exit 1
    fi
    test ! -e output
    grep -Fq "${3:-cannot infer scalar type argument}" log ||
        { cat client.rs.wvl log >&2; exit 1; }
}
# Each capture has one binding, even with a linear source. Neither a
# call with different residual types nor repeated uses reruns consume.
owned='let a=linear(true);let b=linear(false);let f=route(consume(a),consume(b));'
accept '' "$owned if f(true,false){f(42,0)}else{0}"
bad '' "$owned if f(true,false) && consume(b){f(42,0)}else{0}" 'duplicate linear use'
# Two distinct prefixes in the same frame. A later capture may use an
# earlier one but cannot rely on an introduced local.
accept '' 'let a=route(true,false);let b=route(a(true,false),false);let c=b(42,0);a(c,1)'
accept '' 'let a=route(true,false);let b=route(false,false);a(19,3)+b(3,23)'
second='fn second<A,B>(flag:Bool,x:A,y:B,z:A)->A{if flag{x}else{z}}'
accept "$second" 'let f=second(false,0);let x=f(3,19);f(true,23)+x'
bad "$second" 'let f=second(false,0);let x=f(3,19);if f(true,false){x}else{0}' 'expected Int'
bad "$second
fn clash(x:_) -> _ {let f=second(false,x);let a=f(7,true);f(true,42)}" 42 'cannot unify'
bad 'fn mismatch(x:_) -> _ {let f=route(x,1);f(42,0)}' 42 'cannot unify'
bad 'fn loop(x:_,y:_,z:_,w:_)->_ {let f=loop(x,y);let flag=f(true,false);f(7,42)}' 42 'cannot unify'
bad '' 'let f=route(true,7);f(42,0)' 'expected Bool'
bad '' 'let f=route(true,false);f(42,true)' 'expected Int'
bad '' 'let f=route(true,false);f(42)'
bad '' 'let f=route(true,false);let alias=f;alias(42,0)'
bad '' 'let f=route(true,false);42'
bad '' 'let f=route(true,false);if f {42}else{0}'
bad '' 'let f=route(true,false);let f=1;f(42,0)'
bad '' 'let f=route(true,false);let route=1;f(42,0)'
bad '' 'let f=route(true,false);if f_waveletSecond {0}else{f(42,0)}'
bad '' 'let f=route(true,f);f(42,0)'
bad 'fn side()->Bool needs {Console}{let p=print(1);true}' \
    'let f=route(true,side());f(42,0)' 'undeclared effects'
bad 'fn unsafe<T>(b:Bool,c:Bool,x:T,y:T)->T needs {Console}{x}' \
    'let f=unsafe(true,false);f(42,0)'
echo 'Two-argument prefix schemes passed all nine views and refusal tests'
