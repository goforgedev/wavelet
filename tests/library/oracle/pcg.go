package main

import (
	"encoding/binary"
	"math"
	randv2 "math/rand/v2"
)

func init() { suites["pcg"] = pcgCases }

type countedPCG struct {
	source *randv2.PCG
	draws  int
}

func (p *countedPCG) Uint64() uint64 {
	p.draws++
	return p.source.Uint64()
}

func pcgWords(p *randv2.PCG) (uint64, uint64) {
	buf, err := p.MarshalBinary()
	if err != nil || len(buf) != 20 || string(buf[:4]) != "pcg:" {
		panic("unexpected Go PCG format")
	}
	return binary.BigEndian.Uint64(buf[4:]), binary.BigEndian.Uint64(buf[12:])
}

func pcgCases() {
	retry := int64(1<<62) + 1
	seeds := [][2]uint64{{0, 0}, {1, 2}, {1, 3}, {0, 1 << 63}, {1 << 63, 1 << 63}, {math.MaxUint64, math.MaxUint64}}
	for i := 0; i < 64; i++ {
		seeds = append(seeds, [2]uint64{random.Uint64(), random.Uint64()})
	}
	totalRetries := 0
	for _, seed := range seeds {
		high, low := integer(int64(seed[0])), integer(int64(seed[1]))
		p := randv2.NewPCG(seed[0], seed[1])
		at := 0
		for _, n := range []int{0, 1, 2, 3, 7, 15, 16, 31, 32, 63, 64, 65, 127, 256, 1001, 65536} {
			for ; at < n; at++ {
				p.Uint64()
			}
			h, l := pcgWords(p)
			check("advanceHigh", integer(int64(h)), high, low, n)
			check("advanceLow", integer(int64(l)), low, n)
			raw := p.Uint64()
			at++
			check("uint64", integer(int64(raw)), integer(int64(h)), integer(int64(l)))
			ah, al := pcgWords(p)
			check("nextHigh", integer(int64(ah)), integer(int64(h)), integer(int64(l)))
			check("nextLow", integer(int64(al)), integer(int64(l)))
		}

		c := &countedPCG{source: randv2.NewPCG(seed[0], seed[1])}
		chooser := randv2.New(c)
		bounds := []int64{retry, 1, 2, 3, 4, 5, 8, 13, 255, 256, 257, 1<<31 - 1, 1 << 32, 1<<32 + 1, 1 << 62, math.MaxInt64, retry, retry, retry, retry}
		for _, bound := range bounds {
			h, l := pcgWords(c.source)
			hi, lo, n := integer(int64(h)), integer(int64(l)), integer(bound)
			c.draws = 0
			want := chooser.Int64N(bound)
			k := c.draws
			check("drawCount", k, hi, lo, n, 256)
			check("int64n", integer(want), hi, lo, n, k)
			ah, al := pcgWords(c.source)
			check("advanceHigh", integer(int64(ah)), hi, lo, k)
			check("advanceLow", integer(int64(al)), lo, k)
			if k > 1 {
				totalRetries++
				check("drawCount", -1, hi, lo, n, k-1)
				check("int64n", -1, hi, lo, n, k-1)
			}
			if seed[0] == 1 && seed[1] == 3 && bound == retry && h == 1 && l == 3 && (k != 2 || want != 3197655477946921881) {
				panic("reference rejection case changed")
			}
		}
	}
	if totalRetries == 0 {
		panic("no rejected draws")
	}
	for _, n := range []int64{math.MinInt64, -1, 0} {
		check("int64n", -1, 1, 2, integer(n), 8)
		check("drawCount", -1, 1, 2, integer(n), 8)
	}
	for _, budget := range []int{-1, 0, 257} {
		check("int64n", -1, 1, 2, 7, budget)
		check("drawCount", -1, 1, 2, 7, budget)
	}
}
