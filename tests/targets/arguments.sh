#!/usr/bin/env bash
# CLI values go into typed literals, never source, host options or filenames.
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WVL_STDLIB=$PWD/stdlib WVL_REFERENCE=$tmp/legacy
cp examples/conformance/trace.rs.wvl "$tmp/"
cd "$tmp"
printf '#!/bin/sh\ntouch delegated\nexit 1\n' > legacy
chmod +x legacy
mkdir app
cat > app/entries.rs.wvl <<'WVL'
module Inputs

export total,echo,scalar,two,minimum

fn waveletInvocation()->Int{0}
fn total(a:Int,b:Bool,c:Int)->Int requires {a>0}
{
    if b {a+c} else {a-c + waveletInvocation()}
}
fn echo(s:Text)->Text{s}
fn scalar(c:Char)->Int{char_code(c)}
fn two(a:Text,b:Text)->Text{text_concat(a,b)}
fn minimum(n:Int)->Int{n}
fn hidden(n:Int)->Int{n}
WVL
entry() {
    local name=$1
    shift
    "$wvl" run --entry "Inputs.$name" app -- "$@"
}
same() {
    local expected=$1 got
    shift
    got=$("$@")
    if [[ "$got" != "$expected" ]]; then
        printf 'expected <%s>, got <%s>\n' "$expected" "$got" >&2
        exit 1
    fi
}
reject() {
    if "$@" >error 2>&1; then echo "unexpected success: $*" >&2; exit 1; fi
    test -s error
    test ! -e delegated
}
same $'84\n2\n42' "$wvl" run trace.rs.wvl -- 84 2
same 42 entry total 40 false -2
same 42 entry total 40 true 2
same 128034 entry scalar 🐢
same 39 entry scalar "'"
same 'Aβ' entry two A β
same '' entry echo ''
same '--target' entry echo --target
same '--' entry echo --
same $'a\nb\t"🐢\\' entry echo $'a\nb\t"🐢\\'
same -9223372036854775808 entry minimum -9223372036854775808
same 9223372036854775807 entry minimum 9223372036854775807
printf 'fn main()->Int{0}\n' > data.rs.wvl
cp data.rs.wvl saved
same 'data.rs.wvl' entry echo data.rs.wvl
cmp data.rs.wvl saved
reject entry scalar zz
reject entry hidden 1
reject entry total 0 false -2
reject entry total 42 false
reject entry total 42 false 0 0
reject entry total 42 0 0
for n in +1 01 1.5 '3 + 2' '1);print(999)' - 9223372036854775808 -9223372036854775809; do
    reject entry minimum "$n"
done
reject "$wvl" build --target go app -o file -- 42
test ! -e file
for view in py rs ml ex law lisp logo; do
    "$wvl" convert app --to "$view" -o "$view"
    same 42 "$wvl" run --entry Inputs.total "$view" -- 40 false -2
done
echo 'Default arguments, typed refusal and seven views passed'
# The binary targets check every declaration, including unused ones.
mkdir numeric
cat > numeric/numbers.rs.wvl <<'WVL'
module Inputs
export total,minimum
fn waveletInvocation()->Int{0}
fn total(a:Int,b:Bool,c:Int)->Int requires {a>0}
{
    if b {a+c} else {a-c + waveletInvocation()}
}
fn minimum(n:Int)->Int{n}
WVL
for target in js ts wasm beam jvm clr go arm64-macos x86_64-linux; do
    same 42 "$wvl" run --target "$target" --entry Inputs.total numeric -- 40 false -2
    reject "$wvl" run --target "$target" --entry Inputs.total numeric -- 0 false -2
    reject "$wvl" run --target "$target" --entry Inputs.total numeric -- 42 true 1.5
    same -9223372036854775808 "$wvl" run --target "$target" --entry Inputs.minimum \
        numeric -- -9223372036854775808
    echo "$target typed CLI arguments and precondition passed"
done
test ! -e delegated
