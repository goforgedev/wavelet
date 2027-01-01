#!/usr/bin/env bash
set -euo pipefail
compiler=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cat > "$work/routes.rs.wvl" <<'WVL'
module Routes
export first, last, swapped, fresh, mutate, rotate, keep, selectBuffer
fn first(a:Stack,b:Stack)->Stack { a }
fn last(a:Stack,b:Stack)->Stack { swapped(a,b) }
fn swapped(a:Stack,b:Stack)->Stack { first(b,a) }
fn fresh(a:Stack,b:Stack)->Stack needs {State} {stack_new()}
fn mutate(a:Stack,b:Stack)->Stack needs {State} {
    let grown=stack_push(a,stack_len(b));
    grown
}
fn rotate(n:Int,a:Stack,b:Stack)->Stack {
    if n==0 {a} else {rotate(n-1,b,a)}
}
fn keep(n:Int,a:Stack,b:Stack)->Stack {
    if n==0 {a} else {keep(n-1,a,b)}
}
fn selectBuffer(a:Buffer,b:Buffer)->Buffer {b}
WVL
source_case() {
    cat > "$work/probe.rs.wvl" <<WVL
module Siblings
import Routes (first,last,swapped,fresh,mutate,rotate,keep,selectBuffer)
export main
type Route=fn(Stack,Stack)->Stack
fn indirect(first:Route,x:Stack,y:Stack)->Stack {first(x,y)}
fn pair(x:Stack,y:Stack)->Int needs {State}{stack_pop(x)+stack_pop(y)}
fn main()->Int needs {State}{
    let a=stack_push(stack_new(),20);
    let b=stack_push(stack_new(),22);
    let c=buffer_append(buffer_new(),utf8("x"));
    let d=buffer_append(buffer_new(),utf8("y"));
    $1
}
WVL
}
files=("$work/routes.rs.wvl" "$work/probe.rs.wvl")
accept() {
    source_case "$1"
    test "$("$compiler" run --target js --entry Siblings.main "${files[@]}")" = 42
}
reject() {
    source_case "$1"
    if "$compiler" build --target js --entry Siblings.main "${files[@]}" \
        -o "$work/bad.cjs" >"$work/out" 2>&1; then
        echo "Accepted duplicate transfer in $1" >&2
        exit 1
    fi
    test ! -e "$work/bad.cjs"
    grep -Fq "$2" "$work/out" || { cat "$work/out" >&2; exit 1; }
}

accept 'let x=first(a,b);pair(x,b)'
accept 'let x=last(a,b);pair(x,a)'
accept 'let x=fresh(a,b);pair(a,b)+stack_len(x)'
accept 'let x=mutate(a,b);let peek=stack_pop(x);pair(x,b)'
accept 'let x=keep(3,a,b);pair(x,b)'
accept 'pair(last(a,b),a)'
accept 'let x=selectBuffer(c,d);byte_len(buffer_freeze(x))+byte_len(buffer_freeze(c))+40'

reject 'let x=first(a,b);pair(x,a)' 'use of transferred resource a'
reject 'let x=last(a,b);pair(x,b)' 'use of transferred resource b'
reject 'let x=mutate(a,b);pair(x,a)' 'use of transferred resource a'
reject 'let x=rotate(3,a,b);pair(x,b)' 'use of transferred resource b'
reject 'let x=rotate(4,a,b);pair(x,a)' 'use of transferred resource a'
reject 'pair(last(a,b),b)' 'overlapping resource arguments'
reject 'let x=indirect(last,a,b);pair(x,b)' 'use of transferred resource b'
reject 'let x=selectBuffer(c,d);byte_len(buffer_freeze(d))' 'use of transferred resource d'
echo 'Mutable result transfer and independent siblings passed'
