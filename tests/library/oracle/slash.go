package main

import (
	"io/fs"
	"path"
	"strings"
)

func init() { suites["slash"] = slash }
func pathValue(s string) {
	dir, name := path.Split(s)
	check("splitDir", dir, s)
	check("splitFile", name, s)
	check("isAbs", path.IsAbs(s), s)
	check("base", path.Base(s), s)
	check("dir", path.Dir(s), s)
	check("ext", path.Ext(s), s)
	check("clean", path.Clean(s), s)
	check("validPath", fs.ValidPath(s), s)
}
func slash() {
	cases := []string{"", ".", "..", "../", "../..", "..a", "...", "/", "//", "///", "a", "a/", "//a//b/", "/../a", "a/b/../../..", "../../a/../../b", "/./a/.", "a/b/c.", "a.b/c", ".profile", "a.b/", "c:/x", "a\\b", "\x00", "é/🐢", "界/ש", "../.../.."}
	for _, s := range cases {
		pathValue(s)
		for _, t := range cases {
			check("join", path.Join(s, t), s, t)
		}
	}
	for i := 0; i < 768; i++ {
		const symbols = "ab.//./.../\\🐢א\x00"
		s := draw(symbols, 32)
		t := draw(symbols, 12)
		pathValue(s)
		check("join", path.Join(s, t), s, t)
	}
	pathValue(strings.Repeat("a/b/../..//", 128) + "/last")
}
