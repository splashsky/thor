package main
foo :: proc() {}
main :: proc() {
	x := len(foo())
	_ = x
}
