package main
foo :: proc() -> (a, b: int) {
	return 1
}
main :: proc() {
	_, _ = foo()
}
