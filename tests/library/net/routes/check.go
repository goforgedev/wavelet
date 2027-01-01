package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"io"
	"maps"
	"net/http"
	"net/url"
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

func expected(path string, status int) map[string]any {
	if status >= 400 {
		return map[string]any{"error": true}
	}
	_, query, _ := strings.Cut(path, "?")
	values, err := url.ParseQuery(query)
	must(err)
	canonical := values.Encode()
	if canonical != "" {
		canonical = "?" + canonical
	}
	out := map[string]any{"key": values.Get("key"), "empty": values.Has("empty"), "layers": float64(len(values["layer"])), "canonical": canonical}
	values.Del("page")
	values.Set("pane", "reader")
	values.Add("layer", "Topology + places")
	out["sibling"] = "/read/" + url.PathEscape("A?B#C")
	out["next"] = "/search?" + values.Encode()
	return out
}

func main() {
	host, program := os.Args[1], os.Args[2]
	base := ""
	client := &http.Client{Timeout: 10 * time.Second}
	if os.Getenv("WVL_LIBRARY_HTTP") == "1" {
		cmd := exec.Command("node", host, program, "--port", "0")
		cmd.Stderr = os.Stderr
		stdout, err := cmd.StdoutPipe()
		must(err)
		must(cmd.Start())
		defer func() {
			client.CloseIdleConnections()
			cmd.Process.Signal(syscall.SIGTERM)
			must(cmd.Wait())
		}()
		lines := bufio.NewScanner(stdout)
		if !lines.Scan() || !strings.HasPrefix(lines.Text(), "http://127.0.0.1:") {
			panic("no local service")
		}
		base = lines.Text()
	}
	var sibling string
	n := 0
	request := func(path string, status int) string {
		n++
		var raw []byte
		if base == "" {
			cmd := exec.Command("node", host, program, "--request", "GET", path)
			cmd.Stderr = os.Stderr
			var err error
			raw, err = cmd.Output()
			if status >= 400 {
				if cmd.ProcessState.ExitCode() != 1 {
					panic("invalid route accepted")
				}
			} else {
				must(err)
			}
		} else {
			response, err := client.Get(base + path)
			must(err)
			defer response.Body.Close()
			if response.StatusCode != status {
				panic(fmt.Sprint("unexpected status ", response.StatusCode))
			}
			raw, err = io.ReadAll(response.Body)
			must(err)
		}
		var reply map[string]any
		must(json.Unmarshal(raw, &reply))
		if !maps.Equal(reply, expected(path, status)) {
			panic(fmt.Sprint(path, " received ", string(raw)))
		}
		if status == 200 {
			sibling = reply["sibling"].(string)
			return reply["next"].(string)
		}
		return ""
	}
	for _, path := range []string{
		"/read/%F0%9F%90%A2?key=A+B%2B%E6%96%87&empty=",
		"/search",
		"/search?pane=map&page=4&layer=Relief&layer=Roads&key=John+3%3A16&empty",
		"/search?key=%22quoted%22%00%2B&key=second&layer=Topology%20853%20BC&pane=world",
		"/search?key=%26%3B%3D%3F%23&%E6%96%87=2&%F0%9F%90%A2=1",
	} {
		request(request(path, 200), 200)
	}
	request(sibling+"?layer=A%2FB", 200)
	for _, q := range []string{"x=%", "x=%FF", "x=a;b", "%=1", "x=%00&y=%g0", strings.Repeat("&", 255) + "x=y"} {
		// Include a valid setting before the error, with no partial response.
		request("/search?key=good&"+q, 400)
	}
	request("/search?"+strings.Repeat("layer=x&", 255)+"key=good", 400)
	request("/other?q=missing", 404)
	if base == "" {
		fmt.Println(n, "Node one-shot links matched Go")
	} else {
		fmt.Println(n, "loopback HTTP links and statuses matched Go")
	}
}
