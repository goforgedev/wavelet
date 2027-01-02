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

These checks run on the host JVM. Android Gradle packaging, dexing,
emulator and device execution, and native UI remain unverified. Use the
scripts above. There is no `wvl build --target android` command yet.
