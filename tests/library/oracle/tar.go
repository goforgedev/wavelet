package main

import (
	"archive/tar"
	"bytes"
	"fmt"
	"io"
	"strings"
)

func init() { suites["tar"] = tarCases }

type tarItem struct {
	name string
	mode int64
	data []byte
}

func tarFixture(files ...tarItem) []byte {
	var out bytes.Buffer
	w := tar.NewWriter(&out)
	for _, f := range files {
		h := &tar.Header{Name: f.name, Mode: f.mode, Size: int64(len(f.data)), Format: tar.FormatUSTAR, Uid: 123, Gid: 456, Uname: "reader", Gname: "group"}
		if err := w.WriteHeader(h); err != nil {
			panic(err)
		}
		if _, err := w.Write(f.data); err != nil {
			panic(err)
		}
	}
	if err := w.Close(); err != nil {
		panic(err)
	}
	return out.Bytes()
}

func probeTar(input []byte) {
	raw := rawBytes(input)
	r := tar.NewReader(bytes.NewReader(input))
	count, budget := 0, 0
	for {
		h, err := r.Next()
		if err == io.EOF {
			break
		}
		if err != nil {
			panic(err)
		}
		body, err := io.ReadAll(r)
		if err != nil {
			panic(err)
		}
		check("nameAt", h.Name, raw, count)
		check("modeAt", h.Mode, raw, count)
		check("payload", rawBytes(body), raw, count)
		budget += len(body)
		count++
	}
	check("count", count, raw)
	padded := append(append([]byte{127}, input...), 255)
	check("inside", true, rawBytes(padded), count, budget)
	check("refused", false, raw, count, budget)
	check("refused", true, raw, count-1, budget)
	check("refused", true, raw, count, budget-1)
}

// Recompute the checksum after a deliberate edit. This makes sure
// unsupported fields are rejected even in checksum-correct headers.
func repair(h []byte) {
	copy(h[148:156], "        ")
	sum := 0
	for _, b := range h[:512] {
		sum += int(b)
	}
	copy(h[148:156], fmt.Sprintf("%06o\x00 ", sum))
}

func tarCases() {
	probeTar(tarFixture())
	short := tarItem{"package/LICENSE", 0644, []byte("first")}
	exec := tarItem{"package/lawspec.cjs", 0755, []byte{0, 255, 127, 128}}
	pair := tarFixture(short, exec)
	probeTar(pair)
	probeTar(append(bytes.Clone(pair), make([]byte, 512)...))
	for _, n := range []int{0, 1, 2, 511, 512, 513, 1023, 1024, 1025, 4097} {
		data := make([]byte, n)
		for i := range data {
			data[i] = byte(random.Intn(256))
		}
		probeTar(tarFixture(tarItem{strings.Repeat("a", 100), int64(n % 512), data}))
	}
	probeTar(tarFixture(tarItem{strings.Repeat("p", 155) + "/" + strings.Repeat("a", 99), 0600, nil}))
	old := bytes.Clone(pair)
	old[156] = tar.TypeRegA
	repair(old)
	probeTar(old)
	pkg := bytes.Clone(pair)
	copy(pkg[100:108], "000644 \x00")
	copy(pkg[124:136], "0000000005 \x00")
	repair(pkg)
	copy(pkg[154:156], " \x00")
	probeTar(pkg)

	refuse := func(input []byte) { check("refused", true, rawBytes(input), 128, 131072) }
	for _, end := range []int{0, 1, 511, 512, 513, 1023, 1024, 1025, 1536, 2048, 2560, len(pair) - 1} {
		refuse(pair[:end])
	}
	for _, i := range []int{0, 100, 124, 148, 156, 257, 512 + len(short.data), 1024 + 148, 1536 + len(exec.data), 2048, len(pair) - 1} {
		bad := bytes.Clone(pair)
		bad[i] ^= 1
		refuse(bad)
	}
	refuse(append(bytes.Clone(pair), 1))
	refuse(append(bytes.Clone(pair), pair...))
	for _, name := range []string{"/file", "../file", "a/../b", "a//b", "a./b", "a\\b", "name:bad", "x y", short.name} {
		refuse(tarFixture(short, tarItem{name, 0644, nil}))
	}
	// Set each unsupported type on the second entry to exercise rollback.
	for _, kind := range []byte{'1', '2', '3', '4', '5', '6', '7', 'x', 'g', 'K', 'L', 'S', 'V', 255} {
		bad := bytes.Clone(pair)
		bad[1024+156] = kind
		repair(bad[1024:])
		refuse(bad)
	}
	for _, edit := range []struct {
		pos   int
		value string
	}{
		{0, "\x00"}, {100, "0004755\x00"}, {108, "0000008\x00"},
		{116, "0 01"}, {124, "\x80"}, {124, " 7777777777\x00"},
		{124, "001122334455"}, {136, "-1"}, {157, "target"},
		{257, "ustar "}, {263, "01"}, {329, "0000001\x00"},
		{337, "0000001\x00"}, {345, "../"}, {345, "a\x00b"}, {500, "X"},
	} {
		bad := bytes.Clone(pair)
		copy(bad[1024+edit.pos:], edit.value)
		repair(bad[1024:])
		refuse(bad)
	}
}
