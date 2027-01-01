package main

import (
	"bufio"
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"maps"
	"net"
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

func expected(path string, status int, typed bool) map[string]any {
	if status >= 400 && typed {
		detail := map[int]string{
			400: "Check the path and query.",
			404: "Choose a listed resource.",
			405: "Use a method in Allow.",
		}[status]
		return map[string]any{"type": "about:blank", "title": http.StatusText(status), "status": float64(status), "detail": detail}
	}
	if status >= 400 {
		return map[string]any{"error": true}
	}
	if path == "/read/today" {
		return map[string]any{"today": true}
	}
	if parts := strings.Split(path, "/"); len(parts) == 4 && parts[1] == "read" {
		book, err := url.PathUnescape(parts[2])
		must(err)
		chapter, err := url.PathUnescape(parts[3])
		must(err)
		return map[string]any{"book": book, "chapter": chapter}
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
	u, err := url.Parse(path)
	must(err)
	book := ""
	if strings.HasPrefix(u.Path, "/read/") {
		book = strings.TrimPrefix(u.Path, "/read/")
	}
	out["book"] = book
	out["sibling"] = "/read/" + url.PathEscape("A?B#C")
	out["next"] = "/search?" + values.Encode()
	return out
}

// Read the actual loopback response through connection close. HTTP
// clients usually hide a body sent in error on HEAD.
func wire(base string, typed bool) {
	address := strings.TrimPrefix(base, "http://")
	for _, r := range []struct {
		method, path string
		status       int
		allow, body  string
	}{
		{"HEAD", "/read/John", 200, "", ""},
		{"HEAD", "/read/John/3", 200, "", ""},
		{"HEAD", "/search?bad=%ff", 400, "", ""},
		{"HEAD", "/missing", 404, "", ""},
		{"PUT", "/read/John", 405, "GET, HEAD", "{\"error\":true}"},
		{"POST", "/search", 405, "GET, HEAD", "{\"error\":true}"},
		{"OPTIONS", "/read/today", 405, "GET, HEAD", "{\"error\":true}"},
		{"GET", "/read/today", 200, "", "{\"today\":true}"},
		{"GET", "/read/%E6%96%87/A%3FB%23C", 200, "", "{\"book\":\"文\",\"chapter\":\"A?B#C\"}"},
		{"GET", "/read/A%2FB", 400, "", "{\"error\":true}"},
		{"GET", "/read/A%5cB", 400, "", "{\"error\":true}"},
		{"GET", "/read/../search", 400, "", "{\"error\":true}"},
		{"GET", "/read/%2E%2E/search", 400, "", "{\"error\":true}"},
		{"PUT", "/missing", 404, "", "{\"error\":true}"},
	} {
		c, err := net.DialTimeout("tcp", address, 10*time.Second)
		must(err)
		must(c.SetDeadline(time.Now().Add(10 * time.Second)))
		_, err = fmt.Fprintf(c, "%s %s HTTP/1.1\r\nHost: %s\r\nConnection: close\r\n\r\n", r.method, r.path, address)
		must(err)
		response, err := io.ReadAll(c)
		c.Close()
		must(err)
		_, tail, ok := bytes.Cut(response, []byte("\r\n\r\n"))
		if !ok || (r.method == "HEAD" && len(tail) != 0) {
			panic("unexpected HEAD bytes")
		}
		message, err := http.ReadResponse(bufio.NewReader(bytes.NewReader(response)), &http.Request{Method: r.method})
		must(err)
		data, err := io.ReadAll(message.Body)
		message.Body.Close()
		must(err)
		if typed && r.status >= 400 && r.method != "HEAD" {
			want, err := json.Marshal(expected(r.path, r.status, true))
			must(err)
			r.body = string(want)
		}
		if message.Header.Get("Content-Type") != "application/json; charset=utf-8" {
			panic("unexpected response type")
		}
		if message.StatusCode != r.status || message.Header.Get("Allow") != r.allow || string(data) != r.body {
			panic(fmt.Sprintf("%+v returned %d %q %q", r, message.StatusCode, message.Header.Get("Allow"), data))
		}
	}
	fmt.Println("14 raw HTTP checks passed, including empty HEAD messages and 405 Allow")
}

func main() {
	host, program := os.Args[1], os.Args[2]
	typed := len(os.Args) > 4 && os.Args[4] == "problem"
	fmt.Println("Testing problem format", typed)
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
	var replies bytes.Buffer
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
		want := expected(path, status, typed)
		exact, err := json.Marshal(want)
		must(err)
		if base == "" {
			exact = append(exact, '\n')
		}
		if !bytes.Equal(raw, exact) || !maps.Equal(reply, want) {
			panic(fmt.Sprint(path, " received ", string(raw)))
		}
		replies.Write(bytes.TrimSuffix(raw, []byte("\n")))
		replies.WriteByte('\n')
		if status == 200 && reply["next"] != nil {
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
		"/search?key=%3Cscript%3E%26%0A%5Cu000a%E2%80%A8%E2%80%A9",
		"/search?key=%26%3B%3D%3F%23&%E6%96%87=2&%F0%9F%90%A2=1",
	} {
		request(request(path, 200), 200)
	}
	request(sibling+"?layer=A%2FB", 200)
	request("/read/today", 200)
	request("/read/%E6%96%87/A%3FB%23C", 200)
	for _, q := range []string{"x=%", "x=%FF", "x=a;b", "%=1", "x=%00&y=%g0", strings.Repeat("&", 255) + "x=y"} {
		// Include a valid setting before the error, with no partial response.
		request("/search?key=good&"+q, 400)
	}
	request("/search?"+strings.Repeat("layer=x&", 255)+"key=good", 400)
	request("/other?q=missing", 404)
	if len(os.Args) > 3 {
		must(os.WriteFile(os.Args[3], replies.Bytes(), 0600))
	}
	if base == "" {
		fmt.Println(n, "Node one-shot links matched Go")
	} else {
		fmt.Println(n, "loopback HTTP links and statuses matched Go")
		wire(base, typed)
	}
}
