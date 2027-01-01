package main

import (
	"math"
	"math/bits"
)

func init() { suites["bits"] = wordBits }
func wordBitInput(x, k int64) {
	a, b, c, d := uint8(x), uint16(x), uint32(x), uint64(x)
	value, amount := integer(x), integer(k)
	check("LeadingZeros8", bits.LeadingZeros8(a), value)
	check("LeadingZeros16", bits.LeadingZeros16(b), value)
	check("LeadingZeros32", bits.LeadingZeros32(c), value)
	check("LeadingZeros64", bits.LeadingZeros64(d), value)
	check("TrailingZeros8", bits.TrailingZeros8(a), value)
	check("TrailingZeros16", bits.TrailingZeros16(b), value)
	check("TrailingZeros32", bits.TrailingZeros32(c), value)
	check("TrailingZeros64", bits.TrailingZeros64(d), value)
	check("Len8", bits.Len8(a), value)
	check("Len16", bits.Len16(b), value)
	check("Len32", bits.Len32(c), value)
	check("Len64", bits.Len64(d), value)
	check("OnesCount8", bits.OnesCount8(a), value)
	check("OnesCount16", bits.OnesCount16(b), value)
	check("OnesCount32", bits.OnesCount32(c), value)
	check("OnesCount64", bits.OnesCount64(d), value)
	check("Reverse8", bits.Reverse8(a), value)
	check("Reverse16", bits.Reverse16(b), value)
	check("Reverse32", bits.Reverse32(c), value)
	check("Reverse64", integer(int64(bits.Reverse64(d))), value)
	check("ReverseBytes16", bits.ReverseBytes16(b), value)
	check("ReverseBytes32", bits.ReverseBytes32(c), value)
	check("ReverseBytes64", integer(int64(bits.ReverseBytes64(d))), value)
	check("RotateLeft8", bits.RotateLeft8(a, int(k)), value, amount)
	check("RotateLeft16", bits.RotateLeft16(b, int(k)), value, amount)
	check("RotateLeft32", bits.RotateLeft32(c, int(k)), value, amount)
	check("RotateLeft64", integer(int64(bits.RotateLeft64(d, int(k)))), value, amount)
}
func wordBits() {
	for _, x := range []int64{math.MinInt64, math.MinInt64 + 1, math.MaxInt64, -1, 0, 1, 255, -257, -65536, 1 << 31, 1 << 32, -1 << 32, 1 << 62} {
		for _, k := range []int64{math.MinInt64, math.MaxInt64, -65, -64, -63, -33, -17, -8, -1, 0, 1, 7, 8, 15, 16, 31, 32, 63, 64, 65} {
			wordBitInput(x, k)
		}
	}
	for i := int64(0); i < 256; i++ {
		wordBitInput(i, i-128)
	}
	for i := 0; i < 256; i++ {
		wordBitInput(int64(random.Uint64()), int64(random.Uint64()))
	}
}
