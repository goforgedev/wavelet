package main

import (
	"bytes"
	"encoding/binary"
)

func init() { suites["fixed"] = fixedCases }

type fixedOrder interface {
	binary.ByteOrder
	binary.AppendByteOrder
}

func fixedCases() {
	for _, n := range []int{-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 16} {
		valid := n == 2 || n == 4 || n == 8
		check("validWidth", valid, n)
		for i := -1; i <= 11; i++ {
			dst := make([]byte, 10)
			check("canPut", valid && i >= 0 && i+n <= len(dst), rawBytes(dst), i, n)
		}
	}
	wordsForVarints(func(n int64) {
		prefix := []byte{0x00, 0xff, 0x20}
		for _, order := range []fixedOrder{binary.LittleEndian, binary.BigEndian} {
			little := order == binary.LittleEndian
			for _, width := range []int{2, 4, 8} {
				dst := bytes.Repeat([]byte{0xAB}, 13)
				raw := rawBytes(dst)
				pos := int(uint64(n) % uint64(len(dst)-width+1))
				var out []byte
				switch width {
				case 2:
					order.PutUint16(dst[pos:], uint16(n))
					out = order.AppendUint16(prefix, uint16(n))
				case 4:
					order.PutUint32(dst[pos:], uint32(n))
					out = order.AppendUint32(prefix, uint32(n))
				case 8:
					order.PutUint64(dst[pos:], uint64(n))
					out = order.AppendUint64(prefix, uint64(n))
				}
				for i, b := range out[len(prefix):] {
					check("wireByte", int(b), integer(n), width, little, i)
				}
				check("pack", rawBytes(out[len(prefix):]), integer(n), width, little)
				check("append", rawBytes(out), rawBytes(prefix), integer(n), width, little)
				check("put", rawBytes(dst), raw, pos, integer(n), width, little)
			}
		}
	})
}
