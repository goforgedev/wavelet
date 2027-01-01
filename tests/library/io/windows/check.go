// Compare granted, independently opened byte windows with os.File.ReadAt.
package main

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

func report(out []byte, status string, raw []byte) []byte {
	out = append(out, status...)
	out = append(out, '\n')
	out = binary.LittleEndian.AppendUint32(out, uint32(len(raw)))
	return append(out, raw...)
}

func sample(f *os.File) []byte {
	var encoded []byte
	existing := func() {
		var b [1]byte
		n, err := f.Read(b[:])
		if err != nil && err != io.EOF {
			panic(err)
		}
		encoded = append(encoded, b[:n]...)
	}
	existing()
	for _, c := range [][2]int{{2, 5}, {0, 1}, {13, 4}, {40, 0}, {0, 0}, {-1, 1}, {7, 7}, {3, 100}, {0, 3}} {
		raw := make([]byte, c[1])
		n, err := f.ReadAt(raw, int64(c[0]))
		status := ""
		if e, ok := err.(*os.PathError); ok {
			err = e.Err
		}
		if err != nil {
			status = err.Error()
		}
		encoded = report(encoded, status, raw[:n])
	}
	for range 2 {
		encoded = report(encoded, "read exceeds grant window", nil)
	}
	existing()
	return encoded
}

func trial(base string, raw []byte, chunk int, large bool) {
	dir, err := os.MkdirTemp("", "wavelet-window")
	must(err)
	defer os.RemoveAll(dir)
	tree := filepath.Join(dir, "files")
	must(os.Mkdir(tree, 0700))
	source, err := os.Create(filepath.Join(tree, "sample"))
	must(err)
	_, err = source.Write(raw)
	must(err)
	_, err = source.Seek(0, 0)
	must(err)
	var expected []byte
	entry, opened := "main", 10
	if large {
		entry, opened = "large", 2
		must(source.Truncate(64 << 20))
		_, err = source.WriteAt([]byte("last"), (32<<20)-4)
		must(err)
		b := make([]byte, 4)
		_, err = source.ReadAt(b, (32<<20)-4)
		must(err)
		expected = report(nil, "", b)
		expected = report(expected, "read exceeds grant window", nil)
	} else {
		expected = sample(source)
	}
	must(source.Close())
	policy := fmt.Sprintf("{\"version\":1,\"maxTransfer\":%d,\"directories\":{\"source\":\"files\"},\"writers\":{\"result\":\"out\"}}", chunk)
	must(os.WriteFile(filepath.Join(dir, "grants.json"), []byte(policy), 0600))
	run := func(entry string) *exec.Cmd {
		cmd := exec.Command("node", "--max-old-space-size=48", filepath.Join(base, entry+".cjs"), "--grants", "grants.json", "--audit-grants")
		cmd.Dir = dir
		return cmd
	}
	var errors bytes.Buffer
	cmd := run(entry)
	cmd.Stderr = &errors
	stdout, err := cmd.Output()
	if err != nil || strings.TrimSpace(string(stdout)) != "42" {
		panic(errors.String())
	}
	var audit struct{ Opened, Closed, Automatic, Active, Reads int }
	must(json.Unmarshal(errors.Bytes(), &audit))
	if audit.Opened != opened || audit.Closed != opened || audit.Active != 0 || audit.Automatic != 0 {
		panic(errors.String())
	}
	if large && audit.Reads != 513 {
		panic(errors.String())
	}
	got, err := os.ReadFile(filepath.Join(dir, "out"))
	must(err)
	if !bytes.Equal(got, expected) {
		panic(fmt.Sprintf("len=%d chunk=%d got %x want %x", len(raw), chunk, got, expected))
	}
	if large {
		msg, err := run("outside").CombinedOutput()
		if err == nil || !bytes.Contains(msg, []byte("source outside directory grant")) {
			panic(string(msg))
		}
	}
}

func main() {
	base, err := filepath.Abs(os.Args[1])
	must(err)
	for _, size := range []int{0, 1, 3, 7, 13, 14, 17, 29, 200} {
		for _, chunk := range []int{1, 5, 4096} {
			trial(base, bytes.Repeat([]byte{0x65, 0, 0xff, 0x39}, 50)[:size], chunk, false)
		}
	}
	trial(base, nil, 65536, true)
	fmt.Println("GrantFile matched os.File.ReadAt across 27 files and a 64 MiB sparse fixture, with grant cleanup and path denial")
}
