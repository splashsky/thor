package main

main :: proc() {
	values := [2]int{1, 2}
	a, b := expand_values(values)
	c, d := (expand_values)((values))
	_ = a + b + c + d
}
