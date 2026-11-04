package main

R :: struct(A: int, B: bool, C: int) {}
a, c: int
b: bool

main :: proc() {
	_ = R(a, b, c)
}
