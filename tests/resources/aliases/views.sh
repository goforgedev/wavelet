#!/usr/bin/env bash
set -euo pipefail
compiler=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
mkdir "$work/input"
fixture(){
    cat >"$work/input/$1.rs.wvl" <<WVL
module Memory
export main

fn echoNode(id: ExprId) -> ExprId {id}

fn lookupNode(a: Arena, id: ExprId) -> Int needs { State }
{
    arena_value(a, id)
}

fn main() -> Int needs { State }
{
    let a = arena_new(2);
    let b = arena_new(2);
    let start = arena_mark(a);
    let writer = arena_write(a);
    let leaf = arena_leaf(writer, 42);
    let ready = arena_end(writer);
    $2
}
WVL
}
fixture live 'let kept = arena_commit(ready, start); arena_value(kept, leaf)'
fixture other 'arena_value(b, leaf)'
fixture indirect 'lookupNode(b, leaf)'
fixture retired 'let prior = arena_rewind(ready, start); arena_value(prior, leaf)'
fixture transferred 'let old = echoNode(leaf); let after = arena_rewind(ready, start); arena_value(after, old)'
fixture outOfOrder 'let next = arena_mark(ready); let prior = arena_rewind(ready, start); 42'
fixture duplicate 'let n = arena_release(ready); arena_len(ready)'
"$compiler" format "$work/input" >/dev/null
deny(){
    if "$compiler" build --target js --entry Memory.main "$dir/$1.$form.wvl" \
        -o "$work/bad.cjs" >"$work/log" 2>&1; then
        echo "$form accepted $1" >&2
        exit 1
    fi
    test ! -e "$work/bad.cjs"
    grep -Fq "$2" "$work/log" || { cat "$work/log" >&2; exit 1; }
}
for form in rs py ml logo ex lisp law; do
    dir="$work/output-$form"
    "$compiler" convert --to "$form" -o "$dir" "$work/input" >/dev/null
    "$compiler" format --check "$dir"
    test "$("$compiler" run --target js --entry Memory.main "$dir/live.$form.wvl")" = 42
    deny other 'memory operands belong to different arenas'
    deny indirect 'memory operands belong to different arenas'
    deny retired 'use of retired memory resource'
    deny transferred 'use of retired memory resource'
    deny outOfOrder 'checkpoint is not the latest active mark'
    deny duplicate 'use of retired memory resource'
done
echo 'Matched owner, lifetime and checkpoint behavior across seven source forms'
