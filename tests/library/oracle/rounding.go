package main

import (
	"math"
	"math/big"
	"strconv"
)

func init() { suites["rounding"] = rounding }

// Check exact binary64 midpoints independently of strconv.ParseFloat.
// For each normal exponent choose a finite value with a successor.
// The sought midpoint is (2*m+1) times 2^(field-1023-53), where
// m includes the implicit leading bit. Construct it in decimal and
// also test one decimal quantum on either side of the midpoint.
func rounding() {
	for field := 1; field < 2047; field++ {
		fraction := random.Uint64() & ((1 << 52) - 1)
		if fraction == (1<<52)-1 {
			fraction--
		}
		m := uint64(1<<52) + fraction
		n := big.NewInt(int64(2*m + 1))
		shift := field - 1023 - 53
		suffix := ""
		if shift < 0 {
			scale := new(big.Int).Exp(big.NewInt(5), big.NewInt(int64(-shift)), nil)
			n.Mul(n, scale)
			suffix = "e" + strconv.Itoa(shift)
		} else {
			n.Lsh(n, uint(shift))
		}
		for _, side := range []int64{-1, 0, 1} {
			text := new(big.Int).Add(n, big.NewInt(side)).String() + suffix
			bits := uint64(field)<<52 | fraction
			if side > 0 || (side == 0 && m%2 != 0) {
				bits++
			}
			if field%2 == 1 {
				text = "-" + text
				bits |= uint64(1) << 63
			}
			check("parseFloatBits", integer(int64(bits)), text, 47)
		}
	}

	// Every normal power of two and every nonzero finite rounded power
	// of ten. Probe both neighbors because the nearest shortest spelling
	// can change on either side of an exponent transition.
	adjacent := func(bits uint64) {
		floatOutput(bits - 1)
		floatOutput(bits)
		floatOutput(bits + 1)
	}
	for field := uint64(1); field < 2047; field++ {
		adjacent(field << 52)
	}
	for e := -323; e <= 308; e++ {
		value, err := strconv.ParseFloat("1e"+strconv.Itoa(e), 64)
		if err != nil {
			panic(err)
		}
		adjacent(math.Float64bits(value))
	}
}
