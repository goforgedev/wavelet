#!/usr/bin/env bash
# Run after setting PYTHON and CARGO_TARGET_DIR, using the same dependencies
# as check.sh. Test the generated binaries and replay with no CLI on PATH.
set -euo pipefail
wvl=$1
src=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
unset WVL_LAW WVL_CASE WVL_REPLAY WVL_SEED WVL_COUNT
cp "$src"/{point,list,bounds}.lawspec .
cat >point.py <<'PY'
from dataclasses import dataclass

@dataclass
class Point:
    x: int
    y: int

def first(p):
    return p.x
PY
cat >point.rs <<'RS'
pub struct Point { pub x: i32, pub y: i32 }
pub fn first(p: Point) -> i32 { let _ = p.y; p.x }
RS
cat >list.py <<'PY'
def size(values):
    n = len(values)
    values.clear()
    return n
PY
echo 'pub fn size(xs: &[i32])->i32 { xs.len() as i32 }' >list.rs
cat >bounds.py <<'PYTHON'
from dataclasses import dataclass

@dataclass
class Point:
    x: int
    y: int

@dataclass
class Box:
    first: Point
    last: Point
    depth: int

def left(b):
    return b.first.x
PYTHON
cat >bounds.rs <<'RS'
pub struct Point { pub x: i32, pub y: i32 }
pub struct Box { pub first: Point, pub last: Point, pub depth: i32 }
pub fn left(b: Box) -> i32 {
    let _ = (b.first.y, b.last.y, b.depth);
    b.first.x
}
RS
rust="$CARGO_TARGET_DIR/debug/wavelet-hegel"
run() { PATH=/nonexistent WVL_CHECK=/missing "$@"; }
status() {
    local expected=$1 rc=0
    shift
    run "$@" >log 2>&1 || rc=$?
    if [[ $rc != "$expected" ]]; then
        cat log >&2
        exit 1
    fi
}
counterexample() {
    local example=$1
    shift
    status 1 "$@"
    grep -Fx "hegel falsified seed=42 WVL_CASE=$example" log
    WVL_CASE="$example" status 1 "$@"
    grep -Fx "replayed WVL_CASE=$example" log
    for input in '[]' '[true,0]' '[0,2147483648]' '[1,]' '[0, 1]' '[0]'; do
        WVL_CASE=$input status 3 "$@"
    done
}
build() { cargo build --quiet --manifest-path "$1/Cargo.toml"; }
for domain in point list bounds; do
    "$wvl" spec fmt --check "$domain.lawspec"
    "$wvl" spec hegel "$domain.lawspec" --bindings "$domain.py" \
        --target python --count 128 --seed 42 -o "py$domain"
    "$wvl" spec hegel "$domain.lawspec" --bindings "$domain.rs" \
        --target rust --count 128 --seed 42 -o "rs$domain"
    build "rs$domain"
    py=("$PYTHON" -B "py$domain/runner.py")
    run "${py[@]}" | grep 'passed=128 discarded=0 seed=42'
    run "$rust" | grep 'passed=128 discarded=0 seed=42'
    if [[ $domain == point ]]; then
        sed 's/return p.x/return p.y/' point.py >pypoint/bindings.py
        sed 's/let _ = p.y; p.x/let _ = p.x; p.y/' point.rs >rspoint/src/bindings.rs
        example='[0,1]'
    elif [[ $domain == bounds ]]; then
        sed 's/b.first.x/b.last.x/' bounds.py >pybounds/bindings.py
        sed 's/b.first.x/b.last.x/' bounds.rs >rsbounds/src/bindings.rs
        example='[0,0,1,0,0]'
    else
        echo 'def size(xs): return len(xs) if len(xs) < 2 else 0' >pylist/bindings.py
        echo 'pub fn size(xs: &[i32])->i32 {if xs.len() < 2 {xs.len() as i32} else {0}}' \
            >rslist/src/bindings.rs
        example='[0,0]'
    fi
    build "rs$domain"
    counterexample "$example" "${py[@]}"
    counterexample "$example" "$rust"
done
echo 'def size(xs): return True' >pylist/bindings.py
status 3 "$PYTHON" -B pylist/runner.py
grep 'expected Int32 result' log
sed 's/y :: Int32/y :: Int64/' point.lawspec >field.lawspec
sed 's/Int32 -> Int32/Int32 -> Int64/;s/size p = prelude.length p/size p >= 0/' \
    list.lawspec >result.lawspec
sed 's/List Int32/List UInt32/g' list.lawspec >element.lawspec
sed 's/y :: Int32/y :: Int64/' bounds.lawspec >nested.lawspec
for bad in field result element nested; do
    "$wvl" spec check "$bad.lawspec"
    for target in python rust; do
        ext=py
        if [[ $target == rust ]]; then ext=rs; fi
        if "$wvl" spec hegel "$bad.lawspec" --target "$target" \
            --bindings "list.$ext" -o refused >log 2>&1; then exit 1; fi
        test ! -e refused
        grep 'expected one comparison law' log
    done
done
echo 'Native list and record projection, shrinking and replay passed'
