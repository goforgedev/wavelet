package main

import (
	"math"
	"time"
)

func init() { suites["rfc3339"] = civilCases }

func civilDate(s string) {
	t, err := time.Parse(time.RFC3339Nano, s)
	if err != nil {
		panic(err)
	}
	_, offset := t.Zone()
	mins := offset / 60
	check("valid", true, s)
	check("unixSeconds", t.Unix(), s, 42)
	check("nanosecond", t.Nanosecond(), s, -1)
	check("offsetMinutes", mins, s, -1500)
	check("normalize", t.Format(time.RFC3339Nano), s)
	check("formatNano", t.Format(time.RFC3339Nano), t.Unix(), t.Nanosecond(), mins)
	check("format", t.Format(time.RFC3339), t.Unix(), mins)
}

func civilInvalid(s string) {
	check("valid", false, s)
	check("unixSeconds", 42, s, 42)
	check("nanosecond", -1, s, -1)
	check("offsetMinutes", -1500, s, -1500)
	check("normalize", "", s)
}

func civilCases() {
	for _, s := range []string{
		"0000-01-01T00:00:00+23:59", "0000-02-29T23:59:59.123-23:59",
		"0001-01-01T00:00:00Z", "1582-10-10T00:00:00+00:00",
		"1969-12-31T23:59:59.000000001Z", "1970-01-01T00:00:00.000000000+00:00",
		"1970-01-01T00:00:00.000000010Z", "1999-12-31T23:59:59.9-00:15",
		"2000-02-29T12:01:00.123456700Z", "2038-01-19T03:14:08Z",
		"9999-12-31T23:59:59.999999999-23:59",
	} {
		civilDate(s)
	}
	epoch := midnight(0, 1, 1)
	for offset := -1439; offset <= 1439; offset++ {
		t := epoch.AddDate(0, 0, random.Intn(3652425))
		hr, min, sec := random.Intn(24), random.Intn(60), random.Intn(60)
		ns := random.Intn(1000000000)
		for n := offset % 10; n > 0; n-- {
			ns /= 10
		}
		local := time.Date(t.Year(), t.Month(), t.Day(), hr, min, sec, ns, time.FixedZone("", offset*60))
		civilDate(local.Format(time.RFC3339Nano))
	}
	for _, s := range []string{"", "2026-06-31T00:00:00Z", "1900-02-29T00:00:00Z", "2100-02-29T00:00:00Z",
		"2000-13-15T00:00:00Z", "2016-12-31T23:59:60Z", "2000-01-01T24:00:00Z",
		"2000-01-01T00:00:00.Z", "2000-01-01T00:00:00Z\n", "2000-01-01T00:00:00z",
		"2000-01-01T00:00:00.🐢Z", "2000-01-01T00:00:00+00:90", "2024-02-29T01:02:03.0000+01:0a"} {
		if _, err := time.Parse(time.RFC3339Nano, s); err == nil {
			panic("unexpected Go acceptance of " + s)
		}
		civilInvalid(s)
	}
	// Stricter than Go's fallback parser. Never truncate excess digits
	// or claim an unknown local offset is known UTC.
	for _, s := range []string{"1970-01-01T00:00:00-00:00", "2000-02-29T1:02:03Z",
		"2000-02-29T00:00:00.1234567891Z", "2000-02-29T00:00:00,123Z",
		"2000-02-29T00:00:00+24:00", "2000-02-29T00:00:00-00:60"} {
		civilInvalid(s)
	}
	strict := "2024-02-29T01:02:03.123456789+12:45"
	for i := 0; i < len(strict); i++ {
		civilInvalid(strict[:i])
		civilInvalid(strict[:i] + "!" + strict[i+1:])
	}
	for _, args := range [][3]int64{{math.MinInt64, 0, 0}, {math.MaxInt64, 0, 0}, {0, -1, 0}, {0, 1000000000, 0}, {0, 0, 1440}, {0, 0, -1440}, {0, 0, math.MinInt64}, {0, 0, math.MaxInt64}, {-62167305541, 0, 1439}, {253402387140, 0, -1439}} {
		check("formatNano", "", integer(args[0]), integer(args[1]), integer(args[2]))
	}
}
