package main

import (
	"encoding/csv"
	"errors"
	"io"
	"strings"
)

func init() { suites["csv"] = csvCases }

func csvRead(raw string, sep rune, width int) {
	r := csv.NewReader(strings.NewReader(raw))
	r.Comma = sep
	r.FieldsPerRecord = width
	problem := ""
	bad := 0
	rows := [][]string{}
	cursor := invoke("openCsv", raw, int(sep), width)
	for {
		row, err := r.Read()
		check("available", err == nil, cursor)
		check("atEnd", err == io.EOF, cursor)
		check("inputOffset", r.InputOffset(), cursor)
		if err == io.EOF {
			break
		}
		if err != nil {
			bad = len(rows) + 1
			switch {
			case errors.Is(err, csv.ErrQuote):
				problem = "quote"
			case errors.Is(err, csv.ErrBareQuote):
				problem = "bare quote"
			case errors.Is(err, csv.ErrFieldCount):
				problem = "field count"
			default:
				problem = "delimiter"
				bad = 0
			}
			break
		}
		check("row", row, cursor)
		for i := range row {
			line, col := r.FieldPos(i)
			check("fieldLine", line, cursor, i)
			check("fieldColumn", col, cursor, i)
		}
		check("issue", "", cursor)
		cursor = invoke("next", cursor)
		rows = append(rows, row)
	}
	check("issue", problem, cursor)
	check("inputOffset", r.InputOffset(), invoke("next", cursor))
	result := invoke("readAll", raw, int(sep), width)
	check("problem", problem, result)
	check("badRecord", bad, result)
	if problem == "" {
		check("records", rows, result)
	}
}

func csvWrite(rows [][]string, sep rune, crlf bool) {
	var s strings.Builder
	w := csv.NewWriter(&s)
	w.Comma = sep
	w.UseCRLF = crlf
	if err := w.WriteAll(rows); err != nil {
		panic(err)
	}
	check("writeAll", s.String(), rows, int(sep), crlf)
	if len(rows) == 1 {
		check("writeRecord", s.String(), rows[0], int(sep), crlf)
	}
	// Read the Go writer's bytes, since some encodings lose a bare CR
	// or serialize a single empty field as an ignorable blank line.
	csvRead(s.String(), sep, -1)
}

// Exhaust every short transition sequence including an ambiguous quote
// at end of input, CR before EOF and a split quoted CRLF.
func csvPrefixes(prefix string, remaining int) {
	csvRead(prefix, ',', 0)
	if remaining > 0 {
		for _, r := range "a,\"\r\n" {
			csvPrefixes(prefix+string(r), remaining-1)
		}
	}
}

func csvCases() {
	csvPrefixes("", 5)
	for _, s := range []rune{-1, 0, 9, 10, 13, 34, 44, 0xd800, 0xdfff, 0xfffd, 0x10ffff, 0x110000} {
		var b strings.Builder
		w := csv.NewWriter(&b)
		w.Comma = s
		check("validSeparator", w.Write([]string{"test"}) == nil, int(s))
		csvRead("abc", s, 0)
	}
	for _, s := range []string{
		"", "\n", "\r\n", "\r", "\r\r", "\r\r\n", "\n\r\n\r", "x\r\r\nz", "a,b\r", ",", ",,",
		"a , b,中", "\"\"", "\"\"\"", "\"\"\"\"", "\"x\" ", " a\"", "\"a\",\"b\r\nc\"\r\n", "\"\n\n\"\n\"bad",
		"a,b\n\n\r\nc\n", "a,\"ok\"\r\nb,\"bad", "a,b\n\r\n\n\"x\"z\n", "Ｘ\x00,\uFFFD", "\"", "b,\"a\"\"",
		"\n🐢,a\r\n\"b\r\nc\",d\r\n\ne\n", "\"α\"x,\t🐢\r\nnext", "bad\"β🍉\r\nnext", "a,b,\n\n\r", "🐢,\n\r\n", strings.Repeat("x", 8192) + ",\"line\r\n\"\"q\"",
	} {
		for _, n := range []int{-1, 0, 2} {
			csvRead(s, ',', n)
		}
	}
	for _, sep := range []rune{',', '\t', '🐢', ';', ' '} {
		for _, rows := range [][][]string{
			{}, {{}}, {{""}}, {{"a", "\\.", "", "\"", "🐢", " ;", "\u0085z", "\u2002", "\t", "\n", "\r\n", "\r", "\x00"}},
		} {
			csvWrite(rows, sep, true)
			csvWrite(rows, sep, false)
		}
		for i := 0; i < 90; i++ {
			csvRead(draw("abba  λ🐢🦊,,;;\r\r\n\n\t\"\"\"", 32), sep, random.Intn(5)-1)
			rows := make([][]string, 1+random.Intn(3))
			for k := range rows {
				rows[k] = make([]string, random.Intn(6))
				for j := range rows[k] {
					rows[k][j] = draw("aZ é\r\n🐢\t,\";\\.", 10)
				}
			}
			csvWrite(rows, sep, i%2 == 0)
		}
	}
}
