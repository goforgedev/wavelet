package main

import "bufio"

func init() { suites["bufio"] = bufioCases }

func bufioCases() {
	compare := func(b []byte) {
		run := func(name string, split bufio.SplitFunc, eof bool) {
			n, token, err := split(b, eof)
			if err != nil {
				panic(err)
			}
			result := invoke(name, rawBytes(b), eof)
			check("Split_advance", n, result)
			check("Split_token", rawBytes(token), result)
		}
		for _, eof := range []bool{false, true} {
			if len(b) == 0 && !eof {
				continue
			}
			run("scanLines", bufio.ScanLines, eof)
			run("scanBytes", bufio.ScanBytes, eof)
		}
	}
	var enumerate func([]byte)
	enumerate = func(s []byte) {
		compare(s)
		if len(s) < 4 {
			for _, x := range []byte{0, 10, 13, 97, 255} {
				enumerate(append(s, x))
			}
		}
	}
	enumerate(nil)
	for i := 0; i < 256; i++ {
		data := make([]byte, random.Intn(512))
		for j := range data {
			data[j] = byte(random.Intn(256))
		}
		compare(data)
	}
}
