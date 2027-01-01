#!/usr/bin/env bash
set -euo pipefail
compiler=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cat > "$work/lib.rs.wvl" <<'WVL'
module Loans
export begin, finish, renew, measure, sizeAfter, writeOne, visit, clear, store
type Close=fn(WriteLease)->Int needs State
fn visit(f:Close,w:WriteLease)->Int needs {State} {invoke(f,w)}
fn store(w:WriteLease)->Int needs {State} {let id=arena_leaf(w,42);0}
fn sizeAfter(w:WriteLease)->Int needs {State} {arena_len(arena_end(w))}
fn writeOne(a:Arena)->Int needs {State} {
    let w=arena_write(a);
    let id=arena_leaf(w,42);
    arena_value(arena_end(w),id)
}
fn clear(a:Arena)->Int needs {State}{
    let w=arena_write(a);
    let b=finish(w);
    arena_release(b)
}
fn begin(a:Arena)->WriteLease needs {State} {arena_write(a)}
fn finish(w:WriteLease)->Arena needs {State} {arena_end(w)}
fn renew(a:Arena)->Arena needs {State} {finish(begin(a))}
fn measure(a:Arena, w:WriteLease)->Int needs {State} {
    let first=arena_leaf(w,42);
    let done=arena_end(w);
    arena_value(done,first)+arena_len(a)
}
WVL

fixture() {
    cat > "$work/probe.rs.wvl" <<WVL
module Ledger
import Loans (begin, finish, renew, measure, sizeAfter, writeOne, visit, clear, store)
export main
fn main()->Int needs {State} {
    let a=arena_new(4);
    let other=arena_new(2);
    $1
}
WVL
}
reject() {
    fixture "$1"
    if "$compiler" build --target js --entry Ledger.main "$work/lib.rs.wvl" \
        "$work/probe.rs.wvl" -o "$work/denied.cjs" >"$work/out" 2>&1; then
        echo "Accepted overlapping arena use in $1" >&2
        exit 1
    fi
    test ! -e "$work/denied.cjs"
    grep -F "$2" "$work/out" >/dev/null || { cat "$work/out" >&2; exit 1; }
}
accept() {
    fixture "$1"
    test "$("$compiler" run --target js --entry Ledger.main "$work/lib.rs.wvl" \
        "$work/probe.rs.wvl")" = 42
}

accept 'let w=begin(a); measure(other,w)'
accept 'let b=renew(a); measure(b,begin(other))'
accept 'let w=begin(a); let id=arena_leaf(w,42); let b=finish(w); arena_value(b,id)'
accept 'let w=begin(a); let b=finish(w); let next=begin(b); measure(other,next)'
reject 'let w=arena_write(a); let b=arena_end(w); arena_len(a)+arena_len(b)' \
    'use of transferred resource a'
reject 'let w=begin(a); let b=finish(w); arena_len(a)+arena_len(b)' \
    'use of transferred resource a'
reject 'let b=renew(a); arena_len(a)+arena_len(b)' 'use of transferred resource a'
reject 'let w=begin(a); let b=finish(w); let id=arena_leaf(w,42); arena_value(b,id)' \
    'use of retired memory resource'
reject 'let w=begin(a); measure(a,w)' 'use of transferred resource a'
reject 'measure(a,begin(a))' 'overlapping resource arguments'
reject 'let w=if false {begin(other)} else {begin(a)}; measure(other,w)' \
    'use of transferred resource other'
accept 'let w=begin(a); let id=arena_leaf(w,42); arena_value(arena_end(w),id)'
accept 'let w=begin(a); let id=arena_leaf(w,42); arena_value(finish(w),id)'
accept 'let n=writeOne(a); n+arena_len(a)-1'
accept 'let w=begin(a); let n=visit(store,w); let b=finish(w); arena_len(b)+41'
accept 'let w=begin(a); let n=visit(sizeAfter,w); arena_len(other)+42'
accept 'let n=if true {writeOne(a)} else {0}; n+arena_len(a)-1'
reject 'let n=clear(a); arena_len(a)' 'use of retired memory resource'
reject 'let w=begin(a); let n=arena_len(arena_end(w)); let id=arena_leaf(w,42);42' \
    'use of retired memory resource'
reject 'let w=begin(a); let n=sizeAfter(w);let id=arena_leaf(w,42);42' \
    'use of retired memory resource'
reject 'let w=begin(a); let n=visit(sizeAfter,w);let id=arena_leaf(w,42);42' \
    'use of retired memory resource'
reject 'let w=begin(a);let n=if true {sizeAfter(w)} else {0};42' \
    'inconsistent resource lifetime'
echo 'Arena and writer transfers passed'
