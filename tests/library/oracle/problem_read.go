package main

import (
	"bytes"
	"encoding/json"
	"net/http"
	"strings"
	"unicode/utf8"
)

func init() { suites["problem_read"] = problemReads }

// encoding/json handles field values and number spelling. The rest is
// the exact wire profile emitted by HttpProblem.prepare. The companion
// reader rejects ambiguous keys and extensions.
func problemFields(data []byte, transport int) (int, string) {
	if len(data) > 32768 || !utf8.Valid(data) {
		return 0, ""
	}
	var fields map[string]json.RawMessage
	if json.Unmarshal(data, &fields) != nil || len(fields) < 3 || len(fields) > 4 {
		return 0, ""
	}
	d := json.NewDecoder(bytes.NewReader(data))
	if _, err := d.Token(); err != nil {
		panic(err)
	}
	seen := map[string]bool{}
	for d.More() {
		key, err := d.Token()
		if err != nil {
			panic(err)
		}
		k := key.(string)
		if seen[k] {
			return 0, ""
		}
		seen[k] = true
		var raw json.RawMessage
		if err := d.Decode(&raw); err != nil {
			panic(err)
		}
	}
	var code int64
	var name, title, detail string
	if json.Unmarshal(fields["status"], &code) != nil || code < 400 || code > 599 || code != int64(transport) ||
		json.Unmarshal(fields["type"], &name) != nil || name != "about:blank" ||
		json.Unmarshal(fields["title"], &title) != nil || title == "" || title != http.StatusText(transport) {
		return 0, ""
	}
	if len(fields) == 4 && (json.Unmarshal(fields["detail"], &detail) != nil || len(detail) == 0 || len(detail) > 4096) {
		return 0, ""
	}
	return transport, detail
}

func checkProblem(data []byte, transport int) {
	code, detail := problemFields(data, transport)
	read := invoke("readProblem", zlibWrap(data), transport)
	check("accepted", code != 0, read)
	check("status", code, read)
	check("detail", detail, read)
}

func problemReads() {
	body := func(code int, detail string) []byte {
		fields := map[string]any{"type": "about:blank", "status": code, "title": http.StatusText(code)}
		if detail != "" {
			fields["detail"] = detail
		}
		data, err := json.Marshal(fields)
		if err != nil {
			panic(err)
		}
		return data
	}
	for code := 399; code <= 600; code++ {
		plain := body(code, "")
		checkProblem(plain, code)
		checkProblem(plain, code+1)
		const detail = "Retry \"later\". <user>\n\u0000🌍"
		checkProblem(body(code, detail), code)
		check("roundTrip", code >= 400 && code < 600 && http.StatusText(code) != "", code, detail)
	}
	for _, s := range []string{
		`{"status":400,"title":"Bad Request","type":"about:blank"}`,
		`{"\u0073tatus":400,"title":"Bad Request","type":"about:blank"}`,
		`{"status":400,"title":"Bad Request","type":"about:blank","detail":""}`,
		`{"status":400,"title":"Bad Request","type":"about:blank","detail":null}`,
		`{"status":400,"title":"Bad Request","type":"about:blank","detail":[]}`,
		`{"status":400,"title":"Bad Request","type":"about:blank","unrelated":"x"}`,
		`{"status":400,"title":"Bad Request","type":"about:blank","detail":"x","unrelated":1}`,
		`{"status":400,"title":"Bad Request","type":"about:blank","\u0073tatus":400}`,
		`{"STATUS":400,"title":"Bad Request","type":"about:blank"}`,
		`{"status":"400","title":"Bad Request","type":"about:blank"}`,
		`{"status":400,"title":"Bad Request"}`,
		`{"status":400,"title":"Not Found","type":"about:blank"}`,
		`{"status":400,"title":"Bad Request","type":"about:custom"}`,
		`{"status":400.0,"title":"Bad Request","type":"about:blank"}`,
		`{"status":4e2,"title":"Bad Request","type":"about:blank"}`,
		`{"status":9223372036854775808,"title":"Bad Request","type":"about:blank"}`,
		`{"status":400,"title":"Bad Request","type":"about:blank"}null`,
		`null`, `[]`, `{"error":true}`, `{"status":`,
	} {
		checkProblem([]byte(s), 400)
	}
	for _, s := range []string{"x", "🐢", "\x00"} {
		exact := strings.Repeat(s, 4096/len(s))
		checkProblem(body(404, exact), 404)
		checkProblem(body(404, exact+"x"), 404)
	}
	data := body(400, "")
	checkProblem(append(data, bytes.Repeat([]byte(" "), 32768-len(data))...), 400)
	checkProblem(append(data, bytes.Repeat([]byte(" "), 32769-len(data))...), 400)
}
