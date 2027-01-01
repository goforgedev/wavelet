package main

import (
	"path"
	"strings"
	"unicode/utf8"
)

func init() { suites["match"] = matchPaths }
func pattern(p, s string) {
	result, err := path.Match(p, s)
	check("validPattern", err == nil, p)
	check("matches", result, p, s)
	if !strings.Contains(p, "*") || len(s) == utf8.RuneCountInString(s) {
		check("matchesScalars", result, p, s)
	}
}
func matchPaths() {
	patterns := []string{"", "a", "*", "?", "**", "***a***/?", "*?*", "*??", "*???", "*????", "*�", "*[�]", "a*/b", "*/*", "?/*", "[a-z]", "[a-ζ]", "[🐢-🐺]", "[^*]", "[a-]", "[\\-]", "\\*", "[-]", "[]", "[[]", "[\\]]", "[/]", "[^/]", "[^a]", "[z-a]", "\\", "*b\\", "mismatch*[", "**/[a-]*", "\\?*\\*", "*a?*a?", "^a", "a/**/b"}
	for _, p := range patterns {
		for _, s := range []string{"", "/", "a", "a/b", "a//b", "a/c/b", "a/c/d/b", "λ", "ζ", "🐢", "🐴", "é", "a🐢", "🐢🐢", "é🐢a", "�", "[", "]", "-", "*", "?a*", "\\", "aaba"} {
			pattern(p, s)
		}
	}
	atoms := []string{"a", "b", "*", "?", "/", "\\*", "[a-z]", "[🗺🐢]", "[^a]", "[a-z/*]", "[�]", "[\\]]"}
	for i := 0; i < 1024; i++ {
		s := draw("ab🐢𐐀/é�", 8)
		pattern(draw("aa*?ab/[x-^]\\🐢", 9), s)
		var p strings.Builder
		n := random.Intn(7)
		for j := 0; j < n; j++ {
			p.WriteString(atoms[random.Intn(len(atoms))])
		}
		pattern(p.String(), s)
	}
	for _, s := range []string{strings.Repeat("a", 2048), strings.Repeat("🐢", 512)} {
		pattern("*x", s)
		pattern("*🐢", s)
	}
	pattern(strings.Repeat("a", 1024), strings.Repeat("a", 1024))
	pattern(strings.Repeat("*", 2048), "a")
	pattern("["+strings.Repeat("a", 1024)+"-z]", "m")
}
