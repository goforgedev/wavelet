package main

import (
	"bytes"
	"encoding/hex"
)

func init() { suites["binary_hex"] = binaryHex }

func paddedHex(raw []byte) any {
	return rawBytes(append(append([]byte{0}, raw...), 0xff))
}

func parseHex(raw []byte) {
	b, err := hex.AppendDecode(nil, raw)
	size := hex.DecodedLen(len(raw))
	msg, pos, invalid := "", -1, -1
	full := b
	if err != nil {
		full = nil
		if err == hex.ErrLength {
			msg, pos = "odd length", len(raw)-1
		} else {
			invalid = int(err.(hex.InvalidByteError))
			msg = "invalid byte"
			pos = bytes.IndexByte(raw, byte(invalid))
		}
	}
	word := paddedHex(raw)
	check("explain", msg, word, size)
	check("offset", pos, word, size)
	check("invalid", invalid, word, size)
	check("count", len(b), word, size)
	check("diagnostic", rawBytes(b), word, size)
	check("payload", rawBytes(full), word, size)
}

func binaryHex() {
	for _, s := range []string{"", "a", "A", "f?", "0", "0D", "001", "aBf", "000f?", "00FFé", "FF\x80", "FF\r\n", "00 ff", "0x12", "00fa", "\x00", "abCDEF1234", "00c080"} {
		parseHex([]byte(s))
	}
	all := make([]byte, 256)
	for i := range all {
		b := byte(i)
		all[i] = b
		parseHex([]byte{'a', 'F', b})
		parseHex([]byte{'a', 'F', b, '0'})
		parseHex([]byte{'a', 'F', '0', b})
	}
	for _, n := range []int{0, 1, 2, 4, 127, 255, 256, 257, 511, 8193, 32769} {
		b := bytes.Repeat(all, n/256+1)[:n]
		s := hex.AppendEncode(nil, b)
		v := paddedHex(b)
		check("encoded", rawBytes(s), v, hex.EncodedLen(n))
		if n > 0 {
			check("encoded", rawBytes(nil), v, hex.EncodedLen(n)-1)
		}
		parseHex(s)
		parseHex(bytes.ToUpper(s))
	}
}
