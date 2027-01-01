#!/usr/bin/env bash
# Two independent draws. The binding must see both permutations on every trial.
set -euo pipefail
wvl=$1
src=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-$tmp/target}
cd "$tmp"
unset WVL_LAW WVL_CASE WVL_REPLAY WVL_SEED WVL_COUNT
cp "$src/choose.lawspec" .
echo 'def first(a,b): return a' > choose.py
echo 'pub fn first(a:i32,_b:i32)->i32 {a}' > choose.rs
gen() {
    "$wvl" spec hegel "$1.lawspec" --target "$2" --bindings "choose.$3" \
        --count 128 --seed 42 -o "$4"
}
build() { cargo build --quiet --manifest-path "$1/Cargo.toml"; }
native() { PATH=/nonexistent WVL_CHECK=/missing "$@"; }
expect() {
    local status=0 want=$1
    shift
    native "$@" >log 2>&1 || status=$?
    if [[ "$status" != "$want" ]]; then cat log; exit 1; fi
}
gen choose python py python
gen choose rust rs rust
build rust
binary="$CARGO_TARGET_DIR/debug/wavelet-hegel"
py=("$PYTHON" -B python/runner.py)
native "${py[@]}" | grep 'passed=128 discarded=0 seed=42'
native "$binary" | grep 'passed=128 discarded=0 seed=42'
echo 'def first(a,b): return b' > python/bindings.py
echo 'pub fn first(_a:i32,b:i32)->i32 {b}' > rust/src/bindings.rs
build rust
broken() {
    expect 1 "$@"
    grep -Fx 'hegel falsified seed=42 WVL_CASE=[0,1]' log
    WVL_CASE='[0,1]' expect 1 "$@"
    grep -Fx 'replayed WVL_CASE=[0,1]' log
    WVL_CASE='[1,0]' expect 1 "$@"
    WVL_CASE='[0,0]' expect 3 "$@"
    WVL_CASE='[1]' expect 3 "$@"
    WVL_CASE='[0,1,2]' expect 3 "$@"
}
broken "${py[@]}"
broken "$binary"
# Adapter arity and draw count are independent. Do not index beyond a draw.
sed 's/ (b :: Int32)//;s/first a b = a and first b a = b/first a a = a/' \
    choose.lawspec >repeat.lawspec
gen repeat python py one
gen repeat rust rs single
build single
native "$PYTHON" -B one/runner.py | grep 'passed=128 discarded=0 seed=42'
native "$binary" | grep 'passed=128 discarded=0 seed=42'
sed 's/Int32 -> Int32 -> Int32/Int32 -> Int32 -> Int64/;s/first a b = a and first b a = b/first a b > -2147483649/' \
    choose.lawspec >wide.lawspec
"$wvl" spec check wide.lawspec
for spec in 'python py' 'rust rs'; do
    read -r target ext <<< "$spec"
    if gen wide "$target" "$ext" refused >log 2>&1; then exit 1; fi
    grep 'expected one comparison law' log
    test ! -e refused
done
echo 'Native repeated Int32 calls, independent draws, argument order and replay passed'
