package main

import (
	"encoding/hex"
	"net/url"
	"strings"
	"unicode/utf8"
)

func init() { suites["escaped"] = escaped }
func escapedBytes(raw []byte) {
	encoded := hex.EncodeToString(raw)
	pct := strings.Builder{}
	for i := 0; i < len(encoded); i += 2 {
		pct.WriteString("%" + encoded[i:i+2])
	}
	decodeHex(encoded)
	decodeURL(pct.String())
}
func decodeHex(s string) {
	raw, err := hex.DecodeString(s)
	valid := err == nil && utf8.Valid(raw)
	check("validHex", valid, s)
	value := "fallback"
	if valid {
		value = string(raw)
	}
	check("hexDecode", value, s, "fallback")
}
func decodeURL(s string) {
	q, qe := url.QueryUnescape(s)
	p, pe := url.PathUnescape(s)
	ok := qe == nil && pe == nil && utf8.ValidString(q) && utf8.ValidString(p)
	check("validEscapes", ok, s)
	if !ok {
		q = "fallback"
		p = "fallback"
	}
	check("queryUnescape", q, s, "fallback")
	check("pathUnescape", p, s, "fallback")
}
func encodeText(s string) {
	encoded := hex.EncodeToString([]byte(s))
	q, p := url.QueryEscape(s), url.PathEscape(s)
	check("hexEncode", encoded, s)
	check("queryEscape", q, s)
	check("pathEscape", p, s)
	decodeHex(strings.ToUpper(encoded))
	decodeURL(q)
	decodeURL(p)
}
func escaped() {
	for i := 0; i <= 255; i++ {
		escapedBytes([]byte{byte(i)})
		pair := hex.EncodeToString([]byte{byte(i)})
		check("bytePair", pair, i)
		check("hexByte", i, "🐢"+strings.ToUpper(pair), 1)
		encodeText(string(rune(i)))
	}
	for _, s := range []string{"", "%", "%%", "%%A", "%00+%2B", "%u0061", "%00%0", "%80", "%C0%80", "%C2a", "%e0%9F%bf", "%ed%A0%80", "%F4%8f%bf%bf", "%F4%90%80%80", "a%ff🐢", "🐢%20🐢", strings.Repeat("%80", 32)} {
		decodeURL(s)
		decodeHex(s)
	}
	for i := 0; i < 256; i++ {
		s := draw("🐢%+ !.:@$/?&_α🧭¶#\u0000ᚠ\u07ff\u0800\uFFFF\U0010FFFF", 38)
		encodeText(s)
		decodeURL(draw("abcdefABCDEF1234567890%%%+/", 28))
		decodeHex(draw("deaf08ABCDEF0123456789", 20))
	}
	for i := 0; i < 24; i++ {
		encodeText(strings.Repeat("a", i) + strings.Repeat("🐢", 32))
	}
}
