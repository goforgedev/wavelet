package main

import (
	"bytes"
	"compress/gzip"
	"encoding/binary"
	"hash/crc32"
	"io"
	"strings"
	"time"
)

func gzipData(payload []byte, level int) []byte {
	var result bytes.Buffer
	z, err := gzip.NewWriterLevel(&result, level)
	if err != nil {
		panic(err)
	}
	z.ModTime = time.Unix(123456789, 0)
	z.OS = 3
	if _, err = z.Write(payload); err != nil {
		panic(err)
	}
	if err = z.Close(); err != nil {
		panic(err)
	}
	return result.Bytes()
}

// Go emits the DEFLATE body, header and trailer. Also exercise the
// optional text bit, extra bytes, Latin-1 strings and low header CRC.
func decorate(raw []byte, flags byte, name string) []byte {
	out := bytes.Clone(raw[:10])
	out[3] = flags
	if flags&4 != 0 {
		out = append(out, 4, 0, 'x', 'y', 0, 0)
	}
	if flags&8 != 0 {
		out = append(out, name...)
		out = append(out, 0)
	}
	if flags&16 != 0 {
		out = append(out, 0xff, '!', 0)
	}
	if flags&2 != 0 {
		out = binary.LittleEndian.AppendUint16(out, uint16(crc32.ChecksumIEEE(out)))
	}
	return append(out, raw[10:]...)
}

func uncompress(input []byte) []byte {
	r := bytes.NewReader(input)
	z, err := gzip.NewReader(r)
	if err != nil {
		panic(err)
	}
	z.Multistream(false)
	out, err := io.ReadAll(z)
	if err != nil {
		panic(err)
	}
	if err = z.Close(); err != nil {
		panic(err)
	}
	if r.Len() != 0 {
		panic("trailing bytes in reference member")
	}
	return out
}

func probeGzip(input []byte) {
	v := uncompress(input)
	raw := rawBytes(input)
	check("declaredSize", len(v), raw, len(v))
	check("gzipProblem", "", raw, len(v))
	check("gzipBytes", rawBytes(v), raw, len(v))
	check("declaredSize", -1, raw, len(v)-1)
	check("gzipRefused", true, raw, len(v)-1)
}

func gzipCases() {
	for _, level := range []int{gzip.NoCompression, gzip.HuffmanOnly, gzip.BestSpeed, gzip.DefaultCompression, gzip.BestCompression} {
		for _, v := range [][]byte{nil, []byte("hello"), {0, 255, 31, 139, 8, 0}, bytes.Repeat([]byte("abcdefg"), 150)} {
			probeGzip(gzipData(v, level))
		}
	}
	src := gzipData([]byte("123456789"), gzip.DefaultCompression)
	for flags := byte(0); flags < 32; flags++ {
		probeGzip(decorate(src, flags, "abc\xe9"))
	}
	probeGzip(decorate(src, 31, strings.Repeat("x", 511)))
	probeGzip(decorate(src, 31, ""))
	valid := decorate(src, 31, "abc\xe9")
	refuse := func(input []byte) { check("gzipRefused", true, rawBytes(input), 4096) }
	for n := 0; n < len(valid); n++ {
		refuse(valid[:n])
	}
	for i := 0; i < 26; i++ {
		bad := bytes.Clone(valid)
		bad[i] ^= 1
		refuse(bad)
	}
	for i := len(valid) - 8; i < len(valid); i++ {
		bad := bytes.Clone(valid)
		bad[i] ^= 1
		refuse(bad)
	}
	for _, bad := range []byte{32, 64, 128} {
		b := bytes.Clone(src)
		b[3] |= bad
		refuse(b)
	}
	refuse(decorate(src, 8, strings.Repeat("x", 512)))
	extra := decorate(src, 4, "")
	extra[10] = 255
	extra[11] = 255
	refuse(extra)
	refuse(append(bytes.Clone(src), src...))
	empty := gzipData(nil, gzip.NoCompression)
	refuse(append(bytes.Clone(src), empty...))
	refuse(append(bytes.Clone(empty), empty...))
	refuse(append(bytes.Clone(src), 0))
	refuse(append(bytes.Clone(src[:len(src)-8]), append([]byte{0}, src[len(src)-8:]...)...))
	for _, size := range []uint32{0, 1, 8, 10, 0xffffffff} {
		bad := bytes.Clone(src)
		binary.LittleEndian.PutUint32(bad[len(bad)-4:], size)
		refuse(bad)
	}
	for i := 0; i < 4; i++ {
		crc := bytes.Clone(src)
		crc[len(crc)-8+i] ^= 1
		check("gzipProblem", "gzip CRC mismatch", rawBytes(crc), 4096)
		refuse(crc)
	}
}
