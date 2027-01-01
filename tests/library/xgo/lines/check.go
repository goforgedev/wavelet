package main

import (
	"bufio"
	"io"

	"github.com/qiniu/x/osx"
)

func init() {
	lineIterator = upstream
	iteratorName = "qiniu/x Lines and BLines"
}

// qiniu/x panics on an oversized line. Translate only that specific
// scanner failure to the error returned in the Wavelet cursor.
func upstream(r io.Reader, text bool, yield func([]byte) bool) (status string) {
	defer func() {
		if v := recover(); v != nil {
			if v != bufio.ErrTooLong {
				panic(v)
			}
			status = "line too long"
		}
	}()
	send := func(data []byte) bool {
		if yield(data) {
			return true
		}
		status = "stopped"
		return false
	}
	if text {
		osx.Lines(r)(func(line string) bool { return send([]byte(line)) })
	} else {
		osx.BLines(r)(send)
	}
	return
}
