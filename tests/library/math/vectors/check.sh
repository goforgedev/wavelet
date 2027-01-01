#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:-wvl}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../../.."
v=tests/library/math/vectors
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
"$wvl" format --check compiler/interfaces/collections.rs.wvl "$v"/*.rs.wvl
"$wvl" web VectorBase "$v/base.rs.wvl" -o "$work/base.mjs"
node "$v/immutable.mjs" "$work/base.mjs"
test "$("$wvl" run "$v"/*.rs.wvl)" = 42
for syntax in rs ml py law logo lisp ex; do
    "$wvl" convert "$v" --to "$syntax" -o "$work/$syntax"
    test "$("$wvl" run "$work/$syntax")" = 42
done
reject() {
    cat >"$work/rejected.rs.wvl"
    if "$wvl" build --target js "$v/base.rs.wvl" "$work/rejected.rs.wvl" \
            -o "$work/rejected.cjs" >"$work/failure" 2>&1; then
        echo 'Invalid vector concatenation accepted' >&2
        exit 1
    fi
    grep -Fq "$1" "$work/failure" || { cat "$work/failure" >&2; exit 1; }
    test ! -e "$work/rejected.cjs"
}
reject 'expected VectorBase.Numbers' <<'WVL'
module Wrong

import VectorBase (
    Numbers,
    single
)

type Others = Vec<Text>

fn main() -> Int
{
    let both = Numbers_concat(Others_empty(), single(1));
    Numbers_len(both)
}
WVL
reject 'expected VectorBase.Numbers' <<'WVL'
module Wrong

import VectorBase (
    Numbers,
    single
)

type Others = Vec<Int>

fn main() -> Int
{
    let both = Numbers_concat(single(1), Others_empty());
    Numbers_len(both)
}
WVL
reject 'unknown value' <<'WVL'
module Wrong

import VectorBase (
    single
)

fn main() -> Int
{
    let both = Numbers_concat(single(1), single(2));
    42
}
WVL
reject 'private import' <<'WVL'
module Wrong

import VectorBase (
    Labels
)

fn main() -> Int
{
    let row = Labels_empty();
    Labels_len(Labels_concat(row, row))
}
WVL
echo 'Immutable typed vector concatenation passed seven views, mismatch and scope checks'
