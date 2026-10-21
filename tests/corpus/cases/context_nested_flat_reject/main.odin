package main
main :: proc() {
	f := proc "contextless" () { _ = context }
	_ = f
}
