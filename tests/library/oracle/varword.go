package main

import (
	"encoding/binary"
	"math"
)

func init() { suites["varword"] = wordCases }

func wordsForVarints(f func(int64)) {
	for _, x := range []int64{math.MinInt64, math.MaxInt64, -2, -1, 0, 1, 2, 63, 64, 65, -63, -64, -65} {
		f(x)
	}
	for n := uint(7); n < 64; n += 7 {
		for _, x := range []uint64{1<<n - 1, 1 << n, 1<<n + 1, 1 << (n - 1), 1<<(n-1) - 1} {
			f(int64(x))
			f(int64(0 - x))
		}
	}
	for i := 0; i < 256; i++ {
		f(int64(random.Uint64()))
	}
}

func wordCases() {
	wordsForVarints(func(x int64) {
		signed := binary.AppendVarint(nil, x)
		unsigned := binary.AppendUvarint(nil, uint64(x))
		input := integer(x)
		check("signedWidth", len(signed), input)
		check("unsignedWidth", len(unsigned), input)
		zig, _ := binary.Uvarint(signed)
		plain, _ := binary.Varint(unsigned)
		check("zigZag", integer(int64(zig)), input)
		check("unzigZag", integer(plain), input)
		for i, b := range signed {
			check("signedByte", int(b), input, i)
		}
		var prior uint64
		for i, b := range unsigned {
			check("unsignedByte", int(b), input, i)
			next, _ := binary.Uvarint(append(append([]byte{}, unsigned[:i]...), b&127))
			check("addGroup", integer(int64(next)), integer(int64(prior)), i, int(b&127))
			prior = next
		}
	})
}
