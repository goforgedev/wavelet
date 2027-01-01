package main

import (
	"archive/tar"
	"bytes"
	"fmt"
	"strings"
	"time"
)

func init() { suites["tar_writer"] = tarWriterCases }

func tarList(files ...tarItem) any {
	items := invoke("empty", []any{}...)
	for _, file := range files {
		items = invoke("push", items, file.name, file.mode, zlibWrap(file.data))
	}
	return items
}

func tarEncode(stamp int64, files ...tarItem) {
	var archive bytes.Buffer
	w := tar.NewWriter(&archive)
	for _, file := range files {
		h := &tar.Header{Name: file.name, Mode: file.mode, Size: int64(len(file.data)), Typeflag: tar.TypeReg, ModTime: time.Unix(stamp, 0), Format: tar.FormatUSTAR}
		if err := w.WriteHeader(h); err != nil {
			panic(err)
		}
		if _, err := w.Write(file.data); err != nil {
			panic(err)
		}
	}
	if err := w.Close(); err != nil {
		panic(err)
	}
	items := tarList(files...)
	check("size", archive.Len(), items, integer(stamp), len(files))
	check("pack", rawBytes(archive.Bytes()), items, integer(stamp), len(files), archive.Len())
	check("refused", true, items, integer(stamp), len(files)-1, archive.Len())
	check("refused", true, items, integer(stamp), len(files), archive.Len()-1)
}

func tarWriterCases() {
	tarEncode(0)
	tarEncode(499162500, tarItem{"package/z", 0755, []byte{0x00, 0xff}}, tarItem{"package/m", 0, nil}, tarItem{"a", 0644, []byte("alpha")})
	for _, n := range []int{0, 1, 511, 512, 513, 1023, 1024, 1025} {
		tarEncode(8589934591, tarItem{"entry", 0777, bytes.Repeat([]byte{0x88}, n)})
	}
	for _, prefix := range []int{0, 1, 99, 100, 154, 155} {
		for _, file := range []int{1, 99, 100} {
			s := strings.Repeat("n", file)
			if prefix > 0 {
				s = strings.Repeat("p", prefix) + "/" + s
			}
			tarEncode(1, tarItem{s, 0644, nil})
			if len(s) <= 100 {
				check("splitAt", 0, s)
			} else {
				check("splitAt", prefix, s)
			}
		}
	}
	for i := 0; i < 24; i++ {
		var entries []tarItem
		for j := 0; j < i%4+1; j++ {
			name := fmt.Sprintf("dir/%s/%02d", strings.Repeat("w", random.Intn(140)+1), j)
			payload := make([]byte, random.Intn(1030))
			random.Read(payload)
			entries = append(entries, tarItem{name, int64(random.Intn(512)), payload})
		}
		tarEncode(int64(random.Uint32()), entries...)
	}
	long := strings.Repeat("f", 101)
	for _, bad := range []string{"", "./name", "dir//sub", "dir/../sub", "/absolute", "name.", "a\x00b", "µ", long, "a/" + long, strings.Repeat("a", 156) + "/x"} {
		check("splitAt", -1, bad)
		check("refused", true, tarList(tarItem{bad, 0, nil}), 0, 1, 2048)
	}
	for _, mode := range []int64{-1, 512, 010755} {
		check("refused", true, tarList(tarItem{"invalid", mode, nil}), 0, 1, 2048)
	}
	check("refused", true, tarList(tarItem{"x", 0644, nil}, tarItem{"x", 0755, []byte("new")}), 0, 2, 4096)
	check("refused", true, invoke("push", tarList(), "bad", 0, rawBytes(nil)), 0, 1, 4096)
}
