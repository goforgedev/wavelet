package main

import (
	"errors"
	"math"
	"math/big"
	"strconv"
	"strings"
	"unicode/utf8"
)

func init() { suites["float"] = floats }

func floatInput(s string) {
	value, err := strconv.ParseFloat(s, 64)
	status := 0
	switch {
	case utf8.RuneCountInString(s) > 1024:
		status = 3
	case errors.Is(err, strconv.ErrRange):
		status = 2
	case err != nil:
		status = 1
	}
	expected := int64(47)
	if status == 0 {
		expected = int64(math.Float64bits(value))
	}
	check("parseFloatBits", integer(expected), s, 47)
	check("floatStatus", status, s)
	check("validFloat", status == 0, s)
}

func midpoint(k int64, shift int64) {
	// The exact value k * 2^-shift, and the decimal immediately on each
	// side at a resolution eight powers of ten finer.
	n := new(big.Int).Exp(big.NewInt(5), big.NewInt(shift), nil)
	n.Mul(n, big.NewInt(k))
	n.Mul(n, big.NewInt(100000000))
	for _, d := range []int64{-1, 0, 1} {
		value := new(big.Int).Add(n, big.NewInt(d)).String() + "e-" + strconv.FormatInt(shift+8, 10)
		floatInput(value)
		floatInput("-" + value)
	}
}

func floatOutput(x uint64) {
	check("formatFloatBits", strconv.FormatFloat(math.Float64frombits(x), 'g', -1, 64), integer(int64(x)))
}

func roundTripBits(x uint64) {
	floatOutput(x)
	// Demand the original exact bits from both shortest spellings, with
	// no detour through a JS Number or through strconv.ParseFloat.
	value := math.Float64frombits(x)
	for _, format := range []byte{'x', 'g'} {
		s := strconv.FormatFloat(value, format, -1, 64)
		check("parseFloatBits", integer(int64(x)), s, 47)
	}
}

func floats() {
	for _, bits := range []uint64{0, 1, 1<<52 - 1, 1 << 52, 0x7fefffffffffffff, 0x7ff0000000000000, 0x7ff0000000000001, 0x7fffffffffffffff} {
		floatOutput(bits)
		floatOutput(bits | 1<<63)
	}
	// Crossing a decimal power can change both the exponent and notation.
	for _, e := range []int{-323, -308, -101, -99, -20, -10, -6, -5, -4, -3, -1, 0, 1, 4, 5, 6, 7, 10, 23, 100, 301, 308} {
		value, err := strconv.ParseFloat("1e"+strconv.Itoa(e), 64)
		if err != nil {
			panic(err)
		}
		x := math.Float64bits(value)
		floatOutput(x - 1)
		floatOutput(x)
		floatOutput(x + 1)
	}
	// At exact powers of two above the smallest normal the lower
	// rounding boundary is closer than the upper one.
	for exponent := uint64(2); exponent < 2047; exponent += 31 {
		floatOutput(exponent << 52)
	}
	// All finite biased exponents with a changing sign and significand,
	// plus every isolated subnormal bit.
	for exponent := uint64(0); exponent < 2047; exponent++ {
		mantissa := random.Uint64() & ((1 << 52) - 1)
		roundTripBits((exponent&1)<<63 | exponent<<52 | mantissa)
	}
	for bit := uint(0); bit < 52; bit++ {
		roundTripBits(1 << bit)
	}
	for _, e := range []int{-340, -309, -300, -200, -100, -1, 1, 100, 200, 300, 308} {
		floatInput("1." + strings.Repeat("5", 995) + "e" + strconv.Itoa(e))
	}
	for _, s := range []string{"1.00000000000000011102230246251565404236316680908203125", "1.00000000000000033306690738754696212708950042724609375"} {
		floatInput(s + strings.Repeat("0", 960) + "1")
		floatInput(s + strings.Repeat("0", 961))
	}

	for _, s := range []string{
		"", ".", "+.", "1.2.3", "-", "+", " 0", "0 ", "00", "-0", "-0.00000", "1.e2", ".5E+04", "1_2.3_4e-5_6", "1__0", "1_.2", "._1", "0.5_", "1e_0", "-.e-3", "5e+", "1.e2.3",
		"Nan", "-NaN", "+nan", "nAN", "INf", "Infinity", "-inf", "+infinity", "infinite", "∞", "1e-309", "-1e-999999", "0e999999", "1e999999", "-0e99999", "1e99999a",
		"0x", "0xff", "0x.p0", "0X_1.P0", "0x1.2p-0", "-0xa_2.8f_ffp+1_2", "0x_.1p0", "0x1p_0", "0x1p0_", "0x0P-9999999999999", "0x1.8e+3", "0x0.0p0",
		"0x1p-1075", "0x1.00000000000008p-1075", "0x1p-1074", "0x1p-1022", "0x1p1024", "0x1.fffffffffffff7p1023", "0x1.fffffffffffff8p1023",
		"1.7976931348623157e308", "1.7976931348623158e308", "1.7976931348623159e308", "2.2250738585072014e-308", "4.9406564584124654e-324",
		"9007199254740993", "9007199254740995", "-9007199254740993", "0.1", "1e23", "-1e23", "٠", "😁",
		strings.Repeat("0", 1023) + "1", strings.Repeat("0", 1024) + "1", "1." + strings.Repeat("3", 1018) + "e308", "0." + strings.Repeat("0", 1017) + "1e999",
		"0x1." + strings.Repeat("0", 13) + "8" + strings.Repeat("0", 980) + "1p0",
	} {
		floatInput(s)
	}
	for _, k := range []int64{1, 3, 5, 1<<53 - 1, 1<<53 + 1, 1<<53 + 3} {
		midpoint(k, 1075)
		midpoint(k, 53)
	}
	for i := 0; i < 128; i++ {
		x := math.Float64frombits(random.Uint64())
		floatInput(strconv.FormatFloat(x, 'x', -1, 64))
		floatInput(strconv.FormatFloat(x, 'g', -1, 64))
		floatInput(draw("1234567890", 32) + "e" + strconv.Itoa(random.Intn(700)-370))
		floatInput(draw("1230.Ee_Xp+-", 12))
	}
}
