#!/usr/bin/env bash
# Link the same Swift source with both library slices. Execute the simulator
# binary without creating an app project or touching signing identities.
set -euo pipefail
lib=${1:?pass the WaveletCore.xcframework path}
client=$(dirname "$0")/main.swift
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
for sdk in iphoneos iphonesimulator; do
    target=arm64-apple-ios16.0
    slice="$lib/ios-arm64"
    if [[ $sdk == iphonesimulator ]]; then
        target=$target-simulator
        slice=$slice-simulator
    fi
    xcrun --sdk "$sdk" swiftc -sdk "$(xcrun --sdk "$sdk" --show-sdk-path)" \
        -target "$target" -I "$slice/Headers" -L "$slice" -lWaveletCore \
        "$client" -o "$work/$sdk"
    xcrun vtool -show-build "$work/$sdk" | grep 'platform'
done
device=$(xcrun simctl create "WaveletProbe-$$" "${WVL_SIM_DEVICE:-iPhone 17}")
xcrun simctl bootstatus "$device" -b
xcrun simctl spawn "$device" "$work/iphonesimulator" |
    grep -Fx 'Wavelet Swift score passed'
