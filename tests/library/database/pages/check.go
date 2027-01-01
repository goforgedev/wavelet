package main

import (
	"bufio"
	"bytes"
	"database/sql"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"os/exec"
	"strings"
	"syscall"
	"time"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

type Item map[string]any

func item(name, amount, featured any) Item {
	var s sql.NullString
	var n sql.NullInt64
	var f sql.NullBool
	must(s.Scan(name))
	must(n.Scan(amount))
	must(f.Scan(featured))
	a, err := s.Value()
	must(err)
	b, err := n.Value()
	must(err)
	c, err := f.Value()
	must(err)
	return Item{"name": a, "amount": b, "featured": c}
}

func exercise(db bool) {
	host, program := os.Args[1], os.Args[2]
	args := []string{host, program}
	if db {
		args = append(args, "--db", "catalog="+os.Args[3])
	}
	base := ""
	client := http.Client{Timeout: 10 * time.Second}
	if os.Getenv("WVL_LIBRARY_HTTP") == "1" {
		cmd := exec.Command("node", append(args, "--port", "0")...)
		cmd.Stderr = os.Stderr
		stdout, err := cmd.StdoutPipe()
		must(err)
		must(cmd.Start())
		defer func() { client.CloseIdleConnections(); cmd.Process.Signal(syscall.SIGTERM); must(cmd.Wait()) }()
		lines := bufio.NewScanner(stdout)
		if !lines.Scan() || !strings.HasPrefix(lines.Text(), "http://127.0.0.1:") {
			panic("no loopback listener")
		}
		base = lines.Text()
	}
	count := 0
	check := func(path string, status int, expected any) {
		count++
		if status >= 400 {
			expected = map[string]any{"type": "about:blank", "title": http.StatusText(status), "status": status}
		}
		want, err := json.Marshal(expected)
		must(err)
		var out []byte
		if base == "" {
			cmd := exec.Command("node", append(args, "--request", "GET", path)...)
			out, err = cmd.Output()
			if status >= 400 {
				if cmd.ProcessState.ExitCode() != 1 {
					panic("expected failed request")
				}
			} else {
				must(err)
			}
			want = append(want, '\n')
		} else {
			r, err := client.Get(base + path)
			must(err)
			out, err = io.ReadAll(r.Body)
			must(err)
			must(r.Body.Close())
			if r.StatusCode != status || r.Header.Get("Content-Type") != "application/json; charset=utf-8" {
				panic(fmt.Sprint("unexpected status or type for ", path))
			}
		}
		if !bytes.Equal(want, out) {
			panic(fmt.Sprintf("%s: got %.256q want %.256q", path, out, want))
		}
	}
	if db {
		first := item("文 🐢 <tag>", "+9223372036854775807", "True")
		single := item("A \"quote\"", nil, "false")
		all := []Item{first, item("", "0", "0"), item(nil, nil, nil), item("null", "-9223372036854775808", "1")}
		check("/items?group=all", 200, all)
		check("/items?group=single", 200, []Item{single})
		check("/first?group=all", 200, first)
		check("/first?group=invalid", 200, first)
		check("/one?group=single", 200, single)
		check("/items?group=missing", 200, []Item{})
		check("/items?group=all%27", 200, []Item{})
		check("/one?group=missing", 404, nil)
		check("/first?group=missing", 404, nil)
		check("/one?group=all", 409, nil)
		check("/items?group=invalid", 500, nil)
		check("/items?group=malformed", 500, nil)
		check("/items?group=long", 500, nil)
		check("/items?group=too-many", 409, nil)
		check("/items?group=all", 200, all)
	} else {
		check("/items?group=all", 503, nil)
	}
	fmt.Println(count, "SQLite responses matched Go nullable scans, JSON and service status, attached =", db)
}

func main() { exercise(true); exercise(false) }
