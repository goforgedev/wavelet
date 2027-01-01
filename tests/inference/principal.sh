#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl=$PWD/$wvl;; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/disabled
cp -R tests/inference/principal "$tmp/"
cd "$tmp"
"$wvl" check principal/ops.rs.wvl
"$wvl" check principal/main.rs.wvl principal/ops.rs.wvl
for d in rs py ml logo law lisp ex; do
    "$wvl" convert principal --to "$d" -o "$d"
    test "$("$wvl" run --entry Client.main "$d")" = 42
done
for t in js ts go beam jvm clr wasm arm64-macos x86_64-linux; do
    test "$("$wvl" run --target "$t" --entry Client.main principal)" = 42
done
reject() {
    printf 'module Bad\nexport main\n%s\nfn main()->Int{42}\n' "$1" >bad.rs.wvl
    if "$wvl" build --target js bad.rs.wvl -o out >log 2>&1; then
        echo "Accepted $1" >&2; exit 1
    fi
    test ! -e out
    grep -Fq "$2" log || { cat bad.rs.wvl log >&2; exit 1; }
}
reject 'fn self(x:_)->_ {x(x)}' 'occurs check'
reject 'fn self(x:_)->_ {let f=x; f(x)}' 'occurs check'
reject 'fn never(x:_)->_ {never(x)}' 'ambiguous result type'
reject 'fn wide(x:_, y:_, z:_)->_ {x}' 'more than two'
reject 'fn report(x:_)->_ needs {Console} {let done=print(x);x}' 'explicit signatures'
reject 'fn bad(x:_)->_ proves {result==x} {x}' 'explicit signatures'
reject 'fn bad(x:_)->_ requires {x>0} {x}' 'explicit signatures'
reject 'fn bad(x:_)->_ {if x {1} else {true}}' 'cannot unify'
reject 'fn bad(x:_)->_ {x+true}' 'cannot unify'
reject 'fn bad(x:_)->_ {x(1)}' 'function values need annotations'
reject 'type Owned=linear Int
fn drop(x:Owned)->_ {42}' 'non-scalar signatures'
reject 'fn bad(x:_)->_ {linear(x)}' 'pure local scalar definition'
# Only a bare scheme generalizes. Ordinary scalar aliases keep their type,
# and a recursive alias cannot instantiate its own binder polymorphically.
reject 'fn recur(x:_)->_ {let f=recur;let a=f(true);f(42)}' 'cannot unify'
reject 'fn clash(x:_)->_ {let y=x;let a=y+1;if y {a} else {0}}' 'cannot unify'
reject 'fn pinned(x:Int)->Int requires {x>0} {x}
fn use(x:_)->_ {let f=pinned; f(x)}' 'pure scalar signature'
reject 'fn id(x:_)->_ {x}
fn keep(x:_)->_ {let f=id; f(x)}
fn leak(x:_)->_ {f(x)}' 'pure local scalar definition'
echo 'Principal scalar signatures passed seven views, nine targets and sixteen refusals.'
