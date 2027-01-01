package main

import "strings"

func init() { suites["replace"] = replace }
func replacement(s, t, v string) {
	check("count", strings.Count(s, t), s, t)
	check("replaceAll", strings.ReplaceAll(s, t, v), s, t, v)
	for _, n := range []int{-2, -1, 0, 1, 2, 3, 5, 16, 999} {
		check("replace", strings.Replace(s, t, v, n), s, t, v, n)
	}
}
func replace() {
	for _, s := range []string{"", "banana", "aaaaa", "📕📘📗", "a🐢λ🐢", "\u2028\x00"} {
		for _, t := range []string{"", "a", "aa", "ana", "🐢", "\x00", "\u2028", "📗"} {
			replacement(s, t, "|"+t)
		}
	}
	for i := 0; i < 512; i++ {
		const symbols = "aaaaabb🐢界\x00"
		s, t, v := draw(symbols, 30), draw(symbols, 4), draw(symbols, 4)
		replacement(s, t, v)
		n := random.Intn(12)
		check("repeat", strings.Repeat(s, n), s, n)
	}
}
