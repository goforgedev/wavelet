#!/usr/bin/env bash
set -euo pipefail
compiler=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
cat >"$work/helpers.rs.wvl" <<'WVL'
module History
export point, appendLeaf, keep, undo, undoLater, closeBoth, via, relay, pick, carry, joinNodes, earlier, later
fn via(x:ExprId)->ExprId{x}
fn relay(x:ExprId)->ExprId{
    let next=via(x);
    next
}
fn pick(choose:Bool,x:ExprId,y:ExprId)->ExprId{if choose {x}else{y}}
fn carry(m:Checkpoint)->Checkpoint{m}
fn joinNodes(w:WriteLease,x:ExprId,y:ExprId)->ExprId needs {State}{
    let p=arena_branch(w,x,y);
    p
}
fn earlier(a:Arena,p:ExprId)->ExprId needs {State}{arena_left(a,p)}
fn later(a:Arena,p:ExprId)->ExprId needs {State}{
    let child=arena_right(a,p);
    child
}
fn point(a:Arena)->Checkpoint needs {State}{arena_mark(a)}
fn appendLeaf(a:Arena)->ExprId needs {State}{
    let w=arena_write(a);
    let x=arena_leaf(w,42);
    let b=arena_end(w);
    x
}
fn keep(a:Arena,m:Checkpoint)->Arena needs {State}{arena_commit(a,m)}
fn undoLater(m:Checkpoint,a:Arena,n:Int)->Arena needs {State} {
    if n==0 {undo(a,m)} else {undoLater(m,a,n-1)}
}
fn undo(a:Arena,m:Checkpoint)->Arena needs {State}{arena_rewind(a,m)}
fn closeBoth(a:Arena,outer:Checkpoint,inner:Checkpoint)->Arena needs {State}{
    let b=keep(a,inner);
    keep(b,outer)
}
WVL
fixture() {
    cat > "$work/marks.rs.wvl" <<WVL
module Marks
import History (point, appendLeaf, keep, undo, undoLater, closeBoth, via, relay, pick, carry, joinNodes, earlier, later)
export main
enum Choice {First,Second}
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
    test "$("$compiler" run --target js --entry Marks.main "$work/marks.rs.wvl" "$work/helpers.rs.wvl")" = 42
}
deny() {
    fixture "$1"
    if "$compiler" build --target js --entry Marks.main "$work/marks.rs.wvl" "$work/helpers.rs.wvl" \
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
accept 'let a=undoLater(outer,b,2);arena_value(a,prior)'
accept 'let inner=point(b);let x=appendLeaf(b);let c=keep(b,inner);arena_value(c,x)'
accept 'let inner=point(b);let x=appendLeaf(b);let c=undo(b,inner);arena_value(c,child)'
accept 'let inner=point(b);let c=closeBoth(b,outer,inner);arena_value(c,child)'
deny 'let a=undoLater(outer,b,3);arena_value(a,child)' "$expired"
deny 'let inner=point(b);let x=appendLeaf(b);let c=undo(b,inner);arena_value(c,x)' "$expired"
deny 'let inner=point(b);let a=undo(b,outer);42' "$order"
deny 'let inner=point(b);let a=keep(b,outer);42' "$order"
accept 'let saved=relay(prior);let a=undo(b,outer);arena_value(a,saved)'
accept 'let saved=if true {prior}else{prior};let a=undo(b,outer);arena_value(a,saved)'
accept 'let saved=cases(First(),First(),prior,Second(),prior);let a=undo(b,outer);arena_value(a,saved)'
accept 'let saved=pick(false,prior,child);let a=keep(b,outer);arena_value(a,saved)'
accept 'let saved=carry(outer);let a=undo(b,saved);arena_value(a,prior)'
accept 'let saved=carry(outer);let a=arena_commit(b,carry(saved));arena_value(a,child)'
deny 'let saved=via(child);let a=arena_rewind(b,outer);arena_value(a,saved)' "$expired"
deny 'let saved=relay(child);let a=undo(b,outer);arena_value(a,saved)' "$expired"
deny 'let saved=if true {prior}else{child};let a=undo(b,outer);arena_value(a,saved)' "$expired"
deny 'let saved=cases(First(),First(),child,Second(),prior);let a=undo(b,outer);arena_value(a,saved)' "$expired"
deny 'let saved=pick(false,prior,child);let a=undo(b,outer);arena_value(a,saved)' "$expired"
deny 'let saved=carry(outer);let a=undo(b,saved);arena_value(a,child)' "$expired"
deny 'let saved=carry(outer);let a=arena_rewind(b,carry(saved));arena_value(a,child)' "$expired"
deny 'let inner=point(b);let saved=carry(outer);let a=keep(b,saved);42' "$order"
deny 'let inner=point(b);let a=arena_commit(b,carry(outer));42' "$order"
deny 'let inner=point(b);let saved=carry(inner);let a=keep(b,outer);42' "$order"
deny 'let other=arena_new(2);let x=appendLeaf(other);let saved=pick(false,x,child);let a=undo(b,outer);arena_value(a,saved)' "$expired"
join='let t=arena_write(b);let p=arena_branch(t,prior,child);let c=arena_end(t);'
helper='let t=arena_write(b);let p=joinNodes(t,prior,child);let c=arena_end(t);'
accept "$join let id=arena_left(c,p);let a=undo(c,outer);arena_value(a,id)"
deny "$join let id=arena_right(c,p);let a=undo(c,outer);arena_value(a,id)" "$expired"
accept "$join let id=earlier(c,p);let a=undo(c,outer);arena_value(a,id)"
deny "$join let id=later(c,p);let a=undo(c,outer);arena_value(a,id)" "$expired"
accept "$helper let x=via(p);let id=earlier(c,x);let a=undo(c,outer);arena_value(a,id)"
deny "$helper let x=via(p);let id=later(c,x);let a=undo(c,outer);arena_value(a,id)" "$expired"
accept "$helper let id=later(c,p);let a=keep(c,outer);arena_value(a,id)"
accept "$helper let inner=point(c);let id=later(c,p);let a=undo(c,inner);arena_value(a,id)"
echo 'Nested checkpoint order and expression lifetime checks passed'
