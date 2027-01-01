#!/usr/bin/env bash
set -euo pipefail
compiler=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cat > "$work/ops.rs.wvl" <<'WVL'
module Ops
export dropArena, releaseNext, call, inspect, close, keep, end, commit
type Visit=fn(Arena)->Int needs State
fn dropArena(a:Arena)->Int needs {State} {arena_release(a)}
fn releaseNext(a:Arena,n:Int)->Int needs {State}{
    if n==0 {dropArena(a)} else {releaseNext(a,n-1)}
}
fn call(f:Visit,a:Arena)->Int needs {State} {invoke(f,a)}
fn inspect(a:Arena)->Int needs {State} {arena_len(a)}
fn close()->Visit {dropArena}
fn keep()->Visit {inspect}
fn commit(a:Arena,m:Checkpoint)->Arena needs {State} {arena_commit(a,m)}
fn end(a:Arena,m:Checkpoint,ok:Bool)->Arena needs {State}{
    if ok {commit(a,m)} else {arena_rewind(a,m)}
}
WVL
fixture() {
    cat > "$work/probe.rs.wvl" <<WVL
module Retirement
import Ops (dropArena, releaseNext, call, inspect, close, keep, end, commit)
export main
fn main()->Int needs {State} {
    let a=arena_new(3);
    let other=arena_new(2);
    $1
}
WVL
}
files=("$work/probe.rs.wvl" "$work/ops.rs.wvl")
accept() {
    fixture "$1"
    test "$("$compiler" run --target js --entry Retirement.main "${files[@]}")" = 42
}
deny() {
    fixture "$1"
    if "$compiler" build --target js --entry Retirement.main "${files[@]}" \
        -o "$work/bad.cjs" >"$work/out" 2>&1; then
        echo "Accepted retired memory in $1" >&2
        exit 1
    fi
    test ! -e "$work/bad.cjs"
    grep -Fq "${2:-use of retired memory resource}" "$work/out" || {
        echo "$1" >&2
        cat "$work/out" >&2
        exit 1
    }
}
accept 'let n=releaseNext(a,2); arena_len(other)+42'
accept 'let n=call(inspect,a); let m=invoke(keep(),a); arena_len(a)+42'
accept 'let n=call(close(),a); arena_len(other)+42'
accept 'let m=arena_mark(a); let b=end(a,m,true); arena_len(b)+42'
accept 'let m=arena_mark(a); let n=arena_mark(a); let b=end(a,n,false); let c=commit(b,m); arena_len(c)+42'
accept 'let n=if true {arena_release(a)} else {dropArena(a)}; arena_len(other)+42'
deny 'let n=arena_release(a);arena_len(a)'
deny 'let n=dropArena(a);arena_len(a)'
deny 'let n=releaseNext(a,3);arena_len(a)'
deny 'let n=call(dropArena,a);arena_len(a)'
deny 'let n=invoke(close(),a);arena_len(a)'
deny 'let n=call(close(),a);arena_len(a)'
deny 'let n=if true {arena_release(a)} else {0};42' 'inconsistent resource lifetime'
deny 'let m=arena_mark(a);let b=arena_commit(a,m);let c=arena_commit(b,m);42'
deny 'let m=arena_mark(a);let b=arena_rewind(a,m);let c=commit(b,m);42'
deny 'let m=arena_mark(a);let b=end(a,m,true);let c=arena_rewind(b,m);42'
deny 'let m=arena_mark(a);let b=if true {arena_rewind(a,m)}else{a};42' \
    'inconsistent resource lifetime'
echo 'Arena release and spent checkpoint checks passed'
