package main

import (
	"encoding/json"
	"fmt"
	"strings"
	"unicode/utf8"
)

func init() { suites["json_object"] = objectCases }

// Unmarshal provides the original byte spelling of the final value.
// A separate token walk counts all immediate members, including repeats.
func objectCase(s string, limit int, nonScalar bool, keys ...string) {
	var fields map[string]json.RawMessage
	err := json.Unmarshal([]byte(s), &fields)
	counts := make(map[string]int)
	total := 0
	if err == nil && fields != nil {
		d := json.NewDecoder(strings.NewReader(s))
		if _, err := d.Token(); err != nil {
			panic(err)
		}
		for d.More() {
			k, err := d.Token()
			if err != nil {
				panic(err)
			}
			counts[k.(string)]++
			total++
			var value json.RawMessage
			if err := d.Decode(&value); err != nil {
				panic(err)
			}
		}
	}
	ok := err == nil && fields != nil && !nonScalar && utf8.ValidString(s) &&
		limit >= total && limit <= 256 && len(s) <= 1048576
	for _, strict := range []bool{false, true} {
		accepted := ok && (!strict || total == len(fields))
		o := invoke("readObject", zlibWrap([]byte(s)), limit, strict)
		check("accepted", accepted, o)
		if accepted {
			check("members", total, o)
			check("names", len(fields), o)
		} else {
			check("members", 0, o)
			check("names", 0, o)
		}
		for _, key := range keys {
			raw, n := fields[key], counts[key]
			if !accepted {
				raw, n = nil, 0
			}
			state := 0
			if string(raw) == "null" {
				state = 1
			} else if raw != nil {
				state = 2
			}
			check("state", state, o, key)
			check("frequency", n, o, key)
			check("raw", rawBytes(raw), o, key)
		}
	}
}

func signedField(raw string) {
	var n *int64
	err := json.Unmarshal([]byte(raw), &n)
	ok := err == nil && n != nil
	var expected int64
	if ok {
		expected = *n
	}
	o := invoke("readObject", zlibWrap([]byte(`{"n":`+raw+"}")), 1, true)
	check("signedOk", ok, o)
	check("signedValue", integer(expected), o)
}

// Go accepts case folding, repeated keys, absent fields and null. A
// second token pass imposes the exact name and presence policy used
// by the Wavelet service. Type checking belongs to the Go decoder.
func exactSchema(s string) bool {
	var result struct {
		Key    *string `json:"key"`
		Layers *int64  `json:"layers"`
		Empty  *bool   `json:"empty"`
	}
	data := []byte(s)
	decoder := json.NewDecoder(strings.NewReader(s))
	decoder.DisallowUnknownFields()
	if !json.Valid(data) || decoder.Decode(&result) != nil || result.Key == nil || result.Layers == nil {
		return false
	}
	d := json.NewDecoder(strings.NewReader(s))
	if _, err := d.Token(); err != nil {
		panic(err)
	}
	seen := map[string]bool{}
	for d.More() {
		k, err := d.Token()
		if err != nil {
			panic(err)
		}
		name := k.(string)
		if seen[name] || (name != "key" && name != "layers" && name != "empty") {
			return false
		}
		seen[name] = true
		var v json.RawMessage
		if err := d.Decode(&v); err != nil {
			panic(err)
		}
	}
	return !seen["empty"] || result.Empty != nil
}

func checkSchema(s string) {
	check("schema", exactSchema(s), invoke("readObject", zlibWrap([]byte(s)), 256, false))
}

func objectCases() {
	for _, value := range []string{`""`, `"x"`, `"🍎"`, `"\""`, `null`, `1`, `[]`} {
		for _, layers := range []string{`0`, `-1`, `1e0`, `9223372036854775807`, `9223372036854775808`, `null`} {
			for _, last := range []string{"", `,"empty":true`, `,"empty":false`, `,"empty":null`, `,"empty":0`, `,"other":false`, `,"key":"x"`, `,"EMPTY":true`} {
				checkSchema(fmt.Sprintf(`{"key":%s,"layers":%s%s}`, value, layers, last))
			}
		}
	}
	for _, s := range []string{`{}`, `{"key":""}`, `{"KEY":"","layers":1}`, `{"\u006bey":"","layers":1}`, `{"key":"x","layers":1,"\u006bey":"y"}`, `{"key":"","layers":1}{}`} {
		checkSchema(s)
	}
	for _, raw := range []string{"null", "true", "false", "[]", "{}", `"123"`, "0", "-0", "-1", "1.0", "1.00e0", "1E0", "3.14", "-0e+1", "1e-32768", "9007199254740993", "9223372036854775807", "9223372036854775808", "-9223372036854775808", "-9223372036854775809", "18446744073709551616", strings.Repeat("1", 64)} {
		signedField(raw)
	}
	for i := 0; i <= 64; i++ {
		for _, v := range []string{"", "-"} {
			signedField(v + fmt.Sprint(uint64(1)<<i-1))
			signedField(v + fmt.Sprint(uint64(1)<<i))
		}
	}
	for _, s := range []string{
		`{}`, `null`, `[]`, `1`, `""`, `{"a":1} true`, `{"a":1,}`, `{"a":1,"b":}`,
		`{"a":[1e9999,-0.00e-00],"b":null}`,
		`{"a":1,"b":[true,,],"a":3}`, `{"a":"\x00"}`,
		"{\"a\":0,\"b\":\"\xc3\"}", `{"\u0000":1,"":null,"a":{}}`,
		`{"a":false,"A":true,"\u0061":null,"b":{"a":1,"a":2}}`,
		" \n{ \"a\" : [\ttrue, -3.00e+22 ]   ,\"b\":  \"\\\"}\" }\r\n",
	} {
		objectCase(s, 256, false, "a", "A", "b", "\x00", "")
	}
	for _, s := range []string{`{"a":1,"b":"\ud800"}`, `{"\udef0":false}`} {
		// Go RawMessage tolerates lone surrogate escapes. Wavelet requires
		// scalar text in keys and values, even inside skipped containers.
		objectCase(s, 256, true, "a", "b")
	}
	for _, limit := range []int{-1, 0, 1, 2, 3, 255, 256, 257} {
		objectCase(`{}`, limit, false, "a")
		objectCase(`{"a":1,"a":2,"a":3}`, limit, false, "a")
	}
	for _, n := range []int{255, 256, 257} {
		objectCase("{"+strings.Repeat(`"a":0,`, n-1)+`"a":1}`, 256, false, "a")
	}
	for _, n := range []int{9999, 10000} {
		objectCase(`{"x":`+strings.Repeat("[", n)+strings.Repeat("]", n)+"}", 1, false)
	}
	for _, pair := range [][2]string{
		{"a", `\u0061`}, {"__proto__", `__\u0070roto__`},
		{"constructor", `constructor`}, {"🌍", `\ud83c\udf0d`},
		{"é", `\u00E9`}, {"x/y", `x\/y`}, {"é", `e\u0301`},
	} {
		for _, last := range []string{`null`, `-0.0001E-000`, `[]`,
			`{"a":"}", "a":0}`, `"a}b"`, `["[",true,1]`, `12345678901234567890123`} {
			s := fmt.Sprintf(`{"%s":false,"other": %s, "%s": %s }`, pair[0], last, pair[1], last)
			objectCase(s, 3, false, pair[0], "other", "absent")
		}
	}
}
