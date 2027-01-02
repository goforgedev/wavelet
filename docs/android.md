# Calling a Wavelet library from Kotlin

This development tool packages the [score example](../tests/mobile/score.rs.wvl)
as an [Android library archive](https://developer.android.com/studio/projects/android-library#aar-contents).
The AAR contains a manifest and a `classes.jar`. The Kotlin caller needs
neither a Wavelet compiler nor Node at runtime.

## Build the archive

Use this source checkout, Node 26, a matching Wavelet compiler, Python 3
and a JDK with `javac` and `jar --date`. The host test used JDK 25 and
Kotlin 2.4.10. Start at the repository root.

```sh
export WVL="$(command -v wvl)"
out=$(mktemp -d)
bash tools/mobile/android-compile.sh "$WVL" "$out/AndroidLibrary.cjs"
bash tools/mobile/android.sh "$out/AndroidLibrary.cjs" \
  tests/mobile/score.rs.wvl "$out/WaveletCore.aar"
```

Reuse the builder for another formatted Rust-style Wavelet module with
one exported, pure `apply(Int, Int) -> Int` entry. The packager runs the
formatter before building, stages the output on the destination volume
and refuses to overwrite an existing file.

[MobileEntry](../tools/mobile/entry.rs.wvl) checks the declaration
before erasure and selects its reachable procedures. The
[Android emitter](../tools/mobile/android.rs.wvl) uses the existing
JVM backend and checked arithmetic helpers. The class exposes one
public static method. Both parameters and the return value are signed
64-bit integers. Contract violations and overflow throw
`ArithmeticException`. A later call can still succeed.

## Kotlin caller

Copy the AAR to the app module's `libs/` directory. In its
`build.gradle.kts`, add `implementation(files("libs/WaveletCore.aar"))`
inside `dependencies`. Use Java 11 bytecode support and Android API 24
or later for the [checked arithmetic helpers](https://developer.android.com/reference/java/lang/Math#addExact(long,%20long)).
The example class name is fixed, so include one generated library per app.

```kotlin
import dev.goforge.wavelet.WaveletCore

fun score(value: Long, adjustment: Long): Long =
    WaveletCore.apply(value, adjustment)
```

The example returns 42 for `score(13, 3)` and rejects `score(1, -1)`.

## Check the host JVM

```sh
bash tests/mobile/android.sh "$WVL"
```

The test builds the AAR twice, compares the bytes and checks its public
surface. It compiles a [Kotlin client](../tests/mobile/android.kt) against
the extracted JAR, exercises both branches, a helper, 64-bit values,
three overflow cases, a precondition and recovery. The same client then
links against an independently generated replacement implementation.
Private entries, wrong arity, effects, wrong return types and an ill-typed
body must all fail before packaging.

## Verify the library inside a test APK

The [Kotlin Activity](../tests/mobile/android-app/MainActivity.kt) displays
the result in a native TextView. Its
[score function](../tests/mobile/android-app/Score.kt)
checks signed 64-bit values, preconditions, checked arithmetic and recovery
through the generated Wavelet class. It also has a command-line entry point
so the build can exercise the same logic on the host JVM.

Use an existing Android SDK with platform 36 and Build Tools 36.0.0.
The tested combination was Kotlin 2.4.10, JDK 25 and D8 8.10.9-dev.
The build selects Kotlin language level 2.2 because the installed D8
rejects newer metadata when warnings are treated as errors. The script uses
local SDK commands and needs no Gradle dependencies or network access.

```sh
export ANDROID_HOME=/path/to/android-sdk
out=$(mktemp -d)
bash tests/mobile/android-app/build.sh "$(command -v wvl)" "$out/score.apk"
```

The [build](../tests/mobile/android-app/build.sh) packages a fresh AAR,
compiles the Activity against its classes and the Android platform, and
runs the score function on the JVM. D8 emits Android bytecode for API 24.
The script checks the DEX checksum, class definitions, method calls and
checked multiplication. D8 can emit a call to a missing library, so a
second build deliberately omits the AAR. The same inspection must reject it.

The script uses AAPT2 to link the application manifest, then aligns and
signs the APK using a temporary local test key. It verifies the signature,
alignment, launcher, SDK levels, absence of requested permissions and
packaged DEX contents. The key is discarded. Each APK is for a clean test
installation and cannot update an APK signed with a previous test key.

### Optional device check

On a dedicated API 24 or newer test device or emulator, select its serial
from `adb devices`. These commands install the test APK and start the Activity.

```sh
adb -s "$SERIAL" install "$out/score.apk"
adb -s "$SERIAL" shell am start -W -n dev.goforge.score/.MainActivity
```

Expect the screen to show `Wavelet score 42`. The build script stops at
APK verification. Actual ART execution, Activity startup, emulator and
physical device runs remain unverified. The Activity uses Kotlin UI.
Wavelet-authored UI, broader signatures and `wvl build --target android`
remain open.
