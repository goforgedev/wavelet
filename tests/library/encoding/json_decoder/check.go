// Compare the complete delivered prefix and previous successful byte
// offset with Go. No malformed record may appear in the destination.
package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"unicode/utf8"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}
func read(name string) []byte        { data, err := os.ReadFile(name); must(err); return data }
func write(name string, data []byte) { must(os.WriteFile(name, data, 0600)) }

func pretty(input []byte) []byte {
	rows := bytes.Split(bytes.TrimSuffix(input, []byte{'\n'}), []byte{'\n'})
	if len(rows) != 21 {
		panic("expected 21 live replies")
	}
	var out bytes.Buffer
	for i, row := range rows {
		if i%2 == 0 {
			out.WriteString("\r\n \t")
		}
		must(json.Indent(&out, row, "", "  "))
	}
	return out.Bytes()
}

func reference(data []byte) ([]byte, string) {
	d := json.NewDecoder(bytes.NewReader(data))
	var out bytes.Buffer
	pos, count := 0, 0
	stop := func(issue string) ([]byte, string) {
		return out.Bytes(), fmt.Sprintf("%d/%d/%s", count, pos, issue)
	}
	for {
		var raw json.RawMessage
		err := d.Decode(&raw)
		if d.InputOffset() > 16384 || (err == io.EOF && len(data) > 16384) {
			return stop("JSON input too large")
		}
		if err == io.EOF {
			return stop("")
		}
		if err != nil || !utf8.Valid(raw) || string(raw) == "\"\\uD800\"" {
			return stop("invalid JSON value")
		}
		if len(raw) > 4096 {
			return stop("JSON value too large")
		}
		if count >= 64 {
			return stop("too many values")
		}
		must(json.Compact(&out, raw))
		out.WriteByte('\n')
		count++
		pos = int(d.InputOffset())
	}
}

func trial(program, root string, data []byte, index, transfer int) []byte {
	name := fmt.Sprintf("case-%d-%d", index, transfer)
	dir := filepath.Join(root, name)
	must(os.Mkdir(dir, 0700))
	write(filepath.Join(dir, "raw"), data)
	grant := fmt.Sprintf("{\"version\":1,\"maxTransfer\":%d,\"readers\":{\"input\":\"raw\"},\"writers\":{\"output\":\"saved\"}}", transfer)
	write(filepath.Join(dir, "grants"), []byte(grant))
	cmd := exec.Command("node", program, "--grants", "grants", "--audit-grants")
	cmd.Dir = dir
	var stderr bytes.Buffer
	cmd.Stderr = &stderr
	result, err := cmd.Output()
	if err != nil {
		panic(stderr.String())
	}
	raw := read(filepath.Join(dir, "saved"))
	want, status := reference(data)
	if !bytes.Equal(raw, want) || string(result) != status+"\n" {
		panic(fmt.Sprintf("reply sequence mismatch %s: %d bytes %q wanted %d %q", name, len(raw), result, len(want), status))
	}
	var audit struct{ Opened, Closed, Active, Automatic, Reads, Writes int }
	must(json.Unmarshal(stderr.Bytes(), &audit))
	if audit.Opened != 2 || audit.Closed != 2 || audit.Active != 0 || audit.Automatic != 0 || audit.Reads < 1 ||
		(transfer == 1 && audit.Writes != len(raw)) || (len(raw) == 0 && audit.Writes != 0) {
		panic(name + " grant audit mismatch: " + stderr.String())
	}
	return raw
}

func main() {
	program, root, source := os.Args[1], os.Args[2], os.Args[3]
	classic := read(filepath.Join(source, "replies.ndjson"))
	typed := read(filepath.Join(source, "typed.ndjson"))
	exact := func(n int) []byte { return append(append([]byte{'"'}, bytes.Repeat([]byte{'x'}, n-2)...), '"') }
	inputs := [][]byte{pretty(classic), pretty(typed), nil, []byte("\n \t"), []byte("01-2.34E+5{}[]truefalse\"雪\""),
		[]byte("1\n [\n {\"key\": 2,\"key\":4} ]\n{}"), []byte(" \"x\\\"[]\" 1.2e-4true"),
		[]byte("true \n{\"broken\":} []"), []byte("[]\n\"\\uD800\"false"), []byte("1\n3e"),
		[]byte("1 {}\n\"\xf0\x9f\x8c"), []byte("[] \n\"\xf0\x9f\x8c\"{}"), []byte("[] \n\"🌍\"{}"),
		append([]byte("[]\n"), exact(4096)...), append([]byte("[]\n"), exact(4097)...),
		bytes.Repeat(exact(4096), 4), append(bytes.Repeat(exact(4096), 4), '0'),
		bytes.Repeat([]byte{' '}, 16384), bytes.Repeat([]byte{' '}, 16385),
		bytes.Repeat([]byte("[]"), 64), bytes.Repeat([]byte("[]"), 65)}
	for i, data := range inputs {
		for _, transfer := range []int{4096, 7, 1} {
			got := trial(program, root, data, i, transfer)
			if i == 0 {
				if !bytes.Equal(got, classic) {
					panic("legacy replies changed")
				}
				if transfer == 7 {
					write(filepath.Join(root, "verified.ndjson"), got)
				}
			}
			if i == 1 {
				if !bytes.Equal(got, typed) {
					panic("typed replies changed")
				}
				if transfer == 7 {
					write(filepath.Join(root, "verified-typed.ndjson"), got)
				}
			}
		}
	}
	fmt.Printf("42 live HTTP replies recovered byte-for-byte, %d granted JSON stream trials passed\n", 3*len(inputs))
}
