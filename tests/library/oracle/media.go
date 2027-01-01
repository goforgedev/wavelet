package main

import (
	"fmt"
	"mime"
	"sort"
	"strings"
)

func init() { suites["media"] = mediaCases }

func inspectMedia(s string) {
	typ, values, err := mime.ParseMediaType(s)
	if err != nil {
		check("refused", true, s)
		return
	}
	check("kind", typ, s)
	check("fields", len(values), s)
	check("present", false, s, "absent")
	keys := make([]string, 0, len(values))
	for key := range values {
		keys = append(keys, key)
	}
	sort.Strings(keys)
	for _, key := range keys {
		check("present", true, s, key)
		check("parameter", values[key], s, strings.ToUpper(key))
	}
}

func mediaCases() {
	for _, s := range []string{
		"text/plain", "text/plain;", "a/b \t; \t", "a/b ; X = \"\" ",
		"image/svg+xml; charset = uTf-8", "a/b; x=\"a;b,c\\\"d\"",
		"x/y; filename=\"C:\\dir\\reports\\a.pdf\"", "message/rfc822; filename=\"Ж文\"",
		"a/b; x=one; X=one", "a/b; x=one; X=two", "a/b; x=a; Y=a", "a/b; x=\"x\\ y\"",
		"application/json; charset=ok; bad", "text/html; x=\"a\nb\"", "text/html; x=\"a\rb\"",
		"/plain", "x/", "a/b/c", "text /xml", "a/ b", "x/y; k=", "x/y; a=value; ;",
		"x/y; k=\"unclosed", "x/y; k=\"escaped\\\"", "x/y; k=\"tail\\", "x/y; k=a,b",
		"a/b;name=\"한글 🐢\"", "form/data; value=\"ok\" extra", "text/xml;charset==foo",
		"a/b; empty=\"\"; before=\"\\;\\:\\=\"; after=ok",
		strings.Repeat("a", 1022) + "/b", "a/b;x=\"" + strings.Repeat("🐢", 254) + "\"",
	} {
		inspectMedia(s)
	}

	for c := 32; c <= 126; c++ {
		v := string(rune(c))
		inspectMedia("a/b; name=" + v + "z")
		inspectMedia("a/b; x=\"a\\" + v + "b\"")
		if c != '*' {
			inspectMedia("a/b; " + v + "=v")
		}
	}
	for i := 0; i < 512; i++ {
		unquoted := draw("AazZ0129!#$%&'+-.^_~", 32)
		inspectMedia("ExAmPlE/X; foo=" + unquoted)
		quoted := draw("xyz09 ,;=.\\\"🐢עברית\t", 24)
		inspectMedia("text/csv; Name=\"" + quoted + "\"")
		inspectMedia("application/json; Charset=" + draw("aA;v/ =?!\t\"", 10))
	}

	// Format valid JSON qvalues in Go. This compares fixed-point
	// conversion only. The Accept precedence policy has its own laws.
	for i := 0; i < 1000; i++ {
		check("score", i, fmt.Sprintf("application/json;q=0.%03d", i))
	}
	s := "a/b;x=\"" + strings.Repeat("🐢", 254) + "\""
	check("refused", true, s+" ")
	params := "a/b" + strings.Repeat(";x=1", 16)
	inspectMedia(params)
	check("refused", true, params+";x=1")
	ranges := strings.Repeat("a/b,", 31) + "*/*"
	check("score", 1000, ranges)
	check("score", -1, ranges+",a/b")
}
