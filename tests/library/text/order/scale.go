package main

import (
	"encoding/json"
	"math/rand/v2"
	"os"
	"slices"
	"sort"
	"strconv"
	"unicode/utf8"
)

func width(x, y string) int { return utf8.RuneCountInString(x) - utf8.RuneCountInString(y) }
func same(x, y string) bool { return width(x, y) == 0 }

func main() {
	n, err := strconv.Atoi(os.Args[1])
	if err != nil || n < 2 || n > 1048576 {
		panic("size outside 2..1048576")
	}
	enc := json.NewEncoder(os.Stdout)
	samples := []string{"", "a", "\x00", "zz", "甲", "🏛️", "β", "a\x00", "🐢", "²", "é", "e\u0301", "αβγ", "x", "\uffff", "\U00010000", "abcdef"}
	for _, name := range []string{"reverse", "runs", "ties"} {
		r := rand.New(rand.NewPCG(46, 55))
		xs := make([]string, n)
		for i := range xs {
			switch name {
			case "reverse":
				xs[i] = strconv.Itoa(i)
			case "runs":
				xs[i] = samples[(i/17)%len(samples)]
			case "ties":
				xs[i] = samples[r.IntN(len(samples))]
			}
		}
		if name == "reverse" {
			sort.Sort(sort.Reverse(sort.StringSlice(xs)))
		}
		sorted, stable := slices.Clone(xs), slices.Clone(xs)
		slices.Sort(sorted)
		slices.SortStableFunc(stable, width)
		probes := make([]any, 0, len(samples))
		for _, x := range samples {
			a, b := slices.BinarySearch(sorted, x)
			c, d := slices.BinarySearchFunc(stable, x, width)
			probes = append(probes, []any{x, a, b, c, d})
		}
		err := enc.Encode([]any{name, xs, sorted, stable, slices.Compact(slices.Clone(xs)), slices.CompactFunc(slices.Clone(xs), same), probes})
		if err != nil {
			panic(err)
		}
	}
}
