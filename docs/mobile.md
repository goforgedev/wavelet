# Calling a Wavelet library from Swift on iOS

This development tool builds a static ARM64 XCFramework for iOS and
iOS Simulator. The [sample](../tests/mobile/score.rs.wvl) exports a
pure `apply(Int, Int) -> Int` function. Swift can call it repeatedly
without Node or a Wavelet compiler on the phone.

## Build and import

Run these commands at the source root on Apple Silicon with Xcode,
both iOS SDKs, Node 26 and an installed or bootstrapped Wavelet CLI.
The test used Xcode 26.6, the iOS 26.5 SDK and Swift 6.3.3 with a
deployment target of iOS 16.0. Use the same compiler path for the two steps.

```sh
export WVL="$(command -v wvl)"
out=$(mktemp -d)
bash tools/mobile/compile.sh "$WVL" "$out/AppleLibrary.cjs"
bash tools/mobile/ios.sh "$out/AppleLibrary.cjs" \
  tests/mobile/score.rs.wvl "$out/WaveletCore.xcframework"
```

Reuse the compiled builder for another module. Choose a new destination.
The packaging command formats the source, checks its declarations and
passes a private copy to the builder with a single reader grant.

Add `WaveletCore.xcframework` to the Swift target's linked libraries.
The static library does not require embedding. The module map imports
the [C interface](../tools/mobile/include/WaveletCore.h) as Swift.

```swift
import WaveletCore

let answer = wavelet_apply(13, 3)
precondition(answer.status == 0 && answer.value == 42)
```

Both inputs and the value are signed 64-bit integers. Use the value
only when status is zero. Status 1 denotes a precondition failure,
2 a postcondition failure, 3 checked arithmetic failure and 4 an
invalid Unicode scalar. Treat any other nonzero status as a failure.

## Check the library

```sh
bash tests/mobile/check.sh "$WVL"
```

Install the iOS Simulator runtime first. Set `WVL_SIM_DEVICE` to an
installed device type if needed. The default is `iPhone 17`. The script
compares two builds, creates a temporary simulator, boots it, runs a
[Swift program](../tests/mobile/main.swift) and deletes that simulator. It checks a helper call, both branches,
precondition and overflow errors, recovery and a range of inputs.
It also links the program for iPhone hardware. A device run still
requires separate testing. No signing identity or account is configured.

## Install and exercise a SwiftUI app

From the source root, run the following on Apple Silicon with an installed
iOS simulator runtime. The gate uses a new simulator and removes it on exit.
It disables signing and parallel simulator clones.

```sh
bash tests/mobile/ios/check.sh "$WVL"
```

The [app](../tests/mobile/ios/Score.swift) is a SwiftUI host. Swift owns
the fields, buttons, integer parsing, status messages and saved result.
Wavelet owns the score calculation, its precondition and checked arithmetic.
The [Xcode project](../tests/mobile/ios/Score.xcodeproj) links the freshly
generated XCFramework. The app runs without Node. The gate checks for both
the C entry point and the compiled implementation in the installed binary.

The [UI test](../tests/mobile/ios/ScoreTests.swift) taps Calculate and
enters numbers through the simulator keyboard. It checks the default score
of 42, missing input, a negative adjustment and signed overflow. After those
errors, scoring −7 with adjustment 2 produces −9. The test terminates the
app, launches it again, reads the restored −9 and makes another call.
A separate negative control changed the multiplier in a temporary copy
of the Wavelet module from 3 to 4. Rebuilding that library and running
the same UI test failed on the first calculation with 55 instead of 42.

## Implementation and remaining limits

The [Wavelet builder](../tools/mobile/library.rs.wvl) calls BuildGraph,
Interfaces and BuildDriver. It checks the exported type before erasure,
selects the reachable procedure graph and uses the compiler's native
ARM64 code and relocations. It skips the executable launcher at the
first procedure label. Xcode assembles the original instructions for
each platform and packages both slices with a [C bridge](../tools/mobile/bridge.c).
The bridge catches synchronous Wavelet traps inside the C call, before
control returns to Swift. It cannot recover from arbitrary native faults.

The current scope is one `.rs.wvl` module per library, one fixed export,
pure scalar code and a single copy of the static library per binary.
The tool rejects private entries, incompatible signatures and effects.
There is no `wvl build --target ios` entry yet. Strings, owned resources,
callbacks, cancellation, Wavelet-authored native UI and physical device
qualification remain open.
