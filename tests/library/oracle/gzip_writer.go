package main

import (
	"bytes"
	"compress/gzip"
	"io"
	"strings"
	"time"
)

func init() { suites["gzip"] = gzipWriterCases }

func gzipMeta(stamp int64, os int, extra []byte, name, comment string) any {
	return invoke("metadata", integer(stamp), os, rawBytes(extra), name, comment)
}

// Go supplies every metadata byte, the footer, and the acceptance
// policy for Latin-1 and label length, including the reader's limit.
func gzipExample(data []byte, stamp int64, os int, extra []byte, name, comment string) {
	meta := gzipMeta(stamp, os, extra, name, comment)
	input := zlibWrap(data)
	var body bytes.Buffer
	w, err := gzip.NewWriterLevel(&body, gzip.NoCompression)
	if err != nil {
		panic(err)
	}
	w.Name, w.Comment, w.Extra, w.OS = name, comment, extra, byte(os)
	w.ModTime = time.Unix(stamp, 0)
	if _, err = w.Write(data); err == nil {
		err = w.Close()
	}
	if err == nil {
		var r *gzip.Reader
		r, err = gzip.NewReader(bytes.NewReader(body.Bytes()))
		if err == nil {
			raw, readErr := io.ReadAll(r)
			if readErr != nil || r.Close() != nil || !bytes.Equal(raw, data) {
				panic("invalid Go fixture")
			}
		}
	}
	if err != nil {
		check("length", -1, len(data), meta)
		check("refused", true, input, meta, 2097152)
		return
	}
	// Infer header size by reading it with a byte reader; the wrapped
	// stream is seek-free and ReadByte leaves DEFLATE untouched.
	source := bytes.NewReader(body.Bytes())
	r, err := gzip.NewReader(source)
	if err != nil {
		panic(err)
	}
	header := body.Len() - source.Len()
	if err = r.Close(); err != nil {
		panic(err)
	}
	wire := append(bytes.Clone(body.Bytes()[:header]), body.Bytes()[body.Len()-8:]...)
	blocks := (len(data) + 65534) / 65535
	if blocks == 0 {
		blocks = 1
	}
	size := header + len(data) + blocks*5 + 8
	check("wire", rawBytes(wire), input, meta)
	check("length", size, len(data), meta)
	check("refused", true, input, meta, size-1)
	check("refused", false, input, meta, size)
	check("roundTrip", true, input, meta)
}

func gzipWriterCases() {
	gzipExample(nil, 0, 255, nil, "", "")
	gzipExample([]byte("package"), 1700000000, 3, []byte{'w', 'v', 0, 0}, "package.tar", "Wavelet package check")
	gzipExample([]byte{0, 128, 255}, 4294967295, 0, bytes.Repeat([]byte{0xff}, 65535), strings.Repeat("é", 511), strings.Repeat("a", 511))
	gzipExample(nil, 1, 0, make([]byte, 65536), "", "")
	for _, s := range []string{"", "a", "µÿ", "a\x00b", "漢", "🙂", strings.Repeat("a", 512)} {
		gzipExample([]byte("abc"), 42, 4, nil, s, "")
		gzipExample([]byte("def"), 42, 4, nil, "", s)
	}
	for i := 0; i < 24; i++ {
		b := make([]byte, i*13)
		random.Read(b)
		var extra []byte
		if i%2 != 0 {
			extra = bytes.Clone(b[:3])
		}
		gzipExample(b, int64(random.Uint32()), random.Intn(256), extra, draw("0éÿå", 16), draw("aß", 21))
	}
	for _, h := range []any{
		gzipMeta(-1, 0, nil, "", ""), gzipMeta(4294967296, 255, nil, "", ""),
		gzipMeta(1, -1, nil, "", ""), gzipMeta(1, 256, nil, "", ""),
	} {
		check("length", -1, 0, h)
		check("refused", true, zlibWrap(nil), h, 2048)
	}
}
