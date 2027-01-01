package main

import (
	"math"
	"math/bits"
)

func init() { suites["words"] = wordArithmetic }

func pairWords(a, b, h, c uint64) {
	x, y, hi := integer(int64(a)), integer(int64(b)), integer(int64(h))
	word := func(v uint64) any { return integer(int64(v)) }
	s, carry := bits.Add64(a, b, c)
	d, borrow := bits.Sub64(a, b, c)
	u, l := bits.Mul64(a, b)
	check("Sum64", word(s), x, y, c)
	check("Carry64", carry, x, y, c)
	check("Diff64", word(d), x, y, c)
	check("Borrow64", borrow, x, y, c)
	check("MulHigh64", word(u), x, y)
	check("MulLow64", word(l), x, y)
	if b != 0 {
		q, r := bits.Div64(h%b, a, b)
		check("Quotient64", word(q), word(h%b), x, y)
		check("Rem64", word(r), word(h%b), x, y)
		check("Rem64", word(bits.Rem64(h, a, b)), hi, x, y)
	}
	aa, bb, hh, cc := uint32(a), uint32(b), uint32(h), uint32(c)
	ss, carry32 := bits.Add32(aa, bb, cc)
	dd, borrow32 := bits.Sub32(aa, bb, cc)
	uu, ll := bits.Mul32(aa, bb)
	check("Sum32", ss, x, y, c)
	check("Carry32", carry32, x, y, c)
	check("Diff32", dd, x, y, c)
	check("Borrow32", borrow32, x, y, c)
	check("MulHigh32", uu, x, y)
	check("MulLow32", ll, x, y)
	if bb != 0 {
		q, r := bits.Div32(hh%bb, aa, bb)
		check("Quotient32", q, hh%bb, x, y)
		check("Rem32", r, hh%bb, x, y)
		check("Rem32", bits.Rem32(hh, aa, bb), hi, x, y)
	}
}
func wordArithmetic() {
	values := []uint64{0, 1, 2, 1<<16 - 1, 1 << 16, 1 << 31, 1<<32 - 1, 1 << 32, 1<<32 + 1, math.MaxInt64, 1 << 63, 1<<63 + 1, math.MaxUint64 - 1, math.MaxUint64}
	for _, x := range values {
		for _, y := range values {
			pairWords(x, y, y-1, 0)
			pairWords(x, y, math.MaxUint64, 1)
		}
	}
	for i := 0; i < 192; i++ {
		pairWords(random.Uint64(), random.Uint64(), random.Uint64(), uint64(i%2))
	}
}
