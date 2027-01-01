package main

import (
	"math"
	"time"
)

func init() { suites["duration"] = durationCases }

func durationSpan(ns int64) {
	duration := time.Duration(ns)
	check("absolute", integer(int64(duration.Abs())), integer(ns))
	check("milliseconds", integer(duration.Milliseconds()), integer(ns))
	check("microseconds", integer(duration.Microseconds()), integer(ns))
	ms := duration.Milliseconds()
	if duration <= 0 || duration%time.Millisecond != 0 || ms > math.MaxInt32 {
		ms = -1
	}
	check("workerTimeoutMs", integer(ms), integer(ns))
}

func durationStep(ns, step int64) {
	d, m := time.Duration(ns), time.Duration(step)
	check("roundTo", integer(int64(d.Round(m))), integer(ns), integer(step))
	check("truncate", integer(int64(d.Truncate(m))), integer(ns), integer(step))
	// Derive the adapter expectation with unsigned addition to avoid
	// the implementation's signed-overflow threshold.
	end := int64(-1)
	if ns >= 0 && step > 0 && uint64(ns)+uint64(step) <= math.MaxInt64 {
		end = ns + step
	}
	check("deadline", integer(end), integer(ns), integer(step))
}

func durationCases() {
	edges := []int64{math.MinInt64, math.MinInt64 + 1, -(1 << 62) - 1, -500000000, -1500, -1000, -501, -500, -499, -2, -1, 0, 1, 2, 3, 5, 7, 8, 9, 10, 99, 499, 500, 501, 999, 1000, 1500, 999999, 1000000, 1000001, 1000000000, math.MaxInt32 * 1000000, (math.MaxInt32 + 1) * 1000000, 1<<62 - 1, 1 << 62, 1<<62 + 1, math.MaxInt64 - 1, math.MaxInt64}
	for _, v := range edges {
		durationSpan(v)
		for _, step := range edges {
			durationStep(v, step)
		}
	}
	for i := 0; i < 512; i++ {
		v := int64(random.Uint64())
		durationSpan(v)
		durationStep(v, random.Int63())
		durationStep(v, random.Int63n(1000000)+1)
	}
}
