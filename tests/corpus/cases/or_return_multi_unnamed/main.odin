package main

f :: proc() -> (int, bool) {
	return 1, true
}

g :: proc() -> (int, bool) {
	x := f() or_return
	return x, true
}

main :: proc() {
	_, _ = g()
}
