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

func main() {
	fmt.Print("module GoExpected\n\nimport GoURL (QueryEscape, PathEscape)\nimport GoHTML (EscapeString, UnescapeString)\nimport GoStrconv (Quote, QuoteToASCII, QuoteToGraphic, CanBackquote, FormatBool)\nimport GoRegexp (QuoteMeta)\nimport GoUTF8 (FullRuneInString)\n\nexport main\n\n")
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
	for i := range inputs {
		fmt.Printf("        && sample%d()\n", i)
	}
	fmt.Printf("    {\n        %d\n    }\n    else\n    {\n        0\n    }\n}\n", len(inputs)*11)
}
