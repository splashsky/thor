package main

main :: proc() {
	foo :: proc(x: int) -> int {
		return x
	}
	f := foo
	y := f(1)
	_ = y
}
