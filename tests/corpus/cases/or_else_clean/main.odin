package main

f :: proc() -> (int, bool) {
	return 1, true
}

main :: proc() {
	x := f() or_else 7
	_ = x
}
