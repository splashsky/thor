package main

f :: proc "c" (a: int, #c_vararg items: ..int) {}

main :: proc() {
	values: []int
	f(a = 1)
	f(a = 1, items = values)
	f(1, items = values)
}
