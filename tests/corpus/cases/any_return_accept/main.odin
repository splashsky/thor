package main
foo :: proc() -> any {
	return 1
}
main :: proc() {
	_ = foo()
}
