package main

import (
	"encoding/binary"
	"encoding/hex"
)

func init()                 { suites["varint"] = binaryVarints }
func rawBytes(s []byte) any { return map[string]string{"bytes": hex.EncodeToString(s)} }

func binaryRecord(raw []byte) {
	u, k := binary.Uvarint(raw)
	i, n := binary.Varint(raw)
	word := invoke("uvarint", rawBytes(raw))
	signed := invoke("varint", rawBytes(raw))
	check("value", integer(int64(u)), word)
	check("consumed", k, word)
	check("value", integer(i), signed)
	check("consumed", n, signed)
}

func binaryVarints() {
	wordsForVarints(func(n int64) {
		signed := binary.AppendVarint(nil, n)
		unsigned := binary.AppendUvarint(nil, uint64(n))
		check("putVarint", rawBytes(signed), integer(n))
		check("putUvarint", rawBytes(unsigned), integer(n))
		for _, r := range [][]byte{signed, unsigned} {
			for i := 0; i <= len(r); i++ {
				binaryRecord(r[:i])
			}
			binaryRecord(append(r, 255))
		}
	})
	for _, b := range []byte{128, 255} {
		var prefix []byte
		for i := 0; i <= 11; i++ {
			for _, last := range []byte{0, 1, 2, 127, 128, 255} {
				binaryRecord(append(prefix, last))
			}
			prefix = append(prefix, b)
		}
	}
	for i := 0; i < 256; i++ {
		raw := make([]byte, random.Intn(14))
		for j := range raw {
			raw[j] = byte(random.Intn(256))
		}
		binaryRecord(raw)
	}
}
