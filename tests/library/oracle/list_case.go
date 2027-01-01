package main

import "strings"

func init() { suites["list_case"] = listCase }
func listCase() {
	group := func(xs []string) {
		each := func(name string, f func(string) string) {
			expected := make([]string, len(xs))
			for i, v := range xs {
				expected[i] = f(v)
			}
			check(name, expected, xs)
		}
		each("upperEach", strings.ToUpper)
		each("lowerEach", strings.ToLower)
		each("titleEach", strings.ToTitle)
		each("capitalizeEach", initial)
	}
	group([]string{})
	group([]string{"ß", "İi", "ǳk", "ıΣ", "𐐀", "𐐨", "", "🐢abc"})
	for i := 0; i < 160; i++ {
		group(strings.Split(draw("k,𐐀,𐐨ß,,ικΕ,äǳ🐢,i,,abcİ", 24), ","))
	}
}
