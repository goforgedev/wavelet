// Read the emitted file independently. Check the exact manifest, bytes,
// member boundaries, timestamp and permissions, including CRC validation.
package main

import (
	"archive/zip"
	"bytes"
	"fmt"
	"hash/crc32"
	"io"
	"os"
	"path/filepath"
	"time"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}
func main() {
	if len(os.Args) == 2 {
		data, err := os.ReadFile(os.Args[1])
		must(err)
		fmt.Println(crc32.ChecksumIEEE(data), crc32.Checksum(data, crc32.MakeTable(crc32.Castagnoli)), crc32.Checksum(data, crc32.MakeTable(crc32.Koopman)))
		return
	}
	path, root, names := os.Args[1], os.Args[2], os.Args[3:]
	f, err := zip.OpenReader(path)
	must(err)
	if len(names) == 0 || len(f.File) != len(names) || f.Comment != "" {
		panic("wrong inventory")
	}
	epoch := time.Date(1980, 1, 1, 0, 0, 0, 0, time.UTC)
	pos := int64(0)
	for i, entry := range f.File {
		key := names[i]
		v, err := os.ReadFile(filepath.Join(root, key))
		must(err)
		offset, err := entry.DataOffset()
		must(err)
		if entry.Name != key || entry.Method != zip.Store || entry.Flags != 0 ||
			!entry.Modified.Equal(epoch) || entry.Mode() != 0644 || len(entry.Extra) != 0 ||
			entry.Comment != "" || offset != pos+30+int64(len(key)) ||
			entry.UncompressedSize64 != uint64(len(v)) || entry.CompressedSize64 != uint64(len(v)) {
			panic("wrong metadata: " + key)
		}
		r, err := entry.Open()
		must(err)
		data, err := io.ReadAll(r)
		must(err)
		must(r.Close())
		if !bytes.Equal(data, v) {
			panic("wrong contents: " + key)
		}
		pos = offset + int64(len(v))
	}
	must(f.Close())
	fmt.Printf("Go verified %d stored members of %s\n", len(names), path)
}
