package main

import (
	"strconv"
	"unicode"
)

func init() { suites["quote"] = quotes }
func printableEdge(r rune) bool {
	return unicode.IsPrint(r) != unicode.IsPrint(r-1) || unicode.IsGraphic(r) != unicode.IsGraphic(r-1)
}
func quoteValue(s string) {
	check("quote", strconv.Quote(s), s)
	check("quoteToASCII", strconv.QuoteToASCII(s), s)
	check("quoteToGraphic", strconv.QuoteToGraphic(s), s)
	check("canBackquote", strconv.CanBackquote(s), s)
}
func quotes() {
	for r := rune(-1); r <= unicode.MaxRune+1; r++ {
		if r > 255 && !printableEdge(r) && !printableEdge(r+1) && r%4096 != 0 && r <= unicode.MaxRune {
			continue
		}
		check("quoteRune", strconv.QuoteRune(r), r)
		check("quoteRuneToASCII", strconv.QuoteRuneToASCII(r), r)
		check("quoteRuneToGraphic", strconv.QuoteRuneToGraphic(r), r)
	}
	for r := rune(0); r <= 255; r++ {
		quoteValue(string(r))
	}
	for i := 0; i < 160; i++ {
		quoteValue(draw("a\x00b\ufeff\t\n\\\"'\a\v\f\u2007\u200b🐢𐐀\U0010FFFFλ", 22))
	}
}
