package main

import (
	"encoding/base64"
	"encoding/hex"
	"strings"
	"unicode/utf8"
)

func init() { suites["base64"] = base64Cases }
func base64Mode(url, raw bool) {
	scheme := base64.StdEncoding
	if url {
		scheme = base64.URLEncoding
	}
	if raw {
		scheme = scheme.WithPadding(base64.NoPadding)
	}
	decoded := func(s string, strict bool) {
		enc := scheme
		if strict {
			enc = enc.Strict()
		}
		value, err := enc.DecodeString(s)
		valid := err == nil
		textOK := valid && utf8.Valid(value)
		plain, binary := "bad", "bad"
		if textOK {
			plain = string(value)
		}
		if valid {
			binary = hex.EncodeToString(value)
		}
		check("valid", valid, s, url, raw, strict)
		check("validText", textOK, s, url, raw, strict)
		check("decodeHex", binary, s, url, raw, strict, "bad")
		check("decodeText", plain, s, url, raw, strict, "bad")
	}
	for _, s := range []string{"", "=", "===", "AA", "aaa", "Q", "RA===", "Zm9=", "Zh==", "Zh", "AAB=", "AA==\n=", "QQ==QQ==", "AA ==", "áa", "--__", "+/+/", "fooA\r\n", "aA=\r=\n", "aA== ", "A\nA", "====", "b====", "AA/A="} {
		decoded(s, false)
		decoded(s, true)
	}
	for _, s := range []string{"a", "f!", "-F", "00gg", "0000🐢"} {
		check("encodeHex", "bad", s, url, raw, "bad")
	}
	for i := 0; i < 96; i++ {
		s := draw("🐢界λéA +-\x00\n\r\u2002ß/", 18)
		value := scheme.EncodeToString([]byte(s))
		check("encode", value, s, url, raw)
		decoded(value, true)
		decoded(draw("a+/=-_01Ag\n\r", 14), false)
		payload := make([]byte, i%21)
		random.Read(payload)
		binary := scheme.EncodeToString(payload)
		check("encodeHex", binary, strings.ToUpper(hex.EncodeToString(payload)), url, raw, "bad")
		decoded(binary, true)
	}
}
func base64Cases() {
	for _, url := range []bool{false, true} {
		for _, raw := range []bool{false, true} {
			base64Mode(url, raw)
		}
	}
}
