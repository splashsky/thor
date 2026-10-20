package main
foo :: proc() -> (a, b: int) {
	a = 1
	b = 2
	return a, b
}
main :: proc() {
	_, _ = foo()
}
