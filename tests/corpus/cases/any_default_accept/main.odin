package main
foo :: proc(x: any = 1) { _ = x }
main :: proc() {
	foo()
}
