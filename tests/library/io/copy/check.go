// Verify partial file copies, cursor preservation and grant cleanup.
package main

import (
	"bytes"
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

func trial(base, entry string, n, size, chunk int) {
	data := bytes.Repeat([]byte{0, 255, 'a', 3, 4, 5, 6, 7, 8}, 10000)[:size]
	dir, err := os.MkdirTemp("", "wavelet-copy")
	must(err)
	defer os.RemoveAll(dir)
	policy := fmt.Sprintf("{\"version\":1,\"readers\":{\"source\":\"input\"},\"writers\":{\"destination\":\"out\"},\"maxTransfer\":%d}", chunk)
	must(os.WriteFile(filepath.Join(dir, "grants.json"), []byte(policy), 0600))
	must(os.WriteFile(filepath.Join(dir, "input"), data, 0600))
	r := bytes.NewReader(data)
	var expected bytes.Buffer
	copied, err := io.CopyN(&expected, r, int64(n))
	status := fmt.Sprintf("%d/", copied)
	if err != nil {
		status += err.Error()
	}
	if entry == "probe" {
		if _, err := io.CopyN(&expected, r, 1); err != nil && err != io.EOF {
			panic(err)
		}
	}
	cmd := exec.Command("node", filepath.Join(base, entry+".cjs"), "--grants", "grants.json", "--audit-grants")
	cmd.Dir = dir
	var stats bytes.Buffer
	cmd.Stderr = &stats
	out, err := cmd.Output()
	if err != nil {
		panic(stats.String())
	}
	var audit struct{ Opened, Closed, Automatic, Active, Reads, Writes int }
	must(json.Unmarshal(stats.Bytes(), &audit))
	if audit.Opened != 2 || audit.Closed != 2 || audit.Automatic != 0 || audit.Active != 0 {
		panic(stats.String())
	}
	if n == 0 && (audit.Reads != 0 || audit.Writes != 0) {
		panic("transfer on zero length")
	}
	if entry == "main" && chunk == 1 {
		if audit.Reads != min(n, len(data)+1) || audit.Writes != min(n, len(data)) {
			panic(stats.String())
		}
	}
	got, err := os.ReadFile(filepath.Join(dir, "out"))
	must(err)
	if strings.TrimSpace(string(out)) != status || !bytes.Equal(got, expected.Bytes()) {
		panic(fmt.Sprintf("%s size=%d chunk=%d expected %s got %q", entry, size, chunk, status, out))
	}
}

func main() {
	base, err := filepath.Abs(os.Args[1])
	must(err)
	count := 0
	for _, chunk := range []int{1, 7, 65536} {
		trial(base, "zero", 0, 9, chunk)
		count++
		for _, size := range []int{0, 6, 7, 8, 17} {
			trial(base, "probe", 7, size, chunk)
			count++
		}
		for _, size := range []int{0, 3, 32769, 87370, 90000} {
			trial(base, "main", 87370, size, chunk)
			count++
		}
	}
	fmt.Println("GrantCopy matched io.CopyN and closed both grants in", count, "runs")
}
