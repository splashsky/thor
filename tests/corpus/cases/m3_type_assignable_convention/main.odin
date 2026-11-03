package main

A :: distinct proc(int) -> int
B :: distinct proc "c"(int) -> int

main :: proc() {
	a: A
	b: B
	a = b
	_ = a
}
