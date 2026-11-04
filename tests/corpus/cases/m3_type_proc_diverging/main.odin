package main

Diverging :: proc(int) -> !
No_Arguments :: proc() -> !
Returning :: proc(int)
Choice :: union {Diverging, Returning}

main :: proc() {
	a: Diverging
	bare: No_Arguments
	b: Returning
	c: Choice
	_ = a
	_ = bare
	_ = b
	_ = c
}
