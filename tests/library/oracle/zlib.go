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
	zlibWindows()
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

// A stored block of exactly distance bytes and one three-byte backreference
// at that distance. Reverse only the fixed Huffman codes, as specified by
// RFC 1951. The native Go decoder must accept the complete generated stream.
func historyStream(k int, extra bool) ([]byte, []byte) {
	n := 1 << k
	code := 2*k - 1
	width := k - 2
	suffix := (1 << width) - 1
	if extra {
		n++
		code++
		width++
		suffix = 0
	}
	plain := make([]byte, n)
	for i := range plain {
		plain[i] = byte(i*53 + 7)
	}
	cmf := byte(8 + 16*(k-8))
	flag := byte((31 - int(cmf)*256%31) % 31)
	in := []byte{cmf, flag, 0, byte(n), byte(n >> 8), ^byte(n), ^byte(n >> 8)}
	in = append(in, plain...)
	plain = append(plain, plain[:3]...)
	var bits []byte
	put := func(value, count int, reverse bool) {
		for i := 0; i < count; i++ {
			j := i
			if reverse {
				j = count - 1 - i
			}
			bits = append(bits, byte(value>>j&1))
		}
	}
	put(3, 3, false)
	put(1, 7, true)
	put(code, 5, true)
	put(suffix, width, false)
	put(0, 7, true)
	for i, b := range bits {
		if i%8 == 0 {
			in = append(in, 0)
		}
		in[len(in)-1] |= b << (i % 8)
	}
	sum := adler32.Checksum(plain)
	in = append(in, byte(sum>>24), byte(sum>>16), byte(sum>>8), byte(sum))
	r, err := zlib.NewReader(bytes.NewReader(in))
	if err != nil {
		panic(err)
	}
	got, err := io.ReadAll(r)
	if err != nil || r.Close() != nil || !bytes.Equal(got, plain) {
		panic("bad distance probe")
	}
	return in, plain
}

func zlibWindows() {
	for k := 8; k <= 15; k++ {
		for flag := 0; flag <= 255; flag++ {
			buf := []byte{byte(8 + 16*(k-8)), byte(flag), 3, 0, 0, 0, 0, 1}
			r, err := zlib.NewReader(bytes.NewReader(buf))
			want := -1
			if err == nil {
				r.Close()
				want = 1 << k
			}
			check("history", want, rawBytes(buf[:2]))
		}
		stream, data := historyStream(k, false)
		check("limited", rawBytes(data), zlibWrap(stream), len(data))
		check("overreach", true, zlibWrap(stream), len(data)-1)
		if k < 15 {
			check("refused", true, zlibWrap(stream), len(data))
			// Go's raw DEFLATE reader permits all 32 KiB even when
			// CMF advertises less. Reject the excessive distance, then
			// accept the same payload under a full window header.
			tooFar, want := historyStream(k, true)
			check("overreach", true, zlibWrap(tooFar), len(want))
			tooFar[0], tooFar[1] = 0x78, 0x01
			check("limited", rawBytes(want), zlibWrap(tooFar), len(want))
		}
	}
}
