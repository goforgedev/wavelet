package main

import (
	"bytes"
	"compress/zlib"
	"hash/adler32"
	"io"
	"strings"
)

func init() { suites["zlib"] = zlibCases }

func zlibWrap(p []byte) any {
	return rawBytes(append(append([]byte{0xff}, p...), 0xaa))
}

func zlibEncoded(data []byte, level int, dict []byte) []byte {
	var buf bytes.Buffer
	w, err := zlib.NewWriterLevelDict(&buf, level, dict)
	if err != nil {
		panic(err)
	}
	if _, err = w.Write(data); err != nil {
		panic(err)
	}
	if err = w.Close(); err != nil {
		panic(err)
	}
	return buf.Bytes()
}

func zlibBroken(data []byte) {
	if r, err := zlib.NewReader(bytes.NewReader(data)); err == nil {
		_, readErr := io.ReadAll(r)
		closeErr := r.Close()
		if readErr == nil && closeErr == nil {
			panic("Go accepted malformed zlib")
		}
	}
	check("refused", true, zlibWrap(data), 1048576)
}

func zlibCases() {
	for _, data := range [][]byte{nil, []byte("x"), {0, 255, 0, 127, 128}, []byte("🐢\x00é文"), []byte(strings.Repeat("repeated repeated ", 48))} {
		checksum := adler32.Checksum(data)
		check("checksum", checksum, rawBytes(data))
		for split := 0; split <= len(data); split++ {
			if len(data) > 128 && split%31 != 0 && split != len(data) {
				continue
			}
			check("joined", checksum, rawBytes(data), split)
		}
		for _, level := range []int{zlib.NoCompression, zlib.HuffmanOnly, zlib.BestSpeed, zlib.DefaultCompression, zlib.BestCompression} {
			stream := zlibEncoded(data, level, nil)
			check("prefix", true, rawBytes(stream[:2]))
			check("unpacked", rawBytes(data), zlibWrap(stream), len(data))
			check("unpacked", rawBytes(data), zlibWrap(stream), len(data)+17)
			check("refused", true, zlibWrap(stream), len(data)-1)
			for _, i := range []int{0, 1, len(stream) - 2, len(stream) - 1} {
				bad := bytes.Clone(stream)
				bad[i] ^= 1
				zlibBroken(bad)
			}
			// Go lets callers handle bytes following the first stream.
			// This bounded single-stream API requires full consumption.
			check("refused", true, zlibWrap(append(bytes.Clone(stream), 0)), 1048576)
			check("refused", true, zlibWrap(bytes.Repeat(stream, 2)), 1048576)
		}
	}
	for i := 0; i < 256; i++ {
		header := []byte{0x78, byte(i)}
		raw := append(bytes.Clone(header), 3, 0, 0, 0, 0, 1)
		r, err := zlib.NewReader(bytes.NewReader(raw))
		if err == nil {
			r.Close()
		}
		check("prefix", err == nil, rawBytes(header))
	}
	stream := zlibEncoded([]byte("real bytes 🐢"), zlib.BestCompression, nil)
	for i := 0; i < len(stream); i++ {
		zlibBroken(stream[:i])
	}
	dict := zlibEncoded([]byte("hello hello"), zlib.BestSpeed, []byte("hello"))
	zlibBroken(dict)
	zlibBroken([]byte{0x78, 1, 7, 0, 0, 0, 0, 1})
	zlibBroken([]byte{0x78, 1, 1, 0, 0, 0, 0, 0, 0, 0, 1})
	check("refused", true, zlibWrap(stream), 1048577)
	check("refused", true, zlibWrap([]byte{0x68, 5, 3, 0, 0, 0, 0, 1}), 1024)
	for _, n := range []int{0, 1, 65534, 65535, 65536, 131070, 131071, 1048576} {
		blocks := (n + 65534) / 65535
		if n == 0 {
			blocks = 1
		}
		limit := 6 + 5*blocks + n
		check("length", limit, n)
		if n < 140000 {
			check("short", true, zlibWrap(make([]byte, n)), limit-1)
		}
	}
	for i := 0; i < 32; i++ {
		data := make([]byte, random.Intn(257))
		random.Read(data)
		split := random.Intn(len(data) + 1)
		check("joined", adler32.Checksum(data), rawBytes(data), split)
		check("unpacked", rawBytes(data), zlibWrap(zlibEncoded(data, i%10, nil)), len(data))
	}
}
