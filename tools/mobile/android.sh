#!/usr/bin/env bash
# Package one checked Wavelet entry as an Android library with no dependencies.
set -euo pipefail
builder=${1:?pass AndroidLibrary.cjs}
src=${2:?pass a .rs.wvl module}
out=${3:?pass a new .aar output path}
if [[ $src != *.rs.wvl || ! -f $src || -L $src ]]; then
    echo 'Expected a regular .rs.wvl source file' >&2
    exit 2
fi
case "$out" in *.aar) ;; *) echo 'Expected an .aar output path' >&2; exit 2;; esac
if [[ -e $out || -L $out ]]; then echo "Output exists: $out" >&2; exit 1; fi
case "$builder" in /*) ;; *) builder=$PWD/$builder;; esac
case "$out" in /*) ;; *) out=$PWD/$out;; esac
# Keep the staging directory on the output volume for atomic no-replace.
tmp=$(mktemp -d "$(dirname "$out")/.wavelet-android.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
"${WVL:-wvl}" format -- "$src"
cp "$src" "$tmp/input"
cd "$tmp"
echo '{"version":1,"readers":{"input":"input"}}' > grants.json
node --stack-size=4000 "$builder" --grants grants.json > WaveletCore.java
if [[ $(head -n 1 WaveletCore.java) != 'package dev.goforge.wavelet;' ]]; then
    printf 'Wavelet: %s\n' "$(head -c 500 WaveletCore.java)" >&2
    exit 1
fi
mkdir classes
javac --release 11 -encoding UTF-8 -proc:none -g:none -d classes WaveletCore.java
cat > AndroidManifest.xml <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
          package="dev.goforge.wavelet">
    <uses-sdk android:minSdkVersion="24" />
</manifest>
XML
stamp=1980-01-01T00:00:02Z
jar --create --no-manifest --date="$stamp" --file classes.jar -C classes .
jar --create --no-manifest --date="$stamp" --file library.aar \
    AndroidManifest.xml classes.jar
# A concurrent publisher can win, but its output must never be replaced.
python3 - "$out" <<'PY'
import os, sys
os.link("library.aar", sys.argv[1])
PY
