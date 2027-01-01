// Compare a saved Wavelet program reading a named byte stream with Go
// Scanner. Prefix each raw token with its consumed offset and length.
package main

import (
	"bufio"
	"bytes"
	"encoding/binary"
	"encoding/json"
	"fmt"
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

func reference(data []byte) ([]byte, string) {
	var out []byte
	offset := 0
	s := bufio.NewScanner(bytes.NewReader(data))
	s.Split(func(b []byte, eof bool) (int, []byte, error) {
		n, t, err := bufio.ScanLines(b, eof)
		offset += n
		return n, t, err
	})
	for s.Scan() {
		out = binary.LittleEndian.AppendUint32(out, uint32(offset))
		out = binary.LittleEndian.AppendUint32(out, uint32(len(s.Bytes())))
		out = append(out, s.Bytes()...)
	}
	if s.Err() == bufio.ErrTooLong {
		return out, "line too long"
	}
	must(s.Err())
	return out, ""
}

func trial(dir, program string, data []byte, transfer int) {
	must(os.Mkdir(dir, 0700))
	expected, issue := reference(data)
	policy := fmt.Sprintf("{\"version\":1,\"maxTransfer\":%d,\"readers\":{\"input\":\"raw\"},\"writers\":{\"output\":\"result\"}}", transfer)
	must(os.WriteFile(filepath.Join(dir, "grants.json"), []byte(policy), 0600))
	must(os.WriteFile(filepath.Join(dir, "raw"), data, 0600))
	var errlog bytes.Buffer
	cmd := exec.Command("node", program, "--grants", "grants.json", "--audit-grants")
	cmd.Dir = dir
	cmd.Stderr = &errlog
	stdout, err := cmd.Output()
	if err != nil {
		panic(errlog.String())
	}
	var report struct{ Opened, Closed, Active, Automatic, Reads int }
	must(json.Unmarshal(errlog.Bytes(), &report))
	got, err := os.ReadFile(filepath.Join(dir, "result"))
	must(err)
	if !bytes.Equal(expected, got) || strings.TrimSpace(string(stdout)) != issue {
		panic(fmt.Sprintf("input %d transfer %d expected %d bytes %q, got %d bytes %q", len(data), transfer, len(expected), issue, len(got), stdout))
	}
	if report.Opened != 2 || report.Closed != 2 || report.Active != 0 || report.Automatic != 0 || report.Reads == 0 {
		panic(errlog.String())
	}
	if transfer == 1 && issue == "" && report.Reads != len(data)+1 {
		panic(errlog.String())
	}
}

func main() {
	program, err := filepath.Abs(os.Args[1])
	must(err)
	dir, err := os.MkdirTemp("", "wavelet-grant-lines")
	must(err)
	defer os.RemoveAll(dir)
	count := 0
	for _, data := range []string{"", "\n", "\r", "α\xff\x00\r\n\n🐢\r\r\nend\r", strings.Repeat("x", 4095) + "\r\nok", strings.Repeat("y", 65535), strings.Repeat("z", 65535) + "\n", strings.Repeat("a", 65536), "keep\n" + strings.Repeat("b", 65536) + "\nignored"} {
		for _, max := range []int{1, 7, 4096} {
			trial(filepath.Join(dir, fmt.Sprint(count)), program, []byte(data), max)
			count++
		}
	}
	fmt.Println("GrantLines matched Go Scanner and closed both streams in", count, "runs")
}
