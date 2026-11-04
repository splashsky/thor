package main

D :: distinct int
S :: struct {x: int}
E :: enum {A}
B :: distinct bit_set[E]

main :: proc() {
	a: D = .Missing
	b: S = .Missing
	c: B = .Missing
	_ = a; _ = b; _ = c
}
