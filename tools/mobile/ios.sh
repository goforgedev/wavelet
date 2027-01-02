#!/usr/bin/env bash
# Compile one formatted module with the Wavelet builder and the Xcode SDKs.
set -euo pipefail
builder=${1:?pass the compiled AppleLibrary.cjs}
src=${2:?pass a formatted .rs.wvl module}
out=${3:?pass a new output .xcframework}
if [[ $src != *.rs.wvl || ! -f $src || -L $src ]]; then
    echo "Expected a regular .rs.wvl source file" >&2
    exit 2
fi
case "$out" in *.xcframework) ;; *) exit 2;; esac
if [[ -e $out || -L $out ]]; then echo "Output exists: $out" >&2; exit 1; fi
case "$out" in /*) ;; *) out=$PWD/$out;; esac
base=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
case "$builder" in /*) ;; *) builder=$PWD/$builder;; esac
"${WVL:-wvl}" format -- "$src"
cp "$src" "$tmp/input"
echo '{"version":1,"readers":{"input":"input"}}' > "$tmp/grants.json"
(cd "$tmp" && node --stack-size=4000 "$builder" --grants grants.json > image)
if ! head -n 1 "$tmp/image" | grep -Eq '^([0-9a-f]{2})+$'; then
    echo "Wavelet: $(head -c 500 "$tmp/image")" >&2
    exit 1
fi
cd "$tmp"
head -n 1 image | xxd -r -p > code.bin
tail -n +2 image > library.s
for sdk in iphoneos iphonesimulator; do
    mkdir "$sdk"
    target=arm64-apple-ios16.0
    if [[ $sdk == iphonesimulator ]]; then target=$target-simulator; fi
    cc=(xcrun --sdk "$sdk" clang -target "$target" -isysroot
        "$(xcrun --sdk "$sdk" --show-sdk-path)")
    "${cc[@]}" -c library.s -o "$sdk/impl.o"
    "${cc[@]}" -std=c11 -Wall -Wextra -Werror -O2 -I"$base/include" \
        -c "$base/bridge.c" -o "$sdk/runtime.o"
    xcrun libtool -static -D -o "$sdk/libWaveletCore.a" "$sdk"/*.o
done
xcodebuild -create-xcframework \
    -library "$PWD/iphoneos/libWaveletCore.a" -headers "$base/include" \
    -library "$PWD/iphonesimulator/libWaveletCore.a" -headers "$base/include" \
    -output "$PWD/WaveletCore.xcframework"
# Xcode can enumerate otherwise identical device and simulator slices
# in either order. Preserve every field and sort this unordered collection.
python3 - WaveletCore.xcframework/Info.plist <<'PYTHON'
import plistlib
import sys
from pathlib import Path
p = Path(sys.argv[1])
info = plistlib.loads(p.read_bytes())
slices = info['AvailableLibraries']
ids = [item['LibraryIdentifier'] for item in slices]
if sorted(ids) != ['ios-arm64', 'ios-arm64-simulator']:
    sys.exit('Unexpected XCFramework slices: ' + repr(ids))
slices.sort(key=lambda item: item['LibraryIdentifier'])
p.write_bytes(plistlib.dumps(info, sort_keys=True))
PYTHON
if [[ -e $out || -L $out ]]; then echo "Output exists: $out" >&2; exit 1; fi
mv -n WaveletCore.xcframework "$out"
test ! -e WaveletCore.xcframework
