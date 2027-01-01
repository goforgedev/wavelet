package main

import (
	"bytes"
	"encoding/binary"
	"net/http"
	"strings"
)

func init() { suites["content_type"] = contentTypes }

func contentTypes() {
	probe := func(data []byte) {
		v := append(append([]byte{0xfe}, data...), 0xff)
		check("inside", http.DetectContentType(data), rawBytes(v))
	}
	for _, tag := range []string{"!doctype html", "html", "head", "script", "iframe", "h1", "div", "font", "table", "a", "style", "title", "b", "body", "br", "p", "!--", "header", "link", "divx", "XML", "h2", "svg", "?xml"} {
		for _, suffix := range []string{"", " ", ">", "\n", "/", "A"} {
			probe([]byte(" \r\n\t\f<" + tag + suffix))
			probe([]byte("<" + strings.ToUpper(tag) + suffix))
		}
	}
	for _, token := range []string{"%PDF-", "%!PS-Adobe-", "<?xml", "\xfe\xffxx", "\xff\xfexx", "\xef\xbb\xbf\x00", "\x00\x00\x01\x00", "\x00\x00\x02\x00", "BM", "GIF87a", "GIF89a", "RIFFzzzzWEBPVP", "\x89PNG\r\n\x1a\n", "\xff\xd8\xff", "FORM1234AIFF", "ID3", "OggS\x00", "MThd\x00\x00\x00\x06", "RIFF\x00\x00\x00\x00AVI ", "RIFF    WAVE", "\x1aE\xdf\xa3", strings.Repeat("X", 34) + "LP", "\x00\x01\x00\x00", "OTTO", "ttcf", "wOFF", "wOF2", "\x1f\x8b\x08", "PK\x03\x04", "Rar!\x1a\x07\x00", "Rar!\x1a\x07\x01\x00", "\x00asm"} {
		for i := range len(token) {
			probe([]byte(token[:i]))
			v := []byte(token)
			v[i] ^= 0xff
			probe(v)
		}
		probe([]byte(token))
		probe([]byte(" " + token))
		probe([]byte(token + strings.Repeat("\x00", 34-len(token)%35) + "LP"))
	}
	for i := range 256 {
		probe([]byte{byte(i)})
		probe(append([]byte{byte(i)}, []byte("<html>")...))
		probe(append(bytes.Repeat([]byte{'x'}, 511), byte(i)))
		probe(append(bytes.Repeat([]byte{'x'}, 512), byte(i)))
	}
	for _, n := range []uint32{0, 1, 4, 8, 11, 12, 13, 16, 20, 24, 28, 508, 512, 516, 0xffffffff} {
		for _, j := range []int{8, 12, 16, 20, 504, 508, 512} {
			buf := make([]byte, 516)
			binary.BigEndian.PutUint32(buf, n)
			copy(buf[4:], "ftyp")
			copy(buf[j:], "mp42")
			probe(buf)
			probe(buf[:16])
		}
	}
	for i := 480; i <= 515; i++ {
		pad := bytes.Repeat([]byte{' '}, i)
		probe(pad)
		probe(append(pad, []byte("<hTMl>")...))
		probe(append(pad, []byte("<?xml")...))
	}
	for range 512 {
		b := make([]byte, random.Intn(600))
		random.Read(b)
		probe(b)
	}
}
