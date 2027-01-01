package main

import (
	"encoding/json"
	"os"
	"slices"
	"strconv"
	"strings"
	"unicode/utf8"
)

func main() {
	n, err := strconv.Atoi(os.Args[1])
	if err != nil || n < 2 || n > 1048576 {
		panic("size outside 2..1048576")
	}
	cycle := []string{"12345678", "ἄ", "🐢", "a", "Z", "z", "a", "abc", "Æ", "a\u0301", "𝔄", "\x00", "甲", "", "", "x", ""}
	gaps := []string{"\t", "\r\n", "\u0085", "\u00a0", "\u1680", "\u2007", "\u2028", "\u2029", "\u202f", "\u205f", "\u3000", "  "}
	xs := make([]string, n)
	var words strings.Builder
	for i := range xs {
		xs[i] = cycle[i%len(cycle)]
		words.WriteString(gaps[i%len(gaps)])
		words.WriteString(xs[i])
	}
	sep := ":🐢"
	raw := strings.Join(xs, sep)
	ys := strings.Split(raw, sep)
	joined := strings.Join(ys, "|")
	for i, x := range ys {
		ys[i] = strings.ToUpper(x)
	}
	slices.SortStableFunc(ys, func(x, y string) int { return utf8.RuneCountInString(x) - utf8.RuneCountInString(y) })
	arranged := strings.Join(slices.Compact(ys), "|")
	plain := strings.Join(strings.Fields(words.String()), "|")
	head := strings.Join(strings.SplitAfterN(raw, sep, n/2), "|")
	err = json.NewEncoder(os.Stdout).Encode([]any{n, raw, sep, joined, arranged, words.String(), plain, head})
	if err != nil {
		panic(err)
	}
}
