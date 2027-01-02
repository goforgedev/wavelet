#!/usr/bin/env bash
# Build from Wavelet source. Run only on a simulator created for this test.
set -euo pipefail
wvl=$(command -v "${1:?pass the Wavelet compiler path}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
device=''
cleanup() {
    if [[ -n $device ]]; then
        xcrun simctl shutdown "$device" || true
        xcrun simctl delete "$device"
    fi
    rm -rf "$work"
}
trap cleanup EXIT
export WVL="$wvl" WVL_STDLIB="$PWD/stdlib" WVL_REFERENCE="$work/off"
cp tests/mobile/score.rs.wvl "$work/"
cp -R tests/mobile/ios/Score* "$work/"
device=$(xcrun simctl create "WaveletScore-$$" "${WVL_SIM_DEVICE:-iPhone 17}")
xcrun simctl boot "$device"
bash tools/mobile/compile.sh "$wvl" "$work/AppleLibrary.cjs"
bash tools/mobile/ios.sh "$work/AppleLibrary.cjs" "$work/score.rs.wvl" \
    "$work/WaveletCore.xcframework"
cd "$work"
xcrun simctl bootstatus "$device" >boot.log
xcodebuild test -project Score.xcodeproj -scheme Score \
    -destination "platform=iOS Simulator,id=$device" \
    -parallel-testing-enabled NO -derivedDataPath "$work/build" \
    -only-testing:ScoreTests -skipPackageUpdates CODE_SIGNING_ALLOWED=NO \
    >test.log 2>&1 || { tail -80 test.log >&2; exit 1; }
grep -F 'Executed 1 test, with 0 failures' test.log | tail -1
app=$(xcrun simctl get_app_container "$device" dev.goforge.wavelet.score app)
xcrun nm -arch arm64 "$app/Score" >symbols
grep -E ' T _wavelet_apply$' symbols
grep -E ' [Tt] _wavelet_apply_impl$' symbols
echo 'Installed SwiftUI app passed Wavelet calculation and relaunch checks'
