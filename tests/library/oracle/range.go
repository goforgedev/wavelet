package main

import (
	"math"
	"math/big"
)

func init() { suites["range"] = ranges }

// The exact quotient can exceed both the signed length limit and the
// signed range of the endpoints. Avoid any host subtraction in int64.
func rangeCase(first, stop, step int64) {
	a, b, d := big.NewInt(first), big.NewInt(stop), big.NewInt(step)
	delta := new(big.Int).Sub(b, a)
	length := new(big.Int)
	if delta.Sign() == d.Sign() && step != 0 {
		rem := new(big.Int)
		length.QuoRem(delta, d, rem)
		if rem.Sign() != 0 {
			length.Add(length, big.NewInt(1))
		}
	}
	allowed := step != 0 && length.IsInt64()
	args := []any{integer(first), integer(stop), integer(step)}
	check("canRange", allowed, args...)
	if !allowed {
		check("rangeHas", false, args[0], args[1], args[2], 0)
		return
	}
	n := length.Int64()
	check("rangeLength", integer(n), args...)
	for _, i := range []int64{-1, 0, n / 2, n - 1, n} {
		ok := i >= 0 && i < n
		arg := integer(i)
		check("rangeHas", ok, args[0], args[1], args[2], arg)
		if ok {
			value := new(big.Int).Mul(d, big.NewInt(i))
			value.Add(value, a)
			if !value.IsInt64() {
				panic("out of bounds")
			}
			check("rangeAt", integer(value.Int64()), args[0], args[1], args[2], arg)
		}
	}
}

func ranges() {
	endpoints := []int64{math.MinInt64, math.MinInt64 + 1, -1 << 62, -3, -2, -1, 0, 1, 2, 3, 1 << 62, math.MaxInt64 - 1, math.MaxInt64}
	for _, a := range endpoints {
		for _, b := range endpoints {
			for _, s := range endpoints {
				rangeCase(a, b, s)
			}
		}
	}
	for i := 0; i < 512; i++ {
		a, b := int64(random.Uint64()), int64(random.Uint64())
		rangeCase(a, b, int64(random.Uint64()))
		rangeCase(a, b, int64(random.Intn(23)-11))
	}
}
