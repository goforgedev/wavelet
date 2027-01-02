#!/usr/bin/env bash
# Build a throwaway test APK using only installed SDK tools and the real AAR.
set -euo pipefail
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
if [[ -z $sdk ]]; then
    echo 'Set ANDROID_HOME to an existing Android SDK' >&2
    exit 2
fi
sdk=$(cd "$sdk" && pwd)
bt="$sdk/build-tools/36.0.0"
platform="$sdk/platforms/android-36/android.jar"
if [[ ! -f $platform || ! -x $bt/d8 ]]; then
    echo 'Android API 36 and Build Tools 36.0.0 are required' >&2
    exit 2
fi
for bin in aapt2 dexdump zipalign apksigner; do
    test -x "$bt/$bin" || { echo "Missing $bt/$bin" >&2; exit 2; }
done

export WVL
WVL=$(command -v "${1:?pass the compiler}")
case "$WVL" in /*) ;; *) WVL="$PWD/$WVL";; esac
out=${2:?pass a new .apk output path}
case "$out" in /*) ;; *) out="$PWD/$out";; esac
if [[ $out != *.apk || -e $out || -L $out ]]; then
    echo "Expected a new APK path: $out" >&2
    exit 2
fi
tmp=$(mktemp -d "$(dirname "$out")/.wavelet-apk.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
app=$(cd "$(dirname "$0")" && pwd)
cd "$app/../../.."
export WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$tmp/disabled"
bash tools/mobile/android-compile.sh "$WVL" "$tmp/builder.cjs"
cp tests/mobile/score.rs.wvl "$tmp/"
bash tools/mobile/android.sh "$tmp/builder.cjs" "$tmp/score.rs.wvl" \
    "$tmp/WaveletCore.aar"

cd "$tmp"
jar xf WaveletCore.aar AndroidManifest.xml classes.jar
grep -Fq 'android:minSdkVersion="24"' AndroidManifest.xml
# D8 in Build Tools 36.0.0 understands Kotlin metadata through 2.2.
kotlinc -language-version 2.2 -jvm-target 11 \
    -classpath "classes.jar:$platform" \
    "$app/MainActivity.kt" "$app/Score.kt" -d caller.jar

# This sample needs no Kotlin runtime. Prove its core links on the JVM.
java -cp caller.jar:classes.jar dev.goforge.score.ScoreKt |
    grep -Fx 'Wavelet score 42'

# D8 can emit a reference to an absent class. Check the definition and
# invocation separately, and reject an accidentally missing AAR.
dex() {
    mkdir "$1"
    "$bt/d8" --release --map-diagnostics warning error \
        --min-api 24 --lib "$platform" --output "$1" "${@:2}"
    "$bt/dexdump" -c "$1/classes.dex"
    "$bt/dexdump" -d "$1/classes.dex" > "$1/assembly"
}
check_dex() {
    grep -Fq "Class descriptor  : 'Ldev/goforge/wavelet/WaveletCore;'" "$1" &&
    grep -Fq "Class descriptor  : 'Ldev/goforge/score/MainActivity;'" "$1" &&
    grep -Eq 'invoke-static.*WaveletCore;\.apply:\(JJ\)J' "$1" &&
    grep -Eq 'invoke-static.*ScoreKt;\.scoreReport:' "$1" &&
    grep -Eq 'invoke-virtual.*TextView;\.setText:' "$1" &&
    ! grep -Eq 'invoke-.*Lkotlin/' "$1" &&
    grep -Eq 'invoke-static.*Math;\.multiplyExact:\(JJ\)J' "$1"
}
"$bt/d8" --version
dex full caller.jar classes.jar
check_dex full/assembly
dex missing caller.jar
if check_dex missing/assembly; then
    echo 'Accepted incomplete DEX without Wavelet library' >&2
    exit 1
fi

"$bt/aapt2" link -I "$platform" --manifest "$app/AndroidManifest.xml" \
    -o base.apk
python3 - <<'PY'
from zipfile import ZipFile
with ZipFile('base.apk', 'a') as apk:
    apk.write('full/classes.dex', 'classes.dex')
PY
"$bt/zipalign" 4 base.apk aligned.apk
# Temporary test identity only. No local signing configuration is read.
keytool -genkeypair -keystore test.p12 -storetype PKCS12 -storepass android \
    -alias demo -keyalg RSA -keysize 2048 -validity 30 \
    -dname 'CN=Wavelet local Android test'
"$bt/apksigner" sign --ks test.p12 --ks-pass pass:android \
    --out score.apk aligned.apk
"$bt/apksigner" verify --verbose score.apk
"$bt/zipalign" -c 4 score.apk
"$bt/aapt2" dump badging score.apk > badging
grep -F "launchable-activity: name='dev.goforge.score.MainActivity'" badging
grep -Fx "minSdkVersion:'24'" badging
grep -Fx "targetSdkVersion:'36'" badging
if grep -q '^uses-permission:' badging; then exit 1; fi
python3 - "$out" <<'PY'
import os
import sys
from pathlib import Path
from zipfile import ZipFile
with ZipFile('score.apk') as apk:
    if apk.read('classes.dex') != Path('full/classes.dex').read_bytes():
        raise SystemExit('Packaged DEX does not match the verified program')
os.link('score.apk', sys.argv[1])
PY
echo "Verified local APK: $out"
