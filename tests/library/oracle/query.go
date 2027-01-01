package main

import (
	"maps"
	"net/url"
	"slices"
	"strings"
	"unicode/utf8"
)

func init() { suites["query"] = queryValues }

func queryRow(s, k, x string) {
	v, err := url.ParseQuery(s)
	if err != nil {
		panic(err)
	}
	q := invoke("parseQuery", s)
	before := v.Encode()
	suffix := before
	if suffix != "" {
		suffix = "?" + suffix
	}
	check("issue", "", q)
	check("encode", before, q)
	check("search", suffix, invoke("fromSearch", "?"+s))
	check("keys", append([]string{}, slices.Sorted(maps.Keys(v))...), q)
	check("has", v.Has(k), q, k)
	check("get", v.Get(k), q, k)
	check("all", append([]string{}, v[k]...), q, k)
	v.Add(k, x)
	added := invoke("add", q, k, x)
	check("encode", v.Encode(), added)
	check("all", v[k], added, k)
	v.Set(k, "")
	update := invoke("set", added, k, "")
	check("encode", v.Encode(), update)
	v.Del(k)
	check("encode", v.Encode(), invoke("del", update, k))
}

func badSetting(s string) {
	v, err := url.ParseQuery(s)
	// Wavelet only accepts scalar strings, and its strict API returns
	// no valid settings when any field failed. Go retains good pairs.
	invalid := err != nil
	for k, vs := range v {
		invalid = invalid || !utf8.ValidString(k)
		for _, x := range vs {
			invalid = invalid || !utf8.ValidString(x)
		}
	}
	if !invalid {
		panic(s)
	}
	q := invoke("parseQuery", "before=ok&"+s+"&after=ok")
	check("keys", []string{}, q)
	check("search", "", q)
	check("encode", "", invoke("add", q, "extra", "data"))
	check("get", "", q, "before")
	check("has", false, q, "after")
}

func queryValues() {
	for _, s := range []string{"", "=", "&&", "?=v&?", "&a==b&b=1", "z=x&=a+b&a&a=3&a=1", "q=John+3%3A16&pane=reader&layer=Roads&layer=Relief", "%61=1&a=2&a=3&%61=4&%41=5", "a=1%3B2&one=1%262", "%00=A&文=𝄞&é=𐀀&\ue000=a&𐀀=1", "__proto__=v&constructor=k&toString=b", "x=%7e#fragment&=+%2b&%20=%3f"} {
		for _, key := range []string{"", "a", "layer", "q", "__proto__", " ", "文"} {
			queryRow(s, key, "+ =#&🐢")
		}
	}
	for _, s := range []string{"a;", "a=b;c=d", "%", "q=ab%xy", "bad%2g=ok", "a=%FF", "a=%c0%80", "%ed%a0%80=x", "%f4%90%80%80=v", "%80%91", "a=%E6%96", "%a"} {
		badSetting(s)
	}
	for range 320 {
		keys := []string{"a", "b", "c", "", draw("λ!&=+?é 🐢/\x00中文", 5)}
		var pairs []string
		n := random.Intn(9)
		for range n {
			k := keys[random.Intn(len(keys))]
			x := draw("abc/+; 0%\r\n#=é&🐢\x00界!*-", 10)
			pairs = append(pairs, url.QueryEscape(k)+"="+url.QueryEscape(x))
		}
		queryRow(strings.Join(pairs, "&"), keys[random.Intn(len(keys))], draw("a =/🕊%+!:", 6))
	}
	long := strings.Repeat("k=x&", 255) + "k=x"
	limit := invoke("parseQuery", long)
	check("encode", long, limit)
	check("issue", "too many settings", invoke("add", limit, "v", "x"))
	check("encode", "k=z", invoke("set", limit, "k", "z"))
	check("issue", "too many settings", invoke("parseQuery", strings.Repeat("&", 256)))
	check("issue", "query too long", invoke("parseQuery", strings.Repeat("a", 16385)))
	edge := "k=" + strings.Repeat("x", 16382)
	check("encode", edge, invoke("parseQuery", edge))
	check("issue", "encoded query too long", invoke("parseQuery", strings.Repeat("/", 5462)))
}
