package main

import (
	"database/sql"
	"strconv"
	"strings"
)

func init() { suites["scan"] = scanCases }

func scanSql(raw, marker string) {
	if (marker != "1" && marker != "0") || (marker == "1" && raw != "") || len(raw) > 65536 {
		check("ok", false, raw, marker)
		check("missing", false, raw, marker)
		for _, name := range []string{"readText", "readInt", "readBool"} {
			check(name, "error", raw, marker)
		}
		return
	}
	var value any = raw
	if marker == "1" {
		value = nil
	}
	var s sql.NullString
	var i sql.NullInt64
	var b sql.NullBool
	if err := s.Scan(value); err != nil {
		panic(err)
	}
	sn, in, bn := "null", "null", "null"
	if s.Valid {
		sn = "text=" + s.String
	}
	if err := i.Scan(value); err != nil {
		in = "error"
	} else if i.Valid {
		in = "int=" + strconv.FormatInt(i.Int64, 10)
	}
	if err := b.Scan(value); err != nil {
		bn = "error"
	} else if b.Valid {
		bn = "bool=" + strconv.FormatBool(b.Bool)
	}
	check("readText", sn, raw, marker)
	check("readInt", in, raw, marker)
	check("readBool", bn, raw, marker)
	check("ok", true, raw, marker)
	check("missing", !s.Valid, raw, marker)
}

func scanCases() {
	for _, m := range []string{"", "1", "T", "true", "01", " 0", "-1", "yes", "2", "0\x00"} {
		scanSql("", m)
		scanSql("0", m)
	}
	for _, v := range []string{"", "1", "0", "+1", "-1", "t", "f", "T", "F", "True", "False", "TRUE", "FALSE", "true", "false", "yes", "no", "-0", "1.0", "00", "01", "1_0", "2", "0x2a", "-", " 42", "42 ", "\n", "<b> & \"", "A\x00B", "猫🐢", "null", "NULL", "−1", "٣", "-9223372036854775808", "9223372036854775807", "9223372036854775808", "-9223372036854775809", strings.Repeat("0", 64) + "44"} {
		scanSql(v, "0")
	}
	for i := 0; i < 128; i++ {
		scanSql(strconv.FormatInt(int64(random.Uint64()), 10), "0")
		scanSql(draw(" 0123456789+tTfFaLsErue_-.🐢文\x00", 24), "0")
	}
	for _, s := range []string{strings.Repeat("a", 65536), strings.Repeat("🐢", 16384)} {
		check("readText", "text="+s, s, "0")
		check("ok", false, s+"b", "0")
	}
}
