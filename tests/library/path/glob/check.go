// Go fs.Glob over the exact same directory contents. The grant lists
// regular files only, and never returns directory-only matches.
package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
)

func must(err error) {
	if err != nil {
		panic(err)
	}
}

func expected(tree fs.FS, i int, pattern string) []string {
	matches, err := fs.Glob(tree, pattern)
	if err != nil {
		return []string{err.Error()}
	}
	if i == 21 {
		return []string{"negative file match limit"}
	}
	result := []string{""}
	for _, name := range matches {
		info, err := fs.Stat(tree, name)
		must(err)
		if info.Mode().IsRegular() {
			result = append(result, name)
		}
	}
	if i == 20 && len(result) > 2 {
		return []string{"file match limit exceeded"}
	}
	return result
}

func check(dir string) {
	patterns := []string{"*", "*.rs.wvl", "*/*.rs.wvl", "**/*/*.rs.wvl", "*/*/*/*.rs.wvl", "*/[a-z]*.rs.wvl", "*/?", "*/.*", "*/[a-z]", "*/\\*", "a/[!a]", "a/\\[x\\]", "missing/*", "missing/[", "a/*", "*/*", "*/[a-]", "*/[a-z]*", "browser/dom.rs.wvl", "types/state.rs.wvl", "*/*", "*/*", "a\\\\b", "*/[^a]*", "missing", "a"}
	cfg, err := json.Marshal(map[string]any{"version": 1, "directories": map[string]string{"tree": dir}})
	must(err)
	must(os.WriteFile("policy", cfg, 0600))
	var diagnostic bytes.Buffer
	cmd := exec.Command("node", "tree.cjs", "--grants", "policy", "--audit-grants")
	cmd.Stderr = &diagnostic
	stdout, err := cmd.Output()
	if err != nil {
		panic(diagnostic.String())
	}
	var audit struct{ Opened, Active, Automatic, Reads, Writes int }
	must(json.Unmarshal(diagnostic.Bytes(), &audit))
	if audit.Opened+audit.Active+audit.Automatic+audit.Reads+audit.Writes != 0 {
		panic(diagnostic.String())
	}
	got := json.NewDecoder(bytes.NewReader(stdout))
	tree := os.DirFS(dir)
	count := 0
	must(fs.WalkDir(tree, ".", func(p string, e fs.DirEntry, err error) error {
		if err == nil && e.Type().IsRegular() {
			count++
		}
		return err
	}))
	if dir == "compiler" {
		_, err := fs.Stat(tree, "types/state.rs.wvl")
		must(err)
	}
	if dir == "stdlib" {
		_, err := fs.Stat(tree, "browser/dom.rs.wvl")
		must(err)
	}
	for i, pattern := range patterns {
		var row []string
		must(got.Decode(&row))
		want := expected(tree, i, pattern)
		if !slices.Equal(want, row) {
			panic(fmt.Sprintf("%s pattern %q: expected %q, got %q", dir, pattern, want, row))
		}
	}
	if got.Decode(new(any)) != io.EOF {
		panic("trailing response")
	}
	fmt.Printf("GrantGlob matched %d ordered queries over %s (%d regular files)\n", len(patterns), dir, count)
}

func main() {
	// a/ and a-/ sort differently by component and by whole path.
	names := []string{"a/z", "a/a", "a/*", "a/[x]", "a/🐢", "a/!", "a/.dot", "a-/x", "a!/a", "a/a.wvl", "a/b.rs.wvl", "a/child/grand/direct.rs.wvl", "a\\b", "x.rs.wvl", ".x", "nested/space name", "nested/two\nlines"}
	for _, name := range names {
		path := filepath.Join("fixture", name)
		must(os.MkdirAll(filepath.Dir(path), 0700))
		must(os.WriteFile(path, []byte("unopened"), 0600))
	}
	must(os.MkdirAll("fixture/empty", 0700))
	must(os.Mkdir("empty", 0700))
	for _, root := range []string{"fixture", "empty", "compiler", "stdlib"} {
		check(root)
	}
}
