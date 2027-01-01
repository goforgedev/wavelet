package main

import (
	"io/fs"
	"strings"
	"testing/fstest"
)

func init() { suites["glob"] = globCases }

func globCases() {
	files := fstest.MapFS{}
	names := []string{"a", "abc", "🐢", "a.b", "..x", ".hidden", "a*b", "file[0]", "file?", "a\\b"}
	for _, dir := range []string{"", "src/", "a-/", "a!/", "src/lib/", "x/src/lib/"} {
		for _, name := range names {
			files[dir+name] = &fstest.MapFile{}
		}
	}
	patterns := []string{"*", "?", "**", "*??", ".*", "[^ ]*", "[a-z]", "a\\*b", "file\\[0\\]", "file\\?", "a\\\\b", "a*", "🐢", "none"}
	for _, dir := range []string{"", "*/", "src/", "a?/", "**/", "*/lib/", "*/*/", "*/src/lib/", "missing/"} {
		for _, leaf := range patterns {
			pat := dir + leaf
			got, err := fs.Glob(files, pat)
			if err != nil {
				panic(err)
			}
			check("validGlob", true, pat)
			selected := map[string]bool{}
			for _, n := range got {
				if _, ok := files[n]; ok {
					selected[n] = true
				}
			}
			for _, where := range []string{"", "src/", "a-/", "a!/", "src/lib/", "x/src/lib/"} {
				for _, name := range names {
					key := where + name
					check("matchesFile", selected[key], pat, key)
				}
			}
		}
	}
	for _, s := range []string{"[", "[]", "[a-]", "a/\\", "missing/[", "a[b-c", "a[\\/x]", "a[/]b"} {
		if _, err := fs.Glob(files, s); err == nil {
			panic("oracle accepted syntax " + s)
		}
		check("validGlob", false, s)
	}
	// A stricter grant-specific boundary for relative names and depth.
	for _, s := range []string{"", ".", "..", "/", "a//b", "./*", "/*", "x/../b", "a/", "a\x00b", strings.Repeat("a/", 65) + "x"} {
		check("validGlob", false, s)
	}
	for _, name := range []string{"", ".", "..", "a\x00b"} {
		check("matchesFile", false, "*", name)
	}
	check("matchesFile", true, strings.Repeat("*/", 64)+"*", strings.Repeat("a/", 64)+"x")
}
