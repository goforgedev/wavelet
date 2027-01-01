package main

import (
	"fmt"
	"math/rand/v2"
)

type counted struct {
	p *rand.PCG
	n int
}

func (c *counted) Uint64() uint64 { c.n++; return c.p.Uint64() }

func main() {
	p := rand.NewPCG(1, 3)
	for part := 0; part < 16; part++ {
		// Generate contiguous raw draws from one stream. Run a bounded
		// choice on a separate snapshot of each partition's origin.
		state, err := p.MarshalBinary()
		if err != nil {
			panic(err)
		}
		c := &counted{p: rand.NewPCG(0, 0)}
		if err := c.p.UnmarshalBinary(state); err != nil {
			panic(err)
		}
		result := rand.New(c).Int64N(4611686018427387905)
		if c.n > 8 {
			fmt.Print("-1/-1")
		} else {
			fmt.Printf("%d/%d", result, c.n)
		}
		for j := 0; j < 8; j++ {
			fmt.Printf(",%d", p.Uint64())
		}
		fmt.Println()
	}
}
