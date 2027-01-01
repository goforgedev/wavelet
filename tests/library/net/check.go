package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

func trial(dir, program string, raw []byte, expected string, max int, accept bool) {
	// Keep the misleading extension for every sample. Only bytes matter.
	must(os.Mkdir(dir, 0700))
	write := func(name string, data []byte) {
		must(os.WriteFile(filepath.Join(dir, name), data, 0600))
	}
	write("asset.png", raw)
	write("expected", []byte(expected))
	write("settings.json", []byte(fmt.Sprintf(
		"{\"version\":1,\"readers\":{\"source\":\"asset.png\",\"claim\":\"expected\"},\"writers\":{\"out\":\"prefix\"},\"maxTransfer\":%d}", max)))
	cmd := exec.Command("node", program, "--grants", "settings.json", "--audit-grants")
	var audit bytes.Buffer
	cmd.Dir = dir
	cmd.Stderr = &audit
	out, err := cmd.Output()
	if err != nil {
		panic(audit.String())
	}
	var a struct{ Opened, Closed, Active, Automatic, Reads, Writes int }
	must(json.Unmarshal(audit.Bytes(), &a))
	header := raw[:min(len(raw), 512)]
	kind := http.DetectContentType(raw)
	next := "EOF"
	if len(raw) > 512 {
		next = strconv.Itoa(int(raw[512]))
	}
	tag := "refused"
	opened := 2
	written, err := os.ReadFile(filepath.Join(dir, "prefix"))
	if accept {
		tag = "match"
		opened++
		must(err)
		if !bytes.Equal(written, header) || kind != expected || a.Writes < 1 {
			panic("invalid sample")
		}
	} else if !os.IsNotExist(err) || a.Writes != 0 {
		panic("output on mismatch")
	}
	if a.Opened != opened || a.Closed != opened || a.Active != 0 || a.Automatic != 0 {
		panic(audit.String())
	}
	// One extra read on the source proves the cursor position. The
	// claim uses readBounded, which stops at EOF or byte 97.
	readCalls := (min(len(expected), 97)+max-1)/max + (len(header)+max-1)/max + 1
	if len(expected) < 97 {
		readCalls++
	}
	if len(header) < 512 {
		readCalls++
	}
	if a.Reads != readCalls {
		panic(fmt.Sprintf("%d reads expected, %s", readCalls, audit.String()))
	}
	want := tag + " " + next + " " + kind
	if strings.TrimSpace(string(out)) != want {
		panic(fmt.Sprintf("expected %s got %s", want, out))
	}
}

func main() {
	dir, program := os.Args[1], os.Args[2]
	runs := 0
	sample := func(data []byte, claim string, transfer int, accept bool) {
		trial(filepath.Join(dir, fmt.Sprint(runs)), program, data, claim, transfer, accept)
		runs++
	}
	for _, file := range os.Args[3:] {
		data, err := os.ReadFile(file)
		must(err)
		kind := http.DetectContentType(data)
		if kind == "application/octet-stream" || len(data) == 0 {
			panic("expected identifiable artifact: " + file)
		}
		wrong := "image/png"
		if kind == wrong {
			wrong = "image/webp"
		}
		sample(data, kind, 4096, true)
		sample(data, kind, 1, true)
		sample(data, wrong, 7, false)
		fmt.Println(filepath.Base(file), kind, "rejected claim", wrong)
	}
	for _, width := range []int{0, 1, 36, 511, 512, 513, 2048} {
		line := bytes.Repeat([]byte{'a'}, width)
		sample(line, http.DetectContentType(line), 7, width != 0)
		if width >= 1 {
			line[width-1] = 0
			sample(line, "text/plain; charset=utf-8", 7, width > 512)
		}
	}
	sample([]byte{0, 1, 2}, "application/octet-stream", 7, false)
	sample([]byte("a"), strings.Repeat("a", 97), 7, false)
	fmt.Println(runs, "bounded granted header checks passed")
}
