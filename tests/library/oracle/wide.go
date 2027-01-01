package main

import (
	"math"
	"math/big"
)

func init() { suites["wide"] = func() { walkWide(wideCheck) } }

var wideModulus = new(big.Int).Lsh(big.NewInt(1), 128)
var wideSign = new(big.Int).Lsh(big.NewInt(1), 127)
var wideMin = new(big.Int).Neg(wideSign)

func wideUnsigned(hi, lo uint64) *big.Int {
	top := new(big.Int).Lsh(new(big.Int).SetUint64(hi), 64)
	return top.Add(top, new(big.Int).SetUint64(lo))
}

func wideSigned(v *big.Int) *big.Int {
	x := new(big.Int).Mod(v, wideModulus)
	if x.Cmp(wideSign) >= 0 {
		x.Sub(x, wideModulus)
	}
	return x
}

func wideResidue(op string, result *big.Int, a, x, b, y uint64) {
	n := new(big.Int).Mod(result, wideModulus)
	hi := new(big.Int).Rsh(n, 64).Uint64()
	check(op+"Low", integer(int64(n.Uint64())), integer(int64(x)), integer(int64(y)))
	wideFull(op+"High", integer(int64(hi)), a, x, b, y)
}

func wideFull(op string, expected any, a, x, b, y uint64) {
	check(op, expected, integer(int64(a)), integer(int64(x)), integer(int64(b)), integer(int64(y)))
}

func wideCheck(a, x, b, y uint64) {
	u, v := wideUnsigned(a, x), wideUnsigned(b, y)
	p, q := wideSigned(u), wideSigned(v)
	wideFull("compareUnsigned", u.Cmp(v), a, x, b, y)
	wideFull("compareSigned", p.Cmp(q), a, x, b, y)
	for _, op := range []struct {
		label string
		apply func(*big.Int, *big.Int, *big.Int) *big.Int
	}{{"Add", (*big.Int).Add}, {"Sub", (*big.Int).Sub}, {"Mul", (*big.Int).Mul}} {
		raw := op.apply(new(big.Int), u, v)
		signed := op.apply(new(big.Int), p, q)
		name := map[string]string{"Add": "add", "Sub": "sub", "Mul": "mul"}[op.label]
		wideResidue(name, raw, a, x, b, y)
		wideFull("unsigned"+op.label+"Overflow", raw.Sign() < 0 || raw.Cmp(wideModulus) >= 0, a, x, b, y)
		wideFull("signed"+op.label+"Overflow", signed.Cmp(wideMin) < 0 || signed.Cmp(wideSign) >= 0, a, x, b, y)
	}
}

func walkWide(f func(uint64, uint64, uint64, uint64)) {
	const top = 1 << 63
	const all = math.MaxUint64
	cases := [][2]uint64{
		{0, 0}, {0, 1}, {0, 2}, {0, top - 1}, {0, top}, {0, all}, {1, 0}, {1, 1},
		{1, all}, {top - 1, all}, {top, 0}, {top, 1}, {all, 0}, {all, all - 1}, {all, all},
	}
	for _, u := range cases {
		for _, v := range cases {
			f(u[0], u[1], v[0], v[1])
		}
	}
	for i := 0; i < 256; i++ {
		a, x, b, y := random.Uint64(), random.Uint64(), random.Uint64(), random.Uint64()
		f(a, x, b, y)
		f(0, x, 0, y)
		f(uint64(int64(x)>>63), x, uint64(int64(y)>>63), y)
		f(a, x, 0, y%3)
	}
}
