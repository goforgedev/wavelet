package main

import (
	"bytes"
	"encoding/base64"
)

func init() { suites["binary_base64"] = base64Windows }

func b64Window(b []byte) any {
	return rawBytes(append(append([]byte{0xfe}, b...), 0xff))
}

func base64Windows() {
	for _, url := range []bool{false, true} {
		for _, raw := range []bool{false, true} {
			enc := base64.StdEncoding
			if url {
				enc = base64.URLEncoding
			}
			if raw {
				enc = enc.WithPadding(base64.NoPadding)
			}
			test := func(src []byte, strict bool) {
				dec := enc
				if strict {
					dec = enc.Strict()
				}
				out, err := dec.AppendDecode(nil, src)
				budget := dec.DecodedLen(len(src))
				n := len(out)
				if err != nil {
					out = nil
					n = -1
				}
				word := b64Window(src)
				check("checkSize", n, word, url, raw, strict, budget)
				check("accepted", err == nil, word, url, raw, strict, budget)
				check("decoded", rawBytes(out), word, url, raw, strict, budget)
				if n > 0 {
					check("accepted", false, word, url, raw, strict, n-1)
					check("decoded", rawBytes(nil), word, url, raw, strict, n-1)
				}
			}
			for _, s := range []string{"", "=", "==", "AA", "ABC", "A", "RA===", "Zm9=", "Zh==", "Zh", "AAB=", "AA==\n=", "QQ==QQ==", "AA ==", "é", "--__", "+/+/", "fooA\r\n", "aA=\r=\n", "aA== ", "A\nA", "====", "b====", "AA/A=", "AA=A", "Zg=\n=", "AA\xff", "AB\x00D"} {
				test([]byte(s), false)
				test([]byte(s), true)
			}
			for i := range 256 {
				// All possible binary values in every position of a quartet.
				bad := []byte("YWFhYWFh")
				bad[4+i%4] = byte(i)
				test(bad, i%2 == 0)
				for slot := range 4 {
					word := []byte("QQQQ")
					word[slot] = byte(i)
					test(word, true)
				}
				if i < 64 {
					alphabet := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
					if url {
						alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
					}
					for _, width := range []int{2, 3} {
						s := bytes.Repeat([]byte("A"), width)
						s[width-1] = alphabet[i]
						if !raw {
							s = append(s, bytes.Repeat([]byte("="), 4-width)...)
						}
						test(s, false)
						test(s, true)
					}
				}
			}
			for i := range 65 {
				data := make([]byte, i)
				random.Read(data)
				encoded := enc.AppendEncode(nil, data)
				x := b64Window(data)
				check("outputSize", enc.EncodedLen(i), i, raw)
				check("bound", enc.DecodedLen(i), i, raw)
				check("encoded", rawBytes(encoded), x, url, raw, len(encoded))
				check("encoded", rawBytes(nil), x, url, raw, len(encoded)-1)
				test(encoded, true)
				test(bytes.Join(bytes.Split(encoded, nil), []byte("\r\n")), true)
				test([]byte(draw("a+/=-_01Ag\n\r", i)), false)
			}
		}
	}
}
