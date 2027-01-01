package main

import (
	"strings"
	"unicode"
	"unicode/utf8"
)

func init() { suites["case"] = caseInput }

func initial(s string) string {
	if s == "" {
		return s
	}
	first, n := utf8.DecodeRuneInString(s)
	return string(unicode.ToUpper(first)) + s[n:]
}
func caseText(s, t string) {
	check("capitalize", initial(s), s)
	check("toTitle", strings.ToTitle(s), s)
	check("toLower", strings.ToLower(s), s)
	check("toUpper", strings.ToUpper(s), s)
	check("equalFold", strings.EqualFold(s, t), s, t)
	check("equalFold", strings.EqualFold(s, strings.ToUpper(s)), s, strings.ToUpper(s))
}
func differs(r rune) bool {
	return unicode.ToUpper(r) != r || unicode.ToLower(r) != r || unicode.ToTitle(r) != r || unicode.SimpleFold(r) != r
}
func caseInput() {
	for r := rune(-1); r <= unicode.MaxRune+1; r++ {
		if r > 255 && !printableEdge(r) && !printableEdge(r+1) && r%4096 != 0 && r <= unicode.MaxRune {
			continue
		}
		check("isPrint", unicode.IsPrint(r), r)
		check("isGraphic", unicode.IsGraphic(r), r)
	}
	for r := rune(-1); r <= unicode.MaxRune+1; r++ {
		if r > 127 && r < unicode.MaxRune && !differs(r) && !differs(r-1) && !differs(r+1) && r%4096 != 0 {
			continue
		}
		check("upperRune", unicode.ToUpper(r), r)
		check("lowerRune", unicode.ToLower(r), r)
		check("titleRune", unicode.ToTitle(r), r)
		check("simpleFold", unicode.SimpleFold(r), r)
		if differs(r) {
			check("equalFold", true, string(r), string(unicode.SimpleFold(r)))
		}
	}
	const symbols = "äsxSſ🐢KẞßAKkİıi𐐀ǲΣσς\x00ע界"
	for n := 0; n < 256; n++ {
		caseText(draw(symbols, 18), draw(symbols, 8))
	}
	for _, s := range []string{"k", "K", "K", "Σ", "σ", "ς", "İ", "ı", "i", "I", "ß", "ss", "𐐀", "𐐨"} {
		for _, t := range []string{"k", "K", "K", "Σ", "σ", "ς", "İ", "ı", "i", "I", "ß", "ss", "𐐀", "𐐨"} {
			check("equalFold", strings.EqualFold(s, t), s, t)
		}
	}
}
