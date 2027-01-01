package main

import (
	"bytes"
	"encoding/json"
	"strings"
)

func init() { suites["json_format"] = jsonCases }

func formattedCase(v []byte) {
	var plain bytes.Buffer
	if !json.Valid(v) {
		panic("invalid JSON input in the valid corpus")
	}
	if err := json.Compact(&plain, v); err != nil {
		panic(err)
	}
	raw := rawBytes(v)
	check("validInput", true, raw)
	check("issueAt", len(v), raw)
	check("compressed", plain.String(), raw, plain.Len())
	check("badCompact", true, raw, plain.Len()-1)
	wrapped := append(append([]byte{255}, v...), 255)
	check("inner", plain.String(), rawBytes(wrapped))
	for _, pair := range [][2]string{{"", ""}, {"", "  "}, {">", "\t"}, {"🦀", "·"}} {
		var out bytes.Buffer
		if err := json.Indent(&out, v, pair[0], pair[1]); err != nil {
			panic(err)
		}
		check("indented", out.String(), raw, pair[0], pair[1], out.Len())
		check("badIndent", true, raw, pair[0], pair[1], out.Len()-1)
	}
}

func rejectJSON(v []byte) {
	raw := rawBytes(v)
	check("validInput", false, raw)
	check("badCompact", true, raw, 8192)
	check("badIndent", true, raw, "", "  ", 8192)
}

func jsonCases() {
	valid := []string{"true", "false", "null", "1", "-0", "3.50e-004", "-2E+99887", "\"\"", "\"hello\"",
		"\"\\u0000\\u003c\\uD83D\\uDC22\"", "\"é🐢\\r\\n\\t\\b\\f\\/\\\"\\\\\\u0020\"",
		"\"\u2028\u2029<>&\"", "[ ]", "{ }", "[{},[],{\"a\":-1}, [ null , \"[ , ] { } :\" ]]",
		"{ \"k\" : 1, \"k\" : 2, \"\\u006b\": 3 }", "[true,false,null]", strings.Repeat("[", 64) + strings.Repeat("]", 64)}
	for _, v := range valid {
		formattedCase([]byte(v))
		formattedCase([]byte(" \r\n\t" + v + "\r \t\n"))
	}
	for i := 0; i < 120; i++ {
		item := map[string]any{"a": []any{random.Int(), nil, i%2 == 0, []any{}, "🐢"}, "b": draw(" 🐢{}[]\\t\\n/\\\"<>&💚", 32)}
		b, err := json.MarshalIndent(item, "", "  ")
		if err != nil {
			panic(err)
		}
		formattedCase(b)
	}
	for _, s := range []string{"", " ", "{}[]", "[1,]", "{\"a\":}", "[null 1]", "1.", "01", "--1", "nan", "NaN", "+2", "1e", "0x1", "1e-", "truex", "nullfalse", "\"\\q\"", "\"\\u123\"", "\"a\nb\"", "\ufeffnull", "false\u00a0", "[", "{", "]", "}", "/*comment*/0"} {
		if json.Valid([]byte(s)) {
			panic("bad syntax corpus")
		}
		rejectJSON([]byte(s))
	}
	validDoc := []byte("{\"🐢\":[1,2,3,null,\"abc\",{},true]}")
	for i := 0; i < len(validDoc); i++ {
		rejectJSON(validDoc[:i])
	}
	// Go's lexical scanner passes these through. Wavelet requires scalar
	// strings, including for escaped surrogate pairs.
	for _, v := range [][]byte{[]byte("\"\\uD800\""), []byte("\"\\uD800\\u0041\""), []byte("\"\\uDC00\""), {34, 255, 34}, {34, 0xc0, 0xaf, 34}, {34, 0xed, 0xa0, 0x80, 34}, {34, 0xf4, 0x90, 0x80, 0x80, 34}} {
		var dst bytes.Buffer
		if !json.Valid(v) || json.Compact(&dst, v) != nil || !bytes.Equal(dst.Bytes(), v) {
			panic("Go Unicode scanner behavior changed")
		}
		rejectJSON(v)
	}
	for _, n := range []int{10000, 10001} {
		v := []byte(strings.Repeat("[", n) + strings.Repeat("]", n))
		check("validInput", json.Valid(v), rawBytes(v))
		check("nested", true, rawBytes(v))
	}
	check("issueAt", 5, rawBytes([]byte("true false")))
	check("issueAt", 4, rawBytes([]byte("\"abc")))
}
