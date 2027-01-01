package main

import (
	"strings"
	"unicode"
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
	for _, r := range []rune{-1, 0, 127, 128, 0xd800, 0xfffd, 0x10ffff, 0x110000, 'a', '🐢', 'ש'} {
		pos := strings.IndexRune(s, r)
		if pos >= 0 {
			pos = utf8.RuneCountInString(s[:pos])
		}
		check("indexRune", pos, s, r)
		check("containsRune", strings.ContainsRune(s, r), s, r)
	}
	for _, b := range append([]byte{0, 255, 128, 65}, []byte(s)...) {
		check("indexByte", strings.IndexByte(s, b), s, b)
		check("lastIndexByte", strings.LastIndexByte(s, b), s, b)
	}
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
	var whitespace strings.Builder
	for r := rune(0); r <= unicode.MaxRune; r++ {
		if unicode.IsSpace(r) {
			whitespace.WriteRune(r)
		}
	}
	check("spaceSet", whitespace.String())
	for _, r := range []rune{-1, 0, 127, 128, 2047, 2048, 0xd7ff, 0xd800, 0xdfff, 0xe000, 0xffff, 0x10000, 0x10ffff, 0x110000} {
		width := utf8.RuneLen(r)
		if width < 0 {
			width = 0
		}
		check("utf8Width", width, r)
		for i := -1; i <= 4; i++ {
			expected := -1
			if i >= 0 && i < width {
				expected = int(string(r)[i])
			}
			check("utf8Byte", expected, r, i)
		}
	}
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
