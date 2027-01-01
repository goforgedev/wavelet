// This optional oracle runs the pinned XGo implementation itself.
// Deliberately use ranges whose length calculation fits the Go int.
package main

import (
	"encoding/json"
	"math"
	"os"
	"strconv"

	"github.com/qiniu/x/xgo"
)

var output = json.NewEncoder(os.Stdout)

func integer(n int) any { return map[string]string{"integer": strconv.Itoa(n)} }

func compare(first, stop, step int) {
	a, b, d := integer(first), integer(stop), integer(step)
	it := xgo.NewRange__0(first, stop, step).XGo_Enum()
	for i := 0; ; i++ {
		if i > 32 {
			panic("unexpectedly long range")
		}
		value, ok := it.Next()
		if err := output.Encode([]any{"rangeHas", ok, a, b, d, i}); err != nil {
			panic(err)
		}
		if !ok {
			if err := output.Encode([]any{"rangeLength", i, a, b, d}); err != nil {
				panic(err)
			}
			return
		}
		if err := output.Encode([]any{"rangeAt", integer(value), a, b, d, i}); err != nil {
			panic(err)
		}
	}
}

func main() {
	for a := -10; a <= 10; a++ {
		for b := -10; b <= 10; b++ {
			for step := 1; step <= 9; step++ {
				compare(a, b, step)
				compare(a, b, -step)
			}
		}
	}
	for step := 1; step <= 10; step++ {
		compare(math.MaxInt-17, math.MaxInt, step)
		compare(math.MinInt+17, math.MinInt, -step)
	}
}
