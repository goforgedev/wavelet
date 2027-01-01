package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"os"
)

func init() { suites["page64"] = page64 }

func unpack64(data []byte, head, tail string) []byte {
	_, s, found := bytes.Cut(data, []byte(head))
	if !found {
		panic(head)
	}
	v, _, found := bytes.Cut(s, []byte(tail))
	if !found || len(v) == 0 {
		panic(tail)
	}
	return v
}

func page64Bytes(s []byte) []byte {
	payload, err := base64.StdEncoding.Strict().AppendDecode(nil, s)
	if err != nil || !bytes.Equal(base64.StdEncoding.AppendEncode(nil, payload), s) {
		panic("invalid page encoding")
	}
	n := len(payload)
	check("decoded", rawBytes(payload), b64Window(s), false, false, true, n)
	check("encoded", rawBytes(s), b64Window(payload), false, false, len(s))
	check("decoded", rawBytes(nil), b64Window(s), false, false, true, n-1)
	check("decoded", rawBytes(nil), b64Window(append(bytes.Clone(s), '!')), false, false, true, n+1)
	return payload
}

func page64() {
	page, err := os.ReadFile(os.Getenv("WVL_CHECK_PAGE"))
	if err != nil {
		panic(err)
	}
	src, err := os.ReadFile(os.Getenv("WVL_CHECK_ASSET"))
	if err != nil {
		panic(err)
	}
	script := page64Bytes(unpack64(page, "data:text/javascript;base64,", "\""))
	asset := unpack64(script, "const $linkedAssets=new Map(", ");")
	var files [][]json.RawMessage
	if err = json.Unmarshal(asset, &files); err != nil || len(files) != 1 || len(files[0]) != 2 ||
		string(files[0][0]) != "\"/payload.bin\"" {
		panic("linked asset table")
	}
	var info []any
	if err = json.Unmarshal(files[0][1], &info); err != nil || len(info) != 3 ||
		info[0] != "application/octet-stream" || info[2] != float64(len(src)) {
		panic("linked asset metadata")
	}
	if !bytes.Equal(page64Bytes([]byte(info[1].(string))), src) {
		panic("linked bytes differ")
	}
}
