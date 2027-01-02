// Expected results for cmp and sort, independent of the slices-based suite.
package main

import (
	"cmp"
	"encoding/json"
	"math"
	"math/rand/v2"
	"os"
	"sort"
	"strconv"
	"unicode/utf8"
)

func decimal(v []int) []string {
	out := make([]string, len(v))
	for i, n := range v {
		out[i] = strconv.Itoa(n)
	}
	return out
}

func main() {
	if strconv.IntSize != 64 {
		panic("the corpus requires 64-bit Go int")
	}
	enc := json.NewEncoder(os.Stdout)
	write := func(values ...any) {
		if err := enc.Encode(values); err != nil {
			panic(err)
		}
	}
	words := []string{"", "A", "a", "\x00", "x\x00", "e\u0301", "é", "\uE000",
		"𐐀", "🐢", "a🐢", "🐢a", "文", "aa", "\U0010FFFF"}
	for _, a := range words {
		for _, b := range words {
			write("cmp", a, b, cmp.Compare(a, b), cmp.Less(a, b))
		}
	}
	rng := rand.New(rand.NewPCG(42, 7331))
	for n := 0; n <= 129; n++ {
		ints := make([]int, n)
		text := make([]string, n)
		for i := range ints {
			ints[i] = int(rng.Uint64())
			if i%2 == 0 {
				ints[i] %= 5
			}
			text[i] = words[rng.IntN(len(words))]
		}
		if n == 4 {
			ints = []int{math.MaxInt, math.MinInt, 0, 0}
			text = []string{"b", "a", "b", "a"}
		}
		original := decimal(ints)
		before := sort.IntsAreSorted(ints)
		sort.Ints(ints)
		write("ints", original, before, decimal(ints))
		for _, target := range []int{math.MinInt, -1, 0, 1, math.MaxInt} {
			i, found := sort.Find(n, func(i int) int {
				return cmp.Compare(target, ints[i])
			})
			upper := sort.Search(n, func(j int) bool { return ints[j] > target })
			write("intQuery", strconv.Itoa(target),
				sort.SearchInts(ints, target), i, found, upper)
		}
		initial := append([]string{}, text...)
		ordered := sort.StringsAreSorted(text)
		sort.Strings(text)
		stable := append([]string{}, initial...)
		sort.SliceStable(stable, func(i, j int) bool {
			return utf8.RuneCountInString(stable[i]) < utf8.RuneCountInString(stable[j])
		})
		write("text", initial, ordered, text, stable)
		for _, target := range words {
			write("textQuery", target, sort.SearchStrings(text, target))
		}
	}
}
