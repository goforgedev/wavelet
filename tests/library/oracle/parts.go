package main

import (
	"strings"
	"unicode"
	"unicode/utf8"
)

func init() { suites["parts"] = parts }

func splitInput(s, sep string, n int) {
	parts := strings.SplitN(s, sep, n)
	kept := strings.SplitAfterN(s, sep, n)
	check("splitCount", len(parts), s, sep, n)
	start := 0
	for i := -1; i <= len(parts); i++ {
		a, b := "missing", "missing"
		pos := -1
		if i >= 0 && i < len(parts) {
			a, b = parts[i], kept[i]
			pos = start
			start += utf8.RuneCountInString(b)
		}
		if n < 0 {
			check("splitStart", pos, s, sep, i)
		}
		check("splitAt", a, s, sep, n, i, "missing")
		check("splitAfterAt", b, s, sep, n, i, "missing")
	}
}

func fieldsInput(s string) {
	values := strings.Fields(s)
	starts := []int{}
	prev := true
	for i, r := range []rune(s) {
		isSpace := unicode.IsSpace(r)
		if prev && !isSpace {
			starts = append(starts, i)
		}
		prev = isSpace
	}
	check("fieldCount", len(values), s)
	for i := -1; i <= len(values); i++ {
		value := "missing"
		start := -1
		if i >= 0 && i < len(values) {
			value = values[i]
			start = starts[i]
		}
		check("fieldStart", start, s, i)
		check("fieldAt", value, s, i, "missing")
	}
}

func splitCases(run func(string, string, int), fields func(string)) {
	for _, s := range []string{"", "🐢", "a,b,,", "a", "aaa", "aaaa", "baaaab", "a🐢a🐢🐢", "", "\t你好\u0085a\u2002\u200b \n"} {
		fields(s)
		for _, sep := range []string{"", ",", "a", "aa", "🐢", "a🐢"} {
			for _, n := range []int{-1, 0, 1, 2, 3, 8} {
				run(s, sep, n)
			}
		}
	}
	for i := 0; i < 192; i++ {
		s := draw("🗺🐢界aabb\t \r\u00a0\u2001\u200b\u3000", 18)
		fields(s)
		run(s, draw("aa🐢 \u2001", 3), random.Intn(9)-2)
	}
}
func parts() { splitCases(splitInput, fieldsInput) }
