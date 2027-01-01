package main

import (
	"bytes"
	"math"
	"unicode/utf8"
)

func init() { suites["utf8"] = utf8Windows }

func compareUtf8(v []byte) {
	// Both sentinels can erroneously complete an out-of-window read.
	a := rawBytes(append(append([]byte{0xc2}, v...), 0x80))
	r, n := utf8.DecodeRune(v)
	check("code", r, a, false)
	check("size", n, a, false)
	r, n = utf8.DecodeLastRune(v)
	check("code", r, a, true)
	check("size", n, a, true)
	check("clean", utf8.Valid(v), a)
	check("count", utf8.RuneCount(v), a)
	check("complete", utf8.FullRune(v), a)
}

func utf8Windows() {
	compareUtf8(nil)
	for i := 0; i < 256; i++ {
		check("lead", utf8.RuneStart(byte(i)), i)
		compareUtf8([]byte{byte(i)})
		// Probe every possible second octet at all the restricted leads.
		for _, x := range []byte{0xc0, 0xc2, 0xdf, 0xe0, 0xed, 0xef, 0xf0, 0xf4, 0xf5} {
			compareUtf8([]byte{x, byte(i)})
			compareUtf8([]byte{x, byte(i), 0x80, 0x80})
		}
	}
	for _, r := range []rune{math.MinInt32, -1, 0, 127, 128, 2047, 2048, 0xd7ff, 0xd800, 0xdfff, 0xe000, 0xfffd, 65535, 65536, 0x10ffff, 0x110000, math.MaxInt32} {
		check("legal", utf8.ValidRune(r), r)
		check("sizeOf", utf8.RuneLen(r), r)
		raw := utf8.AppendRune(nil, r)
		for i := 0; i <= len(raw); i++ {
			compareUtf8(raw[:i])
			compareUtf8(raw[i:])
		}
	}
	for i := 0; i < 256; i++ {
		raw := make([]byte, i)
		random.Read(raw)
		compareUtf8(raw)
		compareUtf8([]byte(draw("aμ漢🐢\x00�", i)))
	}
	for _, raw := range [][]byte{{0x80}, {0xff}, {'a'}, []byte("🐢aμ")} {
		compareUtf8(bytes.Repeat(raw, 8193))
	}
}
