package main

import (
	"bytes"
	"compress/zlib"
	"encoding/binary"
	"hash/crc32"
	"image/color"
	"image/png"
)

func init() { suites["png"] = pngCases }

func pngChunk(kind string, body []byte) []byte {
	out := binary.BigEndian.AppendUint32(nil, uint32(len(body)))
	out = append(out, kind...)
	out = append(out, body...)
	return binary.BigEndian.AppendUint32(out, crc32.ChecksumIEEE(out[4:]))
}

func pngHeader(w, h uint32, c byte, interlace byte) []byte {
	data := binary.BigEndian.AppendUint32(nil, w)
	data = binary.BigEndian.AppendUint32(data, h)
	data = append(data, 8, c, 0, 0, interlace)
	return append([]byte("\x89PNG\r\n\x1a\n"), pngChunk("IHDR", data)...)
}

// The filter bytes and residuals are the input. Go decodes the actual
// samples, so the oracle has no second implementation of unfiltering.
func pngValid(data []byte, channels int) {
	img, err := png.Decode(bytes.NewReader(data))
	if err != nil {
		panic(err)
	}
	w, h := img.Bounds().Dx(), img.Bounds().Dy()
	var plain []byte
	for y := 0; y < h; y++ {
		for x := 0; x < w; x++ {
			c := color.NRGBAModel.Convert(img.At(x, y)).(color.NRGBA)
			plain = append(plain, c.R)
			if channels > 2 {
				plain = append(plain, c.G, c.B)
			}
			if channels == 2 || channels == 4 {
				plain = append(plain, c.A)
			}
		}
	}
	wrapped := zlibWrap(data)
	check("matches", true, wrapped, len(plain), w, h, channels)
	check("unpack", rawBytes(plain), wrapped, len(plain))
	check("refused", true, wrapped, len(plain)-1)
	check("failedWrite", true, w, h, channels, zlibWrap(plain[:len(plain)-1]), 1048724)
}

func pngBad(data []byte) {
	if _, err := png.Decode(bytes.NewReader(data)); err == nil {
		panic("Go accepted a malformed PNG")
	}
	check("refused", true, zlibWrap(data), 1048576)
}

func pngJoin(parts ...[]byte) []byte { return bytes.Join(parts, nil) }

func pngCases() {
	end := pngChunk("IEND", nil)
	for i, k := range []byte{0, 4, 2, 6} {
		channels := i + 1
		header := pngHeader(7, 5, k, 0)
		for f := 0; f < 5; f++ {
			var rows []byte
			for j := 0; j < 5; j++ {
				rows = append(rows, byte((j+f)%5))
				for x := 0; x < 7*channels; x++ {
					rows = append(rows, byte(255-x*91+j*57+f*29))
				}
			}
			stream := zlibEncoded(rows, zlib.DefaultCompression, nil)
			pngValid(pngJoin(header, pngChunk("IDAT", stream), end), channels)
			pngValid(pngJoin(header, pngChunk("IDAT", stream[:1]), pngChunk("IDAT", stream[1:len(stream)-2]), pngChunk("IDAT", stream[len(stream)-2:]), end), channels)
		}
	}
	header := pngHeader(1, 1, 0, 0)
	z := zlibEncoded([]byte{0, 255}, zlib.DefaultCompression, nil)
	body := pngChunk("IDAT", z)
	good := pngJoin(header, body, end)
	for i := 0; i < len(good); i++ {
		pngBad(good[:i])
		changed := bytes.Clone(good)
		changed[i] ^= 1
		pngBad(changed)
	}
	for _, rows := range [][]byte{nil, {0}, {5, 0}, {255, 1}, {0, 1, 0}} {
		pngBad(pngJoin(header, pngChunk("IDAT", zlibEncoded(rows, zlib.BestSpeed, nil)), end))
	}
	for _, broken := range [][]byte{
		pngJoin(header, end), pngJoin(header, header[8:], body, end),
		pngJoin(header, body, pngChunk("IEND", []byte{0})),
		pngJoin(pngHeader(0, 1, 0, 0), body, end),
		pngJoin(pngHeader(1, 0, 0, 0), body, end),
		pngJoin(pngHeader(1, 1, 0, 2), body, end),
		pngJoin(header, pngChunk("IDAT", z[:len(z)-1]), end),
	} {
		pngBad(broken)
	}

	// Deliberate differences from Go. Require one complete supported
	// image, no trailing bytes or metadata-dependent transparency.
	text := pngChunk("tEXt", []byte("k\x00v"))
	for _, unsupported := range [][]byte{
		pngJoin(header, pngChunk("IDAT", append(bytes.Clone(z), 0)), end),
		pngJoin(good, end), pngJoin(good, []byte{0}), pngJoin(header, pngChunk("tRNS", []byte{0, 255}), body, end),
		pngJoin(header, pngChunk("uNkN", nil), body, end),
		pngJoin(header, pngChunk("APNG", nil), body, end),
		pngJoin(header, pngChunk("IDAT", z[:1]), text, pngChunk("IDAT", z[1:]), end),
		pngJoin(header, body, text, pngChunk("IDAT", nil), end),
		pngJoin(header, bytes.Repeat(text, 254), body, end),
		pngJoin(header, bytes.Repeat([]byte{255}, 12), end),
		pngJoin(pngHeader(4097, 1, 0, 0), body, end),
		pngJoin(pngHeader(1, 1, 6, 1), body, end),
	} {
		check("refused", true, zlibWrap(unsupported), 1048576)
	}
	pngValid(pngJoin(header, bytes.Repeat(text, 253), body, end), 1)
	for _, n := range []int{-1, 0, 1048577} {
		check("refused", true, zlibWrap(good), n)
	}
	check("refused", true, zlibWrap(pngJoin(header, make([]byte, 1114112))), 1048576)
	check("failedWrite", true, 0, 1, 1, zlibWrap(nil), 1048724)
}
