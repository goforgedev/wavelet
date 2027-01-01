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

func invoke(name string, args ...any) any {
	return map[string]any{"call": name, "args": args}
}
func emit(row ...any) {
	if err := output.Encode(row); err != nil {
		panic(err)
	}
}

func compare(first, stop, step int) {
	a, b, d := integer(first), integer(stop), integer(step)
	it := xgo.NewRange__0(first, stop, step).XGo_Enum()
	cursor := len(os.Args) > 1 && os.Args[1] == "cursor"
	c := invoke("newRange", a, b, d)
	for i := 0; ; i++ {
		if i > 32 {
			panic("unexpectedly long range")
		}
		value, ok := it.Next()
		if cursor {
			emit("more", ok, c)
			if !ok {
				emit("remaining", 0, c)
				return
			}
			emit("current", integer(value), c)
			c = invoke("advance", c)
		} else {
			emit("rangeHas", ok, a, b, d, i)
			if !ok {
				emit("rangeLength", i, a, b, d)
				return
			}
			emit("rangeAt", integer(value), a, b, d, i)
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
