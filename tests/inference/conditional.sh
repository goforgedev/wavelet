#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
cp -R tests/inference/{conditional,order.rs.wvl} "$tmp/"
cd "$tmp"
defs=conditional/defs.rs.wvl
main=conditional/main.rs.wvl
"$wvl" check "$defs"
"$wvl" check "$main" "$defs"
for d in rs py ml logo law lisp ex; do
    "$wvl" convert conditional --to "$d" -o "$d"
    test "$("$wvl" run --entry Client.main "$d")" = 42
    test "$("$wvl" run --entry Client.opposite "$d")" = 4
done

# An unused guard, a used guard, an intervening call, then both arguments
# in order. The second specialized call must not invoke its guard again.
printf '1\n2\n3\n4\n5\n42\n' >expected
for t in js ts go beam jvm clr wasm arm64-macos x86_64-linux; do
    test "$("$wvl" run --target "$t" --entry Client.main conditional)" = 42
    "$wvl" run --target "$t" --entry Order.main order.rs.wvl "$defs" >actual
    diff -u expected actual
done

# Detect an implementation that always selects one family. Both values of
# the guard must produce different answers. Forcing first makes the false
# path fail its independent route comparison and return zero instead of 23.
sed 's/let choose = if flag/let choose = if true/' "$main" >always.rs.wvl
test "$("$wvl" run --target js --entry Client.main always.rs.wvl "$defs")" = 19
bad() {
    local why="${4:-cannot infer scalar type argument}"
    printf 'module Bad\nimport Selectors(first,last,outer,inner)\nexport main\n%s\nfn main()->Int{%s}\n' \
        "$2" "$3" >bad.rs.wvl
    if "$wvl" build --target js bad.rs.wvl "$defs" -o out >log 2>&1; then
        echo "Unexpected success $1" >&2; exit 1
    fi
    test ! -e out
    grep -Fq "$why" log || { cat bad.rs.wvl log >&2; exit 1; }
}
selector='let f=if true {first}else{last};'
bad mix '' "$selector f(42,true)" 'expected Int'
bad bare '' "$selector let n=f;n(42,0)"
bad partial '' "$selector f(42)"
bad dropped '' 'let f=if 1 {first}else{last};42' 'expected Bool'
bad arity '' 'let f=if true {first}else{outer};42'
bad incompatible 'fn tag<T>(a:Int,b:Int)->Int{a}' 'let f=if true {first}else{tag};42'
bad phantom 'fn tag<T>(a:Int,b:Int)->Int{a}
fn more<T>(a:Int,b:Int)->Int{b}' 'let f=if true {more}else{tag};42'
bad wrongAxis 'fn other<A,B>(x:A,y:B,z:A)->B{y}' 'let f=if true {outer}else{other};f(42,7,2)'
bad effect 'fn echo<T>(a:T,b:T)->T needs {Console}{a}' 'let f=if true {first}else{echo};f(42,0)'
bad shadow '' "$selector let f=42;f"
bad shadow2 '' "$selector let first=42;f(42,0)"
bad reserved '' 'let invoke=if true {first}else{last};invoke(42,0)'
bad owned '' "$selector let x=linear(42);let a=f(consume(x),1);a+consume(x)" 'duplicate linear use'
bad disagree 'fn trial(x:_)->_ {let f=if x {first}else{last};f(42,true)}' 42 'cannot unify'
bad cond 'fn trial(x:_)->_ {let f=if 1 {first}else{last};f(x,x)}' 42 'cannot unify'
bad captured 'fn trial(x:_)->_ {let f=if true {first}else{last};f(f,42)}' 42 'cannot infer this expression'
bad usedAsBool '' 'let f=if true {first}else{last};if f {42}else{0}'
bad duplicate '' "$selector let f =if false {last}else{first};f(42,2)"
echo 'Conditional schemes passed seven views, nine targets, order, mutant and eighteen refusals.'
