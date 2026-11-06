package main

main :: proc() {
	a: [2]int = {1, 2}
	b: [2]int = {3, 4}
	sum := ((a) + (b))
	bits := ((a) & (b))
	_, _ = sum, bits
}
