#!/usr/bin/env bash
set -euo pipefail
compiler=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
fixture() {
    cat > "$work/memory.rs.wvl" <<WVL
module Sites
export main
fn lookupNode(a:Arena,id:ExprId)->Int needs {State}{arena_value(a,id)}
fn main()->Int needs {State}{
  let base=arena_new(6);
  let second=arena_new(6);
  let initial=arena_write(base);
  let leaf=arena_leaf(initial,42);
  let tree=arena_end(initial);
  $1
}
WVL
}
accept(){
    fixture "$1"
    test "$("$compiler" run --target js --entry Sites.main "$work/memory.rs.wvl")" = 42
}
deny(){
    fixture "$1"
    if "$compiler" build --target js --entry Sites.main "$work/memory.rs.wvl" \
        -o "$work/bad.cjs" >"$work/log" 2>&1; then
        echo "Accepted mismatched arenas in $1" >&2
        exit 1
    fi
    test ! -e "$work/bad.cjs"
    grep -Fq 'memory operands belong to different arenas' "$work/log" || {
        cat "$work/log" >&2
        exit 1
    }
}
accept 'arena_value(tree,leaf)'
accept 'let m=arena_mark(tree);let c=arena_commit(tree,m);arena_value(c,leaf)'
accept 'let m=arena_mark(tree);let c=arena_rewind(tree,m);lookupNode(c,leaf)'
accept 'let w=arena_write(tree);let id=arena_branch(w,leaf,arena_leaf(w,3));let a=arena_end(w);arena_value(a,arena_left(a,id))'
accept 'let w=arena_write(second);let id=arena_leaf(w,0);let b=arena_end(w);arena_value(tree,leaf)+arena_value(b,id)'
accept 'let m=arena_mark(tree);let w=arena_write(tree);let fresh=arena_leaf(w,0);let b=arena_end(w);let c=arena_rewind(b,m);arena_value(c,leaf)'
deny 'arena_value(second,leaf)'
deny 'let x=arena_left(second,leaf);42'
deny 'let x=arena_right(second,leaf);42'
deny 'let m=arena_mark(tree);let a=arena_commit(second,m);42'
deny 'let m=arena_mark(tree);let a=arena_rewind(second,m);42'
deny 'let a=arena_commit(second,arena_mark(tree));42'
deny 'let w=arena_write(second);let id=arena_branch(w,leaf,arena_leaf(w,2));42'
deny 'let w=arena_write(second);let id=arena_branch(w,arena_leaf(w,2),leaf);42'
deny 'let m=arena_mark(tree);let c=arena_commit(tree,m);let n=arena_mark(c);let x=arena_rewind(second,n);42'
deny 'let w=arena_write(tree);let id=arena_branch(w,leaf,arena_leaf(w,0));let a=arena_end(w);let x=arena_left(a,id);arena_value(second,x)'
# An unknown caller need not have passed unrelated inputs. The host
# remains the last check when static owner identity cannot be established.
fixture 'lookupNode(second,leaf)'
"$compiler" build --target js --entry Sites.main "$work/memory.rs.wvl" -o "$work/runtime.cjs"
if node "$work/runtime.cjs" >"$work/log" 2>&1; then
    echo 'Host failed to reject mismatched expression owner' >&2
    exit 1
fi
grep -Fq 'foreign or stale expression ID' "$work/log"
echo 'Known arena owner comparisons and unknown owner runtime check passed'
