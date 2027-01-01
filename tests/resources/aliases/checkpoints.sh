#!/usr/bin/env bash
set -euo pipefail
compiler=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
fixture() {
    cat > "$work/marks.rs.wvl" <<WVL
module Marks
export main
fn main()->Int needs {State}{
    let base=arena_new(8);
    let start=arena_write(base);
    let prior=arena_leaf(start,42);
    let tree=arena_end(start);
    let outer=arena_mark(tree);
    let w=arena_write(tree);
    let child=arena_leaf(w,42);
    let b=arena_end(w);
    $1
}
WVL
}
accept() {
    fixture "$1"
    test "$("$compiler" run --target js --entry Marks.main "$work/marks.rs.wvl")" = 42
}
deny() {
    fixture "$1"
    if "$compiler" build --target js --entry Marks.main "$work/marks.rs.wvl" \
        -o "$work/bad.cjs" >"$work/log" 2>&1; then
        echo "Accepted expired node or out-of-order checkpoint in $1" >&2
        exit 1
    fi
    test ! -e "$work/bad.cjs"
    grep -Fq "$2" "$work/log" || { cat "$work/log" >&2; exit 1; }
}
accept 'let a=arena_rewind(b,outer);arena_value(a,prior)'
accept 'let a=arena_commit(b,outer);arena_value(a,child)'
accept 'let inner=arena_mark(b);let x=arena_rewind(b,inner);let a=arena_commit(x,outer);arena_value(a,child)'
accept 'let inner=arena_mark(b);let x=arena_commit(b,inner);let a=arena_rewind(x,outer);arena_value(a,prior)'
accept 'let a=if true {arena_rewind(b,outer)}else{arena_commit(b,outer)};arena_value(a,prior)'
accept 'let a=arena_rewind(b,outer);let t=arena_write(a);let next=arena_leaf(t,42);let c=arena_end(t);arena_value(c,next)'
accept 'let other=arena_new(1);let independent=arena_mark(other);let a=arena_commit(b,outer);arena_value(a,child)'
order='checkpoint is not the latest active mark'
expired='use of retired memory resource'
deny 'let inner=arena_mark(b);let x=arena_commit(b,outer);42' "$order"
deny 'let inner=arena_mark(b);let x=arena_rewind(b,outer);42' "$order"
deny 'let a=arena_rewind(b,outer);arena_value(a,child)' "$expired"
deny 'let a=if false {arena_rewind(b,outer)}else{arena_commit(b,outer)};arena_value(a,child)' "$expired"
deny 'let inner=arena_mark(b);let x=arena_commit(b,inner);let a=arena_rewind(x,outer);arena_value(a,child)' "$expired"
deny 'let a=arena_rewind(b,outer);let t=arena_write(a);let next=arena_leaf(t,42);let c=arena_end(t);arena_value(c,child)' "$expired"
deny 'let t=arena_write(b);let parent=arena_branch(t,prior,child);let c=arena_end(t);let a=arena_rewind(c,outer);arena_value(a,parent)' "$expired"
echo 'Nested checkpoint order and expression lifetime checks passed'
