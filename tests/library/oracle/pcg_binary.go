package main

import (
	"encoding/binary"
	"math/rand/v2"
)

func init() { suites["pcg_binary"] = checkpointCases }

func checkpointRecord(data []byte, x, y uint64) {
	p := rand.NewPCG(x, y)
	err := p.UnmarshalBinary(data)
	state, e := p.MarshalBinary()
	if e != nil {
		panic(e)
	}
	got := invoke("unmarshalBinary", rawBytes(data), integer(int64(x)), integer(int64(y)))
	check("accepted", err == nil, got)
	check("highWord", integer(int64(binary.BigEndian.Uint64(state[4:]))), got)
	check("lowWord", integer(int64(binary.BigEndian.Uint64(state[12:]))), got)
}

func checkpointCases() {
	pair := func(a, b uint64) {
		p := rand.NewPCG(a, b)
		data, err := p.MarshalBinary()
		if err != nil {
			panic(err)
		}
		prefix := []byte{0x00, 0xff, 0x12}
		packet, err := p.AppendBinary(prefix)
		if err != nil {
			panic(err)
		}
		check("marshalBinary", rawBytes(data), integer(int64(a)), integer(int64(b)))
		check("appendBinary", rawBytes(packet), rawBytes(prefix), integer(int64(a)), integer(int64(b)))
		checkpointRecord(data, ^a, ^b)
		data[4] ^= 0x80
		checkpointRecord(data, ^a, ^b)
	}
	edges := []uint64{0, 1, 1<<63 - 1, 1 << 63, ^uint64(0)}
	for _, x := range edges {
		for _, y := range edges {
			pair(x, y)
		}
	}
	for i := 0; i < 512; i++ {
		pair(random.Uint64(), random.Uint64())
	}
	raw, err := rand.NewPCG(1, 3).MarshalBinary()
	if err != nil {
		panic(err)
	}
	for i := 0; i < len(raw); i++ {
		checkpointRecord(raw[:i], random.Uint64(), random.Uint64())
	}
	for i := 0; i < 4; i++ {
		for j := 0; j < 256; j++ {
			frame := append([]byte{}, raw...)
			frame[i] = byte(j)
			checkpointRecord(frame, random.Uint64(), random.Uint64())
		}
	}
	checkpointRecord(append(raw, 0), 1, 2)
	checkpointRecord(append(raw, raw...), 3, 4)
}
