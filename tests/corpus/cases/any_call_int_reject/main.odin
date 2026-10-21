package main
foo :: proc(n: int) { _ = n }
main :: proc() {
	x: any = 1
	foo(x)
	_ = x
}
