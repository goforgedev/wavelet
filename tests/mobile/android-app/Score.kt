package dev.goforge.score

import dev.goforge.wavelet.WaveletCore

private fun expectTrap(a: Long, b: Long) {
    try {
        WaveletCore.apply(a, b)
    } catch (_: ArithmeticException) {
        return
    }
    throw IllegalStateException("Expected arithmetic trap")
}

// The Activity and the command-line ART probe exercise the same code.
fun scoreReport(): String {
    check(WaveletCore.apply(-7, 2) == -9L)
    check(WaveletCore.apply(10_000_000_000L, 2) == 30_000_000_002L)
    check(WaveletCore.apply(Long.MIN_VALUE, 0) == Long.MIN_VALUE)
    expectTrap(1, -1)
    expectTrap(Long.MAX_VALUE, 0)
    expectTrap(Long.MIN_VALUE, 1)
    expectTrap(1, Long.MAX_VALUE)
    val value = WaveletCore.apply(13, 3)
    check(value == 42L)
    return "Wavelet score $value"
}

fun main() {
    System.out.println(scoreReport())
}
