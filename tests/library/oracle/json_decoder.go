package main

import (
	"bytes"
	"encoding/json"
	"io"
	"strings"
	"unicode/utf8"
)

func init() { suites["json_decoder"] = decoderCases }

func decodeSequence(data []byte, strict bool) {
	d := json.NewDecoder(bytes.NewReader(data))
	wrapped := zlibWrap(data)
	for {
		prior := int(d.InputOffset())
		var raw json.RawMessage
		err := d.Decode(&raw)
		pos := int(d.InputOffset())
		state := 1
		if err != nil {
			state = -1
			if err == io.EOF {
				state = 0
			}
			if pos != prior {
				panic("unexpected Go offset after error")
			}
		} else if !utf8.Valid(raw) || strict {
			// For these dedicated invalid UTF-8 or lone surrogate
			// fixtures Go RawMessage retains malformed Unicode.
			state, pos, raw = -1, prior, nil
		}
		m := invoke("readValue", wrapped, prior, 1048576)
		check("state", state, m)
		check("position", pos, m)
		check("raw", rawBytes(raw), m)
		if state == 1 {
			check("beginning", pos-len(raw), m)
			check("state", 1, invoke("readValue", wrapped, prior, len(raw)))
			check("state", -1, invoke("readValue", wrapped, prior, len(raw)-1))
		}
		if len(data) <= 96 {
			for cut := prior; cut <= len(data); cut++ {
				check("both", true, wrapped, prior, cut)
			}
		}
		if state != 1 {
			break
		}
	}
}

func decoderCases() {
	for _, s := range []string{"", " \n\t\r", "truefalse1234null[]{}", "01-2.03E+23.3", "null-0.4e-1-8", "true[1]false", "1.2e+4false", "1e", "-", "-\t1", "1e+", "[", "[1,,2]", "1\n[2,]3", "{} \n } []", "truefals", "-0.\n4", "trueπ", "0x42", "1-+3", "1\nx", "null1{}2[]",
		"{\"key\":1,\n   \"key\":2}[false]\n42", "\"🌍\"\"été\"{}\n\r", "\"a\\\"b[{}]\" true", "\"\\uD83C\\uDF0D\"null", "[\n{\"key\": [42]}]\r false", "\"bad\\q\"", "\"unfinished\\", "{\"kind\":]\nfalse", "[1, 2, 3]\n-1.23e88"} {
		decodeSequence([]byte(s), false)
	}
	for _, s := range []string{"\"a\x80b\"", "\"\xf0\x9f\x8c\"", "\"\\uD835\"", "[\"\\uD800\"]"} {
		decodeSequence([]byte(s), true)
	}
	for _, depth := range []int{10000, 10001} {
		decodeSequence([]byte(strings.Repeat("[", depth)+strings.Repeat("]", depth)), false)
	}
	nested := []byte("null {\"x\": [\n \"🌍\", {\"y\": 2.3e-4}\n ]}")
	for i := 0; i <= len(nested); i++ {
		decodeSequence(nested[:i], false)
	}
	atoms := []string{"[]", "true", "false", "null", "0", "-0", "-2.05E+5", "42", "{\"a\":[false,3]}", "\"🌱\""}
	gaps := []string{"", "\n", "\r\n", " ", "\t"}
	for i := 0; i < 64; i++ {
		var data strings.Builder
		for j := 0; j < 4; j++ {
			data.WriteString(gaps[random.Intn(len(gaps))])
			data.WriteString(atoms[random.Intn(len(atoms))])
		}
		decodeSequence([]byte(data.String()), false)
	}
}
