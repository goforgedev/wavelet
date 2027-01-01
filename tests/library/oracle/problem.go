package main

import (
	"encoding/json"
	"net/http"
	"strings"
)

func init() { suites["problem"] = problemCases }

func problemCases() {
	for code := -1; code <= 700; code++ {
		title := http.StatusText(code)
		check("phrase", title, code)
		if code < 400 || code >= 600 || title == "" {
			check("refused", true, code, "", 256)
			continue
		}
		for _, detail := range []string{"", "Retry later", "status=203\",\"path\":\"x", "<&>🐢文\u2028\u2029\n\v\x00"} {
			fields := map[string]any{"status": code, "title": title, "type": "about:blank"}
			if detail != "" {
				fields["detail"] = detail
			}
			want, err := json.Marshal(fields)
			if err != nil {
				panic(err)
			}
			check("body", string(want), code, detail, len(want))
			check("code", code, code, detail, len(want))
			check("refused", true, code, detail, len(want)-1)
		}
	}
	for _, one := range []string{"🐢", "<", "\x00", "a"} {
		detail := strings.Repeat(one, 4096/len(one))
		want, err := json.Marshal(map[string]any{"status": 429, "title": http.StatusText(429), "type": "about:blank", "detail": detail})
		if err != nil {
			panic(err)
		}
		check("body", string(want), 429, detail, len(want))
		check("refused", true, 429, detail+"x", 32768)
		check("refused", true, 429, detail, len(want)-1)
	}
	for _, budget := range []int{-1, 0, 32769} {
		check("refused", true, 502, "", budget)
	}
}
