// Exercise real named grants and compare the entire accepted prefix,
// byte counts, diagnostic positions and bounded transfer count with Go.
package main

import (
	"bufio"
	"bytes"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"unicode/utf8"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

type source struct {
	data       *bytes.Reader
	max, reads int
}

func (r *source) Read(p []byte) (int, error) {
	if len(p) > r.max {
		p = p[:r.max]
	}
	r.reads++
	return r.data.Read(p)
}

// Go's JSON scanner permits malformed Unicode, so the strict Wavelet
// cases below have independent expected diagnostics.
func diagnostic(b []byte) (int, string) {
	switch string(b) {
	case "", "   ", "[1,", "[1,]":
		return len(bytes.TrimSuffix(b, []byte("]"))), "expected JSON value"
	case "true false":
		return 5, "trailing data"
	case "\"unterminated":
		return len(b), "unclosed string"
	case "\"\\uD800\"":
		return 7, "expected low surrogate"
	}
	if !utf8.Valid(b) {
		return 1, "invalid UTF-8"
	}
	panic("unrecognized syntax case")
}

func reference(data []byte, transfer int) ([]byte, string, int) {
	r := source{data: bytes.NewReader(data), max: transfer}
	s := bufio.NewScanner(&r)
	s.Buffer(make([]byte, 4096), 4096)
	offset, count, advanced := 0, 0, 0
	s.Split(func(v []byte, eof bool) (int, []byte, error) {
		n, t, err := bufio.ScanLines(v, eof)
		advanced = n
		return n, t, err
	})
	var output bytes.Buffer
	finish := func(pos int, issue string) ([]byte, string, int) {
		return output.Bytes(), fmt.Sprintf("%d/%d/%d/%s", count, output.Len(), pos, issue), r.reads
	}
	for s.Scan() {
		if count >= 1024 {
			return finish(offset, "JSON Lines record budget exceeded")
		}
		var compact bytes.Buffer
		raw := s.Bytes()
		if err := json.Compact(&compact, raw); err != nil || !utf8.Valid(raw) || string(raw) == "\"\\uD800\"" {
			pos, issue := diagnostic(raw)
			return finish(offset+pos, issue)
		}
		if output.Len()+compact.Len()+1 > 65536 {
			return finish(offset, "JSON Lines output budget exceeded")
		}
		count++
		offset += advanced
		output.Write(compact.Bytes())
		output.WriteByte('\n')
	}
	if s.Err() == bufio.ErrTooLong {
		return finish(offset, "line too long")
	}
	must(s.Err())
	return finish(offset, "")
}

func trial(dir, program string, data []byte, transfer int) {
	expected, status, reads := reference(data, transfer)
	must(os.Mkdir(dir, 0700))
	config := fmt.Sprintf("{\"version\":1,\"maxTransfer\":%d,\"readers\":{\"input\":\"raw\"},\"writers\":{\"output\":\"result\"}}", transfer)
	must(os.WriteFile(filepath.Join(dir, "grants"), []byte(config), 0600))
	must(os.WriteFile(filepath.Join(dir, "raw"), data, 0600))
	cmd := exec.Command("node", program, "--grants", "grants", "--audit-grants")
	cmd.Dir = dir
	var report bytes.Buffer
	cmd.Stderr = &report
	stdout, err := cmd.Output()
	if err != nil {
		panic(report.String())
	}
	var audit struct{ Opened, Closed, Automatic, Active, Reads, Writes int }
	must(json.Unmarshal(report.Bytes(), &audit))
	got, err := os.ReadFile(filepath.Join(dir, "result"))
	must(err)
	if !bytes.Equal(expected, got) || strings.TrimSpace(string(stdout)) != status {
		panic(fmt.Sprintf("case %s transfer %d: expected %d bytes and %q, got %d bytes and %q", dir, transfer, len(expected), status, len(got), stdout))
	}
	if audit.Opened != 2 || audit.Closed != 2 || audit.Automatic != 0 || audit.Active != 0 || audit.Reads < 1 ||
		(transfer == 1 && (audit.Reads != reads || audit.Writes != len(expected))) {
		panic(fmt.Sprintf("case %s: expected %d single-byte reads and %d writes: %s", dir, reads, len(expected), report.String()))
	}
}

func main() {
	program := os.Args[1]
	emitted, err := os.ReadFile(os.Args[2])
	must(err)
	if bytes.Count(emitted, []byte{'\n'}) != 648 {
		panic("expected the real TextListCase corpus")
	}
	record := func(n int) []byte { return []byte("\"" + strings.Repeat("a", n-3) + "\"\n") }
	full := bytes.Repeat(record(4096), 16)
	cases := [][]byte{
		nil, []byte("true"), []byte("false\r"), []byte("1\r\n 2 \n[ \"🐢\",null ]"),
		[]byte("{\"a\":1,\"a\":2}\n-2.00e+0001\r\n\"\\uD83D\\uDC22\"\n"),
		record(4096), record(4097), record(4097)[:4096], full, append(bytes.Clone(full), '1'),
		bytes.Repeat([]byte("0\n"), 1024), bytes.Repeat([]byte("0\n"), 1025), emitted,
	}
	for _, bad := range []string{"", "   ", "true false", "[1,", "[1,]", "\"\\uD800\"", "\"unterminated", "\"\xff\""} {
		cases = append(cases, []byte(" 1 \r\n"+bad+"\n"+strings.Repeat("x", 8192)+"\n"))
	}
	for i, data := range cases {
		for _, transfer := range []int{1, 7, 4096} {
			trial(filepath.Join(filepath.Dir(program), fmt.Sprintf("case-%d-%d", i, transfer)), program, data, transfer)
		}
	}
	fmt.Printf("JSON Lines matched %d grant runs including 648 live oracle records\n", len(cases)*3)
}
