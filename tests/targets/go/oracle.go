// Generate a Wavelet comparison program from the installed Go library.
// Encode only string literals here. The compiler must resolve the actual
// imports, lower the operands and return values, and execute Go itself.
package main

import (
	"fmt"
	"html"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"unicode"
	"unicode/utf8"
)

func literal(s string) string {
	var out strings.Builder
	out.WriteByte('"')
	for _, r := range s {
		switch {
		case r == '\\' || r == '"':
			out.WriteByte('\\')
			out.WriteRune(r)
		case r < 32 || r >= 127:
			fmt.Fprintf(&out, "\\U%08x", r)
		default:
			out.WriteRune(r)
		}
	}
	out.WriteByte('"')
	return out.String()
}

func runeTests() []rune {
	points := []rune{0, 9, 10, 31, 32, 39, 48, 65, 97, 127, 128, 0x07ff, 0x0800,
		0xd7ff, 0xe000, 0xffff, 0x10000, 0x10ffff, '🐢', '文', 'Ⅵ', '½',
		'Σ', 'σ', 'ς', 'ǅ', '٠', '\u2009', '\u0301', 'K', '𐐀', '𐐨', '.'}
	for i, c := range points {
		s := "文🐢" + string(c)
		fmt.Printf("fn code%d() -> Bool\n{\n    let c = char_of(%d);\n", i, c)
		fmt.Printf("    let s = %s;\n", literal(s))
		fmt.Printf("    IndexRune(s, c) == %d\n", strings.IndexRune(s, c))
		fmt.Printf("        && ContainsRune(\"文🐢\", c) == %t\n", strings.ContainsRune("文🐢", c))
		fmt.Printf("        && RuneLen(c) == %d\n", utf8.RuneLen(c))
		for _, op := range []struct {
			name string
			f    func(rune) bool
		}{
			{"IsControl", unicode.IsControl}, {"IsDigit", unicode.IsDigit},
			{"IsGraphic", unicode.IsGraphic}, {"IsLetter", unicode.IsLetter},
			{"IsLower", unicode.IsLower}, {"IsMark", unicode.IsMark},
			{"IsNumber", unicode.IsNumber}, {"IsPrint", unicode.IsPrint},
			{"IsPunct", unicode.IsPunct}, {"IsSpace", unicode.IsSpace},
			{"IsSymbol", unicode.IsSymbol}, {"IsTitle", unicode.IsTitle},
			{"IsUpper", unicode.IsUpper},
		} {
			fmt.Printf("        && %s(c) == %t\n", op.name, op.f(c))
		}
		for _, op := range []struct {
			name string
			f    func(rune) rune
		}{
			{"ToLower", unicode.ToLower}, {"ToUpper", unicode.ToUpper},
			{"ToTitle", unicode.ToTitle}, {"SimpleFold", unicode.SimpleFold},
		} {
			fmt.Printf("        && char_code(%s(c)) == %d\n", op.name, op.f(c))
		}
		fmt.Printf("        && QuoteRune(c) == %s\n", literal(strconv.QuoteRune(c)))
		fmt.Printf("        && QuoteRuneToASCII(c) == %s\n", literal(strconv.QuoteRuneToASCII(c)))
		fmt.Printf("        && QuoteRuneToGraphic(c) == %s\n}\n\n", literal(strconv.QuoteRuneToGraphic(c)))
	}
	return points
}

func main() {
	fmt.Print(`module GoExpected

import GoURL (QueryEscape, PathEscape)
import GoHTML (EscapeString, UnescapeString)
import GoStrconv (Quote, QuoteToASCII, QuoteToGraphic, CanBackquote, FormatBool,
    QuoteRune, QuoteRuneToASCII, QuoteRuneToGraphic)
import GoRegexp (QuoteMeta)
import GoUTF8 (FullRuneInString, RuneLen)
import GoStrings (ContainsRune, IndexRune)
import GoUnicode (IsControl, IsDigit, IsGraphic, IsLetter, IsLower, IsMark,
    IsNumber, IsPrint, IsPunct, IsSpace, IsSymbol, IsTitle, IsUpper,
    ToLower, ToUpper, ToTitle, SimpleFold)

export main

`)
	points := runeTests()
	inputs := []string{
		"", "a/b?x=y&z+ ", "1+2=3@home:$;!", "a.b+*?^$()[]{}/|\\-",
		"<&>\"'", "\n\r\t\a\b\f\v", "\x00", "one\x00two", "\u00a0\u2009\u2028\u2029",
		"ÿéß", "e\u0301", "中文", "\ufeff", "🐢", "A🐢\x00<&>",
		"&nbsp;&spades;&amp;gt;", "&notin;&notit;", "&#0;&#xD800;",
		"&#x1f422;&#x80;&#128512;", "&#x110000;", "&notAName; &",
		"\x7f\u0080\u07ff\u0800\ud7ff\ue000\uffff\U00010000\U0010ffff",
	}
	for i, s := range inputs {
		flag := i%2 == 0
		fmt.Printf("fn sample%d() -> Bool\n{\n    let s = %s;\n", i, literal(s))
		fmt.Printf("    FormatBool(%t) == %s\n", flag, literal(strconv.FormatBool(flag)))
		for _, op := range []struct {
			name string
			f    func(string) string
		}{
			{"EscapeString", html.EscapeString}, {"UnescapeString", html.UnescapeString},
			{"QueryEscape", url.QueryEscape}, {"PathEscape", url.PathEscape},
			{"Quote", strconv.Quote}, {"QuoteToASCII", strconv.QuoteToASCII},
			{"QuoteToGraphic", strconv.QuoteToGraphic}, {"QuoteMeta", regexp.QuoteMeta},
		} {
			fmt.Printf("        && %s(s) == %s\n", op.name, literal(op.f(s)))
		}
		fmt.Printf("        && CanBackquote(s) == %t\n", strconv.CanBackquote(s))
		fmt.Printf("        && FullRuneInString(s) == %t\n}\n\n", utf8.FullRuneInString(s))
	}
	fmt.Print("fn main() -> Int\n{\n    if true\n")
	for i := range points {
		fmt.Printf("        && code%d()\n", i)
	}
	for i := range inputs {
		fmt.Printf("        && sample%d()\n", i)
	}
	fmt.Printf("    {\n        %d\n    }\n    else\n    {\n        0\n    }\n}\n", len(inputs)*11+len(points)*23)
}
