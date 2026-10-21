package main
main :: proc() {
	f := proc() { _ = context }
	_ = f
	_ = context
}
