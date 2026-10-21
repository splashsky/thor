package main
foo :: proc(x: any) { _ = x }
main :: proc() {
	foo(1)
}
