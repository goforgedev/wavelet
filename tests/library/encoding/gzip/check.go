// Produce a deterministic fixture from the checked-in LawSpec package.
// Independently check the Wavelet result as bytes and as a tar manifest.
// Nothing is extracted, installed or executed from either archive.
package main

import (
	"archive/tar"
	"bytes"
	"compress/gzip"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
)

var names = []string{"LICENSE", "lawspec.cjs", "package.json", "README.md"}

func must(err error) {
	if err != nil {
		panic(err)
	}
}
func read(path string) []byte     { v, err := os.ReadFile(path); must(err); return v }
func write(path string, v []byte) { must(os.WriteFile(path, v, 0600)) }
func compress(raw []byte) []byte {
	var out bytes.Buffer
	z := gzip.NewWriter(&out)
	z.Name = "package.tar"
	z.Comment = "Wavelet package check"
	z.Extra = []byte{'w', 'v', 0, 0}
	_, err := z.Write(raw)
	must(err)
	must(z.Close())
	return out.Bytes()
}
func makeCases(root string) {
	for _, n := range []int{0, 1, 65535, 65536, 131071, 131072} {
		data := make([]byte, n)
		for i := range data {
			data[i] = byte(i * 127)
		}
		write(fmt.Sprintf("%d.tar", n), data)
	}
	var raw bytes.Buffer
	t := tar.NewWriter(&raw)
	for _, name := range names {
		file := read(filepath.Join(root, name))
		mode := int64(0644)
		if name == "lawspec.cjs" {
			mode = 0755
		}
		must(t.WriteHeader(&tar.Header{Name: "package/" + name, Mode: mode, Size: int64(len(file))}))
		_, err := t.Write(file)
		must(err)
	}
	must(t.Close())
	pkg := compress(raw.Bytes())
	write("local.tgz", pkg)
	write("truncated.tgz", pkg[:len(pkg)-1])
	write("double.tgz", bytes.Repeat(pkg, 2))
	damaged := bytes.Clone(pkg)
	damaged[len(pkg)-8] ^= 1
	write("damaged.tgz", damaged)
	write("limit.tgz", compress(make([]byte, 65537)))
	write("long.tgz", make([]byte, 32769))
	var linked bytes.Buffer
	links := tar.NewWriter(&linked)
	must(links.WriteHeader(&tar.Header{Name: "package/LICENSE", Mode: 0644}))
	must(links.WriteHeader(&tar.Header{Name: "package/link", Typeflag: tar.TypeSymlink, Linkname: "LICENSE"}))
	must(links.Close())
	write("linked.tgz", compress(linked.Bytes()))
	var broken bytes.Buffer
	doc := tar.NewWriter(&broken)
	bad := []byte("{} []")
	must(doc.WriteHeader(&tar.Header{Name: "package/package.json", Mode: 0644, Size: int64(len(bad))}))
	_, err := doc.Write(bad)
	must(err)
	must(doc.Close())
	write("broken.tgz", compress(broken.Bytes()))
}
func verify(path string, raw []byte) {
	zipped := bytes.NewReader(read(path))
	r, err := gzip.NewReader(zipped)
	must(err)
	r.Multistream(false)
	expected, err := io.ReadAll(io.LimitReader(r, 65537))
	must(err)
	must(r.Close())
	if len(expected) > 65536 || zipped.Len() != 0 || !bytes.Equal(expected, raw) {
		panic("gzip output mismatch")
	}
	input := bytes.NewReader(raw)
	t := tar.NewReader(input)
	var small, full bytes.Buffer
	fmt.Println("saved")
	for _, name := range names {
		header, err := t.Next()
		must(err)
		if header.Name != "package/"+name || header.Typeflag != tar.TypeReg || header.Size <= 0 ||
			(header.Mode&0111 != 0) != (name == "lawspec.cjs") {
			panic("unexpected tar member " + header.Name)
		}
		fmt.Println(header.Name, header.Mode, len(raw)-input.Len(), header.Size)
		if name == "package.json" {
			data, err := io.ReadAll(t)
			must(err)
			must(json.Compact(&small, data))
			must(json.Indent(&full, data, ">", "  "))
		}
	}
	if _, err = t.Next(); err != io.EOF {
		panic("unexpected trailing entry")
	}
	fmt.Println(small.String())
	fmt.Println(full.String())
	fmt.Fprintf(os.Stderr, "Go verified %d bytes and %d package members of %s\n", len(raw), len(names), path)
}
func verifyStored(path string, raw []byte) {
	data := read(path)
	in := bytes.NewReader(data)
	r, err := gzip.NewReader(in)
	must(err)
	r.Multistream(false)
	if r.OS != 3 || r.ModTime.Unix() != 1700000000 || r.Name != "package.tar" || r.Comment != "Résumé" ||
		!bytes.Equal(r.Extra, []byte{'w', 'v', 0, 0}) {
		panic("incorrect metadata")
	}
	// Require one complete stored block for empty input. Otherwise
	// require the minimum number of 65535-byte blocks.
	blocks := (len(raw) + 65534) / 65535
	if blocks == 0 {
		blocks = 1
	}
	if in.Len() != len(raw)+5*blocks+8 {
		panic("incorrect gzip size")
	}
	got, err := io.ReadAll(io.LimitReader(r, 1048577))
	must(err)
	must(r.Close())
	if len(raw) > 1048576 || in.Len() != 0 || !bytes.Equal(got, raw) {
		panic("incorrect gzip bytes or trailing data")
	}
	fmt.Printf("Go verified %d bytes in %d stored blocks of %s\n", len(raw), blocks, path)
}

// Compare regular-file contents directly. A published tar may use
// different numeric padding and timestamps than the canonical writer.
func compareFiles(path string, reference string) {
	body := bytes.NewReader(read(path))
	r, err := gzip.NewReader(body)
	must(err)
	r.Multistream(false)
	input := tar.NewReader(bytes.NewReader(read(reference)))
	actual := tar.NewReader(io.LimitReader(r, 65537))
	for _, name := range names {
		got, err := actual.Next()
		must(err)
		want, err := input.Next()
		must(err)
		if got.Name != "package/"+name || got.Name != want.Name || got.Typeflag != tar.TypeReg ||
			want.Typeflag != tar.TypeReg || got.Mode != want.Mode || got.Size != want.Size ||
			got.ModTime.Unix() != 0 || got.Uid != 0 || got.Gid != 0 {
			panic("member metadata mismatch: " + name)
		}
		src, err := io.ReadAll(input)
		must(err)
		dst, err := io.ReadAll(actual)
		must(err)
		if !bytes.Equal(src, dst) {
			panic("member bytes mismatch: " + name)
		}
	}
	if _, err := actual.Next(); err != io.EOF {
		panic("extra member")
	}
	if _, err := input.Next(); err != io.EOF {
		panic("extra reference member")
	}
	if n, err := io.Copy(io.Discard, r); n != 0 || err != nil || body.Len() != 0 {
		panic("invalid trailer or trailing bytes")
	}
	must(r.Close())
	fmt.Printf("Matched file order, modes and every payload byte for %d entries of %s\n", len(names), path)
}

func main() {
	if os.Args[1] == "members" {
		compareFiles(os.Args[2], os.Args[3])
		return
	}
	if os.Args[1] == "stored" {
		verifyStored(os.Args[2], read(os.Args[3]))
		return
	}
	if os.Args[1] == "make" {
		makeCases(os.Args[2])
		return
	}
	verify(os.Args[1], read(os.Args[2]))
}
