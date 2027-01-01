package main

import "slices"

// Nested arguments refer to exported Wavelet calls. Do not fabricate the
// representation of the opaque module state in the test runner.
func invoke(name string, args ...any) any {
	return map[string]any{"call": name, "args": args}
}
func init() { suites["slice"] = sliceCases }

func sliceCases() {
	for n := 0; n < 7; n++ {
		xs := make([]string, n)
		for i := range xs {
			xs[i] = draw("aβ🐢", 4)
		}
		all := invoke("fromVector", xs)
		for lo := 0; lo <= n; lo++ {
			for hi := lo; hi <= n; hi++ {
				for limit := hi; limit <= n; limit++ {
					ref := xs[lo:hi:limit]
					view := invoke("fullSlice", all, lo, hi, limit)
					check("capacity", cap(ref), view)
					check("length", len(ref), view)
					check("values", slices.Clone(ref), view)
					check("capacity", cap(slices.Clip(ref)), invoke("clip", view))
					check("values", slices.Clip(ref), invoke("clip", view))
					if len(ref) > 0 {
						check("item", ref[len(ref)-1], view, len(ref)-1)
					}
					check("values", ref[:cap(ref)], invoke("reslice", view, 0, cap(ref)))
					check("capacity", 0, invoke("reslice", view, cap(ref), cap(ref)))
				}
			}
		}
	}
	v := invoke("fullSlice", invoke("fromVector", []string{"a", "b", "c", "d", "e"}), 1, 2, 4)
	backing := []string{"a", "b", "c", "d", "e"}
	for a := -1; a <= 5; a++ {
		for b := -1; b <= 5; b++ {
			for c := -1; c <= 5; c++ {
				succeeds := func() (ok bool) {
					defer func() {
						if recover() != nil {
							ok = false
						}
					}()
					_ = backing[1:2:4][a:b:c]
					return true
				}
				check("canSlice", succeeds(), v, a, b, c)
			}
		}
	}
}
