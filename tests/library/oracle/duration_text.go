package main

import (
	"fmt"
	"math"
	"strings"
	"time"
)

func init() { suites["duration_text"] = durationTextCases }

func parseTimer(s string, valid bool) {
	d, err := time.ParseDuration(s)
	if (err == nil) != valid {
		panic(fmt.Sprintf("corner case %q returned %v %v", s, d, err))
	}
	check("validExact", valid, s)
	ms := int64(-1)
	if !valid {
		d = 37
	} else if d > 0 && d%time.Millisecond == 0 && d.Milliseconds() <= math.MaxInt32 {
		ms = d.Milliseconds()
	}
	check("parseExact", integer(int64(d)), s, 37)
	check("timeoutMs", integer(ms), s)
}

func durationLiteral(ns int64) {
	s := time.Duration(ns).String()
	check("durationText", s, integer(ns))
	parseTimer(s, true)
}

func durationTextCases() {
	for _, n := range []int64{math.MinInt64, math.MinInt64 + 1, -1000, -1, 0, 1, math.MaxInt64 - 1, math.MaxInt64} {
		durationLiteral(n)
	}
	for _, unit := range []int64{1000, 1000000, 1000000000, 60000000000, 3600000000000} {
		for _, k := range []int64{1, 9, 10, 11, 31, 60, 99, 100, 999} {
			for _, delta := range []int64{-1, 0, 1, 9, 10, 99, 100} {
				durationLiteral(unit*k + delta)
				durationLiteral(-unit*k - delta)
			}
		}
	}
	for i := 0; i < 384; i++ {
		durationLiteral(int64(random.Uint64()))
	}
	for _, s := range []string{
		"0", "+0", "-0", "-.5s", "+1.s", "0.s", "1h2h", "1m.25s", "1m60s", "1us1µs1μs",
		"1µs2μs3us", "-1.00000000001h", ".0000000001m", "9999999999ns", "000000.1ms",
		"2147483647ms", "2147483648ms", "9223372036854775807ns", "-9223372036854775808ns",
		"-9223372036854775807ns1ns", strings.Repeat("0s", 64), strings.Repeat("0", 126) + "1s",
	} {
		parseTimer(s, true)
	}
	for _, s := range []string{
		"", ".", "-", "+", "00", "-00", ".s", "s", "1", "4h1", "23.2", "2H", "1d", "0x1s", "1_000s",
		"1e3ms", "0 s", " 1s", "1s ", "1s+1s", "1h-30m", "1.2.3s", "1m\000", "1.🐢", "½s",
		"2562048h", "9223372036854775808ns", "-9223372036854775809ns", "-9223372036854775808ns1ns",
		"9223372036854775807ns1ns", "-9223372036.854775809s", strings.Repeat("9", 127) + "s",
	} {
		parseTimer(s, false)
	}
	for _, s := range []string{
		".1ns", "1.0000us", "1.1111111ms", "-1.9999999999s", ".00000000001m", ".000000000001h",
		strings.Repeat("0s", 65),
	} {
		if _, err := time.ParseDuration(s); err != nil {
			panic(err)
		}
		// These spellings are outside the Wavelet exact and bounded profile.
		check("validExact", false, s)
		check("parseExact", 37, s, 37)
		check("timeoutMs", -1, s)
	}
	for _, u := range []struct {
		label  string
		places int
	}{
		{"ns", 0}, {"us", 3}, {"µs", 3}, {"μs", 3}, {"ms", 6}, {"s", 9}, {"m", 10}, {"h", 11},
	} {
		for width := 0; width <= u.places; width++ {
			for i := 0; i < 4; i++ {
				s := fmt.Sprintf("%d.", random.Intn(1000))
				for range width {
					s += fmt.Sprint(random.Intn(10))
				}
				parseTimer(s+u.label, true)
				parseTimer("-"+s+u.label, true)
			}
		}
	}
}
