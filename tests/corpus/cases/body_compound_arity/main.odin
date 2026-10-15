package main

main :: proc() {
	a, b := 1, 2
	a, b += 3, 4
	_ = a
	_ = b
}
