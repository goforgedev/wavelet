// Compare a saved Wavelet program reading a named byte stream with Go
// Scanner. Prefix each raw token with its consumed offset and length.
package main

import (
	"bufio"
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

func lines(data []byte, transfer int) ([]byte, string, int) {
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
		return out, "line too long", 0
	}
	must(s.Err())
	if transfer == 1 {
		return out, "", len(data) + 1
	}
	return out, "", 0
}

type restricted struct {
	r               *bytes.Reader
	transfer, reads int
}

func (r *restricted) Read(p []byte) (int, error) {
	r.reads++
	if len(p) > r.transfer {
		p = p[:r.transfer]
	}
	return r.r.Read(p)
}

func blocks(data []byte, transfer int) ([]byte, string, int) {
	r := &restricted{r: bytes.NewReader(data), transfer: transfer}
	var out []byte
	add := func(b []byte, status string) {
		out = append(out, status...)
		out = append(out, '\n')
		out = binary.LittleEndian.AppendUint32(out, uint32(len(b)))
		out = append(out, b...)
	}
	result := func(b []byte, n int, err error) {
		msg := ""
		if err != nil {
			msg = err.Error()
		}
		add(b[:n], msg)
	}
	atLeast := func(size, minimum int) {
		b := make([]byte, size)
		n, err := io.ReadAtLeast(r, b, minimum)
		result(b, n, err)
	}
	full := func(size int) {
		b := make([]byte, size)
		n, err := io.ReadFull(r, b)
		result(b, n, err)
	}
	atLeast(1, 2)
	full(0)
	atLeast(7, 0)
	atLeast(7, 3)
	full(4)
	raw, err := io.ReadAll(io.LimitReader(r, 8))
	must(err)
	if len(raw) > 7 {
		add(nil, "input too long")
	} else {
		add(raw, "")
	}
	full(2)
	return out, "", r.reads
}

type comparison func([]byte, int) ([]byte, string, int)

func trial(dir, program string, data []byte, transfer int, reference comparison) {
	must(os.Mkdir(dir, 0700))
	expected, issue, reads := reference(data, transfer)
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
	if reads > 0 && report.Reads != reads {
		panic(errlog.String())
	}
}

// A lone "!" ends the stream at the current token. One case puts an
// oversized line after it to check that the next record is never requested.
type iterator func(io.Reader, bool, func([]byte) bool) string

var lineIterator iterator = scanTokens
var iteratorName = "Go Scanner"

func scanTokens(r io.Reader, text bool, yield func([]byte) bool) string {
	s := bufio.NewScanner(r)
	for s.Scan() {
		if !yield(s.Bytes()) {
			return "stopped"
		}
	}
	if s.Err() == bufio.ErrTooLong {
		return "line too long"
	}
	must(s.Err())
	return ""
}

func callbacks(text bool) comparison {
	return func(data []byte, transfer int) ([]byte, string, int) {
		var result []byte
		r := &restricted{r: bytes.NewReader(data), transfer: transfer}
		status := lineIterator(r, text, func(b []byte) bool {
			result = binary.LittleEndian.AppendUint32(result, uint32(len(b)))
			result = append(result, b...)
			return !bytes.Equal(b, []byte("!"))
		})
		reads := 0
		if transfer == 1 {
			reads = r.reads
		}
		return result, status, reads
	}
}

func visitChecks(dir string) {
	checked := 0
	cases := []string{
		"", "\n\n", "a\r\n\n🐢\r\r\nend\r", "\r", "\x00\n\r\n!", "!\n" + strings.Repeat("x", 65536),
		"head\n" + strings.Repeat("x", 65536), "\xff\x00\r\n\n\xf0\x9f",
	}
	for i, program := range os.Args[3:5] {
		path, err := filepath.Abs(program)
		must(err)
		text := i == 1
		for k, s := range cases {
			if text && k == len(cases)-1 {
				continue
			}
			for _, limit := range []int{1, 4096} {
				trial(filepath.Join(dir, fmt.Sprintf("visitor-%d", checked)), path, []byte(s), limit, callbacks(text))
				checked++
			}
		}
	}
	fmt.Println("GrantLines callbacks matched", iteratorName, "in", checked, "runs")
}

func main() {
	program, err := filepath.Abs(os.Args[1])
	must(err)
	dir, err := os.MkdirTemp("", "wavelet-grant-lines")
	must(err)
	defer os.RemoveAll(dir)
	visitChecks(dir)
	count := 0
	lineCases := []string{"", "\n", "\r", "α\xff\x00\r\n\n🐢\r\r\nend\r", strings.Repeat("x", 4095) + "\r\nok", strings.Repeat("y", 65535), strings.Repeat("z", 65535) + "\n", strings.Repeat("a", 65536), "keep\n" + strings.Repeat("b", 65536) + "\nignored"}
	for _, data := range lineCases {
		for _, max := range []int{1, 7, 4096} {
			trial(filepath.Join(dir, fmt.Sprint(count)), program, []byte(data), max, lines)
			count++
		}
	}
	fmt.Println("GrantLines matched Go Scanner and closed both streams in", count, "runs")
	other, err := filepath.Abs(os.Args[2])
	must(err)
	checked := 0
	for _, n := range []int{0, 1, 3, 5, 7, 10, 13, 14, 17, 18, 19, 21} {
		for _, max := range []int{1, 4, 4096} {
			trial(filepath.Join(dir, fmt.Sprint(count+checked)), other, bytes.Repeat([]byte{0, 255, 1, 123}, 6)[:n], max, blocks)
			checked++
		}
	}
	fmt.Println("GrantRead matched Go transfers, offsets and read counts in", checked, "runs")
}
