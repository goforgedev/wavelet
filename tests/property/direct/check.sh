#!/usr/bin/env bash
# Check direct Python and Rust execution with no executable checker.
set -euo pipefail
wvl=$(command -v "${1:?pass the compiler path}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
base=$(cd "$(dirname "$0")/../../.." && pwd)
export WVL_STDLIB="$base/stdlib"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL_REFERENCE="$work/none"
export CARGO_TARGET_DIR=${CARGO_TARGET_DIR:-"$work/target"}
cd "$work"
unset WVL_LAW WVL_REPLAY WVL_SEED WVL_COUNT WVL_CASE
cp "$base/tests/property/direct/identity.lawspec" .
echo 'def copy(x): return x' > good.py
echo 'pub fn copy(x: i32) -> i32 { x }' > good.rs
sed 's/Int32 -> Int32/Int32 -> Int64/;s/copy x = x/copy x = 2147483648/' identity.lawspec >wide.lawspec
for spec in 'python py' 'rust rs'; do
    read -r target ext <<< "$spec"
    "$wvl" spec hegel identity.lawspec --target "$target" \
        --bindings good."$ext" --seed 73 --count 64 -o "$target"
    if "$wvl" spec hegel identity.lawspec --target "$target" -o missing; then
        exit 1
    fi
    test ! -e missing
    if "$wvl" spec hegel "$base/tests/lawspec/refined/paired.lawspec" \
        --target "$target" -o unsupported; then exit 1; fi
    test ! -e unsupported
    if "$wvl" spec hegel wide.lawspec --target "$target" \
        --bindings good."$ext" -o wide; then exit 1; fi
    test ! -e wide
done
if [ -z "${PYTHON:-}" ]; then
    uv venv --quiet --python '>=3.11' env
    PYTHON="$work/env/bin/python"
    uv pip install --quiet --python "$PYTHON" -r python/requirements.txt
fi
build() { cargo build --quiet --manifest-path rust/Cargo.toml; }
build
run() { PATH=/nonexistent WVL_CHECK=/missing "$@"; }
rust="$CARGO_TARGET_DIR/debug/wavelet-hegel"
run "$PYTHON" -B python/runner.py | grep 'passed=64 .*seed=73'
run "$rust" | grep 'passed=64 .*seed=73'
echo 'def copy(x): return x if x < 7 else 0' > python/bindings.py
echo 'pub fn copy(x: i32) -> i32 { if x < 7 { x } else { 0 } }' > rust/src/bindings.rs
build
fails() {
    local rc=0
    run "$@" >log 2>&1 || rc=$?
    test "$rc" = 1
}
replay() {
    fails "$@"
    grep 'hegel falsified seed=73 WVL_CASE=7$' log
    WVL_CASE=7 fails "$@"
    grep 'replayed WVL_CASE=7$' log
    rc=0
    WVL_CASE=6 run "$@" >log 2>&1 || rc=$?
    test "$rc" = 3
    rc=0
    WVL_REPLAY=bogus run "$@" >log 2>&1 || rc=$?
    test "$rc" = 3
    rc=0
    WVL_LAW=lawCase2 run "$@" >log 2>&1 || rc=$?
    test "$rc" = 3
}
replay "$PYTHON" -B python/runner.py
replay "$rust"
echo 'Native Python and Rust shrinking and replay passed'
PYTHON="$PYTHON" bash "$base/tests/property/direct/structured.sh" "$wvl"
PYTHON="$PYTHON" bash "$base/tests/property/direct/domains.sh" "$wvl"
PYTHON="$PYTHON" bash "$base/tests/property/direct/batch.sh" "$wvl"
PYTHON="$PYTHON" bash "$base/tests/property/direct/transfer.sh" "$wvl"
PYTHON="$PYTHON" bash "$base/tests/property/direct/strategies.sh" "$wvl"
PYTHON="$PYTHON" bash "$base/tests/property/direct/parameters.sh" "$wvl"
PYTHON="$PYTHON" bash "$base/tests/property/direct/ranges.sh" "$wvl"
