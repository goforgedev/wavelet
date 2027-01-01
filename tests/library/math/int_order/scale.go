// Feed full signed words as decimal text so the JS comparison stays exact.
package main

import (
	"encoding/json"
	"math"
	rand "math/rand/v2"
	"os"
	"slices"
	"sort"
	"strconv"
)

func words(xs []int64) []string {
	out := make([]string, len(xs))
	for i, n := range xs {
		out[i] = strconv.FormatInt(n, 10)
	}
	return out
}

type Result struct {
	Target       string
	First, After int
	Found        bool
}

func main() {
	n, err := strconv.Atoi(os.Args[1])
	if err != nil || n < 2 || n > 1048576 {
		panic("size outside 2..1048576")
	}
	enc := json.NewEncoder(os.Stdout)
	for _, kind := range []string{"sorted", "reverse", "equal", "duplicates", "mixed"} {
		r := rand.New(rand.NewPCG(42, 77))
		xs := make([]int64, n)
		for i := range xs {
			switch kind {
			case "sorted":
				xs[i] = int64(i - n/2)
			case "reverse":
				xs[i] = int64(n - i - n/2)
			case "equal":
				xs[i] = 17
			case "duplicates":
				xs[i] = r.Int64N(37) - 18
			case "mixed":
				xs[i] = int64(r.Uint64())
			}
		}
		if kind == "mixed" {
			xs[0] = math.MinInt64
			xs[n-1] = math.MaxInt64
		}
		ordered := slices.IsSorted(xs)
		input := words(xs)
		slices.Sort(xs)
		probe := func(x int64) Result {
			i, ok := slices.BinarySearch(xs, x)
			j := sort.Search(len(xs), func(p int) bool { return xs[p] > x })
			return Result{strconv.FormatInt(x, 10), i, j, ok}
		}
		targets := []int64{math.MinInt64, math.MaxInt64, -19, -18, -1, 0, 1, 17, 18, 19}
		for i := 0; i < 32; i++ {
			targets = append(targets, xs[r.IntN(n)], int64(r.Uint64()))
		}
		out := make([]Result, len(targets))
		for i, x := range targets {
			out[i] = probe(x)
		}
		if err := enc.Encode([]any{kind, input, ordered, words(xs), out}); err != nil {
			panic(err)
		}
	}
}
