#!/usr/bin/env bash
# Build a real iOS XCFramework, reject wrong source shapes and run Swift.
set -euo pipefail
wvl=$(command -v "${1:?pass the Wavelet compiler path}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL="$wvl" WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
builder=$work/AppleLibrary.cjs
lib=$work/WaveletCore.xcframework
"$wvl" format --check tools/mobile/{entry,library}.rs.wvl tests/mobile/score.rs.wvl
bash tools/mobile/compile.sh "$wvl" "$builder"
build() { bash tools/mobile/ios.sh "$builder" "$@"; }
reject() {
    printf 'module Rejected\n%s\n' "$1" > "$work/bad.rs.wvl"
    if build "$work/bad.rs.wvl" "$work/bad.xcframework" > "$work/log" 2>&1; then
        echo "Unexpectedly accepted $1" >&2
        exit 1
    fi
    grep -F "$2" "$work/log"
    test ! -e "$work/bad.xcframework"
}
reject 'export unrelated
fn unrelated() -> Int {42}
fn apply(a:Int,b:Int)->Int{a}' 'expected an exported apply declaration'
reject 'export apply
fn apply(a:Int)->Int{a}' 'expected apply(Int, Int) -> Int without effects'
reject 'export apply
fn apply(a:Int,b:Int)->Bool{a==b}' 'expected apply(Int, Int) -> Int without effects'
reject 'export apply
fn apply(a:Int,b:Int)->Int needs {State}{a}' 'expected apply(Int, Int) -> Int without effects'
reject 'export apply
fn apply(a:Int,b:Int)->Int{false}' 'expected Int'
build tests/mobile/score.rs.wvl "$lib"
build tests/mobile/score.rs.wvl "$work/Again.xcframework"
diff -rq "$lib" "$work/Again.xcframework"
if build tests/mobile/score.rs.wvl "$lib" > "$work/log" 2>&1; then exit 1; fi
grep -F 'Output exists:' "$work/log"
bash tests/mobile/swift.sh "$lib"
