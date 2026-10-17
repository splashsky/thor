package main

f :: proc() {
	x := 0
	defer {
		x = 1
		y := x
		_ = y
	}
	_ = x
}

main :: proc() {
}
