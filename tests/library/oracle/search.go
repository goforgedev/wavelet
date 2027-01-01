package main

import (
	"strings"
	"unicode/utf8"
)

func init() { suites["search"] = search }

func searchPair(s, t string) {
	scalar := func(i int) int {
		if i < 0 {
			return -1
		}
		return utf8.RuneCountInString(s[:i])
	}
	check("index", scalar(strings.Index(s, t)), s, t)
	check("lastIndex", scalar(strings.LastIndex(s, t)), s, t)
	check("indexAny", scalar(strings.IndexAny(s, t)), s, t)
	check("lastIndexAny", scalar(strings.LastIndexAny(s, t)), s, t)
	check("compare", strings.Compare(s, t), s, t)
	check("contains", strings.Contains(s, t), s, t)
	check("containsAny", strings.ContainsAny(s, t), s, t)
	check("hasPrefix", strings.HasPrefix(s, t), s, t)
	check("hasSuffix", strings.HasSuffix(s, t), s, t)
	check("trim", strings.Trim(s, t), s, t)
	check("trimLeft", strings.TrimLeft(s, t), s, t)
	check("trimRight", strings.TrimRight(s, t), s, t)
	check("trimPrefix", strings.TrimPrefix(s, t), s, t)
	check("trimSuffix", strings.TrimSuffix(s, t), s, t)
}
func searchInput(s string) {
	check("utf8Length", len(s), s)
	check("trimSpace", strings.TrimSpace(s), s)
	boundary := []int{}
	for i := range s {
		boundary = append(boundary, i)
	}
	boundary = append(boundary, len(s))
	for i := -1; i <= len(boundary); i++ {
		position := -1
		if i >= 0 && i < len(boundary) {
			position = boundary[i]
		}
		check("byteOffset", position, s, i)
	}
	for i := -1; i <= len(s)+1; i++ {
		position := -1
		if i >= 0 && (i == len(s) || (i < len(s) && utf8.RuneStart(s[i]))) {
			position = utf8.RuneCountInString(s[:i])
		}
		check("scalarOffset", position, s, i)
	}
}
func search() {
	fixed := []string{"", "a", "aa", "aaa", "aba", "ba", "banana", "ana", "\x00", "\u0085\u00a0\u3000", "\u200b", "\uffff", "\U0010ffff", "🐢", "🐢λ", "e\u0301", "é", "界🐢界", " \n\r\t"}
	for _, s := range fixed {
		searchInput(s)
		for _, t := range fixed {
			searchPair(s, t)
		}
	}
	for i := 0; i < 256; i++ {
		const symbols = "aaab🐢ש界é\x00\u2002\u0301\n"
		s := draw(symbols, 20)
		searchInput(s)
		searchPair(s, draw(symbols, 6))
	}
}
