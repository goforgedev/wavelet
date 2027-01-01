#!/bin/sh
# Supply WVL_OLD to also verify that the earlier compiler allowed each alias.
set -eu
base=$(cd "$(dirname "$0")" && pwd)
wvl=${WVL:-wvl}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/disabled"
rejected() {
    if [ -n "${WVL_OLD:-}" ]; then
        test "$("$WVL_OLD" run "$1")" = 42
    fi
    if "$wvl" run "$1" >"$work/out" 2>&1; then
        echo "accepted alias of $2" >&2
        exit 1
    fi
    if ! grep -Fq "cannot alias transient resource $2" "$work/out"; then
        cat "$work/out" >&2
        exit 1
    fi
}
overlapping() {
    if [ -n "${WVL_BEFORE_ARGUMENTS:-}" ]; then
        test "$("$WVL_BEFORE_ARGUMENTS" run "$1")" = 42
    fi
    if "$wvl" run "$1" >"$work/out" 2>&1; then
        echo "accepted overlapping arguments in $1" >&2
        exit 1
    fi
    grep -Fq 'overlapping resource arguments' "$work/out" || {
        cat "$work/out" >&2
        exit 1
    }
}
test "$("$wvl" run "$base/allowed.rs.wvl")" = 42
test "$("$wvl" run "$base/conditional.rs.wvl")" = 42
rejected "$base/stack.rs.wvl" Stack
rejected "$base/buffer.py.wvl" Buffer
rejected "$base/grant.rs.wvl" @grant.Directory
for resource in Stack Buffer Arena WriteLease Checkpoint ExprId \
    Directory Reader Writer Tool Arguments Child; do
    case "$resource" in
        Directory|Reader|Writer|Tool|Arguments|Child) name="@grant.$resource" ;;
        *) name=$resource ;;
    esac
    cat > "$work/parameter.rs.wvl" <<WVL
module ParameterAlias
grants
export main

fn inspect(item: $resource) -> Int
{
    let duplicate = (item);
    42
}

fn main() -> Int
{
    42
}
WVL
    rejected "$work/parameter.rs.wvl" "$name"
    cat > "$work/overlap.rs.wvl" <<WVL
module Overlap
grants
export main
fn pass(r: $resource) -> $resource { r }
fn pair(a: $resource, b: $resource) -> Int { 42 }
fn inspect(r: $resource, other: $resource) -> Int { pair(r, pass(r)) }
fn main() -> Int { 42 }
WVL
    sed 's/pass(r))/pass(other))/' \
        "$work/overlap.rs.wvl" > "$work/distinct.rs.wvl"
    test "$("$wvl" run "$work/distinct.rs.wvl")" = 42
    overlapping "$work/overlap.rs.wvl"
done
test "$("$wvl" run "$base/transfer.rs.wvl")" = 42
transferred() {
    if [ -n "${WVL_BEFORE_TRANSFER:-}" ]; then
        test "$("$WVL_BEFORE_TRANSFER" run "$base/$1.rs.wvl")" = 42
    fi
    if "$wvl" run "$base/$1.rs.wvl" >"$work/out" 2>&1; then
        echo "accepted reuse after transfer in $1" >&2
        exit 1
    fi
    grep -Fq "use of transferred resource $2" "$work/out" || {
        cat "$work/out" >&2
        exit 1
    }
}
transferred indirect s
transferred from-branch b
transferred from-reader r
test "$("$wvl" run "$base/distinct.rs.wvl")" = 42
test "$("$wvl" run "$base/shared.rs.wvl")" = 42
overlapping "$base/arguments.rs.wvl"
overlapping "$base/argument-reader.rs.wvl"
echo 'Resource alias, transfer and argument checks passed.'
bash "$base/arena.sh" "$wvl"
bash "$base/origins.sh" "$wvl"
bash "$base/retirement.sh" "$wvl"
bash "$base/owners.sh" "$wvl"
bash "$base/checkpoints.sh" "$wvl"
bash "$base/views.sh" "$wvl"
