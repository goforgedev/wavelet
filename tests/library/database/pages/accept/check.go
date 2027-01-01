// Exercise optional Accept access on a persistent connection. Check the
// existing endpoint independently so an ignored preference stays ignored.
package main

import (
	"bufio"
	"fmt"
	"io"
	"mime"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"time"
)

func require(ok bool, format string, args ...any) {
	if !ok {
		panic(fmt.Sprintf(format, args...))
	}
}

func ck(err error) {
	if err != nil {
		panic(err)
	}
}

func exercise(module string) int {
	root := os.Args[2]
	cmd := exec.Command("node", os.Args[1], filepath.Join(root, module+".mjs"), "--db", "catalog="+filepath.Join(root, "items.db"), "--port", "0")
	cmd.Stderr = os.Stderr
	out, err := cmd.StdoutPipe()
	ck(err)
	ck(cmd.Start())
	defer func() { cmd.Process.Signal(syscall.SIGTERM); ck(cmd.Wait()) }()
	lines := bufio.NewScanner(out)
	require(lines.Scan() && strings.HasPrefix(lines.Text(), "http://127.0.0.1:"), "expected loopback listener")
	client := http.Client{Timeout: 10 * time.Second}
	defer client.CloseIdleConnections()
	n := 0
	send := func(method, path string, status int, vary, body string, accept ...string) {
		n++
		req, err := http.NewRequest(method, lines.Text()+path, nil)
		ck(err)
		req.Header.Set("Cookie", "test=ignored")
		req.Header.Set("X-Accept", "ignored")
		for _, header := range accept {
			req.Header.Add("Accept", header)
		}
		resp, err := client.Do(req)
		ck(err)
		got, err := io.ReadAll(resp.Body)
		ck(err)
		ck(resp.Body.Close())
		require(resp.StatusCode == status, "%s %s %d: status %d want %d", module, path, n, resp.StatusCode, status)
		require(strings.Join(resp.Header.Values("Vary"), ",") == vary, "%s %s %d: unexpected Vary %q", module, path, n, resp.Header.Values("Vary"))
		media, params, err := mime.ParseMediaType(resp.Header.Get("Content-Type"))
		ck(err)
		require(media == "application/json" && params["charset"] == "utf-8", "unexpected JSON type")
		if method == "HEAD" {
			body = ""
		} else if status >= 400 && body == "" {
			body = fmt.Sprintf("{\"status\":%d,\"title\":%q,\"type\":\"about:blank\"}", status, http.StatusText(status))
		}
		require(string(got) == body, "%s %s %d: body %.256q want %.256q", module, path, n, got, body)
	}
	path := "/items?group=missing"
	switch module {
	case "catalog":
		send("GET", path, 200, "", "[]", "image/jpeg")
		send("HEAD", path, 200, "", "", "*/*;q=0")
		send("GET", "/unknown", 404, "", "", "bogus")
	case "negotiated":
		send("GET", path, 200, "Accept", "[]")
		send("GET", path, 406, "Accept", "", "")
		send("GET", path, 200, "Accept", "[]", "APPLICATION/JSON;Charset=\"utf-8\"")
		send("GET", path, 406, "Accept", "", "application/json; charset=iso-8859-1")
		send("GET", path, 406, "Accept", "", "text/html, application/xml")
		send("GET", path, 406, "Accept", "", "*/*", "application/json;q=0")
		send("GET", path, 200, "Accept", "[]", "text/html", "application/*;q=0.001")
		send("GET", path, 400, "Accept", "", "application/json;q=1.1")
		send("GET", path, 400, "Accept", "", "*/*;q=1;Q=0")
		send("GET", path, 400, "Accept", "", "text/html;x=\"unterminated")
		send("GET", path, 400, "Accept", "", strings.Repeat("a", 1023)+"/b")
		send("GET", path, 200, "Accept", "[]", "text/plain;x=\"a,b\", */*")
		send("HEAD", path, 406, "Accept", "", "*/*;q=0")
		send("HEAD", path, 200, "Accept", "", "*/*")
		send("GET", "/items?group=invalid", 500, "Accept", "", "*/*")
		send("GET", "/items?group=invalid", 406, "Accept", "", "text/plain")
		send("GET", "/first?group=missing", 404, "Accept", "", "application/json")
		send("GET", path, 200, "Accept", "[]")
	case "late":
		send("GET", "/read", 200, "Accept", "\"missing\"")
		send("GET", "/read", 200, "Accept", "\"\"", "")
		send("GET", "/read", 200, "Accept", "\"text/xml, text/plain\"", "text/xml", "text/plain")
		for _, path := range []string{"/throw", "/invalid"} {
			send("GET", path, 500, "Accept", "{\"error\":\"invalid service response\"}", "text/plain")
			send("HEAD", path, 500, "Accept", "", "text/plain")
			send("GET", "/skip", 200, "", "null", "text/plain")
			send("GET", "/read", 200, "Accept", "\"missing\"")
		}
	}
	return n
}

func main() {
	fmt.Println(exercise("catalog")+exercise("negotiated")+exercise("late"), "HTTP requests checked for Accept, Vary, errors, isolation and HEAD")
}
