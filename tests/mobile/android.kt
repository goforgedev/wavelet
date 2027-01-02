import dev.goforge.wavelet.WaveletCore

private fun mustFail(a: Long, b: Long) {
    try {
        WaveletCore.apply(a, b)
        error("Unexpected success for ($a, $b)")
    } catch (_: ArithmeticException) {
        // The JVM backend uses this exception for traps and checked overflow.
    }
}

fun main(args: Array<String>) {
    if (args.singleOrNull() == "replace") {
        check(WaveletCore.apply(13, 3) == 10L)
        check(WaveletCore.apply(10_000_000_000L, 1L) == 9_999_999_999L)
        println("Wavelet Kotlin replacement passed")
        return
    }

    check(WaveletCore.apply(13, 3) == 42L)
    check(WaveletCore.apply(-7, 2) == -9L)
    check(WaveletCore.apply(10_000_000_000L, 2) == 30_000_000_002L)
    check(WaveletCore.apply(Long.MIN_VALUE, 0) == Long.MIN_VALUE)
    mustFail(1, -1)
    mustFail(Long.MAX_VALUE, 0)
    mustFail(Long.MIN_VALUE, 1)
    mustFail(1, Long.MAX_VALUE)

    // The same caller and library must still work after a trap.
    for (i in -100L..100L) {
        val expected = if (i < 0) i - 7 else 3 * i + 7
        check(WaveletCore.apply(i, 7) == expected)
    }
    println("Wavelet Kotlin score passed")
}
