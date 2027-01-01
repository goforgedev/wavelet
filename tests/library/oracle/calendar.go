package main

import (
	"math"
	"os"
	"time"
)

func init() { suites["calendar"] = calendarCases }

func midnight(year, month, day int) time.Time {
	return time.Date(year, time.Month(month), day, 0, 0, 0, 0, time.UTC)
}

func indexed(t time.Time) {
	i := (t.Unix() - midnight(0, 1, 1).Unix()) / 86400
	y, m, d := t.Date()
	check("dayIndex", i, y, int(m), d)
	check("calendarYear", y, i)
	check("calendarMonth", int(m), i)
	check("monthDay", d, i)
	check("yearDay", t.YearDay(), i)
	check("weekday", int(t.Weekday()), i)
}

func calendarCases() {
	check("unixEpoch", -midnight(0, 1, 1).Unix()/86400)
	for _, y := range []int{0, 1, 4, 100, 400, 1500, 1582, 1600, 1700, 1800, 1900, 1969, 1970, 1972, 1999, 2000, 2001, 2024, 2100, 2400, 9999} {
		check("leapYear", midnight(y, 3, 0).Day() == 29, y)
		for m := 1; m <= 12; m++ {
			last := midnight(y, m+1, 0)
			check("monthLength", last.Day(), y, m)
			indexed(midnight(y, m, 1))
			indexed(last)
			check("dayIndex", -1, y, m, last.Day()+1)
		}
	}
	for _, idx := range []int64{math.MinInt64, -1, 3652425, math.MaxInt64} {
		for _, name := range []string{"calendarYear", "calendarMonth", "monthDay", "yearDay", "weekday"} {
			check(name, -1, integer(idx))
		}
		check("leapYear", false, integer(idx))
		check("monthLength", -1, integer(idx), 1)
		check("dayIndex", -1, integer(idx), 1, 1)
		check("dayIndex", -1, 2000, integer(idx), 1)
		check("dayIndex", -1, 2000, 1, integer(idx))
	}
	for i := 0; i < 512; i++ {
		indexed(midnight(0, 1, 1).AddDate(0, 0, random.Intn(3652425)))
	}
	if os.Getenv("WVL_LIBRARY_CALENDAR_CYCLE") == "1" {
		for t := midnight(0, 1, 1); t.Year() < 400; t = t.AddDate(0, 0, 1) {
			indexed(t)
		}
	}
}
