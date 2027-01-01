package main

func init() { suites["cursor"] = cursors }

func cursors() {
	for a := -4; a <= 4; a++ {
		for b := -4; b <= 4; b++ {
			for _, step := range []int{-3, -2, -1, 1, 2, 3} {
				var xs []int
				for x := a; (step > 0 && x < b) || (step < 0 && x > b); x += step {
					xs = append(xs, x)
				}
				c := invoke("newRange", a, b, step)
				for i, v := range xs {
					check("more", true, c)
					check("current", v, c)
					check("remaining", len(xs)-i, c)
					c = invoke("advance", c)
				}
				check("more", false, c)
				check("remaining", 0, c)
				check("more", false, invoke("advance", c))
			}
		}
	}
}
