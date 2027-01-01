package main

import (
	"encoding/json"
	"math"
	"strings"
)

func init() { suites["json_marshal"] = marshalCases }

func exactEncoding(probe string, value any, args ...any) {
	data, err := json.Marshal(value)
	if err != nil {
		panic(err)
	}
	check(probe, string(data), append(args, len(data))...)
	check(probe, "rejected", append(args, len(data)-1)...)
}

func marshalCases() {
	for _, n := range []int64{math.MinInt64, -2147483648, -1, 0, 1, 2147483647, math.MaxInt64} {
		exactEncoding("signed", n, integer(n))
	}
	for _, s := range []string{"0", "-0", "-0.00E+42", "1.23e-004", "1E309", "12345678901234567890.111000", "", " ", " 1", "1 ", "1\n", "-", "--1", "2,3", "null", "NaN", "1.", "+.0", ".5", "123e", "01", "-00", "1e-1E2", "{}", "[]", "1]", "1\u0000", "1#", "-1.2e" + strings.Repeat("9", 128)} {
		_, err := json.Marshal(json.Number(s))
		if err != nil || s == "" {
			// json.Number's zero value is special in Go. The strict
			// literal constructor never treats empty input as zero.
			check("literal", "rejected", s, 4000)
			check("triplet", "rejected", "v", "tag", s, 4000)
		} else {
			exactEncoding("literal", json.Number(s), s)
			for _, tag := range []string{"<script>", "🐢", "\u0000", "\n\u2029", "\\u0008"} {
				value := map[string]any{"v": map[string]any{}, "tag": []any{nil, tag, json.Number(s)}, "list": []any{}}
				exactEncoding("triplet", value, "v", tag, s)
			}
		}
	}
	keys := []string{"", "__proto__", "constructor", "toString", "<", "A", "&", ">", "_", "\"", "/", "\\", "\x00", "\x01", "\n", "e\u0301", "é", "文", "\ue000", "🐢", "\u2028", "\u2029", "\uffff", "\U0010ffff", "\\u0008"}
	for _, a := range keys {
		exactEncoding("showText", a, a)
		for _, b := range keys {
			if a == b {
				check("pair", "rejected", a, b, 1024)
			} else {
				exactEncoding("pair", map[string]bool{a: false, b: true}, a, b)
			}
		}
	}
	for r := rune(0); r < 256; r++ {
		s := "</script>" + string(r) + "\u2028🐢"
		exactEncoding("showText", s, s)
	}
	for _, n := range []int{0, 1, 2, 3, 32, 62, 63, 64} {
		var v any
		for k := n; k > 0; k-- {
			if k%2 == 0 {
				v = []any{v}
			} else {
				v = map[string]any{"a": v}
			}
		}
		exactEncoding("nested", v, n)
	}
	check("nested", "rejected", 65, 1024)
	xs := make([]bool, 4096)
	for i := range xs {
		xs[i] = true
	}
	exactEncoding("many", xs, len(xs))
	check("many", "rejected", 4097, 32768)
}
