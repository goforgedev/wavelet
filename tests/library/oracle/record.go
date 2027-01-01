package main

import (
	"bytes"
	"context"
	"encoding/json"
	"log/slog"
	"math"
	"time"
)

func init() { suites["record"] = logCases }

// Use the installed JSONHandler with no timestamp. Re-encode its JSON
// value once to compare sorted keys and Go Marshal's HTML escaping.
func logReference(level int64, min int64, message string, attrs ...slog.Attr) string {
	var raw bytes.Buffer
	h := slog.NewJSONHandler(&raw, &slog.HandlerOptions{
		Level: slog.Level(min),
		ReplaceAttr: func(groups []string, a slog.Attr) slog.Attr {
			if len(groups) == 1 && groups[0] == "props" && a.Key != "route" && a.Key != "count" && a.Key != "empty" {
				return slog.String(a.Key, "[REDACTED]")
			}
			return a
		},
	})
	ctx := context.Background()
	r := slog.NewRecord(time.Time{}, slog.Level(level), message, 0)
	if !h.Enabled(ctx, r.Level) {
		return ""
	}
	if len(attrs) > 0 {
		r.AddAttrs(slog.GroupAttrs("props", attrs...))
	}
	if err := h.Handle(ctx, r); err != nil {
		panic(err)
	}
	dec := json.NewDecoder(&raw)
	dec.UseNumber()
	var obj any
	if err := dec.Decode(&obj); err != nil {
		panic(err)
	}
	data, err := json.Marshal(obj)
	if err != nil {
		panic(err)
	}
	return string(data) + "\n"
}

func logCases() {
	levels := []int64{math.MinInt64, -42, -8, -5, -4, -3, -2, -1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 12, 999, math.MaxInt64}
	for i := 0; i < 40; i++ {
		levels = append(levels, int64(random.Uint64()))
	}
	for _, n := range levels {
		check("label", slog.Level(n).String(), integer(n))
		for _, m := range []int64{n, -4, 0, 4, 8, math.MinInt64, math.MaxInt64} {
			h := slog.NewJSONHandler(&bytes.Buffer{}, &slog.HandlerOptions{Level: slog.Level(m)})
			check("selected", h.Enabled(context.Background(), slog.Level(n)), integer(n), integer(m))
		}
		for _, s := range []string{"", "\n\r\"\\\t\x00\u2028\u2029", "<a href='&'>", "文🐢", "unlisted-value"} {
			plain := logReference(n, n, s)
			check("plain", plain, integer(n), s, len(plain))
			check("plain", "rejected", integer(n), s, len(plain)-1)
			flag := n%2 == 0
			expected := logReference(n, -4, "request", slog.String("key", s), slog.String("route", "/search"), slog.Int64("count", n), slog.Bool("empty", flag), slog.String("token", "omit"))
			check("record", expected, integer(n), s, integer(n), flag, len(expected))
			if expected != "" {
				check("record", "rejected", integer(n), s, integer(n), flag, len(expected)-1)
			}
		}
	}
	fields := []slog.Attr{}
	for n := 64; n > 0; n-- {
		fields = append(fields, slog.Int(slog.Level(n).String(), n))
	}
	check("atLimit", logReference(0, 0, "many", fields...), 64)
	check("atLimit", "rejected", 65)
}
