package main

import (
	"bytes"
	"io"
	"math"
)

func init() { suites["section"] = sections }

func sections() {
	for length := 0; length <= 8; length++ {
		raw := make([]byte, length+5)
		for k := range raw {
			raw[k] = byte(random.Intn(256))
		}
		s := io.NewSectionReader(bytes.NewReader(raw), 2, int64(length))
		base := invoke("fromBytes", rawBytes(raw), 2, length)
		check("size", s.Size(), base)
		result := func(call any, err error, data []byte) {
			message := ""
			if err != nil {
				message = err.Error()
			}
			p, e := s.Seek(0, io.SeekCurrent)
			if e != nil {
				panic(e)
			}
			check("position", integer(p), call)
			check("issue", message, call)
			check("data", rawBytes(data), call)
		}
		for _, start := range []int64{0, 1, int64(length), int64(length + 1)} {
			begin := invoke("seek", base, start, 0)
			for origin := -1; origin <= 3; origin++ {
				for _, delta := range []int64{math.MinInt64, -10, -2, -1, 0, 1, 2, 10, math.MaxInt64 - 2, math.MaxInt64} {
					s.Seek(start, 0)
					_, err := s.Seek(delta, origin)
					result(invoke("seek", begin, integer(delta), origin), err, nil)
				}
			}
			for _, size := range []int{0, 1, 3, 8, 11} {
				s.Seek(start, 0)
				p := make([]byte, size)
				for off := -1; off <= length+1; off++ {
					n, err := s.ReadAt(p, int64(off))
					result(invoke("readAt", begin, off, size), err, p[:n])
				}
				n, err := s.Read(p)
				call := invoke("readNext", begin, size)
				result(call, err, p[:n])
				n, err = s.Read(p)
				result(invoke("readNext", call, size), err, p[:n])
			}
		}
	}
}
