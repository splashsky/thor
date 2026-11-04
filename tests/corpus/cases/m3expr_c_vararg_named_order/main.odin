package main

f :: proc "c" (a: int, #c_vararg items: ..int) {}

main :: proc() {
	x := 1
	f(a = x, x)
	(f)(a = x, (x))
}
