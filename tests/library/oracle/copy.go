package main

import "io"

func init() { suites["copy"] = copyCases }

type transferSource struct {
	t       any
	bytes   int
	limit   int
	pending int
}

func (r *transferSource) Read(b []byte) (int, error) {
	check("request", len(b), r.t)
	n := min(len(b), r.bytes, r.limit)
	if n == 0 {
		r.t = invoke("advance", r.t, 0, 0)
		return 0, io.EOF
	}
	r.pending = n
	r.bytes -= n
	return n, nil
}

type transferWriter struct {
	source *transferSource
	shift  int
}

func (w transferWriter) Write(b []byte) (int, error) {
	if len(b) != w.source.pending {
		panic("mismatched transfer")
	}
	n := len(b) + w.shift
	w.source.t = invoke("advance", w.source.t, len(b), n)
	return n, nil
}

func copyCases() {
	caseOf := func(want, available, cap, shift int) {
		src := &transferSource{t: invoke("begin", want), bytes: available, limit: cap}
		n, err := io.CopyN(transferWriter{src, shift}, src, int64(want))
		status := ""
		if err != nil {
			status = err.Error()
		}
		check("Transfer_written", n, src.t)
		check("Transfer_error", status, src.t)
		check("request", 0, src.t)
	}
	for _, size := range []int{0, 1, 7, 32767, 32768, 32769, 65536, 65537} {
		for _, source := range []int{0, 1, 2, 32766, 32768, 65535, 70000} {
			for _, shift := range []int{-3, -1, 0, 1} {
				caseOf(size, source, 32768, shift)
			}
		}
	}
	for i := 0; i < 512; i++ {
		caseOf(random.Intn(41), random.Intn(44), 1+random.Intn(9), 0)
	}
}
