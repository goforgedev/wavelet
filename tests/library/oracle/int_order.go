package main

import (
	"math"
	"slices"
	"sort"
	"strconv"
)

func init() { suites["int_order"] = intOrderCases }

// Complete signed words travel as decimal strings, avoiding JSON rounding.
func intVector(xs []int64) any {
	v := make([]string, len(xs))
	for i, x := range xs {
		v[i] = strconv.FormatInt(x, 10)
	}
	return map[string][]string{"intVector": v}
}

func orderedIntegers(xs []int64) {
	ys := slices.Clone(xs)
	slices.Sort(ys)
	check("sorted", intVector(ys), intVector(xs))
	check("isSorted", slices.IsSorted(xs), intVector(xs))
	check("isSorted", true, invoke("sorted", intVector(xs)))
	ix := invoke("index", intVector(ys))
	targets := []int64{math.MinInt64, math.MaxInt64, -1, 0, 1}
	if len(ys) > 0 {
		targets = append(targets, ys[0], ys[len(ys)/2], ys[len(ys)-1])
	}
	for _, x := range targets {
		i, ok := slices.BinarySearch(ys, x)
		j := sort.Search(len(ys), func(j int) bool { return ys[j] > x })
		search := invoke("binarySearch", ix, integer(x))
		check("Search_position", i, search)
		check("Search_found", ok, search)
		check("lowerBound", i, ix, integer(x))
		check("upperBound", j, ix, integer(x))
		check("member", ok, ix, integer(x))
	}
}

func intOrderCases() {
	for _, xs := range [][]int64{{}, {0}, {1, 1, 1}, {-1, 2, 1}, {-2, -1, 0, 1, 2}, {math.MinInt64, math.MaxInt64, 0, 0, math.MaxInt64, math.MinInt64}} {
		orderedIntegers(xs)
	}
	// Exercise both sides of the merge chunk boundaries.
	for n := 0; n <= 129; n++ {
		xs := make([]int64, n)
		for i := range xs {
			xs[i] = int64(random.Uint64())
		}
		orderedIntegers(xs)
		for i := range xs {
			xs[i] %= 7
		}
		orderedIntegers(xs)
	}
}
