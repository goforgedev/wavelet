package main

import (
	"bytes"
	"io"
)

func init() { suites["read"] = readCases }

func readCases() {
	for length := 0; length < 18; length++ {
		data := make([]byte, length)
		for i := range data {
			data[i] = byte(random.Intn(256))
		}
		for size := 0; size <= 16; size++ {
			test := func(call any, n int, buf []byte, err error) {
				status := ""
				if err != nil {
					status = err.Error()
				}
				check("Block_data", rawBytes(buf[:n]), call)
				check("Block_error", status, call)
			}
			b := make([]byte, size)
			n, err := io.ReadFull(bytes.NewReader(data), b)
			test(invoke("exact", rawBytes(data), size), n, b, err)
			if size > 0 {
				k, e := bytes.NewReader(data).ReadAt(b, 0)
				test(invoke("indexed", rawBytes(b[:k]), size), k, b, e)
			}
			for min := 0; min <= 17; min++ {
				k, e := io.ReadAtLeast(bytes.NewReader(data), b, min)
				test(invoke("minimum", rawBytes(data), size, min), k, b, e)
			}
			out, e := io.ReadAll(io.LimitReader(bytes.NewReader(data), int64(size+1)))
			if e != nil {
				panic(e)
			}
			msg := ""
			if len(out) > size {
				out = nil
				msg = "input too long"
			}
			bounded := invoke("bounded", rawBytes(data), size)
			check("Block_data", rawBytes(out), bounded)
			check("Block_error", msg, bounded)
		}
	}
}
