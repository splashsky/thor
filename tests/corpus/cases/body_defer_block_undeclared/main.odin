package main

f :: proc() {
	x := 0
	defer {
		x = nowhere
	}
	_ = x
}

main :: proc() {
}
