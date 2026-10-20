package main

foo :: proc(x: int) -> int {
	x := 2
	return x
}

main :: proc() {
	_ = foo(1)
}
