package main

main :: proc() {
	a: [2]int = {1, 2}
	b: int = 3
	x := ((a) + (1))
	y := ((2) * (a))
	z := ((a) & (b))
	_, _, _ = x, y, z
}
