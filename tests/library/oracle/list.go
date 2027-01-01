package main

import "strings"

func init() { suites["list"] = lists }

func listInput(s, sep string, n int) {
	x, y := strings.SplitN(s, sep, n), strings.SplitAfterN(s, sep, n)
	if n == 0 {
		x = []string{}
		y = []string{}
	}
	check("splitN", x, s, sep, n)
	check("splitAfterN", y, s, sep, n)
	check("length", len(x), x)
	check("join", strings.Join(x, "⟐"), x, "⟐")
	if n < 0 {
		check("split", strings.Split(s, sep), s, sep)
		check("splitAfter", strings.SplitAfter(s, sep), s, sep)
	}
}

func listFields(s string) {
	check("fields", strings.Fields(s), s)
	values := strings.Split(s, "a")
	set := draw("a🐢 b\t", 2)
	n := random.Intn(4)
	each := func(name string, f func(string) string, args ...any) {
		expected := make([]string, len(values))
		for i, v := range values {
			expected[i] = f(v)
		}
		check(name, expected, append([]any{values}, args...)...)
	}
	each("repeatEach", func(v string) string { return strings.Repeat(v, n) }, n)
	each("replaceEach", func(v string) string { return strings.Replace(v, set, "🐢", n) }, set, "🐢", n)
	each("replaceAllEach", func(v string) string { return strings.ReplaceAll(v, set, "界") }, set, "界")
	each("trimEach", func(v string) string { return strings.Trim(v, set) }, set)
	each("trimLeftEach", func(v string) string { return strings.TrimLeft(v, set) }, set)
	each("trimRightEach", func(v string) string { return strings.TrimRight(v, set) }, set)
	each("trimPrefixEach", func(v string) string { return strings.TrimPrefix(v, set) }, set)
	each("trimSuffixEach", func(v string) string { return strings.TrimSuffix(v, set) }, set)
	each("trimSpaceEach", strings.TrimSpace)
}
func lists() { splitCases(listInput, listFields) }
