package main

import (
	"math"
	"math/big"
	"strconv"
	"strings"
)

func init() { suites["strconv"] = conversions }

// Use decimal strings for domains larger than a JavaScript Number.
func integer(v int64) any {
	return map[string]string{"integer": strconv.FormatInt(v, 10)}
}

func attempt(s string, b, width int) {
	const fallback = 47
	signed, err := strconv.ParseInt(s, b, width)
	// Go 1.26.5 parses even "-2" at width 1 as (-1, nil).
	// Use its wide parser and the signed range for this edge case.
	if width == 1 && strings.HasPrefix(s, "-") {
		signed, err = strconv.ParseInt(s, b, 64)
		if err == nil && signed < -1 {
			err = strconv.ErrRange
		}
	}
	check("validInt", err == nil, s, b, width)
	if err != nil {
		signed = fallback
	}
	check("parseInt", integer(signed), s, b, width, fallback)
	unsigned, err := strconv.ParseUint(s, b, width)
	check("validUint", err == nil, s, b, width)
	if err != nil {
		unsigned = fallback
	}
	check("parseUint", integer(int64(unsigned)), s, b, width, fallback)
}

func conversions() {
	for _, b := range []bool{false, true} {
		check("formatBool", strconv.FormatBool(b), b)
		for _, s := range []string{"0", "1", "T", "t", "True", "true", "TRUE", "f", "F", "False", "false", "FALSE", "true ", "tRUE", "on", "01", "２", ""} {
			flag, e := strconv.ParseBool(s)
			check("validBool", e == nil, s)
			if e != nil {
				flag = b
			}
			check("parseBool", flag, s, b)
		}
	}
	samples := []string{"", "+", "-", "+1", "-0", "0", "1", "08", "0o", "0b", "0X", "0x_fF", "0x__ff", "0_xf", "0x1_", "0b_0101", "0o_1", "00_1", "0_1", "1__2", "+_1", "_1", "0z", "-0x8000000000000000", "-9223372036854775809", "1.0", "100 ", " 0", "\x00", "１２３", "²", "🐢", strings.Repeat("0", 1024) + "1"}
	for _, s := range samples {
		for _, b := range []int{-1, 0, 1, 2, 8, 10, 16, 36, 37} {
			attempt(s, b, 64)
		}
		value, e := strconv.Atoi(s)
		if e != nil {
			value = 47
		}
		check("atoi", integer(int64(value)), s, 47)
	}
	for w := -1; w <= 65; w++ {
		for _, s := range []string{"0", "-1", "1", "18446744073709551615"} {
			attempt(s, 10, w)
		}
		if w <= 0 || w > 64 {
			continue
		}
		high := uint64(1) << uint(w-1)
		overflow := new(big.Int).Lsh(big.NewInt(1), uint(w))
		for b := 2; b <= 36; b++ {
			attempt(overflow.Text(b), b, w)
			for _, n := range []uint64{high - 1, high, high + 1, high + high - 1} {
				digits := strconv.FormatUint(n, b)
				attempt(digits, b, w)
				attempt("-"+digits, b, w)
			}
		}
	}
	for b := 2; b <= 36; b++ {
		values := []int64{math.MinInt64, math.MaxInt64, -1, 0, 1}
		for i := 0; i < 12; i++ {
			values = append(values, int64(random.Uint64()))
		}
		for _, n := range values {
			x, y := strconv.FormatInt(n, b), strconv.FormatUint(uint64(n), b)
			check("formatInt", x, integer(n), b)
			check("formatUint", y, integer(n), b)
			attempt(x, b, 64)
			attempt(y, b, 0)
			check("itoa", strconv.Itoa(int(n)), integer(n))
		}
		attempt(strconv.FormatUint(math.MaxUint64, b)+"0", b, 64)
	}
}
