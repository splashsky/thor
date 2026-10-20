package main

main :: proc() {
	foo :: proc(x: int) -> int {
		return x
	}
	foo(1, 2)
}
