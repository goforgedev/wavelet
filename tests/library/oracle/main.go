// The corpus is deterministic. The installed Go library supplies the oracle.
package main

import (
	"encoding/json"
	"fmt"
	"math/rand"
	"os"
)

var encoder = json.NewEncoder(os.Stdout)
var random = rand.New(rand.NewSource(42))
var suites = map[string]func(){}

func check(name string, expected any, args ...any) {
	row := append([]any{name, expected}, args...)
	if err := encoder.Encode(row); err != nil {
		panic(err)
	}
}
func draw(alphabet string, max int) string {
	rs := []rune(alphabet)
	buf := make([]rune, random.Intn(max+1))
	for i := range buf {
		buf[i] = rs[random.Intn(len(rs))]
	}
	return string(buf)
}
func main() {
	if len(os.Args) != 2 || suites[os.Args[1]] == nil {
		panic(fmt.Errorf("unknown corpus: %q", os.Args))
	}
	suites[os.Args[1]]()
}
