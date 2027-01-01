// Reference program for cross-runtime continuation. The worker sees
// only serialized checkpoints, not the seeds or the absolute offset.
package main

import (
	"bytes"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"math/rand/v2"
	"os"
)

const jobs = 16

func marshal(p *rand.PCG) []byte {
	data, err := p.MarshalBinary()
	if err != nil {
		panic(err)
	}
	return data
}

func main() {
	p := rand.NewPCG(1, 3)
	for part := 0; part < jobs; part++ {
		switch os.Args[1] {
		case "emit":
			if _, err := os.Stdout.Write(marshal(p)); err != nil {
				panic(err)
			}
			for j := 0; j < 8; j++ {
				p.Uint64()
			}
		case "verify":
			var reply [84]byte
			if _, err := io.ReadFull(os.Stdin, reply[:]); err != nil {
				panic(err)
			}
			for j := 0; j < 8; j++ {
				if binary.BigEndian.Uint64(reply[j*8:]) != p.Uint64() {
					panic(fmt.Sprintf("worker draw mismatch at %d:%d", part, j))
				}
			}
			restored := rand.NewPCG(0, 0)
			if err := restored.UnmarshalBinary(reply[64:]); err != nil {
				panic(err)
			}
			if !bytes.Equal(marshal(p), marshal(restored)) {
				panic(fmt.Sprintf("worker checkpoint mismatch at %d", part))
			}
			next := *p
			if next.Uint64() != restored.Uint64() {
				panic(fmt.Sprintf("worker continuation mismatch at %d", part))
			}
		default:
			panic("expected emit or verify")
		}
	}
	if os.Args[1] == "verify" {
		var b [1]byte
		if n, err := io.ReadFull(os.Stdin, b[:]); n != 0 || !errors.Is(err, io.EOF) {
			panic("unexpected trailing data")
		}
		fmt.Println("Go resumed all 16 Wavelet checkpoints after 128 matching worker draws")
	}
}
