package main

import (
	"slices"
	"strings"
	"unicode/utf8"
)

func init() { suites["order"] = orderCases }

func byWidth(a, b string) int {
	return utf8.RuneCountInString(a) - utf8.RuneCountInString(b)
}
func sameWidth(a, b string) bool { return byWidth(a, b) == 0 }

func orderedWords(xs []string) {
	// The callback arguments are Wavelet functions from OrderChecks.
	// Distinct strings with equal scalar counts make stability observable.
	width := map[string]string{"callback": "width"}
	same := map[string]string{"callback": "same"}
	stable := slices.Clone(xs)
	slices.SortStableFunc(stable, byWidth)
	check("sortedStableFunc", stable, xs, width)
	check("isSortedFunc", slices.IsSortedFunc(xs, byWidth), xs, width)
	check("compactFunc", slices.CompactFunc(slices.Clone(xs), sameWidth), xs, same)
	lengths := invoke("indexFunc", stable, width)
	ordered := slices.Clone(xs)
	slices.SortStableFunc(ordered, strings.Compare)
	check("sorted", ordered, xs)
	check("isSorted", slices.IsSorted(xs), xs)
	check("compact", slices.Compact(slices.Clone(xs)), xs)
	check("compact", slices.Compact(slices.Clone(ordered)), invoke("sorted", xs))
	ix := invoke("index", ordered)
	for _, target := range append(slices.Clone(xs), "", "b", "\x00", "\ue000", "🐢", draw("abλ", 6)) {
		pos, ok := slices.BinarySearch(ordered, target)
		check("lowerBound", pos, ix, target)
		check("member", ok, ix, target)
		at, found := slices.BinarySearchFunc(stable, target, byWidth)
		check("lowerBound", at, lengths, target)
		check("member", found, lengths, target)
	}
}

func orderCases() {
	orderedWords([]string{})
	orderedWords([]string{"a"})
	orderedWords([]string{"zz", "a", "b", "b", "𐀀", "\ue000", "\x00", "L", "e\u0301", "é", "a", "a", "", ""})
	for i := 0; i < 192; i++ {
		xs := make([]string, random.Intn(24))
		for j := range xs {
			xs[j] = draw("aaabbcλ🐢é", 4)
		}
		orderedWords(xs)
	}
}
