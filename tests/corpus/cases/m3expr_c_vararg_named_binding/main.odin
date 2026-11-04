package main

f :: proc "c" (a: int, #c_vararg items: ..int) {}

main :: proc() {
	f(a = 1, unknown = 2)
	f(a = 1, a = 2)
}
