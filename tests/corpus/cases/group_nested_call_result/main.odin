package main

main :: proc() {
	foo :: proc(x: int) -> int {
		return x
	}
	y: string = foo(1)
	_ = y
}
