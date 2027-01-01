package main

import (
	"archive/zip"
	"bytes"
	"encoding/binary"
	"hash/crc32"
	"io"
	"strings"
)

func init() { suites["archive"] = archiveCases }

type entry struct {
	method  uint16
	name    string
	payload []byte
}

func zipData(files ...entry) []byte {
	var out bytes.Buffer
	z := zip.NewWriter(&out)
	for _, f := range files {
		writer, e := z.CreateHeader(&zip.FileHeader{Name: f.name, Method: f.method})
		if e != nil {
			panic(e)
		}
		if _, e = writer.Write(f.payload); e != nil {
			panic(e)
		}
	}
	if e := z.Close(); e != nil {
		panic(e)
	}
	return out.Bytes()
}

func directoryOffset(v []byte) int {
	return int(binary.LittleEndian.Uint32(v[len(v)-6:]))
}

// Remove only the last signature. No local record moves.
func bareDescriptor(raw []byte) []byte {
	i := directoryOffset(raw)
	if binary.LittleEndian.Uint32(raw[i-16:]) != 0x08074b50 {
		panic("missing descriptor marker")
	}
	out := append(bytes.Clone(raw[:i-16]), raw[i-12:]...)
	binary.LittleEndian.PutUint32(out[len(out)-6:], uint32(i-4))
	return out
}

// Remove the first marker in a two-member archive. The second local
// record and central directory must both move back four bytes.
func bareFirst(pair []byte) []byte {
	end := directoryOffset(pair)
	second := end + 47
	local := int(binary.LittleEndian.Uint32(pair[second+42:]))
	if binary.LittleEndian.Uint32(pair[local-16:]) != 0x08074b50 {
		panic("missing first marker")
	}
	out := append(bytes.Clone(pair[:local-16]), pair[local-12:]...)
	binary.LittleEndian.PutUint32(out[second-4+42:], uint32(local-4))
	binary.LittleEndian.PutUint32(out[len(out)-6:], uint32(end-4))
	return out
}

func probeZip(v []byte) {
	z, e := zip.NewReader(bytes.NewReader(v), int64(len(v)))
	if e != nil {
		panic(e)
	}
	raw := rawBytes(v)
	check("count", len(z.File), raw)
	check("strict", true, raw)
	budget := 0
	for i, f := range z.File {
		r, e := f.Open()
		if e != nil {
			panic(e)
		}
		body, e := io.ReadAll(r)
		if e != nil {
			panic(e)
		}
		if e = r.Close(); e != nil {
			panic(e)
		}
		budget += len(body)
		check("filename", f.Name, raw, i)
		check("payload", rawBytes(body), raw, i)
	}
	check("limited", false, raw, budget)
	if budget > 0 {
		check("limited", true, raw, budget-1)
	}
}

func archiveCases() {
	gzipCases()
	checksumCases()
	storeCases()
	for _, m := range []uint16{zip.Store, zip.Deflate} {
		for _, payload := range [][]byte{nil, {0, 255, 10, 13}, []byte("a\x50\x4b\x07\x08b"), bytes.Repeat([]byte("abc"), 64)} {
			b := zipData(entry{m, "data/land", payload})
			probeZip(b)
			probeZip(bareDescriptor(b))
		}
	}
	first := entry{zip.Deflate, "a", []byte("shape")}
	second := entry{zip.Store, "b", []byte("index")}
	pair := zipData(first, second)
	probeZip(pair)
	probeZip(bareDescriptor(pair))
	probeZip(bareFirst(pair))
	probeZip(bareDescriptor(bareFirst(pair)))
	labeled := bytes.Clone(pair)
	labeled[7] |= 8
	labeled[directoryOffset(pair)+9] |= 8
	probeZip(labeled)

	// In this strict Wavelet profile every mismatch invalidates all
	// entries, including an already decoded first member. Go tolerates
	// some mismatches, such as a wrong size inside a descriptor.
	end := directoryOffset(pair)
	secondHeader := end + 47
	secondLocal := int(binary.LittleEndian.Uint32(pair[secondHeader+42:]))
	for _, i := range []int{0, 6, 8, 14, 18, 22, secondLocal + 6, secondLocal + 14, secondLocal + 30, secondLocal + 31, secondHeader + 42, end - 16, end - 12, end - 8, end - 4, end + 8, end + 16, secondHeader + 16, secondHeader + 20, secondHeader + 24} {
		bad := bytes.Clone(pair)
		bad[i] ^= 1
		check("count", -1, rawBytes(bad))
	}
	for _, i := range []int{end - 16, end - 12, end - 8, end - 4} {
		bad := bytes.Clone(pair)
		bad[i] ^= 1
		check("problem", "invalid ZIP data descriptor", rawBytes(bad))
	}
	for _, i := range []int{0, 1, end - 13, end, end + 1, len(pair) - 1} {
		check("count", -1, rawBytes(pair[:i]))
	}
	check("count", -1, rawBytes(zipData(first, first)))
	check("count", -1, rawBytes(zipData(entry{zip.Store, "../a", nil})))
}

// Request known sizes and CRCs from Go's raw interface to obtain
// non-streaming local headers. Compare the complete output bytes.
func storedData(files ...entry) []byte {
	var out bytes.Buffer
	z := zip.NewWriter(&out)
	for _, f := range files {
		size := uint64(len(f.payload))
		header := &zip.FileHeader{Name: f.name, ReaderVersion: 20, CreatorVersion: 3<<8 | 20,
			Method: zip.Store, ModifiedDate: 33, CRC32: crc32.ChecksumIEEE(f.payload),
			CompressedSize64: size, UncompressedSize64: size}
		header.SetMode(0644)
		w, err := z.CreateRaw(header)
		if err != nil {
			panic(err)
		}
		if _, err = w.Write(f.payload); err != nil {
			panic(err)
		}
	}
	if e := z.Close(); e != nil {
		panic(e)
	}
	return out.Bytes()
}

func storeCases() {
	check("emptyZip", rawBytes(storedData()))
	for _, name := range []string{"a", "dir/a-.shx", strings.Repeat("b", 512)} {
		for _, n := range []int{0, 1, 2, 63, 64, 255, 256, 1024} {
			v := make([]byte, n+2)
			for i := range v {
				v[i] = byte(random.Intn(256))
			}
			b := storedData(entry{zip.Store, name, v[1 : len(v)-1]}, entry{zip.Store, "other", nil})
			check("pack", rawBytes(b), name, "other", rawBytes(v), len(b))
			check("plan", len(b), name, "other", rawBytes(v), len(b))
			check("failed", false, name, "other", rawBytes(v), 2, len(b))
			check("failed", true, name, "other", rawBytes(v), 2, len(b)-1)
			check("failed", true, name, "other", rawBytes(v), 1, len(b))
			check("count", 2, invoke("pack", name, "other", rawBytes(v), len(b)))
			check("payload", rawBytes(v[1:len(v)-1]), invoke("pack", name, "other", rawBytes(v), len(b)), 0)
		}
	}
	for _, name := range []string{"", "a", "..", "/x", "../a", "a//b", "x./a", "b/", "x\\y", "naïve", "a\x00b", strings.Repeat("b", 513)} {
		check("failed", true, "a", name, rawBytes([]byte{0, 1, 2}), 2, 4096)
	}
	check("failed", true, "a", "b", rawBytes(nil), 2, 4096)
}

func checksumCases() {
	all := make([]byte, 256)
	for i := range all {
		all[i] = byte(i)
	}
	examples := [][]byte{nil, []byte("123456789"), all}
	for _, n := range []int{1, 7, 16, 63, 64, 65, 255, 257, 512, 1024} {
		v := make([]byte, n)
		for i := range v {
			v[i] = byte(random.Intn(256))
		}
		examples = append(examples, v)
	}
	for _, v := range examples {
		check("ieee", crc32.ChecksumIEEE(v), rawBytes(v))
	}
	for _, poly := range []uint32{crc32.IEEE, crc32.Castagnoli, crc32.Koopman, 0, 1, 0xffffffff, 0x8174e2df} {
		tab := crc32.MakeTable(poly)
		for _, v := range examples {
			raw := rawBytes(v)
			for _, prior := range []uint32{0, 0xffffffff, random.Uint32()} {
				expected := crc32.Update(prior, tab, v)
				check("crcAt", expected, prior, poly, raw, 0, len(v))
				check("joined", expected, prior, poly, raw, random.Intn(len(v)+1))
				padded := append(append([]byte{0x55, 0xaa}, v...), 0xaa)
				check("crcAt", expected, prior, poly, rawBytes(padded), 2, len(v))
			}
		}
		for split := 0; split <= len(all); split++ {
			prior := random.Uint32()
			expected := crc32.Update(prior, tab, all)
			check("joined", expected, prior, poly, rawBytes(all), split)
		}
	}
	for _, x := range []int64{-1, 1 << 32, -1 << 63, 1<<63 - 1} {
		check("crcAt", -1, integer(x), 0, rawBytes(nil), 0, 0)
		check("crcAt", -1, 0, integer(x), rawBytes(nil), 0, 0)
		check("crcAt", -1, 0, 0, rawBytes(all), integer(x), 0)
		check("crcAt", -1, 0, 0, rawBytes(all), 0, integer(x))
	}
}
