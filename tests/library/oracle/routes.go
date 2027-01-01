package main

import (
	"fmt"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
)

func init() { suites["routes"] = routeTests }

type rule struct{ method, path, id string }

func installRule(m *http.ServeMux, r rule) (ok bool) {
	defer func() {
		if recover() != nil {
			ok = false
		}
	}()
	m.HandleFunc(strings.TrimSpace(r.method+" "+r.path), func(w http.ResponseWriter, req *http.Request) {
		w.Header().Set("Picked", r.id)
		w.Header().Set("Value", req.PathValue("id"))
	})
	return true
}

func addRule(q any, r rule) any { return invoke("register", q, r.method, r.path, r.id) }

func exerciseRoutes(table []rule) {
	mux := http.NewServeMux()
	q := invoke("empty", []any{}...)
	for _, r := range table {
		if !installRule(mux, r) {
			panic(r)
		}
		q = addRule(q, r)
	}
	check("issue", "", q)
	for _, method := range []string{"GET", "HEAD", "PATCH", "POST", "PUT", "OPTIONS", "DELETE"} {
		for _, path := range []string{"/", "/health", "/read/John", "/read/", "/read/now", "/read/%6Eow", "/read/John/3", "/read/now/3", "/read/%F0%9F%90%A2", "/read/A%3FB%23C", "/read/a+b", "/read/%7Bdata%7D", "/library/", "/other"} {
			recorder := httptest.NewRecorder()
			mux.ServeHTTP(recorder, httptest.NewRequest(method, path, nil))
			if recorder.Code >= 300 && recorder.Code < 400 {
				panic("outside redirect-free profile")
			}
			got := invoke("dispatch", q, method, path)
			check("Match_status", recorder.Code, got)
			check("Match_id", recorder.Header().Get("Picked"), got)
			check("Match_allow", recorder.Header().Get("Allow"), got)
			check("pathValue", recorder.Header().Get("Value"), got, "id")
		}
	}
}

func routeTests() {
	list := []rule{
		{"GET", "/read/{id}", "r"}, {"GET", "/read/now", "current"},
		{"HEAD", "/read/now", "head"}, {"POST", "/read/{id}", "write"},
		{"", "/health", "health"}, {"GET", "/{$}", "root"},
		{"GET", "/read/{id}/{chapter}", "chapter"},
		{"GET", "/library/{$}", "home"},
	}
	exerciseRoutes(list)
	slices.Reverse(list)
	exerciseRoutes(list)
	exerciseRoutes([]rule{
		{"", "/{kind}/{id}", "any"}, {"GET", "/read/{id}", "r"},
		{"GET", "/read/%7Bdata%7D", "brace"}, {"HEAD", "/read/%7Bdata%7D", "head"},
		{"GET", "/read/{$}", "slash"}, {"", "/read/{id}/3", "t"},
	})
	var cases []rule
	for _, method := range []string{"", "HEAD", "GET", "POST"} {
		for _, path := range []string{"/a/b", "/a/{id}", "/{x}/b", "/{x}/{y}", "/a/{$}", "/a/%62", "/a/{other}", "/a/b/c", "/a/c"} {
			cases = append(cases, rule{method, path, "candidate"})
		}
	}
	for _, a := range cases {
		one := addRule(invoke("empty", []any{}...), a)
		for _, b := range cases {
			m := http.NewServeMux()
			if !installRule(m, a) {
				panic("invalid first rule")
			}
			text := ""
			if !installRule(m, b) {
				text = "conflicting routes"
			}
			check("issue", text, addRule(one, b))
		}
	}
	for _, path := range []string{"/", "/x/", "/x/{n...}", "/x/{a}/{a}", "/x/{n!}", "/x/{1}", "/x/{}/a", "/a//b", "host/path", "/x/{$}/b", "/{q", "/a%2fb", "/%2e", "/a b", "/a/../c"} {
		check("issue", "invalid pattern", addRule(invoke("empty", []any{}...), rule{"GET", path, "id"}))
	}
	single := addRule(invoke("empty", []any{}...), rule{"GET", "/read/{id}", "reader"})
	for _, path := range []string{"/read/a%2fb", "/read/%2e%2e", "/read/%5C", "/read//x", "/read/./x", "/read/x?q=v", "/read/x#v", "/read/文", "/read/%ff", "", "local"} {
		q := invoke("dispatch", single, "GET", path)
		check("Match_status", 400, q)
		check("pathValue", "", q, "id")
	}
	for _, method := range []string{"CONNECT", "get", "-X", "X ", "X,Y", strings.Repeat("A", 33)} {
		check("issue", "invalid rule", addRule(invoke("empty", []any{}...), rule{method, "/test", "t"}))
	}
	q := invoke("empty", []any{}...)
	for i := range 16 {
		m := fmt.Sprintf("X%031d", i)
		q = addRule(q, rule{m, "/x", "item"})
	}
	check("issue", "Allow limit", q)
	check("Match_status", 500, invoke("dispatch", q, "GET", "/x"))
}
