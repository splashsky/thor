package main

Diverging :: proc(int) -> !
Returning :: proc(int)

main :: proc() {
	a: Diverging
	b: Returning
	a = b
	_ = a
}
