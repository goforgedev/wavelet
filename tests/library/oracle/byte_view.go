package main

import (
	"encoding/binary"
	"math"
)

func init() { suites["byte_view"] = byteWords }

func byteWords() {
	// Keep nonzero sentinels outside the bounded subview. Read at odd
	// physical offsets as well as natural boundaries, in both directions.
	wordsForVarints(func(x int64) {
		offset := random.Intn(5)
		prefix := []byte{0xff, 0x7f, 0x80, 1, 2, 3}[:2+offset]
		b := binary.BigEndian.AppendUint64(nil, uint64(x))
		bytes := append(append(prefix, b...), 0xa5)
		v := invoke("window", invoke("view", rawBytes(bytes)), 2, 8+offset)
		read := func(suffix string, order binary.ByteOrder) {
			word := func(name string, n int64) {
				call := invoke(name+suffix, v, offset)
				check("Word_value", integer(n), call)
				check("Word_error", "", call)
			}
			word("u16", int64(order.Uint16(b)))
			word("i16", int64(int16(order.Uint16(b))))
			word("u32", int64(order.Uint32(b)))
			word("i32", int64(int32(order.Uint32(b))))
			u := order.Uint64(b)
			word("i64", int64(u))
			call := invoke("u64"+suffix, v, offset)
			check("Wide_low", uint32(u), call)
			check("Wide_high", uint32(u>>32), call)
			check("Wide_error", "", call)
		}
		read("be", binary.BigEndian)
		read("le", binary.LittleEndian)
	})

	// Go panics on short input. Wavelet's checked view reports an error.
	for _, suffix := range []string{"be", "le"} {
		for _, size := range []int{0, 1, 2, 3, 4, 7, 8, 9} {
			v := invoke("window", invoke("view", rawBytes([]byte("abc0123456789xyz"))), 3, size)
			for _, kind := range []struct {
				name  string
				width int
			}{
				{"u16", 2}, {"i16", 2}, {"u32", 4}, {"i32", 4}, {"i64", 8}, {"u64", 8},
			} {
				for _, off := range []int64{math.MinInt64, -1, int64(size - kind.width + 1), math.MaxInt64} {
					call := invoke(kind.name+suffix, v, integer(off))
					if kind.name == "u64" {
						check("Wide_error", "read outside byte view", call)
						check("Wide_low", 0, call)
						check("Wide_high", 0, call)
					} else {
						check("Word_error", "read outside byte view", call)
						check("Word_value", 0, call)
					}
				}
			}
		}
	}
	byteCases()
}
