package main

import (
	"fmt"
	"net/url"
	"strings"
)

func init() { suites["local_route"] = localRoute }

const localOrigin = "https://reader.example"

func checkLocal(path, ref string) {
	base, err := url.Parse(localOrigin + path)
	if err != nil {
		panic(err)
	}
	next, err := url.Parse(ref)
	if err != nil {
		panic(err)
	}
	u := base.ResolveReference(next)
	href, ok := strings.CutPrefix(u.String(), localOrigin)
	if !ok {
		panic("foreign host")
	}
	link := invoke("resolve", path, ref)
	check("href", href, link)
	check("Link_path", u.EscapedPath(), link)
	qs := ""
	if u.ForceQuery || u.RawQuery != "" {
		qs = "?" + u.RawQuery
	}
	check("Link_query", qs, link)
	hash := ""
	if u.Fragment != "" {
		hash = "#" + u.EscapedFragment()
	}
	check("Link_fragment", hash, link)
	indices := strings.Split(u.EscapedPath(), "/")[1:]
	i := random.Intn(len(indices))
	decoded, err := url.PathUnescape(indices[i])
	if err != nil {
		panic(err)
	}
	check("part", decoded, link, i)
}

func localRoute() {
	for _, base := range []string{"/", "/read/ISA/1?pane=reader", "/read/a+b/", "/search?x=1&x=2#verse-2", "/read/%E6%96%87/x?"} {
		for _, ref := range []string{"", "t", "/", "?", "?q=plus+sign&x=%2b", "?q=a%26b#v", "#here", "./a:b", "a/b:c", "./", "../", "..", ".", "../../.../last", "../x/..", "../x/.", "../../../../more/../", "/read/a%3Fb%23c", "/read?a=%2F%5C", "/search#x/y?z", "%F0%9F%90%A2", "#%e6%96%87", "..?q=2", "./?q=q#fragment", "a+b", "./a%20b", "a/.hidden", "../%2eX", "../a%3Ab%40c?layer=One&layer=Two", "../x?q=~%20%2b#%2f", "./~!$&()*+,;=:@x", "/a/b/.?q=4#v", "/a/b/..?q=1", "/#anchor", "%3Fq%23part", "./x/../a/"} {
			if (ref == "" && strings.Contains(base, "#")) || ((ref == "" || strings.HasPrefix(ref, "#")) && strings.HasSuffix(base, "?")) {
				continue
			}
			checkLocal(base, ref)
		}
	}
	for _, b := range []byte("0123ABCDefgh-._~!$&()*+,;=:@") {
		c := string(b)
		checkLocal("/r/p", "./x"+c+"y")
		checkLocal("/r/p", "#x"+c+"y")
		if c != ";" {
			checkLocal("/r/p", "?x="+c+"y")
		}
	}
	for c := 32; c < 127; c++ {
		if c != 47 && c != 92 {
			checkLocal("/r/p", fmt.Sprintf("x%%%02xy", c))
		}
	}
	for range 96 {
		parts := []string{"..", ".", "docs", "a%3Fb", "%23", "%F0%9F%90%A2", "%2B", "page", "x", "42", "%20"}
		var out []string
		for n := random.Intn(12) + 1; n > 0; n-- {
			out = append(out, parts[random.Intn(len(parts))])
		}
		checkLocal("/read/John/3?q=word", strings.Join(out, "/"))
	}
	for _, s := range []string{"A+B", "A%2FB", "a:b", ":@", "?x", "?#", "字", "🐢", "e\u0301", "\"%&+!;,="} {
		check("segment", url.PathEscape(s), s)
	}
	for _, s := range []string{"", ".", "..", "x/y", "x\\y", "x\x00", "\n", "\x7f"} {
		check("segment", "", s)
	}
	for _, ref := range []string{"//another.test/path", "///path", "https://reader.example/x", "https:read", "file:/x", "javascript:x", "./x//y", "./%2F", "a%2fb", "x%5cY", "a\\b", "%2e", "%2e.", ".%2e", "ab/%2E%2E/c", "%", "%f0%80%80%80", "%00", "%0D", "a#", "?a#", "?bad=%ff", "?a;b", "/bad text", "/æ", "?x='", "#x#y", "\t/next", "\\root", "A:B", "x?foo=\r\n", "/bad%2", "?bad=%", "/foo%80", strings.Repeat("x", 8193), strings.Repeat("z/", 256)} {
		check("href", "", invoke("resolve", "/read/a", ref))
	}
	for _, base := range []string{"", "read", "//reader.example", "/x//p", "/x/../", "/x/%2e", "/fo%2f", "/x?q=%80", "/bad#", "/a?", "/p#v"} {
		check("href", "", invoke("resolve", base, ""))
	}
	check("href", "", invoke("resolve", "/x?", "#v"))
	check("href", "", invoke("resolve", "/"+strings.Repeat("x", 8190)+"/", "z"))
}
