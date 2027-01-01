package main

import (
	"bytes"
	"math"
	"os"
)

func init() { suites["source_lines"] = sourceLines }

func byteWindow(v []byte) any {
	// Search sentinels outside the visible window must not be observable.
	all := append(append([]byte{0xff, 0, 0x80}, v...), 0xff, 0, 0x80)
	return invoke("window", invoke("view", rawBytes(all)), 3, len(v))
}

func compareBytes(v, q []byte) {
	a, b := byteWindow(v), byteWindow(q)
	check("compare", bytes.Compare(v, q), a, b)
	check("equal", bytes.Equal(v, q), a, b)
	check("hasPrefix", bytes.HasPrefix(v, q), a, b)
	check("hasSuffix", bytes.HasSuffix(v, q), a, b)
	check("index", bytes.Index(v, q), a, b)
	check("lastIndex", bytes.LastIndex(v, q), a, b)
	for _, c := range []byte{0, 128, 255, byte(random.Intn(256))} {
		check("indexByte", bytes.IndexByte(v, c), a, int(c))
		check("lastIndexByte", bytes.LastIndexByte(v, c), a, int(c))
	}
}

func byteCases() {
	inputs := [][]byte{nil, {}, {0}, {0x80}, {0xff}, {0xff, 0, 0x80}, {0xc0, 0x80, 0xed, 0xa0, 0x80}, []byte("aba"), []byte("ababa"), []byte("🐢"), []byte(" \t\n"), bytes.Repeat([]byte{1}, 33)}
	for _, v := range inputs {
		for _, q := range inputs {
			compareBytes(v, q)
		}
	}
	for i := 0; i < 256; i++ {
		length := random.Intn(127)
		v := make([]byte, length)
		for j := range v {
			v[j] = byte(random.Intn(256))
		}
		a := random.Intn(length + 1)
		b := a + random.Intn(length-a+1)
		compareBytes(v, v[a:b])
		compareBytes(v, append(bytes.Clone(v[:a]), byte(i)))
	}
	raw := byteWindow([]byte{0, 255})
	for _, x := range []int64{math.MinInt64, -1, 256, math.MaxInt64} {
		check("indexByte", -1, raw, integer(x))
		check("lastIndexByte", -1, raw, integer(x))
	}
	bad := invoke("window", raw, 1, 2)
	for _, pair := range [][2]any{{bad, bad}, {raw, bad}, {bad, raw}} {
		for _, name := range []string{"equal", "hasPrefix", "hasSuffix"} {
			check(name, false, pair[0], pair[1])
		}
		for _, name := range []string{"index", "lastIndex"} {
			check(name, -1, pair[0], pair[1])
		}
	}
}

// Test the actual byte-offset contract used by FlatRun.findEnd. The
// number of source lines varies by revision, so keep this run separate.
func sourceLines() {
	raw, err := os.ReadFile("compiler/driver/flat.rs.wvl")
	if err != nil {
		panic(err)
	}
	file := invoke("view", rawBytes(raw))
	start := 0
	for {
		i := bytes.IndexByte(raw[start:], '\n')
		check("indexByte", i, invoke("window", file, start, len(raw)-start), 10)
		if i < 0 {
			break
		}
		start += i + 1
	}
}
