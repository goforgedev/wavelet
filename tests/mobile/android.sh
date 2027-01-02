#!/usr/bin/env bash
# This tests AAR packaging and Kotlin/JVM linkage, without an Android device.
set -euo pipefail
wvl=$(command -v "${1:?pass the Wavelet compiler path}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export WVL="$wvl" WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/disabled"
builder=$work/AndroidLibrary.cjs
lib=$work/WaveletCore.aar
"$wvl" format --check tools/mobile/{entry,android}.rs.wvl tests/mobile/score.rs.wvl
bash tools/mobile/android-compile.sh "$wvl" "$builder"
build() { bash tools/mobile/android.sh "$builder" "$@"; }
reject() {
    printf 'module Rejected\n%s\n' "$1" > "$work/bad.rs.wvl"
    if build "$work/bad.rs.wvl" "$work/bad.aar" >"$work/log" 2>&1; then
        echo "Unexpectedly accepted $1" >&2
        exit 1
    fi
    grep -F "$2" "$work/log"
    test ! -e "$work/bad.aar"
}
reject 'export unrelated
fn unrelated() -> Int {42}
fn apply(a:Int,b:Int)->Int{a}' 'expected an exported apply declaration'
wrong='expected apply(Int, Int) -> Int without effects'
reject 'export apply
fn apply(a:Int)->Int{a}' "$wrong"
reject 'export apply
fn apply(a:Int,b:Int)->Bool{a==b}' "$wrong"
reject 'export apply
fn apply(a:Int,b:Int)->Int needs {State}{a}' "$wrong"
reject 'export apply
fn apply(a:Int,b:Int)->Int{false}' 'expected Int'

cp tests/mobile/score.rs.wvl "$work/"
build "$work/score.rs.wvl" "$lib"
build "$work/score.rs.wvl" "$work/repeat.aar"
cmp "$lib" "$work/repeat.aar"
if build "$work/score.rs.wvl" "$lib" >"$work/log" 2>&1; then exit 1; fi
grep -F 'Output exists:' "$work/log"
cmp "$lib" "$work/repeat.aar"

# Exercise a second implementation through the same binary Kotlin client.
cat > "$work/change.rs.wvl" <<'WVL'
module Changed
export apply
fn unused(n:Int)->Int{n*n}
fn apply(a:Int,b:Int)->Int{a-b}
WVL
build "$work/change.rs.wvl" "$work/changed.aar"
cp tests/mobile/android.kt "$work/"
cd "$work"
jar xf WaveletCore.aar AndroidManifest.xml classes.jar
grep -F 'package="dev.goforge.wavelet"' AndroidManifest.xml
grep -F 'android:minSdkVersion="24"' AndroidManifest.xml
jar tf classes.jar | grep -Fx 'dev/goforge/wavelet/WaveletCore.class'
javap -classpath classes.jar -public dev.goforge.wavelet.WaveletCore > api
grep -F 'public static long apply(long, long);' api
test "$(grep -c 'public ' api)" -eq 2
kotlinc -jvm-target 11 -classpath classes.jar android.kt -include-runtime -d test.jar
java -cp test.jar:classes.jar AndroidKt | grep -Fx 'Wavelet Kotlin score passed'
mkdir changed
cd changed
jar xf ../changed.aar classes.jar
javap -classpath classes.jar -private dev.goforge.wavelet.WaveletCore > methods
test "$(grep -Ec ' static long f[0-9]+\(' methods)" -eq 1
java -cp ../test.jar:classes.jar AndroidKt replace |
    grep -Fx 'Wavelet Kotlin replacement passed'
