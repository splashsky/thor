package main

R :: struct(A: int, B: bool, C: int) {}
a, c: int

main :: proc() {
	_ = (R)((a), (true), (c))
}
