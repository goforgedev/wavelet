package main

import (
	"bytes"
	"compress/zlib"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

func trial(dir string, data []byte) {
	must(os.Mkdir(dir, 0700))
	must(os.WriteFile(filepath.Join(dir, "plain"), data, 0600))
	var encoded bytes.Buffer
	w := zlib.NewWriter(&encoded)
	_, err := w.Write(data)
	must(err)
	must(w.Close())
	must(os.WriteFile(filepath.Join(dir, "reference"), encoded.Bytes(), 0600))

	script, err := filepath.Abs("tests/library/compress/zlib/writer.mjs")
	must(err)
	cmd := exec.Command("node", script, os.Args[1])
	cmd.Dir = dir
	cmd.Stderr = os.Stderr
	must(cmd.Run())

	raw, err := os.ReadFile(filepath.Join(dir, "stored"))
	must(err)
	in := bytes.NewReader(raw)
	r, err := zlib.NewReader(in)
	must(err)
	result, err := io.ReadAll(r)
	must(err)
	must(r.Close())
	if !bytes.Equal(result, data) || in.Len() != 0 {
		panic("stored writer mismatch: " + dir)
	}
	fmt.Println("Go and Wavelet zlib round trip", filepath.Base(dir), len(data))
}

func main() {
	root, err := os.MkdirTemp("", "wavelet-zlib")
	must(err)
	defer os.RemoveAll(root)
	src, err := os.ReadFile("stdlib/encoding/archive.rs.wvl")
	must(err)
	trial(filepath.Join(root, "archive.rs.wvl"), src)
	lengths := []int{0, 1, 65535, 65536, 131071}
	if os.Getenv("WVL_LIBRARY_ZLIB_LARGE") == "1" {
		lengths = append(lengths, 1048576)
	}
	for _, n := range lengths {
		data := make([]byte, n)
		for i := range data {
			data[i] = byte(i * 127)
		}
		trial(filepath.Join(root, strconv.Itoa(n)), data)
	}
}
