package main

two :: proc() -> (int, bool) {
	return 1, true
}

main :: proc() {
	x := -two(1)
	_ = x
}
