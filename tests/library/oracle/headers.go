package main

import (
	"net/http"
	"net/textproto"
	"slices"
	"strings"
)

func init() { suites["headers"] = headerCases }

func checkHeaderRow(key, alias, a, b string) {
	h := make(http.Header)
	m := make(textproto.MIMEHeader)
	// Exercise both Go surfaces, preserving invalid-key spelling.
	if http.CanonicalHeaderKey(key) != textproto.CanonicalMIMEHeaderKey(key) {
		panic("disagreeing Go canonical forms")
	}
	check("canonical", textproto.CanonicalMIMEHeaderKey(key), key)
	check("trimString", textproto.TrimString(a), a)
	checkState := func(z any) {
		check("count", len(h), z)
		for _, name := range []string{key, alias} {
			if h.Get(name) != m.Get(name) || !slices.Equal(h.Values(name), m.Values(name)) {
				panic("disagreeing Go headers")
			}
			_, ok := h[http.CanonicalHeaderKey(name)]
			check("has", ok, z, name)
			check("get", h.Get(name), z, name)
			check("all", append([]string{}, m.Values(name)...), z, name)
		}
	}
	h.Add(key, a)
	m.Add(key, a)
	h.Add(alias, b)
	m.Add(alias, b)
	with := invoke("add", invoke("add", invoke("empty", []any{}...), key, a), alias, b)
	checkState(with)
	h.Set(key, "")
	m.Set(key, "")
	changed := invoke("set", with, key, "")
	checkState(changed)
	h.Del(alias)
	m.Del(alias)
	checkState(invoke("del", changed, alias))
}

func headerCases() {
	keys := []string{"", "X-Id", "--1-A-", "user-agent", "book id", "a:b", "foo-Σ", "x-1H", "x--a", "Z\x00x", "X-\u0080", "x-🍀"}
	for i := 0; i < 128; i++ {
		keys = append(keys, "x-foO"+string(rune(i))+"yZ")
	}
	for _, k := range keys {
		checkHeaderRow(k, strings.ToUpper(k), "\t \r"+k+"\n \t", "")
	}
	for i := 0; i < 512; i++ {
		k := draw("-aB013XYz_!#~|.", 27)
		alias := strings.ToLower(k)
		if i%3 == 0 {
			alias += "!"
		}
		checkHeaderRow(k, alias, draw(" \r\n\tAB你好🍀\u00a0\u000b", 31), draw("Aą♥ ", 15))
	}
	for _, k := range []string{strings.Repeat("x-R", 4096), strings.Repeat("a", 8192) + " "} {
		check("canonical", http.CanonicalHeaderKey(k), k)
	}
}
