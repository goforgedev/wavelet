#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
cp -R tests/inference/{partial,capture.rs.wvl,measured.rs.wvl} "$tmp/"
cd "$tmp"
defs=partial/ops.rs.wvl
"$wvl" check "$defs"
"$wvl" check partial/main.rs.wvl "$defs"
for d in canonical law java rs py ml logo lisp ex; do
    "$wvl" convert partial --to "$d" -o "$d"
    test "$("$wvl" run --entry Partial.main "$d")" = 42
    test "$("$wvl" run --entry Partial.reverse "$d")" = 4
done
printf '1\n2\n3\n4\n42\n' >expected
for t in js ts go beam jvm clr wasm arm64-macos x86_64-linux; do
    test "$("$wvl" run --target "$t" --entry Partial.main partial)" = 42
    "$wvl" run --target "$t" --entry Capture.main capture.rs.wvl "$defs" >actual
    diff -u expected actual
done
# A signed-off vector operation receives a flag derived from a linear
# owner through Console. Proof evidence erases, the runtime check stays.
test "$("$wvl" run --target js --entry Measured.main measured.rs.wvl "$defs")" = "$(printf '1\n42')"
test "$("$wvl" run --target js --entry Measured.off measured.rs.wvl "$defs")" = "$(printf '0\n42')"
sed 's/proves/ensures/' measured.rs.wvl >contract.rs.wvl
sed '/^    proves/,/^    }/d' measured.rs.wvl >plain.rs.wvl
for mode in measured contract plain; do
    "$wvl" build --entry Measured.main --target js "$mode.rs.wvl" "$defs" -o "$mode.js"
done
cmp measured.js contract.js
if cmp -s measured.js plain.js; then echo 'runtime check lost' >&2; exit 1; fi

reject() {
    if "$wvl" build --target js --entry "$1.main" bad.rs.wvl "$defs" -o out >log 2>&1; then
        cat bad.rs.wvl >&2; echo "unexpected acceptance $2" >&2; exit 1
    fi
    test ! -e out
    grep -Fq "$3" log || { cat bad.rs.wvl log >&2; exit 1; }
}
sed 's/Rows_len(xs) + 1/Rows_len(xs) + 2/' measured.rs.wvl >bad.rs.wvl
reject Measured proof 'vector length proof failed'
sed 's/let add = pick(true, false);/let add = consume(ticket);/' measured.rs.wvl >bad.rs.wvl
reject Measured duplicate 'duplicate linear use'
sed '/^fn trial/s/ needs { Console }//' measured.rs.wvl >bad.rs.wvl
reject Measured effect 'undeclared effects'

bad(){
    printf 'module Bad\nimport Filters(choose,project)\nexport main\n%s\nfn main()->Int{%s}\n' "$2" "$3" >bad.rs.wvl
    reject Bad "$1" "${4:-cannot infer scalar type argument}"
}
bad mix '' 'let p=choose(true);p(42,false)' 'expected Int'
bad bare '' 'let p=choose(true);let q=p;p(42,0)'
bad unused '' 'let p=choose(1);42'
bad argument '' 'let p=choose(1);p(42,0)' 'expected Bool'
bad consume '' 'let x=linear(true);let p=choose(consume(x));let a=p(true,false);if consume(x) {42}else{0}' 'duplicate linear use'
bad owned '' 'let x=linear(true);let p=project(x);let a=p(1,true);if consume(x) {42}else{0}' 'expected Bool'
bad discard '' 'let p=choose(true);let a=p(42,0);if p {a}else{0}'
bad arity '' 'let p=choose(true);p(42)'
bad shadow '' 'let p=choose(true);let p=7;p(42,0)'
bad shadow2 '' 'let p=choose(true);let choose=7;p(42,0)'
bad unsafe 'fn echo<T>(flag:Bool,a:T,b:T)->T needs {Console}{a}' 'let p=echo(true);p(42,0)'
bad dependent 'fn test(y:Int)->Int proves {result==y} {let p=choose(true);p(y,0)}' '42'
bad missing 'fn mark()->Bool needs {Console} {let x=print(1);true}' 'let p=choose(mark());p(42,0)' 'undeclared effects'
bad inferred 'fn clash(x:_) -> _ {let p=project(x);let first=p(7,true);p(7,42)}' '42' 'cannot unify'
bad inferLeft 'fn clash(x:_) -> _ {let p=choose(x);p(42,true)}' '42' 'cannot unify'
bad recur 'fn loop(x:_,y:_,z:_)->_ {let p=loop(x);let flag=p(true,false);p(7,42)}' '42' 'cannot unify'
bad blocked 'fn choose1<T>(flag:Bool,x:T,y:T)->T requires {flag} {x}' 'let p=choose1(true);p(42,0)'
echo 'Partial scalar schemes passed nine spellings, nine targets, erasure and twenty refusals.'
