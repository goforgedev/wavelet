package main

import (
	"encoding/hex"
	"fmt"
	"go/parser"
	"strconv"
	"strings"
	"unicode/utf8"
)

func init() { suites["unquote"] = unquoting }

func literal(s string) {
	value, err := strconv.Unquote(s)
	// Go 1.26.5 Unquote accepts an empty rune literal. The Go grammar
	// requires one rune. Ask the source parser for this case.
	if s == "''" {
		_, err = parser.ParseExpr(s)
		if err == nil {
			panic("empty rune literal unexpectedly parsed")
		}
	}
	binary := "fallback"
	valid := err == nil && utf8.ValidString(value)
	if err == nil {
		binary = hex.EncodeToString([]byte(value))
	}
	if !valid {
		value = "fallback"
	}
	check("validLiteral", err == nil, s)
	check("validQuotedText", valid, s)
	check("unquoteHex", binary, s, "fallback")
	check("unquote", value, s, "fallback")
}
func unquoting() {
	for _, s := range []string{"", "''", "'a'", "'a\\n'", "'🐢'", "'\\U0001f422'", "'\\377'", "'\\xff'", "'\\xc3\\xa9'", "'\\\"'", "'\\''", "a'", "'", "🐢", "'\\400'", "x\n", "\\U0000D800", "\\uDFFF", "\\uFFFD", "\\x4", "\\xGG", "\\o0", "\\777", "\\xEF\\xBF\\xBF", "\\xf0\\237\\x90\\242", "\\\"", "\\'", "\\a\\b\\f\\n\\r\\t\\v", "\\U00110000", "\\Uffffffff", "\\", "\\\\", "\\n\"a", "\x60", "\r\n", "\u0000", "\\X12", "\\u03bb", "\\u1f422"} {
		literal(s)
		literal("\"" + s + "\"")
		literal("\x60" + s + "\x60")
	}
	for i := 0; i < 256; i++ {
		literal(fmt.Sprintf("\"\\x%02X\"", i))
		literal(fmt.Sprintf("'\\%03o'", i))
	}
	for i := 0; i < 160; i++ {
		s := draw("a\x00b\ufeff\t\n\\\"'\a\v\f\u2007\u200b🐢𐐀\U0010FFFFλ", 24)
		literal(strconv.Quote(s))
		literal(strconv.QuoteToASCII(s))
		literal(strconv.QuoteToGraphic(s))
		literal("\"" + draw("\\'\"0123uxabABcdU界", 26) + "\"")
	}
	for i := 0; i < 24; i++ {
		literal("\"" + strings.Repeat("\\\\", i) + strings.Repeat("\\U0001f422", 6) + "\"")
		literal("\"" + strings.Repeat("a", i) + strings.Repeat("\\x00", 24) + "\\u98\"")
	}
}
